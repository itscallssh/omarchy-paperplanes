#!/usr/bin/env bash
# bash test/planes.test.sh — seal, sign, open, and refuse, with local keys.
# Needs age, ssh-keygen and jq. No network: GitHub's key lists are files.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export PAPERPLANES_KEYS_URL="file://$tmp/gh/%s.keys"
mkdir -p "$tmp/gh"
as() { local who="$1"; shift; XDG_STATE_HOME="$tmp/$who" bash "$here/planes" "$@"; }
as alice setup > "$tmp/gh/alice.keys"
as bob setup > "$tmp/gh/bob.keys"
as carol setup > /dev/null
[[ "$(as alice check alice)" == linked ]]
[[ "$(as alice check bob)" == unlinked ]]
printf '%s' '{"text":"سلام <img src=x> hi","paper":"rose","stamp":"kiss"}' > "$tmp/n.json"
sealed="$(as alice pack alice bob "$tmp/n.json")"
out="$(printf '%s' "$sealed" | as bob unpack bob)"
[[ "$(jq -r .from <<<"$out")" == alice ]]
[[ "$(jq -r .text <<<"$out")" == "سلام <img src=x> hi" ]]
[[ "$(jq -r .paper <<<"$out")" == rose ]]
[[ "$(jq -r .stamp <<<"$out")" == kiss ]]
# a stamp that isn't a plain name doesn't survive the trip
printf '%s' '{"text":"x","stamp":"<b>KISS</b>"}' > "$tmp/s.json"
[[ "$(as alice pack alice bob "$tmp/s.json" | as bob unpack bob | jq -r .stamp)" == "" ]]
[[ "$(jq -r .event <<<"$out")" == plane ]]
ref="$(jq -r .id <<<"$out")"
# a receipt goes back, and only real states for real ids are accepted
jq -nc --arg ref "$ref" '{kind:"ack", ref:$ref, state:"landed"}' > "$tmp/ack.json"
ack="$(as bob pack bob alice "$tmp/ack.json")"
got="$(printf '%s' "$ack" | as alice unpack alice)"
[[ "$(jq -r .event <<<"$got")" == ack && "$(jq -r .state <<<"$got")" == landed && "$(jq -r .ref <<<"$got")" == "$ref" && "$(jq -r .from <<<"$got")" == bob ]]
jq -nc '{kind:"ack", ref:"zz", state:"landed"}' > "$tmp/bad.json"
[[ -z "$(as bob pack bob alice "$tmp/bad.json" | as alice unpack alice || true)" ]]
jq -nc --arg ref "$ref" '{kind:"ack", ref:$ref, state:"deleted"}' > "$tmp/bad.json"
[[ -z "$(as bob pack bob alice "$tmp/bad.json" | as alice unpack alice || true)" ]]
# the same plane twice is dropped
[[ -z "$(printf '%s' "$sealed" | as bob unpack bob || true)" ]]
# only bob can open it
[[ -z "$(printf '%s' "$sealed" | as carol unpack bob || true)" ]]
# carol can't pass a plane off as alice's
forged="$(as carol pack alice bob "$tmp/n.json")"
[[ -z "$(printf '%s' "$forged" | as bob unpack bob || true)" ]]
# a plane for someone else isn't shown, even if it could be opened
for_alice="$(as bob pack bob alice "$tmp/n.json")"
[[ -z "$(printf '%s' "$for_alice" | as bob unpack bob || true)" ]]
# names are checked before they are used
! as alice send alice 'bob;rm -rf ~' "$tmp/n.json" 2>/dev/null
! as alice check '../etc' 2>/dev/null
# who has keys
[[ "$(as alice who bob)" == yes ]]
[[ "$(as alice who nobody-here)" == nouser ]]
: > "$tmp/gh/dave.keys"
[[ "$(as alice who dave)" == nokeys ]]
[[ "$(as alice who 'a;b')" == nouser ]]
# ping and pong
echo '{"kind":"ping"}' > "$tmp/ping.json"
ping="$(as alice pack alice bob "$tmp/ping.json")"
got="$(printf '%s' "$ping" | as bob unpack bob)"
[[ "$(jq -r .event <<<"$got")" == ping && "$(jq -r .from <<<"$got")" == alice ]]
jq -nc --arg r "$(jq -r .id <<<"$got")" '{kind:"pong", ref:$r}' > "$tmp/pong.json"
got2="$(as bob pack bob alice "$tmp/pong.json" | as alice unpack alice)"
[[ "$(jq -r .event <<<"$got2")" == pong && "$(jq -r .ref <<<"$got2")" == "$(jq -r .id <<<"$got")" ]]
# a terminal throw needs setup first
! as carol to bob hello 2>/dev/null
echo "planes: all tests passed"
