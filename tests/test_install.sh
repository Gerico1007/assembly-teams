#!/usr/bin/env bash
# assembly-install puts the checkout in force in a home of its own, twice the same.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" HERMES_HOME="$tmp/home/.hermes" ASSEMBLY_TEAMS_CONFIG="$tmp/config"
mkdir -p "$HOME/.local/bin" "$HOME/.config/assembly"
printf '%s\n' ASSEMBLY_LEAD_NAME=Lead ASSEMBLY_LEAD_ID=lead ASSEMBLY_OWNER_NAME=Owner \
  ASSEMBLY_EMOTION_RENDER_TOKEN=test-token ASSEMBLY_STUDIO_ROOT=/studio > "$ASSEMBLY_TEAMS_CONFIG"
echo old > "$HOME/.local/bin/asgo-watch"           # a stale copy, as on eury before
echo '{"teams": []}' > "$HOME/.config/assembly/teams.json"
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

"$here/bin/assembly-install" --dry-run > "$tmp/dry" 2>&1
grep -q '^{"teams": \[\]}$' "$HOME/.config/assembly/teams.json" && [ "$(cat "$HOME/.local/bin/asgo-watch")" = old ] \
  && ok "--dry-run changes nothing" || bad "--dry-run changed a file"

"$here/bin/assembly-install" > "$tmp/run" 2>&1
[ "$(cat "$HOME/.config/assembly/teams.json")" = "$("$here/bin/asgo-teams" render)" ] \
  && ok "the table is the render" || bad "table"
ls "$HOME/.config/assembly/"teams.json.bak-* >/dev/null 2>&1 && ok "the old table is kept" || bad "table backup"
[ "$(readlink -f "$HOME/.local/bin/asgo-watch")" = "$here/bin/asgo-watch" ] && ok "asgo-watch links the checkout" || bad "asgo-watch link"
ls "$HOME/.local/bin/"asgo-watch.bak-* >/dev/null 2>&1 && ok "the stale copy is kept" || bad "copy backup"
for c in asgo-notify asco-launch email-notify sugi-notify assembly-manifest assembly-launch asgo-hermes-mcp; do
  [ -L "$HOME/.local/bin/$c" ] || bad "$c not linked"
done
ok "every command is linked"
[ -f "$HERMES_HOME/skills/assembly/assembly-hermes-seat/SKILL.md" ] && ok "the Hermes seat skill is in reach" || bad "seat skill"

"$here/bin/assembly-install" > "$tmp/again" 2>&1
grep -q "would\|-> " "$tmp/again" && bad "a second run changed something" || ok "a second run changes nothing"
exit "$fail"
