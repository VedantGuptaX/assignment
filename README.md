# DevOps Assessment – Terraform + Database Reliability

Terraform for an `Internet → ALB → ECS Fargate → RDS PostgreSQL` setup on AWS (dev and prod), and a local Postgres with migrations, seed data, an index for the report query, and backup/restore scripts.

No AWS account is needed. Terraform is checked with fmt / init / validate / plan, and the database part runs on Docker Compose.

## How to run it

Needs Terraform >= 1.5, Docker with Compose v2, and bash. No local psql/pg_dump needed (they run inside the containers).

**Terraform**

```bash
cd infra/envs/dev        # same for infra/envs/prod
terraform fmt -recursive -check ../..
terraform init
terraform validate
terraform plan -refresh=false
```

dev plans 46 resources, prod 61 (prod has 3 AZs, a NAT per AZ and flow logs).

**Database**

```bash
docker compose up -d     # postgres + a one-off "migrate" container that runs migrations and seed
./scripts/backup.sh
./scripts/restore.sh
./scripts/explain.sh     # optional: query plan + index benchmark
```

Plain `docker compose up` (foreground) works too; run the scripts from a second terminal once the `migrate` container prints `migrate: done`.

If port 5432 is already taken on your machine, copy `.env.example` to `.env` and change `POSTGRES_PORT`.

There's also a Makefile (`make up`, `make backup`, `make restore`, `make tf-all`, ...) if you prefer.

## Requirements checklist

