#!/usr/bin/env bash
# asgo-studio answers to its French and its English names, and both do the same thing.
# Each command runs twice, once per language, in two homes of its own; the output, the
# calls to the other programs and the files written must be the same. mct, tmux, tide,
# adb, tilia-fils and jamai-composition are stand-ins on PATH: asgo-studio is a program,
# so a shell function would not reach it. No session opens, nothing is mailed.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
studio="$here/bin/asgo-studio"
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

mkdir -p "$tmp/bin"
stand_in() { { echo '#!/usr/bin/env bash'; echo 'log() { printf "%s" "$1"; shift; printf " [%s]" "$@"; echo; }'; cat; } > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stand_in mct <<'S'
log mct "$@" >> "$WORLD/calls"; echo "$3" >> "$WORLD/alive"
S
stand_in tmux <<'S'
[ "$1" = has-session ] && grep -qxF -- "${3#=}" "$WORLD/alive" 2>/dev/null
S
stand_in tide <<'S'
{ log tide "$@"; cat; echo; } >> "$WORLD/calls"; echo "read"
S
stand_in adb <<'S'
case "$1" in get-state) echo device ;; reverse) echo "UsbFfs tcp:8919 tcp:8919" ;; esac
S
stand_in tilia-fils <<'S'
log tilia-fils "$@" >> "$WORLD/calls"; echo "$2 inscrit"
S
stand_in jamai-composition <<'S'
log jamai-composition "$@" >> "$WORLD/calls"
[ "$1" = new ] || exit 0
dir=$2; shift 2
python3 - "$dir" "$@" <<'P'
import json, sys
a = sys.argv[2:]; v = dict(zip(a[::2], a[1::2]))
json.dump({"title": v.get("--title"), "key": v.get("--key"), "bpm": v.get("--bpm")},
          open(sys.argv[1] + "/composition.json", "w"))
P
S
export PATH="$tmp/bin:$PATH" ASSEMBLY_TEAMS_HOME="$here" ASSEMBLY_TEAMS_TABLE="$here/teams/teams.example.json"

for w in fr en; do
  mkdir -p "$tmp/$w/home/assembly/studio" "$tmp/$w/takes"; : > "$tmp/$w/calls"
  printf '%s\n' ASSEMBLY_NOTIFY_TO= ASSEMBLY_LEAD_NAME=Lead ASSEMBLY_LEAD_ID=lead ASSEMBLY_OWNER_NAME=Owner \
    ASSEMBLY_EMOTION_RENDER_TOKEN=test-token ASSEMBLY_STUDIO_ROOT=/studio > "$tmp/$w/config"
done

# in_world <fr|en> <args…>: one run; standard input passes through.
in_world() {
  local w=$1; shift
  env WORLD="$tmp/$w" HOME="$tmp/$w/home" ASSEMBLY_TEAMS_CONFIG="$tmp/$w/config" TILIA_DIR="$tmp/$w/tilia" "$studio" "$@"
}
# What differs between two runs by nature: the home, the session ids, the clock.
same_words() {
  sed -E -e "s#$tmp/(fr|en)#WORLD#g" -e 's/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/UUID/g' \
    -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}[-+][0-9:]{5}/TIME/g'
}
state() { (cd "$tmp/$1" && cat calls; find home/assembly home/.miadi -type f ! -name '*.log' ! -name '*.lock' 2>/dev/null | LC_ALL=C sort | while read -r f; do echo "== $f"; cat "$f"; done) | same_words; }

# both <exit code> <label> <text on stdin> <French words…> == <English words…>
both() {
  local want=$1 label=$2 text=$3 rf re; shift 3
  local -a f=()
  while [ "$1" != == ]; do f+=("$1"); shift; done; shift
  printf '%s' "$text" | in_world fr "${f[@]}" > "$tmp/fr.out" 2>&1; rf=$?
  printf '%s' "$text" | in_world en "$@" > "$tmp/en.out" 2>&1; re=$?
  if [ $rf = "$want" ] && [ $re = "$want" ] && diff <(same_words < "$tmp/fr.out") <(same_words < "$tmp/en.out") > "$tmp/diff" \
    && diff <(state fr) <(state en) >> "$tmp/diff"; then ok "$label: ${f[0]} = $1, exit $want"
  else bad "$label: ${f[0]} exit $rf, $1 exit $re, wanted $want"; head -20 "$tmp/diff"; fi
}
has() { if grep -qF -- "$2" "$1"; then ok "$3"; else bad "$3"; head -20 "$1"; fi; }

S=A7-duo
both 0 "a team with a studio"    "" a-un-studio A7 == has-studio A7
both 1 "a team without one"      "" a-un-studio A1 == has-studio A1
both 0 "the launch options"      "" options-lancement A7 == launch-options A7
has "$tmp/en.out" "--effort medium" "launch-options prints the effort of the table"
both 0 "the responsibilities"    "" roles A7 == roles A7
[ "$(wc -l < "$tmp/en.out")" = 4 ] && ok "roles prints four lines" || bad "roles"

both 0 "open, dry run"           "" ouvrir A7 $S --dry-run == open A7 $S --dry-run
both 0 "open with a song, dry"   "" ouvrir A7 $S --chanson air --titre "Air de rien" --tonalite Dm --tempo 72 --dry-run \
                                 == open   A7 $S --song    air --title "Air de rien" --key      Dm --tempo 72 --dry-run
