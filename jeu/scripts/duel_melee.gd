class_name DuelMelee
extends DuelInitiative
## PROTOTYPE — version B de la file d'initiative : les cartes s'affrontent (fiche système du GDD).
##
## Chaque carte a des PV (pv_case par case occupée, × sa robustesse, × le multiplicateur de niveau) et meurt à 0.
## Portée : une carte de mêlée n'agit que si aucune alliée vivante n'est devant elle sur l'une de ses
## rangées ; une carte à distance agit d'où elle veut ; une carte de soutien n'attaque pas.
## Les coups visent la première carte adverse de la rangée, sinon de la rangée adverse la plus proche.
## Bouclier posé sur une carte (sur elle-même, ou sur la première ligne de sa rangée pour un soutien),
## il reste et s'additionne. Le soin retire d'abord le poison (5 pour 1), puis rend des PV.
## Poison : X PV par manche, sans bouclier, persistant. Brûlure : X dégâts par manche, puis moitié.
## Entre les manches, chaque camp peut faire glisser une rangée ou une colonne d'une case ;
## pendant la résolution, le seigneur a 3 ordres de faction (Fouet, Ordre crié).
## Quand un camp n'a plus de carte, le perdant perd des effectifs (1 par carte adverse debout).

static var pv_case := 15.0
const MANCHES_MAX := 8
const EBOULEMENT_CARTES := 0.1    # après 4 manches : 10 % des PV max par manche de plus, à chaque carte
const SOIN_PAR_POISON := 5.0
const ORDRES := 3
const GLISSEMENTS := 1            # par manche
const FOUET_PERTE := 0.2
const CRI_PUISSANCE := 0.75
const DISTANCE := ["fronde", "arbalete", "tireurs_elite"]   # tant que cartes.json n'a pas de champ « portee »
const NOMS_ORDRES := {"fouet": "Fouet", "cri": "Ordre crié"}

var perte_effectifs := 0         # effectifs perdus par le perdant
static var perte_par := "carte"  # « niveau » : somme des niveaux des survivantes ; « carte » : 1 par survivante

var zones: Array = [Cartes.GRILLE, Cartes.GRILLE]   # partie ouverte de chaque plateau (pour les glissements)
var ordres_restants := [ORDRES, ORDRES]
var glissements_restants := [GLISSEMENTS, GLISSEMENTS]
var reflexes := [true, true]     # le camp est joué par l'ordinateur (glissement et ordres automatiques)
var _ordre_manche := [0, 0]
var _ancres_depart: Array = [[], []]
var _premieres: Array = [{}, {}]


func _init(definitions: Dictionary, plateau_joueur: Array, plateau_adverse: Array, pv, talents := [[], []],
		strat := ["malin", "malin"], graine := -1) -> void:
	super(definitions, plateau_joueur, plateau_adverse, pv, talents, strat, graine)
	for k in 2:
		var plateau: Array = camps[k]["plateau"]
		for i in camps[k]["cartes"].size():
			var c: Dictionary = camps[k]["cartes"][i]
			var d: Dictionary = defs[c["id"]]
			_ancres_depart[k].append(plateau[i]["ancre"])
			var cs: Array = Cartes.cases(d, plateau[i]["ancre"])
			c["cases"] = cs
			c["pv_max"] = roundf(pv_case * cs.size() * Cartes.robustesse(d)) * Cartes.multiplicateur(c["niveau"])
			c["pv"] = c["pv_max"]
			c["mort"] = false
			c["poison_c"] = 0.0
			c["brulure_c"] = 0.0
			c["bouclier_c"] = 0.0
			c["portee"] = portee(d)
			c["force"] = 1.0
	for k in 2:
		_repartir_bouclier_camp(k)
		_premieres[k] = _premiere_ligne(k)
	_totaux()


## Portée d'une carte : champ « portee » de cartes.json, sinon mêlée si elle frappe, soutien sinon.
static func portee(def: Dictionary) -> String:
	if def.has("portee"):
		return def["portee"]
	if def.get("id", "") in DISTANCE:
		return "distance"
	return "melee" if Cartes.action(def).has("degats") else "soutien"


## Cases occupées par les cartes encore debout du camp k -> index de la carte.
func occupation(k: int) -> Dictionary:
	var occ := {}
	for j in camps[k]["cartes"].size():
		if not camps[k]["cartes"][j]["mort"]:
			for c in camps[k]["cartes"][j]["cases"]:
				occ[c] = j
	return occ


