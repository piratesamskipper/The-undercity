class_name Incursion
extends RefCounted
## Déroulement d'une incursion (prototype) : 9 étages (3 égouts, 3 catacombes, 3 Underdark).
## Chaque étage : une porte (trois au choix), un combat contre des monstres (trois groupes au choix),
## une deuxième porte, puis un combat JCJ (plateau généré en attendant les vrais joueurs).

const ETAGES := 9
const ZONES := ["Égouts", "Catacombes", "Underdark"]
const EFFECTIFS_DEPART := 10
const PART_SI_ELIMINE := 0.75
const NIVEAU_MAX := 3
const DEPART := {"HR": ["soldat_d_egenon", "pietaille_de_la_meute", "chair_a_canon"], "G": ["bleusaille", "arbalete", "pavois"]}

var defs: Dictionary            # id -> définition de carte
var faction := "HR"
var adverse := "G"
var etage := 1
var phase := "evenement"        # evenement (portes), monstres, preparation_pve, preparation_jcj, niveau, palier, fin
var porte := 1                  # première ou deuxième porte de l'étage
var monstres: Array = []        # groupes de monstres proposés : [{nom, plateau, difficulte, butin, xp}]
var groupe: Dictionary = {}     # groupe de monstres choisi pour le combat PvE
var effectifs := EFFECTIFS_DEPART
var butin := 0
var plateau: Array = []         # [{id, niveau, ancre}]
var reserve: Array = []         # grille 3x3 comme le plateau : [{id, niveau, ancre}]
var options: Array = []         # choix de l'événement en cours
var issue := ""                 # abri, elimine, complete
var dernier := ""               # texte du dernier résultat
var franchis := 0               # étages entièrement franchis
var annonce := ""
# expérience et talents du seigneur
var xp := 0
var niveau := 1
var talents: Array = []         # ids des talents choisis
var talents_defs := {}          # id -> définition (jeu/donnees/talents.json)
var niveaux_a_choisir := 0
var phase_apres := ""           # phase à reprendre après le choix de niveau
var choix_niveau: Array = []               # dernière fusion (affichée par l'écran puis effacée)
var rng := RandomNumberGenerator.new()
var legendaires: Array = []     # légendaires déjà obtenues pendant cette incursion (une fois chacune)
## Moteur de combat : « melee » (combat par manches du jeu) ; « temps » et « initiative » : anciens moteurs, gardés pour les tests.
static var moteur := "melee"    # combat par manches, les cartes s'affrontent (« temps » et « initiative » : anciens moteurs, tests)


func _init(definitions: Dictionary, camp := "HR") -> void:
	rng.randomize()
	defs = definitions
	for t in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/talents.json")):
		talents_defs[t["id"]] = t
	faction = camp
	adverse = "G" if camp == "HR" else "HR"
	var depart: Array = DEPART[faction].filter(func(id): return defs.has(id))
	if depart.is_empty():   # cartes de départ supprimées dans l'éditeur : prendre les premières de la faction
		for id in defs:
			if defs[id]["faction"] == faction and depart.size() < 3:
				depart.append(id)
	for id in depart:
		var a = Cartes.place_libre(plateau, defs, id, zone_plateau())
		if a != null:
			plateau.append({"id": id, "niveau": 1, "ancre": a})
		else:
			var ar = Cartes.place_libre(reserve, defs, id)
			if ar != null:
				reserve.append({"id": id, "niveau": 1, "ancre": ar})
	generer_options()


func zone() -> int:
	return (etage - 1) / 3 + 1


func nom_zone() -> String:
	return ZONES[zone() - 1]


## PV en combat : suivent le niveau du seigneur (×1,42 par niveau, environ ×10 sur une incursion).
static func pv_niveau(n: int) -> int:
	return int(snappedf(100.0 * pow(1.42, n - 1), 10.0))


