extends Control
## Écran d'incursion (prototype JCJ) : plateau 3x3 + réserve, événements, combats en temps réel.

const CASE := 112.0
const POS_JOUEUR := Vector2(30, 120)
const POS_ADVERSE := Vector2(884, 120)

var defs := {}
var inc: Incursion
var duel: DuelCartes = null
var duel_pve := false
var vitesse := 1.0
var selection := {}             # {"plateau": i} ou {"reserve": i}
var message := ""

var entete: Label
var panneau: VBoxContainer
var vue_joueur: VuePlateau
var vue_adverse: VuePlateau
var vue_centre: VueDuel


func _ready() -> void:
	theme = Donnees.theme_tactile()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")):
		defs[d["id"]] = d
	var fond := ColorRect.new()
	fond.color = Color(0.08, 0.07, 0.07)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)

	var haut := HBoxContainer.new()
	haut.position = Vector2(8, 6)
	haut.size = Vector2(1264, 50)
	haut.add_theme_constant_override("separation", 16)
	var retour := Button.new()
	retour.text = "← Menu"
	retour.custom_minimum_size = Vector2(120, 46)
	retour.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu.tscn"))
	haut.add_child(retour)
	entete = Label.new()
	entete.add_theme_font_size_override("font_size", 22)
	entete.add_theme_color_override("font_color", Color(0.95, 0.8, 0.3))
	haut.add_child(entete)
	add_child(haut)

	vue_joueur = VuePlateau.new(self, 0)
	vue_joueur.position = POS_JOUEUR
	add_child(vue_joueur)
	vue_adverse = VuePlateau.new(self, 1)
	vue_adverse.position = POS_ADVERSE
	add_child(vue_adverse)
	vue_centre = VueDuel.new(self)
	vue_centre.position = Vector2(400, 70)
	vue_centre.size = Vector2(470, 640)
	add_child(vue_centre)

	panneau = VBoxContainer.new()
	panneau.position = Vector2(420, 70)
	panneau.size = Vector2(840, 640)
	panneau.add_theme_constant_override("separation", 10)
	add_child(panneau)

	nouvelle_incursion()


func nouvelle_incursion() -> void:
	inc = Incursion.new(defs, "HR")
	duel = null
	message = ""
	selection = {}
	rafraichir()


func _process(delta: float) -> void:
	if duel != null and not duel.fini:
		duel.avancer(delta * vitesse)
		if duel.fini:
			inc.fin_combat(duel, duel_pve)
			rafraichir()
		vue_joueur.queue_redraw()
		vue_adverse.queue_redraw()
		vue_centre.queue_redraw()


func rafraichir() -> void:
	var etat := "Étage %d / %d — %s   ·   Effectifs %d / %d%s   ·   Butin %d" % [
		inc.etage, Incursion.ETAGES, inc.nom_zone(), inc.effectifs, Incursion.EFFECTIFS_DEPART,
		" (mort subite !)" if inc.mort_subite() else "", inc.butin]
	entete.text = etat
	var en_combat := duel != null
	vue_adverse.visible = en_combat
	vue_centre.visible = en_combat
	panneau.visible = not en_combat or duel.fini
	if en_combat and duel.fini:
		panneau.position = Vector2(420, 560)
	else:
		panneau.position = Vector2(420, 70)
	for n in panneau.get_children():
		n.queue_free()
	_remplir_panneau()
	vue_joueur.queue_redraw()
	vue_adverse.queue_redraw()
	vue_centre.queue_redraw()


func _titre(t: String, taille := 24) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", taille)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panneau.add_child(l)


func _texte(t: String, couleur := Color(0.8, 0.8, 0.75)) -> void:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", couleur)
	panneau.add_child(l)


func _bouton(t: String, action: Callable, hauteur := 56) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, hauteur)
	b.pressed.connect(action)
	panneau.add_child(b)
	return b


