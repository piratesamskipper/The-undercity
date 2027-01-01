class_name Cartes
extends RefCounted
## Règles du plateau de cartes : grille 4x3 (ouverte peu à peu avec le niveau du seigneur), formes, placement, niveaux.
## Un plateau est une liste de cartes posées : [{id, niveau, ancre: Vector2i}].
## La réserve est une grille 4x3 entièrement ouverte, au même format.

const COLONNES := 4
const RANGEES := 3
const GRILLE := Vector2i(COLONNES, RANGEES)
## Cases ouvertes du plateau selon le niveau du seigneur (en partant du coin haut-gauche).
const OUVERTURES := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3), Vector2i(4, 3)]

## Cases occupées par chaque forme, à partir de l'ancre (coin haut-gauche de la forme).
const FORMES := {
	"1": [Vector2i(0, 0)],
	"2h": [Vector2i(0, 0), Vector2i(1, 0)],
	"2v": [Vector2i(0, 0), Vector2i(0, 1)],
	"3h": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"3v": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)],
	"L1": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],   # coin en haut à gauche
	"L2": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],   # coin en haut à droite
	"L3": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],   # coin en bas à gauche
	"L4": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],   # coin en bas à droite
	# formes des cartes légendaires (4 cases), qu'on n'obtient qu'en réalisant leur motif
	"O4": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],   # carré
	"T4": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)],   # T
}

## Types de cartes, communs aux deux factions. Une carte en a un ou plusieurs (le premier donne sa couleur).
const NOMS_TYPES := {
	"troupe": "Troupe", "equipement": "Équipement", "sort": "Sort", "materiel": "Matériel", "tactique": "Tactique",
}
const COULEURS_TYPES := {
	"troupe": Color(0.6, 0.22, 0.18), "equipement": Color(0.3, 0.38, 0.5), "sort": Color(0.42, 0.25, 0.55),
	"materiel": Color(0.5, 0.38, 0.15), "tactique": Color(0.25, 0.48, 0.25),
}


## Familles (mots-clés) : les effets déclenchés visent la famille principale d'une carte (la première).
## Familles propres à chaque faction (version de test).
const FAMILLES := {
	"vermine": "Vermine", "mutation": "Mutation", "ingenieurs": "Ingénieurs", "assassin": "Assassin",
	"formation": "Formation", "entrainement": "Entraînement", "loyaute": "Loyauté", "magie": "Magie",
	"imperiale": "Garde impériale",
}
const FAMILLES_FACTION := {
	"HR": ["vermine", "mutation", "ingenieurs", "assassin"],
	"G": ["imperiale", "formation", "entrainement", "loyaute", "magie"],
}


static func types(def: Dictionary) -> Array:
	if def.has("types"):
		return def["types"]
	return [def["type"]] if def.has("type") else []


static func type_principal(def: Dictionary) -> String:
	var t := types(def)
	return t[0] if not t.is_empty() else ""


static func texte_types(def: Dictionary) -> String:
	return " · ".join(types(def).map(func(t): return NOMS_TYPES.get(t, t)))
## Ordre de priorité pour la valeur principale d'une carte (celle que renforcent meute, élan, croissance).
const PRINCIPALES := ["degats", "bouclier", "soin", "poison", "brulure"]


static func familles(def: Dictionary) -> Array:
	return def.get("familles", [])


static func famille(def: Dictionary) -> String:
	var f := familles(def)
	return f[0] if not f.is_empty() else ""


static func nom_famille(f: String) -> String:
	return FAMILLES.get(f, f.capitalize())


static func texte_familles(def: Dictionary) -> String:
	return " · ".join(familles(def).map(func(f): return nom_famille(f)))


## Clé de la valeur principale d'un jeu d'effets (dégâts, sinon bouclier, soin, poison), "" si aucune.
static func principale(effets: Dictionary) -> String:
	for k in PRINCIPALES:
		if effets.has(k):
			return k
	return ""


## Effets de l'action d'une carte posée (niveau et bonus d'incursion compris).
static func valeurs(def: Dictionary, carte: Dictionary) -> Dictionary:
	var n := int(carte.get("niveau", 1))
	var eff := {}
	var act := action(def)
	for k in act:
		eff[k] = float(act[k]) * multiplicateur_effet(k, n)
	var b := bonus(carte)
	for k in b:
		var cle: String = principale(eff) if k == "principale" else k
		if eff.has(cle):
			eff[cle] += float(b[k])
	return eff


## Bonus gagnés pour toute l'incursion : {effet: valeur}. (Ancien format : un nombre sur la valeur principale.)
static func bonus(carte: Dictionary) -> Dictionary:
	var b = carte.get("bonus", {})
	if b is Dictionary:
		return b
	return {"principale": float(b)} if float(b) != 0.0 else {}


static func ajouter_bonus(carte: Dictionary, effet: String, v: float) -> void:
	var b := bonus(carte).duplicate()
	b[effet] = float(b.get(effet, 0.0)) + v
	carte["bonus"] = b


static func fusionner_bonus(a: Dictionary, b: Dictionary) -> Dictionary:
	var r := bonus(a).duplicate()
	var bb := bonus(b)
	for k in bb:
		r[k] = float(r.get(k, 0.0)) + float(bb[k])
	return r


static func texte_bonus(carte: Dictionary) -> String:
	var morceaux := []
	var b := bonus(carte)
	for k in b:
		if float(b[k]) != 0.0:
			morceaux.append("+%s %s" % [_nombre(b[k]), NOMS_EFFETS.get(k, k)])
	return ", ".join(morceaux)


## Niveau 1, 2, 3 : ×1, ×2, ×4 (une fusion double la carte).
static func multiplicateur(niveau: int) -> float:
	return pow(2.0, niveau - 1)


