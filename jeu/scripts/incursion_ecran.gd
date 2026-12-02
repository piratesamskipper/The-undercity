extends Control
## Écran d'incursion (prototype JCJ) : plateau 3x3 + réserve, événements, combats en temps réel.
## Décor par zone, cartes illustrées, animations de combat (bonds, chiffres, secousses).

const CASE := 112.0
const POS_JOUEUR := Vector2(36, 118)
const POS_ADVERSE := Vector2(904, 118)
const FONDS := {1: "egouts", 2: "catacombes", 3: "underdark"}   # jeu/images/fonds/<nom>.jpg
const AMBIANCES := {
	1: {"fond": Color(0.07, 0.09, 0.06), "pierre": Color(0.2, 0.24, 0.16), "lueur": Color(0.35, 0.45, 0.15)},   # égouts
	2: {"fond": Color(0.1, 0.09, 0.08), "pierre": Color(0.3, 0.27, 0.22), "lueur": Color(0.6, 0.5, 0.3)},       # catacombes
	3: {"fond": Color(0.06, 0.04, 0.09), "pierre": Color(0.18, 0.13, 0.25), "lueur": Color(0.45, 0.25, 0.6)},   # Underdark
}

var defs := {}
var inc: Incursion
var duel: DuelCartes = null
var duel_pve := false
var vitesse := 1.0
var selection := {}             # {"plateau": i} ou {"reserve": i}
var message := ""

var decor: Decor
var entete: Label
var panneau: VBoxContainer
var vue_joueur: VuePlateau
var vue_adverse: VuePlateau
var vue_centre: VueDuel
var effets: CoucheEffets
var lus := 0                    # événements du duel déjà animés


func _ready() -> void:
	theme = Donnees.theme_tactile()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	defs = Donnees.defs_cartes()
	decor = Decor.new(self)
	decor.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(decor)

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
	entete.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	entete.add_theme_constant_override("shadow_offset_x", 2)
	entete.add_theme_constant_override("shadow_offset_y", 2)
	haut.add_child(entete)
	add_child(haut)

	vue_joueur = VuePlateau.new(self, 0)
	vue_joueur.position = POS_JOUEUR
	add_child(vue_joueur)
	vue_adverse = VuePlateau.new(self, 1)
	vue_adverse.position = POS_ADVERSE
	add_child(vue_adverse)
	vue_centre = VueDuel.new(self)
	vue_centre.position = Vector2(420, 70)
	vue_centre.size = Vector2(460, 640)
	add_child(vue_centre)

	panneau = VBoxContainer.new()
	panneau.position = Vector2(440, 70)
	panneau.size = Vector2(820, 640)
	panneau.add_theme_constant_override("separation", 10)
	add_child(panneau)

	effets = CoucheEffets.new()
	effets.set_anchors_preset(Control.PRESET_FULL_RECT)
	effets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(effets)

	nouvelle_incursion()


func nouvelle_incursion() -> void:
	inc = Incursion.new(defs, "HR")
	duel = null
	message = ""
	selection = {}
	rafraichir()


func _process(delta: float) -> void:
	vue_joueur.tick(delta)
	vue_adverse.tick(delta)
	effets.tick(delta)
	if duel != null and not duel.fini:
		duel.avancer(delta * vitesse)
		_animer_evenements()
		if duel.fini:
			inc.fin_combat(duel, duel_pve)
			Sons.jouer("victoire" if duel.vainqueur == 0 else "defaite", 0.0, 0.0)
			rafraichir()
		vue_centre.queue_redraw()


## Transforme les nouveaux événements du duel en chiffres flottants et secousses.
func _animer_evenements() -> void:
	while lus < duel.evenements.size():
		var e: Dictionary = duel.evenements[lus]
		lus += 1
		var t: String = e.get("type", "")
		var v := roundi(float(e.get("valeur", 0)))
		var k: int = e["camp"]
		match t:
			"degats":
				Sons.jouer("coup")
				_flotter(1 - k, "-%d" % v, Color(1, 0.35, 0.3), 30)
				_vue(1 - k).secouer(0.25)
			"tic_poison":
				_flotter(1 - k, "-%d" % v, Color(0.65, 0.85, 0.2), 20)
			"bouclier":
				Sons.jouer("bouclier", -4.0)
				_flotter(k, "+%d" % v, Color(0.55, 0.75, 1), 24)
			"soin":
				Sons.jouer("soin", -4.0)
				_flotter(k, "+%d" % v, Color(0.45, 0.95, 0.5), 24)
			"poison":
				Sons.jouer("poison", -4.0)
				_flotter(1 - k, "☠%d" % v, Color(0.65, 0.85, 0.2), 20)
			"eboulement":
				Sons.jouer("eboulement")
				for c in 2:
					_flotter(c, "-%d" % v, Color(1, 0.6, 0.25), 26)
					_vue(c).secouer(0.35)


