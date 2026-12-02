# ADR 0012: The stale rootful Tax copy is retired (port 8889 closed)

Status: **Accepted and done** 2026-12-02 (owner ran every sudo step; this session gave the commands and checked)
Date: 2026-12-02
Builds on: ADR 0002 (closing the plain ports, G3), ADR 0005 (Phase U0 finding), ADR 0011 (the `podman0` bridge).

## Context
Since the rootless cut-over in October an old **rootful** copy of the Tax and Healthcare Tool kept running as a
system service: `tax-healthcare-tool.service` (Quadlet `/etc/containers/systemd/tax-healthcare-tool.container`),
plain HTTP on port 8889 on all interfaces, an enabled daily `tax-healthcare-tool-backup.timer`, data in
`/var/lib/tax-healthcare-tool` (3.2 MB), a secret file in `/etc/tax-healthcare-tool`. The live Tax tool is the
rootless one (database `taxtool`, data on `/u01`, reached through Caddy by container name). The gateway never used
8889. The old container was the only thing attached to the host bridge `podman0`, which `pasta` wrongly copied at
the boot of 2026-11-29 (ADR 0011).

Proof that it was unused (owner, sudo, counts only): the only rootful container was `tax-healthcare-tool-web`;
0 page requests to `/tax-healthcare/` in its log over the last ~6 weeks; 0 files of its data changed after
2026-10-20 (its own backups aside). Root's Podman held only the old Tax images, their untagged build leftovers and
two Python base images.

## Decision (owner, 2026-12-02)
- **No archive** of the old data: nothing of it was used since the cut-over.
- **Stop and delete in one session.**

## What was done (owner, admin login, sudo)
1. `systemctl disable --now tax-healthcare-tool-backup.timer`; `systemctl stop tax-healthcare-tool.service`;
   `rm /etc/containers/systemd/tax-healthcare-tool.container`; `systemctl daemon-reload`. Check: `8889 closed`, no
   rootful containers left.
2. `podman rm --ignore tax-healthcare-tool-web`; `podman rmi -a` (all of root's images; the service user's images
   are stored separately and were untouched); removed the two backup units and `/usr/local/sbin/tax-healthcare-tool-manage`;
   `systemctl daemon-reload && systemctl reset-failed`; `rm -r /var/lib/tax-healthcare-tool /etc/tax-healthcare-tool`.
3. `podman0` disappeared by itself (netavark removes the bridge when its last container goes). eMMC use 8.5 GB to
   7.8 GB.

## Evidence afterwards (read-only)
- On the server, listening TCP ports: 22, 80, 443, 8890; 8890 (rootless tax) is bound to loopback only.
- From the Mac: 8888, 8889, 8890 and 8891 refuse the connection. **G3 is complete.**
- No system unit or unit file named `tax-healthcare-tool*`; `/etc/containers/systemd/` holds only `users/`.
- All four rootless containers healthy; `make smoke` OK; `make status`: internet yes, default route yes.

## Consequences
- `make smoke` now also checks that 8888, 8889, 8890 and 8891 do not answer, so a plain port that reopens shows up.
- The optional host firewall in `docs/closing-plain-ports.md` is no longer needed (kept as a record).
- The Tax repo's own guide (`docs/podman-explained.md` sections 7 and 8) still describes the rootful copy; a Tax
  session should note that it is gone (its commands for the rootful setup no longer apply).
- Reboot after the removal (owner, 2026-12-02 12:39): nothing came back. Listening 22, 80, 443, 8890 (loopback);
  no `tax-healthcare-tool*` unit; no `podman0`; the ADR 0011 wait logged `IPv4 default route present after 61s`;
  `make status` internet yes; `make smoke` OK once all four containers were healthy (about a minute after boot; a run
  in the first minute fails on the apps still starting, not on the network).
