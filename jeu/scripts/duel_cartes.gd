class_name DuelCartes
extends RefCounted
## Combat de cartes en temps réel, sans hasard : chaque carte se déclenche
## quand sa recharge est pleine. Le même calcul pourra tourner sur un serveur.

const PAS := 0.05               # pas de simulation (s)
const DEBUT_EBOULEMENT := 20.0  # au-delà, dégâts croissants aux deux camps
const EBOULEMENT_PART := 0.01   # par seconde : 1 % des PV max × secondes écoulées depuis le début
const DUREE_MAX := 40.0

var defs: Dictionary
var camps: Array = []           # [joueur, adversaire]
var temps := 0.0
var fini := false
var vainqueur := -1             # 0 joueur, 1 adversaire, 2 égalité
var evenements: Array = []      # [{temps, camp, carte, texte}] pour l'affichage
var _accu := 0.0
var _seconde_poison := 0.0
var _seconde_eboul := 0.0


## pv : un nombre pour les deux camps, ou [pv du joueur, pv de l'adversaire].
## talents : liste des effets de talents de chaque camp ([[{effet}, …], [{effet}, …]]).
func _init(definitions: Dictionary, plateau_joueur: Array, plateau_adverse: Array, pv, talents := [[], []]) -> void:
	defs = definitions
	var plateaux := [plateau_joueur, plateau_adverse]
	for k in 2:
		var pv_k: int = int(pv[k]) if pv is Array else int(pv)
		camps.append(_preparer(plateaux[k], pv_k, talents[k] if k < talents.size() else []))
	for k in 2:   # conditions de placement : jugées sur le plateau de départ
		var pl: Array = camps[k]["plateau"]
		for j in camps[k]["cartes"].size():
			var cj: Dictionary = camps[k]["cartes"][j]
			cj["regles"] = cj["regles"].filter(func(r): return Cartes.condition_ok(pl, defs, j, r))
	_appliquer_passifs()
	for k in 2:
		_evenement("debut", k, -1)


func _preparer(plateau: Array, pv: int, talents: Array) -> Dictionary:
	var cartes := []
	for i in plateau.size():
		var c: Dictionary = plateau[i]
		var d: Dictionary = defs[c["id"]]
		cartes.append({"id": c["id"], "recharge": Cartes.recharge(d), "temps": 0.0, "effets": Cartes.valeurs(d, c),
			"flash": 0.0, "familles": Cartes.familles(d), "famille": Cartes.famille(d),
			"regles": Cartes.regles(d), "niveau": int(c.get("niveau", 1)), "lent": 0.0, "gel": 0.0, "peste": 0.0, "ferveur": 0.0})
	var camp := {"plateau": plateau, "cartes": cartes, "pv": float(pv), "pv_max": float(pv),
		"bouclier": 0.0, "poison": 0.0, "brulure": 0.0, "frenesie": 0.0, "moitie": false, "pieces": 0.0}
	for t in talents:
		_appliquer_talent(camp, t)
	return camp


## Talent du seigneur : bonus de PV, bouclier de départ, valeurs des cartes, vitesse d'une famille, frénésie.
func _appliquer_talent(camp: Dictionary, t: Dictionary) -> void:
	var bonus_pv: float = float(t.get("pv_plus", 0)) + camp["pv_max"] * float(t.get("pv_pct", 0))
	camp["pv"] += bonus_pv
	camp["pv_max"] += bonus_pv
	camp["bouclier"] += float(t.get("bouclier_depart", 0)) + camp["pv_max"] * float(t.get("bouclier_depart_pct", 0))
	camp["frenesie"] += float(t.get("frenesie", 0))
	var fam: String = t.get("famille", "")
	for carte in camp["cartes"]:
		if fam != "" and not fam in carte["familles"]:
			continue
		var e: Dictionary = carte["effets"]
		for cle in ["degats", "bouclier", "soin", "poison", "brulure"]:
			if e.has(cle) and t.has(cle + "_plus"):
				e[cle] += float(t[cle + "_plus"])
		if t.has("valeurs_pct"):
			for cle in ["degats", "bouclier", "soin", "poison", "brulure"]:
				if e.has(cle):
					e[cle] = float(e[cle]) * (1.0 + float(t["valeurs_pct"]))


