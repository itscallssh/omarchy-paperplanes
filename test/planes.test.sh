#!/usr/bin/env bash
# bash test/planes.test.sh — sign in, cards, seal, sign, open and refuse.
# Needs only what every Omarchy has: openssl, jq, curl, gzip (and python3
# for the stand-in). No network: GitHub is a small
# local stand-in (test/mockgithub.py) and the relay is never reached.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
python3 "$here/test/mockgithub.py" "$tmp/port" & mock=$!
trap 'kill $mock 2>/dev/null; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do [[ -s "$tmp/port" ]] && break; sleep 0.1; done
base="http://127.0.0.1:$(cat "$tmp/port")"
export PAPERPLANES_API="$base" PAPERPLANES_GITHUB="$base" PAPERPLANES_RELAY="http://127.0.0.1:9"
# a stand-in GitHub CLI: signed in only when FAKE_GH holds a token
mkdir -p "$tmp/bin"
printf '#!/usr/bin/env bash\n[[ "$1 $2" == "auth token" && -n "${FAKE_GH:-}" ]] && { echo "$FAKE_GH"; exit 0; }\nexit 1\n' > "$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"
as() { local who="$1"; shift; XDG_STATE_HOME="$tmp/$who" bash "$here/planes" "$@"; }
ctl() { curl -fsS -X POST --data-binary "$2" "$base/$1" >/dev/null; }
count() { curl -fsS "$base/_count/$1" | jq -r .count; }
ok() { printf '  ok  %s\n' "$1"; }
cardfile() { echo "$tmp/$1/omarchy/paperplanes/cards/$2.json"; }
age_cache() { touch -d '-2 minutes' "$(cardfile "$1" "$2")"; }
nope() { if "$@" >/dev/null 2>&1; then echo "FAIL: expected this to fail: $*" >&2; exit 1; fi; }

# ---- signing in
[[ "$(as alice1 status | jq -r .state)" == signedout ]]; ok "signed out before signing in"
mkdir -p "$tmp/old/omarchy/paperplanes"; echo '{"user":"alice"}' > "$tmp/old/omarchy/paperplanes/config.json"
[[ "$(as old status | jq -r .legacy)" == true ]]; ok "a v1 setup is noticed as needing one sign-in"

ctl _next alice
out="$(as alice1 login --device)"
[[ "$(head -n 1 <<<"$out" | jq -r .event)" == code && "$(head -n 1 <<<"$out" | jq -r .code)" == WDJB-MJHT ]]
[[ "$(head -n 1 <<<"$out" | jq -r .url)" == "$base/login/device" ]]
[[ "$(tail -n 1 <<<"$out" | jq -c '[.event, .user, .card]')" == '["done","alice",true]' ]]
nope grep -q gho_ <<<"$out"; ok "device sign-in: code, then done; the token is never printed"
[[ "$(stat -c %a "$tmp/alice1/omarchy/paperplanes/token")" == 600 ]]; ok "token saved with mode 600"
[[ "$(as alice1 status | jq -c '[.state, .user]')" == '["linked","alice"]' ]]; ok "status: linked"

as alice2 login --device > /dev/null
[[ "$(count alice)" == 1 ]]; ok "a second computer updates the one card, no duplicate"
k1="$(cat "$tmp/alice1/omarchy/paperplanes/plane.pub")"; k2="$(cat "$tmp/alice2/omarchy/paperplanes/plane.pub")"
ctl _user zed
card="$(as zed who alice >/dev/null; cat "$(cardfile zed alice)")"
[[ "$(jq -r '.keys | length' <<<"$card")" == 2 && "$(jq -r '.keys[0]' <<<"$card")" == "$k2" && "$(jq -r '.keys[1]' <<<"$card")" == "$k1" ]]
ok "publish merges keys across two computers, newest first"
as alice1 publish > /dev/null; as alice1 publish > /dev/null
[[ "$(count alice)" == 1 ]]; ok "publishing again never makes a second card"

ctl _next bob; as bob login --device > /dev/null
ctl _next carol; as carol login --device > /dev/null

