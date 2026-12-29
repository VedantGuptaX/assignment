#!/usr/bin/env bash
# Common stuff for the scripts in this folder (sourced, not executed).
# pg_dump / psql run inside the containers, so nothing needs installing on the host.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

# Defaults must match docker-compose.yml.
POSTGRES_USER="${POSTGRES_USER:-hotel}"
POSTGRES_DB="${POSTGRES_DB:-hotel}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT_DIR/backups}"

log() { printf '\033[1;34m[%s]\033[0m %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
ok()  { printf '\033[1;32m[%s] OK\033[0m %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
die() { printf '\033[1;31m[%s] ERROR\033[0m %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; exit 1; }

command -v docker >/dev/null 2>&1 || die "docker is not installed or not on PATH"
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 ('docker compose') is required"

dc() { docker compose "$@"; }

# psql_exec <service> <database> [psql args...]   (SQL on stdin or via -c)
psql_exec() {
  local service=$1 database=$2
  shift 2
  dc exec -T "$service" psql -X -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$database" "$@"
}

require_running() {
  local service=$1
  if [[ -z "$(dc ps --status running -q "$service" 2>/dev/null)" ]]; then
    die "service '$service' is not running. Start it first: docker compose up -d"
  fi
}

# Probes over TCP: the image's first-boot init server is socket-only and gets
# restarted, so a socket probe could report "ready" too early.
wait_for_postgres() {
  local service=$1 tries=${2:-60}
  for ((i = 1; i <= tries; i++)); do
    if dc exec -T "$service" pg_isready -q -h 127.0.0.1 -U "$POSTGRES_USER" -d postgres >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  die "PostgreSQL in '$service' did not become ready within ${tries}s"
}

# Blocks until the migrate job has recorded every migration + seed file, so we
# never back up a half-initialised database.
wait_for_migrations() {
  local expected tries=90 applied
  expected=$(find db/migrations db/seed -maxdepth 1 -name '*.sql' | wc -l | tr -d ' ')
  for ((i = 1; i <= tries; i++)); do
    applied=$(psql_exec db "$POSTGRES_DB" -tA -c \
      "SELECT CASE WHEN to_regclass('public.schema_migrations') IS NULL THEN 0
                   ELSE (SELECT count(*) FROM schema_migrations) END" 2>/dev/null || echo 0)
    if [[ "$applied" -ge "$expected" ]]; then
      return 0
    fi
    sleep 1
  done
  die "migrations not complete ($applied/$expected applied). Check: docker compose logs migrate"
}

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

human_size() {
  local bytes
  bytes=$(wc -c <"$1" | tr -d ' ')
  awk -v b="$bytes" 'BEGIN { split("B KiB MiB GiB", u); i = 1; while (b >= 1024 && i < 4) { b /= 1024; i++ } printf "%.1f %s", b, u[i] }'
}