## Partie ouverte du plateau : 2x2 au niveau 1, 3x2, 3x3, puis 4x3 au niveau 4.
func zone_plateau() -> Vector2i:
	return Cartes.zone_niveau(niveau)


func pv_combat() -> int:
	return pv_niveau(niveau)


## Niveau attendu d'un seigneur à cet étage (adversaires générés).
func niveau_adverse() -> int:
	return 1 + roundi((etage - 1) * 0.6)


func mort_subite() -> bool:
	return effectifs <= 0


# --- Événements --------------------------------------------------------------

func _cartes_disponibles(camp: String) -> Array:
	var res := []
	for id in defs:
		if defs[id]["faction"] == camp and int(defs[id].get("rang", 1)) <= zone() and not Cartes.legendaire(defs[id]):
			res.append(id)
	return res


## Cartes possédées (plateau puis réserve) : [{grille, i, carte}].
func possedees() -> Array:
	var res := []
	for i in plateau.size():
		res.append({"grille": "plateau", "i": i, "carte": plateau[i]})
	for i in reserve.size():
		res.append({"grille": "reserve", "i": i, "carte": reserve[i]})
	return res


## Exemplaire déjà possédé de cette carte à ce niveau, qui peut encore monter : {grille, i, carte} ou {}.
func exemplaire(id: String, niveau: int) -> Dictionary:
	if niveau >= NIVEAU_MAX:
		return {}
	for p in possedees():
		if p["carte"]["id"] == id and int(p["carte"]["niveau"]) == niveau:
			return p
	return {}


## Nombre de recrues proposées dans la fenêtre de recrutement.
const CHOIX_RECRUES := 3


## Trois trous entre les combats, toujours les mêmes : Recrutement (une fenêtre à plusieurs recrues),
## Amélioration d'une carte du plateau, Butin. Sans carte à améliorer, des survivants (ou plus de butin).
func generer_options() -> void:
	options.clear()
	options.append({"type": "recrutement", "choix": _choix_recrues(), "texte": "Recrutement"})
	var ameliorables := []
	for i in plateau.size():
		if int(plateau[i]["niveau"]) < NIVEAU_MAX and not Cartes.legendaire(defs[plateau[i]["id"]]):
			ameliorables.append(i)
	if not ameliorables.is_empty():
		var i: int = ameliorables[rng.randi() % ameliorables.size()]
		var c: Dictionary = plateau[i]
		options.append({"type": "amelioration", "index": i,
			"texte": "Améliorer : %s (niveau %d → %d)" % [defs[c["id"]]["nom"], c["niveau"], c["niveau"] + 1]})
	elif effectifs < EFFECTIFS_DEPART:
		options.append({"type": "effectif", "texte": "Recueillir des survivants : +1 effectif"})
	else:
		options.append({"type": "butin", "n": 2 * zone(), "texte": "Fouiller les décombres : +%d butin" % (2 * zone())})
	var n := 3 * zone()
	options.append({"type": "butin", "n": n, "texte": "Fouiller les décombres : +%d butin" % n})


## Recrues de la fenêtre de recrutement : un doublon d'une carte possédée (fusion) quand c'est possible,
## puis des cartes tirées au hasard parmi celles de la zone.
func _choix_recrues() -> Array:
	var choix := []
	var pool := _cartes_disponibles(faction)
	pool.shuffle()
	var doublons := []
	for p in possedees():   # une légendaire ne fusionne pas
		if int(p["carte"]["niveau"]) < NIVEAU_MAX and not Cartes.legendaire(defs[p["carte"]["id"]]):
			doublons.append(p)
	if not doublons.is_empty():
		var c: Dictionary = doublons[rng.randi() % doublons.size()]["carte"]
		choix.append(_option_recrue(c["id"], int(c["niveau"])))
		pool.erase(c["id"])
	for id in pool.slice(0, CHOIX_RECRUES - choix.size()):
		var n := 2 if zone() >= 2 and rng.randf() < 0.3 else 1
		choix.append(_option_recrue(id, n))
	choix.shuffle()
	return choix