## Règles passives : calculées toutes à partir des valeurs de départ, puis appliquées ensemble.
func _appliquer_passifs() -> void:
	var a_faire := []
	for k in 2:
		for j in camps[k]["cartes"].size():
			var cj: Dictionary = camps[k]["cartes"][j]
			for r in cj["regles"]:
				if r.get("genre", "passif") != "passif":
					continue
				if r.get("effet", "") == "memoire" or r.get("par", "") == "pieces":   # pris en compte au moment voulu
					continue
				var n := 1
				if r.get("par", "") != "":
					n = _cibles(k, j, r["par"], r.get("par_filtre", "")).size()
				if n > 0:
					a_faire.append([k, j, r, n])
	for x in a_faire:
		_appliquer_regle(x[0], x[1], x[2], x[3], false)


## Cibles d'une zone vue depuis la carte j du camp k : liste de Vector2i(camp, carte), carte -1 = le seigneur.
func _cibles(k: int, j: int, zone: String, filtre: String) -> Array:
	var res := []
	var porteur: Dictionary = defs[camps[k]["cartes"][j]["id"]]
	match zone:
		"seigneur_adverse":
			return [Vector2i(1 - k, -1)]
		"mon_seigneur":
			return [Vector2i(k, -1)]
		"adverses", "adverse_prochaine", "adverse_rapide":
			var lui: Dictionary = camps[1 - k]
			var meilleur := -1.0
			for i in lui["cartes"].size():
				var ci: Dictionary = lui["cartes"][i]
				if not Cartes.filtre_ok(defs[ci["id"]], filtre, porteur):
					continue
				if zone == "adverses":
					res.append(Vector2i(1 - k, i))
				elif ci["recharge"] <= 0.0:
					continue
				elif zone == "adverse_prochaine" and ci["temps"] / ci["recharge"] > meilleur:
					meilleur = ci["temps"] / ci["recharge"]
					res = [Vector2i(1 - k, i)]
				elif zone == "adverse_rapide" and (meilleur < 0.0 or ci["recharge"] < meilleur):
					meilleur = ci["recharge"]   # à égalité : la première carte du plateau
					res = [Vector2i(1 - k, i)]
			return res
	for i in Cartes.zone_cartes(camps[k]["plateau"], defs, j, zone):
		if Cartes.filtre_ok(defs[camps[k]["cartes"][i]["id"]], filtre, porteur):
			res.append(Vector2i(k, i))
	return res


## Parmi des cibles, la carte la plus proche d'agir (puis la recharge la plus courte, puis la première).
func _plus_proche(cibles: Array) -> Vector2i:
	var meilleure: Vector2i = cibles[0]
	var score := -INF
	for t in cibles:
		if t.y < 0:
			continue
		var c: Dictionary = camps[t.x]["cartes"][t.y]
		var s := -1000.0
		if c["recharge"] > 0.0:
			s = c["temps"] / c["recharge"] - c["recharge"] / 1000.0
		if s > score:
			score = s
			meilleure = t
	return meilleure


## Applique l'effet d'une règle de la carte j du camp k (valeur × niveau × n).
func _appliquer_regle(k: int, j: int, r: Dictionary, n := 1, afficher := true) -> void:
	var cj: Dictionary = camps[k]["cartes"][j]
	var effet: String = r.get("effet", "")
	var v: float = float(r.get("valeur", 0)) * Cartes.multiplicateur_effet(effet, cj["niveau"]) * n
	if int(r.get("cout", 0)) > 0 and not _payer(k, j, r):
		return
	if effet == "pieces":   # pièces de récupération : vont à la réserve du camp
		camps[k]["pieces"] += v
		evenements.append({"temps": temps, "type": "pieces", "camp": k, "carte": j, "valeur": v})
		return
	var cibles := _cibles(k, j, r.get("cible", "soi"), r.get("filtre", ""))
	if effet == "riposte":   # dégâts directs (pièges) ; la riposte de base profite des renforts d'incursion
		if int(r.get("cout", 0)) == 0:
			v += float(Cartes.bonus(camps[k]["plateau"][j]).get("riposte", 0.0))
		for t in cibles:
			if t.y >= 0:
				_riposte(k, j, t, v)
		return
	if r.get("nombre", "") == "un" and cibles.size() > 1:
		cibles = [_plus_proche(cibles)]
	for t in cibles:
		if t.y < 0:
			_effet_seigneur(k, j, t.x, effet, v)
			continue
		var ct: Dictionary = camps[t.x]["cartes"][t.y]
		if _effet_carte(ct, effet, v):
			if afficher:
				var type := "elan" if effet in Cartes.EFFETS_VALEUR else ("charge" if effet == "hate" else effet)
				_log(t.x, t.y, "", type, v)
			if r.get("duree", "combat") == "incursion" and effet in Cartes.EFFETS_VALEUR:
				Cartes.ajouter_bonus(camps[t.x]["plateau"][t.y], effet, v)