| Requirement | Where |
|---|---|
| VPC with public + private subnets | `infra/modules/network` (public, private-app and private-data subnets in each AZ) |
| ALB / ECS / RDS security groups | `infra/modules/ecs/main.tf` (ALB, ECS), `infra/modules/rds/main.tf` (RDS) |
| ECS cluster, task definition, service | `infra/modules/ecs/main.tf` (nginx image as placeholder) |
| RDS PostgreSQL, private, only reachable from ECS | `infra/modules/rds/main.tf` |
| `modules/{network,ecs,rds}` + `envs/{dev,prod}` | `infra/` |
| Separate variables, tfvars, backend per env | `infra/envs/<env>/variables.tf`, `terraform.tfvars`, `backend.tf` |
| Separate sizing, backup retention, deletion protection | `infra/envs/<env>/terraform.tfvars` (table below) |
| GitHub Actions: fmt, init, validate, plan on PRs (optional part) | `.github/workflows/terraform.yml` |
| Plan shared in the PR | PR comment + workflow artifact + job summary (all three) |
| Docker Compose Postgres | `docker-compose.yml` |
| `hotel_bookings`, `booking_events` tables / SQL migrations | `db/migrations/V001__create_booking_tables.sql` |
| Seed: 100+ bookings, several cities/orgs/statuses, events for some | `db/seed/S001__seed_bookings_and_events.sql` (1000 bookings) |
| Index for the report query + explanation | `db/migrations/V002__index_city_created_at_report.sql`, [Indexing](#indexing) |
| `scripts/backup.sh` – timestamped dump | `scripts/backup.sh` |
| `scripts/restore.sh` – restore into a fresh local DB | `scripts/restore.sh` |
| How to check the restore worked | [Checking the restore](#checking-the-restore) |

## Infrastructure

```
Internet ──80/443──> ALB (public subnets)
                      │  container port only
                      v
                ECS Fargate service (private app subnets, no public IP)
                      │  5432 only                 └── 443 out via NAT (ECR, logs, secrets)
                      v
                RDS PostgreSQL (private data subnets, no route to the internet)
```

Security groups:

| SG | Inbound | Outbound |
|---|---|---|
| ALB | 80 (and 443 if a cert ARN is set) from anywhere | container port to the ECS SG |
| ECS | container port from the ALB SG only | 443 to internet (via NAT), 5432 inside the VPC |
| RDS | 5432 from the ECS SG only | nothing |

RDS has `publicly_accessible = false` and sits in subnets whose route table only has the local VPC route, so it can't be reached from outside even if an SG rule got changed by mistake. The parameter group also forces SSL.

Other things I put in because I'd expect them in a real setup:

- The DB password isn't in Terraform or state. `manage_master_user_password` lets RDS generate it in Secrets Manager. The task definition pulls username and password from that secret, and the execution role can read only that one secret.
- ECS: deployment circuit breaker with rollback, CPU-based autoscaling, CloudWatch logs with retention.
- RDS: encrypted gp3 with storage autoscaling, automated backups, final snapshot in prod, Performance Insights in prod.
- If `certificate_arn` is set, the ALB serves HTTPS and redirects 80 to 443.
- The default security group is emptied so nothing can use it by accident.

### dev vs prod

Each env is a separate root module. Both use the same modules, so only the values differ.

| | dev | prod |
|---|---|---|
| State | `s3://hotel-platform-tfstate-dev` | `s3://hotel-platform-tfstate-prod` (separate bucket) |
| AZs / NAT | 2 AZs, 1 shared NAT | 3 AZs, 1 NAT per AZ |
| ECS task | 256 CPU / 512 MB, 1–2 tasks | 1024 CPU / 2048 MB, 3–10 tasks |
| RDS | db.t4g.micro, single AZ, 20 GB | db.m7g.large, Multi-AZ, 100 GB |
| Backup retention | 1 day | 30 days |
| Deletion protection | off | on (RDS and ALB) |
| Final snapshot | skipped | yes |
| Logs / flow logs / Container Insights | 7 days / off / off | 90 days / on / on |

### Running plan without AWS

`backend.tf` in each env points to S3, which is what I'd use for real. To make `terraform init` and `plan` work without an AWS account, each env also has a `plan_only_override.tf`. Terraform merges `*_override.tf` files on top of the normal config, and this one swaps in a local backend and gives the AWS provider dummy credentials with its startup API calls disabled. I also avoided data sources that call AWS (the AZs are listed in tfvars), so the plan runs fully offline.

To deploy for real: delete `plan_only_override.tf`, export credentials, then run `terraform init -reconfigure`. The S3 backend uses `use_lockfile`, which needs Terraform 1.10 or newer.

### CI

`.github/workflows/terraform.yml` runs on PRs that touch `infra/`. It runs `fmt -check`, then `init`, `validate` and `plan -refresh=false` for dev and prod in parallel. The plan is posted as a PR comment (one per env, updated on each push), uploaded as an artifact, and written to the job summary.

By default it runs in the offline mode above. If the repo variable `AWS_PLAN_ROLE_ARN` is set, it assumes that role over OIDC, removes the override, and plans against the real state.

`.github/workflows/database.yml` runs shellcheck and the whole database flow on a GitHub runner (compose up, backup, restore, a corrupted-backup check, explain).

## Database

`docker compose up` starts:

- `db`: Postgres 16 on port 5432, with a named volume.
- `migrate`: waits for `db` to be healthy, runs `db/migrate.sh`, then exits.
- `db_restore` (only started by `restore.sh`): a second Postgres on port 5433 whose data dir is a tmpfs, so it starts empty every time.

`db/migrate.sh` is a small runner. It applies `db/migrations/*.sql` and then `db/seed/*.sql` in order, each file in its own transaction, and records them in `schema_migrations` with a checksum. Running it again does nothing. If an already-applied file is edited, it fails instead of silently skipping.

Changes I made to the suggested schema:

- `created_at` is `timestamptz` instead of `timestamp`, so the stored time isn't ambiguous and it compares cleanly with `NOW()`.
- CHECK constraints: city must be lower case (otherwise `'Delhi'` would be missed by `city = 'delhi'`), status must be one of the five known values, checkout must be after checkin, and amount can't be negative.
- `booking_events.booking_id` is a foreign key to `hotel_bookings`, with an index.

Seed data: 1000 bookings across 8 cities, 5 orgs, 40 hotels and 5 statuses (pending, confirmed, completed, cancelled, refunded), created over the last 90 days. About 70% of the bookings have events that match their status, for example `booking.created → payment.captured → booking.confirmed`, giving 2113 events with JSON payloads. The values are deterministic (hash of the row number), so everyone gets the same data.

## Indexing

Query:

```sql
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
```

Index:

```sql
CREATE INDEX hotel_bookings_city_created_at_idx
  ON hotel_bookings (city, created_at)
  INCLUDE (org_id, status, amount);
```

Why:

- `city` comes first because it's an equality filter, so all the delhi rows are next to each other in the index.
- `created_at` comes second because it's a range filter. Within delhi the entries are sorted by time, so Postgres jumps to "30 days ago" and reads forward. The other way round, `(created_at, city)`, it would read every city's last 30 days and throw most of them away.
- `org_id, status, amount` go in `INCLUDE`. They're the only other columns the query needs, so the index alone can answer it (index-only scan, no table reads). They're in `INCLUDE` rather than the key because nothing filters or sorts on them.

Other options I considered:

- Two separate indexes on `city` and `created_at`: Postgres would have to combine them and still read the table.
- A partial index on recent rows: doesn't work because `NOW()` keeps moving.
- BRIN on `created_at`: could help later on a very large append-only table, but it doesn't help the `city` filter.

`./scripts/explain.sh` shows the plan on the seed data, then builds a 500k-row copy in a scratch schema and runs the query with and without the index. My run on Postgres 16.4:

| | Plan | Buffers | Time |
|---|---|---|---|
| with index | Index Only Scan, Heap Fetches: 0 | 26 | ~0.6 ms |
| without | Parallel Seq Scan | 6928 | ~16.5 ms |

The scratch schema is dropped at the end. On a real table that's already taking writes I'd create the index with `CONCURRENTLY`.

## Backup and restore

`./scripts/backup.sh`:

1. Waits until the DB is up and all migrations and seed files are applied.
2. Saves a "manifest": for each table, the row count and an md5 over all its rows. It also covers the migration history, index and constraint definitions, and the sequence value.
3. Runs `pg_dump -Fc` into a `.partial` file, checks it with `pg_restore --list`, then renames it to `backups/hotel_<YYYYMMDDTHHMMSSZ>.dump`.
4. Writes a `.sha256` file, updates the `backups/latest.dump` symlink, and keeps the last 7 dumps (`BACKUP_KEEP`).

`./scripts/restore.sh [file]` (defaults to `backups/latest.dump`):

1. Checks the sha256 and refuses to continue if the file was changed or corrupted.
2. Recreates the `db_restore` container, so the restore goes into a completely new, empty Postgres. The main `db` isn't touched and doesn't even need to be running.
3. Runs `pg_restore --single-transaction --exit-on-error`, so the restore is all-or-nothing.
4. Recomputes the manifest on the restored DB and compares it with the one from backup time. Any difference makes the script exit non-zero.
5. Runs the report query on the restored DB.

### Checking the restore

The script does the check itself. A good run ends like this:

```
OK Checksum verified (sha256 b8890e7fd66b983a...)
OK pg_restore completed
    OBJECT                                 BACKUP   RESTORED  RESULT
    table:hotel_bookings                     1000       1000  match
    table:booking_events                     2113       2113  match
    table:schema_migrations                     3          3  match
    indexes:public                              5          5  match
    constraints:public                          8          8  match
    sequence:booking_events_id_seq           2113       2113  match
OK All objects match the backup (row counts + content hashes)
...report query output...
OK Restore verified. Restored server left running on localhost:5433 (db 'hotel').
```

`match` means the content hash is the same as well as the count, so every row came back exactly. The exit code is 0 on success.

To check by hand, compare the original and the restored copy:

```bash
Q="SELECT (SELECT count(*) FROM hotel_bookings) bookings,
          (SELECT count(*) FROM booking_events) events,
          (SELECT sum(amount) FROM hotel_bookings) total,
          (SELECT count(*) FROM pg_indexes WHERE schemaname='public') indexes;"
docker compose exec db         psql -U hotel -d hotel -c "$Q"
docker compose exec db_restore psql -U hotel -d hotel -c "$Q"   # should print the same row
```

You can also delete the original completely with `docker compose down -v` and run `./scripts/restore.sh` again. It still restores and verifies from the dump file alone.

Clean up everything with `docker compose --profile restore down -v`.

## Notes / what I'd add next

- On AWS, RDS automated backups (1 day dev, 30 days prod) give point-in-time recovery. Dumps like these would be extra, for long-term or cross-account copies.
- Not done here, but next on my list for prod: ACM certificate and Route 53 records, WAF on the ALB, VPC endpoints to cut NAT traffic, CloudWatch alarms, `prevent_destroy` on the prod database, and tflint/checkov in CI.
