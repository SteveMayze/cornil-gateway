# ADR 0013: part-import web app served at /part-import/

Status: **Accepted** 2026-12-10 (route live; the app itself follows in the fork's PI9)
Date: 2026-12-10
Builds on: ADR 0004 (portal page), ADR 0010 (the Part-DB route, whose pattern this follows)

## Context
The Part-DB fork adds **part-import**, a small web app that turns supplier invoices (PDF, or order exports) into
parts in Part-DB through Part-DB's REST API. It is a separate application: its own rootless container
`part-import-web`, port 8000 inside the container, network `gateway` only, no published port, its own login and
cookie (limited to the path `/part-import/`). It reaches Part-DB directly over the `gateway` network.

## Decision
1. **Route.** `redir /part-import /part-import/ 308` and `handle_path /part-import/*` to
   `partimport_upstream: part-import-web:8000`, with `header_up X-Forwarded-Prefix /part-import`. `handle_path` strips
   the prefix and the app rebuilds its URLs from the header; `header_up` replaces any value a client sends.
2. **Upload limit: 25 MB** (`request_body { max_size 25MB }`, which Caddy reads as 25,000,000 bytes), on this route
   only. Anything larger gets a 413 answer. Caddy passes an upload on while it is still arriving, so the app may see
   the beginning of one that is too large, never all of it.
3. **Portal entry** "Part import". It replaces the commented example of a third app.
4. **Smoke test.** A 502 on `/part-import/` counts as "waiting" only with `PARTIMPORT_PENDING=1`.

## Not needed
part-import keeps no data, so: no database or role (`make pg-create-app` is not run), no Podman secret in this
repository, no change to `restic_backup_paths`, no change to the nightly dump.

## Deploy timing (owner decision 2026-12-10)
Deploy the route now, before the app exists. Until the Part-DB fork's phase PI9 starts the container,
`/part-import/` answers 502 and the portal link does not work yet. The owner ran `make deploy` on 2026-12-10.

## Verified 2026-12-10
- Live, before any change: `/part-import`, `/part-import/` and `/part-import/healthz` are 404.
- All tests pass on the real rendered Caddyfile with the pinned Caddy 2.11.2 and with 2.11.7: 308 redirect, prefix
  stripped, exactly one `X-Forwarded-Prefix`, a client-sent `/evil` replaced, `/part-import-other` 404, an upload of
  25,000,000 bytes arrives complete, one byte more is 413 (with or without a declared size), the same upload still
  reaches Part-DB.
- After the deploy, the owner's `PARTIMPORT_PENDING=1 make smoke`: `SMOKE OK`; `/part-import` 308, `/part-import/` 502
  (expected), `/part-db/` and `/tax-healthcare/` answer as before.
- Removing the `max_size` line or the `header_up` line makes tests fail.

## Not verified
- part-import itself behind the proxy: after PI9, `make smoke` **without** `PARTIMPORT_PENDING` must pass.