func _remplir_panneau() -> void:
	if duel != null:
		if duel.fini:
			var r := "Victoire !" if duel.vainqueur == 0 else ("Égalité" if duel.vainqueur == 2 else "Défaite")
			_titre(r)
			_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_bouton("Continuer", func(): duel = null; rafraichir())
		return
	if message != "":
		_texte(message, Color(1, 0.6, 0.4))
	match inc.phase:
		"evenement":
			_titre("Étage %d — un événement" % inc.etage)
			_texte("Choisis une récompense :")
			for i in inc.options.size():
				var k := i
				_bouton(inc.options[i]["texte"], func(): inc.choisir_option(k); message = ""; rafraichir(), 72)
		"preparation_pve", "preparation_jcj":
			var pve: bool = inc.phase == "preparation_pve"
			_titre("Préparation — " + ("combat PvE" if pve else "combat JCJ"))
			_texte("Touche une carte (plateau ou réserve), puis une case du plateau pour la placer (coin haut-gauche de la carte), ou la réserve pour la ranger. Adjacent = côtés ; « en biais » = diagonales.")
			if inc.dernier != "":
				_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			if selection.has("plateau") or selection.has("reserve"):
				var c: Dictionary = inc.plateau[selection["plateau"]] if selection.has("plateau") else inc.reserve[selection["reserve"]]
				var d: Dictionary = defs[c["id"]]
				_texte("%s — %s, niveau %d\n%s" % [d["nom"], Cartes.NOMS_TYPES[d["type"]], c["niveau"], Cartes.resume(d, c["niveau"])],
						Color.WHITE)
			_bouton("Lancer le combat " + ("PvE" if pve else "JCJ"), func(): _lancer(pve), 64)
		"palier":
			_titre("Étage %d franchi" % inc.etage)
			_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_texte("Butin actuel : %d. Si tu es éliminé plus bas, tu n'en garderas que les 3/4." % inc.butin)
			_bouton("Descendre à l'étage %d (%s)" % [inc.etage + 1, Incursion.ZONES[inc.etage / 3]], func(): inc.continuer(); rafraichir(), 64)
			_bouton("Rentrer à l'abri (garder tout le butin)", func(): inc.rentrer_a_l_abri(); rafraichir(), 64)
		"fin":
			var titres := {"abri": "Retour à l'abri", "elimine": "Incursion perdue", "complete": "Incursion réussie !"}
			_titre(titres.get(inc.issue, "Fin"))
			if inc.dernier != "" and inc.issue == "elimine":
				_texte(inc.dernier, Color(1, 0.6, 0.4))
			_texte("Étages franchis : %d / 9 — %s" % [inc.etages_franchis(), inc.niveau_victoire()], Color.WHITE)
			_texte("Butin conservé : %d%s" % [inc.butin_final(), " (3/4 de %d)" % inc.butin if inc.issue == "elimine" else ""],
					Color(0.95, 0.8, 0.3))
			_bouton("Nouvelle incursion", nouvelle_incursion, 64)


func _lancer(pve: bool) -> void:
	selection = {}
	duel_pve = pve
	duel = inc.nouveau_duel(pve)
	vitesse = 1.0
	rafraichir()


## Toucher sur le plateau du joueur (case) ou sur la réserve (index).
func toucher_case(c: Vector2i) -> void:
	if duel != null or not inc.phase.begins_with("preparation"):
		return
	var occ := Cartes.occupation(inc.plateau, defs)
	if selection.has("plateau"):
		var i: int = selection["plateau"]
		if occ.get(c, -1) == i:
			selection = {}
		elif inc.deplacer(i, c):
			selection = {}
			message = ""
		elif occ.has(c):
			selection = {"plateau": occ[c]}
		else:
			message = "La carte ne rentre pas là."
	elif selection.has("reserve"):
		if inc.poser_depuis_reserve(selection["reserve"], c):
			selection = {}
			message = ""
		elif occ.has(c):
			selection = {"plateau": occ[c]}
		else:
			message = "La carte ne rentre pas là."
	elif occ.has(c):
		selection = {"plateau": occ[c]}
	rafraichir()


func toucher_reserve(r: int) -> void:
	if duel != null or not inc.phase.begins_with("preparation"):
		return
	if selection.has("plateau"):
		if inc.ranger(selection["plateau"]):
			message = ""
		else:
			message = "La réserve est pleine."
		selection = {}
	elif r < inc.reserve.size():
		selection = {"reserve": r}
	rafraichir()


