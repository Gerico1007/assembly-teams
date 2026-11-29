# asgo and asco: start an Assembly session (Claude, through mct) or a Codex thread.
# Source this file from ~/.bashrc.

# ── Assembly Teams (A1-A5): asgo, installé 2026-11-21, A5 ajouté 2026-11-21 ──
# asgo <A1-A5> <session> ["prompt"]: start an Assembly session
# A5 Archive analysis : agent pas encore nommé, Synth le roule en attendant
# (il a le shell et la recherche); dossier = ~ pour fouiller partout.
# v2 (2026-11-21) : même patron que mctgo, le wrapper de mct (scripts/fn_miadi.sh
# du projet Miadi, voir README) :
#   mctgo() { mct new --remote -d "$@" }  + aide qui liste les équipes.
# Différence gardée, assumée : mctgo ne passe pas de --launch (défaut MIADI_TEAM_LAUNCH,
# même lanceur pour toutes les équipes).
# Ici on garde le --launch par équipe de la page Assembly (l'agent de l'équipe : JamAI / Synth / Nyro).
# Pour suivre mctgo à 100 % : enlever le --launch et laisser MIADI_TEAM_LAUNCH agir.
asgo() {
  local agent dir session rc
  case "${1:-}" in
    -h|--help|"")
      # Aide réécrite le 2026-11-28. Si une équipe change
      # d'agent ou de dossier dans le case plus bas, changer aussi ce texte.
      cat <<'ASGO_AIDE'
asgo : ouvre une session de travail avec un agent de l'Assemblée.

UTILISATION
  asgo <équipe> <nom-de-session> ["premier message"] [-a]

  <équipe>            A1, A2, A3, A4 ou A5 (voir LES ÉQUIPES)
  <nom-de-session>    le nom de la session tmux, sans espace,
                      par exemple atelier-261128-matin
  "premier message"   ce que l'agent lit en premier. asgo le colle tout seul
                      dès que l'agent est prêt. Facultatif.
  -a                  entrer dans la session tout de suite. Sans -a, elle
                      démarre en arrière-plan et tu restes où tu es.

  Les options se mettent APRÈS le message : « asgo -a A1 ... » est refusé.

CE QUE FAIT asgo
  1. Il crée la session tmux dans le dossier de l'équipe.
  2. Il y démarre Claude dans le rôle de l'agent de l'équipe.
  3. Il colle ton premier message quand l'agent est prêt.
  4. Il ouvre la session au contrôle à distance : l'app Claude du
     téléphone peut la reprendre.
  5. Il inscrit la session dans ~/.miadi/session-registry.jsonl et envoie
     un courriel à l'adresse de la config (voir config.example).

LES ÉQUIPES
  A1  Atelier                agent JamAI    dossier ~/compositions-jamai
      Ta musique. Une prise devient mesure, partition avec tablature,
      rendu audio, publication sur gmusicassembly.com.

  A2  Forêt et machines      agent Salix    dossier ~/salix/repos/gmtermux
      Tes appareils. Les téléphones Termux (Larix, Tilia, Ilex, Abies)
      et Eury : joignables, enregistreurs prêts, à jour.

  A3  Voix et maison         agent Aureon   dossier ~/salix/repos/gmusic-routine
      Comment le travail t'arrive : enceinte de la cuisine, télé, téléphone.
      Aureon peut seulement lire. Il ne lance aucune commande et
      n'écrit aucun fichier.

  A4  Mémoire et décisions   agent Nyro     dossier ~/.agents/briefs
      Ce que l'Assemblée retient : décisions, bilans de tests, notes de
      passation pour la session suivante.

  A5  Analyse d'archives     agent Synth    dossier ~ (tout le dossier perso)
      Retrouver des choses dans l'ordinateur.

EXEMPLES
  asgo A1 atelier-261128 "Écoute la prise que je viens de déposer." -a
  asgo A2 forest-261128 "Vérifie que les téléphones peuvent enregistrer."
  asgo A5 archive-paroles-261128 "Trouve les paroles dans le dépôt ea."

ENSUITE
  tmux attach -t <nom-de-session>     entrer dans une session lancée
  MIADI_TEAMS_FILE=~/.config/assembly/teams.json mct A1
                                      une équipe en détail, avec ses
                                      sessions ouvertes