## Pièces de récupération : la carte j du camp k dépense le coût de la règle r, si la réserve suffit.
## Chaque dépense peut aussi renforcer la carte pour toute l'incursion (« memoire » de la règle, et règles
## permanentes « memoire » des cartes alliées, comme Ilgon).
func _payer(k: int, j: int, r: Dictionary) -> bool:
	var cout := float(r.get("cout", 0))
	if camps[k]["pieces"] < cout:
		return false
	camps[k]["pieces"] -= cout
	evenements.append({"temps": temps, "type": "pieces", "camp": k, "carte": j, "valeur": -cout})
	var cj: Dictionary = camps[k]["cartes"][j]
	var m := float(r.get("memoire", 0)) * Cartes.multiplicateur(cj["niveau"])
	for jj in camps[k]["cartes"].size():
		var autre: Dictionary = camps[k]["cartes"][jj]
		if autre.get("mort", false):
			continue
		for g in autre["regles"]:
			if g.get("genre", "passif") == "passif" and g.get("effet", "") == "memoire":
				m += float(g.get("valeur", 0)) * Cartes.multiplicateur(autre["niveau"])
	if m > 0.0:
		var p := Cartes.principale(cj["effets"])
		if p != "":
			cj["effets"][p] += m
			Cartes.ajouter_bonus(camps[k]["plateau"][j], "principale", m)
		else:   # un piège (sans action) renforce sa riposte
			Cartes.ajouter_bonus(camps[k]["plateau"][j], "riposte", m)
		_log(k, j, "", "elan", m)
	return true


## Dégâts directs d'une riposte (les moteurs sans PV de carte l'ignorent).
func _riposte(_k: int, _j: int, _t: Vector2i, _v: float) -> void:
	pass


## Effet sur une carte en combat. Renvoie true s'il a eu lieu.
func _effet_carte(ct: Dictionary, effet: String, v: float) -> bool:
	var e: Dictionary = ct["effets"]
	match effet:
		"principale":
			var p := Cartes.principale(e)
			if p == "":
				return false
			e[p] += v
		"degats", "bouclier", "soin", "poison", "brulure":
			if not e.has(effet):
				return false
			e[effet] += v
		"hate":
			if ct["recharge"] <= 0.0:
				return false
			ct["temps"] = minf(ct["recharge"] - 0.01, ct["temps"] + v)
		"ralentir":   # la durée s'ajoute, l'effet ne se cumule pas
			if ct["recharge"] <= 0.0:
				return false
			ct["lent"] += v
		"gel":
			if ct["recharge"] <= 0.0:
				return false
			ct["gel"] += v
		"peste", "ferveur":   # comme ralentir : la durée s'ajoute, le multiplicateur ne se cumule pas
			if Cartes.principale(e) == "":
				return false
			ct[effet] += v
		_:
			return false
	return true


## Effet direct sur un seigneur (dégâts et poison sur l'adversaire, bouclier et soin sur le sien).
func _effet_seigneur(k: int, j: int, camp: int, effet: String, v: float) -> void:
	var c: Dictionary = camps[camp]
	match effet:
		"degats", "principale":
			var absorbe := minf(c["bouclier"], v)
			c["bouclier"] -= absorbe
			c["pv"] -= v - absorbe
			_log(k, j, "", "degats", v)
		"poison":
			c["poison"] += v
			_log(k, j, "", "poison", v)
		"brulure":
			c["brulure"] += v
			_log(k, j, "", "brulure", v)
		"bouclier":
			c["bouclier"] += v
			_log(k, j, "", "bouclier", v)
		"soin":
			c["pv"] = minf(c["pv_max"], c["pv"] + v)
			_log(k, j, "", "soin", v)