func _vue(k: int) -> VuePlateau:
	return vue_joueur if k == 0 else vue_adverse


func _flotter(k: int, texte: String, couleur: Color, taille: int) -> void:
	var v := _vue(k)
	var p := v.position + Vector2(CASE * 1.5 + randf_range(-70, 70), CASE * 1.2 + randf_range(-40, 40))
	effets.ajouter(p, texte, couleur, taille)


func rafraichir() -> void:
	entete.text = "Étage %d / %d — %s   ·   Effectifs %d / %d%s   ·   Butin %d" % [
		inc.etage, Incursion.ETAGES, inc.nom_zone(), inc.effectifs, Incursion.EFFECTIFS_DEPART,
		" (mort subite !)" if inc.mort_subite() else "", inc.butin]
	var en_combat := duel != null
	vue_adverse.visible = en_combat
	vue_centre.visible = en_combat
	panneau.visible = not en_combat or duel.fini
	panneau.position = Vector2(440, 560) if en_combat and duel.fini else Vector2(440, 70)
	for n in panneau.get_children():
		n.queue_free()
	_remplir_panneau()
	decor.queue_redraw()
	vue_joueur.queue_redraw()
	vue_adverse.queue_redraw()
	vue_centre.queue_redraw()


func _titre(t: String, taille := 26) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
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
	b.pressed.connect(func(): Sons.jouer("clic", -6.0, 0.03))
	b.pressed.connect(action)
	panneau.add_child(b)
	return b


func _remplir_panneau() -> void:
	if duel != null:
		if duel.fini:
			var r := "Victoire !" if duel.vainqueur == 0 else ("Égalité" if duel.vainqueur == 2 else "Défaite")
			_titre(r, 30)
			_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_bouton("Continuer", func(): duel = null; rafraichir())
		return
	if message != "":
		_texte(message, Color(1, 0.6, 0.4))
	match inc.phase:
		"evenement":
			_titre("Étage %d — %s" % [inc.etage, inc.nom_zone()])
			_texte("Une rencontre dans l'obscurité. Choisis ce que tu en tires :")
			var rangee := HBoxContainer.new()
			rangee.add_theme_constant_override("separation", 14)
			for i in inc.options.size():
				var k := i
				var oc := OptionCarte.new(self, inc.options[i], func(): inc.choisir_option(k); message = ""; rafraichir())
				rangee.add_child(oc)
			panneau.add_child(rangee)
		"preparation_pve", "preparation_jcj":
			var pve: bool = inc.phase == "preparation_pve"
			_titre("Préparation — " + ("combat contre les monstres" if pve else "combat contre un autre joueur"))
			_texte("Touche une carte, puis une case du plateau pour la placer, ou la réserve pour la ranger. Les soutiens agissent sur les cartes adjacentes (côtés), ou en biais (diagonales).")
			if inc.dernier != "":
				_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			if selection.has("plateau") or selection.has("reserve"):
				var c: Dictionary = inc.plateau[selection["plateau"]] if selection.has("plateau") else inc.reserve[selection["reserve"]]
				var d: Dictionary = defs[c["id"]]
				var h := HBoxContainer.new()
				h.add_theme_constant_override("separation", 16)
				var grande := GrandeCarte.new(d, int(c["niveau"]))
				h.add_child(grande)
				var l := Label.new()
				l.text = "%s\n%s — niveau %d\n\n%s\n\nForme : %s" % [d["nom"], Cartes.NOMS_TYPES[d["type"]], c["niveau"],
					Cartes.resume(d, c["niveau"]), d["forme"]]
				l.add_theme_font_size_override("font_size", 18)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				h.add_child(l)
				panneau.add_child(h)
			var b := _bouton("⚔  Lancer le combat " + ("PvE" if pve else "JCJ"), func(): _lancer(pve), 70)
			b.add_theme_font_size_override("font_size", 24)
		"palier":
			_titre("Étage %d franchi" % inc.etage)
			_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_texte("Butin actuel : %d. Si tu es éliminé plus bas, tu n'en garderas que les 3/4." % inc.butin)
			_bouton("Descendre à l'étage %d (%s)" % [inc.etage + 1, Incursion.ZONES[inc.etage / 3]], func(): inc.continuer(); rafraichir(), 64)
			_bouton("Rentrer à l'abri (garder tout le butin)", func(): inc.rentrer_a_l_abri(); rafraichir(), 64)
		"fin":
			var titres := {"abri": "Retour à l'abri", "elimine": "Incursion perdue", "complete": "Incursion réussie !"}
			_titre(titres.get(inc.issue, "Fin"), 32)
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
	lus = 0
	vitesse = 1.0
	rafraichir()