## Les durées (ralentir, gel, hâte) montent moins vite : ×1, ×1,5, ×2.
static func multiplicateur_effet(effet: String, niveau: int) -> float:
	if effet in EFFETS_DUREE or effet == "pieces":
		return 1.0 + 0.5 * (niveau - 1)
	return multiplicateur(niveau)


# --- Règles des cartes -------------------------------------------------------
# Une carte a une action (recharge + effets) et des règles :
#   passif      : {genre, effet, valeur, cible, filtre, par?, par_filtre?}
#   déclencheur : {genre, quand, source?, source_filtre?, effet, valeur, cible, filtre, duree}

## Effets possibles d'une action (sur le seigneur adverse ou le sien, ou la carte adverse la plus proche d'agir).
const EFFETS_ACTION := ["degats", "bouclier", "soin", "poison", "brulure", "ralentir", "gel", "peste", "ferveur"]
## Effets d'action qui visent des cartes : adverses (contrôle) ou alliées (ferveur).
const CONTROLES := ["ralentir", "gel", "peste"]
const SOUTIENS := ["ferveur"]
## Peste : valeurs ×0,5 ; ferveur : ×1,5 (les deux ensemble : ×0,75).
const FACTEUR_PESTE := 0.5
const FACTEUR_FERVEUR := 1.5
const VALEURS_PUISSANCE := ["degats", "bouclier", "soin", "poison", "brulure"]
const NOMS_EFFETS := {
	"degats": "dégâts", "bouclier": "bouclier", "soin": "soin", "poison": "poison", "brulure": "brûlure",
	"principale": "valeur principale", "hate": "places d'avance",
	"ralentir": "places de recul", "gel": "places de recul (gel)", "peste": "manches de peste", "ferveur": "manches de ferveur",
	"pieces": "pièces de récupération", "riposte": "dégâts de riposte", "butin": "butin par pièce restante",
	"memoire": "pour toute l'incursion",
}
## Effets qui renforcent une valeur de carte (les autres décalent la carte dans la file).
const EFFETS_VALEUR := ["degats", "bouclier", "soin", "poison", "brulure", "principale"]
## Effets de durée (places dans la file, ou manches pour peste et ferveur), qui montent moins vite avec le niveau.
const EFFETS_DUREE := ["ralentir", "gel", "hate", "peste", "ferveur"]
## Ralentir : la recharge avance 1,5 fois moins vite. Brûlure : perd 25 % de ses charges à chaque seconde.
const FACTEUR_RALENTI := 1.5
const DECLIN_BRULURE := 0.75
const ZONES := {
	"soi": "elle-même", "adjacentes": "cartes adjacentes", "diagonales": "cartes en diagonale",
	"voisines": "cartes voisines", "gauche": "carte à gauche", "droite": "carte à droite",
	"haut": "carte au-dessus", "bas": "carte en dessous",
	"ligne": "cartes de sa ligne", "ligne_entiere": "cartes sur les mêmes lignes",
	"colonne": "cartes de sa colonne", "colonne_entiere": "cartes sur les mêmes colonnes",
	"toutes": "toutes mes autres cartes", "adverses": "cartes adverses",
	"adverse_prochaine": "carte adverse la plus proche d'agir",
	"adverse_rapide": "carte adverse la plus rapide",
	"seigneur_adverse": "seigneur adverse", "mon_seigneur": "mon seigneur", "attaquant": "l'attaquant",
}
## Cibles adverses possibles de l'action (Ralentir, Gel, Peste) ; les autres zones (alliées) servent à la Ferveur.
const CIBLES_ADVERSES := ["adverse_prochaine", "adverse_rapide", "adverses"]
const QUAND := {
	"debut": "Début du combat", "agit": "Quand une carte agit", "recrue": "Quand on recrute une carte",
	"pv_moitie": "Quand mon seigneur passe sous 50 % de PV",
	"mort": "Quand elle meurt", "premiere_ligne": "Quand elle arrive en première ligne",
	"voisines": "Quand ses voisines changent", "ordre": "Quand elle reçoit un ordre",
	"frappee": "Quand elle est frappée", "fin_combat": "En fin de combat gagné",
}
const DUREES := {"combat": "ce combat", "incursion": "toute l'incursion"}


static func action(def: Dictionary) -> Dictionary:
	if def.has("action"):
		return def["action"]
	return normaliser(def.duplicate(true))["action"]


## Qui vise un effet d'action sur des cartes. Ralentir, Gel, Peste : la colonne si elle désigne des cartes
## adverses, sinon la carte adverse la plus proche d'agir. Ferveur : la colonne si elle désigne mes cartes,
## sinon les cartes adjacentes.
static func cible_action(def: Dictionary, effet := "gel") -> String:
	var c: String = def.get("cible", "")
	if effet in SOUTIENS:
		return c if ZONES.has(c) and not c in CIBLES_ADVERSES and not c in ["seigneur_adverse", "mon_seigneur"] else "adjacentes"
	return c if c in CIBLES_ADVERSES else "adverse_prochaine"


## Multiplicateur de puissance d'une carte en combat (peste, ferveur).
static func facteur_puissance(etat: Dictionary) -> float:
	var f := 1.0
	if float(etat.get("peste", 0.0)) > 0.0:
		f *= FACTEUR_PESTE
	if float(etat.get("ferveur", 0.0)) > 0.0:
		f *= FACTEUR_FERVEUR
	return f


## Valeur sous peste / ferveur : arrondie, au moins 1.
static func puissance(v: float, f: float) -> float:
	if f == 1.0 or v <= 0.0:
		return v
	return maxf(1.0, roundf(v * f))


static func regles(def: Dictionary) -> Array:
	if def.has("regles"):
		return def["regles"]
	return normaliser(def.duplicate(true))["regles"]


