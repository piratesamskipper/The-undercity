class_name DuelInitiative
extends DuelCartes
## PROTOTYPE (simulation seulement, pas encore d'interface) : combat par manches et file d'initiative.
##
## À chaque manche, les 24 valeurs d'initiative sont distribuées au hasard : 12 à chaque camp.
## Chaque camp pose ses cartes actives sur ses valeurs (une carte par valeur) ; la valeur de la carte
## s'ajoute à son modificateur d'initiative (cartes rapides : négatif, lentes : positif).
## Les actions se résolvent dans l'ordre croissant (à égalité : le joueur d'abord, puis l'ordre choisi).
## Chaque carte agit une fois par manche ; on vise toujours les PV du seigneur adverse.
## Les valeurs non utilisées donnent un petit bouclier.
##
## Conversion depuis le combat en secondes : une manche vaut MANCHE secondes. Les valeurs d'une carte
## sont multipliées par MANCHE / recharge, pour garder la même force qu'avant ; une seconde de gel,
## d'avance ou de ralentissement vaut 24 / MANCHE points d'initiative.

const MANCHE := 5.0               # secondes d'ancien combat par manche
const VALEURS := 24
const PAR_CAMP := 12
const POINTS_PAR_SECONDE := VALEURS / MANCHE
const FIN_MANCHE := 28.0          # repoussée au-delà, l'action est perdue pour cette manche
const BONUS_RESTE := 0.01         # bouclier par valeur inutilisée : 1 % des PV max

var strategies := ["malin", "malin"]   # placement de chaque camp : hasard, ordre, malin
var rng := RandomNumberGenerator.new()
var manche := 0
var placements: Array = [{}, {}]       # par camp : index de carte -> valeur posée (manche en cours)
var valeurs_tirees: Array = [[], []]


func _init(definitions: Dictionary, plateau_joueur: Array, plateau_adverse: Array, pv, talents := [[], []],
		strat := ["malin", "malin"], graine := -1) -> void:
	super(definitions, plateau_joueur, plateau_adverse, pv, talents)
	strategies = strat
	if graine >= 0:
		rng.seed = graine
	else:
		rng.randomize()
	for k in 2:
		for c in camps[k]["cartes"]:
			c["decal"] = float(c.get("decal", 0.0))   # points d'initiative en plus (gel, ralentir) ou en moins (avance)
			c["agi"] = false


## Modificateur d'initiative tiré de l'ancienne recharge : 3 s → -2, 5 s → +1, 8 s → +4.
static func modificateur(recharge: float) -> int:
	return clampi(roundi((recharge - 4.5) * 1.2), -4, 4)


func _effet_carte(ct: Dictionary, effet: String, v: float) -> bool:
	match effet:
		"hate":
			if ct["recharge"] <= 0.0:
				return false
			ct["decal"] = float(ct.get("decal", 0.0)) - v * POINTS_PAR_SECONDE
			return true
		"ralentir":   # ancienne règle : v secondes à vitesse / 1,5, soit v / 3 secondes perdues
			if ct["recharge"] <= 0.0:
				return false
			ct["decal"] = float(ct.get("decal", 0.0)) + v / 3.0 * POINTS_PAR_SECONDE
			return true
		"gel":
			if ct["recharge"] <= 0.0:
				return false
			ct["decal"] = float(ct.get("decal", 0.0)) + v * POINTS_PAR_SECONDE
			return true
	return super(ct, effet, v)


func resoudre() -> void:
	# une manche peut être en cours (combat joué pas à pas à l'écran) : on la termine d'abord
	if en_cours and not fini:
		while not fini:
			var v := prochaine()
			if v.x < 0:
				break
			executer(v)
		if not fini:
			terminer_manche()
	while not fini:
		jouer_manche()


