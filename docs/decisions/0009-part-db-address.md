# ADR 0009: Part-DB is served at /part-db/

Status: **Accepted** 2026-11-30 (owner decision; documentation only, nothing deployed)
Date: 2026-11-30
Supersedes: ADR 0008, decision point 2, **only the address** (`/parts-db/` reused for Part-DB). The rest of point 2 (Part-DB uses its own internal names) and the rest of ADR 0008 stay in force.

## Context
ADR 0008 retired the self-written parts-db and recorded that its replacement, Part-DB, would reuse the address `/parts-db/`. In the Part-DB repository (fork, its ADR 0004) the owner later chose the address `/part-db/`, which matches the upstream project's name. Nothing had been built or deployed here for the reuse: no route, upstream variable, portal entry or test.

## Decision
1. **Address.** Part-DB is served at **`/part-db/`**. The route, upstream variable, portal entry and tests come with the step that puts Part-DB behind the gateway (Part-DB plan, part B), not with this ADR.
2. **Old address stays retired.** `/parts-db`, `/parts-db/` and anything below keep answering **404**. No redirect to `/part-db/` (owner decision 2026-11-30: the old app was not in use, so there are no bookmarks to keep working).
3. **Internal names unchanged from ADR 0008.** Part-DB still uses its own names for container, database, role, secret and folders, not `parts-db-web`, `partsdb` or `/u01/data/parts-db`.

## Verified 2026-11-30 (read-only)
- The live Caddyfile on the server mentions neither `parts-db` nor `part-db` (line counts 0).
- From the Mac over HTTPS: `/parts-db`, `/parts-db/`, `/parts-db/x`, `/part-db` and `/part-db/` all answer 404.
- `make check` passes; its Caddy tests still require 404 for `/parts-db`, `/parts-db/` and `/parts-db/parts/`.

## Consequences
- Part B adds `/part-db/` with its own tests. The 404 tests for `/parts-db` in `scripts/test.sh` and `scripts/smoke.sh` stay, so a later change cannot reopen the old address by accident.
- Whether Part-DB works under a sub-path is still not verified (as in ADR 0008); part B has to prove it.
