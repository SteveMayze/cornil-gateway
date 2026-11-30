# ADR 0008: parts-db retired, replaced by Part-DB

Status: **Accepted** 2026-11-30 (owner decision; deployed and verified as reported below). **Superseded in part** 2026-11-30 by ADR 0009: the address reuse in point 2 (Part-DB is served at `/part-db/`, and `/parts-db/` stays 404).
Date: 2026-11-30
Supersedes: the parts-db parts of ADR 0003 (the upstream `parts-db-web:8000` and its rollback value). ADR 0003 stays as history.

## Context
The owner replaces the self-written parts-db with Part-DB (an existing open-source parts inventory). The old app was retired in the Part-DB plan, phase P2 (parts-db repository, now archived). This repository owned the old app's route, portal entry, offsite backup path and its database, role and password secret on the shared PostgreSQL.

## Decision
1. **Route and portal.** The `/parts-db` redirect and `handle_path` block, the variable `partsdb_upstream` and the "Parts DB" portal entry are removed. `/parts-db`, `/parts-db/` and anything below now return 404. For the record, the removed values were `partsdb_upstream: parts-db-web:8000` (ADR 0003) and, before that, `host.containers.internal:8888` (ADR 0001); neither is a rollback any more, because the app no longer exists.
2. **Path reused later.** The owner chose to reuse the address `/parts-db/` for Part-DB when it is put behind the gateway (a separate step with its own route, upstream variable, portal entry and tests). To avoid confusion in logs, dumps and backups, Part-DB uses its **own internal names** (container, database, role, secret, folders), not `parts-db-web`, `partsdb` or `/u01/data/parts-db`. Whether Part-DB works under a sub-path is not verified yet.
   - *Superseded in part by ADR 0009 (2026-11-30): Part-DB is served at `/part-db/`, not `/parts-db/`; `/parts-db/` stays 404. The own-internal-names rule above still applies.*
3. **Backups.** `/u01/data/parts-db/backups` is removed from the default `restic_backup_paths`; the owner removed it from `local/vars.yml`, and the live `restic-backup.service` mounts only `/u01/data/backups` and `/u01/data/tax-healthcare-tool/backups`. `make pg-restore-drill` without `DB=` now drills `taxtool` only.
4. **Database.** Dropped by the owner as the superuser via `podman exec` (this repository's playbooks never drop anything), after the old container was stopped and no session was connected: `DROP DATABASE partsdb; DROP ROLE partsdb;`. A last dump was taken first. The Podman secret `partsdb-db-password` was removed by the Part-DB session. The owner then deleted the old dump folder `/u01/data/backups/postgres/partsdb` (14 dumps). Copies remain only in the restic snapshots on the NAS until restic's retention (7 daily, 5 weekly, 12 monthly) ages them out.

## Verified 2026-11-30
- `make check`: all tests pass; they exercise the real rendered Caddyfile with Caddy (`/parts-db`, `/parts-db/`, `/parts-db/parts/` are 404; the portal has no parts-db link).
- `make deploy`, then `make smoke`: SMOKE OK (portal without parts-db, `/parts-db` and `/parts-db/` 404, tax app reaches its login page, HTTP redirects to HTTPS).
- Before the drop, read-only: `parts-db-web.service` inactive, no `parts-db*` unit file or container, no session on `partsdb` in `pg_stat_activity`.
- From the Mac: ports 8888 (old rootful parts-db) and 8891 (old rootless parts-db) refuse connections. The open item from ADR 0003 (close 8891) is resolved.
- The live `restic-backup.service` mounts only `/u01/data/backups` and `/u01/data/tax-healthcare-tool/backups`; `/u01/data/parts-db` no longer exists.
- `make pg-status` after the drop: databases `postgres` and `taxtool`, roles `postgres` and `taxtool`, secrets without `partsdb-db-password`; PostgreSQL healthy, no published ports.

## Consequences
- `pg-dump.sh` thins out dumps only for databases that still exist; a dropped database's dump folder would stay frozen. Here it was deleted by hand, so nothing is left behind.
- Adding Part-DB behind the gateway follows the README section "The portal page" (route, upstream variable, portal entry) and, if it uses the shared PostgreSQL, `make pg-create-app APP=<its own name>`.
