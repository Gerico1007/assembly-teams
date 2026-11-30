#!/usr/bin/env bash
# email-notify: the schema accepts the three types and refuses the rest.
# Sends nothing: HOME and the config point at an empty temporary folder.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
bin="$here/bin/email-notify"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" ASSEMBLY_TEAMS_CONFIG="$tmp/none"
unset TMUX MIADI_SESSION_NAME MIADI_AGENT
fail=0
expect() {  # <exit code> <label> <args...>
  local want=$1 label=$2; shift 2
  "$bin" "$@" >"$tmp/out" 2>&1
  local got=$?
  if [ "$got" = "$want" ]; then echo "ok   $label"; else echo "FAIL $label (exit $got, wanted $want)"; cat "$tmp/out"; fail=1; fi
}
expect 0 "release, dry run"        --type release --project jamai-core --version 0.5.0 --summary "court" --link https://example.org/r --dry-run
expect 0 "done without version"    --type done --project assembly-teams --summary "fini" --dry-run
expect 0 "alert, dry run"          --type alert --project forest --summary "à voir" --dry-run
expect 2 "unknown type"            --type deploy --project x --summary s --dry-run
expect 2 "release without version" --type release --project x --summary s --dry-run
expect 2 "link not http"           --type done --project x --summary s --link "javascript:alert(1)" --dry-run
expect 2 "project with a space"    --type done --project "a b" --summary s --dry-run
expect 2 "summary too long"        --type done --project x --summary "$(printf 'a%.0s' $(seq 501))" --dry-run
expect 2 "six links"               --type done --project x --summary s --link https://a.org --link https://a.org --link https://a.org --link https://a.org --link https://a.org --link https://a.org --dry-run
expect 2 "missing summary"         --type done --project x --dry-run
expect 0 "instruction, dry run"    --type done --project x --summary s --instruction "Confirme la réception." --dry-run
expect 2 "instruction too long"    --type done --project x --summary s --instruction "$(printf 'a%.0s' $(seq 501))" --dry-run
expect 1 "no config: kept, not sent" --type done --project x --summary s
[ -s "$tmp/.miadi/email-outbox.jsonl" ] && echo "ok   outbox holds the payload" || { echo "FAIL outbox empty"; fail=1; }
"$bin" --type release --project jamai-core --version 0.5.0 --summary "a
b" --dry-run | python3 -c '
import sys, json
text = sys.stdin.read()
subject, body = text.split("\n\n", 1)
d = json.loads(body)
assert subject == "Subject: [notify] release — jamai-core 0.5.0", subject
assert list(d) == ["type","project","version","summary","links","session","agent","host","at","instruction"], list(d)
assert d["summary"] == "a b", d["summary"]
assert d["instruction"] is None, d["instruction"]
print("ok   subject, strict keys, summary on one line, instruction null when absent")' || fail=1
exit $fail