## Remet les cartes à leur place d'avant le combat (les glissements ne durent qu'un combat).
func remettre_en_place() -> void:
	for k in 2:
		for i in _ancres_depart[k].size():
			camps[k]["plateau"][i]["ancre"] = _ancres_depart[k][i]


## Les PV d'un camp (barre du haut, seuil des 50 %) sont la somme des PV de ses cartes.
func _totaux() -> void:
	for k in 2:
		var pv := 0.0
		var mx := 0.0
		for c in camps[k]["cartes"]:
			pv += float(c.get("pv", 0.0))
			mx += float(c.get("pv_max", 0.0))
		camps[k]["pv"] = pv
		camps[k]["pv_max"] = maxf(1.0, mx)


func vivante(k: int, i: int) -> bool:
	return not camps[k]["cartes"][i]["mort"]


# --- Positions --------------------------------------------------------------------------------

## Avancée d'une colonne vers l'adversaire : le joueur regarde vers les x croissants, l'adversaire
## (plateau non retourné) vers les x décroissants.
func _avance(k: int, x: int) -> int:
	return x if k == 0 else -x


## Avancée de la carte i du camp k sur la rangée y (-INF si elle n'y est pas).
func _avance_rangee(k: int, i: int, y: int) -> float:
	var a := -INF
	for cs in camps[k]["cartes"][i].get("cases", []):
		if cs.y == y:
			a = maxf(a, _avance(k, cs.x))
	return a


func _rangees(k: int, i: int) -> Array:
	var res := []
	for cs in camps[k]["cartes"][i].get("cases", []):
		if not cs.y in res:
			res.append(cs.y)
	res.sort()
	return res


## Première carte vivante du camp k sur la rangée y (-1 si la rangée est vide).
func _tete(k: int, y: int) -> int:
	var meilleure := -1
	var a := -INF
	for j in camps[k]["cartes"].size():
		if camps[k]["cartes"][j]["mort"]:
			continue
		var aj := _avance_rangee(k, j, y)
		if aj > a:
			a = aj
			meilleure = j
	return meilleure


## Rangées où la carte i du camp k est en tête (rien de vivant devant elle).
func rangees_libres(k: int, i: int) -> Array:
	return _rangees(k, i).filter(func(y): return _tete(k, y) == i)


## La carte peut-elle agir ? Une carte de mêlée doit être en tête d'au moins une de ses rangées.
func peut_agir(k: int, i: int) -> bool:
	var c: Dictionary = camps[k]["cartes"][i]
	if c["mort"]:
		return false
	return c["portee"] != "melee" or not rangees_libres(k, i).is_empty()


## Cartes en première ligne : en tête d'au moins une rangée.
func _premiere_ligne(k: int) -> Dictionary:
	var res := {}
	for y in Cartes.RANGEES:
		var t := _tete(k, y)
		if t >= 0:
			res[t] = true
	return res


# --- Cibles -------------------------------------------------------------------------------

## Carte adverse visée par la carte i du camp k : la première de sa rangée (pour la mêlée, une rangée
## où elle est en tête), sinon de la rangée adverse la plus proche.
func _cible_frappe(k: int, i: int) -> int:
	var lui: Array = camps[1 - k]["cartes"]
	if lui.is_empty() or not lui[0].has("cases"):
		return -1
	var mes: Array = _rangees(k, i) if i >= 0 else [1]
	if i >= 0 and camps[k]["cartes"][i].get("portee", "") == "melee":
		var libres := rangees_libres(k, i)
		if not libres.is_empty():
			mes = libres
	var meilleure := -1
	var score := INF
	for y in Cartes.RANGEES:
		var t := _tete(1 - k, y)
		if t < 0:
			continue
		var ecart := 99
		for m in mes:
			ecart = mini(ecart, absi(int(m) - y))
		var s := ecart * 10.0 + y * 0.1
		if s < score:
			score = s
			meilleure = t
	return meilleure


var _attaquant := Vector2i(-1, -1)   # la carte qui vient de frapper (règles « quand elle est frappée »)


