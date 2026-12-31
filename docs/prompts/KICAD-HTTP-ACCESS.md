# KiCad access to Part-DB: trusted HTTPS or plain HTTP? (phase K0, research only)

**Nothing is changed in this phase**, in any repository, on the server or on any computer. Start the session in `cornil-gateway`, on the MacBook, with:

    Read CLAUDE.md, then do phase K0 of docs/prompts/KICAD-HTTP-ACCESS.md.
    KiCad on this Mac is version <x.y.z>. The Part-DB fork is checked out at <path>.

## The question

KiCad reads parts from Part-DB's KiCad API at `https://cornil.fritz.box/part-db/en/kicad-api/`. Caddy signs this site with its own certificate authority (`tls internal`), which KiCad does not trust by default. On the Windows PC it works since the owner imported a certificate. The owner first expected that import to be short-lived; it is not (see point 2 below). What remains open is the MacBook.

Can this one API be offered over plain `http://` instead, what would that expose, and is it worth it compared with making KiCad trust the certificate? The server is in a private home network and is not reachable from the internet. The owner knows that the API token would then travel in plain text, and wants the impact assessed **before** deciding.

## Rules for this phase

- `CLAUDE.md` applies in full: secrets and privacy, scrubbed output, plain language.
- Allowed: reading files, web documentation, `make status`, `make smoke`, other read-only commands on the server as the service user, and `curl` `GET`/`HEAD` requests to `cornil.fritz.box` **without a token**.
- Also allowed: a throw-away Caddy on the Mac, on high ports, with all its files in a temporary folder outside both repositories, to test how a configuration behaves (as `scripts/test.sh` does). Keep `skip_install_trust` in it and never run `caddy trust`. Stop it and remove the folder afterwards.
- Not allowed: editing, creating or committing files in a repository; `make deploy`, `make root-cert` or any other target that writes; restarts or reloads; `sudo`; changing trust stores, KiCad settings, firewall or router; creating, changing or using API tokens.
- The Part-DB fork is **strictly read-only**. Read its `CLAUDE.md` first: that fork is public, and upstream code is not changed there. Do not open anything in its `local/` folder; it can hold a real token.
- Never print a token or read a `*.key` file. Certificates (`*.crt`) may be read.
- If a check needs a change, a token or another computer, do not do it. Give the owner the exact command, say what it does and what normal output looks like, and list the point as "not verified".
- Mark every finding as **verified** (with file and line, command or link) or **assumed**.

## Already known (first look on 2026-12-30/31; confirm briefly)

**Gateway**
1. `local/cornil-root.crt` is Caddy's **root** certificate and is valid until **2036-08-27**. `docs/trust-root-cert.md` explains how to install it on macOS and Windows.
2. With default settings, Caddy's intermediate certificate is valid for 7 days and the server certificate for about 12 hours. Caddy renews both by itself. A device that trusts the root is not affected; a device where one of these two was imported stops working soon. **Checked on 2026-12-31: the Windows PC has the right one.** The root in its "Local Machine" store has the same SHA-1 thumbprint as `local/cornil-root.crt`, and KiCad works there with it.
3. The January 2026 experiment used a different root with the same name. Only the fingerprint tells them apart.
4. `Caddyfile.j2` has one site, `cornil.fritz.box`, with no `log` directive and no HSTS. Port 80 only redirects to HTTPS. `scripts/test.sh` and `scripts/smoke.sh` check that redirect.

**Part-DB**

5. The owner created a read-only Part-DB user `kicad` that may create API tokens. The Windows PC uses its own token. The MacBook gets a separate one, so each can be revoked alone.
6. `ApiTokenAuthenticator` is registered on the `main` firewall in `config/packages/security.yaml`, which has no path restriction. So a token read from the network probably works for **all of Part-DB** at the normal HTTPS address, within its scope and the user's permissions.
7. The invoice PDFs are private attachments. `AttachmentFileController.php` serves them only with the permission `attachments.show_private`, which the read-only preset in `PermissionPresetsHelper.php` does not grant. Whether `kicad` has it directly or through a group is for the owner to check.
8. `KiCadHelper.php` builds "Part-DB URL" and datasheet links as absolute addresses from the current request. Over HTTP they may become `http://` links, and KiCad may store them in schematics.
9. Upstream documents this case in `docs/usage/eda_integration.md`: HTTP on a local network, a publicly trusted certificate, or adding the certificate to the computer's trust store.