# ---- sign-in going wrong
ctl _next '!denied'; [[ "$(as dan login --device | tail -n 1 | jq -r .reason)" == denied ]]; ok "denied"
ctl _next '!expired'; [[ "$(as dan login --device | tail -n 1 | jq -r .reason)" == expired ]]; ok "expired code"
ctl _next '!noscope'; [[ "$(as dan login --device | tail -n 1 | jq -r .reason)" == noscope ]]; ok "a token without gist permission is refused"
[[ ! -e "$tmp/dan/omarchy/paperplanes/token" ]]
[[ "$(PAPERPLANES_GITHUB=http://127.0.0.1:9 as dan login --device | tail -n 1 | jq -r .reason)" == offline ]]; ok "offline"
[[ "$(as dan status | jq -r .state)" == signedout ]]

# ---- the GitHub CLI's sign-in
ctl _token '{"token":"gho_henry0000000000000000","user":"henry","scopes":"gist, read:org, repo"}'
out="$(FAKE_GH=gho_henry0000000000000000 as henry login)"
[[ "$(jq -sc 'map(.event)' <<<"$out")" == '["done"]' && "$(jq -r .user <<<"$out")" == henry ]]
[[ ! -e "$tmp/henry/omarchy/paperplanes/token" && "$(jq -r .via "$tmp/henry/omarchy/paperplanes/auth.json")" == gh ]]
[[ "$(FAKE_GH=gho_henry0000000000000000 as henry status | jq -r .state)" == linked ]]
[[ "$(as henry status | jq -r .state)" == signedout ]]; ok "gh with gist permission: used directly, its token never copied"
ctl _token '{"token":"gho_ivy00000000000000000000","user":"ivy","scopes":"read:org, repo"}'
ctl _next ivy
out="$(FAKE_GH=gho_ivy00000000000000000000 as ivy login)"
[[ "$(jq -sc 'map(.event)' <<<"$out")" == '["note","code","done"]' ]]; ok "gh without gist permission falls back to the device code"