## Convertit une carte de l'ancien format (« effets ») en action + règles. Modifie et renvoie `def`.
static func normaliser(def: Dictionary) -> Dictionary:
	if def.has("action") and def.has("regles"):
		return def
	var e: Dictionary = def.get("effets", {})
	var act := {}
	var r := []
	var biais := e.has("en_biais")
	var voisins := "diagonales" if biais else "adjacentes"
	if not passive(def):
		for k in EFFETS_ACTION:
			if e.has(k):
				act[k] = e[k]
	if e.has("renfort"):
		r.append({"genre": "passif", "effet": "degats", "valeur": e["renfort"], "cible": voisins, "filtre": ""})
	if e.has("hate"):
		r.append({"genre": "declencheur", "quand": "agit", "source": "soi", "effet": "hate", "valeur": e["hate"],
			"cible": voisins, "filtre": "", "duree": "combat"})
	if e.has("meute"):
		r.append({"genre": "passif", "effet": "principale", "valeur": e["meute"], "cible": "soi", "filtre": "",
			"par": "toutes", "par_filtre": "meme_famille"})
	if e.has("elan"):
		r.append({"genre": "declencheur", "quand": "agit", "source": "toutes", "source_filtre": "meme_famille",
			"effet": "principale", "valeur": e["elan"], "cible": "soi", "filtre": "", "duree": "combat"})
	if e.has("croissance"):
		r.append({"genre": "declencheur", "quand": "recrue", "source_filtre": "meme_famille",
			"effet": "principale", "valeur": e["croissance"], "cible": "soi", "filtre": "", "duree": "incursion"})
	if e.has("charge"):
		r.append({"genre": "declencheur", "quand": "agit", "source": "soi", "effet": "hate", "valeur": e["charge"],
			"cible": "toutes", "filtre": "meme_famille", "duree": "combat"})
	def["action"] = act
	def["regles"] = r
	def.erase("effets")
	return def


## La carte `cible` passe-t-elle le filtre d'une règle portée par `porteur` ?
## Filtre : "" (toutes), un type, une famille, ou "meme_famille" (contient la famille principale du porteur).
## Un filtre peut en réunir plusieurs, séparés par des virgules (« vermine,ingenieurs ») : il suffit d'un.
static func filtre_ok(cible: Dictionary, filtre: String, porteur: Dictionary) -> bool:
	if filtre == "" or filtre == "tous":
		return true
	if "," in filtre:
		for f in filtre.split(",", false):
			if filtre_ok(cible, f.strip_edges(), porteur):
				return true
		return false
	if filtre == "meme_famille":
		return famille(porteur) != "" and famille(porteur) in familles(cible)
	if filtre == "meme_carte":
		return cible.get("id", "") == porteur.get("id", "_")
	return filtre in types(cible) or filtre in familles(cible)


static func nom_filtre(filtre: String) -> String:
	if filtre == "" or filtre == "tous":
		return ""
	if "," in filtre:
		var noms := []
		for f in filtre.split(",", false):
			noms.append(nom_filtre(f.strip_edges()))
		return " ou ".join(noms)
	if filtre == "meme_famille":
		return "sa famille"
	if filtre == "meme_carte":
		return "identique"
	return NOMS_TYPES.get(filtre, FAMILLES.get(filtre, filtre))


## Zones au datif (« +3 dégâts à la carte à gauche »).
const A_ZONES := {
	"soi": "à elle-même", "adjacentes": "aux cartes adjacentes", "diagonales": "aux cartes en diagonale",
	"voisines": "aux cartes voisines", "gauche": "à la carte à gauche", "droite": "à la carte à droite",
	"haut": "à la carte au-dessus", "bas": "à la carte en dessous", "ligne": "aux cartes de sa ligne",
	"ligne_entiere": "aux cartes sur les mêmes lignes", "colonne": "aux cartes de sa colonne",
	"colonne_entiere": "aux cartes sur les mêmes colonnes", "toutes": "à mes autres cartes",
	"adverses": "aux cartes adverses", "adverse_prochaine": "à la carte adverse la plus proche d'agir",
	"adverse_rapide": "à la carte adverse la plus rapide",
	"seigneur_adverse": "au seigneur adverse", "mon_seigneur": "à mon seigneur", "attaquant": "à l'attaquant",
}
## Zones en complément d'une carte (« une carte de sa ligne »).
const DE_ZONES := {
	"adjacentes": "adjacente", "diagonales": "en diagonale", "voisines": "voisine", "gauche": "à sa gauche",
	"droite": "à sa droite", "haut": "au-dessus d'elle", "bas": "en dessous d'elle", "ligne": "de sa ligne",
	"ligne_entiere": "sur les mêmes lignes", "colonne": "de sa colonne", "colonne_entiere": "sur les mêmes colonnes",
	"toutes": "alliée", "adverses": "adverse", "adverse_prochaine": "adverse", "adverse_rapide": "adverse",
}


static func _une_carte(zone: String, filtre: String) -> String:
	var t := "une carte"
	var z: String = DE_ZONES.get(zone, "")
	if z != "":
		t += " " + z
	var f := nom_filtre(filtre)
	if f != "":
		t += " (%s)" % f
	return t


## Index des cartes d'un même plateau dans une zone autour de la carte i.
static func zone_cartes(plateau: Array, defs: Dictionary, i: int, zone: String) -> Array:
	if zone == "soi":
		return [i]
	var occ := occupation(plateau, defs)
	var mes := cases(defs[plateau[i]["id"]], plateau[i]["ancre"])
	var res := []
	match zone:
		"adjacentes", "diagonales", "voisines", "gauche", "droite", "haut", "bas":
			var dirs := {
				"adjacentes": [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)],
				"diagonales": [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)],
				"gauche": [Vector2i(-1, 0)], "droite": [Vector2i(1, 0)], "haut": [Vector2i(0, -1)], "bas": [Vector2i(0, 1)],
			}
			var liste: Array = dirs["adjacentes"] + dirs["diagonales"] if zone == "voisines" else dirs[zone]
			var cotes := []
			if zone == "diagonales":   # une carte déjà adjacente n'est pas « en diagonale »
				cotes = zone_cartes(plateau, defs, i, "adjacentes")
			for c in mes:
				for d in liste:
					var v: Vector2i = c + d
					if occ.has(v) and occ[v] != i and not res.has(occ[v]) and not cotes.has(occ[v]):
						res.append(occ[v])
		"ligne", "ligne_entiere", "colonne", "colonne_entiere":
			var en_ligne := zone.begins_with("ligne")
			var miennes := _axes(mes, en_ligne)
			for j in plateau.size():
				if j == i:
					continue
				var siennes := _axes(cases(defs[plateau[j]["id"]], plateau[j]["ancre"]), en_ligne)
				var ok := false
				if zone.ends_with("entiere"):
					ok = siennes == miennes
				else:
					for a in siennes:
						if a in miennes:
							ok = true
				if ok:
					res.append(j)
		"toutes":
			for j in plateau.size():
				if j != i:
					res.append(j)
	return res