func jouer_manche() -> void:
	preparer_manche()
	debut_resolution()
	# file : on reprend à chaque action la plus petite initiative, car gel ou avance la modifient
	while not fini:
		var suivante := prochaine()
		if suivante.x < 0:
			break
		executer(suivante)
	if not fini:
		terminer_manche()


# --- Pas à pas (pour l'écran) ---------------------------------------------------------------

var en_cours := false   # une manche est préparée et pas encore terminée


## Nouvelle manche : distribue les 24 valeurs et place les cartes des deux camps (selon leur stratégie).
func preparer_manche() -> void:
	manche += 1
	en_cours = true
	var tirage := range(1, VALEURS + 1)
	_melanger(tirage)
	valeurs_tirees = [tirage.slice(0, PAR_CAMP), tirage.slice(PAR_CAMP)]
	for k in 2:
		valeurs_tirees[k].sort()
		var actives := []
		for i in camps[k]["cartes"].size():
			camps[k]["cartes"][i]["agi"] = false
			if camps[k]["cartes"][i]["recharge"] > 0.0:
				actives.append(i)
		placements[k] = _placer(k, actives, valeurs_tirees[k])


## Le placement est arrêté : les valeurs inutilisées donnent leur bouclier.
func debut_resolution() -> void:
	for k in 2:
		var restes: int = PAR_CAMP - placements[k].size()
		camps[k]["bouclier"] += restes * BONUS_RESTE * camps[k]["pv_max"]


## Valeurs tirées par le camp k et non occupées.
func valeurs_libres(k: int) -> Array:
	var prises: Array = placements[k].values()
	return valeurs_tirees[k].filter(func(v): return not v in prises)


## Pose la carte i du camp k sur la valeur v (tirée par ce camp) : échange si une autre carte l'occupe.
func poser(k: int, i: int, v: int) -> bool:
	if not v in valeurs_tirees[k] or not placements[k].has(i):
		return false
	var ancienne: int = placements[k][i]
	for j in placements[k]:
		if j != i and placements[k][j] == v:
			placements[k][j] = ancienne
	placements[k][i] = v
	return true


## Prochaine action : Vector2i(camp, carte), ou (-1, -1) si la manche est finie.
func prochaine() -> Vector2i:
	return _suivante()


func initiative(k: int, i: int) -> float:
	return _initiative(k, i)


func executer(v: Vector2i) -> void:
	var carte: Dictionary = camps[v.x]["cartes"][v.y]
	carte["agi"] = true
	carte["decal"] = 0.0
	_declencher(v.x, v.y)
	_verifier_fin_sans_temps()


func terminer_manche() -> void:
	en_cours = false
	if not fini:
		_fin_de_manche()


func _initiative(k: int, i: int) -> float:
	var c: Dictionary = camps[k]["cartes"][i]
	return float(placements[k][i]) + modificateur(c["recharge"]) + c["decal"]


## Prochaine carte à agir : Vector2i(camp, carte), ou (-1, -1) si la manche est finie.
func _suivante() -> Vector2i:
	var meilleure := Vector2i(-1, -1)
	var score := INF
	for k in 2:
		for i in placements[k]:
			var c: Dictionary = camps[k]["cartes"][i]
			if c["agi"]:
				continue
			var ini := _initiative(k, i)
			if ini > FIN_MANCHE:
				continue
			# égalité : le joueur (camp 0) d'abord, puis l'ordre de pose
			var s := ini * 1000.0 + k * 100.0 + float(placements[k][i]) * 0.01
			if s < score:
				score = s
				meilleure = Vector2i(k, i)
	# pour les cibles « la plus proche d'agir » : temps simulé d'après l'initiative restante
	for k in 2:
		for i in placements[k]:
			var c: Dictionary = camps[k]["cartes"][i]
			c["temps"] = 0.0 if c["agi"] else c["recharge"] * clampf(1.0 - _initiative(k, i) / 30.0, 0.0, 0.99)
	return meilleure