func _cibles(k: int, j: int, zone: String, filtre: String) -> Array:
	if zone == "attaquant":
		if _attaquant.x < 0 or camps[_attaquant.x]["cartes"][_attaquant.y].get("mort", false):
			return []
		return [_attaquant]
	return super(k, j, zone, filtre).filter(func(t): return t.y < 0 or not camps[t.x]["cartes"][t.y].get("mort", false))


# --- Effets ---------------------------------------------------------------------------------

## Blessure de la carte j du camp `camp`. src : la carte qui frappe (Vector2i(camp, carte)), ou (-1, -1)
## pour un poison, une brûlure, un ordre ou l'éboulement. Le bouclier de la carte absorbe d'abord.
func _blesser(camp: int, j: int, v: float, par_bouclier := true, src := Vector2i(-1, -1)) -> void:
	if j < 0 or v <= 0.0:
		return
	var c: Dictionary = camps[camp]["cartes"][j]
	if not c.has("pv") or c["mort"]:
		return
	var reste := v
	if par_bouclier:
		var absorbe := minf(c["bouclier_c"], reste)
		c["bouclier_c"] -= absorbe
		reste -= absorbe
	c["pv"] -= reste
	if src.x >= 0:
		evenements.append({"temps": temps, "type": "coup_carte", "camp": src.x, "carte": src.y,
			"cible_camp": camp, "cible": j, "valeur": v})
	else:
		evenements.append({"temps": temps, "type": "tic_carte", "camp": camp, "carte": j, "valeur": reste})
	if c["pv"] <= 0.0:
		c["pv"] = 0.0
		c["mort"] = true
		c["agi"] = true   # une carte tuée avant son tour n'agit pas
		evenements.append({"temps": temps, "type": "mort", "camp": camp, "carte": j})
		for r in c["regles"]:   # dernières volontés : « quand elle meurt »
			if r.get("genre", "") == "declencheur" and r.get("quand", "") == "mort" and r.get("source", "soi") == "soi":
				_appliquer_regle(camp, j, r)
		_mort_vue(camp, j)
		_positions_changees(camp, j)
	_totaux()


## Une carte meurt : les règles « quand une carte meurt » des autres cartes vivantes réagissent
## (source : n'importe quelle carte, une alliée ou une adverse).
func _mort_vue(camp: int, j: int) -> void:
	var def_morte: Dictionary = defs[camps[camp]["cartes"][j]["id"]]
	for kk in 2:
		for jj in camps[kk]["cartes"].size():
			var cj: Dictionary = camps[kk]["cartes"][jj]
			if cj.get("mort", false):
				continue
			for r in cj["regles"]:
				if r.get("genre", "") != "declencheur" or r.get("quand", "") != "mort":
					continue
				var src: String = r.get("source", "soi")
				if src == "soi" or (src == "toutes" and kk != camp) or (src == "adverses" and kk == camp):
					continue
				if not Cartes.filtre_ok(def_morte, r.get("source_filtre", ""), defs[cj["id"]]):
					continue
				_appliquer_regle(kk, jj, r)


## La carte j du camp `camp` vient d'être frappée par `src` : ses règles « quand elle est frappée »
## (riposte des pièges, pièces ramassées…) réagissent, même si le coup l'a tuée.
func _frappee(camp: int, j: int, src: Vector2i) -> void:
	_attaquant = src
	for r in camps[camp]["cartes"][j]["regles"]:
		if r.get("genre", "") == "declencheur" and r.get("quand", "") == "frappee":
			_appliquer_regle(camp, j, r)
	_attaquant = Vector2i(-1, -1)


func _riposte(k: int, j: int, t: Vector2i, v: float) -> void:
	_blesser(t.x, t.y, v, true, Vector2i(k, j))


## Bonus de l'action de la carte i du camp k : dépenses « pour cette action » (payées maintenant) et
## règles permanentes « par pièce en réserve » des cartes alliées qui la visent.
func _bonus_action(k: int, i: int) -> Dictionary:
	var b := {}
	var carte: Dictionary = camps[k]["cartes"][i]
	for r in carte["regles"]:
		if r.get("genre", "") == "declencheur" and r.get("quand", "") == "agit" and r.get("duree", "") == "action" \
				and r.get("source", "soi") == "soi" and _payer(k, i, r):
			var effet: String = r.get("effet", "principale")
			var v := float(r.get("valeur", 0)) * Cartes.multiplicateur_effet(effet, carte["niveau"])
			b[effet] = float(b.get(effet, 0.0)) + v
			_log(k, i, "", "elan", v)
	var pieces: float = camps[k]["pieces"]
	if pieces > 0.0:
		for j in camps[k]["cartes"].size():
			var cj: Dictionary = camps[k]["cartes"][j]
			if cj.get("mort", false):
				continue
			for r in cj["regles"]:
				if r.get("genre", "passif") != "passif" or r.get("par", "") != "pieces":
					continue
				if not Vector2i(k, i) in _cibles(k, j, r.get("cible", "soi"), r.get("filtre", "")):
					continue
				var effet: String = r.get("effet", "principale")
				b[effet] = float(b.get(effet, 0.0)) + float(r.get("valeur", 0)) * Cartes.multiplicateur(cj["niveau"]) * pieces
	return b