has "$tmp/en.out" "--title Air de rien --key Dm --bpm 72" "open --song --title --key --tempo reach jamai-composition"
[ ! -s "$tmp/en/calls" ] && [ ! -d "$tmp/en/home/assembly/studio/a7-duo" ] && ok "a dry run calls nothing and writes nothing" || bad "dry run wrote"
both 1 "status before the studio" "" statut $S == status $S

both 0 "open"                    "" ouvrir A7 $S == open A7 $S
[ "$(grep -c '^mct \[new\] \[A7\] \[A7-duo-' "$tmp/en/calls")" = 4 ] && ok "open starts the four seats" || bad "open: seats"
[ "$(grep -c '"session": "A7-duo-' "$tmp/en/home/.miadi/session-registry.jsonl")" = 4 ] && ok "open rings four bells, kept in the test's own home" || bad "open: bells"
both 0 "open again"              "" ouvrir A7 $S == open A7 $S
has "$tmp/en.out" "tourne déjà" "open leaves running seats alone"
both 0 "status"                  "" statut $S == status $S
has "$tmp/en.out" "A7-duo-tablature" "status lists the seats"

both 0 "song, dry run"           "" chanson $S valse --titre Valse --dry-run == song $S valse --title Valse --dry-run
both 0 "song, every flag"        "" chanson $S valse --titre Valse --tonalite G --tempo 90 --sources "$tmp" \
                                 == song    $S valse --title Valse --key      G --tempo 90 --sources "$tmp"
python3 - "$tmp/en/home/assembly/studio/a7-duo/studio.json" "$tmp" <<'P' && ok "song writes title, key, tempo and sources in studio.json" || bad "song: studio.json"
import json, os, sys
c = json.load(open(sys.argv[1]))["chanson"]
sys.exit([c["titre"], c["tonalite"], c["tempo"], c["sources"]] != ["Valse", "G", "90", os.path.realpath(sys.argv[2])])
P
both 2 "a new song needs a title" "" chanson $S sans-carte == song $S sans-carte
both 0 "the languages mix"       "" chanson $S mixte --title Mixte --tonalite Am == song $S mixte --titre Mixte --key Am

both 0 "send"                    "Joue le pont." envoyer $S partitions == send $S partitions
has "$tmp/en/calls" "tide [message] [A7-duo-partitions] [--file] [-] [--wait] [5]" "send calls tide message on the seat"
has "$tmp/en/home/assembly/studio/a7-duo/journal.jsonl" '"texte": "Joue le pont."' "send writes the request in the journal"
both 2 "send, unknown role"      "x" envoyer $S batterie == send $S batterie
both 2 "send, empty text"        ""  envoyer $S partitions == send $S partitions

both 0 "tilia, dry run"          "" tilia $S relayeur=m-1 archives=m-2 --dry-run == tilia $S relayeur=m-1 archives=m-2 --dry-run
both 0 "tilia"                   "" tilia $S relayeur=m-1 archives=m-2 == tilia $S relayeur=m-1 archives=m-2
has "$tmp/en/calls" "tilia-fils [ajouter] [A7-duo-archives] [m-2]" "tilia hands each thread to tilia-fils"

# A usage line answers in the language of the name typed; the French ones are the old ones.
says() { local w=$1; shift; [ "$(in_world en "$@" 2>&1)" = "asgo-studio: $w" ] && ok "asgo-studio $*, incomplete: answered under the name typed" || { bad "asgo-studio $*"; in_world en "$@" 2>&1; }; }
says "usage : asgo-studio ouvrir <équipe> <session> [--chanson <nom|dossier> [--titre T] [--tonalite K] [--tempo N] [--sources D]] [--dry-run]" ouvrir
says "usage: asgo-studio open <team> <session> [--song <name|folder> [--title T] [--key K] [--tempo N] [--sources D]] [--dry-run]" open
says "usage : asgo-studio chanson <session> <nom|dossier> [--titre T] [--tonalite K] [--tempo N] [--sources D] [--dry-run]" chanson
says "usage: asgo-studio song <session> <name|folder> [--title T] [--key K] [--tempo N] [--sources D] [--dry-run]" song
says "usage : asgo-studio statut <session>" statut
says "usage: asgo-studio status <session>" status
says "usage : asgo-studio envoyer <session> <rôle>  (le texte sur l'entrée standard)" envoyer
says "usage: asgo-studio send <session> <role>  (the text on standard input)" send
says "--title demande une valeur" song $S air --title

in_world en --help > "$tmp/help"; rc=$?
missing=""; for w in a-un-studio has-studio options-lancement launch-options roles ouvrir open chanson song statut status envoyer send tilia \
  --chanson --song --titre --title --tonalite --key --tempo --sources --dry-run; do grep -qE -- "(^|[^a-z-])$w([^a-z-]|$)" "$tmp/help" || missing+=" $w"; done
[ $rc = 0 ] && [ -z "$missing" ] && ok "--help shows every name in both languages" || bad "--help lacks:$missing"
in_world en close $S >/dev/null 2>&1; [ $? = 2 ] && ok "an unknown command: exit 2" || bad "unknown command"
exit $fail