# =============================================================================
class VuePlateau extends Control:
	var ecran
	var camp := 0

	func _init(e, k: int) -> void:
		ecran = e
		camp = k
		custom_minimum_size = Vector2(CASE * 3 + 4, CASE * 3 + 140)
		size = custom_minimum_size

	func _plateau() -> Array:
		if ecran.duel != null:
			return ecran.duel.camps[camp]["plateau"]
		return ecran.inc.plateau if camp == 0 else []

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var plateau := _plateau()
		var defs: Dictionary = ecran.defs
		# cases vides
		for y in 3:
			for x in 3:
				draw_rect(Rect2(Vector2(x, y) * CASE + Vector2(2, 2), Vector2.ONE * (CASE - 4)), Color(0.16, 0.15, 0.14))
		# cartes
		for i in plateau.size():
			var c: Dictionary = plateau[i]
			var d: Dictionary = defs[c["id"]]
			var col: Color = Cartes.COULEURS_TYPES.get(d["type"], Color.GRAY)
			var etat = null
			if ecran.duel != null:
				etat = ecran.duel.camps[camp]["cartes"][i]
				if etat["flash"] > 0.0:
					col = col.lightened(0.45)
			var cases: Array = Cartes.cases(d, c["ancre"])
			var mini := Vector2(99, 99)
			var maxi := Vector2(-1, -1)
			for k in cases:
				draw_rect(Rect2(Vector2(k) * CASE + Vector2(3, 3), Vector2.ONE * (CASE - 6)), col)
				mini = Vector2(minf(mini.x, k.x), minf(mini.y, k.y))
				maxi = Vector2(maxf(maxi.x, k.x), maxf(maxi.y, k.y))
			# relier les cases d'une même carte
			for a in cases:
				for b in cases:
					if a.x + 1 == b.x and a.y == b.y:
						draw_rect(Rect2(Vector2(a) * CASE + Vector2(CASE - 6, 3), Vector2(12, CASE - 6)), col)
					if a.y + 1 == b.y and a.x == b.x:
						draw_rect(Rect2(Vector2(a) * CASE + Vector2(3, CASE - 6), Vector2(CASE - 6, 12)), col)
			var coin := Vector2(cases[0]) * CASE
			var n_ligne := 0
			for k in cases:
				if k.y == cases[0].y:
					n_ligne += 1
			var larg := CASE * n_ligne - 12
			draw_string(police, coin + Vector2(6, 22), d["nom"], HORIZONTAL_ALIGNMENT_LEFT, larg, 14, Color.WHITE)
			draw_string(police, coin + Vector2(6, 40), "★".repeat(int(c["niveau"])), HORIZONTAL_ALIGNMENT_LEFT, larg, 13,
					Color(0.95, 0.8, 0.3))
			draw_multiline_string(police, coin + Vector2(6, 58), Cartes.resume(d, c["niveau"]), HORIZONTAL_ALIGNMENT_LEFT,
					larg, 11, -1, Color(0.92, 0.92, 0.85))
			# barre de recharge
			if etat != null and etat["recharge"] > 0.0:
				var f: float = etat["temps"] / etat["recharge"]
				var bas := Vector2(cases[0]) * CASE + Vector2(6, CASE - 16)
				draw_rect(Rect2(bas, Vector2(larg, 8)), Color(0, 0, 0, 0.5))
				draw_rect(Rect2(bas, Vector2(larg * f, 8)), Color(0.95, 0.85, 0.4))
			if camp == 0 and ecran.selection.get("plateau", -1) == i:
				for k in cases:
					draw_rect(Rect2(Vector2(k) * CASE + Vector2(2, 2), Vector2.ONE * (CASE - 4)), Color(1, 1, 1), false, 3.0)
		# réserve (joueur, hors combat)
		if camp == 0 and ecran.duel == null:
			var y0 := CASE * 3 + 14
			draw_string(police, Vector2(0, y0 + 14), "Réserve (%d / %d)" % [ecran.inc.reserve.size(), Incursion.RESERVE_MAX],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.7, 0.7, 0.65))
			for r in Incursion.RESERVE_MAX:
				var rect := Rect2(Vector2(r * 84, y0 + 24), Vector2(80, 90))
				draw_rect(rect, Color(0.16, 0.15, 0.14))
				if r < ecran.inc.reserve.size():
					var c: Dictionary = ecran.inc.reserve[r]
					var d: Dictionary = defs[c["id"]]
					draw_rect(rect.grow(-3), Cartes.COULEURS_TYPES.get(d["type"], Color.GRAY))
					draw_multiline_string(police, rect.position + Vector2(5, 18), d["nom"], HORIZONTAL_ALIGNMENT_LEFT, 72, 12,
							-1, Color.WHITE)
					draw_string(police, rect.position + Vector2(5, 84), "%s %s" % ["★".repeat(int(c["niveau"])), d["forme"]],
							HORIZONTAL_ALIGNMENT_LEFT, 72, 11, Color(0.95, 0.8, 0.3))
					if ecran.selection.get("reserve", -1) == r:
						draw_rect(rect, Color(1, 1, 1), false, 3.0)

	func _gui_input(event: InputEvent) -> void:
		if camp != 0 or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return
		var p: Vector2 = event.position
		if p.y < CASE * 3:
			ecran.toucher_case(Vector2i(floori(p.x / CASE), floori(p.y / CASE)))
		elif p.y > CASE * 3 + 38:
			ecran.toucher_reserve(floori(p.x / 84))
		accept_event()


