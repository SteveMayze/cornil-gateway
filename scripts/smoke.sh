#!/bin/sh
# Smoke test through the gateway, using the root certificate. Run with: make smoke
# Checks: the gateway answers, each app path redirects to or serves its page, retired paths are 404, HTTP redirects to HTTPS, and the old direct app ports (8888-8891) do not answer.
set -u
HOST="${HOST:-cornil.fritz.box}"
PORT="${HTTPS_PORT:-443}"
HTTP_PORT="${HTTP_PORT:-80}"
CERT="${CERT:-local/cornil-root.crt}"
[ -s "$CERT" ] || { echo "Missing $CERT: run 'make root-cert' first." >&2; exit 2; }
base="https://$HOST"; [ "$PORT" = 443 ] || base="$base:$PORT"
fail=0
ok()   { echo "  ok    $1"; }
bad()  { echo "  FAIL  $1"; fail=1; }

req() { curl -sS --max-time 10 --cacert "$CERT" -o "${TMPDIR:-/tmp}"/smoke.$$ -w '%{http_code} %{redirect_url}' "$@" 2>&1; }

echo "Gateway at $base"
out=$(req "$base/"); code=${out%% *}
page="${TMPDIR:-/tmp}"/smoke.$$
if [ "$code" = 200 ] && grep -q '<title>Cornil</title>' "$page" \
   && grep -q 'href="/tax-healthcare/"' "$page" && grep -q 'href="/part-db/"' "$page" && grep -q 'href="/part-import/"' "$page" && ! grep -q 'parts-db' "$page"; then
  ok "/ answers 200 with the portal page, links to the tax app, Part-DB and part-import, no parts-db (certificate trusted)"
else bad "/ -> $out (expected the portal page: if you still see the old one-line text, run make deploy)"; fi

out=$(req "$base/tax-healthcare"); code=${out%% *}
[ "$code" = 308 ] && ok "/tax-healthcare redirects (308) to /tax-healthcare/" || bad "/tax-healthcare -> $out"

out=$(req "$base/tax-healthcare/"); code=${out%% *}
case "$out" in
  200*|30[1237]*login*) ok "/tax-healthcare/ -> $out" ;;
  *) bad "/tax-healthcare/ expected its login page or a redirect to it -> $out" ;;
esac

out=$(req "$base/part-db"); code=${out%% *}
[ "$code" = 308 ] && ok "/part-db redirects (308) to /part-db/" || bad "/part-db -> $out (expected 308: run make deploy)"

# Until Part-DB's container runs, Caddy answers 502. Set PARTDB_PENDING=1 to report that without failing.
out=$(req "$base/part-db/"); code=${out%% *}
case "$out" in
  200*|30[1237]*/part-db/*) ok "/part-db/ -> $out" ;;
  502*) if [ "${PARTDB_PENDING:-0}" = 1 ]; then echo "  wait  /part-db/ -> 502 (Part-DB container not running yet; PARTDB_PENDING=1)"
        else bad "/part-db/ -> 502: Caddy cannot reach part-db-web (container down, or not on the gateway network)"; fi ;;
  *) bad "/part-db/ expected its start page or a redirect under /part-db/ -> $out" ;;
esac

out=$(req "$base/part-import"); code=${out%% *}
[ "$code" = 308 ] && ok "/part-import redirects (308) to /part-import/" || bad "/part-import -> $out (expected 308: run make deploy)"

# part-import (ADR 0013), like Part-DB above: PARTIMPORT_PENDING=1 accepts a 502 until its container runs.
out=$(req "$base/part-import/"); code=${out%% *}
case "$out" in
  200*|30[1237]*/part-import/*) ok "/part-import/ -> $out" ;;
  502*) if [ "${PARTIMPORT_PENDING:-0}" = 1 ]; then echo "  wait  /part-import/ -> 502 (part-import container not running yet; PARTIMPORT_PENDING=1)"
        else bad "/part-import/ -> 502: Caddy cannot reach part-import-web (container down, or not on the gateway network)"; fi ;;
  *) bad "/part-import/ expected its login page or a redirect under /part-import/ -> $out" ;;
esac

# parts-db was retired (ADR 0008): its old paths must be gone, not redirected or proxied.
for p in /parts-db /parts-db/; do
  out=$(req "$base$p"); code=${out%% *}
  [ "$code" = 404 ] && ok "$p is 404 (parts-db retired)" || bad "$p -> $out (expected 404: run make deploy)"
done

if [ "$HTTP_PORT" != "-" ]; then
  out=$(curl -sS --max-time 10 -o /dev/null -w '%{http_code} %{redirect_url}' "http://$HOST:$HTTP_PORT/" 2>&1)
  case "$out" in 30[1278]*https://*) ok "plain HTTP on $HTTP_PORT redirects to HTTPS" ;; *) bad "http://$HOST:$HTTP_PORT/ -> $out" ;; esac
fi
# The old direct app ports must not answer from the LAN (G3; 8889 closed by ADR 0012). The gateway is the only door.
for p in 8888 8889 8890 8891; do
  out=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "http://$HOST:$p/" 2>/dev/null)
  [ "$out" = 000 ] && ok "port $p does not answer (closed)" || bad "port $p answers (http $out): a plain-HTTP app port is open again"
done
rm -f "${TMPDIR:-/tmp}"/smoke.$$
[ "$fail" = 0 ] && echo "SMOKE OK" || { echo "SMOKE FAILED"; exit 1; }
