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
	for k in 2:
		_appliquer_passifs(k)


func _preparer(plateau: Array, pv: int, talents: Array) -> Dictionary:
	var cartes := []
	for i in plateau.size():
		var c: Dictionary = plateau[i]
		var d: Dictionary = defs[c["id"]]
		var eff := Cartes.valeurs(d, c)
		cartes.append({"id": c["id"], "recharge": float(d["recharge"]), "temps": 0.0, "effets": eff, "flash": 0.0,
			"familles": Cartes.familles(d), "famille": Cartes.famille(d)})
	var camp := {"plateau": plateau, "cartes": cartes, "pv": float(pv), "pv_max": float(pv),
		"bouclier": 0.0, "poison": 0.0, "frenesie": 0.0}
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
		for cle in ["degats", "bouclier", "soin", "poison"]:
			if e.has(cle) and t.has(cle + "_plus"):
				e[cle] += float(t[cle + "_plus"])
		if t.has("vitesse") and carte["recharge"] > 0.0:
			carte["recharge"] *= 1.0 - float(t["vitesse"])


## Renforts passifs : +dégâts aux voisines (côtés, ou diagonales si en biais).
## Meute : +valeur principale par autre carte de sa famille sur le plateau.
func _appliquer_passifs(k: int) -> void:
	var c: Dictionary = camps[k]
	for i in c["cartes"].size():
		var ci: Dictionary = c["cartes"][i]
		var p := Cartes.principale(ci["effets"])
		if ci["effets"].has("meute") and p != "":
			var n := 0
			for j in c["cartes"].size():
				if j != i and ci["famille"] in c["cartes"][j]["familles"]:
					n += 1
			ci["effets"][p] += ci["effets"]["meute"] * n
	for i in c["cartes"].size():
		var e: Dictionary = c["cartes"][i]["effets"]
		if e.has("renfort") and float(c["cartes"][i]["recharge"]) == 0.0:
			for v in Cartes.voisines(c["plateau"], defs, i, e.has("en_biais")):
				if c["cartes"][v]["effets"].has("degats"):
					c["cartes"][v]["effets"]["degats"] += e["renfort"]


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
			if carte["recharge"] <= 0.0:
				continue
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
	var e: Dictionary = carte["effets"]
	carte["flash"] = 0.3
	var nom: String = defs[carte["id"]]["nom"]
	if e.has("degats"):
		var d: float = e["degats"]
		var absorbe := minf(lui["bouclier"], d)
		lui["bouclier"] -= absorbe
		lui["pv"] -= d - absorbe
		_log(k, i, "%s : %d dégâts" % [nom, d], "degats", d)
		e["degats"] += moi["frenesie"]
	if e.has("bouclier"):
		moi["bouclier"] += e["bouclier"]
		_log(k, i, "%s : +%d bouclier" % [nom, e["bouclier"]], "bouclier", e["bouclier"])
	if e.has("soin"):
		moi["pv"] = minf(moi["pv_max"], moi["pv"] + e["soin"])
		_log(k, i, "%s : +%d PV" % [nom, e["soin"]], "soin", e["soin"])
	if e.has("poison"):
		lui["poison"] += e["poison"]
		_log(k, i, "%s : +%d poison" % [nom, e["poison"]], "poison", e["poison"])
	if e.has("hate") and carte["recharge"] > 0.0:
		for v in Cartes.voisines(moi["plateau"], defs, i, e.has("en_biais")):
			var cv: Dictionary = moi["cartes"][v]
			if cv["recharge"] > 0.0:
				cv["temps"] = minf(cv["recharge"] - 0.01, cv["temps"] + e["hate"])
		_log(k, i, "%s : hâte" % nom, "hate", 0)
	if e.has("ralentir"):
		# retarde la carte adverse la plus proche de se déclencher
		var cible := -1
		var meilleur := -1.0
		for j in lui["cartes"].size():
			var cj: Dictionary = lui["cartes"][j]
			if cj["recharge"] > 0.0 and cj["temps"] / cj["recharge"] > meilleur:
				meilleur = cj["temps"] / cj["recharge"]
				cible = j
		if cible >= 0:
			lui["cartes"][cible]["temps"] = maxf(0.0, lui["cartes"][cible]["temps"] - e["ralentir"])
		_log(k, i, "%s : ralentit l'ennemi" % nom, "ralentir", 0)
	_reactions(k, i)


## Effets déclenchés par l'action de la carte i : élan des cartes de sa famille, charge.
func _reactions(k: int, i: int) -> void:
	var moi: Dictionary = camps[k]
	var carte: Dictionary = moi["cartes"][i]
	for j in moi["cartes"].size():
		if j == i:
			continue
		var cj: Dictionary = moi["cartes"][j]
		if cj["effets"].has("elan") and cj["famille"] in carte["familles"]:
			var p := Cartes.principale(cj["effets"])
			if p != "":
				cj["effets"][p] += cj["effets"]["elan"]
				_log(k, j, "", "elan", cj["effets"]["elan"])
		if carte["effets"].has("charge") and carte["famille"] in cj["familles"] and cj["recharge"] > 0.0:
			cj["temps"] = minf(cj["recharge"] - 0.01, cj["temps"] + carte["effets"]["charge"])
	if carte["effets"].has("charge"):
		_log(k, i, "%s : charge" % defs[carte["id"]]["nom"], "charge", 0)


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
