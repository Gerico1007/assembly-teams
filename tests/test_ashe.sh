#!/usr/bin/env bash
# ASHE is a Hermes-native Assembly seat: no Claude flags or profile mutation.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ASSEMBLY_TEAMS_HOME="$here" HOME="$tmp/home" ASSEMBLY_TEAMS_CONFIG="$tmp/config" ASSEMBLY_TEAMS_TABLE="$here/teams/teams.example.json"
mkdir -p "$HOME"
printf '%s\n' ASSEMBLY_LEAD_NAME=Lead ASSEMBLY_LEAD_ID=lead ASSEMBLY_OWNER_NAME=Owner \
  ASSEMBLY_EMOTION_RENDER_TOKEN=test-token ASSEMBLY_STUDIO_ROOT=/studio > "$ASSEMBLY_TEAMS_CONFIG"
calls="$tmp/calls" bells="$tmp/bells"
: > "$calls"; : > "$bells"
mct() { printf '%s\n' "$@" > "$calls"; }
asgo-notify() { printf 'bell %s\n' "$*" >> "$bells"; }
source "$here/shell/asgo.sh"
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
settle() { python3 -c 'import time; time.sleep(0.4)'; }
has_arg() { grep -Fqx -- "$1" "$calls"; }

# ASHE establishes the runner contract: A2H title, Hermes launch, source
# correlation, ephemeral persona, and the non-Claude --no-name MCT boundary.
ashe A2 forest-check >/dev/null 2>&1
rc=$?
[ "$rc" = 0 ] && ok "ashe starts a known team" || bad "ashe returned $rc"
has_arg new && has_arg A2 && has_arg A2H-forest-check && ok "ashe gives MCT the A2H title" || bad "ashe title"
has_arg --cwd && has_arg "$("$here/bin/asgo-teams" home A2)" && ok "ashe uses the team workdir" || bad "ashe workdir"
has_arg --launch && has_arg "tmux set-option -t =A2H-forest-check: @asgo-tool hermes; tmux set-option -t =A2H-forest-check: @asgo-hermes-source asgo-hermes:A2H-forest-check; exec hermes --skills assembly-hermes-seat --pass-session-id chat --source asgo-hermes:A2H-forest-check" && ok "ashe launches a marked Hermes seat with a unique source" || bad "ashe Hermes launch"
has_arg --no-name && has_arg -d && ok "ashe suppresses Claude's MCT name flag" || bad "ashe missing --no-name"
if has_arg --dry-run; then
  bad "ashe made a normal launch dry"
else
  ok "ashe leaves a normal launch live"
fi
grep -Fq -- 'HERMES_EPHEMERAL_SYSTEM_PROMPT=' "$calls" && ok "ashe passes the team persona ephemerally" || bad "ashe persona"
if grep -Eq -- '(^| )(--remote|--session-id|--agent|claude)( |$)' "$calls"; then
  bad "ashe leaked a Claude-only flag"
else
  ok "ashe has no Claude-only flags"
fi
settle
grep -Fq -- '--tool hermes' "$bells" && grep -Fq -- '--hermes-session-source asgo-hermes:A2H-forest-check' "$bells" \
  && ok "ashe records truthful Hermes metadata" || bad "ashe Hermes notification"

  # A manifest can reduce the native Hermes surface for this one seat.
  : > "$calls"
  ashe A2 manifest-surface --toolsets terminal,file --dry-run >/dev/null 2>&1
  has_arg --dry-run && has_arg "tmux set-option -t =A2H-manifest-surface: @asgo-tool hermes; tmux set-option -t =A2H-manifest-surface: @asgo-hermes-source asgo-hermes:A2H-manifest-surface; exec hermes --skills assembly-hermes-seat --pass-session-id chat --toolsets terminal,file --source asgo-hermes:A2H-manifest-surface" \
    && ok "ashe applies a manifest toolset only to its launch" || bad "ashe manifest toolsets"

# The one-family alias: asgoh is ashe, same H title, same launch.
: > "$calls"
asgoh A2 alias-h --dry-run >/dev/null 2>&1
has_arg A2H-alias-h && has_arg --dry-run && ok "asgoh opens the Hermes seat ashe would" || bad "asgoh alias"
asgoh --help 2>/dev/null | grep -q "asgoh" && ok "asgoh help names the family" || bad "asgoh help"

  # The original launcher path remains untouched by calling ASHE.
: > "$calls"
asgo A2 claude-still >/dev/null 2>&1
has_arg --remote && grep -Fqx -- 'claude --agent salix' "$calls" && ok "asgo remains the Claude path" || bad "asgo regression"

# The real registry accepts Hermes only under its own truthful metadata keys.
"$here/bin/asgo-notify" --session A2H-reg --team A2 --agent salix --cwd "$HOME" \
  --source ashe --tool hermes --hermes-session-source asgo-hermes:A2H-reg \
  --hermes-session-id hermes-123 --registry-only
python3 -c '
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
assert len(rows) == 1, rows
row = rows[0]
assert row["tool"] == "hermes", row
assert row["hermes_session_source"] == "asgo-hermes:A2H-reg", row
assert row["hermes_session_id"] == "hermes-123", row
assert "claude_session_id" not in row, row
assert "thread_id" not in row, row
' "$HOME/.miadi/session-registry.jsonl" \
  && ok "asgo-notify records truthful Hermes metadata" || bad "Hermes registry payload"

# A watcher must preserve the explicit runner marker instead of treating a
# Hermes seat as an implicit Claude session.
python3 - "$here/bin/asgo-watch" <<'PY'
import importlib.util
from importlib.machinery import SourceFileLoader
import sys

loader = SourceFileLoader("asgo_watch", sys.argv[1])
spec = importlib.util.spec_from_loader("asgo_watch", loader)
watch = importlib.util.module_from_spec(spec)
loader.exec_module(watch)

def fake_run(cmd):
    if cmd[:2] == ["tmux", "list-sessions"]:
        return "A2H-watch\tA2\thermes\n"
    if cmd[:2] == ["tmux", "list-panes"]:
        return "A2H-watch\t/work/a2\n"
    return ""

watch.run = fake_run
session = watch.tmux_sessions()["A2H-watch"]
assert session["team"] == "A2", session
assert session["tool"] == "hermes", session
PY
[ $? = 0 ] && ok "asgo-watch keeps the Hermes tmux marker" || bad "asgo-watch Hermes marker"

exit "$fail"
