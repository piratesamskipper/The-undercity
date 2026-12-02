class_name Cartes
extends RefCounted
## Règles du plateau de cartes : grille 3x3, formes, placement, niveaux.
## Un plateau est une liste de cartes posées : [{id, niveau, ancre: Vector2i}].
## La réserve est une liste de cartes non posées : [{id, niveau}].

const TAILLE := 3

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
}

const NOMS_TYPES := {
	"troupe": "Troupe", "defense": "Défense", "ravitaillement": "Ravitaillement",
	"fleau": "Fléau", "soutien": "Soutien",
}
const COULEURS_TYPES := {
	"troupe": Color(0.6, 0.22, 0.18), "defense": Color(0.3, 0.38, 0.5),
	"ravitaillement": Color(0.25, 0.48, 0.25), "fleau": Color(0.4, 0.5, 0.12),
	"soutien": Color(0.5, 0.38, 0.15),
}


## Familles (mots-clés) : les effets déclenchés visent la famille principale d'une carte (la première).
const FAMILLES := {
	"vermine": "Vermine", "peste": "Peste", "mutation": "Mutation", "bricabrac": "Bric-à-brac",
	"milice": "Milice", "tireurs": "Tireurs", "rempart": "Rempart", "ordre": "Ordre",
}
## Ordre de priorité pour la valeur principale d'une carte (celle que renforcent meute, élan, croissance).
const PRINCIPALES := ["degats", "bouclier", "soin", "poison"]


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


## Effets d'une carte posée (niveau et croissance acquise compris).
static func valeurs(def: Dictionary, carte: Dictionary) -> Dictionary:
	var m := multiplicateur(int(carte.get("niveau", 1)))
	var eff := {}
	for k in def.get("effets", {}):
		eff[k] = float(def["effets"][k]) * (1.0 if k == "en_biais" else m)
	var p := principale(eff)
	if p != "" and carte.has("bonus"):
		eff[p] += float(carte["bonus"])
	return eff


static func multiplicateur(niveau: int) -> float:
	return 1.0 + 0.5 * (niveau - 1)


static func cases(def: Dictionary, ancre: Vector2i) -> Array:
	var res := []
	for o in FORMES.get(def["forme"], [Vector2i.ZERO]):
		res.append(ancre + o)
	return res


static func dans_grille(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < TAILLE and c.y >= 0 and c.y < TAILLE


## Cases occupées du plateau -> index de la carte posée.
static func occupation(plateau: Array, defs: Dictionary, sauf := -1) -> Dictionary:
	var occ := {}
	for i in plateau.size():
		if i == sauf:
			continue
		for c in cases(defs[plateau[i]["id"]], plateau[i]["ancre"]):
			occ[c] = i
	return occ


static func peut_placer(plateau: Array, defs: Dictionary, id: String, ancre: Vector2i, sauf := -1) -> bool:
	var occ := occupation(plateau, defs, sauf)
	for c in cases(defs[id], ancre):
		if not dans_grille(c) or occ.has(c):
			return false
	return true


## Première ancre libre pour cette carte (ou null).
static func place_libre(plateau: Array, defs: Dictionary, id: String):
	for y in TAILLE:
		for x in TAILLE:
			if peut_placer(plateau, defs, id, Vector2i(x, y)):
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


## Texte court des effets d'une carte à un niveau donné.
static func resume(def: Dictionary, niveau: int) -> String:
	var m := multiplicateur(niveau)
	var e: Dictionary = def["effets"]
	var morceaux := []
	if e.has("degats"):
		morceaux.append("%d dégâts" % roundi(e["degats"] * m))
	if e.has("bouclier"):
		morceaux.append("%d bouclier" % roundi(e["bouclier"] * m))
	if e.has("soin"):
		morceaux.append("%d soin" % roundi(e["soin"] * m))
	if e.has("poison"):
		morceaux.append("%d poison" % roundi(e["poison"] * m))
	if e.has("renfort"):
		morceaux.append("+%d dégâts aux %s" % [roundi(e["renfort"] * m), "diagonales" if e.has("en_biais") else "voisines"])
	if e.has("hate"):
		morceaux.append("hâte %.1fs aux %s" % [e["hate"] * m, "diagonales" if e.has("en_biais") else "voisines"])
	if e.has("ralentir"):
		morceaux.append("ralentit l'ennemi %.1fs" % (e["ralentir"] * m))
	var f := nom_famille(famille(def))
	var p := principale(e)
	var unite: String = {"degats": "dégâts", "bouclier": "bouclier", "soin": "soin", "poison": "poison"}.get(p, "")
	if e.has("meute"):
		morceaux.append("+%d %s par autre carte %s" % [roundi(e["meute"] * m), unite, f])
	if e.has("elan"):
		morceaux.append("+%d %s à chaque action d'une autre carte %s (combat)" % [roundi(e["elan"] * m), unite, f])
	if e.has("croissance"):
		morceaux.append("+%d %s pour toujours à chaque recrue %s" % [roundi(e["croissance"] * m), unite, f])
	if e.has("charge"):
		morceaux.append("charge les autres cartes %s de %.1fs" % [f, e["charge"] * m])
	var t := ", ".join(morceaux)
	if float(def["recharge"]) > 0:
		t += " · %.1fs" % def["recharge"]
	else:
		t += " · passif"
	return t