# ---- who has it
[[ "$(as bob who alice | cut -d' ' -f1)" == yes ]]
[[ "$(as bob who alice | cut -d' ' -f2)" =~ ^[0-9]{10}$ ]]; ok "who: yes, with when they were last seen"
ctl _user dave
[[ "$(as bob who dave)" == noplanes ]]; ok "who: noplanes"
[[ "$(as bob who nobody-here)" == nouser ]]; ok "who: nouser"
[[ "$(as bob who 'a;b')" == nouser ]]
mallory_key="$(cat "$tmp/carol/omarchy/paperplanes/plane.pub")"
forged() { jq -nc --arg u "$1" --arg k "$mallory_key" '{app:"paperplanes", v:3, user:$u, keys:[$k], seen:1}'; }
# (listed under eve's name, so only the owner check can catch it)
ctl _inject "$(jq -nc --arg c "$(forged eve)" '{list_for:"eve", owner:"mallory", content:$c}')"
[[ "$(as bob who eve)" == noplanes ]]; ok "a card in a gist someone else owns is rejected"
ctl _inject "$(jq -nc --arg c "$(forged frank)" '{list_for:"frank", owner:"frank", detail_owner:"mallory", content:$c}')"
[[ "$(as bob who frank)" == noplanes ]]; ok "a card whose gist says another owner when opened is rejected"
ctl _inject "$(jq -nc --arg c "$(forged alice)" '{list_for:"gina", owner:"gina", content:$c}')"
[[ "$(as bob who gina)" == noplanes ]]; ok "a card that names someone else is rejected"
# every other way a card can be wrong: each one is refused outright
inject_card() { ctl _user "$1"; ctl _inject "$(jq -nc --arg u "$1" --arg c "$2" '{list_for:$u, owner:$u, content:$c}')"; }
good_key="$mallory_key"
other_key="$(cat "$tmp/bob/omarchy/paperplanes/plane.pub")"
inject_card wrongapp "$(jq -nc --arg k "$good_key" '{app:"notplanes", v:3, user:"wrongapp", keys:[$k]}')"
[[ "$(as bob who wrongapp)" == noplanes ]]; ok "a card for another app is rejected"
inject_card wrongv "$(jq -nc --arg k "$good_key" '{app:"paperplanes", v:9, user:"wrongv", keys:[$k]}')"
[[ "$(as bob who wrongv)" == noplanes ]]; ok "a card with the wrong version field is rejected"
inject_card rsakey "$(jq -nc --arg k "$good_key" '{app:"paperplanes", v:3, user:"rsakey", keys:[$k, "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"]}')"
[[ "$(as bob who rsakey)" == noplanes ]]; ok "a card with any other kind of key is rejected whole"
inject_card oldcard "$(jq -nc '{app:"paperplanes", v:2, user:"oldcard", keys:["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"]}')"
[[ "$(as bob who oldcard)" == old ]]
printf "%s" '{"text":"hi"}' > "$tmp/hi.json"
[[ "$(as bob pack bob oldcard "$tmp/hi.json" 2>&1 >/dev/null)" == old ]]; ok "a 2.x card says: has it, needs to update (and nothing is sealed to it)"
inject_card comment "$(jq -nc --arg k "$good_key me@laptop" '{app:"paperplanes", v:3, user:"comment", keys:[$k]}')"
[[ "$(as bob who comment)" == noplanes ]]; ok "a key with anything after it is rejected"
nine="$(for i in $(seq 9); do printf 'pp3 %s %s\n' "$(openssl rand -base64 32)" "$(openssl rand -base64 32)"; done | jq -Rsc 'split("\n") | map(select(length > 0))')"
inject_card toomany "$(jq -nc --argjson k "$nine" '{app:"paperplanes", v:3, user:"toomany", keys:$k}')"
[[ "$(as bob who toomany)" == noplanes ]]; ok "a card with more than 8 keys is rejected"
inject_card eight "$(jq -nc --argjson k "$nine" '{app:"paperplanes", v:3, user:"eight", keys:$k[0:8]}')"
[[ "$(as bob who eight | cut -d' ' -f1)" == yes ]]; ok "8 keys is fine"
inject_card nokeys "$(jq -nc '{app:"paperplanes", v:3, user:"nokeys", keys:[]}')"
[[ "$(as bob who nokeys)" == noplanes ]]; ok "a card with no keys is rejected"
inject_card badjson '{"app":"paperplanes","v":3,"user":"badjson","keys":["'"$good_key"'"]'
[[ "$(as bob who badjson)" == noplanes ]]; ok "malformed card JSON is rejected"
inject_card badseen "$(jq -nc --arg k "$good_key" '{app:"paperplanes", v:3, user:"badseen", keys:[$k], seen:"yesterday"}')"
[[ "$(as bob who badseen)" == noplanes ]]; ok "a card with odd fields is rejected"
printf '%s' '{"text":"hi"}' > "$tmp/hi.json"
for u in wrongapp rsakey toomany badjson; do nope as carol pack carol "$u" "$tmp/hi.json"; done; ok "and nothing is ever sealed to one"

# offline and rate limited: clear answers, no hanging
[[ "$(PAPERPLANES_API=http://127.0.0.1:9 as zed who carol 2>&1 >/dev/null)" == offline ]]
nope env PAPERPLANES_API=http://127.0.0.1:9 XDG_STATE_HOME="$tmp/zed" bash "$here/planes" who carol
[[ "$(PAPERPLANES_API=http://127.0.0.1:9 as zed pack zed carol "$tmp/hi.json" 2>&1 >/dev/null)" == offline ]]; ok "offline: who and sealing say offline"
[[ "$(PAPERPLANES_API=http://127.0.0.1:9 as bob status | jq -r .state)" == offline ]]; ok "offline: status says offline, still signed in"
[[ "$(as bob status | jq -r .state)" == linked ]]
ctl _limit on
[[ "$(as zed who henry 2>&1 >/dev/null)" == ratelimited ]]; ok "rate limited: who says so"
ctl _limit off
nope as carol pack carol eve "$tmp/hi.json"; ok "nothing is sealed to a forged card"