static func _axes(cellules: Array, en_ligne: bool) -> Array:
	var r := []
	for c in cellules:
		var a: int = c.y if en_ligne else c.x
		if not r.has(a):
			r.append(a)
	r.sort()
	return r


# --- Textes des règles, pour le joueur ------------------------------------------------------------
# Une seule grammaire : moment → condition → effet → qui en profite. « Cette carte » pour la carte
# elle-même, « vous » et « vos cartes » pour le joueur. Les mots-clés (Hâte, Rang serré, Miroir, Ordre,
# Pièce…) sont expliqués une seule fois, sous la description (voir glossaire()).

## Qui reçoit l'effet (complément après « pour » ou « à »).
const POUR_ZONES := {
	"soi": "cette carte", "adjacentes": "ses voisines", "diagonales": "les cartes en diagonale",
	"voisines": "ses voisines, diagonales comprises", "gauche": "la carte à sa gauche", "droite": "la carte à sa droite",
	"haut": "la carte au-dessus", "bas": "la carte en dessous", "ligne": "les cartes de sa rangée",
	"ligne_entiere": "les cartes sur les mêmes rangées", "colonne": "les cartes de sa colonne",
	"colonne_entiere": "les cartes sur les mêmes colonnes", "toutes": "vos autres cartes",
	"adverses": "les cartes adverses", "adverse_prochaine": "la carte adverse qui agira le plus tôt",
	"adverse_rapide": "la carte adverse la plus rapide", "seigneur_adverse": "le seigneur adverse",
	"mon_seigneur": "votre seigneur", "attaquant": "l'attaquant",
}
## Complément d'une carte comptée (« pour chaque carte de sa rangée »).
const CHAQUE_ZONES := {
	"adjacentes": "voisine", "diagonales": "en diagonale", "voisines": "voisine (diagonales comprises)",
	"ligne": "de sa rangée", "ligne_entiere": "sur les mêmes rangées", "colonne": "de sa colonne",
	"colonne_entiere": "sur les mêmes colonnes", "toutes": "", "gauche": "à sa gauche", "droite": "à sa droite",
	"haut": "au-dessus", "bas": "en dessous",
}
## Explication des mots-clés, affichée une fois sous la description.
const GLOSSAIRE := {
	"Hâte": "la carte avance d'autant de places dans l'ordre d'action de la manche.",
	"Ralenti": "la carte recule d'autant de places dans l'ordre d'action.",
	"Gel": "la carte recule d'autant de places dans l'ordre d'action.",
	"Peste": "les valeurs de la carte sont divisées par deux pendant autant de manches.",
	"Ferveur": "les valeurs de la carte sont multipliées par 1,5 pendant autant de manches.",
	"Rang serré": "la règle ne compte que si la rangée (ou la colonne) de la carte est entièrement remplie des cartes demandées, au début du combat.",
	"Miroir": "la règle ne compte que si la case symétrique (haut ↔ bas) porte la carte demandée, au début du combat.",
	"Ordre": "trois fois par combat, touchez une carte qui n'a pas encore agi pour la faire agir tout de suite (Garde : toute sa rangée agit, à 75 % ; Hommes-rats : le fouet, elle seule, contre 20 % de ses PV). Les règles « Ordre » jouent quand la carte agit ainsi.",
	"Pièces": "les pièces de récupération s'accumulent pendant le combat ; certaines cartes les dépensent.",
	"Riposte": "dégâts infligés aussitôt à la carte qui vient de frapper.",
}


static func _nombre(v) -> String:
	var f := float(v)
	return str(roundi(f)) if absf(f - roundf(f)) < 0.05 else ("%.1f" % f).replace(".", ",")


static func _s(v: float) -> String:
	return "s" if v >= 1.5 else ""


## Nom du filtre pour le joueur (« meme_famille » devient le nom de la famille de la carte).
static func _nom_filtre_carte(filtre: String, def: Dictionary) -> String:
	if filtre == "meme_famille" and famille(def) != "":
		return nom_famille(famille(def))
	if filtre == "meme_carte":
		return "« %s »" % String(def.get("nom", "identique"))
	return nom_filtre(filtre)


## « vos autres cartes Garde impériale », « ses voisines Vermine »…
static func _qui(cible: String, filtre: String, def: Dictionary) -> String:
	var q: String = POUR_ZONES.get(cible, cible)
	var f := _nom_filtre_carte(filtre, def)
	if f != "" and cible != "soi":
		if " cartes " in q + " ":
			q = q.replace("cartes", "cartes " + f)
		elif "voisines" in q:
			q = q.replace("voisines", "voisines " + f)
		else:
			q += " " + f
	return q


## Ce que « valeur principale » veut dire pour cette carte : dégâts, bouclier…
static func _nom_principale(def: Dictionary, pour_soi: bool) -> String:
	if pour_soi and not def.is_empty():
		var p := principale(action(def))
		if p != "":
			return NOMS_EFFETS[p]
	return "à leur action" if not pour_soi else "à son action"


