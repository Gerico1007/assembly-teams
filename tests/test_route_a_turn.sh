#!/usr/bin/env bash
# route-a-turn: the Stop hook of a routed seat. The engine is replaced by answers files and asgo by a
# stand-in bash, so nothing is sent to Jev and no session starts. Needs smcx (@miadi/stateloom-cli).
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
command -v smcx >/dev/null || { echo "skip route-a-turn: smcx is not on PATH"; exit 0; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
rat="$here/bin/route-a-turn"
export HOME="$tmp/home" MIADI_ROUTE_STATE="$tmp/state" MIADI_ROUTE_LEDGER="$tmp/ledger.jsonl"
export ASSEMBLY_TEAMS_FILE="$here/teams/teams.example.json"
mkdir -p "$HOME/.agents/briefs/f" "$tmp/bin"
unset TMUX_PANE MIADI_ROUTE_MODE MIADI_BRIEF_DEPTH
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

answers() {  # work_owed single_handoff music
  python3 - "$@" <<'EOF'
import json, sys
w, s, m = map(float, sys.argv[1:4])
n = lambda x: {"type": "noul", "noul": x}
print(json.dumps({"answers": {"work_owed": n(w), "single_handoff": n(s), "person_choice": n(0.1),
  "lane_holds": n(0.1), "waits_on_answer": n(0.1), "brief_named": n(0.95), "reaches_outside": n(0.1),
  "kind": {"type": "choice", "choice": "music", "confidence": m, "probabilities":
           {"music": m, "memory_and_decisions": round(1 - m - 0.02, 2), "archive_search": 0.01, "other": 0.01}}}}))
EOF
}
answers 0.97 0.15 0.82 > "$tmp/two.json"
answers 0.99 0.84 0.97 > "$tmp/one.json"
echo "Ce qui te revient : passe DEMANDE.md à JamAI, et le format du dialogue à la session de diagramme." > "$tmp/turn.txt"
seat=A6-film-test

# The hook: a transcript whose last turn wrote a brief, read by Write.
brief="$HOME/.agents/briefs/f/DEMANDE.md"
echo "# Demande" > "$brief"
python3 - "$tmp/t.jsonl" "$brief" <<'EOF'
import json, sys
p, brief = sys.argv[1:3]
rows = [{"type": "user", "message": {"content": "fais le film"}},
        {"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Write", "input": {"file_path": brief}}]}},
        {"type": "assistant", "message": {"content": [{"type": "text", "text": "Ce qui te revient : passe DEMANDE.md à JamAI."}]}}]
open(p, "w").write("\n".join(json.dumps(r) for r in rows) + "\n")
EOF
hook() { printf '{"transcript_path": "%s", "stop_hook_active": %s}' "$tmp/t.jsonl" "$1"; }

# A seat that is not routed (no tmux pane, so no team): silent.
out=$(hook false | MIADI_ROUTE_ANSWERS="$tmp/two.json" "$rat" hook)
[ -z "$out" ] && ok "a seat outside MIADI_ROUTE_TEAMS is left alone" || bad "unrouted seat: $out"

# The rest runs as the A6 seat: a stand-in tmux answers the pane's session name.
printf '#!/bin/sh\n[ "$1" = display-message ] && echo %s\nexit 0\n' "$seat" > "$tmp/bin/tmux"
chmod +x "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH" TMUX_PANE=%0

out=$(hook false | MIADI_ROUTE_ANSWERS="$tmp/two.json" "$rat" hook)
echo "$out" | grep -q '"decision": "block"' && ok "two works handed on: the seat is sent back to write relay blocks" || bad "two works: $out"
out=$(hook true | MIADI_ROUTE_ANSWERS="$tmp/two.json" "$rat" hook)
[ -z "$out" ] && ok "never blocks twice (stop_hook_active)" || bad "blocked twice: $out"
out=$(hook false | MIADI_ROUTE_ANSWERS="$tmp/one.json" "$rat" hook)
echo "$out" | grep -q "a new A1 session for $brief is proposed (no standing rule" && ok "one brief, no rule: proposed, nothing started" || bad "one brief: $out"
touch "$HOME/.miadi/route-a-turn.off" 2>/dev/null || { mkdir -p "$HOME/.miadi"; touch "$HOME/.miadi/route-a-turn.off"; }
out=$(hook false | MIADI_ROUTE_ANSWERS="$tmp/two.json" "$rat" hook)
[ -z "$out" ] && ok "the off switch stops everything" || bad "off switch: $out"
rm "$HOME/.miadi/route-a-turn.off"

# Relay blocks: the author's declared route, no engine.
printf -- '---\nrelay: 1\nfrom: %s\nnext:\n  - team: A4\n    say: "Le dialogue."\n---\n# x\n' $seat > "$tmp/a4.md"
printf -- '---\nrelay: 1\nfrom: %s\nnext:\n  - team: A1\nwait: "Gérico, Q1"\n---\n# x\n' $seat > "$tmp/wait.md"
out=$("$rat" run --turn "$tmp/turn.txt" --seat $seat --brief "$tmp/wait.md")
echo "$out" | grep -q "waits: Gérico, Q1" && ok "wait: holds" || bad "wait: $out"
out=$("$rat" run --turn "$tmp/turn.txt" --seat $seat --brief "$tmp/a4.md")
echo "$out" | grep -q "A4 session for a4.md is proposed" && ok "relay block without a rule: proposed" || bad "relay block: $out"

python3 - "$ASSEMBLY_TEAMS_FILE" "$tmp/rule.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["relay"] = {"may_launch": {"A6": ["A4"]}, "words": "TEST", "date": "2026-12-14"}
json.dump(d, open(sys.argv[2], "w"))
EOF
printf '#!/bin/sh\necho "$@" >> %s/launches\nexit 0\n' "$tmp" > "$tmp/bin/bash"
chmod +x "$tmp/bin/bash"
out=$(ASSEMBLY_TEAMS_FILE="$tmp/rule.json" MIADI_ROUTE_MODE=launch "$rat" run --turn "$tmp/turn.txt" --seat $seat --brief "$tmp/a4.md")
grep -q "asgo A4 a4-" "$tmp/launches" && echo "$out" | grep -q "A4 started" && ok "rule A6 to A4, mode launch: asgo A4 with the brief" || bad "launch: $out"
out=$(ASSEMBLY_TEAMS_FILE="$tmp/rule.json" MIADI_ROUTE_MODE=launch "$rat" run --turn "$tmp/turn.txt" --seat $seat --brief "$tmp/a4.md")
[ "$(grep -c "^-ic asgo" "$tmp/launches")" -eq 1 ] && ok "one start per brief and team" || bad "started twice"
out=$(ASSEMBLY_TEAMS_FILE="$tmp/rule.json" MIADI_ROUTE_MODE=launch MIADI_BRIEF_DEPTH=2 "$rat" run --turn "$tmp/turn.txt" --seat $seat --brief "$tmp/wait.md" --brief "$tmp/a4.md")
[ "$(grep -c "^-ic asgo" "$tmp/launches")" -eq 1 ] && ok "depth 2: nothing more starts" || bad "started at depth 2"

[ -s "$MIADI_ROUTE_STATE/errors.log" ] && { bad "errors logged"; cat "$MIADI_ROUTE_STATE/errors.log"; }
exit $fail
