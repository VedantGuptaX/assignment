#!/bin/sh
# Minimal, idempotent migration runner (runs inside the `migrate` container).
#
# Applies db/migrations/*.sql, then db/seed/*.sql, in lexical order. Each file
# runs in its own transaction together with its schema_migrations record, so a
# file is either fully applied and recorded, or not at all. A file that was
# already applied is skipped; if its content changed since, we fail loudly
# instead of silently diverging.
#
# Connection settings come from the standard PG* environment variables.
set -eu

cd /db

psql_q() {
  psql -X -q -v ON_ERROR_STOP=1 "$@"
}

psql_q <<'SQL'
SET client_min_messages = warning;
CREATE TABLE IF NOT EXISTS schema_migrations (
  version    TEXT        PRIMARY KEY,
  checksum   TEXT        NOT NULL,
  applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
SQL

applied_count=0
for file in migrations/*.sql seed/*.sql; do
  [ -e "$file" ] || continue

  checksum=$(sha256sum "$file" | cut -d' ' -f1)
  recorded=$(echo "SELECT checksum FROM schema_migrations WHERE version = :'v';" \
    | psql_q -tA -v v="$file")

  if [ -n "$recorded" ]; then
    if [ "$recorded" != "$checksum" ]; then
      echo "migrate: $file was modified after it was applied (checksum mismatch)." >&2
      echo "migrate: add a new migration instead of editing an applied one." >&2
      exit 1
    fi
    echo "migrate: skip   $file (already applied)"
    continue
  fi

  echo "migrate: apply  $file"
  {
    cat "$file"
    printf '\nINSERT INTO schema_migrations (version, checksum) VALUES (:%s, :%s);\n' "'v'" "'c'"
  } | psql_q --single-transaction -v v="$file" -v c="$checksum"
  applied_count=$((applied_count + 1))
done

echo "migrate: done ($applied_count applied)"
