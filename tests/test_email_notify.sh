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

# All inbox tests are offline. The fixture seam must never connect to a server.
fixture="$tmp/imap-fixture"
mkdir -p "$fixture"
cat >"$tmp/config" <<'EOF'
ASSEMBLY_NOTIFY_TO=sugi@example.test
ASSEMBLY_NOTIFY_IMAP=imap.example.test:993
EOF
python3 - "$fixture" <<'PY'
from email.message import EmailMessage
from pathlib import Path
import sys

root = Path(sys.argv[1])
def write(uid, sender, date, subject, msgid, body, in_reply_to=None, references=None, html=False):
    msg = EmailMessage()
    msg['From'] = sender
    msg['To'] = 'agent@example.test'
    msg['Date'] = date
    msg['Subject'] = subject
    msg['Message-ID'] = msgid
    if in_reply_to:
        msg['In-Reply-To'] = in_reply_to
    if references:
        msg['References'] = references
    if html:
        msg.add_alternative(body, subtype='html')
    else:
        msg.set_content(body)
    (root / f'{uid}.eml').write_bytes(msg.as_bytes())

def write_repeated_header(uid, date, subject, msgid, body, name, first, second):
    msg = EmailMessage()
    msg['From'] = 'Sugi <sugi@example.test>'
    msg['To'] = 'agent@example.test'
    msg['Date'] = date
    msg['Subject'] = subject
    msg['Message-ID'] = msgid
    msg.set_content(body)
    raw = (f'{name}: {first}\n{name}: {second}\n').encode() + msg.as_bytes()
    (root / f'{uid}.eml').write_bytes(raw)

write('100', 'Sugi <sugi@example.test>', 'Tue, 02 Dec 2026 10:00:00 +0000',
      'Earlier Sugi note', '<sugi-early@example.test>', 'Earlier Sugi body')
write('101', 'Sugi <sugi@example.test>', 'Fri, 04 Dec 2026 12:00:00 +0000',
      'Re: [notify] done — mail-project', '<sugi-reply@example.test>',
      'Sugi reply body', '<sent-123@eury>')
write('102', 'Other <other@example.test>', 'Fri, 04 Dec 2026 13:00:00 +0000',
      'Private other sender subject', '<other@example.test>', 'PRIVATE OTHER BODY')
write('103', 'Sugi <sugi@example.test>', 'Thu, 03 Dec 2026 12:00:00 +0000',
      'HTML fallback', '<sugi-html@example.test>', '<p>HTML <b>reply</b> body</p>', html=True)
write('104', 'Sugi <sugi@example.test>', 'Fri, 04 Dec 2026 11:00:00 +0000',
      'Re: [notify] done — subject-fallback', '<sugi-subject@example.test>',
      'Subject fallback body')
# Same subject but explicitly threaded to another mail: never a subject fallback.
write('105', 'Sugi <sugi@example.test>', 'Fri, 04 Dec 2026 15:00:00 +0000',
      'Re: [notify] done — mail-project', '<sugi-other-thread@example.test>',
      'Wrong same-subject thread', '<different-sent@eury>')
# A mailer may set References but omit In-Reply-To; it must still bind the session.
write('106', 'Sugi <sugi@example.test>', 'Fri, 04 Dec 2026 14:00:00 +0000',
      'Threaded response', '<sugi-references@example.test>', 'References-only body',
      references='<sent-123@eury>')
# Repeated headers are legal mail; every occurrence must be considered.
write_repeated_header('107', 'Fri, 04 Dec 2026 16:00:00 +0000',
                      'Re: [notify] done — mail-project',
                      '<sugi-duplicate-thread@eury.test>',
                      'Wrong repeated-header thread', 'In-Reply-To', '',
                      '<different-sent@eury>')
write_repeated_header('108', 'Fri, 04 Dec 2026 13:00:00 +0000',
                      'Repeated References response',
                      '<sugi-duplicate-reference@example.test>',
                      'Repeated References body', 'References', '',
                      '<sent-123@eury>')
PY
mkdir -p "$tmp/.miadi"
printf '%s\n' \
  '{"type":"done","project":"mail-project","version":null,"summary":"sent","links":[],"session":"A1-mail","agent":"nyro","host":"eury","at":"2026-12-04T10:00:00+00:00","instruction":null,"message_id":"<sent-123@eury>"}' \
  '{"type":"done","project":"subject-fallback","version":null,"summary":"sent","links":[],"session":"A1-subject","agent":"nyro","host":"eury","at":"2026-12-04T10:01:00+00:00","instruction":null,"message_id":"<sent-subject@eury>"}' \
  >"$tmp/.miadi/email-notify.jsonl"
export ASSEMBLY_TEAMS_CONFIG="$tmp/config"
export EMAIL_NOTIFY_IMAP_FIXTURE_DIR="$fixture"
export EMAIL_NOTIFY_IMAP_TRACE="$tmp/imap-trace"

"$bin" --inbox --limit 10 >"$tmp/inbox.jsonl" 2>"$tmp/inbox.err"
if [ "$?" = 0 ]; then echo "ok   inbox lists only Sugi messages"; else echo "FAIL inbox list"; cat "$tmp/inbox.err"; fail=1; fi
python3 - "$tmp/inbox.jsonl" <<'PY' || fail=1
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
assert [row['uid'] for row in rows] == ['107', '105', '106', '108', '101', '104', '103', '100'], rows
assert rows[2]['session'] == 'A1-mail' and rows[3]['session'] == 'A1-mail', rows
assert all('PRIVATE' not in json.dumps(row) and 'other@example.test' not in json.dumps(row) for row in rows), rows
print('ok   inbox is newest-first, sender-scoped, and maps the reply session')
PY