## « les cartes » → « des cartes », « ses voisines » → « de ses voisines ».
static func _de(qui: String) -> String:
	if qui.begins_with("les "):
		return "des " + qui.substr(4)
	if qui.begins_with("le "):
		return "du " + qui.substr(3)
	return "de " + qui


## Nom d'un effet accordé au nombre (« 1 dégât », « 3 dégâts »).
static func _nom_effet(effet: String, v: float) -> String:
	var nom: String = NOMS_EFFETS.get(effet, effet)
	if effet == "degats" and v < 1.5:
		return "dégât"
	return nom


## Texte d'un effet de règle (valeur déjà calculée).
static func texte_effet(effet: String, v: float, cible: String, filtre: String, def := {}) -> String:
	var n := _nombre(v)
	var qui := _qui(cible, filtre, def)
	match effet:
		"pieces":
			return "vous gagnez %s pièce%s" % [n, _s(v)]
		"butin":
			return "chaque pièce qui vous reste rapporte %s butin" % n
		"riposte":
			return "Riposte %s à %s" % [n, qui]
		"hate":
			return "Hâte %s" % n + ("" if cible == "soi" else " pour " + qui)
		"ralentir":
			return "Ralenti %s pour %s" % [n, qui]
		"gel":
			return "Gel %s pour %s" % [n, qui]
		"peste":
			return "Peste %s manche%s pour %s" % [n, _s(v), qui]
		"ferveur":
			return "Ferveur %s manche%s pour %s" % [n, _s(v), qui]
		"principale":
			if cible == "soi":
				var nom := _nom_principale(def, true)
				return ("+%s " % n) + (nom if not nom.begins_with("à ") else nom)
			return "+%s à l'action %s" % [n, _de(qui)]
	var quoi := _nom_effet(effet, v)
	if cible == "soi":
		return "+%s %s" % [n, quoi]
	if cible == "seigneur_adverse":
		return "%s %s au seigneur adverse" % [n, quoi]
	return "+%s %s pour %s" % [n, quoi, qui]


## « quand cette carte agit », « au début du combat »…
static func _moment(r: Dictionary, def: Dictionary) -> String:
	var q: String = r.get("quand", "agit")
	match q:
		"agit":
			var src: String = r.get("source", "soi")
			if src == "soi":
				return "Quand cette carte agit"
			if src == "toutes":
				var f := _nom_filtre_carte(r.get("source_filtre", ""), def)
				return "Quand une de vos autres cartes%s agit" % ((" " + f) if f != "" else "")
			return "Quand une carte %s agit" % CHAQUE_ZONES.get(src, src)
		"recrue":
			var fr := _nom_filtre_carte(r.get("source_filtre", ""), def)
			return "Quand vous recrutez une carte" + ((" " + fr) if fr != "" else "")
		"mort":
			var srcm: String = r.get("source", "soi")
			if srcm == "soi":
				return "Quand cette carte meurt"
			if srcm == "tout":
				return "Quand une carte meurt (alliée ou adverse)"
			return "Quand une carte %s meurt" % CHAQUE_ZONES.get(srcm, srcm)
		"debut":
			return "Au début du combat"
		"pv_moitie":
			return "Quand votre seigneur passe sous la moitié de ses PV"
		"premiere_ligne":
			return "Quand cette carte arrive en première ligne"
		"voisines":
			return "Quand ses voisines changent"
		"ordre":
			return "Quand cette carte agit sur un Ordre"
		"frappee":
			return "Quand cette carte est frappée"
		"fin_combat":
			return "Si vous gagnez le combat"
	return String(QUAND.get(q, q))


## Condition de placement : « Rang serré : si sa rangée est pleine de cartes Garde impériale ».
static func texte_condition(r: Dictionary, def := {}) -> String:
	var f := _nom_filtre_carte(r.get("condition_filtre", ""), def)
	match r.get("condition", ""):
		"rangee_pleine":
			return "si sa rangée est pleine de cartes" + ((" " + f) if f != "" else "")
		"colonne_pleine":
			return "si sa colonne est pleine de cartes" + ((" " + f) if f != "" else "")
		"miroir":
			return "si la case symétrique porte une carte" + ((" " + f) if f != "" else "")
	return ""


static func _mot_condition(r: Dictionary) -> String:
	return {"rangee_pleine": "Rang serré", "colonne_pleine": "Rang serré", "miroir": "Miroir"}.get(r.get("condition", ""), "")


## Phrase d'une règle, valeurs au niveau donné. `def` : la carte qui porte la règle (pour nommer sa valeur).
static func texte_regle(r: Dictionary, niveau: int, def := {}) -> String:
	var effet: String = r.get("effet", "")
	var cible: String = r.get("cible", "soi")
	var v := float(r.get("valeur", 0)) * multiplicateur_effet(effet, niveau)
	var eff := texte_effet(effet, v, cible, r.get("filtre", ""), def)
	if r.get("nombre", "") == "un" and cible != "soi":
		eff += " (une seule : celle qui agira le plus tôt)"
	var mot := _mot_condition(r)
	var cond := texte_condition(r, def)
	if r.get("genre", "passif") == "passif":
		if effet == "memoire":
			return "Chaque fois qu'une de vos cartes dépense des pièces, elle gagne +%s à son action jusqu'à la fin de l'incursion." % _nombre(v)
		if r.get("par", "") == "pieces":
			eff += " pour chaque pièce en réserve"
		elif r.get("par", "") != "":
			var pf := _nom_filtre_carte(r.get("par_filtre", ""), def)
			var z: String = CHAQUE_ZONES.get(r["par"], "")
			var chaque := ("autre de vos cartes" if r["par"] == "toutes" else "carte")
			if pf != "":
				chaque += " " + pf
			if z != "":
				chaque += " " + z
			eff += " pour chaque " + chaque
		eff = eff.substr(0, 1).to_upper() + eff.substr(1)
		if mot != "":
			return "%s : %s, %s." % [mot, eff.substr(0, 1).to_lower() + eff.substr(1), cond]
		return eff + "."
	var cout := int(r.get("cout", 0))
	var debut := _moment(r, def)
	if mot != "":
		debut = "%s, %s (%s)" % [debut, cond, mot]
	if cout > 0:
		debut += ", elle dépense %d pièce%s si vous en avez assez" % [cout, "s" if cout > 1 else ""]
		if r.get("duree", "") == "action":
			eff += " pour cette action"
		if float(r.get("memoire", 0)) > 0.0:
			eff += ", et +%s à son action jusqu'à la fin de l'incursion" % _nombre(float(r["memoire"]) * multiplicateur(niveau))
	var duree := ""
	if r.get("quand", "") == "recrue" or r.get("duree", "combat") == "incursion":
		duree = ", jusqu'à la fin de l'incursion"
	return ("%s : %s%s." % [debut, eff, duree]).replace("+1 dégâts", "+1 dégât")


