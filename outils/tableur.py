"""Conversion entre le tableur « Cartes JCJ — Undercity » et jeu/donnees/cartes.json.

Le tableur a deux onglets de saisie :
- Cartes : une ligne par carte (identité, passive ou non, effets de l'action) ;
- Règles : une ligne par règle (passif ou déclencheur), rattachée à une carte par son nom.

Usage :
  python3 outils/tableur.py vers-tableur            -> écrit cartes_lignes.json et regles_lignes.json
  python3 outils/tableur.py depuis-tableur C.json R.json  -> réécrit jeu/donnees/cartes.json
(les fichiers de lignes sont des listes de lignes, en-tête compris, telles que lues dans le tableur)
"""
import json
import re
import sys
import unicodedata

CARTES_JSON = "jeu/donnees/cartes.json"

FACTIONS = {"HR": "Hommes-rats", "G": "Garde"}
TYPES = {"troupe": "Troupe", "equipement": "Équipement", "sort": "Sort", "materiel": "Matériel", "tactique": "Tactique"}
FAMILLES = {"vermine": "Vermine", "mutation": "Mutation", "ingenieurs": "Ingénieurs", "assassin": "Assassin",
            "formation": "Formation", "entrainement": "Entraînement", "loyaute": "Loyauté", "magie": "Magie"}
FORMES = {"1": "1 case", "2h": "2 cases en ligne", "2v": "2 cases en colonne", "3h": "3 cases en ligne",
          "3v": "3 cases en colonne", "L1": "Coin ┌", "L2": "Coin ┐", "L3": "Coin └", "L4": "Coin ┘"}
EFFETS_ACTION = {"degats": "Dégâts", "bouclier": "Bouclier", "soin": "Soin", "poison": "Poison", "brulure": "Brûlure",
                 "ralentir": "Ralentir (places)", "gel": "Gel (places)", "peste": "Peste (manches)", "ferveur": "Ferveur (manches)"}
GENRES = {"passif": "Passif", "declencheur": "Déclencheur"}
QUAND = {"debut": "Début du combat", "agit": "Quand une carte agit", "recrue": "Quand on recrute une carte",
         "pv_moitie": "Sous 50 % des PV"}
EFFETS = {"degats": "+ Dégâts", "bouclier": "+ Bouclier", "soin": "+ Soin", "poison": "+ Poison",
          "brulure": "+ Brûlure", "principale": "+ Valeur principale", "hate": "Hâte (places)",
          "ralentir": "Ralentir (places)", "gel": "Gel (places)", "peste": "Peste (manches)", "ferveur": "Ferveur (manches)"}
ZONES = {"soi": "Elle-même", "adjacentes": "Adjacentes", "diagonales": "Diagonales", "voisines": "Voisines (côtés + diagonales)",
         "gauche": "À gauche", "droite": "À droite", "haut": "Au-dessus", "bas": "En dessous",
         "ligne": "Même ligne (au moins une case)", "ligne_entiere": "Même ligne (toutes les cases)",
         "colonne": "Même colonne (au moins une case)", "colonne_entiere": "Même colonne (toutes les cases)",
         "toutes": "Toutes mes autres cartes", "adverses": "Cartes adverses",
         "adverse_prochaine": "Carte adverse la plus proche d'agir",
         "adverse_rapide": "Carte adverse la plus rapide",
         "seigneur_adverse": "Seigneur adverse", "mon_seigneur": "Mon seigneur"}
FILTRES = {"": "Toutes", "meme_famille": "Sa famille principale", **TYPES, **FAMILLES}
# Cible de l'action : cartes adverses (Ralentir, Gel, Peste) ou mes cartes (Ferveur) ; vide = par défaut.
CIBLES_ACTION = {k: ("Toutes les cartes adverses" if k == "adverses" else v) for k, v in ZONES.items()
                 if k not in ("seigneur_adverse", "mon_seigneur")}
NOMBRES = {"": "Toutes", "un": "Une seule (la plus proche d'agir)"}
DUREES = {"combat": "Ce combat", "incursion": "Toute l'incursion"}

