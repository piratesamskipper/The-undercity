class_name DuelMelee
extends DuelInitiative
## PROTOTYPE (simulation seulement) — version B de la file d'initiative : les cartes s'affrontent.
##
## Chaque carte a des PV (pv_case par case occupée, × le multiplicateur de niveau) et meurt à 0.
## Les dégâts visent la carte adverse de la première ligne (la colonne la plus proche de l'adversaire),
## de préférence sur la même rangée que l'attaquant. Poison et brûlure s'accrochent à la carte touchée.
## Le bouclier protège toutes les cartes du camp ; le soin va à l'alliée la plus blessée.
## Le seigneur ne prend pas de coups pendant le combat : quand un camp n'a plus de carte, le perdant
## perd des effectifs égaux à la somme des niveaux des cartes adverses encore debout.
## Une carte tuée avant son tour n'agit pas : l'ordre d'initiative décide de qui frappe le premier.

static var pv_case := 15.0
const MANCHES_MAX := 8
const EBOULEMENT_CARTES := 0.1    # après 4 manches : 10 % des PV max par manche de plus, à chaque carte

var perte_effectifs := 0         # effectifs perdus par le perdant
static var perte_par := "carte"  # « niveau » : somme des niveaux des survivantes ; « carte » : 1 par survivante


func _init(definitions: Dictionary, plateau_joueur: Array, plateau_adverse: Array, pv, talents := [[], []],
		strat := ["malin", "malin"], graine := -1) -> void:
	super(definitions, plateau_joueur, plateau_adverse, pv, talents, strat, graine)
	for k in 2:
		var plateau: Array = camps[k]["plateau"]
		for i in camps[k]["cartes"].size():
			var c: Dictionary = camps[k]["cartes"][i]
			var d: Dictionary = defs[c["id"]]
			var cs: Array = Cartes.cases(d, plateau[i]["ancre"])
			c["cases"] = cs
			c["pv_max"] = pv_case * cs.size() * Cartes.multiplicateur(c["niveau"])
			c["pv"] = c["pv_max"]
			c["mort"] = false
			c["poison_c"] = 0.0
			c["brulure_c"] = 0.0
	_totaux()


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


# --- Cibles -------------------------------------------------------------------------------

## Carte adverse visée par une attaque de la carte i du camp k : première ligne, même rangée si possible.
func _cible_frappe(k: int, i: int) -> int:
	var lui: Array = camps[1 - k]["cartes"]
	if lui.is_empty() or not lui[0].has("cases"):
		return -1
	var rangees := {}
	for cs in camps[k]["cartes"][i].get("cases", []):
		rangees[cs.y] = true
	var meilleure := -1
	var score := INF
	for j in lui.size():
		if lui[j]["mort"]:
			continue
		# première ligne : pour le joueur (camp 1 adverse), colonne la plus à gauche ; l'inverse sinon
		var col := 99
		var meme := false
		for cs in lui[j]["cases"]:
			col = mini(col, cs.x if k == 0 else 2 - cs.x)
			if rangees.has(cs.y):
				meme = true
		var s := col * 10.0 + (0.0 if meme else 5.0) + j * 0.01
		if s < score:
			score = s
			meilleure = j
	return meilleure


func _cibles(k: int, j: int, zone: String, filtre: String) -> Array:
	return super(k, j, zone, filtre).filter(func(t): return t.y < 0 or not camps[t.x]["cartes"][t.y].get("mort", false))


# --- Effets ---------------------------------------------------------------------------------

## Blessure de la carte j du camp `camp`. src : la carte qui frappe (Vector2i(camp, carte)), ou (-1, -1)
## pour un poison, une brûlure ou l'éboulement.
func _blesser(camp: int, j: int, v: float, par_bouclier := true, src := Vector2i(-1, -1)) -> void:
	if j < 0 or v <= 0.0:
		return
	var c: Dictionary = camps[camp]["cartes"][j]
	if not c.has("pv") or c["mort"]:
		return
	var reste := v
	if par_bouclier:
		var absorbe := minf(camps[camp]["bouclier"], reste)
		camps[camp]["bouclier"] -= absorbe
		reste -= absorbe
	c["pv"] -= reste
	if src.x >= 0:
		evenements.append({"temps": temps, "type": "coup_carte", "camp": src.x, "carte": src.y,
			"cible_camp": camp, "cible": j, "valeur": v})
	else:
		evenements.append({"temps": temps, "type": "tic_carte", "camp": camp, "carte": j, "valeur": v})
	if c["pv"] <= 0.0:
		c["pv"] = 0.0
		c["mort"] = true
		c["agi"] = true   # une carte tuée avant son tour n'agit pas
		evenements.append({"temps": temps, "type": "mort", "camp": camp, "carte": j})
	_totaux()