## Toucher sur le plateau du joueur (case) ou sur la réserve (index).
func toucher_case(c: Vector2i) -> void:
	if duel != null or not inc.phase.begins_with("preparation"):
		return
	Sons.jouer("carte", -3.0)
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
	Sons.jouer("carte", -3.0)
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
## Décor de la zone : dégradé, pierres irrégulières, lueur, vignettage.
class Decor extends Control:
	## Décor de la zone : illustration animée (shader + masque, particules), sinon décor dessiné.
	## ANIMATIONS[zone] : masque d'animation, couleur de lueur, cascades (bouches d'où tombent
	## des gouttes, en pixels de l'image) et éclaboussures.
	const ANIMATIONS := {
		1: {"masque": "fonds/egouts_masque.png", "lueur": Color(0.7, 0.05, 0.05), "mode_lueur": 1, "force_lueur": 0.6,
			# [x, y, largeur, hauteur de chute jusqu'à la surface] (pixels de l'illustration)
			"cascades": [[330, 400, 150, 290], [1060, 440, 60, 180]],
			# [x, y, largeur, nombre, force] : la cascade de devant éclabousse beaucoup plus
			"eclaboussures": [[480, 688, 150, 90, 1.6], [1060, 625, 50, 25, 0.8]],
			"couleur_eau": Color(0.65, 0.95, 0.3, 0.8), "gouttes_voute": true},
		2: {"masque": "fonds/catacombes_masque.png", "lueur": Color(1.0, 0.55, 0.15), "mode_lueur": 2, "force_lueur": 0.35,
			"braises": [[429, 268], [718, 458]]},
		3: {"masque": "fonds/underdark_masque.png", "lueur": Color(0.75, 0.3, 1.0), "mode_lueur": 0, "force_lueur": 0.45,
			"force_eau": 0.0, "spores": true},
	}
	var ecran
	var zone_affichee := -1
	var image: TextureRect
	var voile: Voile
	var particules: Array = []

	func _init(e) -> void:
		ecran = e
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		image = TextureRect.new()
		image.set_anchors_preset(Control.PRESET_FULL_RECT)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(image)
		voile = Voile.new()
		voile.set_anchors_preset(Control.PRESET_FULL_RECT)
		voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(voile)

	func _process(_d: float) -> void:
		var zone: int = ecran.inc.zone() if ecran.inc != null else 1
		if zone != zone_affichee and size.x > 0:
			zone_affichee = zone
			_installer(zone)

	## Coordonnées d'un point de l'illustration -> écran (image cadrée pour couvrir l'écran).
	func _vers_ecran(tex: Texture2D, p: Vector2) -> Vector2:
		var s := maxf(size.x / tex.get_width(), size.y / tex.get_height())
		var decal := (size - Vector2(tex.get_width(), tex.get_height()) * s) / 2.0
		return decal + p * s

	func _installer(zone: int) -> void:
		for p in particules:
			p.queue_free()
		particules.clear()
		var fond: Texture2D = Donnees.texture("fonds/%s.jpg" % FONDS[zone])
		image.texture = fond
		image.material = null
		voile.illustre = fond != null
		voile.zone = zone
		voile.queue_redraw()
		queue_redraw()
		if fond == null or not ANIMATIONS.has(zone):
			return
		var anim: Dictionary = ANIMATIONS[zone]
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/fond_anime.gdshader")
		mat.set_shader_parameter("masque", Donnees.texture(anim["masque"]))
		var bruit := NoiseTexture2D.new()
		bruit.seamless = true
		bruit.width = 512
		bruit.height = 512
		bruit.noise = FastNoiseLite.new()
		bruit.noise.frequency = 0.008   # motifs larges, moins de répétition
		mat.set_shader_parameter("bruit", bruit)
		mat.set_shader_parameter("couleur_lueur", anim["lueur"])
		mat.set_shader_parameter("mode_lueur", anim.get("mode_lueur", 0))
		mat.set_shader_parameter("force_lueur", anim.get("force_lueur", 0.6))
		mat.set_shader_parameter("force_eau", anim.get("force_eau", 1.0))
		image.material = mat
		var s := maxf(size.x / fond.get_width(), size.y / fond.get_height())
		# gouttes qui tombent des bouches des tuyaux
		for c in anim.get("cascades", []):
			var p := CPUParticles2D.new()
			p.position = _vers_ecran(fond, Vector2(c[0], c[1]))
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(c[2] * s / 2.0, 4)
			p.amount = 40
			p.gravity = Vector2(0, 347)
			# les gouttes disparaissent en touchant la surface de l'eau
			var chute: float = (c[3] if c.size() > 3 else 250) * s
			p.lifetime = sqrt(2.0 * chute / 347.0) * 0.95
			p.initial_velocity_min = 7
			p.initial_velocity_max = 40
			p.direction = Vector2(0.3, 1)
			p.spread = 15
			p.scale_amount_min = 2.0
			p.scale_amount_max = 4.0
			p.color = anim["couleur_eau"]
			add_child(p)
			move_child(p, voile.get_index())
			particules.append(p)
		# éclaboussures au pied des cascades
		for e in anim.get("eclaboussures", []):
			var force: float = e[4] if e.size() > 4 else 1.0
			var p := CPUParticles2D.new()
			p.position = _vers_ecran(fond, Vector2(e[0], e[1]))
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(e[2] * s / 2.0, 4)
			p.amount = int(e[3]) if e.size() > 3 else 30
			p.lifetime = 0.7
			p.gravity = Vector2(0, 420)
			p.direction = Vector2(0, -1)
			p.spread = 55
			p.initial_velocity_min = 50 * force
			p.initial_velocity_max = 140 * force
			p.scale_amount_min = 1.5
			p.scale_amount_max = 2.0 + 1.5 * force
			p.color = anim["couleur_eau"].lightened(0.2)
			add_child(p)
			move_child(p, voile.get_index())
			particules.append(p)
			if force > 1.0:
				# écume : une brume claire et lente au pied de la cascade
				var b := CPUParticles2D.new()
				b.position = p.position
				b.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
				b.emission_rect_extents = Vector2(e[2] * s / 2.0, 6)
				b.amount = 40
				b.lifetime = 1.2
				b.gravity = Vector2(0, -10)
				b.direction = Vector2(0, -1)
				b.spread = 70
				b.initial_velocity_min = 10
				b.initial_velocity_max = 35
				b.scale_amount_min = 4.0
				b.scale_amount_max = 8.0
				var d := Gradient.new()
				d.set_color(0, Color(0.85, 1, 0.7, 0.35))
				d.set_color(1, Color(0.85, 1, 0.7, 0))
				b.color_ramp = d
				add_child(b)
				move_child(b, voile.get_index())
				particules.append(b)
		# braises qui s'élèvent des torches
		for t in anim.get("braises", []):
			var p := CPUParticles2D.new()
			p.position = _vers_ecran(fond, Vector2(t[0], t[1]))
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(10 * s, 6 * s)
			p.amount = 16
			p.lifetime = 1.6
			p.gravity = Vector2(0, -40)
			p.direction = Vector2(0, -1)
			p.spread = 25
			p.initial_velocity_min = 15
			p.initial_velocity_max = 45
			p.scale_amount_min = 1.5
			p.scale_amount_max = 3.0
			var degrade := Gradient.new()
			degrade.set_color(0, Color(1, 0.8, 0.3, 1))
			degrade.set_color(1, Color(1, 0.3, 0.05, 0))
			p.color_ramp = degrade
			add_child(p)
			move_child(p, voile.get_index())
			particules.append(p)
		# spores lumineuses qui flottent (Underdark)
		if anim.get("spores", false):
			var p := CPUParticles2D.new()
			p.position = Vector2(size.x / 2.0, size.y * 0.75)
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(size.x / 2.0, size.y * 0.25)
			p.amount = 40
			p.lifetime = 6.0
			p.gravity = Vector2(0, -6)
			p.direction = Vector2(0, -1)
			p.spread = 60
			p.initial_velocity_min = 4
			p.initial_velocity_max = 16
			p.scale_amount_min = 1.5
			p.scale_amount_max = 3.5
			var degrade := Gradient.new()
			degrade.set_color(0, Color(0.85, 0.55, 1, 0))
			degrade.add_point(0.3, Color(0.85, 0.6, 1, 0.9))
			degrade.set_color(1, Color(0.7, 0.4, 1, 0))
			p.color_ramp = degrade
			p.preprocess = 6.0
			add_child(p)
			move_child(p, voile.get_index())
			particules.append(p)
		if not anim.get("gouttes_voute", false):
			return
		# gouttes isolées qui tombent de la voûte
		var g := CPUParticles2D.new()
		g.position = Vector2(size.x / 2.0, 0)
		g.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		g.emission_rect_extents = Vector2(size.x / 2.0, 2)
		g.amount = 6
		g.lifetime = 2.2
		g.gravity = Vector2(0, 300)
		g.scale_amount_min = 1.5
		g.scale_amount_max = 2.5
		g.color = Color(0.7, 0.85, 0.6, 0.6)
		add_child(g)
		move_child(g, voile.get_index())
		particules.append(g)

	func _draw() -> void:
		if image != null and image.texture != null:
			return
		var zone: int = ecran.inc.zone() if ecran.inc != null else 1
		var amb: Dictionary = AMBIANCES[zone]
		var t := size
		# dégradé vertical
		for i in 24:
			var f := float(i) / 23.0
			draw_rect(Rect2(0, t.y * i / 24.0, t.x, t.y / 24.0 + 1), amb["fond"].lerp(Color.BLACK, f * 0.6))
		# pierres (motif stable)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + zone
		var y := 0.0
		var rangee := 0
		while y < t.y:
			var h := rng.randf_range(34, 52)
			var x := -rng.randf_range(0, 60) if rangee % 2 == 0 else -rng.randf_range(30, 90)
			while x < t.x:
				var w := rng.randf_range(70, 130)
				var col: Color = amb["pierre"].darkened(rng.randf_range(0.0, 0.45))
				col.a = 0.35
				draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), col)
				x += w
			y += h
			rangee += 1
		for i in 10:
			var c: Color = amb["lueur"]
			c.a = 0.035
			draw_circle(POS_JOUEUR + Vector2(CASE * 1.5, CASE * 1.5), 330 - i * 28, c)