## Déclencheurs : « quand » = debut, agit, pv_moitie. La carte i du camp k est la source (-1 : aucune).
func _evenement(quand: String, k: int, i: int) -> void:
	for kk in 2:
		var cartes: Array = camps[kk]["cartes"]
		for j in cartes.size():
			for r in cartes[j]["regles"]:
				if r.get("genre", "") != "declencheur" or r.get("quand", "") != quand:
					continue
				if quand == "agit":
					if r.get("duree", "") == "action":   # dépense pour l'action même : réglée avant qu'elle agisse
						continue
					if not _source_ok(kk, j, r, k, i):
						continue
				elif kk != k:
					continue
				_appliquer_regle(kk, j, r)


## La carte i du camp k (qui vient d'agir) est-elle dans la source de la règle r de la carte j du camp kk ?
func _source_ok(kk: int, j: int, r: Dictionary, k: int, i: int) -> bool:
	var src: String = r.get("source", "soi")
	var porteur: Dictionary = defs[camps[kk]["cartes"][j]["id"]]
	if not Cartes.filtre_ok(defs[camps[k]["cartes"][i]["id"]], r.get("source_filtre", ""), porteur):
		return false
	if src == "soi":
		return kk == k and j == i
	if src in ["adverses", "adverse_prochaine", "adverse_rapide"]:
		return kk != k
	return kk == k and i in Cartes.zone_cartes(camps[k]["plateau"], defs, j, src)


## Avance le combat de `dt` secondes.
func avancer(dt: float) -> void:
	if fini:
		return
	_accu += dt
	while _accu >= PAS and not fini:
		_accu -= PAS
		_pas()


func _pas() -> void:
	temps += PAS
	for k in 2:
		var c: Dictionary = camps[k]
		for i in c["cartes"].size():
			var carte: Dictionary = c["cartes"][i]
			carte["flash"] = maxf(0.0, carte["flash"] - PAS)
			carte["peste"] = maxf(0.0, carte["peste"] - PAS)
			carte["ferveur"] = maxf(0.0, carte["ferveur"] - PAS)
			if carte["recharge"] <= 0.0:
				continue
			if carte["gel"] > 0.0:   # gelée : la recharge n'avance pas
				carte["gel"] = maxf(0.0, carte["gel"] - PAS)
				continue
			if carte["lent"] > 0.0:
				carte["lent"] = maxf(0.0, carte["lent"] - PAS)
				carte["temps"] += PAS / Cartes.FACTEUR_RALENTI
			else:
				carte["temps"] += PAS
			if carte["temps"] >= carte["recharge"]:
				carte["temps"] -= carte["recharge"]
				_declencher(k, i)
	# poison : chaque seconde, dégâts égaux aux charges, sans passer par le bouclier
	_seconde_poison += PAS
	if _seconde_poison >= 1.0:
		_seconde_poison -= 1.0
		for k in 2:
			if camps[k]["poison"] > 0:
				camps[k]["pv"] -= camps[k]["poison"]
				evenements.append({"temps": temps, "camp": 1 - k, "carte": -1, "texte": "",
					"type": "tic_poison", "valeur": camps[k]["poison"]})
			# brûlure : absorbée par le bouclier, puis perd 25 % de ses charges
			var b: float = camps[k]["brulure"]
			if b > 0.0:
				var absorbe := minf(camps[k]["bouclier"], b)
				camps[k]["bouclier"] -= absorbe
				camps[k]["pv"] -= b - absorbe
				evenements.append({"temps": temps, "camp": 1 - k, "carte": -1, "texte": "",
					"type": "tic_brulure", "valeur": b})
				camps[k]["brulure"] = b * Cartes.DECLIN_BRULURE if b * Cartes.DECLIN_BRULURE >= 0.5 else 0.0
		_verifier_moitie()
	# éboulement
	if temps >= DEBUT_EBOULEMENT:
		_seconde_eboul += PAS
		if _seconde_eboul >= 1.0:
			_seconde_eboul -= 1.0
			var part := EBOULEMENT_PART * ceilf(temps - DEBUT_EBOULEMENT)
			var degs := []
			for c in camps:
				var deg := roundf(c["pv_max"] * part)
				c["pv"] -= deg
				degs.append(deg)
			evenements.append({"temps": temps, "camp": -1, "carte": -1, "texte": "Éboulement : %d / %d dégâts" % degs,
				"type": "eboulement", "valeur": degs[0], "valeurs": degs})
	_verifier_fin()


