# carte-depots

La carte des dossiers git d'eury, version ménage. Gérico touche un point, coche une action et envoie ;
la session de ménage mesure le disque, agit ou refuse, et publie la carte suivante.

Conception : `~/.agents/briefs/A5-carte-depots-interactive-261227/RAPPORT.md` (E1 à E6, S1 à S7, V1 à V5).
Construction : `~/.agents/briefs/A4-menage-carte-261227/RAPPORT.md`.

## La règle

Le disque au moment de l'acte décide, jamais la carte. Une case Supprimer ou Archiver puis supprimer
cochée par Gérico est son mot pour ce dossier (autorisation tapée dans la session le 28 déc. 2026), et
l'acte n'a lieu qu'après V1 à V5. Une seule vérification qui échoue suffit pour refuser.

Le PIN (mot de Gérico du 28 déc. à 1 h 54) : Supprimer et Archiver puis supprimer demandent son PIN sur la
carte, créé à la première suppression. Le service le vérifie à la réception et ne garde qu'une empreinte.
`agir` refuse un envoi sans PIN vérifié, un envoi de test, ou un envoi qui ne nomme pas ce code et cette
action. Un mot tapé par Gérico dans le terminal de la session passe par `agir … --parole-terminal`.

| V | question | bloque |
|---|---|---|
| V1 | zone protégée (`/srv/miadi`, la production et le MUX, les installations, `~/.agents`, `~/.dryad`, la maison), lien symbolique, ou d'autres dossiers git dedans | tout |
| V2 | vivant : pane tmux, processus (dossier courant ou argument), unité systemd (même arrêtée), montage docker, lien de `~/.local/bin`, `~/.bashrc` et voisins, crontab, paquet Python installé en mode éditable depuis ce dossier (`direct_url.json` des environnements conda, de `~/.local` et de pipx) ; ou dépôt principal d'arbres de travail | tout |
| V3 | tout est poussé, après `git fetch` : rien de modifié ni de non suivi, aucun commit seulement ici, aucune remise sur sa branche (arbre) ou dans le dépôt (dépôt entier) | Supprimer |
| V4 | c'est une copie : un autre dossier garde le dépôt, ou le distant a tout. Sans distant : jamais | Supprimer |
| V5 | fichiers ignorés : seulement `node_modules`, `.venv`, `venv`, `dist`, `build`, `__pycache__` | Supprimer |

Supprimer : `git worktree remove` pour un arbre (sa branche reste dans le dépôt principal), la poubelle du
bureau pour un dépôt entier (`~/.local/share/Trash`, récupérable). Archiver puis supprimer : `zip -r -y`
complet dans `~/salix/archives/<aammjj>-<code>.zip`, `zip -T`, même nombre d'entrées que le dossier, puis
suppression. Pousser d'abord : la session dit ce qui partirait et attend la confirmation dans son terminal.
Jamais `rm -rf`.

## Commandes

```bash
carte-depots scan [--complet]        # mesurer (sans réseau ; --complet fait git fetch partout)
carte-depots publier                 # scan neuf, carte n°N, plan menage-carte, garde, mise en ligne
carte-depots demandes                # les envois de la carte pas encore traités
carte-depots verifier R013           # V1 à V5 maintenant (--action archiver, --json)
carte-depots agir R013 supprimer --envoi <numéro>     # ou --parole-terminal
carte-depots noter R013 "texte"      # répondre à une question sous la fiche
carte-depots clore <numéro> --carte N
carte-depots attendre                # bloque jusqu'au prochain envoi : réveille la session
carte-depots historique
```

## Ce qu'il garde (`~/.local/state/carte-depots/`)

`registre.json` (chemin → code, un code n'est jamais réattribué), `historique.jsonl` (chaque acte, refus,
départ et arrivée), `garder.json`, `scan.json` et `scans/`, `cartes/carte-N.json`, `cartes.json` (numéro,
lien), `traitees.jsonl`. Le plan est `~/.config/questions-reponses/plans/menage-carte.json`, servi par
`questions-reponses` avec le gabarit `carte`.

## La garde des mots interdits (W4)

`publier` refuse d'écrire le plan ou de mettre la page en ligne si les données, le plan ou la page
fabriquée contiennent un motif de `INTERDITS` (les mots du constat secret du 24 déc., les adresses du
réseau local et du tailnet, les formes de jetons, une adresse avec identifiants). Les distants sont
réduits à `owner/depot`, lus dans la config sans réécriture : une adresse brute n'entre jamais dans la carte.
`carte-depots garde <fichier|->` relit un texte avant un courriel.

## Tests

`/usr/bin/python3 tests/test_carte_depots.py` : une maison d'essai dans un dossier temporaire (vrais
dépôts, arbre, distant nu, faux r2-media), chaque acte et chaque refus.
