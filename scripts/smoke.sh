#!/bin/sh
# Smoke test through the gateway, using the root certificate. Run with: make smoke
# Checks: the gateway answers, each app path redirects to or serves its page, retired paths are 404, and HTTP redirects to HTTPS.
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
   && grep -q 'href="/tax-healthcare/"' "$page" && ! grep -q 'parts-db' "$page"; then
  ok "/ answers 200 with the portal page, links to the tax app, no parts-db (certificate trusted)"
else bad "/ -> $out (expected the portal page: if you still see the old one-line text, run make deploy)"; fi

out=$(req "$base/tax-healthcare"); code=${out%% *}
[ "$code" = 308 ] && ok "/tax-healthcare redirects (308) to /tax-healthcare/" || bad "/tax-healthcare -> $out"

out=$(req "$base/tax-healthcare/"); code=${out%% *}
case "$out" in
  200*|30[1237]*login*) ok "/tax-healthcare/ -> $out" ;;
  *) bad "/tax-healthcare/ expected its login page or a redirect to it -> $out" ;;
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
rm -f "${TMPDIR:-/tmp}"/smoke.$$
[ "$fail" = 0 ] && echo "SMOKE OK" || { echo "SMOKE FAILED"; exit 1; }