func _option_recrue(id: String, niveau: int) -> Dictionary:
	var fusion := not exemplaire(id, niveau).is_empty()
	return {"type": "carte", "id": id, "niveau": niveau, "fusion": fusion,
		"texte": "%s : %s (niveau %d)" % ["Fusionner" if fusion else "Recruter", defs[id]["nom"], niveau + (1 if fusion else 0)]}


## Recrute une carte : fusionne avec un exemplaire de même niveau s'il y en a un, sinon la pose
## sur le plateau, sinon dans la réserve. Renvoie false si elle n'a trouvé aucune place.
func recruter(id: String, niveau := 1) -> bool:
	var ex := exemplaire(id, niveau)
	if not ex.is_empty():
		ex["carte"]["niveau"] = niveau + 1
		_croissance(id, ex["carte"])
		annonce = "Fusion ! %s niv. %d" % [defs[id]["nom"], niveau + 1]
		return true
	var a = Cartes.place_libre(plateau, defs, id, zone_plateau())
	if a != null:
		var nouvelle := {"id": id, "niveau": niveau, "ancre": a}
		plateau.append(nouvelle)
		_croissance(id, nouvelle)
		return true
	var ar = Cartes.place_libre(reserve, defs, id)
	if ar != null:
		var nouvelle := {"id": id, "niveau": niveau, "ancre": ar}
		reserve.append(nouvelle)
		_croissance(id, nouvelle)
		return true
	return false


## Déclencheurs « quand on recrute » : chaque carte possédée dont la règle accepte la recrue
## gagne son bonus pour toute l'incursion (elle-même, ou ses cibles sur le plateau).
func _croissance(id: String, recrue: Dictionary) -> void:
	var def_recrue: Dictionary = defs[id]
	for p in possedees():
		var c: Dictionary = p["carte"]
		if is_same(c, recrue):
			continue
		var d: Dictionary = defs[c["id"]]
		for r in Cartes.regles(d):
			if r.get("genre", "") != "declencheur" or r.get("quand", "") != "recrue":
				continue
			if not Cartes.filtre_ok(def_recrue, r.get("source_filtre", ""), d):
				continue
			var effet: String = r.get("effet", "")
			if not effet in Cartes.EFFETS_VALEUR:
				continue
			var gain := float(r.get("valeur", 0)) * Cartes.multiplicateur(int(c["niveau"]))
			var cibles := [c]
			var zone: String = r.get("cible", "soi")
			if zone != "soi":
				cibles = []
				if p["grille"] == "plateau":
					var i: int = p["i"]
					for j in Cartes.zone_cartes(plateau, defs, i, zone):
						if Cartes.filtre_ok(defs[plateau[j]["id"]], r.get("filtre", ""), d):
							cibles.append(plateau[j])
			if r.get("nombre", "") == "un" and cibles.size() > 1:
				cibles = [cibles[0]]
			for t in cibles:
				Cartes.ajouter_bonus(t, effet, gain)


## `j` : la recrue choisie dans la fenêtre de recrutement (la première si on ne précise pas).
func choisir_option(i: int, j := 0) -> void:
	var o: Dictionary = options[i]
	if o["type"] == "recrutement":
		o = o["choix"][j] if j < o["choix"].size() else {"type": "rien"}
	match o["type"]:
		"carte":
			if not recruter(o["id"], int(o.get("niveau", 1))):
				annonce = "Plus de place : %s est abandonné." % defs[o["id"]]["nom"]
		"amelioration":
			plateau[o["index"]]["niveau"] += 1
		"effectif":
			effectifs = mini(EFFECTIFS_DEPART, effectifs + 1)
		"butin":
			butin += int(o["n"])
	options.clear()
	if porte == 1:
		generer_monstres()
		phase = "monstres"
	else:
		phase = "preparation_jcj"


# --- Monstres ----------------------------------------------------------------

