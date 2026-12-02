# ADR 0011: Containers wait for an IPv4 default route at boot

Status: **Accepted** 2026-12-02 (owner chose option A). Built, deployed, and proven by a reboot the same day (see "Proof").
Date: 2026-12-02
Builds on: ADR 0001 (rootless Caddy), ADR 0005 (shared platform: `db` network, `postgres`).

## Context
On 2026-12-02 Part-DB's info providers (Reichelt) failed with `Could not resolve host`. Diagnosis (read-only,
from the Part-DB side, then confirmed here):

- **No container on the `gateway` and `db` networks could reach the internet** (`caddy`, `postgres`,
  `tax-healthcare-tool-web`, `part-db-web`): public name lookups failed and a TCP connection to a public address
  failed "after 0 ms". Lookups of other containers worked.
- Rootless Podman 5.4.2 with netavark and `pasta`. All containers of the service user on bridge networks share
  **one** network namespace, connected to the outside by **one** `pasta` process. `pasta` copies the host's
  addresses and routes **once, when it starts**.
- Boot of 2026-11-29 (seconds after power-on): NetworkManager up at 13.5 s; `NetworkManager-wait-online` **timed
  out** at 73.5 s (result `exit-code`; the Wi-Fi had no IPv4 lease yet); `network-online.target` counted as reached
  anyway (it only orders after wait-online); `caddy` and `postgres` started at 74.9 s; the shared `pasta` at 75.4 s.
- With `wlan0` still without IPv4, `pasta` took the only other interface with an IPv4 address as its template: the
  **rootful** Podman bridge `podman0` (used by the stale rootful Tax copy). The namespace got an interface named
  `podman0`, that bridge's `/16`, and **no default route**. Side effect: the user's `podman` network (bridge name
  `podman0`) could not be used at all (`bridge interface podman0 already exists but is a Tun interface`).
- Quadlet's own `podman-user-wait-network-online.service` did not help: it waits for `network-online.target`,
  which was "reached" although the wait behind it had failed.
- Nothing of the gateway lost anything: Caddy uses only its internal CA (renewals ran); restic runs with its own
  per-container `pasta` (last snapshot 2026-11-30; later runs skipped because the NAS was off); automatic image
  updates are off. Only outbound features of the apps were affected.

**Immediate repair, 2026-12-02 11:49 (owner's go):** stopped `part-db-web`, `tax-healthcare-tool`, `caddy`,
`postgres`; the old `pasta` exited; started them again, database first. Afterwards the namespace has
`default via … dev wlan0`, pasta's interface is named `wlan0`, every container resolves a public name, `caddy` and
`part-db-web` fetch `https://example.com/` (HTTP 200), the `podman` network works again, `make smoke` OK. Downtime
about one minute (Part-DB took about a minute more to turn healthy).

## Options considered
- **A. A user unit that waits for the route (chosen).** No sudo, lives in this repository, exact about what is
  needed (a default route, not "NetworkManager thinks it is online").
- **B. `ipv4.may-fail=no` on the Wi-Fi connection plus a longer wait-online timeout (sudo, owner's step).** Not
  chosen. On its own it is not enough: wait-online already timed out once, and `network-online.target` is reached
  even when it fails.
- Pinning pasta's interface (`pasta_options` with `-i wlan0`) does not help: pasta would still copy no route if the
  interface has none at start.

## Decision
1. New user unit `wait-for-default-route.service` (template `ansible/templates/wait-for-default-route.service.j2`,
   installed to `~/.config/systemd/user/` by both `make deploy` and `make pg-deploy` through
   `ansible/tasks/default-route-wait.yml`). A oneshot that checks `ip -4 route show default` once a second, for up to
   `default_route_wait_seconds` (default 300), and then **exits 0 either way**: if the network does not come up the
   apps still start and stay usable on the home network, only without internet; `make status` then says so.
2. `gateway.network` and `db.network` get `[Unit] Wants=` and `After=wait-for-default-route.service`. Every container
   on these networks already `Requires=` and starts `After=` its network's unit, so **all** of them wait, including
   the app containers whose units live in other repositories, without changing those repositories. The first
   container, and so `pasta`, starts only after the route exists.
3. A deploy of this change only reloads systemd; no container restarts (the container units are unchanged).
4. `make status` reports `containers reach the internet: yes/NO` (a lookup of `internet_check_name`, default
   `example.com`, from inside `caddy`), whether the shared namespace has a default route, and what the wait unit
   logged at the last boot. Recovery steps: `docs/recovery.md` section 8.
5. Side fix found while rehearsing: `postgres-deploy.yml` created `/u01/data/backups/postgres` with mode 0750, while
   `pg-backup-deploy.yml` sets 0700 (the live mode). Aligned to 0700 so `make pg-deploy` no longer loosens it.

## Consequences
- After a boot without network for more than 5 minutes the problem returns until all containers are restarted
  (`docs/recovery.md` 8). `make status` shows it.
- A route that disappears and comes back later (Wi-Fi reconnect) should not need a restart (expected, not tested): pasta keeps its own
  default route and forwards through the host's sockets, which follow the host's current routes.
- *Update 2026-12-02 (ADR 0012):* the rootful Tax copy is removed and the host bridge `podman0` is gone, so a slow
  boot can no longer make `pasta` copy that bridge. The wait unit stays: without it the namespace would still get no
  default route.
- Underlying causes left alone, owner's decisions: the server is on Wi-Fi (slow DHCP at boot; a cable would make
  this rare), and the rootful `podman0` bridge of the stale Tax copy (closing it: `docs/closing-plain-ports.md`).
  Why DHCP took more than 60 s was not investigated: the service user cannot read the system journal
  (`sudo journalctl -b -u NetworkManager` would show it).

## Proof
- Tests on the real rendered files (`make test`, section 2a): both network units carry the dependency in `[Unit]`;
  the rendered `ExecStart` is run with a stand-in `ip`: it returns at once with a route, and gives up after the
  limit and still exits 0 without one.
- On the server: the Quadlet generator passes the dependency into `gateway-network.service` and
  `db-network.service` (`make quadlet-dryrun`); `systemd-analyze --user verify` accepts the unit.
- **Reboot test, 2026-12-02 12:09 (owner rebooted):** the wait unit logged `IPv4 default route present after 67s`.
  Timeline (seconds after power-on): `NetworkManager-wait-online` timed out again (`exit-code`), `network-online.target`
  73.0, wait unit done 82.2, `gateway-network`/`db-network` 83.0, the one `pasta` 83, `caddy` 84.1, `postgres` 84.4.
  So without this unit the containers would again have started without a route: the DHCP lease over Wi-Fi takes
  longer than wait-online's 60 s at **every** boot seen so far. After the boot: the namespace has
  `default via … dev wlan0` and pasta's interface is `wlan0`; all four containers resolve a public name; `caddy` and
  `part-db-web` fetch `https://example.com/` (HTTP 200); the `podman` network works; `make status` reports `yes`,
  `yes` and the log line; `make smoke` OK.
