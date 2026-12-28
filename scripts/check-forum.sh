#!/usr/bin/env bash
# Checks that a forum runs the pinned version of Answer, in Dutch, and that the
# administrator can log in. Waits up to a minute for a first installation.
#
# Usage: scripts/check-forum.sh [base URL]
#
# Do not wait for /healthz: it also answers while Answer is still installing.
set -euo pipefail

base=${1:-http://localhost:9080}
email=${FORUM_ADMIN_EMAIL:-beheerder@example.org}
password=${FORUM_ADMIN_PASSWORD:-local-only-admin}
dockerfile=$(dirname "$0")/../build/Dockerfile

version=$(sed -nE 's/^FROM apache\/answer:([^@]+)@.*/\1/p' "$dockerfile")
[ -n "$version" ] || { echo "No Answer version found in $dockerfile" >&2; exit 1; }

info=
for _ in $(seq 60); do
  info=$(curl -s --max-time 5 "$base/answer/api/v1/siteinfo" || true)
  [ "$(jq -r '.data.version // empty' <<< "$info" 2> /dev/null)" = "$version" ] && break
  info=
  sleep 1
done
[ -n "$info" ] || { echo "Answer $version did not start at $base" >&2; exit 1; }
echo "ok: Answer $version runs"

language=$(jq -r '.data.interface.language' <<< "$info")
[ "$language" = nl_NL ] || { echo "The language is $language, not nl_NL" >&2; exit 1; }
echo "ok: the language is nl_NL"

tag_label=$(curl -s --max-time 5 -H 'Accept-Language: nl_NL' "$base/answer/api/v1/language/config" \
  | jq -r '.data.header.nav.tag // .data.ui.header.nav.tag')
[ "$tag_label" = Onderwerpen ] || { echo "Our Dutch texts are missing: $tag_label" >&2; exit 1; }
echo "ok: our Dutch texts are in use"

reason=$(jq -n --arg e "$email" --arg p "$password" '{e_mail: $e, pass: $p}' \
  | curl -s --max-time 10 -H 'Content-Type: application/json' --data-binary @- \
    "$base/answer/api/v1/user/login/email" | jq -r .reason)
[ "$reason" = base.success ] || { echo "Logging in failed: $reason" >&2; exit 1; }
echo "ok: the administrator can log in"