func _declencher(k: int, i: int) -> void:
	var moi: Dictionary = camps[k]
	var lui: Dictionary = camps[1 - k]
	var carte: Dictionary = moi["cartes"][i]
	var e: Dictionary = carte["effets"].duplicate()
	var f := Cartes.facteur_puissance(carte)
	for cle in Cartes.VALEURS_PUISSANCE:
		if e.has(cle):
			e[cle] = Cartes.puissance(float(e[cle]), f)
	carte["flash"] = 0.3
	var def: Dictionary = defs[carte["id"]]
	var nom: String = def["nom"]
	if e.has("degats"):
		var d: float = e["degats"]
		var absorbe := minf(lui["bouclier"], d)
		lui["bouclier"] -= absorbe
		lui["pv"] -= d - absorbe
		_log(k, i, "%s : %d dégâts" % [nom, d], "degats", d)
		carte["effets"]["degats"] += moi["frenesie"]
	if e.has("bouclier"):
		moi["bouclier"] += e["bouclier"]
		_log(k, i, "%s : +%d bouclier" % [nom, e["bouclier"]], "bouclier", e["bouclier"])
	if e.has("soin"):
		moi["pv"] = minf(moi["pv_max"], moi["pv"] + e["soin"])
		_log(k, i, "%s : +%d PV" % [nom, e["soin"]], "soin", e["soin"])
	if e.has("poison"):
		lui["poison"] += e["poison"]
		_log(k, i, "%s : +%d poison" % [nom, e["poison"]], "poison", e["poison"])
	if e.has("brulure"):
		lui["brulure"] += e["brulure"]
		_log(k, i, "%s : +%d brûlure" % [nom, e["brulure"]], "brulure", e["brulure"])
	for ctl in Cartes.CONTROLES + Cartes.SOUTIENS:
		if e.has(ctl):
			for t in _cibles(k, i, Cartes.cible_action(def, ctl), ""):
				if _effet_carte(camps[t.x]["cartes"][t.y], ctl, e[ctl]):
					_log(t.x, t.y, "", ctl, e[ctl])
	_evenement("agit", k, i)
	_verifier_moitie()


## Déclencheurs « sous 50 % de PV » (une fois par combat et par camp).
func _verifier_moitie() -> void:
	for k in 2:
		var c: Dictionary = camps[k]
		if not c["moitie"] and c["pv"] < c["pv_max"] * 0.5:
			c["moitie"] = true
			_evenement("pv_moitie", k, -1)


func _log(k: int, i: int, t: String, type := "", valeur := 0.0) -> void:
	evenements.append({"temps": temps, "camp": k, "carte": i, "texte": t, "type": type, "valeur": valeur})


func _verifier_fin() -> void:
	var mort0: bool = camps[0]["pv"] <= 0
	var mort1: bool = camps[1]["pv"] <= 0
	if mort0 or mort1 or temps >= DUREE_MAX:
		fini = true
		if mort0 and mort1:
			vainqueur = 2
		elif mort1:
			vainqueur = 0
		elif mort0:
			vainqueur = 1
		else:
			var r0: float = camps[0]["pv"] / camps[0]["pv_max"]
			var r1: float = camps[1]["pv"] / camps[1]["pv_max"]
			vainqueur = 0 if r0 > r1 else (1 if r1 > r0 else 2)


## Part des PV adverses retirés (0 à 1), pour les récompenses partielles.
func entame_adverse() -> float:
	return clampf(1.0 - camps[1]["pv"] / camps[1]["pv_max"], 0.0, 1.0)


## Simule tout le combat d'un coup.
func resoudre() -> void:
	while not fini:
		_pas()