## Mots-clés employés par une carte (pour le glossaire sous sa description).
static func mots_cles(def: Dictionary) -> Array:
	var res := []
	var ajoute := func(m): if not m in res: res.append(m)
	var act := action(def)
	for k in ["ralentir", "gel", "peste", "ferveur"]:
		if act.has(k):
			ajoute.call({"ralentir": "Ralenti", "gel": "Gel", "peste": "Peste", "ferveur": "Ferveur"}[k])
	for r in regles(def):
		var e: String = r.get("effet", "")
		var m: String = {"hate": "Hâte", "ralentir": "Ralenti", "gel": "Gel", "peste": "Peste", "ferveur": "Ferveur",
			"riposte": "Riposte", "pieces": "Pièces", "butin": "Pièces", "memoire": "Pièces"}.get(e, "")
		if m != "":
			ajoute.call(m)
		if r.get("par", "") == "pieces" or int(r.get("cout", 0)) > 0:
			ajoute.call("Pièces")
		if _mot_condition(r) != "":
			ajoute.call(_mot_condition(r))
		if r.get("quand", "") == "ordre":
			ajoute.call("Ordre")
	return res


static func glossaire(def: Dictionary) -> String:
	var l := []
	for m in mots_cles(def):
		l.append("%s : %s" % [m, GLOSSAIRE[m]])
	return "\n".join(l)


## Texte court d'une règle, écrit sur la carte (« Agit : +1 pièce », « Miroir : +4 dégâts »).
static func mot_regle(r: Dictionary, def: Dictionary, niveau := 1) -> String:
	var effet: String = r.get("effet", "")
	var cible: String = r.get("cible", "soi")
	var vf := float(r.get("valeur", 0)) * multiplicateur_effet(effet, niveau)
	var v := _nombre(vf)
	var e: String
	match effet:
		"principale":
			e = "+%s" % v + ((" " + _nom_principale(def, true)) if cible == "soi" and not _nom_principale(def, true).begins_with("à ") else "")
		"degats", "bouclier", "soin", "poison", "brulure":
			e = "+%s %s" % [v, _nom_effet(effet, vf)]
		"hate":
			e = "Hâte %s" % v
		"ralentir":
			e = "Ralenti %s" % v
		"gel":
			e = "Gel %s" % v
		"peste":
			e = "Peste %s" % v
		"ferveur":
			e = "Ferveur %s" % v
		"pieces":
			e = "+%s pièce%s" % [v, _s(vf)]
		"riposte":
			e = "Riposte %s" % v
		"butin":
			e = "pièce → %s butin" % v
		"memoire":
			return "Dépense de pièces : +%s" % v
		_:
			e = v
	var c: String = {"soi": "", "gauche": "à gauche", "droite": "à droite", "haut": "au-dessus", "bas": "en dessous",
		"adjacentes": "aux voisines", "diagonales": "en diagonale", "voisines": "aux voisines", "ligne": "à sa rangée",
		"ligne_entiere": "à sa rangée", "colonne": "à sa colonne", "colonne_entiere": "à sa colonne",
		"toutes": "à vos cartes", "adverses": "aux ennemis", "adverse_prochaine": "à un ennemi",
		"adverse_rapide": "à un ennemi", "seigneur_adverse": "au seigneur", "mon_seigneur": "au seigneur",
		"attaquant": ""}.get(cible, "")
	if effet in ["pieces", "butin"]:
		c = ""
	var f := _nom_filtre_carte(r.get("filtre", ""), def)
	if cible != "soi" and f != "":
		var de: String = {"toutes": "", "ligne": " de sa rangée", "ligne_entiere": " de sa rangée",
			"colonne": " de sa colonne", "colonne_entiere": " de sa colonne", "adjacentes": " voisines",
			"voisines": " voisines", "diagonales": " en diagonale"}.get(cible, "")
		c = ("à vos " + f) if cible == "toutes" else ("aux " + f + de) if de != "" or not c.begins_with("à ") else (c + " " + f)
	var corps := (e + " " + c).strip_edges()
	if int(r.get("cout", 0)) > 0:
		corps = "%d pièce%s → %s" % [int(r["cout"]), "s" if int(r["cout"]) > 1 else "", corps]
	if r.get("genre", "passif") == "passif":
		if r.get("par", "") == "pieces":
			corps += " par pièce"
		elif r.get("par", "") != "":
			var pf := _nom_filtre_carte(r.get("par_filtre", ""), def)
			corps += " par " + (pf if pf != "" else "carte") + ((" " + String(CHAQUE_ZONES.get(r["par"], ""))).rstrip(" ") if r["par"] != "toutes" else "")
		var mot := _mot_condition(r)
		return ("%s : %s" % [mot, corps]) if mot != "" else corps
	var q: String = {"debut": "Début", "pv_moitie": "Seigneur à 50 %", "recrue": "Recrue", "agit": "Agit",
		"mort": "Meurt", "frappee": "Frappée", "fin_combat": "Victoire", "ordre": "Ordre",
		"premiere_ligne": "En 1re ligne", "voisines": "Voisines changées"}.get(r.get("quand", ""), "")
	if r.get("quand", "") == "mort" and r.get("source", "soi") != "soi":
		q = "Une carte meurt"
	if r.get("quand", "") == "agit" and r.get("source", "soi") != "soi":
		q = "Une alliée agit"
	if _mot_condition(r) != "":
		q += " + " + _mot_condition(r)
	return ("%s : %s" % [q, corps]).replace("+1 dégâts", "+1 dégât")


