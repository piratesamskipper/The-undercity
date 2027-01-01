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


static func _nombre(v) -> String:
	var f := float(v)
	return str(roundi(f)) if absf(f - roundf(f)) < 0.05 else ("%.1f" % f).replace(".", ",")


## Texte d'un effet de règle (valeur déjà calculée).
static func texte_effet(effet: String, v: float, cible: String, filtre: String) -> String:
	if effet == "pieces":
		return "+%s pièce%s de récupération" % [_nombre(v), "s" if v > 1.0 else ""]
	if effet == "butin":
		return "chaque pièce restante rapporte %s butin" % _nombre(v)
	if effet == "riposte":
		return "%s dégâts %s" % [_nombre(v), A_ZONES.get(cible, cible)]
	var qui: String = A_ZONES.get(cible, cible)
	var f := nom_filtre(filtre)
	if f != "" and cible != "soi":
		qui += " (%s)" % f
	var quoi: String = NOMS_EFFETS.get(effet, effet)
	if cible == "soi":
		return "+%s %s" % [_nombre(v), "à sa valeur principale" if effet == "principale" else quoi]
	if effet in ["ralentir", "gel", "peste", "ferveur"]:
		return "%s %s %s" % [_nombre(v), quoi, qui]
	if cible == "seigneur_adverse":
		return "%s %s %s" % [_nombre(v), quoi, qui]
	return "+%s %s %s" % [_nombre(v), quoi, qui]


## Phrase d'une règle, valeurs au niveau donné.
static func texte_regle(r: Dictionary, niveau: int) -> String:
	var v := float(r.get("valeur", 0)) * multiplicateur_effet(r.get("effet", ""), niveau)
	var eff := texte_effet(r.get("effet", ""), v, r.get("cible", "soi"), r.get("filtre", ""))
	if r.get("nombre", "") == "un" and r.get("cible", "soi") != "soi":
		var une := _une_carte(r.get("cible", "soi"), r.get("filtre", ""))
		eff = texte_effet(r.get("effet", ""), v, "_", "").trim_suffix(" _") + " à " + une + ", la plus proche d'agir"
	var cond := ""
	if r.get("condition", "") != "":
		cond = "%s — %s" % [CONDITIONS.get(r["condition"], r["condition"]), texte_condition(r)]
	if r.get("genre", "passif") == "passif":
		if r.get("effet", "") == "memoire":
			return "Chaque fois qu'une de mes cartes dépense des pièces : +%s pour toute l'incursion" % _nombre(v)
		if r.get("par", "") == "pieces":
			return eff + ", par pièce en réserve"
		if r.get("par", "") != "":
			eff += ", par " + _une_carte(r["par"], r.get("par_filtre", "")).trim_prefix("une ")
		return eff if cond == "" else "%s : %s" % [cond, eff]
	var cout := int(r.get("cout", 0))
	if cout > 0:
		eff = "dépense %d pièce%s : %s" % [cout, "s" if cout > 1 else "", eff]
		if r.get("duree", "") == "action":
			eff += " sur cette action"
		if float(r.get("memoire", 0)) > 0.0:
			eff += " (et +%s pour toute l'incursion)" % _nombre(float(r["memoire"]) * multiplicateur(niveau))
	var q: String = r.get("quand", "agit")
	var debut := ""
	match q:
		"agit":
			var src: String = r.get("source", "soi")
			debut = "Quand elle agit" if src == "soi" else "Quand %s agit" % _une_carte(src, r.get("source_filtre", ""))
		"recrue":
			debut = "Quand on recrute %s" % _une_carte("", r.get("source_filtre", ""))
		"mort":
			var srcm: String = r.get("source", "soi")
			debut = "Quand elle meurt" if srcm == "soi" else ("Quand une carte meurt" if srcm == "tout" \
				else "Quand %s meurt" % _une_carte(srcm, r.get("source_filtre", "")))
		_:
			debut = QUAND.get(q, q)
	var duree := ""
	if q == "recrue" or r.get("duree", "combat") == "incursion":
		duree = " (pour toute l'incursion)"
	if cond != "":
		debut = "%s, %s" % [debut, cond]
	return "%s : %s%s" % [debut, eff, duree]