## Les actions d'une manche comptent pour MANCHE secondes d'effet : on les multiplie le temps de l'action.
func _declencher(k: int, i: int) -> void:
	var carte: Dictionary = camps[k]["cartes"][i]
	var f: float = MANCHE / float(carte["recharge"])
	var e: Dictionary = carte["effets"]
	for cle in e:
		e[cle] = float(e[cle]) * f
	super(k, i)
	for cle in e:
		e[cle] = float(e[cle]) / f


## Fin de manche : poison et brûlure, durées, éboulement (après 4 manches), comme MANCHE secondes.
func _fin_de_manche() -> void:
	for s in int(MANCHE):
		temps += 1.0
		for k in 2:
			var c: Dictionary = camps[k]
			for carte in c["cartes"]:
				carte["peste"] = maxf(0.0, carte["peste"] - 1.0)
				carte["ferveur"] = maxf(0.0, carte["ferveur"] - 1.0)
			if c["poison"] > 0:
				c["pv"] -= c["poison"]
			var b: float = c["brulure"]
			if b > 0.0:
				var absorbe := minf(c["bouclier"], b)
				c["bouclier"] -= absorbe
				c["pv"] -= b - absorbe
				c["brulure"] = b * Cartes.DECLIN_BRULURE if b * Cartes.DECLIN_BRULURE >= 0.5 else 0.0
		if temps > DEBUT_EBOULEMENT:
			var part := EBOULEMENT_PART * ceilf(temps - DEBUT_EBOULEMENT)
			for c in camps:
				c["pv"] -= roundf(c["pv_max"] * part)
		_verifier_moitie()
	_verifier_fin()


func _verifier_fin_sans_temps() -> void:
	if camps[0]["pv"] <= 0 or camps[1]["pv"] <= 0:
		_verifier_fin()


# --- Placement ------------------------------------------------------------------------------

## Pose les cartes actives sur les valeurs tirées : renvoie {index de carte: valeur}.
func _placer(k: int, actives: Array, valeurs: Array) -> Dictionary:
	var res := {}
	var n := mini(actives.size(), valeurs.size())
	match strategies[k]:
		"hasard":
			var v := valeurs.duplicate()
			_melanger(v)
			var a := actives.duplicate()
			_melanger(a)
			for j in n:
				res[a[j]] = v[j]
		"ordre":   # les plus petites valeurs, dans l'ordre du plateau
			for j in n:
				res[actives[j]] = valeurs[j]
		"pire":   # l'inverse de « malin » : pour mesurer l'écart maximal dû au placement
			var a := actives.duplicate()
			a.sort_custom(func(x, y): return _priorite(k, x) < _priorite(k, y))
			for j in n:
				res[a[j]] = valeurs[valeurs.size() - n + j]
		_:   # malin : contrôles et soutiens d'abord, puis boucliers, dégâts, soins en dernier
			var a := actives.duplicate()
			a.sort_custom(func(x, y): return _priorite(k, x) > _priorite(k, y))
			for j in n:
				res[a[j]] = valeurs[j]
	return res


func _priorite(k: int, i: int) -> float:
	var c: Dictionary = camps[k]["cartes"][i]
	var e: Dictionary = c["effets"]
	var p := 0.0
	for ctl in Cartes.CONTROLES:
		if e.has(ctl):
			p += 30.0
	if e.has("ferveur"):
		p += 25.0
	for r in c["regles"]:
		if r.get("genre", "") == "declencheur" and r.get("quand", "") == "agit" \
				and not r.get("cible", "soi") in ["seigneur_adverse", "adverses", "adverse_prochaine", "adverse_rapide"]:
			p += 20.0   # renforce ses alliées : mieux avant qu'elles agissent
	if e.has("bouclier"):
		p += 5.0
	if e.has("soin"):
		p -= 5.0
	# les cartes lentes d'abord à priorité égale (elles rattrapent leur modificateur)
	return p + modificateur(c["recharge"]) * 0.1


func _melanger(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