## Voile par-dessus le décor : assombrit l'illustration et fonce les bords, pour lire le jeu.
class Voile extends Control:
	var illustre := false
	var zone := 1

	func _draw() -> void:
		var t := size
		if illustre:
			draw_rect(Rect2(Vector2.ZERO, t), Color(0, 0, 0, 0.42))
		for i in 14:
			var a := 0.05
			draw_rect(Rect2(Vector2.ZERO, Vector2(t.x, i * 7)), Color(0, 0, 0, a))
			draw_rect(Rect2(Vector2(0, t.y - i * 7), Vector2(t.x, i * 7)), Color(0, 0, 0, a))
			draw_rect(Rect2(Vector2.ZERO, Vector2(i * 9, t.y)), Color(0, 0, 0, a))
			draw_rect(Rect2(Vector2(t.x - i * 9, 0), Vector2(i * 9, t.y)), Color(0, 0, 0, a))


# =============================================================================
class VuePlateau extends Control:
	var ecran
	var camp := 0
	var secousse := 0.0

	func _init(e, k: int) -> void:
		ecran = e
		camp = k
		custom_minimum_size = Vector2(CASE * 3 + 4, CASE * 3 + 180)
		size = custom_minimum_size

	func secouer(d: float) -> void:
		secousse = maxf(secousse, d)

	func tick(delta: float) -> void:
		if secousse > 0.0:
			secousse = maxf(0.0, secousse - delta)
		if ecran.duel != null or secousse > 0.0:
			queue_redraw()

	func _plateau() -> Array:
		if ecran.duel != null:
			return ecran.duel.camps[camp]["plateau"]
		return ecran.inc.plateau if camp == 0 else []

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var plateau := _plateau()
		var defs: Dictionary = ecran.defs
		var o := Vector2.ZERO
		if secousse > 0.0:
			o = Vector2(randf_range(-6, 6), randf_range(-4, 4)) * (secousse / 0.35)
		# cadre en bois de récupération
		draw_rect(Rect2(o, Vector2(CASE * 3, CASE * 3)), Color(0.05, 0.04, 0.03, 0.85))
		CadreBois.dessiner(self, Rect2(o, Vector2(CASE * 3, CASE * 3)), 11 + camp * 7)
		for y in 3:
			for x in 3:
				var r := Rect2(o + Vector2(x, y) * CASE + Vector2(2, 2), Vector2.ONE * (CASE - 4))
				draw_rect(r, Color(0.12, 0.11, 0.1, 0.85))
				draw_rect(r, Color(0.3, 0.27, 0.22, 0.6), false, 1.0)
		# cartes
		var sens := 1.0 if camp == 0 else -1.0
		for i in plateau.size():
			var c: Dictionary = plateau[i]
			var d: Dictionary = defs[c["id"]]
			var prog := -1.0
			var flash := 0.0
			if ecran.duel != null:
				var etat: Dictionary = ecran.duel.camps[camp]["cartes"][i]
				prog = etat["temps"] / etat["recharge"] if etat["recharge"] > 0.0 else 0.0
				flash = etat["flash"]
			var bond := Vector2(sens * 14.0 * (flash / 0.3), 0)   # la carte bondit vers l'adversaire
			var cellules := []
			for k in Cartes.cases(d, c["ancre"]):
				cellules.append(Rect2(o + bond + Vector2(k) * CASE + Vector2(2, 2), Vector2.ONE * (CASE - 4)))
			var sel: bool = camp == 0 and ecran.selection.get("plateau", -1) == i
			RenduCarte.dessiner(self, cellules, d, int(c["niveau"]), prog, flash, sel)
		# réserve (joueur, hors combat)
		if camp == 0 and ecran.duel == null:
			var y0 := CASE * 3 + 46
			draw_string(police, Vector2(0, y0 + 2), "Réserve (%d / %d)" % [ecran.inc.reserve.size(), Incursion.RESERVE_MAX],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.8, 0.75, 0.65))
			CadreBois.dessiner(self, Rect2(Vector2(0, y0 + 24), Vector2(86 * Incursion.RESERVE_MAX - 4, 96)), 31, 12.0)
			for r in Incursion.RESERVE_MAX:
				var rect := Rect2(Vector2(r * 86, y0 + 24), Vector2(82, 96))
				draw_rect(rect, Color(0.12, 0.11, 0.1, 0.85))
				draw_rect(rect, Color(0.3, 0.27, 0.22, 0.6), false, 1.0)
				if r < ecran.inc.reserve.size():
					var c: Dictionary = ecran.inc.reserve[r]
					RenduCarte.dessiner(self, [rect.grow(-2)], defs[c["id"]], int(c["niveau"]), -1.0, 0.0,
							ecran.selection.get("reserve", -1) == r)

	func _gui_input(event: InputEvent) -> void:
		if camp != 0 or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return
		var p: Vector2 = event.position
		if p.y < CASE * 3:
			ecran.toucher_case(Vector2i(floori(p.x / CASE), floori(p.y / CASE)))
		elif p.y > CASE * 3 + 70:
			ecran.toucher_reserve(floori(p.x / 86))
		accept_event()