ENTETE_CARTES = ["Nom", "Faction", "Rang", "Famille principale", "Autres familles", "Types", "Forme", "Passive",
                 "Effet 1", "Valeur 1", "Effet 2", "Valeur 2", "Cible de l'action", "Illustration", "Id", "Notes"]
ENTETE_REGLES = ["Carte", "Genre", "Quand", "Source", "Filtre source", "Effet", "Valeur", "Cible", "Filtre cible",
                 "Nombre de cibles", "Multiplié par (nombre de cartes…)", "Filtre multiplicateur", "Durée", "Notes"]


def _inverse(d):
    return {v: k for k, v in d.items()}


def _liste(cellule):
    if not cellule:
        return []
    if isinstance(cellule, list):   # cellule à plusieurs choix lue comme une liste
        return [str(x).strip() for x in cellule if str(x).strip()]
    return [x.strip() for x in str(cellule).split(",") if x.strip()]


def _nombre(v):
    if v is None or v == "":
        return None
    if isinstance(v, dict):
        v = v.get("number", v.get("value"))
    f = float(str(v).replace(",", "."))
    return int(f) if f == int(f) else f


def _filtre_vers(f):
    """Filtre du jeu (« vermine,ingenieurs ») -> cellule (« Vermine, Ingénieurs »)."""
    return ", ".join(FILTRES[x] for x in f.split(",")) if f else FILTRES[""]


def _id(nom, pris):
    base = unicodedata.normalize("NFKD", nom).encode("ascii", "ignore").decode().lower()
    base = re.sub(r"[^a-z0-9]+", "_", base).strip("_") or "carte"
    i, r = 2, base
    while r in pris:
        r = "%s_%d" % (base, i)
        i += 1
    return r


def vers_tableur(cartes):
    lignes = [ENTETE_CARTES]
    regles = [ENTETE_REGLES]
    for c in cartes:
        fam = c.get("familles", [])
        act = list(c.get("action", {}).items())
        while len(act) < 2:
            act.append((None, None))
        lignes.append([c["nom"], FACTIONS[c["faction"]], "'%d" % c.get("rang", 1),
                       FAMILLES.get(fam[0]) if fam else None, ", ".join(FAMILLES[f] for f in fam[1:]) or None,
                       ", ".join(TYPES[t] for t in c.get("types", [])), FORMES[c["forme"]], "oui" if c.get("passive") else None,
                       EFFETS_ACTION.get(act[0][0]), act[0][1], EFFETS_ACTION.get(act[1][0]), act[1][1],
                       CIBLES_ACTION[c["cible"]] if c.get("cible") else None, c.get("image"), c["id"], c.get("notes")])
        for r in c.get("regles", []):
            passif = r.get("genre") == "passif"
            regles.append([c["nom"], GENRES[r["genre"]],
                           None if passif else QUAND[r["quand"]],
                           ZONES[r.get("source", "soi")] if not passif and r.get("quand") == "agit" else None,
                           _filtre_vers(r.get("source_filtre", "")) if not passif and r.get("quand") in ("agit", "recrue") else None,
                           EFFETS[r["effet"]], r.get("valeur"), ZONES[r.get("cible", "soi")], _filtre_vers(r.get("filtre", "")),
                           NOMBRES[r.get("nombre", "")] if r.get("nombre") else None,
                           ZONES[r["par"]] if r.get("par") else None,
                           _filtre_vers(r.get("par_filtre", "")) if r.get("par") else None,
                           None if passif else DUREES[r.get("duree", "combat")], r.get("notes")])
    return lignes, regles