static func _filtre_court(filtre: String, def: Dictionary) -> String:
	if "," in filtre:
		var noms := []
		for f in filtre.split(",", false):
			noms.append(_filtre_court(f.strip_edges(), def))
		return "/".join(noms)
	if filtre == "meme_famille":
		return nom_famille(famille(def))
	return nom_filtre(filtre)


# --- Conditions de placement (Garde impériale) --------------------------------------------------
# Une règle peut porter "condition" (+ "condition_filtre") : elle ne compte que si le placement de départ
# la remplit. Rang serré : une des rangées (ou colonnes) de la carte est pleine, toutes ses cases ouvertes
# occupées par des cartes du filtre. Miroir : une case symétrique de la carte (haut ↔ bas, par rapport
# au milieu des rangées ouvertes) porte une autre carte du filtre.
# Les cases ouvertes : la plus petite ouverture du plateau qui contient toutes les cartes du camp.
const CONDITIONS := {"rangee_pleine": "Rang serré (rangée)", "colonne_pleine": "Rang serré (colonne)", "miroir": "Miroir"}


static func grille_occupee(plateau: Array, defs: Dictionary) -> Vector2i:
	var cellules := occupation(plateau, defs).keys()
	for z in OUVERTURES:
		if cellules.all(func(c): return dans_grille(c, z)):
			return z
	return GRILLE


static func condition_ok(plateau: Array, defs: Dictionary, i: int, r: Dictionary) -> bool:
	var cond: String = r.get("condition", "")
	if cond == "":
		return true
	var filtre: String = r.get("condition_filtre", "")
	var porteur: Dictionary = defs[plateau[i]["id"]]
	var occ := occupation(plateau, defs)
	var z := grille_occupee(plateau, defs)
	var mes := cases(porteur, plateau[i]["ancre"])
	var bonne := func(c: Vector2i) -> bool:
		return occ.has(c) and filtre_ok(defs[plateau[occ[c]]["id"]], filtre, porteur)
	match cond:
		"rangee_pleine", "colonne_pleine":
			var en_rangee := cond == "rangee_pleine"
			for a in _axes(mes, en_rangee):
				var pleine := true
				for b in (z.x if en_rangee else z.y):
					if not bonne.call(Vector2i(b, a) if en_rangee else Vector2i(a, b)):
						pleine = false
						break
				if pleine:
					return true
			return false
		"miroir":
			for c in mes:
				var m := Vector2i(c.x, z.y - 1 - c.y)
				if occ.has(m) and occ[m] != i and bonne.call(m):
					return true
			return false
	return true


static func cases(def: Dictionary, ancre: Vector2i) -> Array:
	var res := []
	for o in FORMES.get(def["forme"], [Vector2i.ZERO]):
		res.append(ancre + o)
	return res


# --- Cartes légendaires -----------------------------------------------------------------------
# Une légendaire ne se recrute pas et ne fusionne pas : on l'obtient en disposant ses cartes selon son
# motif. Le motif ("motif" : [[x, y, famille], ...]) couvre exactement la forme de la légendaire ; chaque
# case doit être occupée par une carte de cette famille (principale ou non), et chaque carte qui touche
# le motif doit y tenir entièrement. Une case peut aussi demander une carte précise : "carte:<id>"
# (ex. Brise-os + Maître de rang d'Egenon = Egenon), ou une carte de certains types : "type:equipement|materiel".
# Les cartes du motif se fondent alors en la légendaire, à leur place.

# --- Robustesse : PV par case selon la carte (15 par case pour une carte « normale ») ----------------
const PV_CASE := 15.0
const ROBUSTESSES := {"fragile": 0.6, "normale": 1.0, "robuste": 1.5, "rempart": 2.0}
const NOMS_ROBUSTESSES := {"fragile": "Fragile", "normale": "Normale", "robuste": "Robuste", "rempart": "Rempart"}


## Carte passive : elle n'a pas de tour dans la file d'action (seules ses règles jouent).
static func passive(def: Dictionary) -> bool:
	if def.has("recharge"):   # anciennes fiches (tests du moteur en secondes)
		return float(def["recharge"]) <= 0.0
	return bool(def.get("passive", false))


## Temps entre deux actions pour le moteur en secondes (DuelCartes, base des combats par manches) :
## une manche pour une carte active. Les fiches n'ont plus de recharge, sauf d'anciennes fiches de test.
static func recharge(def: Dictionary) -> float:
	if def.has("recharge"):
		return float(def["recharge"])
	return 0.0 if passive(def) else DuelInitiative.MANCHE


static func robustesse(def: Dictionary) -> float:
	return float(ROBUSTESSES.get(String(def.get("robustesse", "normale")), 1.0))


## PV d'une carte en combat B : 15 par case, × sa robustesse, × 2 par fusion.
static func pv(def: Dictionary, niveau: int) -> float:
	return roundf(PV_CASE * FORMES.get(def["forme"], [Vector2i.ZERO]).size() * robustesse(def)) * multiplicateur(niveau)


static func legendaire(def: Dictionary) -> bool:
	return bool(def.get("legendaire", false))