## What to find out

### 1. Can KiCad simply trust the root certificate? (do this first)
- **How does KiCad check certificates on macOS**, in the owner's version? Look at KiCad's source (`common/kicad_curl/`), documentation and issue tracker, and at the installed app (which libcurl and TLS library it loads, and any certificate bundle inside it). Does it use the Keychain, a bundle of its own, or an environment variable? Does the **login** or the **System** keychain matter?
- If it uses a bundle inside the app: is there a supported way to add a certificate, and does a KiCad update overwrite it?
- Windows is settled (point 2). Only note whether a KiCad update could change it.
- Is the root in `local/cornil-root.crt` the one the live server uses? Verify the live connection against that file.
- Is it already trusted on this Mac? (Read-only look at the keychains, by fingerprint.)
- Give the owner a short manual test for the MacBook: install the root following `docs/trust-root-cert.md`, restart KiCad, use the existing `https://` address. Say what success and failure look like.

### 2. Is HTTP technically possible?
- What does `http://cornil.fritz.box/part-db/en/kicad-api/v1/` answer today?
- How would Caddy serve only this path over HTTP and keep redirecting everything else to HTTPS? Compare port 80 with a separate port. Check how an explicit `http://` site interacts with Caddy's automatic redirects. Show the configuration as a **sketch in the report only**.
- Which exact paths cover what KiCad calls (`/v1/`, `categories.json`, `parts/category/*.json`, `parts/*.json`) and nothing more? Can it be limited to `GET`/`HEAD` and to home-network addresses? Does Caddy, running in rootless Podman, see the real client address?
- Does Part-DB work behind it: `X-Forwarded-Proto`, `X-Forwarded-Prefix`, `TRUSTED_HOSTS`, `DEFAULT_URI`, and the links from point 8?
- Does KiCad accept an `http://` `root_url`? Any warning, or a planned removal?

### 3. Impact of HTTP
- **Who could read the token?** Consider home Wi-Fi, wired network, guests and guest network, smart-home devices, a compromised computer, the MacBook in other networks, and VPN access. Say how realistic each is.
- **What could they do with it?** Take the `kicad` user with a read-only token as the normal case: parts, prices, suppliers, projects, attachments. Compare briefly with a token of a wider scope. Can a read-only token create further tokens?
- **What can still be reduced?** The smallest set of permissions the KiCad API needs (from `KiCadApiController.php` and `KiCadHelper.php`), an expiry date, and removing the right to manage tokens once both tokens exist.
- Do the `access_control` rules cover the KiCad API at its real address with the language prefix (`/en/kicad-api`)? The rule is written as `^/kicad-api`. If it does not match, which checks remain?
- Can someone on the network change the answers, for example datasheet links or part data?
- Confirm that no password, session cookie or other app (Tax & Healthcare, part-import) would use HTTP.
- Would Caddy or Part-DB write the `Authorization` header to a log, also on errors?
- What must be maintained: this repository's tests, Part-DB upgrades, future apps, a later single sign-on or HSTS?

### 4. Compare the options
| | Option |
|---|---|
| A | HTTPS as today; KiCad trusts Caddy's **root** certificate on both computers |
| B | HTTP for the KiCad API path only, on port 80 |
| C | HTTP for the KiCad API path only, on a separate port |
| D | HTTP for all of Part-DB (for comparison only: also exposes passwords and sessions) |
| E | HTTPS with a publicly trusted certificate (own domain, DNS challenge; the server stays private) |

For each: does it work on both computers, effort now, upkeep, what is exposed, which files change, how to undo it. Add another option only if it is clearly better.

## Report

Give the report in the session. Do not save it to a file unless the owner asks.

1. **Answer in five sentences or fewer**: does option A work on the MacBook, is HTTP possible, what does it expose, what do you recommend and why.
2. The comparison table.
3. The worst realistic case with the `kicad` user and a read-only token.
4. Findings for sections 1 to 3, each verified or assumed, with evidence.
5. What the owner must check or decide, with exact commands.
6. The next steps for the recommended option, as an outline: files, tests, how to undo it, and the ADR to write after the decision.

Recommend what the evidence supports, whichever option that is. Then **stop** and wait for the owner's decision.