# =============================================================================
## Centre de l'écran pendant un combat : portraits, PV, bouclier, poison, temps, vitesse.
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
		var eboul := d.temps >= DuelCartes.DEBUT_EBOULEMENT
		var col_t := Color(1, 0.45, 0.3) if eboul else Color(0.95, 0.9, 0.8)
		draw_string(police, Vector2(0, 36), "%.1f" % d.temps, HORIZONTAL_ALIGNMENT_CENTER, size.x, 34, col_t)
		if eboul:
			draw_string(police, Vector2(0, 60), "ÉBOULEMENT", HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, col_t)
		for k in 2:
			var c: Dictionary = d.camps[k]
			var y := 90.0 + k * 130
			var portrait: Texture2D = Donnees.texture(Donnees.unite(Donnees.seigneur_de("HR" if k == 0 else "G")).get("image", "")) \
				if Donnees.unite(Donnees.seigneur_de("HR" if k == 0 else "G")) != null else null
			var cadre := Rect2(0, y, 84, 84)
			draw_rect(cadre, Color(0, 0, 0, 0.6))
			if portrait != null:
				var cote: float = portrait.get_width()
				draw_texture_rect_region(portrait, cadre, Rect2(0, 0, cote, minf(cote, portrait.get_height())))
			draw_rect(cadre, Color(0.85, 0.6, 0.45) if k == 0 else Color(0.55, 0.7, 0.95), false, 2.0)
			var nom := "Toi" if k == 0 else ("Monstres" if ecran.duel_pve else "Adversaire")
			draw_string(police, Vector2(96, y + 18), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.9, 0.8))
			var barre := Rect2(96, y + 28, size.x - 96, 26)
			var f := clampf(c["pv"] / c["pv_max"], 0.0, 1.0)
			draw_rect(barre, Color(0.15, 0.03, 0.03))
			draw_rect(Rect2(barre.position, Vector2(barre.size.x * f, barre.size.y)), Color(0.75, 0.16, 0.12).lerp(Color(0.35, 0.65, 0.2), f * 0.0))
			if c["bouclier"] > 0:
				draw_rect(Rect2(barre.position, Vector2(minf(barre.size.x, barre.size.x * c["bouclier"] / c["pv_max"]), 8)),
						Color(0.6, 0.78, 1))
			draw_rect(barre, Color(0, 0, 0, 0.8), false, 2.0)
			draw_string(police, barre.position + Vector2(8, 19), "%d / %d" % [maxf(0, c["pv"]), c["pv_max"]],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
			var x := 104.0
			if c["bouclier"] > 0:
				RenduCarte.icone(self, Vector2(x, y + 72), "bouclier", 11)
				draw_string(police, Vector2(x + 15, y + 78), str(roundi(c["bouclier"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
				x += 70
			if c["poison"] > 0:
				RenduCarte.icone(self, Vector2(x, y + 72), "poison", 11)
				draw_string(police, Vector2(x + 15, y + 78), str(roundi(c["poison"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		# journal (court)
		var y2 := 370.0
		for i in range(d.evenements.size() - 1, maxi(-1, d.evenements.size() - 7), -1):
			var e: Dictionary = d.evenements[i]
			if e["texte"] == "":
				continue
			var col := Color(0.9, 0.65, 0.5) if e["camp"] == 0 else (Color(0.6, 0.75, 0.95) if e["camp"] == 1 else Color(1, 0.55, 0.3))
			col.a = 1.0 - (d.evenements.size() - 1 - i) * 0.12
			draw_string(police, Vector2(0, y2), e["texte"], HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, col)
			y2 += 19
		if not d.fini:
			_btn(Rect2(0, 510, 145, 50), "x1", ecran.vitesse == 1.0)
			_btn(Rect2(157, 510, 145, 50), "x3", ecran.vitesse == 3.0)
			_btn(Rect2(314, 510, 145, 50), "Passer", false)

	func _btn(r: Rect2, t: String, actif: bool) -> void:
		draw_rect(r, Color(0.4, 0.32, 0.18, 0.9) if actif else Color(0.15, 0.13, 0.11, 0.9))
		draw_rect(r, Color(0.65, 0.55, 0.4), false, 2.0)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 33), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, Color.WHITE)

	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseButton and event.pressed) or ecran.duel == null or ecran.duel.fini:
			return
		var p: Vector2 = event.position
		if p.y >= 510 and p.y <= 560:
			if p.x < 150:
				ecran.vitesse = 1.0
			elif p.x < 308:
				ecran.vitesse = 3.0
			else:
				ecran.duel.resoudre()
				ecran.lus = ecran.duel.evenements.size()
				ecran.inc.fin_combat(ecran.duel, ecran.duel_pve)
				ecran.rafraichir()
		queue_redraw()


# =============================================================================
## Chiffres qui s'envolent (dégâts, soins, bouclier, poison).
class CoucheEffets extends Control:
	const DUREE := 0.9
	var items: Array = []

	func ajouter(p: Vector2, texte: String, couleur: Color, taille: int) -> void:
		items.append({"p": p, "t": 0.0, "texte": texte, "c": couleur, "taille": taille})

	func tick(delta: float) -> void:
		if items.is_empty():
			return
		for it in items:
			it["t"] += delta
		items = items.filter(func(it): return it["t"] < DUREE)
		queue_redraw()

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		for it in items:
			var f: float = it["t"] / DUREE
			var c: Color = it["c"]
			c.a = 1.0 - f * f
			var p: Vector2 = it["p"] - Vector2(0, 50 * f)
			var taille: int = it["taille"] + int(8 * (1.0 - f))
			draw_string(police, p + Vector2(2, 2), it["texte"], HORIZONTAL_ALIGNMENT_CENTER, 120, taille, Color(0, 0, 0, c.a * 0.8))
			draw_string(police, p, it["texte"], HORIZONTAL_ALIGNMENT_CENTER, 120, taille, c)


# =============================================================================
## Un choix d'événement présenté comme une carte illustrée.
class OptionCarte extends Control:
	var ecran
	var option: Dictionary
	var action: Callable

	func _init(e, o: Dictionary, a: Callable) -> void:
		ecran = e
		option = o
		action = a
		custom_minimum_size = Vector2(190, 300)

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.1, 0.09, 0.08, 0.92))
		draw_rect(r, Color(0.6, 0.5, 0.35), false, 2.0)
		var zone := Rect2(Vector2(8, 8), Vector2(size.x - 16, 170))
		var titre := ""
		var detail := ""
		match option["type"]:
			"carte":
				var d: Dictionary = ecran.defs[option["id"]]
				RenduCarte.dessiner(self, [zone], d, 1)
				titre = "Recruter"
				detail = "%s\n%s" % [Cartes.NOMS_TYPES.get(d["type"], ""), Cartes.resume(d, 1)]
			"amelioration":
				var c: Dictionary = ecran.inc.plateau[option["index"]]
				var d: Dictionary = ecran.defs[c["id"]]
				RenduCarte.dessiner(self, [zone], d, int(c["niveau"]) + 1)
				titre = "Améliorer"
				detail = "%s\nniveau %d → %d" % [d["nom"], c["niveau"], c["niveau"] + 1]
			"effectif":
				draw_rect(zone, Color(0.2, 0.12, 0.1))
				for i in 5:
					draw_circle(zone.get_center() + Vector2(-48 + i * 24, 10 + (i % 2) * 14), 14, Color(0.55, 0.35, 0.28))
					draw_circle(zone.get_center() + Vector2(-48 + i * 24, -8 + (i % 2) * 14), 9, Color(0.65, 0.45, 0.35))
				titre = "Survivants"
				detail = "+1 effectif"
			"butin":
				draw_rect(zone, Color(0.18, 0.14, 0.08))
				for i in 7:
					draw_circle(zone.get_center() + Vector2(-36 + (i % 4) * 24, 20 - (i / 4) * 18), 13, Color(0.85, 0.68, 0.25))
					draw_arc(zone.get_center() + Vector2(-36 + (i % 4) * 24, 20 - (i / 4) * 18), 13, 0, TAU, 16, Color(0.5, 0.38, 0.1), 2)
				titre = "Fouiller"
				detail = "+%d butin" % option.get("n", 0)
		draw_string(police, Vector2(0, 204), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(0.95, 0.82, 0.45))
		draw_multiline_string(police, Vector2(10, 230), detail, HORIZONTAL_ALIGNMENT_CENTER, size.x - 20, 14, -1,
				Color(0.85, 0.85, 0.8))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Sons.jouer("clic", -6.0, 0.03)
			action.call()
			accept_event()



# =============================================================================
## Grande version d'une carte (carte sélectionnée pendant la préparation).
class GrandeCarte extends Control:
	var def: Dictionary
	var niveau := 1

	func _init(d: Dictionary, n: int) -> void:
		def = d
		niveau = n
		custom_minimum_size = Vector2(200, 250)

	func _draw() -> void:
		RenduCarte.dessiner(self, [Rect2(Vector2.ZERO, size)], def, niveau)