# ---- sealing, signing, opening
printf '%s' '{"text":"سلام <img src=x> hi","paper":"rose","stamp":"kiss"}' > "$tmp/n.json"
sealed="$(as alice1 pack alice bob "$tmp/n.json")"
out="$(printf '%s' "$sealed" | as bob unpack bob)"
[[ "$(jq -r .event <<<"$out")" == plane && "$(jq -r .from <<<"$out")" == alice ]]
[[ "$(jq -r .text <<<"$out")" == "سلام <img src=x> hi" && "$(jq -r .paper <<<"$out")" == rose && "$(jq -r .stamp <<<"$out")" == kiss ]]
ok "seal and verify round trip, stamp included"
# anything changed in transit is refused before it is unzipped or read
tamper() { jq -c "$1" <<<"$(base64 -d <<<"$2")" | base64 -w0; }
s2="$(as alice1 pack alice bob "$tmp/n.json")"
[[ -z "$(tamper '.c |= (.[0:10] + (if .[10:11] == "A" then "B" else "A" end) + .[11:])' "$s2" | as bob unpack bob || true)" ]]
[[ -z "$(tamper '.t |= ("0" + .[1:])' "$s2" | as bob unpack bob || true)" ]]
[[ -z "$(tamper '.w[0].w |= ("A" + .[1:])' "$s2" | as bob unpack bob || true)" ]]
[[ -z "$(tamper '.iv |= ("00" + .[2:])' "$s2" | as bob unpack bob || true)" ]]
[[ -z "$(printf 'not a plane' | as bob unpack bob || true)" ]]; ok "a changed body, tag, wrap or iv is refused"
[[ "$(printf '%s' "$s2" | as bob unpack bob | jq -r .from)" == alice ]]; ok "and the untouched plane still opens"
nope grep -q "BEGIN" <<<"$(base64 -d <<<"$s2")"; ok "no key material travels with a plane"
out2="$(as alice2 pack alice bob "$tmp/n.json" | as bob unpack bob)"
[[ "$(jq -r .from <<<"$out2")" == alice ]]; ok "a plane from her other computer verifies too"
printf '%s' '{"text":"x","stamp":"<b>KISS</b>"}' > "$tmp/s.json"
[[ "$(as alice1 pack alice bob "$tmp/s.json" | as bob unpack bob | jq -r .stamp)" == "" ]]
printf '%s' '{"text":"x","stamp":"kiss me"}' > "$tmp/s.json"
[[ "$(as alice1 pack alice bob "$tmp/s.json" | as bob unpack bob | jq -r .stamp)" == "" ]]; ok "junk stamps are dropped"
for_alice="$(as bob pack bob alice "$tmp/n.json")"
[[ "$(printf '%s' "$for_alice" | as alice1 unpack alice | jq -r .from)" == bob ]]
[[ "$(printf '%s' "$for_alice" | as alice2 unpack alice | jq -r .from)" == bob ]]; ok "every computer on the card can open a plane"

# a computer added after bob looked: one fresh look finds it, but not more than once a minute
ctl _next alice; as alice3 login --device > /dev/null
late="$(as alice3 pack alice bob "$tmp/n.json")"
touch "$(cardfile bob alice)"   # bob looked at her card just now, before alice3 was on it
[[ -z "$(printf '%s' "$late" | as bob unpack bob || true)" ]]; ok "an unknown key right after a look is not refetched (no refetch storms)"
age_cache bob alice
[[ "$(printf '%s' "$late" | as bob unpack bob | jq -r .from)" == alice ]]; ok "an unknown key earns one fresh look at the sender's card"

# ---- trust: pinned keys, block list, friends-only, rate limit
[[ "$(jq -r .trust <<<"$out")" == first && "$(jq -r .trust <<<"$out2")" == new ]]; ok "the first key from a sender is pinned, another is marked new"
[[ "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob | jq -r .trust)" == known ]]; ok "a pinned key is known"
[[ "$(as bob block Alice)" == ok ]]
[[ -z "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob || true)" ]]; ok "a blocked sender is dropped"
as bob unblock alice >/dev/null
[[ "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob | jq -r .from)" == alice ]]; ok "and comes back when unblocked"
as bob allow carol dave >/dev/null
[[ -z "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob || true)" ]]; ok "friends-only drops anyone not on the list"
as bob allow alice >/dev/null
[[ "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob | jq -r .from)" == alice ]]; ok "and lets friends through"
as bob allow off >/dev/null
nope as bob block "bad name"
rf="$tmp/bob/omarchy/paperplanes/rate/alice"; now="$(date +%s)"
for _ in $(seq 30); do echo "$now"; done > "$rf"
[[ -z "$(as alice1 pack alice bob "$tmp/n.json" | as bob unpack bob || true)" ]]; ok "more than 30 planes an hour from one sender are dropped"
: > "$rf"