const DIFFICULTES := [
	{"nom": "facile", "cartes": -1, "niveau": -0.35, "butin": 0.6, "xp": 2},
	{"nom": "normal", "cartes": 0, "niveau": 0.0, "butin": 1.0, "xp": 3},
	{"nom": "redoutable", "cartes": 1, "niveau": 0.4, "butin": 1.6, "xp": 4},
]


## Trois groupes de monstres au choix, du plus facile au plus redoutable, chacun avec sa récompense.
func generer_monstres() -> void:
	monstres.clear()
	for k in DIFFICULTES.size():
		var dif: Dictionary = DIFFICULTES[k]
		var p := generer_adversaire(true, int(dif["cartes"]), float(dif["niveau"]))
		monstres.append({"nom": _nom_groupe(p), "plateau": p, "difficulte": k,
			"butin": roundi(5 * zone() * float(dif["butin"])), "xp": int(dif["xp"])})


## Nom d'un groupe : la famille la plus présente (« Bande — Formation »).
func _nom_groupe(p: Array) -> String:
	var compte := {}
	for c in p:
		var f := Cartes.famille(defs[c["id"]])
		if f != "":
			compte[f] = compte.get(f, 0) + 1
	var meilleure := ""
	for f in compte:
		if meilleure == "" or compte[f] > compte[meilleure]:
			meilleure = f
	return "Patrouille" if meilleure == "" else Cartes.nom_famille(meilleure)


func choisir_monstre(i: int) -> void:
	groupe = monstres[i]
	monstres.clear()
	phase = "preparation_pve"


# --- Placement (hors combat) -------------------------------------------------

## Déplace une carte d'une grille à l'autre (ou dans la même) : grilles « plateau » et « reserve ».
func deplacer_carte(source: String, i: int, dest: String, ancre: Vector2i) -> bool:
	var src: Array = plateau if source == "plateau" else reserve
	var dst: Array = plateau if dest == "plateau" else reserve
	var c: Dictionary = src[i]
	# poser une carte sur un exemplaire identique de même niveau : fusion
	var cible: int = Cartes.occupation(dst, defs).get(ancre, -1)
	if cible >= 0 and not (source == dest and cible == i):
		var t: Dictionary = dst[cible]
		if t["id"] == c["id"] and t["niveau"] == c["niveau"] and int(c["niveau"]) < NIVEAU_MAX:
			t["niveau"] = int(t["niveau"]) + 1
			t["bonus"] = Cartes.fusionner_bonus(t, c)
			src.remove_at(i)
			annonce = "Fusion ! %s niv. %d" % [defs[c["id"]]["nom"], t["niveau"]]
			return true
	var sauf := i if source == dest else -1
	if not Cartes.peut_placer(dst, defs, c["id"], ancre, sauf, zone_plateau() if dest == "plateau" else Cartes.GRILLE):
		return false
	if source == dest:
		c["ancre"] = ancre
	else:
		src.remove_at(i)
		var copie := c.duplicate()
		copie["ancre"] = ancre
		dst.append(copie)
	return true


## Échange deux cartes de même forme (dans une grille ou d'une grille à l'autre).
func echanger(source: String, i: int, dest: String, j: int) -> bool:
	var src: Array = plateau if source == "plateau" else reserve
	var dst: Array = plateau if dest == "plateau" else reserve
	if source == dest and i == j:
		return false
	var a: Dictionary = src[i]
	var b: Dictionary = dst[j]
	if defs[a["id"]]["forme"] != defs[b["id"]]["forme"]:
		return false
	var ancre_a: Vector2i = a["ancre"]
	a["ancre"] = b["ancre"]
	b["ancre"] = ancre_a
	if source != dest:
		src[i] = b
		dst[j] = a
	return true


## Range une carte du plateau dans la première place libre de la réserve.
func ranger(i: int) -> bool:
	var a = Cartes.place_libre(reserve, defs, plateau[i]["id"])
	if a == null:
		return false
	return deplacer_carte("plateau", i, "reserve", a)