# =============================================================================
class VueDuel extends Control:
	var ecran

	func _init(e) -> void:
		ecran = e
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var d: DuelCartes = ecran.duel
		if d == null:
			return
		var police := ThemeDB.fallback_font
		draw_string(police, Vector2(0, 30), "%.1f s%s" % [d.temps, "   — éboulement !" if d.temps >= DuelCartes.DEBUT_EBOULEMENT else ""],
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color.WHITE)
		for k in 2:
			var c: Dictionary = d.camps[k]
			var y := 60.0 + k * 90
			var nom := "Toi (Hommes-rats)" if k == 0 else ("Monstres (PvE)" if ecran.duel_pve else "Adversaire (JCJ)")
			draw_string(police, Vector2(0, y), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.85, 0.8))
			var f := clampf(c["pv"] / c["pv_max"], 0.0, 1.0)
			draw_rect(Rect2(0, y + 8, size.x, 22), Color(0.2, 0.05, 0.05))
			draw_rect(Rect2(0, y + 8, size.x * f, 22), Color(0.7, 0.15, 0.12))
			if c["bouclier"] > 0:
				draw_rect(Rect2(0, y + 8, minf(size.x, size.x * c["bouclier"] / c["pv_max"]), 8), Color(0.6, 0.75, 0.95))
			draw_string(police, Vector2(6, y + 26), "%d / %d PV   bouclier %d   poison %d" % [
				maxf(0, c["pv"]), c["pv_max"], c["bouclier"], c["poison"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		# journal
		var y2 := 250.0
		for i in range(d.evenements.size() - 1, maxi(-1, d.evenements.size() - 12), -1):
			var e: Dictionary = d.evenements[i]
			var col := Color(0.85, 0.6, 0.45) if e["camp"] == 0 else (Color(0.55, 0.7, 0.9) if e["camp"] == 1 else Color(0.9, 0.5, 0.3))
			draw_string(police, Vector2(0, y2), e["texte"], HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, col)
			y2 += 20
		if not d.fini:
			_btn(Rect2(0, 500, 150, 50), "x1", ecran.vitesse == 1.0)
			_btn(Rect2(160, 500, 150, 50), "x3", ecran.vitesse == 3.0)
			_btn(Rect2(320, 500, 150, 50), "Passer", false)

	func _btn(r: Rect2, t: String, actif: bool) -> void:
		draw_rect(r, Color(0.35, 0.3, 0.2) if actif else Color(0.22, 0.2, 0.18))
		draw_rect(r, Color(0.6, 0.55, 0.45), false, 2.0)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 33), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, Color.WHITE)

	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseButton and event.pressed) or ecran.duel == null or ecran.duel.fini:
			return
		var p: Vector2 = event.position
		if p.y >= 500 and p.y <= 550:
			if p.x < 150:
				ecran.vitesse = 1.0
			elif p.x < 310:
				ecran.vitesse = 3.0
			elif p.x < 470:
				ecran.duel.resoudre()
				ecran.inc.fin_combat(ecran.duel, ecran.duel_pve)
				ecran.rafraichir()
		queue_redraw()