# receipts, replays, forgeries
ref="$(jq -r .id <<<"$out")"
jq -nc --arg ref "$ref" '{kind:"ack", ref:$ref, state:"landed"}' > "$tmp/ack.json"
got="$(as bob pack bob alice "$tmp/ack.json" | as alice1 unpack alice)"
[[ "$(jq -r .event <<<"$got")" == ack && "$(jq -r .state <<<"$got")" == landed && "$(jq -r .ref <<<"$got")" == "$ref" ]]
jq -nc '{kind:"ack", ref:"zz", state:"landed"}' > "$tmp/bad.json"
[[ -z "$(as bob pack bob alice "$tmp/bad.json" | as alice1 unpack alice || true)" ]]
jq -nc --arg ref "$ref" '{kind:"ack", ref:$ref, state:"deleted"}' > "$tmp/bad.json"
[[ -z "$(as bob pack bob alice "$tmp/bad.json" | as alice1 unpack alice || true)" ]]; ok "receipts"
[[ -z "$(printf '%s' "$sealed" | as bob unpack bob || true)" ]]; ok "the same plane twice is dropped"
[[ -z "$(printf '%s' "$sealed" | as carol unpack bob || true)" ]]; ok "only the recipient can open it"
age_cache bob alice
forged_plane="$(as carol pack alice bob "$tmp/n.json")"
[[ -z "$(printf '%s' "$forged_plane" | as bob unpack bob || true)" ]]; ok "carol can't pass a plane off as alice's"
[[ -z "$(as bob pack bob alice "$tmp/n.json" | as bob unpack bob || true)" ]]; ok "a plane for someone else isn't shown"
nope as alice1 send alice 'bob;rm -rf ~' "$tmp/n.json"; ok "names are checked before use"

# ping and pong
echo '{"kind":"ping"}' > "$tmp/ping.json"
got="$(as alice1 pack alice bob "$tmp/ping.json" | as bob unpack bob)"
[[ "$(jq -r .event <<<"$got")" == ping && "$(jq -r .from <<<"$got")" == alice ]]
jq -nc --arg r "$(jq -r .id <<<"$got")" '{kind:"pong", ref:$r}' > "$tmp/pong.json"
got2="$(as bob pack bob alice "$tmp/pong.json" | as alice1 unpack alice)"
[[ "$(jq -r .event <<<"$got2")" == pong && "$(jq -r .ref <<<"$got2")" == "$(jq -r .id <<<"$got")" ]]; ok "ping and pong"