# --- Légendaires ---------------------------------------------------------------

## Motifs de légendaires réalisés sur le plateau (hors légendaires déjà obtenues).
func motifs_realises() -> Array:
	return Cartes.motifs_realises(plateau, defs, faction, legendaires)


## Fond les cartes d'un motif réalisé en leur légendaire, à leur place. Renvoie son id, "" si impossible.
func invoquer(id: String) -> String:
	for m in motifs_realises():
		if m["id"] != id:
			continue
		var indices: Array = m["indices"].duplicate()
		indices.sort()
		indices.reverse()
		for i in indices:
			plateau.remove_at(i)
		plateau.append({"id": id, "niveau": 1, "ancre": m["ancre"]})
		legendaires.append(id)
		annonce = "Légendaire ! %s" % defs[id]["nom"]
		return id
	return ""


# --- Combats -----------------------------------------------------------------

## Plateau adverse généré : plus de cartes et de meilleurs niveaux en profondeur.
func generer_adversaire(pve: bool, cartes_en_plus := 0, niveau_en_plus := 0.0) -> Array:
	var p := []
	var pool := _cartes_disponibles(adverse)
	if pool.is_empty():
		return p
	var n := clampi(2 + (etage * 2 + 1) / 3 - (1 if pve else 0) + cartes_en_plus, 2, 9)
	# niveau moyen des cartes adverses : 1 au premier étage, 2,6 au neuvième (un peu moins pour les monstres),
	# chaque carte tirée au-dessus ou au-dessous de la moyenne pour une montée sans palier
	var moyen := clampf(1.15 + (etage - 1) / 4.0 - (0.4 if pve else 0.0) + niveau_en_plus, 1.0, 3.0)
	for essai in 30:
		if p.size() >= n:
			break
		var id: String = pool[rng.randi() % pool.size()]
		var a = Cartes.place_libre(p, defs, id, Cartes.zone_niveau(niveau_adverse()))
		if a != null:
			var niv := int(moyen) + (1 if rng.randf() < moyen - int(moyen) else 0)
			p.append({"id": id, "niveau": clampi(niv, 1, NIVEAU_MAX), "ancre": a})
	return placer_au_mieux(p, Cartes.zone_niveau(niveau_adverse()))


## Placement de l'adversaire : parmi plusieurs dispositions tirées au hasard (et celle de départ), celle qui
## laisse agir le plus de cartes, met une première ligne solide et remplit ses conditions de placement
## (Rang serré, Miroir, bonus par voisine…).
const PLACEMENT_ESSAIS := 40


func placer_au_mieux(p: Array, z: Vector2i) -> Array:
	if p.size() < 2:
		return p
	var meilleur := p
	var score := valeur_placement(p)
	for essai in PLACEMENT_ESSAIS:
		var ordre := p.duplicate(true)
		for i in range(ordre.size() - 1, 0, -1):   # mélange (avec le tirage de l'incursion)
			var j := rng.randi() % (i + 1)
			var t = ordre[i]; ordre[i] = ordre[j]; ordre[j] = t
		var q := []
		for c in ordre:
			var libres := []
			for y in z.y:
				for x in z.x:
					if Cartes.peut_placer(q, defs, c["id"], Vector2i(x, y), -1, z):
						libres.append(Vector2i(x, y))
			if libres.is_empty():
				break
			q.append({"id": c["id"], "niveau": c["niveau"], "ancre": libres[rng.randi() % libres.size()]})
		if q.size() != p.size():
			continue
		var s := valeur_placement(q)
		if s > score:
			score = s
			meilleur = q
	return meilleur