## Soin du camp k : l'alliée la plus blessée (le poison compte pour 5 PV manquants par point).
## Retire d'abord le poison (5 points de soin pour 1), puis rend des PV.
func _soigner(k: int, v: float, src := -1) -> void:
	var meilleure := -1
	var manque := 0.0
	for j in camps[k]["cartes"].size():
		var c: Dictionary = camps[k]["cartes"][j]
		var m: float = c["pv_max"] - c["pv"] + c["poison_c"] * SOIN_PAR_POISON
		if c.has("pv") and not c["mort"] and m > manque:
			manque = m
			meilleure = j
	if meilleure < 0:
		return
	var c: Dictionary = camps[k]["cartes"][meilleure]
	var retire := minf(c["poison_c"], v / SOIN_PAR_POISON)
	c["poison_c"] -= retire
	var reste := v - retire * SOIN_PAR_POISON
	c["pv"] = minf(c["pv_max"], c["pv"] + reste)
	evenements.append({"temps": temps, "type": "soin_carte", "camp": k, "carte": src, "cible": meilleure,
		"valeur": v, "poison_retire": retire})
	_totaux()


## Bouclier donné par la carte i du camp k : sur elle-même ; une carte de soutien le pose sur la
## première carte de l'une de ses rangées (la moins protégée).
func _proteger(k: int, i: int, v: float) -> void:
	var cible := i
	if camps[k]["cartes"][i]["portee"] == "soutien":
		var faible := INF
		for y in _rangees(k, i):
			var t := _tete(k, y)
			if t < 0:
				continue
			var ct: Dictionary = camps[k]["cartes"][t]
			if ct["pv"] + ct["bouclier_c"] < faible:
				faible = ct["pv"] + ct["bouclier_c"]
				cible = t
	_bouclier_carte(k, cible, v, i)


func _bouclier_carte(k: int, j: int, v: float, src := -1) -> void:
	if j < 0 or v <= 0.0:
		return
	camps[k]["cartes"][j]["bouclier_c"] += v
	evenements.append({"temps": temps, "type": "bouclier_carte", "camp": k, "carte": src, "cible": j, "valeur": v})


## Le bouclier encore donné au camp (talents) va à la première ligne, en parts égales.
func _repartir_bouclier_camp(k: int) -> void:
	var b: float = camps[k]["bouclier"]
	camps[k]["bouclier"] = 0.0
	if b <= 0.0:
		return
	var tetes := _premiere_ligne(k).keys()
	for t in tetes:
		_bouclier_carte(k, t, b / tetes.size())


## Règles qui visaient un seigneur : les dégâts frappent la première ligne adverse.
func _effet_seigneur(k: int, j: int, camp: int, effet: String, v: float) -> void:
	match effet:
		"degats", "principale":
			if camp != k:
				_blesser(camp, _cible_frappe(k, j), v, true, Vector2i(k, j) if j >= 0 else Vector2i(-1, -1))
		"poison", "brulure":
			if camp != k and j >= 0:
				var t := _cible_frappe(k, j)
				if t >= 0:
					camps[camp]["cartes"][t][effet + "_c"] += v
		"bouclier":
			if j >= 0 and camp == k:
				_proteger(k, j, v)
			else:
				camps[camp]["bouclier"] += v
				_repartir_bouclier_camp(camp)
		"soin":
			_soigner(camp, v, j)


