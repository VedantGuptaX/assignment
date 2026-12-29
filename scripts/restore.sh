#!/usr/bin/env bash
# Restore a backup into a brand-new PostgreSQL instance and verify it.
#
# Usage: ./scripts/restore.sh [BACKUP_FILE]      (default: backups/latest.dump)
#
# Steps:
#   1. verify the dump's sha256 checksum
#   2. (re)create the `db_restore` container: a separate PostgreSQL server whose
#      data directory is tmpfs, i.e. guaranteed empty
#   3. pg_restore into it in a single transaction (all-or-nothing)
#   4. recompute the content fingerprint and compare it with the manifest taken
#      at backup time: same row counts and same md5 of every row, migration
#      record, index and constraint
#   5. run the report query on the restored copy
#
# The primary `db` service is never touched, and does not even need to be running.
#
# Env: RESTORE_DB (target database name, default $POSTGRES_DB),
#      KEEP_RESTORE=0 to stop the restore server afterwards (default: leave it up
#      on port ${RESTORE_PORT:-5433} for inspection).

# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

export COMPOSE_PROFILES=restore
RESTORE_SERVICE=db_restore
RESTORE_DB="${RESTORE_DB:-$POSTGRES_DB}"
KEEP_RESTORE="${KEEP_RESTORE:-1}"

dump="${1:-$BACKUP_DIR/latest.dump}"
[[ -e "$dump" ]] || die "backup not found: $dump (run ./scripts/backup.sh first)"
# Resolve the latest.dump symlink so we find its .sha256 / .manifest siblings.
if [[ -L "$dump" ]]; then
  dump="$(cd "$(dirname "$dump")" && cd "$(dirname "$(readlink "$dump")")" && pwd)/$(basename "$(readlink "$dump")")"
fi
log "Backup: ${dump#"$ROOT_DIR"/}"

# 1. Integrity
if [[ -f "$dump.sha256" ]]; then
  expected="$(cut -d' ' -f1 "$dump.sha256")"
  actual="$(sha256_file "$dump")"
  [[ "$expected" == "$actual" ]] || die "checksum mismatch: file is corrupt or was modified"
  ok "Checksum verified (sha256 ${actual:0:16}...)"
else
  log "No .sha256 file next to the backup; skipping checksum check"
fi

# 2. Fresh server
log "Starting a fresh PostgreSQL instance ($RESTORE_SERVICE)"
dc up -d --force-recreate "$RESTORE_SERVICE" >&2
wait_for_postgres "$RESTORE_SERVICE"

psql_exec "$RESTORE_SERVICE" postgres <<SQL
DROP DATABASE IF EXISTS "$RESTORE_DB" WITH (FORCE);
CREATE DATABASE "$RESTORE_DB";
SQL

# 3. Restore
log "Restoring into $RESTORE_SERVICE/$RESTORE_DB (single transaction)"
dc exec -T "$RESTORE_SERVICE" pg_restore \
  --username="$POSTGRES_USER" \
  --dbname="$RESTORE_DB" \
  --no-owner \
  --no-privileges \
  --exit-on-error \
  --single-transaction \
  <"$dump"
psql_exec "$RESTORE_SERVICE" "$RESTORE_DB" -c 'ANALYZE;'
ok "pg_restore completed"

# 4. Verify
restored="$(psql_exec "$RESTORE_SERVICE" "$RESTORE_DB" -tA -F '|' <db/verify/fingerprint.sql)"

if [[ -f "$dump.manifest" ]]; then
  log "Verifying restored data against the backup manifest"
  printf '    %-34s %10s %10s  %s\n' OBJECT BACKUP RESTORED RESULT >&2
  failed=0
  while IFS='|' read -r object rows hash; do
    line="$(grep -F "$object|" <<<"$restored" || true)"
    r_rows="$(cut -d'|' -f2 <<<"$line")"
    r_hash="$(cut -d'|' -f3 <<<"$line")"
    if [[ "$rows" == "$r_rows" && "$hash" == "$r_hash" ]]; then
      result=$'\033[32mmatch\033[0m'
    else
      result=$'\033[31mMISMATCH\033[0m'
      failed=1
    fi
    printf '    %-34s %10s %10s  %s\n' "$object" "$rows" "${r_rows:--}" "$result" >&2
  done <"$dump.manifest"
  [[ $failed -eq 0 ]] || die "restored database does not match the backup"
  ok "All objects match the backup (row counts + content hashes)"
else
  log "No .manifest next to the backup; showing restored contents only:"
  # shellcheck disable=SC2001
  sed 's/^/    /' <<<"$restored" >&2
fi

# 5. Smoke test with the real report query
log "Report query on the restored database:"
psql_exec "$RESTORE_SERVICE" "$RESTORE_DB" -P pager=off <<'SQL' >&2
SELECT org_id, status, COUNT(*) AS bookings, SUM(amount) AS revenue
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status
ORDER BY org_id, status;
SQL

if [[ "$KEEP_RESTORE" == "1" ]]; then
  ok "Restore verified. Restored server left running on localhost:${RESTORE_PORT:-5433} (db '$RESTORE_DB')."
  log "Inspect: docker compose exec db_restore psql -U $POSTGRES_USER -d $RESTORE_DB"
  log "Remove:  docker compose --profile restore rm -sf db_restore"
else
  dc rm -sf "$RESTORE_SERVICE" >/dev/null 2>&1
  ok "Restore verified; restore server removed."
fi