## Qualité d'une disposition adverse, vue comme le camp de droite d'un combat : cartes qui peuvent agir,
## première ligne, et valeurs des cartes une fois les effets permanents (et conditions) appliqués.
func valeur_placement(q: Array) -> float:
	var d := DuelMelee.new(defs, [], q, [100, 100])
	var v := d._valeur_disposition(1)
	for c in d.camps[1]["cartes"]:
		var pr := Cartes.principale(c["effets"])
		if pr != "":
			v += float(c["effets"][pr]) / 15.0
	return v


func nouveau_duel(pve: bool) -> DuelCartes:
	# l'adversaire a lui aussi des talents, de plus en plus nombreux en profondeur (un de plus en JCJ)
	var talents_adverses := []
	var pool := talents_defs.values().filter(func(t): return t["faction"] == adverse)
	pool.shuffle()
	for t in pool.slice(0, talents_adverses_nombre(pve)):
		talents_adverses.append(t["effet"])
	var p: Array = groupe["plateau"] if pve and not groupe.is_empty() else generer_adversaire(pve)
	if moteur == "melee":
		var dm := DuelMelee.new(defs, plateau, p, [pv_combat(), pv_niveau(niveau_adverse())],
			[effets_talents(), talents_adverses])
		dm.zones = [zone_plateau(), Cartes.zone_niveau(niveau_adverse())]
		return dm
	if moteur == "initiative":
		return DuelInitiative.new(defs, plateau, p, [pv_combat(), pv_niveau(niveau_adverse())],
			[effets_talents(), talents_adverses])
	return DuelCartes.new(defs, plateau, p, [pv_combat(), pv_niveau(niveau_adverse())],
		[effets_talents(), talents_adverses])


# --- Expérience et talents ---------------------------------------------------

func talents_adverses_nombre(pve: bool) -> int:
	return (etage - 1) / 2 + (0 if pve or etage == 1 else 1)

## XP nécessaire pour passer au niveau suivant.
func seuil() -> int:
	return 4 + 2 * niveau


func gagner_xp(n: int) -> void:
	xp += n
	while xp >= seuil():
		xp -= seuil()
		niveau += 1
		niveaux_a_choisir += 1


func effets_talents() -> Array:
	return talents.map(func(id): return talents_defs[id]["effet"])


## Trois choix à chaque niveau : deux talents (s'il en reste) et une amélioration de carte ou un bonus.
func generer_choix_niveau() -> void:
	choix_niveau.clear()
	var pool := talents_defs.values().filter(func(t): return t["faction"] == faction and not t["id"] in talents)
	pool.shuffle()
	for t in pool.slice(0, 2):
		choix_niveau.append({"type": "talent", "id": t["id"], "texte": "%s : %s" % [t["nom"], t["texte"]]})
	var ameliorables := []
	for i in plateau.size():
		if int(plateau[i]["niveau"]) < NIVEAU_MAX and not Cartes.legendaire(defs[plateau[i]["id"]]):
			ameliorables.append(i)
	if not ameliorables.is_empty():
		var i: int = ameliorables[rng.randi() % ameliorables.size()]
		choix_niveau.append({"type": "amelioration", "index": i,
			"texte": "Améliorer : %s" % defs[plateau[i]["id"]]["nom"]})
	while choix_niveau.size() < 3:
		if effectifs < EFFECTIFS_DEPART and not choix_niveau.any(func(o): return o["type"] == "effectif"):
			choix_niveau.append({"type": "effectif", "texte": "+1 effectif"})
		else:
			choix_niveau.append({"type": "butin", "n": 4 * zone(), "texte": "+%d butin" % (4 * zone())})


func choisir_niveau(i: int) -> void:
	var o: Dictionary = choix_niveau[i]
	match o["type"]:
		"talent":
			talents.append(o["id"])
		"amelioration":
			plateau[o["index"]]["niveau"] += 1
		"effectif":
			effectifs = mini(EFFECTIFS_DEPART, effectifs + 1)
		"butin":
			butin += int(o["n"])
	niveaux_a_choisir -= 1
	if niveaux_a_choisir > 0:
		generer_choix_niveau()
	else:
		choix_niveau.clear()
		phase = phase_apres