func _soigner(k: int, v: float, src := -1) -> void:
	var meilleure := -1
	var manque := 0.0
	for j in camps[k]["cartes"].size():
		var c: Dictionary = camps[k]["cartes"][j]
		if c.has("pv") and not c["mort"] and c["pv_max"] - c["pv"] > manque:
			manque = c["pv_max"] - c["pv"]
			meilleure = j
	if meilleure >= 0:
		var c: Dictionary = camps[k]["cartes"][meilleure]
		c["pv"] = minf(c["pv_max"], c["pv"] + v)
		evenements.append({"temps": temps, "type": "soin_carte", "camp": k, "carte": src, "cible": meilleure, "valeur": v})
		_totaux()


## Règles qui visaient un seigneur : les dégâts frappent la première ligne adverse.
func _effet_seigneur(k: int, j: int, camp: int, effet: String, v: float) -> void:
	match effet:
		"degats", "principale":
			if camp != k:
				_blesser(camp, _cible_frappe(k, maxi(j, 0)), v, true, Vector2i(k, j) if j >= 0 else Vector2i(-1, -1))
		"poison", "brulure":
			if camp != k and j >= 0:
				var t := _cible_frappe(k, j)
				if t >= 0:
					camps[camp]["cartes"][t][effet + "_c"] += v
		"bouclier":
			camps[camp]["bouclier"] += v
			_log(k, j, "", "bouclier", v)
		"soin":
			_soigner(camp, v, j)


func _declencher(k: int, i: int) -> void:
	var moi: Dictionary = camps[k]
	var carte: Dictionary = moi["cartes"][i]
	if carte["mort"]:
		return
	var echelle: float = MANCHE / float(carte["recharge"])
	var e: Dictionary = carte["effets"].duplicate()
	for cle in e:
		e[cle] = float(e[cle]) * echelle
	var f := Cartes.facteur_puissance(carte)
	for cle in Cartes.VALEURS_PUISSANCE:
		if e.has(cle):
			e[cle] = Cartes.puissance(float(e[cle]), f)
	var def: Dictionary = defs[carte["id"]]
	var cible := _cible_frappe(k, i)
	if e.has("degats"):
		_blesser(1 - k, cible, e["degats"], true, Vector2i(k, i))
		carte["effets"]["degats"] += moi["frenesie"]
	if e.has("bouclier"):
		moi["bouclier"] += e["bouclier"]
		_log(k, i, "", "bouclier", e["bouclier"])
	if e.has("soin"):
		_soigner(k, e["soin"], i)
	if cible >= 0:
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


func _evenement(quand: String, k: int, i: int) -> void:
	if i >= 0 and k >= 0 and camps.size() > k and camps[k]["cartes"][i].get("mort", false):
		return
	super(quand, k, i)


# --- Manches --------------------------------------------------------------------------------

func _placer(k: int, actives: Array, valeurs: Array) -> Dictionary:
	return super(k, actives.filter(func(i): return vivante(k, i)), valeurs)


func _priorite(k: int, i: int) -> float:
	var c: Dictionary = camps[k]["cartes"][i]
	var e: Dictionary = c["effets"]
	# en mêlée, frapper fort et tôt compte : une carte tuée n'agit plus
	return super(k, i) + float(e.get("degats", 0.0)) * MANCHE / maxf(1.0, c["recharge"]) * 0.5


func _fin_de_manche() -> void:
	for k in 2:
		for j in camps[k]["cartes"].size():
			var c: Dictionary = camps[k]["cartes"][j]
			c["peste"] = maxf(0.0, c["peste"] - MANCHE)
			c["ferveur"] = maxf(0.0, c["ferveur"] - MANCHE)
			if c["mort"]:
				continue
			# poison : MANCHE tics sans bouclier ; brûlure : absorbée, perd 25 % par tic
			_blesser(k, j, c["poison_c"] * MANCHE, false)
			var b: float = c["brulure_c"]
			for s in int(MANCHE):
				if b < 0.5:
					b = 0.0
					break
				_blesser(k, j, b)
				b *= Cartes.DECLIN_BRULURE
			c["brulure_c"] = b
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