"$bin" --inbox --session A1-mail >"$tmp/session.jsonl" 2>"$tmp/session.err"
python3 - "$tmp/session.jsonl" <<'PY' || fail=1
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
assert [row['uid'] for row in rows] == ['106', '108', '101'], rows
print('ok   --session keeps replies linked by In-Reply-To or References')
PY

"$bin" --inbox --since 2026-12-03 >"$tmp/since.jsonl" 2>"$tmp/since.err"
python3 - "$tmp/since.jsonl" <<'PY' || fail=1
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
assert [row['uid'] for row in rows] == ['107', '105', '106', '108', '101', '104', '103'], rows
print('ok   --since keeps the inclusive date range')
PY

"$bin" --read 101 >"$tmp/read.json" 2>"$tmp/read.err"
python3 - "$tmp/read.json" <<'PY' || fail=1
import json, sys
row = json.load(open(sys.argv[1]))
assert row['uid'] == '101', row
assert row['body'].strip() == 'Sugi reply body', row
print('ok   --read returns allowed headers and plain text')
PY

"$bin" --read 103 >"$tmp/html.json" 2>"$tmp/html.err"
python3 - "$tmp/html.json" <<'PY' || fail=1
import json, sys
row = json.load(open(sys.argv[1]))
assert 'HTML reply body' in row['body'], row
print('ok   --read converts HTML when no text/plain part exists')
PY

"$bin" --read 102 >"$tmp/other.out" 2>"$tmp/other.err"
got=$?
if [ "$got" = 2 ] && ! python3 - "$tmp/other.out" "$tmp/other.err" <<'PY'
import sys
text = ''.join(open(path).read() for path in sys.argv[1:])
raise SystemExit(0 if 'PRIVATE OTHER BODY' in text or 'other@example.test' in text else 1)
PY
then echo "ok   --read refuses a non-Sugi uid without exposing it"; else echo "FAIL non-Sugi read (exit $got)"; cat "$tmp/other.out" "$tmp/other.err"; fail=1; fi

"$bin" --wait-reply '<sent-123@eury>' --timeout 0 >"$tmp/wait-thread.json" 2>"$tmp/wait-thread.err"
python3 - "$tmp/wait-thread.json" <<'PY' || fail=1
import json, sys
row = json.load(open(sys.argv[1]))
assert row['uid'] == '106' and row['body'].strip() == 'References-only body', row
print('ok   --wait-reply finds References before unsafe same-subject fallback')
PY

"$bin" --wait-reply '<sent-subject@eury>' --timeout 0 >"$tmp/wait-subject.json" 2>"$tmp/wait-subject.err"
python3 - "$tmp/wait-subject.json" <<'PY' || fail=1
import json, sys
row = json.load(open(sys.argv[1]))
assert row['uid'] == '104' and row['body'].strip() == 'Subject fallback body', row
print('ok   --wait-reply falls back to Re: subject')
PY

expect 3 "--wait-reply times out" --wait-reply '<no-reply@eury>' --timeout 0
python3 - "$tmp/imap-trace" <<'PY' || fail=1
import sys
trace = open(sys.argv[1]).read().splitlines()
assert 'SELECT INBOX readonly=True' in trace, trace
assert any('BODY.PEEK' in line for line in trace), trace
assert all(line == 'LOGIN' or line == 'LOGOUT' or line == 'SELECT INBOX readonly=True'
           or line.startswith('UID SEARCH ') or line.startswith('UID FETCH ')
           for line in trace), trace
assert all('BODY.PEEK' in line for line in trace if line.startswith('UID FETCH ')), trace
for forbidden in ('STORE', 'COPY', 'MOVE', 'EXPUNGE'):
    assert not any(forbidden in line for line in trace), trace
print('ok   IMAP fixture used readonly select and BODY.PEEK only')
PY

# A successful send records its message id while preserving its JSON payload schema.
mkdir -p "$tmp/fake-bin"
cat >"$tmp/fake-bin/msmtp" <<'EOF'
#!/usr/bin/env python3
import sys
sys.stdin.buffer.read()
EOF
chmod +x "$tmp/fake-bin/msmtp"
touch "$tmp/.msmtprc"
PATH="$tmp/fake-bin:$PATH" "$bin" --type done --project mail-ledger --summary "sent for ledger test" >"$tmp/send.out" 2>"$tmp/send.err"
if [ "$?" = 0 ]; then echo "ok   fake msmtp accepted send"; else echo "FAIL fake send"; cat "$tmp/send.err"; fail=1; fi
python3 - "$tmp/.miadi/email-notify.jsonl" <<'PY' || fail=1
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
row = next(row for row in rows if row['project'] == 'mail-ledger')
assert row['message_id'].startswith('<') and row['message_id'].endswith('>'), row
assert set(row) == {'type','project','version','summary','links','session','agent','host','at','instruction','message_id'}, row
print('ok   sent ledger remembers Message-ID without changing payload schema')
PY

exit $fail