def depuis_tableur(lignes, regles):
    """Lignes lues dans le tableur (en-tête compris) -> liste de cartes. Lève ValueError sur une valeur inconnue."""
    def cle(table, valeur, quoi, ligne):
        if valeur is None or valeur == "":
            return None
        inv = _inverse(table)
        if valeur not in inv:
            raise ValueError("%s inconnu(e) « %s » (ligne %d)" % (quoi, valeur, ligne))
        return inv[valeur]

    def filtre(valeur, quoi, ligne):
        """Une cellule à plusieurs choix (« Vermine, Ingénieurs ») -> « vermine,ingenieurs » ; « Toutes » l'emporte."""
        cles = [cle(FILTRES, v, quoi, ligne) for v in _liste(valeur)]
        return "" if "" in cles else ",".join(dict.fromkeys(cles))

    cartes, par_nom, pris = [], {}, set()
    for n, l in enumerate(lignes[1:], start=2):
        l = list(l) + [None] * (len(ENTETE_CARTES) - len(l))
        if not l[0]:
            continue
        nom = str(l[0]).strip()
        ident = (l[14] or "").strip() or _id(nom, pris)
        pris.add(ident)
        familles = [cle(FAMILLES, l[3], "Famille", n)] if l[3] else []
        familles += [cle(FAMILLES, f, "Famille", n) for f in _liste(l[4]) if FAMILLES.get(familles[0] if familles else "") != f]
        action = {}
        for e, v in ((l[8], l[9]), (l[10], l[11])):
            k = cle(EFFETS_ACTION, e, "Effet d'action", n)
            if k and _nombre(v) is not None:
                action[k] = _nombre(v)
        c = {"id": ident, "nom": nom, "faction": cle(FACTIONS, l[1], "Faction", n),
             "types": [cle(TYPES, t, "Type", n) for t in _liste(l[5])], "familles": familles,
             "forme": cle(FORMES, l[6], "Forme", n) or "1", "rang": int(str(l[2] or "1").strip("'")),
             "action": action, "regles": [], "image": l[13] or ""}
        if str(l[7] or "").strip().lower() in ("oui", "x", "1", "vrai"):
            c["passive"] = True
        cible = cle(CIBLES_ACTION, l[12], "Cible de l'action", n)
        if cible:
            c["cible"] = cible
        if l[15]:
            c["notes"] = l[15]
        cartes.append(c)
        par_nom[nom] = c
    for n, l in enumerate(regles[1:], start=2):
        l = list(l) + [None] * (len(ENTETE_REGLES) - len(l))
        if not l[0]:
            continue
        if l[0] not in par_nom:
            raise ValueError("Règle ligne %d : carte inconnue « %s »" % (n, l[0]))
        genre = cle(GENRES, l[1], "Genre", n) or "passif"
        r = {"genre": genre}
        if genre == "declencheur":
            r["quand"] = cle(QUAND, l[2], "Quand", n) or "agit"
            if r["quand"] == "agit":
                r["source"] = cle(ZONES, l[3], "Source", n) or "soi"
            if r["quand"] in ("agit", "recrue"):
                r["source_filtre"] = filtre(l[4], "Filtre source", n)
        r["effet"] = cle(EFFETS, l[5], "Effet", n)
        if not r["effet"]:
            raise ValueError("Règle ligne %d : effet manquant" % n)
        r["valeur"] = _nombre(l[6]) or 0
        r["cible"] = cle(ZONES, l[7], "Cible", n) or "soi"
        r["filtre"] = filtre(l[8], "Filtre cible", n)
        if cle(NOMBRES, l[9], "Nombre de cibles", n):
            r["nombre"] = "un"
        if genre == "passif" and l[10]:
            r["par"] = cle(ZONES, l[10], "Multiplié par", n)
            r["par_filtre"] = filtre(l[11], "Filtre multiplicateur", n)
        if genre == "declencheur":
            r["duree"] = "incursion" if r["quand"] == "recrue" else (cle(DUREES, l[12], "Durée", n) or "combat")
        par_nom[l[0]]["regles"].append(r)
    return cartes


if __name__ == "__main__":
    if sys.argv[1] == "vers-tableur":
        lignes, regles = vers_tableur(json.load(open(CARTES_JSON)))
        json.dump(lignes, open("cartes_lignes.json", "w"), ensure_ascii=False)
        json.dump(regles, open("regles_lignes.json", "w"), ensure_ascii=False)
    else:
        cartes = depuis_tableur(json.load(open(sys.argv[2])), json.load(open(sys.argv[3])))
        open(CARTES_JSON, "w").write(json.dumps(cartes, ensure_ascii=False, indent=1) + "\n")
        print(len(cartes), "cartes,", sum(len(c["regles"]) for c in cartes), "règles")
