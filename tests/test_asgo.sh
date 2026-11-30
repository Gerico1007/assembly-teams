#!/usr/bin/env bash
# asgo and asco build their command from the table, and --dry-run rings no bell.
# mct, asco-launch and asgo-notify are stand-ins: nothing starts, nothing is mailed.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ASSEMBLY_TEAMS_HOME="$here" ASCO_LAUNCH=asco-launch
calls="$tmp/calls" bells="$tmp/bells"
mct()         { printf 'mct %s\n' "$*" >> "$calls"; }
asco-launch() { printf 'asco-launch %s\n' "$*" >> "$calls"; printf '{"threadId": "t-1"}'; }
asgo-notify() { printf 'bell %s\n' "$*" >> "$bells"; }
source "$here/shell/asgo.sh"
teams="$here/bin/asgo-teams"
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
settle() { python3 -c 'import time; time.sleep(0.4)'; }

for id in $("$teams" ids); do
  : > "$calls"; : > "$bells"
  asgo "$id" "s-$id" "prime" >/dev/null 2>&1; settle
  want="mct new --remote -d --launch claude --agent $("$teams" agent "$id") --cwd $("$teams" home "$id") $id s-$id prime"
  [ "$(cat "$calls")" = "$want" ] && ok "asgo $id: $want" || { bad "asgo $id"; cat "$calls"; }
  grep -q -- "--session s-$id --team $id" "$bells" && ok "asgo $id rings the bell" || bad "asgo $id: no bell"
done

: > "$calls"; : > "$bells"
asgo A2 s-dry --dry-run >/dev/null 2>&1; settle
grep -q -- '--dry-run' "$calls" && [ ! -s "$bells" ] && ok "asgo --dry-run: plan asked, no bell" || bad "asgo --dry-run rang the bell"

asgo NOPE x >/dev/null 2>&1; [ $? = 2 ] && ok "asgo unknown team: exit 2" || bad "asgo unknown team"

: > "$calls"; : > "$bells"
asco A3 short "hello" >/dev/null 2>&1; settle
grep -q -- "--title A3X-short --cwd $("$teams" home A3) --instructions-file " "$calls" && ok "asco A3: title, folder and persona from the table" || { bad "asco"; cat "$calls"; }
grep -q -- "--sandbox read-only --prompt hello" "$calls" && ok "asco A3: read-only sandbox from the table" || { bad "asco A3 sandbox"; cat "$calls"; }
: > "$calls"
asco A1 short1 >/dev/null 2>&1; settle
grep -q -- "--instructions-file " "$calls" && ! grep -q -- "--sandbox" "$calls" && ok "asco A1: persona, no sandbox override" || { bad "asco A1"; cat "$calls"; }
grep -q -- "--tool codex --thread-id t-1" "$bells" && ok "asco rings the bell with the thread id" || bad "asco: no bell"

help=$(asgo --help)
for id in $("$teams" ids); do printf '%s' "$help" | grep -q "^  $id  " || bad "help lacks $id"; done
printf '%s' "$help" | grep -q "LES ÉQUIPES" && ok "asgo help lists every team" || bad "asgo help"
exit $fail