func _declencher(k: int, i: int) -> void:
	var moi: Dictionary = camps[k]
	var carte: Dictionary = moi["cartes"][i]
	if carte["mort"]:
		return
	if not peut_agir(k, i):
		evenements.append({"temps": temps, "type": "bloquee", "camp": k, "carte": i})
		return
	var echelle: float = MANCHE / float(carte["recharge"])
	var e: Dictionary = carte["effets"].duplicate()
	var bonus := _bonus_action(k, i)
	for cle in bonus:
		var c2: String = Cartes.principale(e) if cle == "principale" else cle
		if e.has(c2):
			e[c2] = float(e[c2]) + bonus[cle]
	for cle in e:
		e[cle] = float(e[cle]) * echelle
	var f: float = Cartes.facteur_puissance(carte) * float(carte["force"])
	for cle in Cartes.VALEURS_PUISSANCE:
		if e.has(cle):
			e[cle] = Cartes.puissance(float(e[cle]), f)
	var def: Dictionary = defs[carte["id"]]
	var cible := -1 if carte["portee"] == "soutien" else _cible_frappe(k, i)
	if e.has("degats") and cible >= 0:
		_blesser(1 - k, cible, e["degats"], true, Vector2i(k, i))
		_frappee(1 - k, cible, Vector2i(k, i))
		carte["effets"]["degats"] += moi["frenesie"]
	if e.has("bouclier"):
		_proteger(k, i, e["bouclier"])
	if e.has("soin"):
		_soigner(k, e["soin"], i)
	if cible < 0 and (e.has("poison") or e.has("brulure")):
		cible = _cible_frappe(k, i)
	if cible >= 0 and not camps[1 - k]["cartes"][cible]["mort"]:
		var ct: Dictionary = camps[1 - k]["cartes"][cible]
		for dot in ["poison", "brulure"]:
			if e.has(dot):
				ct[dot + "_c"] += e[dot]
				evenements.append({"temps": temps, "type": "dot_carte", "camp": k, "carte": i, "cible": cible,
					"effet": dot, "valeur": e[dot]})
	for ctl in Cartes.CONTROLES + Cartes.SOUTIENS:
		if e.has(ctl):
			for t in _cibles(k, i, Cartes.cible_action(def, ctl), ""):
				if _effet_carte(camps[t.x]["cartes"][t.y], ctl, e[ctl]):
					_log(t.x, t.y, "", ctl, e[ctl])
	_evenement("agit", k, i)


## Événements propres à une carte (première ligne, voisines, ordre) : seules ses règles réagissent.
const EVENEMENTS_CARTE := ["premiere_ligne", "voisines", "ordre"]


func _evenement(quand: String, k: int, i: int) -> void:
	if i >= 0 and k >= 0 and camps.size() > k and camps[k]["cartes"][i].get("mort", false):
		return
	if quand in EVENEMENTS_CARTE:
		for r in camps[k]["cartes"][i]["regles"]:
			if r.get("genre", "") == "declencheur" and r.get("quand", "") == quand:
				_appliquer_regle(k, i, r)
		return
	super(quand, k, i)


## Après une chute ou un glissement : cartes arrivées en première ligne, voisines changées.
func _positions_changees(k: int, _j := -1, voisines := []) -> void:
	if camps.size() < 2 or _premieres.size() < 2:
		return
	var avant: Dictionary = _premieres[k]
	var apres := _premiere_ligne(k)
	_premieres[k] = apres
	for t in apres:
		if not avant.has(t):
			evenements.append({"temps": temps, "type": "premiere_ligne", "camp": k, "carte": t})
			_evenement("premiere_ligne", k, t)
	var touchees := voisines.duplicate()
	if _j >= 0:
		for t in Cartes.zone_cartes(camps[k]["plateau"], defs, _j, "adjacentes"):
			if not t in touchees:
				touchees.append(t)
	for t in touchees:
		if t != _j and not camps[k]["cartes"][t]["mort"]:
			_evenement("voisines", k, t)


# --- Glissements ------------------------------------------------------------------------------

## Fait glisser d'une case la rangée (axe « rangee », index = y) ou la colonne (« colonne », index = x)
## du camp k, en boucle dans la partie ouverte du plateau. sens : +1 vers les x / y croissants.
## Refusé si une carte de la ligne déborde sur une autre ligne, ou s'il n'en reste plus cette manche.
func glisser(k: int, axe: String, index: int, sens: int) -> bool:
	if fini or glissements_restants[k] <= 0:
		return false
	var nouvelles := _glissement(k, axe, index, sens)
	if nouvelles.is_empty():
		return false
	glissements_restants[k] -= 1
	_appliquer_ancres(k, nouvelles)
	evenements.append({"temps": temps, "type": "glissement", "camp": k, "carte": -1, "axe": axe,
		"index": index, "sens": sens})
	_positions_changees(k, -1, nouvelles.keys())
	return true


