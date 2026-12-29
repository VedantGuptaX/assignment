#!/usr/bin/env bash
# Show the report query's result and plan on the seeded data, then run the
# 500k-row with/without-index benchmark (in a scratch schema, cleaned up after).
#
# Usage: ./scripts/explain.sh [--quick]   (--quick skips the benchmark)

# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

require_running db
wait_for_postgres db
wait_for_migrations

log "Report query + plan on seeded data"
psql_exec db "$POSTGRES_DB" -P pager=off <db/queries/delhi_last_30_days.sql

if [[ "${1:-}" != "--quick" ]]; then
  log "Benchmark: 500,000 rows, with vs without the index (takes ~10-30s)"
  psql_exec db "$POSTGRES_DB" -P pager=off <db/queries/index_benchmark.sql
fi