## Applique le résultat d'un combat terminé, puis propose les montées de niveau éventuelles.
func fin_combat(duel: DuelCartes, pve: bool) -> void:
	_fin_combat(duel, pve)
	var gain := (int(groupe.get("xp", 3)) if pve else 5) if duel.vainqueur == 0 else 1
	var zone_avant := zone_plateau()
	gagner_xp(gain)
	dernier += " +%d XP." % gain
	if niveaux_a_choisir > 0 and phase != "fin":
		dernier += " Niveau %d !" % niveau
		if zone_plateau() != zone_avant:
			dernier += " Le plateau s'agrandit (%dx%d)." % [zone_plateau().x, zone_plateau().y]
	if phase != "fin" and niveaux_a_choisir > 0:
		phase_apres = phase
		phase = "niveau"
		generer_choix_niveau()


## Pièces de récupération restantes revendues en fin de combat gagné (règles « fin_combat » → « butin »).
func _revente(duel: DuelCartes) -> int:
	var pieces := float(duel.camps[0].get("pieces", 0.0))
	var total := 0.0
	for c in plateau:
		for r in Cartes.regles(defs[c["id"]]):
			if r.get("quand", "") == "fin_combat" and r.get("effet", "") == "butin":
				total += float(r.get("valeur", 0)) * pieces
	return roundi(total)


func _fin_combat(duel: DuelCartes, pve: bool) -> void:
	if duel is DuelMelee:   # les glissements ne durent que le combat
		(duel as DuelMelee).remettre_en_place()
	var base: int = (int(groupe.get("butin", 5 * zone())) if pve else 10 * zone())
	var quoi := "Combat PvE" if pve else "Combat JCJ"
	if duel.vainqueur == 0:
		var revente := _revente(duel)
		butin += base + revente
		dernier = "%s gagné : +%d butin." % [quoi, base + revente]
		if revente > 0:
			dernier += " (dont %d de pièces revendues)" % revente
	else:
		var partiel := roundi(base * 0.5 * duel.entame_adverse())
		butin += partiel
		if duel is DuelMelee:   # prototype : les effectifs sont les PV du seigneur
			var perte: int = (duel as DuelMelee).perte_effectifs
			effectifs -= perte
			dernier = "%s perdu : −%d effectifs." % [quoi, perte]
			if effectifs <= 0:
				effectifs = 0
				issue = "elimine"
				phase = "fin"
				return
		elif mort_subite():
			issue = "elimine"
			phase = "fin"
			dernier = "%s perdu en mort subite : incursion terminée." % quoi
			return
		if not duel is DuelMelee:
			effectifs = maxi(0, effectifs - zone())
			dernier = "%s perdu : −%d effectifs, +%d butin (adversaire entamé à %d %%).%s" % [
			quoi, zone(), partiel, roundi(duel.entame_adverse() * 100),
			" Mort subite : la prochaine défaite vous élimine !" if mort_subite() else ""]
	if pve:
		groupe = {}
		porte = 2
		phase = "evenement"
		generer_options()
		return
	franchis = etage
	if etage >= ETAGES:
		issue = "complete"
		phase = "fin"
	else:
		phase = "palier"


func continuer() -> void:
	etage += 1
	porte = 1
	phase = "evenement"
	generer_options()


func rentrer_a_l_abri() -> void:
	issue = "abri"
	phase = "fin"


func butin_final() -> int:
	return butin if issue != "elimine" else int(floor(butin * PART_SI_ELIMINE))


## Étages entièrement franchis.
func etages_franchis() -> int:
	return franchis


func niveau_victoire() -> String:
	var f := etages_franchis()
	if f >= 9:
		return "Underdark conquis"
	if f >= 6:
		return "Catacombes franchies"
	if f >= 3:
		return "Égouts franchis"
	return "Aucun palier"