## Peut-on faire glisser cette ligne ?
func glissement_possible(k: int, axe: String, index: int) -> bool:
	return glissements_restants[k] > 0 and not _glissement(k, axe, index, 1).is_empty()


## Nouvelles ancres {carte: ancre} d'un glissement, ou {} s'il est impossible ou ne change rien.
func _glissement(k: int, axe: String, index: int, sens: int) -> Dictionary:
	var z: Vector2i = zones[k]
	var rang := axe == "rangee"
	var longueur: int = z.x if rang else z.y
	if index < 0 or index >= (z.y if rang else z.x) or longueur < 2:
		return {}
	# la ligne, case par case : index de carte ou -1
	var ligne := []
	ligne.resize(longueur)
	ligne.fill(-1)
	var dedans := false
	for j in camps[k]["cartes"].size():
		if camps[k]["cartes"][j]["mort"]:
			continue   # une carte K.O. a quitté le plateau : sa place est libre
		var cs: Array = camps[k]["cartes"][j]["cases"]
		var sur := cs.filter(func(c): return (c.y if rang else c.x) == index)
		if sur.is_empty():
			continue
		if sur.size() != cs.size():
			return {}   # la carte déborde sur une autre ligne
		for c in sur:
			var pos: int = c.x if rang else c.y
			if pos < 0 or pos >= longueur:
				return {}
			ligne[pos] = j
		dedans = true
	if not dedans:
		return {}
	# morceaux : une carte entière ou une case vide ; on fait tourner les morceaux d'un cran
	var morceaux := []
	var p := 0
	while p < longueur:
		var j: int = ligne[p]
		var n := 1
		while j >= 0 and p + n < longueur and ligne[p + n] == j:
			n += 1
		morceaux.append([j, n])
		p += n
	if morceaux.size() < 2:
		return {}
	if sens > 0:
		morceaux.push_front(morceaux.pop_back())
	else:
		morceaux.push_back(morceaux.pop_front())
	var res := {}
	p = 0
	for m in morceaux:
		var j: int = m[0]
		if j >= 0:
			var ancre: Vector2i = camps[k]["plateau"][j]["ancre"]
			var mini_ := 99
			for c in camps[k]["cartes"][j]["cases"]:
				mini_ = mini(mini_, c.x if rang else c.y)
			var nouvelle := ancre + (Vector2i(p - mini_, 0) if rang else Vector2i(0, p - mini_))
			if nouvelle != ancre:
				res[j] = nouvelle
		p += int(m[1])
	return res


func _appliquer_ancres(k: int, nouvelles: Dictionary) -> void:
	for j in nouvelles:
		camps[k]["plateau"][j]["ancre"] = nouvelles[j]
		camps[k]["cartes"][j]["cases"] = Cartes.cases(defs[camps[k]["cartes"][j]["id"]], nouvelles[j])


# --- Ordres de faction ------------------------------------------------------------------------

## Faction d'un camp : celle de la majorité de ses cartes.
func faction(k: int) -> String:
	var n := {}
	for c in camps[k]["cartes"]:
		var f: String = defs[c["id"]].get("faction", "HR")
		n[f] = int(n.get(f, 0)) + 1
	var meilleure := "HR"
	for f in n:
		if int(n[f]) > int(n.get(meilleure, 0)):
			meilleure = f
	return meilleure


## Ordre du seigneur du camp k : « cri » pour la Garde, « fouet » sinon.
func ordre_du_camp(k: int) -> String:
	return "cri" if faction(k) == "G" else "fouet"


## Cartes que l'ordre ferait agir si on touche la carte i (vide : ordre impossible).
func cartes_ordre(k: int, i: int) -> Array:
	if fini or not en_cours or ordres_restants[k] <= 0 or i < 0 or i >= camps[k]["cartes"].size():
		return []
	var c: Dictionary = camps[k]["cartes"][i]
	if c["mort"] or c["agi"] or not placements[k].has(i):
		return []
	if ordre_du_camp(k) == "fouet":
		return [i]
	var res := []
	var rangees := _rangees(k, i)
	for j in placements[k]:
		var cj: Dictionary = camps[k]["cartes"][j]
		if cj["mort"] or cj["agi"]:
			continue
		for y in _rangees(k, j):
			if y in rangees:
				res.append(j)
				break
	return res


