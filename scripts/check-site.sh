#!/bin/bash
# Checks that the website's address works: the DNS record, HTTPS, and that the page is Talkeo's.
# Usage: scripts/check-site.sh [address]
host=${1:-talkeo.chiranjibi.me}; domain=${host#*.}; failed=0
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; echo "      $2"; failed=1; }

ns=$(dig +short +time=3 +tries=2 NS "$domain" | head -1)
value=$(dig +short +time=3 +tries=2 CNAME "$host" "@${ns:-1.1.1.1}" | head -1)
if [[ $value == *vercel* ]]; then pass "Record saved: $host -> $value"
elif [[ -n $value ]]; then fail "Record points to $value" "It should point to Vercel."
else fail "No CNAME record at $ns" "In Namecheap, check the row is saved: Host 'talkeo', without the domain after it."
  wrong=$(dig +short +time=3 +tries=2 CNAME "$host.$domain" "@${ns:-1.1.1.1}" | head -1)
  [[ -n $wrong ]] && echo "      Found it at $host.$domain: shorten Host to '${host%%.*}'."
fi

for server in 1.1.1.1 8.8.8.8; do
  if [[ -n $(dig +short +time=3 +tries=2 A "$host" "@$server") ]]; then pass "Visible on the internet ($server)"
  else fail "Not visible on the internet yet ($server)" "Normal for a while after saving the record."; fi
done

page=$(mktemp); trap 'rm -f "$page"' EXIT
code=$(curl -sL -m 15 -o "$page" -w '%{http_code}' "https://$host"); result=$?
if [[ $result -ne 0 ]]; then fail "HTTPS does not answer (curl error $result)" "Add $host to the Vercel project; it then sets up HTTPS itself."
elif [[ $code != 200 ]]; then fail "The site answers with error $code" "In Vercel, check the domain is added and the last deployment worked."
elif grep -q '<title>[^<]*Talkeo' "$page"; then pass "The Talkeo page is live: https://$host"
else fail "A page answers, but it is not Talkeo's" "Check which Vercel project has the domain."; fi
exit $failed