AVANCÉ
  --mission <prompt>.v<N> --authorized-by <qui>
      démarre une mission préparée par miadi-run, au lieu d'un premier
      message. Il faut que miadi-run soit installé sur l'hôte.
ASGO_AIDE
      return 0 ;;
  esac
  case "$1" in
    A1) agent=jamai; dir=~/compositions-jamai ;;
    A2) agent=salix; dir=~/salix/repos/gmtermux ;;
    A3) agent=aureon; dir=~/salix/repos/gmusic-routine ;;
    A4) agent=nyro;  dir=~/.agents/briefs ;;
    A5) agent=synth; dir=~ ;;
    *)  echo "asgo: A1, A2, A3, A4 or A5" >&2; return 2 ;;
  esac
  session="${2:-}"
  MIADI_TEAMS_FILE=~/.config/assembly/teams.json \
    mct new --remote -d --launch "claude --agent $agent" --cwd "$dir" "$@"
  rc=$?
  # asgo-notify (2026-11-28): PUSH the session handle to the configured recipient (registry + email).
  # Backgrounded and fail-silent: never breaks or delays the launch.
  if [ $rc -eq 0 ] && [ -n "$session" ] && command -v asgo-notify >/dev/null 2>&1; then
    ( asgo-notify --session "$session" --team "$1" --agent "$agent" --cwd "$dir" --source asgo >/dev/null 2>&1 & )
  fi
  return $rc
}

# asco <A1-A5> <short-name> ["prompt"]: start a Codex thread (ASGO's twin)
# Ajouté le 2026-11-28. Contrairement à asgo (Claude, tmux + mct), asco crée
# un fil Codex dans le démon app-server local (contrôle à distance activé) :
# le fil apparaît dans l'app ChatGPT (cet hôte) et son titre est
# <équipe>X-<short-name> — le X collé à l'équipe marque Codex vs Claude.
# Le threadId est le « handle » : il est inscrit dans
# ~/.miadi/session-registry.jsonl et envoyé par courriel via asgo-notify
# (--tool codex), en arrière-plan, sans jamais bloquer le lancement.
asco() {
  local dir title short out rc tid
  case "${1:-}" in
    -h|--help|"")
      cat <<'ASCO_AIDE'
asco : ouvre un fil Codex dans le démon local (visible dans ChatGPT).

UTILISATION
  asco <équipe> <nom-court> ["premier message"]

  <équipe>       A1, A2, A3, A4 ou A5 — même dossier que l'équipe asgo
  <nom-court>    sans espace; le titre complet devient <équipe>X-<nom-court>
  "premier message"  facultatif; envoyé comme premier tour du fil

EXEMPLE
  asco A5 handle-test-261128 "Test. Ne fais rien, réponds READY."
ASCO_AIDE
      return 0 ;;
  esac
  case "$1" in
    A1) dir=~/compositions-jamai ;;
    A2) dir=~/salix/repos/gmtermux ;;
    A3) dir=~/salix/repos/gmusic-routine ;;
    A4) dir=~/.agents/briefs ;;
    A5) dir=~ ;;
    *)  echo "asco: A1, A2, A3, A4 or A5" >&2; return 2 ;;
  esac
  short="${2:-}"
  if [ -z "$short" ]; then
    echo "asco: il faut un nom court (asco <équipe> <nom-court>)" >&2
    return 2
  fi
  title="$1X-$short"
  if [ -n "${3:-}" ]; then
    out=$(asco-launch --title "$title" --cwd "$dir" --prompt "$3")
  else
    out=$(asco-launch --title "$title" --cwd "$dir")
  fi
  rc=$?
  if [ $rc -ne 0 ]; then
    echo "asco: échec de la création du fil $title" >&2
    return $rc
  fi
  tid=$(printf '%s' "$out" | python3 -c 'import sys, json; print(json.load(sys.stdin)["threadId"])' 2>/dev/null)
  echo "asco: fil Codex « $title »"
  echo "threadId: $tid"
  # asgo-notify (--tool codex): PUSH the thread handle to the configured recipient.
  # Backgrounded and fail-silent: never breaks or delays the launch.
  if [ -n "$tid" ] && command -v asgo-notify >/dev/null 2>&1; then
    ( asgo-notify --session "$title" --team "$1" --agent codex --cwd "$dir" --source asco --tool codex --thread-id "$tid" >/dev/null 2>&1 & )
  fi
  return 0
}