## Donne l'ordre de faction sur la carte i du camp k, pendant la résolution d'une manche.
func ordre(k: int, i: int) -> bool:
	var qui := cartes_ordre(k, i)
	if qui.is_empty():
		return false
	var genre := ordre_du_camp(k)
	ordres_restants[k] -= 1
	_ordre_manche[k] += 1
	evenements.append({"temps": temps, "type": "ordre", "camp": k, "carte": i, "ordre": genre,
		"nom": NOMS_ORDRES[genre], "cartes": qui})
	for j in qui:
		_evenement("ordre", k, j)
		var c: Dictionary = camps[k]["cartes"][j]
		if c["mort"]:
			continue
		c["force"] = CRI_PUISSANCE if genre == "cri" else 1.0
		executer(Vector2i(k, j))
		c["force"] = 1.0
		if genre == "fouet":
			_blesser(k, j, c["pv_max"] * FOUET_PERTE, false)
		if fini:
			break
	_verifier_fin_sans_temps()
	return true


# --- Réflexes de l'ordinateur -----------------------------------------------------------------

## Glissement automatique : celui qui laisse agir le plus de cartes (et le moins de cartes fragiles devant).
func _reflexe_glissement(k: int) -> void:
	if glissements_restants[k] <= 0:
		return
	var base := _valeur_disposition(k)
	var meilleur := []
	var gain := 0.5
	for axe in ["rangee", "colonne"]:
		var n: int = zones[k].y if axe == "rangee" else zones[k].x
		for index in n:
			for sens in [-1, 1]:
				var nouvelles := _glissement(k, axe, index, sens)
				if nouvelles.is_empty():
					continue
				var anciennes := {}
				for j in nouvelles:
					anciennes[j] = camps[k]["plateau"][j]["ancre"]
				_appliquer_ancres(k, nouvelles)
				var v := _valeur_disposition(k) - base
				_appliquer_ancres(k, anciennes)
				if v > gain:
					gain = v
					meilleur = [axe, index, sens]
	if not meilleur.is_empty():
		glisser(k, meilleur[0], meilleur[1], meilleur[2])


## Qualité d'une disposition : cartes de mêlée qui peuvent frapper, et première ligne solide.
func _valeur_disposition(k: int) -> float:
	var v := 0.0
	for j in camps[k]["cartes"].size():
		var c: Dictionary = camps[k]["cartes"][j]
		if c["mort"]:
			continue
		if c["portee"] == "melee" and peut_agir(k, j):
			v += 1.0 + float(c["effets"].get("degats", 0.0)) / 20.0
	for t in _premiere_ligne(k):
		var c: Dictionary = camps[k]["cartes"][t]
		if c["portee"] != "melee":
			v -= 0.6   # une carte fragile exposée
		v += (c["pv"] + c["bouclier_c"]) / 100.0
	return v


# --- Manches --------------------------------------------------------------------------------

## Nouvelle manche : glissements et ordres de la manche remis à zéro ; l'ordinateur glisse d'abord.
func preparer_manche() -> void:
	for k in 2:
		glissements_restants[k] = GLISSEMENTS
		_ordre_manche[k] = 0
		if reflexes[k] and not fini:
			_reflexe_glissement(k)
	super()


## Pas de bouclier pour les valeurs inutilisées (règle du combat par initiative) : seul le bouclier
## donné au camp (talents) va à la première ligne.
func debut_resolution() -> void:
	for k in 2:
		_repartir_bouclier_camp(k)


func prochaine() -> Vector2i:
	if fini:
		return Vector2i(-1, -1)
	var v := super()
	if v.x >= 0:
		for k in 2:
			if v.x < 0:   # l'ordre précédent a fini la manche
				break
			if reflexes[k] and _reflexe_ordre(k, initiative(v.x, v.y)):
				if fini:
					return Vector2i(-1, -1)
				v = super()
	return v


