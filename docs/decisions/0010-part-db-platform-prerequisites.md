# ADR 0010: Platform prerequisites for Part-DB (route, database, backups)

Status: **Accepted** 2026-11-30 (owner decision on deploy timing; database created, route built but not deployed)
Date: 2026-11-30
Builds on: ADR 0009 (address `/part-db/`), ADR 0008 (Part-DB uses its own internal names), ADR 0005 and 0007.

## Context
Part-DB (Symfony, official image with Apache on port 80) replaces the retired parts-db. Its plan, phase P4, asks
this repository for a database, a route under `/part-db/`, the value for `TRUSTED_PROXIES`, and a backup path.
Part-DB's migrations run `CREATE COLLATION numeric (provider = icu, locale = 'en-u-kn-true')`, so the role must be
allowed to create objects in schema `public` and the server must have ICU collations.

## Decision
1. **Database.** `make pg-create-app APP=partdb` was run on 2026-11-30: role `partdb` (login, not a superuser),
   database `partdb` owned by it, Podman secret `partdb-db-password` (generated on the server, never shown).
   `pg-create-app.yml` now also runs a **migration probe** for every app: as the app's role, inside a transaction
   that is rolled back, it creates a table and an ICU collation in `public` and prints `PROBE_OK <ICU count>`.
2. **Route.** `redir /part-db /part-db/ 308` and `handle_path /part-db/*` to `partdb_upstream: part-db-web:80`, with
   `header_up X-Forwarded-Prefix /part-db` because `handle_path` strips the prefix and Symfony rebuilds its URLs from
   that header. `header_up` replaces any value a client sends, so the prefix cannot be injected from outside. Portal
   entry "Part-DB". `/parts-db` stays 404 (ADR 0009).
3. **`TRUSTED_PROXIES` for Part-DB: `private_ranges`.** The `gateway` network has **no fixed subnet**
   (`gateway.network.j2` sets only the name), so there is no single subnet to give. Fixing one would mean recreating
   the network under the running Caddy and Tax tool, which is not worth it here. `private_ranges` is safe because
   Part-DB publishes no port and is reachable only through Caddy. Symfony must also trust `x-forwarded-prefix` in
   `TRUSTED_HEADERS` (it is in Symfony's default list; check if Part-DB overrides it).
4. **Backups.** `/u01/data/part-db/backups` is in the default `restic_backup_paths`. The nightly `pg_dump` already
   covers `partdb` (it dumps every database except `drill_*`, `*_old_*`, `*_restoring_*`). **Caution:** Podman will
   not mount a folder that does not exist, and then every restic run fails. The owner adds the path to
   `local/vars.yml` and runs `make restic-deploy` only **after** Part-DB has created that folder (P5).
5. **Deploy timing (owner decision 2026-11-30):** the route is merged but `make deploy` runs only after Part-DB's
   phase P5 reports a healthy container. Until then `/part-db/` stays 404 and the portal shows no dead link.

## Verified 2026-11-30
- `make pg-create-app APP=partdb` (check mode first, then real): 3 changes (secret, role, database); summary showed
  schema `public` owned by `pg_database_owner`, 871 ICU collations, `PROBE_OK 872` (the probe's own collation
  counted inside the transaction). Second run: `changed=0`. Afterwards 0 tables and 0 probe collations in `partdb`.
- `make pg-status`: database `partdb / partdb`, role `partdb / f / t`, secret name `partdb-db-password` listed.
- `make test` passes, with new checks on the real rendered Caddyfile in front of stand-in apps: `/part-db` 308,
  prefix stripped, exactly one `X-Forwarded-Prefix: /part-db`, a client-sent `/evil` replaced, `/part-db-other` 404,
  the tax route receives no `X-Forwarded-Prefix`, portal links to `/part-db/`, restic mounts the new path read-only.
  Removing the `header_up` line makes two checks fail (the tests catch it).

## Not verified
- Part-DB itself under the sub-path (needs its container; P5).
- `make smoke` against the live gateway for `/part-db/` (after deploy; set `PARTDB_PENDING=1` to accept 502 while
  the container is not yet running).

## Consequences
- `pg-restore-drill.sh` still reports `DRILL_OK` for a dump with 0 tables (follow-up 2 in
  `docs/prompts/CLOSEOUT-2026-11-29.md`); `partdb` dumps are empty until P5, and P5 checks the table count by hand.