## Mot court d'une règle, pour la carte dessinée (ex. « +4 dég. ✚ », « Formation agit ⇒ +1 »).
static func mot_regle(r: Dictionary, def: Dictionary, niveau := 1) -> String:
	var effet: String = r.get("effet", "")
	var v := _nombre(float(r.get("valeur", 0)) * multiplicateur_effet(effet, niveau))
	var e: String = {"degats": "+%s dég.", "bouclier": "+%s boucl.", "soin": "+%s soin", "poison": "+%s poison",
		"brulure": "+%s brûl.", "principale": "+%s", "hate": "avance %s",
		"ralentir": "recul %s", "gel": "gel %s", "peste": "peste %s m.", "ferveur": "ferveur %s m.",
		"pieces": "+%s pièce", "riposte": "riposte %s", "butin": "pièce → %s butin", "memoire": "dépense ⇒ +%s"}.get(effet, "%s") % v
	var c: String = {"soi": "", "gauche": " ←", "droite": " →", "haut": " ↑", "bas": " ↓", "adjacentes": " ✚",
		"diagonales": " ✕", "voisines": " ✱", "ligne": " ↔", "ligne_entiere": " ↔", "colonne": " ↕",
		"colonne_entiere": " ↕", "toutes": " alliés", "adverses": " ennemis", "adverse_prochaine": " ennemi",
		"adverse_rapide": " ennemi", "seigneur_adverse": " ennemi", "mon_seigneur": " seigneur",
		"attaquant": ""}.get(r.get("cible", ""), "")
	if effet in ["pieces", "butin", "memoire"]:
		c = ""
	var f := _filtre_court(r.get("filtre", ""), def)
	if f != "" and r.get("cible", "soi") != "soi":
		c += " " + f
	if r.get("nombre", "") == "un" and r.get("cible", "soi") != "soi":
		c += " ×1"
	if int(r.get("cout", 0)) > 0:
		e = "%d pc : %s" % [int(r["cout"]), e]
	var pre: String = {"rangee_pleine": "serré ↔ ", "colonne_pleine": "serré ↕ ", "miroir": "miroir "}.get(r.get("condition", ""), "")
	if pre != "" and r.get("genre", "passif") == "passif":
		e = pre + "⇒ " + e
	if r.get("genre", "passif") == "passif":
		if r.get("effet", "") == "memoire":
			return e
		if r.get("par", "") == "pieces":
			return "%s par pièce" % (e + c)
		if r.get("par", "") != "":
			var pf := _filtre_court(r.get("par_filtre", ""), def)
			return "%s par %s" % [e + c, pf if pf != "" else "carte"]
		return e + c
	var q := ""
	match r.get("quand", ""):
		"debut":
			q = "départ"
		"pv_moitie":
			q = "50 % PV"
		"recrue":
			q = ("recrue " + _filtre_court(r.get("source_filtre", ""), def)).strip_edges()
		"agit":
			q = "agit" if r.get("source", "soi") == "soi" \
				else ((_filtre_court(r.get("source_filtre", ""), def) + " agit").strip_edges())
		"mort":
			q = "meurt" if r.get("source", "soi") == "soi" else "une carte meurt"
		"frappee":
			q = "frappée"
		"fin_combat":
			q = "victoire"
		"ordre":
			q = "ordre"
		"premiere_ligne":
			q = "1re ligne"
		"voisines":
			q = "voisines"
	if pre != "":
		q = (q + " " + pre).strip_edges()
	return "%s ⇒ %s" % [q, e + c]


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


static func texte_condition(r: Dictionary) -> String:
	var f := nom_filtre(r.get("condition_filtre", ""))
	var de := (" de cartes " + f) if f != "" else ""
	match r.get("condition", ""):
		"rangee_pleine":
			return "si sa rangée est pleine" + de
		"colonne_pleine":
			return "si sa colonne est pleine" + de
		"miroir":
			return "si sa case symétrique porte une carte" + ((" " + f) if f != "" else "")
	return ""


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


static func _objet_action(def: Dictionary, effet: String) -> String:
	var a: String = A_ZONES.get(cible_action(def, effet), "")
	if a.begins_with("aux "):
		return "les " + a.substr(4)
	return a.substr(2)   # « à la carte… », « à elle-même », « à mes autres cartes »


## Texte des effets d'une carte à un niveau donné : action, puis une ligne par règle.
static func resume(def: Dictionary, niveau: int) -> String:
	var act := action(def)
	var morceaux := []
	for k in EFFETS_ACTION:
		if act.has(k):
			var v := float(act[k]) * multiplicateur_effet(k, niveau)
			match k:
				"ralentir":
					morceaux.append("fait reculer de %s places %s" % [_nombre(v), _objet_action(def, k)])
				"gel":
					morceaux.append("gèle (recul de %s places) %s" % [_nombre(v), _objet_action(def, k)])
				"peste":
					morceaux.append("affaiblit %s manches %s (valeurs ×0,5)" % [_nombre(v), _objet_action(def, k)])
				"ferveur":
					morceaux.append("galvanise %s manches %s (valeurs ×1,5)" % [_nombre(v), _objet_action(def, k)])
				_:
					morceaux.append("%s %s" % [_nombre(v), NOMS_EFFETS[k]])
	var lignes := []
	var rob := String(def.get("robustesse", "normale"))
	var pv_txt := "%d PV" % int(pv(def, niveau))
	if rob != "normale":
		pv_txt += " (%s)" % NOMS_ROBUSTESSES.get(rob, rob)
	if Incursion.moteur == "melee":   # combat B : chaque carte a ses PV
		lignes.append(pv_txt)
	if passive(def):
		lignes.append("Passive (n'agit pas)")
	elif morceaux.is_empty():
		lignes.append("Agit à son tour")
	else:
		lignes.append("À son tour : %s" % ", ".join(morceaux))
	for r in regles(def):
		lignes.append("• " + texte_regle(r, niveau))
	return "\n".join(lignes)
