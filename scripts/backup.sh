#!/usr/bin/env bash
# Create a timestamped, verified logical backup of the local database.
#
# Usage: ./scripts/backup.sh
#
# Produces, in $BACKUP_DIR (default ./backups):
#   <db>_<UTC timestamp>.dump           pg_dump custom format (compressed)
#   <db>_<UTC timestamp>.dump.sha256    checksum, verified again before restore
#   <db>_<UTC timestamp>.dump.manifest  row counts + content hashes, compared
#                                       against the restored database
#   latest.dump -> newest dump          symlink used by restore.sh by default
#
# Env: BACKUP_DIR, BACKUP_KEEP (number of dumps to keep, default 7).

# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

BACKUP_KEEP="${BACKUP_KEEP:-7}"

require_running db
wait_for_postgres db
wait_for_migrations

mkdir -p "$BACKUP_DIR"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
dump="$BACKUP_DIR/${POSTGRES_DB}_${timestamp}.dump"
partial="$dump.partial"
trap 'rm -f "$partial" "$partial.toc"' EXIT

# 1. Fingerprint the data first (local DB has no concurrent writers, so this
#    matches what pg_dump captures a moment later).
log "Fingerprinting database '$POSTGRES_DB'"
psql_exec db "$POSTGRES_DB" -tA -F '|' <db/verify/fingerprint.sql >"$dump.manifest"

# 2. Dump to a .partial file so a failed or interrupted run never leaves a
#    truncated file that looks like a valid backup.
log "Dumping '$POSTGRES_DB' (pg_dump --format=custom)"
dc exec -T db pg_dump \
  --username="$POSTGRES_USER" \
  --dbname="$POSTGRES_DB" \
  --format=custom \
  --compress=6 \
  --no-owner \
  --no-privileges \
  >"$partial"

# 3. Prove the archive is readable and contains the data we care about.
dc exec -T db pg_restore --list <"$partial" >"$partial.toc" \
  || die "pg_restore cannot read the archive; backup is corrupt"
for table in hotel_bookings booking_events schema_migrations; do
  grep -q "TABLE DATA public ${table} " "$partial.toc" \
    || die "archive is missing data for table '$table'"
done

mv "$partial" "$dump"
printf '%s  %s\n' "$(sha256_file "$dump")" "$(basename "$dump")" >"$dump.sha256"
ln -sfn "$(basename "$dump")" "$BACKUP_DIR/latest.dump"

# 4. Retention: keep the newest $BACKUP_KEEP dumps.
pruned=0
while IFS= read -r old; do
  rm -f "$old" "$old.sha256" "$old.manifest"
  pruned=$((pruned + 1))
done < <(find "$BACKUP_DIR" -maxdepth 1 -name "${POSTGRES_DB}_*.dump" -type f | sort -r | tail -n "+$((BACKUP_KEEP + 1))")

ok "Backup written: ${dump#"$ROOT_DIR"/} ($(human_size "$dump"))"
log "Contents (object|rows|md5):"
sed 's/^/    /' "$dump.manifest" >&2
[[ $pruned -gt 0 ]] && log "Pruned $pruned old backup(s) (BACKUP_KEEP=$BACKUP_KEEP)"

# stdout: the path, for scripting (e.g. ./scripts/restore.sh "$(./scripts/backup.sh)")
echo "$dump"
