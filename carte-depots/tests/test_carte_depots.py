"""La carte de ménage sur une maison d'essai : vrais dépôts git, faux r2-media, faux courriel.

Chaque test monte une maison dans un dossier temporaire (dépôts, arbre de travail, distant nu), puis lance
carte-depots comme la session de ménage le fait. Rien ne sort de ce dossier.
"""
import json
import os
import re
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ICI = Path(__file__).resolve().parent.parent
OUTIL = str(ICI / "carte-depots")
QR = str(ICI.parent / "questions-reponses" / "questions-reponses")

FAUX_R2 = """#!/bin/sh
h=$(sha256sum "$2" | cut -c1-16)
echo "https://media.example.org/$R2_MEDIA_NAMESPACE/$h/$(basename "$2")"
"""


def sh(*args, cwd=None, env=None):
    p = subprocess.run(args, cwd=cwd, env=env, capture_output=True, text=True)
    assert p.returncode == 0, (args, p.stdout, p.stderr)
    return p.stdout


class Maison(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.h = h = t / "maison"
        (t / "bin").mkdir()
        (t / "bin" / "r2-media").write_text(FAUX_R2)
        (t / "bin" / "r2-media").chmod(0o755)
        self.env = dict(os.environ, HOME=str(h), CD_MAISON=str(h), CD_ETAT=str(t / "etat"),
                        QR_CONFIG=str(t / "plans"), QR_ETAT=str(t / "qr-etat"), QR_R2_MEDIA=str(t / "bin/r2-media"),
                        CD_QR=QR, CD_SOURCE_24=str(t / "depots.json"), GIT_CONFIG_NOSYSTEM="1",
                        QR_WEBHOOK_ORIGINE="https://media.example.org", QR_WEBHOOK_ADRESSE="https://example.org",
                        PATH="%s:/usr/bin:/bin" % (t / "bin"))
        h.mkdir()
        g = lambda *a, cwd=None: sh("git", *a, cwd=cwd, env=self.env)
        g("config", "--global", "user.email", "essai@example.org")
        g("config", "--global", "user.name", "Essai")
        g("config", "--global", "init.defaultBranch", "main")
        # Le distant : un dépôt nu, joint par une adresse github que insteadOf réécrit.
        nu = t / "distant.git"
        g("init", "--bare", str(nu))
        g("config", "--global", "url.%s.insteadOf" % nu, "git@github.com:essai/projet.git")
        self.principal = h / "salix/repos/projet"
        self.principal.mkdir(parents=True)
        g("init", cwd=self.principal)
        (self.principal / "a.txt").write_text("a\n")
        (self.principal / ".gitignore").write_text("node_modules/\n.env\n")
        g("add", "-A", cwd=self.principal)
        g("commit", "-m", "premier", cwd=self.principal)
        g("remote", "add", "origin", "git@github.com:essai/projet.git", cwd=self.principal)
        g("push", "-u", "origin", "main", cwd=self.principal)
        # Un arbre de travail propre, poussé, avec node_modules (ignoré permis).
        self.arbre = h / "salix/repos/.worktrees/projet-12"
        g("worktree", "add", "-b", "12-essai", str(self.arbre), cwd=self.principal)
        g("push", "-u", "origin", "12-essai", cwd=self.arbre)
        (self.arbre / "node_modules").mkdir()
        (self.arbre / "node_modules/x.js").write_text("x\n")
        # Une copie avec du travail seulement ici.
        self.copie = h / "salix/repos/projet-copie"
        g("clone", "git@github.com:essai/projet.git", str(self.copie))
        (self.copie / "a.txt").write_text("changé\n")
        (self.copie / ".env").write_text("SECRET=1\n")
        # Un dépôt sans distant, et un brief (zone protégée).
        self.seul = h / "workspace/seul"
        self.seul.mkdir(parents=True)
        g("init", cwd=self.seul)
        (self.seul / "b.txt").write_text("b\n")
        g("add", "-A", cwd=self.seul)
        g("commit", "-m", "b", cwd=self.seul)
        self.brief = h / ".agents/briefs/x/src"
        self.brief.mkdir(parents=True)
        g("init", cwd=self.brief)
        # La carte du 24 déc. : trois chemins connus, dont un disparu depuis.
        (t / "depots.json").write_text(json.dumps({"mesure": "essai", "racines": {"essai/projet": "R001"}, "depots": [
            {"id": "R001", "chemin": "~/salix/repos/projet"}, {"id": "R002", "chemin": "~/salix/repos/parti"},
            {"id": "R003", "chemin": "~/salix/repos/.worktrees/projet-12"}]}))
        self.vivant = None

    def tearDown(self):
        if self.vivant:
            self.vivant.kill()
            self.vivant.wait()
        self.tmp.cleanup()

    def outil(self, *args, code=0):
        p = subprocess.run([OUTIL, *args], env=self.env, capture_output=True, text=True, timeout=300)
        self.assertEqual(p.returncode, code, p.stdout + p.stderr)
        return p.stdout + p.stderr

    def amorcer(self):
        self.outil("amorcer", "--historique", json.dumps(
            {"le": "2026-12-27T16:23:00-05:00", "code": "R002", "chemin": "~/salix/repos/parti", "action": "supprimer",
             "resultat": "fait", "texte": "supprimé le 27 déc. à 16 h 23, sur la parole de Gérico"}))

    def etat(self, nom):
        return json.loads((Path(self.env["CD_ETAT"]) / nom).read_text())

    def plan(self):
        return json.loads((Path(self.env["QR_CONFIG"]) / "menage-carte.json").read_text())

    def envoi(self, envoi, code, actions, pin="ok", auteur="gerico", test=False):
        """Un envoi de la carte tel que le service le garde : le statut du PIN, jamais sa valeur."""
        f = Path(self.env["QR_ETAT"]) / "menage-carte" / "reponses.jsonl"
        f.parent.mkdir(parents=True, exist_ok=True)
        with open(f, "a") as fh:
            fh.write(json.dumps({"id": envoi, "plan": "menage-carte", "question": code, "texte": "ACTIONS " + actions,
                                 "recu_a": "2026-12-28T03:00:00-05:00", "auteur": auteur, "auteur_nom": "Gérico",
                                 "test": test, "pin": pin, "fil": "A4-menage-carte-261227"}) + "\n")
        return envoi

    def code(self, chemin):
        return self.etat("registre.json")["chemins"]["~" + str(chemin)[len(str(self.h)):]]

    def test_scan_codes_et_carte(self):
        self.amorcer()
        self.assertIn("registre existe déjà", self.outil("amorcer", code=1))
        sortie = self.outil("publier", "--revoquer")
        self.assertRegex(sortie, r"https://media\.example\.org/questions/[0-9a-f]{16}/menage-carte\.html")
        c = self.etat("cartes/carte-1.json")
        par = {p["id"]: p for p in c["points"]}
        self.assertEqual(par["R002"]["classe"], "disparu")
        self.assertIn("parole de Gérico", par["R002"]["raison"])
        self.assertEqual(par["R003"]["classe"], "proposable")          # arbre propre
        self.assertEqual(par["R001"]["classe"], "protege")             # dépôt principal d'un arbre
        self.assertEqual(par["R001"]["distant"], "essai/projet")       # jamais l'adresse réécrite
        self.assertNotIn(self.tmp.name, json.dumps(c))
        nouveaux = sorted(p["chemin"] for p in c["points"] if p.get("nouveau"))
        self.assertEqual(nouveaux, ["~/.agents/briefs/x/src", "~/salix/repos/projet-copie", "~/workspace/seul"])
        self.assertTrue(all(int(p["id"][1:]) >= 4 for p in c["points"] if p.get("nouveau")))   # R004 et la suite
        self.assertEqual(c["compteur"], {"presents": 5, "avant": 3, "avant_nom": "le 24 déc.", "disparus": 1, "nouveaux": 3})
        brief = next(p for p in c["points"] if p["chemin"] == "~/.agents/briefs/x/src")
        self.assertEqual(brief["classe"], "protege")
        plan = self.plan()
        self.assertEqual(plan["carte"]["derniere"]["numero"], 1)
        self.assertEqual([q["id"] for q in plan["questions"]][-1], "LOT")
        self.assertFalse(next(q for q in plan["questions"] if q["id"] == "R002")["formulaire"])
        histo = [json.loads(l) for l in (Path(self.env["CD_ETAT"]) / "historique.jsonl").read_text().splitlines()]
        self.assertEqual(sorted(h["action"] for h in histo), ["arrive", "arrive", "arrive", "supprimer"])

    def test_supprimer_un_arbre_propre(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        code = self.code(self.arbre)
        self.assertIn("tout passe", self.outil("verifier", code))
        sortie = self.outil("agir", code, "supprimer", "--envoi", self.envoi("R003-essai", code, "supprimer"))
        self.assertIn("worktree remove", sortie)
        self.assertFalse(self.arbre.exists())
        self.assertIn("12-essai", sh("git", "branch", cwd=self.principal, env=self.env))   # la branche reste
        note = next(q for q in self.plan()["questions"] if q["id"] == code)["note"]
        self.assertIn("R003-essai", note)
        self.outil("publier")
        c2 = self.etat("cartes/carte-2.json")
        self.assertEqual(next(p for p in c2["points"] if p["id"] == code)["classe"], "disparu")
        self.assertEqual(c2["compteur"]["disparus"], 1)
        self.assertEqual(c2["compteur"]["avant_nom"], "la carte n°1")
        self.assertEqual(next(p for p in c2["points"] if p["id"] == "R002")["classe"], "disparu")  # reste éteint
        self.assertEqual(self.plan()["carte"]["derniere"]["numero"], 2)

    def test_refus_par_v3_v4_v5_puis_archive(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        code = self.code(self.copie)
        v = json.loads(self.outil("verifier", code, "--json", code=2))
        self.assertEqual(v["bloquent"], ["V3", "V5"])                   # V4 passe : le dépôt principal garde tout
        self.assertIn(".env", v["faits"]["V5"][0])
        sortie = self.outil("agir", code, "supprimer", "--envoi", self.envoi("e1", code, "supprimer"), code=2)
        self.assertIn("Je n'ai pas supprimé", sortie)
        self.assertIn("Raison : V3", sortie)
        self.assertTrue(self.copie.exists())
        sortie = self.outil("agir", code, "archiver", "--envoi", self.envoi("e2", code, "archiver"))
        self.assertIn("Archivé puis supprimé", sortie)
        self.assertFalse(self.copie.exists())
        zips = list((self.h / "salix/archives").glob("*-%s.zip" % code))
        self.assertEqual(len(zips), 1)
        noms = sh("unzip", "-Z1", str(zips[0]))
        self.assertIn("projet-copie/.env", noms)
        self.assertIn("projet-copie/.git/", noms)
        info = list((self.h / ".local/share/Trash/info").glob("*.trashinfo"))
        self.assertEqual(len(info), 1)
        self.assertIn("projet-copie", info[0].read_text())

    def test_sans_distant_et_zone_protegee(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        v = json.loads(self.outil("verifier", self.code(self.seul), "--json", code=2))
        self.assertIn("V4", v["bloquent"])
        self.assertIn("aucun distant", v["faits"]["V4"][0])
        v = json.loads(self.outil("verifier", self.code(self.brief), "--json", code=2))
        self.assertIn("V1", v["bloquent"])
        sortie = self.outil("agir", self.code(self.brief), "archiver", "--envoi",
                            self.envoi("e3", self.code(self.brief), "archiver"), code=2)
        self.assertIn("Raison : V1", sortie)
        self.assertTrue(self.brief.exists())

    def test_un_dossier_vivant_n_est_jamais_touche(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        self.vivant = subprocess.Popen(["sleep", "60"], cwd=str(self.arbre))
        time.sleep(0.2)
        code = self.code(self.arbre)
        v = json.loads(self.outil("verifier", code, "--json", "--action", "archiver", code=2))
        self.assertEqual(v["bloquent"], ["V2"])
        self.outil("agir", code, "archiver", "--envoi", self.envoi("e4", code, "archiver"), code=2)
        self.assertTrue(self.arbre.exists())
        self.assertFalse((self.h / "salix/archives").exists() and any((self.h / "salix/archives").iterdir()))

    def test_garder_pousser_et_demandes(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        code = self.code(self.arbre)
        self.outil("agir", code, "garder", "--envoi", "e5")
        self.outil("publier")
        p = next(p for p in self.etat("cartes/carte-2.json")["points"] if p["id"] == code)
        self.assertEqual((p["classe"], p["garde"]), ("garder", True))
        self.outil("agir", code, "ne-plus-garder", "--envoi", "e6")
        self.assertEqual(self.etat("garder.json"), [])
        sortie = self.outil("agir", self.code(self.copie), "pousser", "--envoi", "e7", code=3)
        self.assertIn("Confirme dans le terminal", sortie)
        self.assertTrue(self.copie.exists())

    def test_un_paquet_installe_depuis_le_dossier_le_garde(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        site = Path(self.tmp.name) / "conda/envs/essai/lib/python3.10/site-packages"
        di = site / "projet-0.1.dist-info"
        di.mkdir(parents=True)
        (di / "direct_url.json").write_text(json.dumps({"dir_info": {"editable": True},
                                                        "url": "file://" + str(self.arbre)}))
        self.env["CD_SITES_PYTHON"] = str(Path(self.tmp.name) / "conda/envs/*/lib/python3*/site-packages")
        code = self.code(self.arbre)
        v = json.loads(self.outil("verifier", code, "--json", "--action", "archiver", code=2))
        self.assertEqual(v["bloquent"], ["V2"])
        self.assertIn("le paquet Python projet, installé depuis ce dossier dans l'environnement essai", v["faits"]["V2"])
        self.outil("agir", code, "supprimer", "--envoi", self.envoi("e7", code, "supprimer"), code=2)
        self.assertTrue(self.arbre.exists())

    def test_un_sous_module_reste_avec_son_depot(self):
        """R021, 29 déc. : EchoThreads/llms est un sous-module ; son historique est dans EchoThreads/.git/modules."""
        g = lambda *a: subprocess.run(["git", "-c", "protocol.file.allow=always", *a], cwd=str(self.principal),
                                      env=self.env, check=True, capture_output=True)
        g("submodule", "add", str(self.seul), "sous")
        g("commit", "-m", "sous-module")
        self.amorcer()
        self.outil("publier", "--revoquer")
        point = next(p for p in self.derniere_carte()["points"] if p["chemin"] == "~/salix/repos/projet/sous")
        self.assertEqual(point["classe"], "garder", point["raison"])
        self.assertIn("sous-module de ~/salix/repos/projet", point["raison"])
        self.assertFalse(point["arbre"])
        code = point["id"]
        v = json.loads(self.outil("verifier", code, "--json", "--action", "archiver", code=2))
        self.assertIn("V1", v["bloquent"])
        self.outil("agir", code, "archiver", "--envoi", self.envoi("e8", code, "supprimer, archiver"), code=2)
        self.assertTrue((self.principal / "sous" / "b.txt").exists())

    def test_pas_de_suppression_sans_pin_verifie(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        self.assertIn("motif", self.plan()["pin"])
        code = self.code(self.arbre)
        for envoi, pin, auteur, test, actions, raison in (
                ("s1", None, "gerico", False, "supprimer", "pas de PIN vérifié"),
                ("s2", "ok", "test", True, "supprimer", "envoi de test"),
                ("s3", "ok", "gerico", False, "garder", "ne demande pas"),
                ("absent", None, None, None, None, "introuvable")):
            if actions:
                self.envoi(envoi, code, actions, pin=pin, auteur=auteur, test=test)
            sortie = self.outil("agir", code, "supprimer", "--envoi", envoi, code=2)
            self.assertIn(raison, sortie)
            self.assertTrue(self.arbre.exists())
        self.assertIn("Supprimé", self.outil("agir", code, "supprimer", "--envoi", self.envoi("s4", code, "supprimer", pin="cree")))
        self.assertFalse(self.arbre.exists())

    def test_parole_tapee_dans_le_terminal(self):
        self.amorcer()
        self.outil("publier", "--revoquer")
        code = self.code(self.arbre)
        self.assertIn("Supprimé", self.outil("agir", code, "supprimer", "--parole-terminal"))
        h = [json.loads(l) for l in (Path(self.env["CD_ETAT"]) / "historique.jsonl").read_text().splitlines()][-1]
        self.assertTrue(h["envoi"].startswith("terminal-"))
        self.assertIn("terminal", h["parole"])
        d_ou = "mot de Gérico dans son fil, relayé par Sugi"
        self.assertIn("Archivé", self.outil("agir", self.code(self.copie), "archiver", "--parole-terminal", d_ou))
        h = [json.loads(l) for l in (Path(self.env["CD_ETAT"]) / "historique.jsonl").read_text().splitlines()][-1]
        self.assertEqual(h["parole"], d_ou)

    def test_la_copie_gardee_devient_la_racine(self):
        """Un dépôt déménagé (R016, 29 déc.) : le dossier neuf gardé devient la racine, l'ancien une copie."""
        neuf = Path(self.env["CD_MAISON"]) / "na/workspace/projet"
        subprocess.run(["git", "clone", "-q", "git@github.com:essai/projet.git", str(neuf)], check=True,
                       env=self.env, capture_output=True)
        self.amorcer()
        self.outil("publier", "--revoquer")
        point = lambda chemin: next(p for p in self.derniere_carte()["points"] if p["chemin"] == chemin)
        self.assertEqual(point("~/na/workspace/projet")["zone"], "Z0")
        self.assertEqual(point("~/na/workspace/projet")["classe"], "proposable")
        code = point("~/na/workspace/projet")["id"]
        self.outil("agir", code, "garder", "--parole-terminal")
        self.outil("publier")
        self.assertTrue(point("~/na/workspace/projet")["racine"])
        self.assertEqual(point("~/na/workspace/projet")["classe"], "garder")
        self.assertFalse(point("~/salix/repos/projet-copie")["racine"])

    def derniere_carte(self):
        d = Path(self.env["CD_ETAT"]) / "cartes"
        return json.loads(max(d.glob("carte-*.json"), key=lambda p: int(p.stem.split("-")[1])).read_text())

    def test_garde_des_mots_interdits(self):
        self.amorcer()
        sh("git", "checkout", "-q", "-b", "ghp_abcdefabcdefabcdef", cwd=self.copie, env=self.env)
        sortie = self.outil("publier", "--revoquer", code=1)
        self.assertIn("garde des mots interdits", sortie)
        self.assertFalse((Path(self.env["CD_ETAT"]) / "cartes.json").exists())
        self.assertFalse((Path(self.env["QR_ETAT"]) / "menage-carte" / "publications.json").exists())


if __name__ == "__main__":
    unittest.main()