# ---- the mailbox: a whole plane through GitHub alone (the relay is unreachable)
listen_out="$tmp/listen.out"
XDG_STATE_HOME="$tmp/bob" bash "$here/planes" listen bob > "$listen_out" 2>/dev/null & lp=$!
for _ in $(seq 60); do grep -q '"listening"' "$listen_out" 2>/dev/null && break; sleep 0.2; done
grep -q '"listening"' "$listen_out"; ok "listening through the card gist alone"
printf '%s' '{"text":"through github","paper":"kraft","stamp":"heart"}' > "$tmp/m.json"
t0=$(date +%s%N)
sent="$(as carol send carol bob "$tmp/m.json")"
t1=$(date +%s%N)
[[ "$sent" =~ ^sent\ [0-9a-f]{24}$ ]]; ok "sent with the relay down, in $(( (t1 - t0) / 1000000 )) ms"
for _ in $(seq 60); do grep -q 'through github' "$listen_out" 2>/dev/null && break; sleep 0.2; done
got="$(grep '"plane"' "$listen_out" | tail -n 1)"
[[ "$(jq -r .text <<<"$got")" == "through github" && "$(jq -r .from <<<"$got")" == carol && "$(jq -r .stamp <<<"$got")" == heart ]]
ok "it arrives through the mailbox, stamp and all"
for _ in $(seq 30); do [[ "$(curl -fsS "$base/_comments/bob" | jq -r .count)" == 0 ]] && break; sleep 0.2; done
[[ "$(curl -fsS "$base/_comments/bob" | jq -r .count)" == 0 ]]; ok "and is taken out of the mailbox once it is in"
as carol send carol bob "$tmp/m.json" >/dev/null
sleep 6
[[ "$(grep -c '"plane"' "$listen_out")" == 2 ]]; ok "a second plane arrives too, each once"
# where GitHub won't let bob take carol's comment away, carol's side does
curl -fsS "$base/_strict/1" >/dev/null
sent3="$(as carol send carol bob "$tmp/m.json")"
for _ in $(seq 60); do [[ "$(grep -c '"plane"' "$listen_out")" == 3 ]] && break; sleep 0.2; done
[[ "$(grep -c '"plane"' "$listen_out")" == 3 ]]; ok "a third plane arrives while only authors may delete"
sleep 1
[[ "$(curl -fsS "$base/_comments/bob" | jq -r .count)" == 1 ]]
grep -q . "$tmp/bob/omarchy/paperplanes/nodelete"; ok "bob's side notes it can't take it away, and stops asking"
as carol tidy >/dev/null
[[ "$(curl -fsS "$base/_comments/bob" | jq -r .count)" == 1 ]]; ok "carol leaves it there while it hasn't landed"
printf '%s\n' "${sent3#sent }" >> "$tmp/carol/omarchy/paperplanes/landed"
as carol tidy >/dev/null
[[ "$(curl -fsS "$base/_comments/bob" | jq -r .count)" == 0 ]]; ok "and takes it away once it has landed"
nope grep -q "${sent3#sent }" "$tmp/carol/omarchy/paperplanes/posted"; ok "and forgets it"
curl -fsS "$base/_strict/0" >/dev/null
kill $lp 2>/dev/null; wait $lp 2>/dev/null || true
sleep 0.3
nope pgrep -f "^bash $here/planes listen bob"; ok "the listener leaves nothing running when stopped"

# ---- signing out
as alice2 logout > /dev/null
[[ "$(as alice2 status | jq -r .state)" == signedout ]]
rm -f "$(cardfile zed alice)"
keys="$(as zed who alice >/dev/null; jq -r '.keys[]' "$(cardfile zed alice)")"
nope grep -qxF "$k2" <<<"$keys"
grep -qxF "$k1" <<<"$keys"; ok "signing out takes only this computer off the card"
as alice1 logout > /dev/null; as alice3 logout > /dev/null
[[ "$(count alice)" == 0 ]]; rm -f "$(cardfile zed alice)"
[[ "$(as zed who alice)" == noplanes ]]; ok "the last computer out removes the card"

# ---- nothing leaks, everything private
st="$tmp/bob/omarchy/paperplanes"
[[ "$(stat -c %a "$st")" == 700 && "$(stat -c %a "$st/plane.sign")" == 600 && "$(stat -c %a "$st/plane.box")" == 600 && "$(stat -c %a "$st/auth.json")" == 600 && "$(stat -c %a "$st/token")" == 600 ]]
for f in "$st"/cards/*.json "$st/published"; do [[ "$(stat -c %a "$f")" == 600 ]]; done; ok "state folder 700, every file in it 600"
tok="$(cat "$st/token")"
[[ -z "$(grep -rlF "$tok" "$tmp" --exclude=token 2>/dev/null || true)" ]]; ok "the token is nowhere but its own file"
out="$( (as bob status; as bob who alice; as bob publish; PAPERPLANES_API=http://127.0.0.1:9 as bob publish) 2>&1 || true)"
nope grep -qF "$tok" <<<"$out"; ok "and never in output or error text"

# ---- the rest
nope as zed to bob hello; ok "a terminal throw needs signing in first"
[[ -z "$(grep -nE 'curl[^#]*\$\{?(tok|TOK)' "$here/planes" | grep -v '@<(printf' || true)" ]]; ok "the token never goes on a command line"
echo "planes: all tests passed"