## Ordre automatique : une fois par manche à partir de la deuxième, sur la carte qui y gagne le plus,
## si elle aurait dû attendre (au moins 4 places) avant d'agir. Le Fouet épargne les cartes trop blessées.
func _reflexe_ordre(k: int, ini_suivante: float) -> bool:
	if ordres_restants[k] <= 0 or manche < 2 or _ordre_manche[k] > 0:
		return false
	var meilleure := -1
	var score := 0.0
	for i in placements[k]:
		var c: Dictionary = camps[k]["cartes"][i]
		if c["mort"] or c["agi"] or not peut_agir(k, i) or initiative(k, i) < ini_suivante + 4.0:
			continue
		if ordre_du_camp(k) == "fouet" and c["pv"] <= c["pv_max"] * (FOUET_PERTE + 0.15):
			continue
		var s := 0.0
		for j in cartes_ordre(k, i):
			if peut_agir(k, j):
				s += _priorite(k, j) * (CRI_PUISSANCE if ordre_du_camp(k) == "cri" else 1.0)
		if s > score:
			score = s
			meilleure = i
	return meilleure >= 0 and ordre(k, meilleure)


func _placer(k: int, actives: Array, valeurs: Array) -> Dictionary:
	return super(k, actives.filter(func(i): return vivante(k, i)), valeurs)


func _priorite(k: int, i: int) -> float:
	var c: Dictionary = camps[k]["cartes"][i]
	var e: Dictionary = c["effets"]
	if c.has("portee") and not peut_agir(k, i):
		return -100.0   # bloquée derrière une alliée : la garder pour la fin
	# en mêlée, frapper fort et tôt compte : une carte tuée n'agit plus
	return super(k, i) + float(e.get("degats", 0.0)) * MANCHE / maxf(1.0, c["recharge"]) * 0.5


## Fin de manche : poison (X PV, sans bouclier), brûlure (X dégâts, puis moitié), éboulement après 4 manches.
func _fin_de_manche() -> void:
	for k in 2:
		for j in camps[k]["cartes"].size():
			var c: Dictionary = camps[k]["cartes"][j]
			c["peste"] = maxf(0.0, c["peste"] - 1.0)       # peste et ferveur durent un nombre de manches
			c["ferveur"] = maxf(0.0, c["ferveur"] - 1.0)
			if c["mort"]:
				continue
			_blesser(k, j, c["poison_c"], false)
			var b: float = c["brulure_c"]
			if b >= 0.5:
				_blesser(k, j, b)
				b *= 0.5
			c["brulure_c"] = b if b >= 0.5 else 0.0
			if manche > 4:
				_blesser(k, j, c["pv_max"] * EBOULEMENT_CARTES * (manche - 4), false)
	temps += MANCHE
	_verifier_fin()


func _verifier_fin_sans_temps() -> void:
	_verifier_fin()


func _debout(k: int) -> Array:
	var res := []
	for j in camps[k]["cartes"].size():
		if not camps[k]["cartes"][j]["mort"]:
			res.append(j)
	return res


func _verifier_fin() -> void:
	var d0 := _debout(0)
	var d1 := _debout(1)
	if d0.is_empty() or d1.is_empty() or manche >= MANCHES_MAX and _manche_finie():
		fini = true
		if d0.is_empty() and d1.is_empty():
			vainqueur = 2
		elif d1.is_empty():
			vainqueur = 0
		elif d0.is_empty():
			vainqueur = 1
		else:
			vainqueur = 0 if _part_pv(0) >= _part_pv(1) else 1
		if vainqueur < 2:
			for j in _debout(vainqueur):
				perte_effectifs += int(camps[vainqueur]["cartes"][j]["niveau"]) if perte_par == "niveau" else 1
			perte_effectifs = maxi(1, perte_effectifs)
		# pour l'affichage et les tests existants : le camp vaincu passe à 0 PV
		if vainqueur == 0:
			camps[1]["pv"] = 0.0
		elif vainqueur == 1:
			camps[0]["pv"] = 0.0


func _manche_finie() -> bool:
	for k in 2:
		for i in placements[k]:
			if not camps[k]["cartes"][i]["agi"]:
				return false
	return true


func _part_pv(k: int) -> float:
	var pv := 0.0
	var mx := 0.0
	for c in camps[k]["cartes"]:
		pv += c["pv"]
		mx += c["pv_max"]
	return pv / maxf(1.0, mx)


func entame_adverse() -> float:
	return 1.0 - _part_pv(1)