## Motif d'une légendaire : [{case: Vector2i, famille, carte}] ; `carte` est l'id demandé pour une case
## qui veut une carte précise ("carte:<id>" dans les données), "" sinon (alors `famille` compte).
static func motif(def: Dictionary) -> Array:
	var res := []
	for m in def.get("motif", []):
		var v := String(m[2])
		var carte := v.substr(6) if v.begins_with("carte:") else ""
		var types_ok: Array = Array(v.substr(5).split("|", false)) if v.begins_with("type:") else []
		res.append({"case": Vector2i(int(m[0]), int(m[1])), "famille": "" if carte != "" or not types_ok.is_empty() else v,
			"carte": carte, "types": types_ok})
	return res


## Motifs réalisés sur un plateau : [{id, ancre, indices}] (une seule fois chaque légendaire,
## sauf celles de `exclues`, déjà obtenues). Seules les légendaires de la faction comptent.
static func motifs_realises(plateau: Array, defs: Dictionary, faction: String, exclues: Array = []) -> Array:
	var res := []
	var occ := occupation(plateau, defs)
	for id in defs:
		var d: Dictionary = defs[id]
		if not legendaire(d) or d.get("faction", "") != faction or id in exclues:
			continue
		var m := motif(d)
		if m.is_empty():
			continue
		var trouve := {}
		for y in range(-3, RANGEES):
			for x in range(-3, COLONNES):
				var ancre := Vector2i(x, y)
				var indices := _motif_ici(plateau, defs, occ, m, ancre)
				if not indices.is_empty():
					trouve = {"id": id, "ancre": ancre, "indices": indices}
					break
			if not trouve.is_empty():
				break
		if not trouve.is_empty():
			res.append(trouve)
	return res


static func _motif_ici(plateau: Array, defs: Dictionary, occ: Dictionary, m: Array, ancre: Vector2i) -> Array:
	var dedans := {}
	var indices := []
	for e in m:
		var c: Vector2i = ancre + e["case"]
		dedans[c] = true
		if not occ.has(c):
			return []
		var i: int = occ[c]
		var d: Dictionary = defs[plateau[i]["id"]]
		if legendaire(d):
			return []
		if String(e["carte"]) != "":
			if String(plateau[i]["id"]) != String(e["carte"]):
				return []
		elif not e["types"].is_empty():   # « type:equipement|materiel » : une carte de l'un de ces types
			if not types(d).any(func(t): return t in e["types"]):
				return []
		elif not String(e["famille"]) in familles(d):
			return []
		if not i in indices:
			indices.append(i)
	for i in indices:   # chaque carte du motif y tient entièrement
		for c in cases(defs[plateau[i]["id"]], plateau[i]["ancre"]):
			if not dedans.has(c):
				return []
	return indices


## Partie ouverte du plateau au niveau `niveau` du seigneur.
static func zone_niveau(niveau: int) -> Vector2i:
	return OUVERTURES[clampi(niveau, 1, OUVERTURES.size()) - 1]


static func dans_grille(c: Vector2i, zone := GRILLE) -> bool:
	return c.x >= 0 and c.x < zone.x and c.y >= 0 and c.y < zone.y


## Cases occupées du plateau -> index de la carte posée.
static func occupation(plateau: Array, defs: Dictionary, sauf := -1) -> Dictionary:
	var occ := {}
	for i in plateau.size():
		if i == sauf:
			continue
		for c in cases(defs[plateau[i]["id"]], plateau[i]["ancre"]):
			occ[c] = i
	return occ


static func peut_placer(plateau: Array, defs: Dictionary, id: String, ancre: Vector2i, sauf := -1,
		zone := GRILLE) -> bool:
	var occ := occupation(plateau, defs, sauf)
	for c in cases(defs[id], ancre):
		if not dans_grille(c, zone) or occ.has(c):
			return false
	return true


## Première ancre libre pour cette carte (ou null).
static func place_libre(plateau: Array, defs: Dictionary, id: String, zone := GRILLE):
	for y in zone.y:
		for x in zone.x:
			if peut_placer(plateau, defs, id, Vector2i(x, y), -1, zone):
				return Vector2i(x, y)
	return null


## Index des cartes voisines de la carte i : côtés (adjacentes) ou diagonales (en biais).
static func voisines(plateau: Array, defs: Dictionary, i: int, en_biais := false) -> Array:
	var occ := occupation(plateau, defs)
	var mes_cases := cases(defs[plateau[i]["id"]], plateau[i]["ancre"])
	var dirs := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)] if en_biais \
		else [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var res := []
	for c in mes_cases:
		for d in dirs:
			var v: Vector2i = c + d
			if occ.has(v) and occ[v] != i and not res.has(occ[v]):
				res.append(occ[v])
	return res


## Texte des effets d'une carte à un niveau donné : action, puis une ligne par règle.
static func resume(def: Dictionary, niveau: int) -> String:
	var act := action(def)
	var morceaux := []
	for k in EFFETS_ACTION:
		if act.has(k):
			var v := float(act[k]) * multiplicateur_effet(k, niveau)
			match k:
				"ralentir", "gel", "peste", "ferveur":
					morceaux.append(texte_effet(k, v, cible_action(def, k), "", def))
				_:
					morceaux.append("%s %s" % [_nombre(v), NOMS_EFFETS[k]])
	var lignes := []
	if not familles(def).is_empty():
		lignes.append("Famille%s : %s" % ["s" if familles(def).size() > 1 else "", texte_familles(def)])
	var rob := String(def.get("robustesse", "normale"))
	# les PV sont sur la carte (pastille verte) ; la description ne garde que la robustesse
	if rob != "normale":
		lignes.append(String(NOMS_ROBUSTESSES.get(rob, rob)).capitalize())
	if passive(def):
		lignes.append("N'agit pas : seules ses règles comptent.")
	elif morceaux.is_empty():
		lignes.append("Agit à son tour, sans effet propre.")
	else:
		lignes.append("À son tour : %s." % ", ".join(morceaux))
	for r in regles(def):
		lignes.append("• " + texte_regle(r, niveau, def))
	var g := glossaire(def)
	if g != "":
		lignes.append("")
		lignes.append(g)
	return "\n".join(lignes)
