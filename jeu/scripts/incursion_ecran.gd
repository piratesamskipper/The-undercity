extends Control
## Écran d'incursion (prototype JCJ). Les deux plateaux se font face, symétriques autour du
## centre de l'écran et aussi grands que possible. À droite : le plateau adverse en combat ;
## sinon les événements, la préparation, ou la réserve (grille 3x3) dépliée par son onglet.
## Portrait au coin haut extérieur de chaque plateau, barre de vie verte le long du bord haut.

const HAUT := 58.0       # barre du haut
const RANGEE := 78.0     # rangée des portraits et barres de vie
const CADRE := 24.0      # épaisseur du cadre en bois
const MARGE := 10.0
const ECART := 36.0      # écart entre les deux cadres, au centre
const FONDS := {0: "abri", 1: "egouts", 2: "catacombes", 3: "underdark"}   # jeu/images/fonds/<nom>.jpg ; 0 : retour à l'abri
const AMBIANCES := {
	1: {"fond": Color(0.07, 0.09, 0.06), "pierre": Color(0.2, 0.24, 0.16), "lueur": Color(0.35, 0.45, 0.15)},
	2: {"fond": Color(0.1, 0.09, 0.08), "pierre": Color(0.3, 0.27, 0.22), "lueur": Color(0.6, 0.5, 0.3)},
	3: {"fond": Color(0.06, 0.04, 0.09), "pierre": Color(0.18, 0.13, 0.25), "lueur": Color(0.45, 0.25, 0.6)},
}

var defs := {}
var inc: Incursion
var duel: DuelCartes = null
var duel_pve := false
var vitesse := 1.0
var selection := {}             # carte dont le détail est ouvert : {"grille", "i", "role"} (surlignée)
var message := ""
var reserve_ouverte := false
var lus := 0

var decor: Decor
var info: Label
var chrono: Label
var actions: HBoxContainer
var vue_joueur: VuePlateau
var vue_adverse: VuePlateau
var vue_reserve: VuePlateau
var zone_droite := Rect2()
var panneau: VBoxContainer
var onglet: Button
var banniere: PanelContainer
var effets: CoucheEffets
var arret := 0.0                # « hit-stop » : le combat se fige une fraction de seconde à l'impact
# glisser-déposer : un appui long (ou un glissé) prend la carte, qui flotte sous le doigt jusqu'au lâcher
const DELAI_PRISE := 0.2
const SEUIL_GLISSE := 14.0
var appui := {}                 # {role, c, p0, t} : doigt posé, pas encore de carte prise
var prise := {}                 # {grille, i, saisie} : carte tenue
var flottante: NoeudCarte = null
var couche_prise: CouchePrise
# choix (portes, monstres, récompenses de niveau) : un premier toucher désigne, un second confirme
var vise_choix := -1
var vise_neuf := false
var bouton_combat: Button
var bulle: PanelContainer          # détail d'une carte touchée (à tout moment)
var bulle_temps := 0.0
var voile_detail: ColorRect       # fond grisé derrière le détail d'une carte

# --- Combat B (prototype) : file d'initiative entre les plateaux --------------------------------
const ECART_B := 200.0           # écart entre les plateaux quand la file est affichée
const PAUSE_ACTION := 0.85       # secondes entre deux actions (à x1)
var file_action: FileAction
var bouton_manche: Button
var etat_b := ""                 # placement, resolution
var file_sel := -1               # carte du joueur choisie dans la file pour changer sa valeur
var attente_b := 0.0
var montee := 0.0                # la file monte doucement d'une rangée après chaque action
var en_scene := Vector2i(-1, -1) # carte qui agit en ce moment (affichée en haut de la file)
var entracte := 0.0              # combat B, entre les manches : la file bondit au premier plan (0 → 1)
var vol := {}                    # plaque qui vole de la roue vers la carte qui va agir
var vols_retour: Array = []      # fin de manche : les plaques quittent les cartes et rentrent dans la roue
const DUREE_VOL := 0.5
var couche_vol: CoucheVol
var couche_recrue: CoucheRecrue
## Carte qu'on vient de recruter ou de fusionner, en vol vers sa place : {id, n, fusion, depart, t, grille, i, ...}.
var recrue := {}
var voile_gris: ColorRect        # entracte : tout l'écran passe en gris, sauf ce qui est posé au-dessus
var file_base := Rect2()         # place de la file et du bouton de manche hors entracte
var manche_base := Rect2()
const Z_VOILE := 5               # le voile gris
const Z_LEVE := 10               # au-dessus du voile : file, bouton de manche, cartes du joueur
const SHADER_GRIS := """
shader_type canvas_item;
uniform sampler2D ecran_tex : hint_screen_texture, filter_linear;   // sans mipmap : en Compatibilité sur mobile, les mipmaps de l'écran peuvent être vides (noir)
uniform float force = 0.0;
void fragment() {
	vec3 c = texture(ecran_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(c, vec3(g) * 0.42, force), 1.0);
}
"""
var bouton_ordre: Button
var ordre_arme := false
var legendaires_reduites := {}   # id -> true : encart d'invocation réduit à une ligne
var legendaires_masquees := {}   # id -> true : motif ignoré (pas d'encart, pas de cases qui brillent)
var grimoire_ouvert := false     # le grimoire des légendaires remplace le texte de préparation          # l'ordre de faction attend qu'on touche une carte (le combat est en pause)


func _ready() -> void:
	theme = Donnees.theme_tactile()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	defs = Donnees.defs_cartes()
	decor = Decor.new(self)
	decor.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(decor)

	vue_joueur = VuePlateau.new(self, "joueur")
	vue_adverse = VuePlateau.new(self, "adverse")
	vue_reserve = VuePlateau.new(self, "reserve")
	for v in [vue_joueur, vue_adverse, vue_reserve]:
		add_child(v)
	panneau = VBoxContainer.new()
	panneau.add_theme_constant_override("separation", 10)
	add_child(panneau)

	# barre du haut
	var haut := HBoxContainer.new()
	haut.position = Vector2(8, 6)
	haut.add_theme_constant_override("separation", 14)
	var retour := Button.new()
	retour.text = "← Menu"
	retour.custom_minimum_size = Vector2(110, 46)
	retour.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu.tscn"))
	haut.add_child(retour)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 20)
	info.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	haut.add_child(info)
	add_child(haut)
	chrono = Label.new()
	chrono.add_theme_font_size_override("font_size", 30)
	Donnees.en_titre(chrono)
	chrono.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(chrono)
	actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	add_child(actions)

	onglet = Button.new()
	onglet.custom_minimum_size = Vector2(0, 46)
	onglet.pressed.connect(func(): reserve_ouverte = not reserve_ouverte; selection = {}; rafraichir())
	add_child(onglet)

	banniere = PanelContainer.new()
	banniere.add_theme_stylebox_override("panel", Donnees.style_panneau(18))
	add_child(banniere)

	effets = CoucheEffets.new()
	effets.set_anchors_preset(Control.PRESET_FULL_RECT)
	effets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(effets)
	bouton_combat = Button.new()
	bouton_combat.add_theme_font_size_override("font_size", 30)
	bouton_combat.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	bouton_combat.theme_type_variation = "BoutonAction"
	bouton_combat.pressed.connect(func(): Sons.jouer("clic", -6.0, 0.03); _lancer(inc.phase == "preparation_pve"))
	add_child(bouton_combat)
	voile_detail = ColorRect.new()
	voile_detail.color = Color(0.02, 0.02, 0.02, 0.68)
	voile_detail.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile_detail.visible = false
	voile_detail.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton or ev is InputEventScreenTouch) and ev.pressed:
			bulle.visible = false
			voile_detail.visible = false
			if duel == null:
				selection = {}
				rafraichir())
	add_child(voile_detail)
	bulle = PanelContainer.new()
	bulle.add_theme_stylebox_override("panel", Donnees.style_panneau(10))
	bulle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bulle.visible = false
	add_child(bulle)
	file_action = FileAction.new()
	file_action.ecran = self
	file_action.visible = false
	add_child(file_action)
	bouton_manche = Button.new()
	bouton_manche.add_theme_font_size_override("font_size", 20)
	bouton_manche.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	bouton_manche.theme_type_variation = "BoutonAction"
	bouton_manche.pressed.connect(_lancer_manche)
	bouton_manche.visible = false
	add_child(bouton_manche)
	bouton_ordre = Button.new()
	bouton_ordre.add_theme_font_size_override("font_size", 18)
	bouton_ordre.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	bouton_ordre.add_theme_color_override("font_disabled_color", Color(0.6, 0.55, 0.5))
	bouton_ordre.pressed.connect(_armer_ordre)
	bouton_ordre.visible = false
	add_child(bouton_ordre)
	couche_prise = CouchePrise.new()
	couche_prise.ecran = self
	couche_prise.set_anchors_preset(Control.PRESET_FULL_RECT)
	couche_prise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(couche_prise)
	# entracte : voile gris ; la file, le bouton de manche et les cartes du joueur passent au-dessus
	voile_gris = ColorRect.new()
	voile_gris.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile_gris.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER_GRIS
	voile_gris.material = mat
	voile_gris.z_index = Z_VOILE
	voile_gris.visible = false
	add_child(voile_gris)
	file_action.z_index = Z_LEVE
	couche_vol = CoucheVol.new()
	couche_vol.ecran = self
	couche_vol.set_anchors_preset(Control.PRESET_FULL_RECT)
	couche_vol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	couche_vol.z_index = Z_LEVE + 5
	add_child(couche_vol)
	couche_recrue = CoucheRecrue.new()
	couche_recrue.ecran = self
	couche_recrue.set_anchors_preset(Control.PRESET_FULL_RECT)
	couche_recrue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	couche_recrue.z_index = Z_LEVE + 20
	add_child(couche_recrue)
	bouton_manche.z_index = Z_LEVE
	bulle.z_index = Z_LEVE + 10
	couche_prise.z_index = Z_LEVE + 10

	get_viewport().size_changed.connect(_disposer)
	nouvelle_incursion()


func nouvelle_incursion() -> void:
	inc = Incursion.new(defs, "HR")
	duel = null
	legendaires_reduites.clear()
	legendaires_masquees.clear()
	message = ""
	selection = {}
	reserve_ouverte = false
	rafraichir()


## Place les plateaux : symétriques autour du centre, aussi grands que l'écran le permet.
func _disposer() -> void:
	var t := get_viewport_rect().size
	# taille d'une case : la plus grande qui laisse tenir les deux plateaux de 4x3
	var c_t := floorf(minf((t.y - HAUT - RANGEE - 2 * CADRE - MARGE) / Cartes.RANGEES,
		(t.x / 2.0 - _ecart() / 2.0 - 2 * CADRE - MARGE) / Cartes.COLONNES))
	var b := c_t * Cartes.COLONNES
	var h := c_t * Cartes.RANGEES
	var haut_plateau := HAUT + RANGEE + CADRE
	var x_gauche := t.x / 2.0 - _ecart() / 2.0 - CADRE - b
	var x_droite := t.x / 2.0 + _ecart() / 2.0 + CADRE
	for v in [vue_joueur, vue_adverse, vue_reserve]:
		v.custom_minimum_size = Vector2(b, h)
		v.size = Vector2(b, h)
	vue_joueur.position = Vector2(x_gauche, haut_plateau)
	vue_adverse.position = Vector2(x_droite, haut_plateau)
	vue_reserve.position = Vector2(x_droite, haut_plateau)
	zone_droite = Rect2(Vector2(x_droite - CADRE, haut_plateau - CADRE), Vector2(b + 2 * CADRE, h + 2 * CADRE))
	panneau.position = zone_droite.position + Vector2(8, 4)
	panneau.size = zone_droite.size - Vector2(16, 8)
	onglet.position = Vector2(x_droite + b + CADRE - 260, HAUT + 18)
	onglet.size = Vector2(260, 46)
	chrono.position = Vector2(t.x / 2.0 - 130, HAUT - 2)   # entre les deux noms, au-dessus des barres de vie
	chrono.size = Vector2(260, 44)
	actions.position = Vector2(t.x - 8 - actions.get_combined_minimum_size().x, 6)
	bouton_combat.size = Vector2(minf(zone_droite.size.x - 60, 460), 96)
	bouton_combat.pivot_offset = bouton_combat.size / 2.0
	bouton_combat.position = Vector2(zone_droite.get_center().x - bouton_combat.size.x / 2.0,
		zone_droite.position.y + zone_droite.size.y * 0.72 - bouton_combat.size.y / 2.0)
	banniere.position = (t - banniere.size) / 2.0
	# file d'action : entre les deux cadres, sur toute leur hauteur, bouton de manche en dessous
	var fx := x_gauche + b + CADRE + 6.0
	file_action.position = Vector2(fx, haut_plateau - CADRE)
	file_action.size = Vector2(x_droite - CADRE - 6.0 - fx, h + 2 * CADRE - 58.0)
	bouton_manche.position = Vector2(fx - 20.0, haut_plateau + h + CADRE - 50.0)
	bouton_manche.size = Vector2(file_action.size.x + 40.0, 50.0)
	# ordre de faction : sous la file, à la place du bouton de manche pendant la résolution
	bouton_ordre.position = bouton_manche.position
	bouton_ordre.size = bouton_manche.size
	file_base = Rect2(file_action.position, file_action.size)
	manche_base = Rect2(bouton_manche.position, bouton_manche.size)


## Écart entre les plateaux : plus large en mode B, pour la file d'action.
func _ecart() -> float:
	return ECART_B if Incursion.moteur == "melee" else ECART


func _mode_b() -> bool:
	return duel is DuelMelee


func _process(delta: float) -> void:
	for v in [vue_joueur, vue_adverse, vue_reserve]:
		if v.visible:
			v.tick(delta)
	effets.tick(delta)
	if not appui.is_empty() and prise.is_empty():
		appui["t"] += delta
		if appui["t"] >= DELAI_PRISE:
			_prendre()
	voile_detail.visible = bulle.visible
	if bulle.visible:
		bulle_temps -= delta
		if bulle_temps <= 0.0:
			bulle.visible = false
			if not selection.is_empty():
				selection = {}
	if bouton_combat.visible:   # le bouton respire doucement pour attirer l'œil
		var b := 1.0 + 0.025 * sin(Time.get_ticks_msec() / 260.0)
		bouton_combat.scale = Vector2(b, b)
	if flottante != null:
		flottante.tick(delta)
		couche_prise.queue_redraw()
	var en_placement: bool = _mode_b() and etat_b == "placement" and not duel.fini
	entracte = move_toward(entracte, 1.0 if en_placement else 0.0, delta * (2.0 if en_placement else 4.0))
	_entracte_ecran()
	# plaques qui rentrent dans la roue : elles finissent leur vol même après la fin du combat
	for r in vols_retour:
		r["t"] += delta * maxf(1.0, vitesse * 0.7)
	vols_retour = vols_retour.filter(func(r): return r["t"] < r["d"])
	_avancer_recrue(delta)
	if arret > 0.0:
		arret -= delta
		return
	if _mode_b():
		_tick_b(delta)
		return
	if duel != null and not duel.fini:
		duel.avancer(delta * vitesse)
		_animer_evenements()
		var eboul := duel.temps >= DuelCartes.DEBUT_EBOULEMENT
		chrono.text = ("ÉBOULEMENT  %.1f" if eboul else "%.1f") % duel.temps
		chrono.add_theme_color_override("font_color", Color(1, 0.45, 0.3) if eboul else Color(0.95, 0.9, 0.8))
		if duel.fini:
			_fin_du_duel()


func _fin_du_duel() -> void:
	var t := get_viewport_rect().size
	var gagne := duel.vainqueur == 0
	effets.ajouter(Vector2(t.x / 2.0, t.y * 0.42), "VICTOIRE" if gagne else ("ÉGALITÉ" if duel.vainqueur == 2 else "DÉFAITE"),
		Color(1, 0.85, 0.35) if gagne else Color(0.9, 0.35, 0.3), 64, 1.8, 0.0)
	inc.fin_combat(duel, duel_pve)
	Sons.jouer("victoire" if duel.vainqueur == 0 else "defaite", 0.0, 0.0)
	rafraichir()


## Transforme les nouveaux événements du duel en animations : bonds, projectiles, impacts, chiffres.
func _animer_evenements() -> void:
	while lus < duel.evenements.size():
		var e: Dictionary = duel.evenements[lus]
		lus += 1
		var t: String = e.get("type", "")
		var v := roundi(float(e.get("valeur", 0)))
		var k: int = e["camp"]
		var i: int = int(e.get("carte", -1))
		match t:
			"degats":
				_attaque(k, i, 1 - k, Color(1, 0.35, 0.25), "-%d" % v, Color(1, 0.35, 0.3), 38, v, "coup")
			"poison":
				_attaque(k, i, 1 - k, Color(0.6, 0.85, 0.2), "☠%d" % v, Color(0.65, 0.85, 0.2), 28, 0, "poison")
			"brulure":
				_attaque(k, i, 1 - k, Color(1, 0.55, 0.15), "+%d brûlure" % v, Color(1, 0.55, 0.15), 24, 0, "coup")
			"bouclier":
				_attaque(k, i, k, Color(0.55, 0.75, 1), "+%d" % v, Color(0.55, 0.75, 1), 30, 0, "bouclier")
			"soin":
				_attaque(k, i, k, Color(0.45, 0.95, 0.5), "+%d" % v, Color(0.45, 0.95, 0.5), 30, 0, "soin")
			"tic_poison":
				_impact_barre(1 - k, "-%d" % v, Color(0.65, 0.85, 0.2), 24, 0)
			"tic_brulure":
				_impact_barre(1 - k, "-%d" % v, Color(1, 0.55, 0.15), 24, 0)
			"gel":
				_effet_carte(k, i, "gel", Color(0.7, 0.9, 1), 1.0)
			"peste":
				_effet_carte(k, i, "peste", Color(0.75, 0.5, 0.9), 0.8)
			"ferveur":
				_effet_carte(k, i, "ferveur", Color(1, 0.85, 0.3), 0.0)
			"ralentir":
				_effet_carte(k, i, "ralenti", Color(0.45, 0.7, 1), 0.6)
			"elan":
				_effet_carte(k, i, "+" + Cartes._nombre(e.get("valeur", 0)), Color(1, 0.7, 0.25), 0.0)
			"charge":
				_effet_carte(k, i, "charge", Color(1, 0.9, 0.4), 0.0)
			"pieces":   # pièces de récupération gagnées (+) ou dépensées (−)
				var gain := float(e.get("valeur", 0)) > 0.0
				var nb := Cartes._nombre(absf(float(e.get("valeur", 0))))
				_effet_carte(k, i, ("+%s pièce" if gain else "−%s pièce") % nb + ("" if nb == "1" else "s"),
					Color(0.95, 0.75, 0.35) if gain else Color(0.75, 0.6, 0.45), 0.0)
				_vue(k).pieces_flash = 1.0
			"coup_carte":
				_attaque_carte(k, i, int(e["cible_camp"]), int(e["cible"]), "-%d" % v, Color(1, 0.35, 0.3), v)
			"tic_carte":
				if v > 0:
					var en_feu := _vue(k).noeud(i) != null and float(_vue(k).noeud(i).etat.get("brulure_c", 0.0)) >= 0.5 \
						and float(_vue(k).noeud(i).etat.get("poison_c", 0.0)) < 0.5
					effets.aura("tic_brulure" if en_feu else "tic_poison", _rect_carte(k, i))
					_effet_carte(k, i, "-%d" % v, Color(1, 0.6, 0.2) if en_feu else Color(0.75, 0.9, 0.3), 0.4)
			"dot_carte":
				var c_dot := Color(0.6, 0.85, 0.2) if e["effet"] == "poison" else Color(1, 0.55, 0.15)
				var genre: String = e["effet"]
				var ic := int(e["cible"])
				var txt := ("+%d poison" if genre == "poison" else "+%d brûlure") % v
				_charge(k, i, 1 - k, ic, func():
					effets.aura(genre, _rect_carte(1 - k, ic))
					Sons.jouer("poison" if genre == "poison" else "coup", -6.0, 0.1)
					_effet_carte(1 - k, ic, txt, c_dot, 0.3))
			"soin_carte":
				var retire := roundi(float(e.get("poison_retire", 0.0)))
				_soutien(k, i, int(e["cible"]), "soin", Color(0.45, 0.95, 0.5))
				Sons.jouer("soin", -6.0)
				_effet_carte(k, int(e["cible"]), "+%d" % v + ("  −%d poison" % retire if retire > 0 else ""),
					Color(0.45, 0.95, 0.5), 0.0, 200.0 if retire > 0 else 120.0)
			"bouclier_carte":
				_soutien(k, i, int(e["cible"]), "bouclier", Color(0.55, 0.75, 1))
				Sons.jouer("bouclier", -6.0)
				_effet_carte(k, int(e["cible"]), "+%d bouclier" % v, Color(0.55, 0.75, 1), 0.0, 200.0)
			"bloquee":
				_effet_carte(k, i, "bloquée", Color(0.7, 0.66, 0.6), 0.2)
			"ordre":
				var p_o := _centre_carte(k, i)
				effets.ajouter(p_o - Vector2(110, 50), String(e["nom"]).to_upper() + " !", Color(1, 0.8, 0.3), 34, 1.2, 220.0)
				effets.eclats(p_o, Color(1, 0.8, 0.3), 18, 300.0, true)
				Sons.jouer("coup", -2.0, 0.1)
			"glissement":
				if k == 1:
					effets.ajouter(vue_adverse.position + Vector2(vue_adverse.size.x / 2.0 - 200.0, vue_adverse.size.y + 80.0),
						"L'adversaire fait glisser une %s" % ("rangée" if e["axe"] == "rangee" else "colonne"),
						Color(0.9, 0.75, 0.6), 18, 1.6, 400.0)
			"mort":
				var p_mort := _centre_carte(k, i)
				effets.eclats(p_mort, Color(0.8, 0.2, 0.15), 24, 380.0, false)
				effets.ajouter(p_mort - Vector2(60, 10), "K.O.", Color(1, 0.3, 0.25), 30)
				_vue(k).secouer(0.3)
				Sons.jouer("coup", 2.0)
				arret = maxf(arret, 0.12)
			"eboulement":
				Sons.jouer("eboulement")
				var vs: Array = e.get("valeurs", [v, v])
				for c in 2:
					_impact_barre(c, "-%d" % roundi(vs[c]), Color(1, 0.6, 0.25), 32, 40)
					_vue(c).secouer(0.45)
				arret = 0.12


## Centre d'une carte à l'écran (ou, faute de carte, le centre de son plateau).
func _centre_carte(k: int, i: int) -> Vector2:
	var vue := _vue(k)
	var n := vue.noeud(i)
	if n == null:
		return vue.position + vue.size / 2.0
	return vue.position + n.position


func _centre_barre(k: int) -> Vector2:
	var vue := _vue(k)
	return vue.position + vue.point_barre()


## Une carte agit sur un seigneur : elle bondit, un projectile part vers la barre de vie visée,
## et l'impact (chiffre, éclats, secousse, arrêt sur image) tombe à son arrivée.
func _attaque(k: int, i: int, cible: int, couleur_tir: Color, texte: String, couleur: Color, taille: int,
		degats: int, son: String) -> void:
	var n := _vue(k).noeud(i)
	var de := _centre_carte(k, i)
	var a := _centre_barre(cible) + Vector2(randf_range(-40, 40), 0)
	if n != null:
		if cible != k:
			n.bondir(Vector2(1 if k == 0 else -1, -0.25))
		else:
			n.pulser()
	var duree := clampf(de.distance_to(a) / 1600.0, 0.12, 0.3) / maxf(1.0, vitesse * 0.6)
	effets.tirer(de, a, couleur_tir, duree, func():
		Sons.jouer(son, -4.0 if son != "coup" else 0.0)
		_impact_barre(cible, texte, couleur, taille, degats, a))


## Rectangle d'une carte à l'écran.
func _rect_carte(k: int, i: int) -> Rect2:
	var n := _vue(k).noeud(i)
	var t := n.taille() if n != null else Vector2(100, 100)
	return Rect2(_centre_carte(k, i) - t / 2.0, t)


## Impacts à jouer quand la carte qui charge touche sa cible, par Vector2i(camp, carte) : une même
## action (dégâts puis poison) ne fait qu'une charge, tous ses effets tombent au contact.
var impacts_en_attente := {}

## La carte i du camp k fond sur la carte ic du camp kc et revient ; `impact` est joué au contact.
func _charge(k: int, i: int, kc: int, ic: int, impact: Callable) -> void:
	var n := _vue(k).noeud(i) if i >= 0 else null
	var cible := _vue(kc).noeud(ic) if ic >= 0 else null
	if n == null or cible == null or not n.visible:
		impact.call()
		return
	var cle := Vector2i(k, i)
	if n.en_charge and impacts_en_attente.has(cle):
		impacts_en_attente[cle].append(impact)
		return
	impacts_en_attente[cle] = [impact]
	var vers := cible.global_position - (n.global_position - n.decalage)
	# elle s'arrête au contact : les deux cartes se chevauchent à peine
	var contact := (n.taille().x + cible.taille().x) * 0.5 * 0.7
	vers -= vers.normalized() * minf(contact, vers.length() * 0.8)
	n.charger(vers, maxf(1.0, vitesse * 0.6), func():
		var l: Array = impacts_en_attente.get(cle, [])
		impacts_en_attente.erase(cle)
		for f in l:
			f.call())


## Une carte en aide une autre de son camp (bouclier, soin) : elle s'illumine, la cible reçoit l'effet.
func _soutien(k: int, i: int, j: int, genre: String, couleur: Color) -> void:
	if i >= 0 and i != j:
		var n := _vue(k).noeud(i)
		if n != null:
			n.pulser(1.08)
		effets.aura("emet", _rect_carte(k, i), couleur)
	effets.aura(genre, _rect_carte(k, j))


## Combat B : une carte frappe une carte adverse (elle fond sur elle ; impact au contact).
func _attaque_carte(k: int, i: int, kc: int, ic: int, texte: String, couleur: Color, degats: int) -> void:
	var a := _centre_carte(kc, ic)
	_charge(k, i, kc, ic, func():
		Sons.jouer("coup")
		var rc := _rect_carte(kc, ic)
		var cote_i := minf(rc.size.x, rc.size.y) * 0.9
		# point de contact : le bord de la cible tourné vers l'attaquante
		var bord := Vector2(rc.position.x if k == 0 else rc.end.x, rc.get_center().y)
		effets.aura("impact", Rect2(bord - Vector2(cote_i, cote_i) / 2.0, Vector2(cote_i, cote_i)))
		effets.ajouter(a - Vector2(60, 10), texte, couleur, 34)
		effets.eclats(a, couleur, 12, 280.0, false)
		var cible := _vue(kc).noeud(ic)
		if cible != null:
			cible.trembler(clampf(degats / 25.0, 0.4, 1.0))
		_vue(kc).coup_recu()
		arret = maxf(arret, clampf(0.03 + degats / 400.0, 0.04, 0.1)))


## Combat B : rang de chaque carte dans la file (1 = agit en premier), par Vector2i(camp, carte).
func rangs_file() -> Dictionary:
	var d := duel as DuelMelee
	var l := []
	for k in 2:
		for i in d.placements[k]:
			var c: Dictionary = d.camps[k]["cartes"][i]
			if not c["mort"] and not c["agi"]:
				l.append([d.initiative(k, i), k, i])
	l.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var res := {}
	for j in l.size():
		res[Vector2i(l[j][1], l[j][2])] = j + 1
	return res


## Entre les manches, les cartes du joueur se soulèvent et flottent nettement.
func flottement(i: int) -> Vector2:
	var t := Time.get_ticks_msec() / 1000.0
	var a := ease(entracte, 0.5)
	return Vector2(sin(t * 1.3 + i * 2.1) * 3.0, -16.0 + sin(t * 2.1 + i * 1.3) * 7.0) * a


## Entracte : grossissement des cartes du joueur, et leur léger balancement.
const ZOOM_ENTRACTE := 0.0   # les cartes flottent sans grossir
const ECARTEMENT := 0.07  # les centres des cartes s'éloignent du centre du plateau de 7 % (elles restent dans le cadre)


func zoom_entracte() -> float:
	return 1.0 + ZOOM_ENTRACTE * ease(entracte, 0.5)


## Entracte : de combien le plateau du joueur glisse à droite (pleine force), pour que la carte la plus
## à gauche, écartée et grossie, reste à sa place d'origine.
func glissement_entracte() -> float:
	return 0.0   # l'écartement reste dans l'épaisseur du cadre : rien ne glisse, la roue reste au centre


func balancement(i: int) -> float:
	var t := Time.get_ticks_msec() / 1000.0
	return sin(t * 1.7 + i * 0.8) * 0.035 * ease(entracte, 0.5)


## Entracte : voile gris sur tout l'écran ; la file s'élargit et le bouton de manche respire.
func _entracte_ecran() -> void:
	var a := ease(entracte, 0.5)
	voile_gris.visible = entracte > 0.0
	if voile_gris.visible:
		(voile_gris.material as ShaderMaterial).set_shader_parameter("force", a)
	if file_base.size.x <= 0.0:
		return
	# la file s'élargit et glisse à droite autant que le bord droit du plateau du joueur s'est avancé
	var lx := 10.0 * a
	var dx := 2.0 * glissement_entracte() * a
	file_action.position = file_base.position + Vector2(dx - lx, 0)
	file_action.size = file_base.size + Vector2(2.0 * lx, 0)
	bouton_manche.position = manche_base.position + Vector2(dx - lx, 0)
	bouton_manche.size = manche_base.size + Vector2(2.0 * lx, 0)
	bouton_manche.pivot_offset = bouton_manche.size / 2.0
	var b := 1.0 + 0.04 * a * sin(Time.get_ticks_msec() / 230.0)
	bouton_manche.scale = Vector2(b, b)


## La plaque de la carte v quitte la roue et vole jusqu'à elle ; la carte agira à l'impact.
## Renvoie false si la plaque n'est pas visible (la carte agit alors tout de suite).
func _lancer_vol(v: Vector2i) -> bool:
	var de := file_action.rect_plaque(v.x, v.y)
	if de.size == Vector2.ZERO:
		return false
	var n := _vue(v.x).noeud(v.y)
	if n == null:
		return false
	vol = {"camp": v.x, "carte": v.y, "v": v, "de": de, "a": _point_plaque(v.x, v.y), "taille": _vue(v.x).plaque_clouee(v.y).size, "t": 0.0, "d": DUREE_VOL,
		"def": defs[(duel as DuelMelee).camps[v.x]["cartes"][v.y]["id"]]}
	Sons.jouer("carte", -8.0)
	return true


## Où se cloue la plaque sur une carte : au milieu du bord du bas.
func _point_plaque(k: int, i: int) -> Vector2:
	var n := _vue(k).noeud(i)
	if n == null:
		return _centre_carte(k, i)
	return _vue(k).position + _vue(k).plaque_clouee(i).get_center()


func _fin_vol() -> void:
	var d := duel as DuelMelee
	var v: Vector2i = vol["v"]
	effets.eclats(vol["a"], Color(0.6, 0.42, 0.24), 9, 220.0)
	vol = {}
	en_scene = v
	d.executer(v)
	montee = 1.0
	attente_b = maxf(0.2, PAUSE_ACTION - DUREE_VOL * 0.6)
	_animer_evenements()
	if d.fini:
		etat_b = ""
		_fin_du_duel()


## Fin de manche : chaque plaque clouée sur une carte repart vers la roue.
func _rentrer_plaques() -> void:
	var d := duel as DuelMelee
	var cible := file_action.position + Vector2(file_action.size.x / 2.0, file_action.size.y * 0.45)
	var n := 0
	for k in 2:
		for i in d.placements[k]:
			var c: Dictionary = d.camps[k]["cartes"][i]
			if c["agi"] and not c["mort"]:
				vols_retour.append({"camp": k, "carte": i, "de": _point_plaque(k, i), "taille": _vue(k).plaque_clouee(i).size, "a": cible, "t": -0.06 * n,
					"d": 0.55, "def": defs[c["id"]], "retour": true})
				n += 1


## Combat B : une étape. En placement, on attend le bouton ; en résolution, une action toutes les
## PAUSE_ACTION secondes, la file monte d'une rangée, puis on passe à la manche suivante.
func _tick_b(delta: float) -> void:
	var d := duel as DuelMelee
	montee = maxf(0.0, montee - delta * 4.0 * maxf(1.0, vitesse * 0.7))
	file_action.queue_redraw()
	if not vol.is_empty():   # la plaque est en l'air : la carte agit quand elle la touche
		vol["t"] += delta * maxf(1.0, vitesse * 0.7)
		if vol["t"] >= vol["d"]:
			_fin_vol()
		return
	if d.fini or etat_b != "resolution" or ordre_arme:
		return
	attente_b -= delta * vitesse
	if attente_b > 0.0:
		return
	var v := d.prochaine()
	if v.x >= 0 and _lancer_vol(v):
		return
	if v.x < 0:
		_rentrer_plaques()
		d.terminer_manche()
		_animer_evenements()
		en_scene = Vector2i(-1, -1)
		if d.fini:
			etat_b = ""
			_fin_du_duel()
			return
		d.preparer_manche()
		_animer_evenements()
		etat_b = "placement"
		ordre_arme = false
		file_sel = -1
		effets.ajouter(file_action.position + Vector2(0, 80), "Manche %d" % d.manche, Color(1, 0.85, 0.4), 30, 1.4,
			file_action.size.x)
		rafraichir()
		return
	en_scene = v
	d.executer(v)
	montee = 1.0
	attente_b = PAUSE_ACTION
	_animer_evenements()
	if d.fini:
		etat_b = ""
		_fin_du_duel()


func _lancer_manche() -> void:
	if not _mode_b() or etat_b != "placement":
		return
	Sons.jouer("clic", -6.0, 0.03)
	(duel as DuelMelee).debut_resolution()
	_animer_evenements()
	etat_b = "resolution"
	ordre_arme = false
	attente_b = 0.5
	file_sel = -1
	selection = {}
	bulle.visible = false
	rafraichir()


## Bouton d'ordre : arme l'ordre (le combat se met en pause), ou l'annule.
func _armer_ordre() -> void:
	if not _mode_b() or etat_b != "resolution" or (duel as DuelMelee).ordres_restants[0] <= 0:
		return
	Sons.jouer("clic", -6.0, 0.03)
	ordre_arme = not ordre_arme
	rafraichir()


## Combat B, toucher une carte : donne l'ordre armé, sinon montre son détail.
func toucher_combat(role: String, c: Vector2i) -> void:
	if ordre_arme and role == "joueur" and etat_b == "resolution" and vol.is_empty():
		var d := duel as DuelMelee
		var i: int = d.occupation(0).get(c, -1)
		if i >= 0 and d.ordre(0, i):
			ordre_arme = false
			en_scene = Vector2i(0, i)
			montee = 1.0
			attente_b = PAUSE_ACTION
			_animer_evenements()
			if d.fini:
				etat_b = ""
				_fin_du_duel()
				return
			rafraichir()
		else:
			effets.ajouter(_centre_carte(0, i) - Vector2(80, 20) if i >= 0 else vue_joueur.position + vue_joueur.size / 2.0,
				"Déjà agi" if i >= 0 else "Touche une de tes cartes", Color(0.85, 0.8, 0.7), 20, 1.0, 160.0)
		return
	montrer_detail(role, c)


## Combat B, glisser le doigt sur son plateau pendant le placement : la rangée (geste horizontal) ou
## la colonne (geste vertical) touchée glisse d'une case dans ce sens.
func glisser_ligne(c: Vector2i, dv: Vector2) -> void:
	if not _mode_b() or etat_b != "placement":
		return
	var d := duel as DuelMelee
	var ok := false
	if absf(dv.x) >= absf(dv.y):
		ok = d.glisser(0, "rangee", c.y, 1 if dv.x > 0 else -1)
	else:
		ok = d.glisser(0, "colonne", c.x, 1 if dv.y > 0 else -1)
	if ok:
		Sons.jouer("clic", -2.0, 0.05)
		vue_joueur.secouer(0.12)
		_animer_evenements()
	else:
		var pourquoi := "Un glissement par manche" if d.glissements_restants[0] <= 0 \
			else "Impossible : une carte déborde de la ligne"
		effets.ajouter(vue_joueur.position + Vector2(vue_joueur.size.x / 2.0 - 220.0, vue_joueur.size.y + 80.0),
			pourquoi, Color(0.95, 0.6, 0.45), 20, 1.2, 440.0)
	rafraichir()


## Toucher une rangée de la file pendant le placement : choisir une de ses cartes, puis la valeur
## (une autre carte à soi, ou une valeur libre) où la poser.
func toucher_file(r: Dictionary) -> void:
	if etat_b != "placement" or int(r["camp"]) != 0:
		return
	var d := duel as DuelMelee
	var i: int = int(r["carte"])
	if file_sel < 0:
		if i >= 0:
			file_sel = i
	elif i == file_sel:
		file_sel = -1
	else:
		d.poser(0, file_sel, int(r["valeur"]))
		file_sel = -1
	selection = {"grille": "plateau", "i": file_sel, "role": "joueur"} if file_sel >= 0 else {}
	Sons.jouer("carte", -6.0)
	file_action.queue_redraw()
	for vue in [vue_joueur, vue_adverse]:
		vue.queue_redraw()


## Impact sur la barre de vie d'un camp : chiffre, éclats ; si ce sont des dégâts, secousse et arrêt sur image.
func _impact_barre(k: int, texte: String, couleur: Color, taille: int, degats: int, p := Vector2.INF) -> void:
	if p == Vector2.INF:
		p = _centre_barre(k) + Vector2(randf_range(-60, 60), 0)
	effets.ajouter(p - Vector2(60, 0), texte, couleur, taille)
	var soin := couleur.g > 0.9 and couleur.r < 0.6
	effets.eclats(p, couleur, 14 if degats > 0 else 8, 300.0 if degats > 0 else 160.0, soin)
	if degats > 0:
		_vue(k).coup_recu()
		_vue(k).secouer(clampf(0.12 + degats / 60.0, 0.15, 0.45))
		arret = maxf(arret, clampf(0.03 + degats / 400.0, 0.04, 0.1))


## Effet reçu par une carte (contrôle, élan, charge) : elle tremble ou gonfle, et un mot s'affiche.
func _effet_carte(k: int, i: int, texte: String, couleur: Color, tremble: float, largeur := 120.0) -> void:
	var n := _vue(k).noeud(i)
	if n != null:
		if tremble > 0.0:
			n.trembler(tremble)
		else:
			n.pulser(1.1)
	var p := _centre_carte(k, i)
	effets.ajouter(p - Vector2(largeur / 2.0, 20), texte, couleur, 18, CoucheEffets.DUREE, largeur)
	effets.eclats(p, couleur, 6, 120.0, tremble == 0.0)


func _vue(k: int) -> VuePlateau:
	return vue_joueur if k == 0 else vue_adverse


var _phase_vue := ""

func rafraichir() -> void:
	if inc.phase != _phase_vue or (inc.phase == "evenement" and inc.options.is_empty()):
		vise_choix = -1
	_phase_vue = inc.phase
	info.text = "Étage %d / %d — %s  ·  Effectifs %d / %d%s  ·  Butin %d  ·  Niv. %d (%d / %d XP)" % [
		inc.etage, Incursion.ETAGES, inc.nom_zone(), inc.effectifs, Incursion.EFFECTIFS_DEPART,
		" (mort subite !)" if inc.mort_subite() else "", inc.butin, inc.niveau, inc.xp, inc.seuil()]
	var en_combat := duel != null
	var arrangement: bool = not en_combat and inc.phase != "fin"
	if not arrangement:
		reserve_ouverte = false
	_disposer()
	vue_adverse.visible = en_combat
	vue_reserve.visible = arrangement and reserve_ouverte
	panneau.visible = not en_combat and not vue_reserve.visible
	onglet.visible = arrangement
	onglet.text = "▴ Fermer la réserve" if reserve_ouverte else "▾ Réserve (%d)" % inc.reserve.size()
	chrono.visible = en_combat
	if not en_combat:
		chrono.text = ""
	_remplir_actions()
	_remplir_panneau()
	_remplir_banniere()
	_disposer.call_deferred()
	decor.queue_redraw()
	for v in [vue_joueur, vue_adverse, vue_reserve]:
		v.queue_redraw()
	# pendant une fusion animée, l'annonce attend l'éclair
	if inc.annonce != "" and not (not recrue.is_empty() and recrue["fusion"] and not recrue.has("eclair")):
		_montrer_annonce()


func _montrer_annonce() -> void:
	if inc.annonce != "":
		effets.ajouter(vue_joueur.position + Vector2(30, vue_joueur.size.y * 0.5),
				inc.annonce, Color(1, 0.85, 0.35), 24, 2.2, vue_joueur.size.x - 60)
		Sons.jouer("soin", -4.0)
		inc.annonce = ""


func _bouton(parent: Control, t: String, action: Callable, largeur := 0.0, hauteur := 56.0) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(largeur, hauteur)
	if hauteur >= 56.0:
		b.theme_type_variation = "BoutonGros"
	b.pressed.connect(func(): Sons.jouer("clic", -6.0, 0.03))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _remplir_actions() -> void:
	for n in actions.get_children():
		actions.remove_child(n)   # tout de suite : sinon la taille de la barre compte encore les anciens boutons
		n.queue_free()
	if duel != null and not duel.fini:
		for v in [1.0, 3.0]:
			var b := _bouton(actions, "x%d" % int(v), func(): vitesse = v; rafraichir(), 70, 46)
			b.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45) if vitesse == v else Color.WHITE)
		_bouton(actions, "Passer", _passer, 100, 46)
	file_action.visible = _mode_b() and not duel.fini   # à la fin, la bannière de victoire prend la place
	bouton_manche.visible = _mode_b() and etat_b == "placement" and not duel.fini
	if bouton_manche.visible:
		bouton_manche.text = "⚔  Manche %d" % (duel as DuelMelee).manche
	bouton_ordre.visible = _mode_b() and etat_b == "resolution" and not duel.fini
	if bouton_ordre.visible:
		var dm := duel as DuelMelee
		var nom: String = DuelMelee.NOMS_ORDRES[dm.ordre_du_camp(0)]
		bouton_ordre.disabled = dm.ordres_restants[0] <= 0
		bouton_ordre.text = ("Touche une carte…  (annuler)" if ordre_arme
			else "Ordre : %s  ·  %d / %d" % [nom, dm.ordres_restants[0], DuelMelee.ORDRES])
	if _mode_b():
		chrono.text = "Manche %d" % (duel as DuelMelee).manche
	var prepa: bool = duel == null and inc.phase.begins_with("preparation")
	bouton_combat.visible = prepa and not reserve_ouverte and not grimoire_ouvert
	if prepa:
		bouton_combat.text = "⚔  Combat " + ("contre les monstres" if inc.phase == "preparation_pve" else "JCJ")


func _passer() -> void:
	etat_b = ""
	duel.resoudre()
	lus = duel.evenements.size()
	_fin_du_duel()


func _titre(t: String, taille := 26) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", taille)
	Donnees.en_titre(l)
	l.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panneau.add_child(l)


func _texte(t: String, couleur := Color(0.85, 0.85, 0.8), parent: Control = null) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", couleur)
	(parent if parent != null else panneau).add_child(l)
	return l


func _remplir_panneau() -> void:
	for n in panneau.get_children():
		n.queue_free()
	if duel != null:
		return
	if message != "":
		_texte(message, Color(1, 0.6, 0.4))
	var motifs := 0
	if inc.phase != "fin":
		motifs = _motifs_realises()
	if grimoire_ouvert and inc.phase.begins_with("preparation"):
		_grimoire()
		return
	if motifs > 0 and inc.phase.begins_with("preparation"):
		return   # l'encart d'invocation prend la place des explications, au-dessus du bouton de combat
	match inc.phase:
		"evenement":
			_titre("Étage %d — %s · %s passage" % [inc.etage, inc.nom_zone(), "premier" if inc.porte == 1 else "second"])
			if inc.porte == 2 and inc.dernier != "":
				_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_texte(["Trois puits", "Trois tombes ouvertes", "Trois cavernes"][inc.zone() - 1] + " : touche-en un pour voir de plus près ce qui t'attend au fond.")
			_trois_plaques()
		"monstres":
			_titre("Étage %d — des monstres barrent le passage" % inc.etage)
			_texte("Choisis ton adversaire : plus il est redoutable, plus la récompense est grosse. Touche un groupe pour le voir de près.")
			var ligne := HBoxContainer.new()
			ligne.add_theme_constant_override("separation", 10)
			var larg := (zone_droite.size.x - 16 - 20) / 3.0
			for i in inc.monstres.size():
				var k := i
				var g: Dictionary = inc.monstres[i]
				var om := OptionCarte.new(self, {"type": "groupe", "groupe": g},
					func(): inc.choisir_monstre(k); rafraichir(), Vector2(larg, minf(zone_droite.size.y - 130, larg * 1.9)), k)
				om.en_grand = true
				ligne.add_child(om)
			panneau.add_child(ligne)
		"preparation_pve", "preparation_jcj":
			var pve: bool = inc.phase == "preparation_pve"
			_titre("Préparation — " + ("combat contre : %s (%s)" % [inc.groupe.get("nom", "monstres"),
				Incursion.DIFFICULTES[int(inc.groupe.get("difficulte", 1))]["nom"]] if pve else "combat contre un autre joueur"))
			_texte("Touche une carte pour voir son détail. Reste appuyé dessus pour la prendre, puis lâche-la où tu veux. Sur une carte de même taille, elles s'échangent ; sur une carte identique de même niveau, elles fusionnent. Ouvre la réserve (en haut à droite) pour y ranger des cartes ou en sortir.")
			if inc.dernier != "":
				_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_texte_talents()
			_bouton(panneau, "Grimoire des légendaires", func(): grimoire_ouvert = true; rafraichir(), 0, 48)
		"niveau":
			_titre("Niveau %d !" % inc.niveau)
			var z := inc.zone_plateau()
			_texte("Ton seigneur gagne en expérience%s. Choisis une récompense :" % (
				"" if z == Cartes.zone_niveau(inc.niveau - 1) else " — le plateau s'agrandit à %dx%d" % [z.x, z.y]))
			var ligne := HBoxContainer.new()
			ligne.add_theme_constant_override("separation", 10)
			var larg := (zone_droite.size.x - 20 - 20) / 3.0
			for i in inc.choix_niveau.size():
				var k := i
				var on := OptionCarte.new(self, inc.choix_niveau[i], func(): inc.choisir_niveau(k); rafraichir(),
					Vector2(larg, minf(zone_droite.size.y - 140, larg * 1.75)), k)
				on.en_grand = true
				ligne.add_child(on)
			panneau.add_child(ligne)
			_texte_talents()
		"palier":
			_titre("Étage %d franchi" % inc.etage)
			_texte(inc.dernier, Color(0.95, 0.8, 0.3))
			_texte("Butin actuel : %d. Si tu es éliminé plus bas, tu n'en garderas que les 3/4." % inc.butin)
			_bouton(panneau, "Descendre à l'étage %d (%s)" % [inc.etage + 1, Incursion.ZONES[inc.etage / 3]],
					func(): _descendre(), 0, 64)
			_bouton(panneau, "Rentrer à l'abri (garder tout le butin)", func(): inc.rentrer_a_l_abri(); rafraichir(), 0, 64)
		"fin":
			var titres := {"abri": "Retour à l'abri", "elimine": "Incursion perdue", "complete": "Incursion réussie !"}
			_titre(titres.get(inc.issue, "Fin"), 32)
			if inc.dernier != "" and inc.issue == "elimine":
				_texte(inc.dernier, Color(1, 0.6, 0.4))
			_texte("Étages franchis : %d / 9 — %s" % [inc.etages_franchis(), inc.niveau_victoire()], Color.WHITE)
			_texte("Butin conservé : %d%s" % [inc.butin_final(), " (3/4 de %d)" % inc.butin if inc.issue == "elimine" else ""],
					Color(0.95, 0.8, 0.3))
			_bouton(panneau, "Nouvelle incursion", nouvelle_incursion, 0, 64)


## Motifs de légendaires réalisés sur le plateau : un encart par légendaire, avec son bouton d'invocation.
## Un encart peut être réduit à une ligne, ou masqué si on ne veut pas de cette légendaire (une ligne discrète
## permet de les faire revenir). Renvoie le nombre d'encarts affichés en grand.
func _motifs_realises() -> int:
	var grands := 0
	var masques := []
	for m in inc.motifs_realises():
		var id: String = m["id"]
		var d: Dictionary = defs[id]
		if legendaires_masquees.has(id):
			masques.append(id)
			continue
		var cadre := PanelContainer.new()
		cadre.add_theme_stylebox_override("panel", Donnees.style_panneau(12))
		var boite := VBoxContainer.new()
		cadre.add_child(boite)
		var tete := HBoxContainer.new()
		tete.add_theme_constant_override("separation", 8)
		boite.add_child(tete)
		var t := _texte("✦ Motif réalisé : %s" % d["nom"], Color(0.75, 0.92, 1.0), tete)
		t.add_theme_font_size_override("font_size", 21)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Donnees.en_titre(t)
		var reduit := legendaires_reduites.has(id)
		_bouton(tete, "Voir" if reduit else "Réduire", func(): _basculer_reduite(id), 110, 44)
		_bouton(tete, "Masquer", func(): legendaires_masquees[id] = true; legendaires_reduites.erase(id); rafraichir(), 110, 44)
		if not reduit:
			grands += 1
			_texte("Les %d cartes du motif (entourées sur ton plateau) peuvent se fondre en cette carte légendaire. Elles disparaissent, avec leurs niveaux et leurs bonus." % (m["indices"] as Array).size(),
				Color(0.85, 0.88, 0.95), boite)
			_texte(Cartes.resume(d, 1), Color(0.95, 0.85, 0.55), boite)
			var b := _bouton(boite, "✦  Invoquer %s" % d["nom"], func(): _invoquer(id), 0, 56)
			b.theme_type_variation = "BoutonAction"
		panneau.add_child(cadre)
	if not masques.is_empty():
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 8)
		var l := _texte("%d motif%s de légendaire masqué%s" % [masques.size(), "s" if masques.size() > 1 else "", "s" if masques.size() > 1 else ""],
			Color(0.6, 0.68, 0.78), ligne)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bouton(ligne, "Afficher", func(): legendaires_masquees.clear(); rafraichir(), 120, 40)
		panneau.add_child(ligne)
	return grands


func _basculer_reduite(id: String) -> void:
	if legendaires_reduites.has(id):
		legendaires_reduites.erase(id)
	else:
		legendaires_reduites[id] = true
	rafraichir()


## Le motif de cette légendaire est-il masqué par le joueur ?
func legendaire_masquee(id: String) -> bool:
	return legendaires_masquees.has(id)


func _invoquer(id: String) -> void:
	if inc.invoquer(id) == "":
		return
	var g: Array = Donnees.partie.get("grimoire", [])
	if not id in g:
		g.append(id)
		Donnees.partie["grimoire"] = g
		Donnees.sauver_partie()
	selection = {}
	Sons.jouer("soin", 0.0)
	vue_joueur.secouer(0.3)
	rafraichir()


## Grimoire : les légendaires de la faction. Découvertes : motif complet et carte ;
## sinon la silhouette du motif et les familles qu'il demande, sans leur place.
func _grimoire() -> void:
	_titre("Grimoire des légendaires")
	_texte("Une légendaire ne se recrute pas : dispose des cartes de ses familles selon son motif, sur ton plateau, en dehors des combats. Chacune ne s'obtient qu'une fois par incursion.")
	var connues: Array = Donnees.partie.get("grimoire", [])
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 14)
	for id in defs:
		var d: Dictionary = defs[id]
		if not Cartes.legendaire(d) or d.get("faction", "") != inc.faction:
			continue
		var connue: bool = id in connues or id in inc.legendaires
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(minf(260.0, (zone_droite.size.x - 40) / 2.0), 0)
		var nom := _texte(d["nom"] if connue else "???", Color(0.75, 0.92, 1.0), col)
		Donnees.en_titre(nom)
		var mm := MotifMini.new()
		mm.motif = Cartes.motif(d)
		mm.connu = connue
		mm.custom_minimum_size = Vector2(150, 90)
		col.add_child(mm)
		if connue:
			_texte(Cartes.resume(d, 1), Color(0.95, 0.85, 0.55), col)
		else:
			var compte := {}
			var precises := []   # cartes précises demandées : leur nom, une fois chacune
			for e in Cartes.motif(d):
				if String(e["carte"]) != "":
					var nc := String(defs.get(e["carte"], {}).get("nom", e["carte"]))
					if not nc in precises:
						precises.append(nc)
				elif not e["types"].is_empty():
					var nt := " ou ".join(e["types"].map(func(t): return Cartes.NOMS_TYPES.get(t, t)))
					compte[nt] = compte.get(nt, 0) + 1
				else:
					compte[e["famille"]] = compte.get(e["famille"], 0) + 1
			var morceaux := precises.duplicate()
			for f in compte:
				morceaux.append("%s ×%d" % [Cartes.nom_famille(f) if Cartes.FAMILLES.has(f) else f, compte[f]])
			_texte("Demande : " + ", ".join(morceaux), Color(0.85, 0.85, 0.8), col)
		ligne.add_child(col)
	panneau.add_child(ligne)
	_bouton(panneau, "Fermer le grimoire", func(): grimoire_ouvert = false; rafraichir(), 0, 48)


## Trois trous en triangle (un en haut, deux en bas) ; en toucher un ouvre sa récompense en grand (VueChoix).
func _trois_plaques() -> void:
	var w := zone_droite.size.x - 16
	var h := maxf(330.0, get_viewport_rect().size.y - zone_droite.position.y - 150.0)
	var bloc := TroisPlaques.new()
	bloc.ecran = self
	bloc.custom_minimum_size = Vector2(w, h)
	panneau.add_child(bloc)
	var titre := 24.0   # nom du choix sous chaque plaque
	# le rebord illustré déborde d'environ 9 % de chaque côté du carré du choix : les deux trous du bas
	# s'écartent assez pour que le nom du trou du haut passe entre eux et qu'aucun rebord ne morde sur un autre
	var d := floorf(minf((w - 110.0) / 2.36, (h - 70.0) / 2.0))
	var ecart := 110.0 + d * 0.18
	var y_bas := d * 0.86
	var haut := clampf((h - (y_bas + d * 1.12 + 70.0)) / 2.0, 0.0, 40.0)   # un peu d'air sous la consigne
	y_bas += haut
	var places := [Vector2((w - d) / 2.0, haut), Vector2(w / 2.0 - ecart / 2.0 - d, y_bas), Vector2(w / 2.0 + ecart / 2.0, y_bas)]
	for i in mini(inc.options.size(), 3):
		var k := i
		var o := OptionCarte.new(self, inc.options[i], func(): inc.choisir_option(k); message = ""; rafraichir(),
			Vector2(d, d + titre), k)
		o.plaque = true
		o.position = places[i]
		o.size = Vector2(d, d + titre)
		bloc.add_child(o)
	bloc.y_detail = y_bas + d * 1.12 + 30.0


func _style_bouton(fond: Color, bord: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = fond
	st.border_color = bord
	st.set_border_width_all(3)
	st.set_corner_radius_all(10)
	st.shadow_color = Color(0, 0, 0, 0.6)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 5)
	st.set_content_margin_all(12)
	return st


func _texte_talents() -> void:
	if inc.talents.is_empty():
		return
	var noms: Array = inc.talents.map(func(id): return inc.talents_defs[id]["nom"])
	_texte("Talents : " + ", ".join(noms), Color(0.75, 0.85, 1.0))


## Bandeau de résultat au centre de l'écran, à la fin d'un combat.
func _remplir_banniere() -> void:
	for n in banniere.get_children():
		n.queue_free()
	banniere.visible = duel != null and duel.fini
	if not banniere.visible:
		return
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = "Victoire !" if duel.vainqueur == 0 else ("Égalité" if duel.vainqueur == 2 else "Défaite")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 36)
	Donnees.en_titre(l)
	l.add_theme_color_override("font_color", Color(0.6, 0.95, 0.5) if duel.vainqueur == 0 else Color(1, 0.5, 0.4))
	v.add_child(l)
	var d := Label.new()
	d.text = inc.dernier
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.custom_minimum_size = Vector2(440, 0)   # sans largeur fixée, le retour à la ligne étire le bandeau
	d.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	v.add_child(d)
	_bouton(v, "Continuer", func(): duel = null; rafraichir(), 0, 56)
	banniere.add_child(v)
	banniere.reset_size()
	(func(): banniere.reset_size(); banniere.position = (get_viewport_rect().size - banniere.size) / 2.0).call_deferred()


func _lancer(pve: bool) -> void:
	selection = {}
	reserve_ouverte = false
	duel_pve = pve
	duel = inc.nouveau_duel(pve)
	lus = 0
	vitesse = 1.0
	etat_b = ""
	ordre_arme = false
	if _mode_b():
		(duel as DuelMelee).reflexes[0] = false   # le joueur glisse et donne ses ordres lui-même
		(duel as DuelMelee).preparer_manche()
		etat_b = "placement"
		file_sel = -1
		en_scene = Vector2i(-1, -1)
	rafraichir()
	if _mode_b():   # glissement adverse et bouclier de départ
		_animer_evenements.call_deferred()


## Toucher une case d'une grille (« joueur » ou « reserve ») hors combat : ouvre le détail de la carte.
func toucher(role: String, c: Vector2i) -> void:
	if role == "adverse" or duel != null:
		return
	montrer_detail(role, c)


## Passage à l'étage suivant : plongée dans un puits (tombe, caverne selon la zone), puis le nom du lieu.
func _descendre() -> void:
	var nouvelle_zone := inc.etage % 3 == 0
	var zone: String = Incursion.ZONES[inc.etage / 3]
	var titre := ("Descente vers : %s\n" % zone if nouvelle_zone else "%s\n" % zone) + "Étage %d" % (inc.etage + 1)
	var taille := get_viewport_rect().size
	Plongee.lancer(self, taille / 2.0, taille.y * 0.12, inc.zone(), inc.etage * 15,
		func(): inc.continuer(); rafraichir(), Callable(), titre)


## Détail de la carte touchée (grande carte, familles, règles, bonus acquis), à tout moment.
## En combat, il s'affiche par-dessus l'autre plateau ; sinon dans la partie droite de l'écran
## (ou sur le plateau, pour une carte de la réserve). Toucher une case vide le referme.
func montrer_detail(role: String, c: Vector2i) -> void:
	var camp := 1 if role == "adverse" else 0
	var cartes: Array
	if duel != null:
		cartes = duel.camps[camp]["plateau"]
	elif role == "reserve":
		cartes = inc.reserve
	elif role == "joueur":
		cartes = inc.plateau
	else:
		return
	var occ: Dictionary = (duel as DuelMelee).occupation(camp) if duel is DuelMelee else Cartes.occupation(cartes, defs)
	var i: int = occ.get(c, -1)
	if i < 0 or (bulle.visible and selection.get("role", "") == role and selection.get("i", -1) == i):
		bulle.visible = false   # case vide, ou la même carte touchée une deuxième fois : on referme
		selection = {}
		rafraichir()
		return
	var carte: Dictionary = cartes[i]
	var d: Dictionary = defs[carte["id"]]
	var valeurs: Dictionary = duel.camps[camp]["cartes"][i]["effets"] if duel != null else Cartes.valeurs(d, carte)
	for n in bulle.get_children():
		n.queue_free()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := GrandeCarte.new(d, int(carte["niveau"]), valeurs)
	var hg := minf(get_viewport_rect().size.y * 0.74, 520.0)   # grande, pour profiter de l'illustration
	g.custom_minimum_size = Vector2(hg * 0.81, hg)
	var marge_g := MarginContainer.new()   # le cadre illustré de la carte déborde un peu de sa case
	for cote in ["left", "top", "right", "bottom"]:
		marge_g.add_theme_constant_override("margin_" + cote, 14)
	marge_g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge_g.add_child(g)
	h.add_child(marge_g)
	var l := Label.new()
	var tb := Cartes.texte_bonus(carte)
	l.text = "%s — niveau %d\n%s\n%s\n\n%s%s" % [d["nom"], carte["niveau"], Cartes.texte_types(d), Cartes.texte_familles(d),
		Cartes.resume(d, int(carte["niveau"])), ("\n\nBonus acquis : " + tb) if tb != "" else ""]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(320, 0)
	l.add_theme_font_size_override("font_size", 19)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	bulle.add_child(h)
	move_child(voile_detail, -1)
	move_child(bulle, -1)
	bulle.reset_size()
	# au centre de l'écran, sur un fond grisé ; toucher n'importe où la referme
	(func():
		bulle.reset_size()
		bulle.position = (get_viewport_rect().size - bulle.size) / 2.0).call_deferred()
	bulle.visible = true
	bulle_temps = INF
	if _mode_b() and etat_b == "placement" and role == "joueur" and (duel as DuelMelee).placements[0].has(i):
		file_sel = i
		file_action.queue_redraw()
	if duel == null:
		selection = {"grille": "reserve" if role == "reserve" else "plateau", "i": i, "role": role}
		rafraichir()
	Sons.jouer("clic", -8.0, 0.03)


# --- Glisser-déposer -----------------------------------------------------------

func peut_arranger() -> bool:
	return duel == null and inc.phase != "fin"   # hors combat, à tout moment


func _vue_role(role: String) -> VuePlateau:
	return vue_reserve if role == "reserve" else vue_joueur


func appuyer(role: String, c: Vector2i, p: Vector2) -> void:
	if not peut_arranger() or not prise.is_empty():
		return
	appui = {"role": role, "c": c, "p0": p, "t": 0.0}


func glisser(p: Vector2) -> void:
	if not prise.is_empty():
		flottante.vise = p + prise["saisie"]
		_apercu(p)
	elif not appui.is_empty() and p.distance_to(appui["p0"]) > SEUIL_GLISSE:
		_prendre()
		if not prise.is_empty():
			glisser(p)


func relacher(p: Vector2) -> void:
	if not prise.is_empty():
		_deposer(p)
	elif not appui.is_empty():
		var a := appui
		appui = {}
		toucher(a["role"], a["c"])
	appui = {}


## L'appui devient une prise : la carte quitte sa case et flotte sous le doigt.
func _prendre() -> void:
	var role: String = appui["role"]
	var grille := "reserve" if role == "reserve" else "plateau"
	var liste: Array = inc.plateau if grille == "plateau" else inc.reserve
	var i: int = Cartes.occupation(liste, defs).get(appui["c"], -1)
	if i < 0:
		appui["t"] = -INF   # case vide : ce sera un simple toucher
		return
	var v := _vue_role(role)
	var n := v.noeud(i)
	var centre: Vector2 = v.global_position + n.repos
	selection = {}
	bulle.visible = false
	prise = {"grille": grille, "i": i, "saisie": centre - (appui["p0"] as Vector2), "role": role}
	appui = {}
	flottante = NoeudCarte.new()
	flottante.regler(n.def, n.niveau, Vector2i.ZERO, n.taille_case)
	flottante.cases = n.cases
	flottante.valeurs = n.valeurs
	flottante.position = centre
	flottante.vise = centre
	flottante.flotte = true
	couche_prise.add_child(flottante)
	Sons.jouer("carte", -3.0)
	message = ""
	rafraichir()


## Où tomberait la carte si on la lâchait en `p` : {vue, role, ancre, cible, ok, echange}.
func _destination(p: Vector2) -> Dictionary:
	for v: VuePlateau in [vue_joueur, vue_reserve]:
		if not v.visible:
			continue
		var c_t: float = v.size.x / Cartes.COLONNES
		if not Rect2(v.global_position, v.size).grow(c_t * 0.25).has_point(p):
			continue
		var grille := "reserve" if v == vue_reserve else "plateau"
		var liste: Array = inc.plateau if grille == "plateau" else inc.reserve
		var coin: Vector2 = flottante.vise - flottante.taille() / 2.0 - v.global_position
		var ancre := Vector2i(roundi(coin.x / c_t), roundi(coin.y / c_t))
		var sous := Vector2i(floori((p.x - v.global_position.x) / c_t), floori((p.y - v.global_position.y) / c_t))
		var cible: int = Cartes.occupation(liste, defs).get(sous, -1)
		if cible >= 0 and grille == prise["grille"] and cible == prise["i"]:
			cible = -1
		var src: Array = inc.plateau if prise["grille"] == "plateau" else inc.reserve
		var moi: Dictionary = src[prise["i"]]
		var res := {"vue": v, "grille": grille, "ancre": ancre, "cible": cible, "ok": false, "echange": false}
		if cible >= 0:
			var t: Dictionary = liste[cible]
			res["ancre"] = t["ancre"]
			var fusion: bool = t["id"] == moi["id"] and t["niveau"] == moi["niveau"] and int(moi["niveau"]) < Incursion.NIVEAU_MAX
			res["echange"] = not fusion and defs[t["id"]]["forme"] == defs[moi["id"]]["forme"]
			res["ok"] = fusion or res["echange"]
		else:
			var sauf: int = prise["i"] if grille == prise["grille"] else -1
			res["ok"] = Cartes.peut_placer(liste, defs, moi["id"], ancre, sauf,
				inc.zone_plateau() if grille == "plateau" else Cartes.GRILLE)
		return res
	return {}


func _apercu(p: Vector2) -> void:
	var d := _destination(p)
	couche_prise.cellules = []
	if d.is_empty():
		couche_prise.dans_onglet = onglet.visible and prise["grille"] == "plateau" and onglet.get_global_rect().has_point(p)
		return
	couche_prise.dans_onglet = false
	var v: VuePlateau = d["vue"]
	var c_t := v.size.x / Cartes.COLONNES
	var src: Array = inc.plateau if prise["grille"] == "plateau" else inc.reserve
	for q in Cartes.cases(defs[src[prise["i"]]["id"]], d["ancre"]):
		couche_prise.cellules.append(Rect2(v.global_position + Vector2(q) * c_t, Vector2.ONE * c_t))
	couche_prise.ok = d["ok"]


func _deposer(p: Vector2) -> void:
	var d := _destination(p)
	var reussi := false
	if d.is_empty():
		if couche_prise.dans_onglet:
			reussi = inc.ranger(prise["i"])
			if not reussi:
				message = "La réserve est pleine."
	elif d["cible"] >= 0:
		reussi = inc.deplacer_carte(prise["grille"], prise["i"], d["grille"], d["ancre"])   # fusion
		if not reussi and d["echange"]:
			reussi = inc.echanger(prise["grille"], prise["i"], d["grille"], d["cible"])
		if not reussi:
			message = "Ces deux cartes n'ont pas la même taille : impossible de les échanger."
	else:
		reussi = inc.deplacer_carte(prise["grille"], prise["i"], d["grille"], d["ancre"])
		if not reussi:
			message = "La carte ne rentre pas là."
	couche_prise.cellules = []
	couche_prise.dans_onglet = false
	var f := flottante
	flottante = null
	if reussi:
		Sons.jouer("carte", -2.0)
		f.queue_free()
		prise = {}
	else:
		# la carte retourne à sa place avant de s'y reposer
		var v := _vue_role(prise["role"])
		var n := v.noeud(prise["i"])
		var retour: Vector2 = v.global_position + n.repos
		f.flotte = false
		var tw := f.create_tween()
		tw.tween_property(f, "position", retour, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(f, "scale", Vector2.ONE, 0.2)
		tw.parallel().tween_property(f, "rotation", 0.0, 0.2)
		tw.parallel().tween_property(f, "skew", 0.0, 0.2)
		tw.tween_callback(func(): f.queue_free(); prise = {}; rafraichir())
		prise = prise.duplicate()
		prise["retour"] = true
		rafraichir()
		return
	rafraichir()


# =============================================================================
## Carte tenue au doigt et aperçu de l'endroit où elle tombera, par-dessus tout.
## Recrutement animé : la carte choisie s'envole, passe au premier plan, puis se pose sur le plateau
## (ou file dans la réserve). Fusion : la recrue et son double s'envolent, se percutent dans un éclair,
## et la carte fusionnée tourne sur elle-même avant de rejoindre la place du double.
## `depart` : rectangle de la carte dans le choix (coordonnées globales). Appelle `action` (le vrai recrutement).
func lancer_recrue(option: Dictionary, depart: Rect2, action: Callable) -> void:
	var id: String = option["id"]
	var n := int(option.get("niveau", 1))
	var r := {"id": id, "n": n, "fusion": false, "depart": depart, "t": 0.0, "grille": "", "i": -1, "pose": false}
	var ex: Dictionary = inc.exemplaire(id, n)
	if option.get("fusion", false) and not ex.is_empty():
		r["fusion"] = true
		r["grille"] = ex["grille"]
		r["i"] = ex["i"]
		r["depart_double"] = rect_carte(ex["grille"], ex["i"])
		r["valeurs_double"] = Cartes.valeurs(defs[id], ex["carte"])
	var avant_p := inc.plateau.size()
	var avant_r := inc.reserve.size()
	recrue = r   # posée avant l'action, pour que le plateau cache déjà la carte en se reconstruisant
	if not r["fusion"]:
		r["grille"] = "plateau"
		r["i"] = avant_p
	action.call()
	if not r["fusion"]:
		if inc.plateau.size() > avant_p:
			r["grille"] = "plateau"
			r["i"] = inc.plateau.size() - 1
		elif inc.reserve.size() > avant_r:
			r["grille"] = "reserve"
			r["i"] = inc.reserve.size() - 1
		else:   # plus de place : la carte tombe et disparaît
			r["grille"] = ""
			r["i"] = -1
	couche_recrue.mouse_filter = Control.MOUSE_FILTER_STOP   # pas de manipulation pendant le vol
	Sons.jouer("recrue", -4.0)


func recrue_cachee(grille: String, i: int) -> bool:
	return not recrue.is_empty() and not recrue["pose"] and recrue["grille"] == grille and recrue["i"] == i


## Rectangle d'une carte possédée, en coordonnées globales (l'onglet de la réserve si elle est fermée).
func rect_carte(grille: String, i: int) -> Rect2:
	var v: VuePlateau = vue_reserve if grille == "reserve" else vue_joueur
	if not v.visible or not v.is_visible_in_tree():
		return onglet.get_global_rect()
	var n := v.noeud(i)
	if n == null:
		return onglet.get_global_rect() if grille == "reserve" else v.get_global_rect()
	var g := v.get_global_transform()
	var t := n.taille() * g.get_scale()
	return Rect2(g * n.repos - t / 2.0, t)


func _avancer_recrue(delta: float) -> void:
	if recrue.is_empty():
		return
	recrue["t"] += delta
	var t: float = recrue["t"]
	var pose_a: float = CoucheRecrue.FIN_FUSION if recrue["fusion"] else CoucheRecrue.FIN_RECRUE
	if recrue["fusion"] and not recrue.has("eclair") and t >= CoucheRecrue.RAPPROCHE:
		recrue["eclair"] = true
		Sons.jouer("fusion")
		Input.vibrate_handheld(25)
		_montrer_annonce()
	if not recrue["pose"] and t >= pose_a:
		recrue["pose"] = true
		if recrue["grille"] != "":
			var v: VuePlateau = vue_reserve if recrue["grille"] == "reserve" else vue_joueur
			var n := v.noeud(recrue["i"]) if v.visible else null
			if n != null:   # la carte se pose : petit tassement et secousse du plateau
				n.self_modulate.a = 1.0
				n.modulate.a = 1.0
				n.scale = Vector2(1.12, 1.12)
				var tw := n.create_tween()
				tw.tween_property(n, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				v.secouer(0.12)
			Sons.jouer("carte", -2.0)
	couche_recrue.queue_redraw()
	if t >= pose_a + 0.05:
		recrue = {}
		couche_recrue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		couche_recrue.queue_redraw()


class CouchePrise extends Control:
	var ecran
	var cellules: Array = []
	var ok := true
	var dans_onglet := false

	func _draw() -> void:
		var c := Color(0.45, 0.95, 0.45) if ok else Color(1, 0.35, 0.3)
		for r in cellules:
			draw_rect(r.grow(-3), Color(c, 0.18))
			draw_rect(r.grow(-3), Color(c, 0.85), false, 3.0)
		if dans_onglet:
			draw_rect(ecran.onglet.get_global_rect().grow(4), Color(0.45, 0.95, 0.45, 0.85), false, 3.0)


# =============================================================================
## Décor de la zone.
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
		if ecran.inc != null and ecran.inc.phase == "fin" and ecran.inc.issue == "abri":
			zone = 0   # retour à l'abri : le refuge au coin du feu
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
			draw_circle(size * Vector2(0.25, 0.55), 330 - i * 28, c)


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
## Un plateau 3x3 encadré de bois : celui du joueur, de l'adversaire, ou la réserve.
## Joueur et adversaire ont un portrait au coin haut extérieur et une barre de vie verte.
class VuePlateau extends Control:
	const PORTRAIT := 74.0
	var ecran
	var role := "joueur"            # joueur, adverse, reserve
	var secousse := 0.0
	var noeuds: Array = []          # un NoeudCarte par carte, dans l'ordre de _cartes()
	var cles: Array = []            # identité de chaque carte affichée, pour détecter une nouvelle venue
	var pv_fantome := -1.0          # PV affichés en rouge clair, qui rattrapent les vrais PV après un coup
	var attente_fantome := 0.0
	var flash_barre := 0.0
	var pieces_flash := 0.0   # un gain ou une dépense de pièces fait grossir le rouage un instant
	var calque_chiffres := Node2D.new()   # chiffres des cartes, par-dessus toutes les cartes du plateau
	var calque_rebord := Node2D.new()     # ombre du rebord du cadre, projetée sur les cartes
	var calque_entracte := Node2D.new()   # entre les manches : cartes du joueur dorées et numérotées
	var leve := false                     # entracte : les cartes du joueur sont soulevées au-dessus du voile gris
	var decalage := Vector2.ZERO          # décalage de la secousse, partagé avec le calque du rebord
	var appui_combat := Vector2(-9999, -9999)   # où le doigt s'est posé en combat
	var zone_vue := Vector2i(-1, -1)      # partie ouverte au dernier tick, pour voir des cases se débloquer
	var debloquees := {}                  # case -> temps depuis son déblocage (les planches tombent)

	func _init(e, r: String) -> void:
		ecran = e
		role = r
		calque_chiffres.draw.connect(_dessiner_chiffres)
		calque_entracte.draw.connect(_dessiner_entracte)
		add_child(calque_rebord)
		add_child(calque_chiffres)
		add_child(calque_entracte)

	func _dessiner_chiffres() -> void:
		for n in noeuds:
			n.chiffres(calque_chiffres)
		_dessiner_plaques_clouees()
		if role == "joueur" and ecran.duel == null and ecran.inc != null:
			_dessiner_motifs()

	## Pendant la manche, une carte qui a agi garde sa plaque clouée au milieu de son bord du bas.
	func _dessiner_plaques_clouees() -> void:
		if role == "reserve" or not ecran._mode_b() or ecran.etat_b != "resolution":
			return
		var d: DuelMelee = ecran.duel as DuelMelee
		var k := _camp()
		var adverse: String = ecran.inc.adverse if ecran.inc != null else ""
		for i in d.camps[k]["cartes"].size():
			var c: Dictionary = d.camps[k]["cartes"][i]
			if not c["agi"] or c["mort"] or i >= noeuds.size():
				continue
			var r := plaque_clouee(i)
			calque_chiffres.draw_set_transform(r.get_center(), -0.05 if i % 2 == 0 else 0.04, Vector2.ONE)
			FileAction.dessiner_plaque(calque_chiffres, r.size, ecran.defs[c["id"]], k == 0, true, adverse)
			calque_chiffres.draw_set_transform_matrix(Transform2D.IDENTITY)

	## Où se cloue la plaque d'une carte (repère de la vue) : en bas, à gauche de la pastille de PV.
	func plaque_clouee(i: int) -> Rect2:
		var n := noeud(i)
		if n == null:
			return Rect2(Vector2(-55, -13), Vector2(110, 26))
		var t := n.taille()
		var c_t := size.x / Cartes.COLONNES
		var cell := Rect2(Vector2.ZERO, Vector2(c_t, c_t))
		var ray := RenduCarte.rayon_pastille(cell)
		var droite := n.position.x + t.x / 2.0 - RenduCarte.epaisseur_cadre(cell) - ray * 2.1 - 4.0
		var gauche := n.position.x - t.x / 2.0 + 4.0
		var l := clampf(droite - gauche, 40.0, 110.0)
		var h := clampf(l * 0.24, 18.0, 26.0)
		return Rect2(Vector2(droite - l, n.position.y + t.y / 2.0 - 8.0 - h), Vector2(l, h))

	## Entre les manches : le plateau adverse se grise ; les cartes du joueur brillent d'une lueur dorée
	## et portent en grand leur rang dans la file.
	func _dessiner_entracte() -> void:
		var a: float = ecran.entracte
		if a <= 0.0 or role == "reserve" or ecran.duel == null or not ecran._mode_b():
			return
		var ci := calque_entracte
		if role == "adverse":
			return
		var d: DuelMelee = ecran.duel as DuelMelee
		var c_t := size.x / Cartes.COLONNES
		var t := Time.get_ticks_msec() / 1000.0
		var rangs: Dictionary = ecran.rangs_file()
		var police := Donnees.police_chiffres()
		for i in d.camps[0]["cartes"].size():
			var c: Dictionary = d.camps[0]["cartes"][i]
			if c["mort"] or not d.placements[0].has(i):
				continue
			var mini := Vector2(INF, INF)
			var maxi := -Vector2(INF, INF)
			for cs in c["cases"]:
				mini = mini.min(Vector2(cs))
				maxi = maxi.max(Vector2(cs) + Vector2.ONE)
			var r0 := Rect2(mini * c_t, (maxi - mini) * c_t)
			var zm: float = ecran.zoom_entracte()
			ci.draw_set_transform(r0.get_center() + decalage + levee(i, r0.get_center()), ecran.balancement(i), Vector2(zm, zm))
			var r := Rect2(-r0.size / 2.0, r0.size).grow(-2)
			var choisie: bool = ecran.file_sel == i
			var pulse := 0.65 + 0.35 * sin(t * 3.0 + i)
			var or_ := Color(1.0, 0.95, 0.75) if choisie else Color(1.0, 0.78, 0.25)
			for g in 4:
				ci.draw_rect(r.grow(1.0 + g * 3.0), Color(or_.r, or_.g, or_.b, (0.55 - g * 0.12) * a * pulse), false, 3.0)
			ci.draw_rect(r, Color(1, 0.85, 0.4, 0.1 * a * pulse))
			var n: int = rangs.get(Vector2i(0, i), 0)
			if n <= 0:
				ci.draw_set_transform_matrix(Transform2D.IDENTITY)
				continue
			var taille := int(minf(r.size.x, r.size.y) * (0.5 if choisie else 0.42))
			var txt := str(n)
			var ts := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
			var p := r.get_center() + Vector2(-ts.x / 2.0, ts.y * 0.32)
			var col := Color(or_.r, or_.g, or_.b, a)
			ci.draw_string_outline(police, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 12, Color(0, 0, 0, 0.85 * a))
			ci.draw_string(police, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, col)
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)

	## Entracte : décalage d'une carte du joueur soulevée (flottement, et un peu écartée du centre du plateau
	## pour laisser la place au grossissement).
	func levee(i: int, centre: Vector2) -> Vector2:
		return ecran.flottement(i) + ecartement(centre)

	## Entracte : les cartes s'écartent assez pour que, grossies, elles ne se touchent plus ;
	## tout le groupe glisse à droite pour ne pas sortir de l'écran (la file se décale d'autant).
	func ecartement(centre: Vector2) -> Vector2:
		var a := ease(ecran.entracte, 0.5)
		return ((centre - size / 2.0) * ECARTEMENT + Vector2(ecran.glissement_entracte(), 0)) * a

	## Motifs de légendaires réalisés : les cases du motif brillent, en attendant l'invocation.
	func _dessiner_motifs() -> void:
		var c_t := size.x / Cartes.COLONNES
		var t := Time.get_ticks_msec() / 1000.0
		var a := 0.55 + 0.35 * sin(t * 3.0)
		for m in ecran.inc.motifs_realises():
			if ecran.legendaire_masquee(m["id"]):
				continue
			for e in Cartes.motif(ecran.defs[m["id"]]):
				var c: Vector2i = m["ancre"] + e["case"]
				var r := Rect2(Vector2(c) * c_t + Vector2(2, 2), Vector2.ONE * (c_t - 4))
				calque_chiffres.draw_rect(r, Color(0.6, 0.85, 1.0, a), false, 3.0)
				calque_chiffres.draw_rect(r.grow(3), Color(0.6, 0.85, 1.0, a * 0.4), false, 3.0)

	func secouer(d: float) -> void:
		secousse = maxf(secousse, d)

	func tick(delta: float) -> void:
		if secousse > 0.0:
			secousse = maxf(0.0, secousse - delta)
		flash_barre = maxf(0.0, flash_barre - delta * 4.0)
		pieces_flash = maxf(0.0, pieces_flash - delta * 3.0)
		# barre « fantôme » : reste un instant, puis fond vers les vrais PV
		var pv := _pv()
		if pv_fantome < pv:
			pv_fantome = pv
		elif attente_fantome > 0.0:
			attente_fantome -= delta
		else:
			pv_fantome = maxf(pv, pv_fantome - delta * maxf(30.0, (pv_fantome - pv) * 3.0))
		var zn := _zone()
		if zone_vue.x >= 0 and zn != zone_vue:
			for y in Cartes.RANGEES:
				for x in Cartes.COLONNES:
					var k := Vector2i(x, y)
					if Cartes.dans_grille(k, zn) and not Cartes.dans_grille(k, zone_vue):
						debloquees[k] = 0.0
			if not debloquees.is_empty():
				Sons.jouer("deblocage")
				secouer(0.15)
		zone_vue = zn
		for k in debloquees.keys():
			debloquees[k] += delta
			if debloquees[k] > 1.0:
				debloquees.erase(k)
		_synchroniser()
		for n in noeuds:
			n.tick(delta)
		queue_redraw()
		calque_rebord.queue_redraw()
		calque_chiffres.queue_redraw()
		calque_entracte.queue_redraw()

	func _pv() -> float:
		if role == "reserve":
			return 0.0
		if ecran.duel != null:
			return float(ecran.duel.camps[_camp()]["pv"])
		return float(ecran.inc.pv_combat())

	## Coup reçu : la barre de vie clignote et garde un instant les PV perdus en rouge clair.
	func coup_recu() -> void:
		flash_barre = 1.0
		attente_fantome = 0.35

	## Un nœud par carte, réglé sur l'état du moment (plateau, réserve ou combat).
	func _synchroniser() -> void:
		var cartes := _cartes()
		while noeuds.size() < cartes.size():
			var n := NoeudCarte.new()
			n.chiffres_dedans = false
			add_child(n)
			move_child(calque_rebord, -1)
			move_child(calque_chiffres, -1)
			move_child(calque_entracte, -1)
			noeuds.append(n)
			cles.append("")
		while noeuds.size() > cartes.size():
			noeuds.pop_back().queue_free()
			cles.pop_back()
		var c_t := size.x / Cartes.COLONNES
		var o := Vector2.ZERO
		if secousse > 0.0:
			o = Vector2(randf_range(-6, 6), randf_range(-4, 4)) * (secousse / 0.35)
		var grille := "reserve" if role == "reserve" else "plateau"
		for i in cartes.size():
			var c: Dictionary = cartes[i]
			var d: Dictionary = ecran.defs[c["id"]]
			var n: NoeudCarte = noeuds[i]
			n.regler(d, int(c["niveau"]), c["ancre"], c_t)
			n.valeurs = Cartes.valeurs(d, c)
			n.progression = -1.0
			n.flash = 0.0
			n.etat = {}
			if ecran.duel != null and role != "reserve":
				var etat: Dictionary = ecran.duel.camps[_camp()]["cartes"][i]
				n.progression = etat["temps"] / etat["recharge"] if etat["recharge"] > 0.0 else 0.0
				if etat.has("pv_max"):   # combat B : pas de recharge, des PV
					n.progression = -1.0
				n.flash = etat["flash"]
				n.valeurs = etat["effets"]
				n.etat = etat
			n.selectionnee = role != "adverse" and ecran.selection.get("grille", "") == grille and ecran.selection.get("i", -1) == i
			var tenue: bool = ecran.duel == null and ecran.prise.get("grille", "") == grille and ecran.prise.get("i", -1) == i
			n.self_modulate.a = (0.0 if ecran.prise.has("retour") else 0.25) if tenue else 1.0
			if ecran.recrue_cachee(grille, i):   # recrue en vol : elle n'apparaît qu'en se posant
				n.self_modulate.a = 0.0
			if n.etat.get("mort", false):   # K.O. : la carte s'efface et quitte le plateau
				n.fondu = maxf(0.0, n.fondu - get_process_delta_time() * 1.6)
				n.self_modulate.a = n.fondu
				n.visible = n.fondu > 0.0
			else:
				n.fondu = 1.0
				n.visible = true
			# les chiffres (calque du plateau) restent au-dessus, même de la carte surlignée ; une carte qui
			# charge passe au-dessus de tout, plateau adverse et file d'action compris
			n.z_index = Z_LEVE + 3 if n.en_charge else 0
			n.placer(o)
			if role == "joueur" and ecran.entracte > 0.0 and ecran.duel != null:
				n.position += levee(i, n.repos)
				var zm: float = ecran.zoom_entracte()
				n.scale = Vector2(zm, zm)
				n.rotation = ecran.balancement(i)
				n.z_index = Z_LEVE
				leve = true
			var cle := "%s/%d/%s" % [c["id"], int(c["niveau"]), str(c["ancre"])]
			if cles[i] != cle:
				if cles[i] != "" or ecran.duel == null:
					n.apparaitre()
				cles[i] = cle
		# calques des chiffres et des lueurs : au-dessus du voile gris avec les cartes du joueur
		var z := Z_LEVE if leve else 0
		calque_chiffres.z_index = z
		calque_entracte.z_index = z
		if leve and not (role == "joueur" and ecran.entracte > 0.0 and ecran.duel != null):
			leve = false   # fin de l'entracte : les cartes reprennent leur taille
			for n in noeuds:
				n.scale = Vector2.ONE
				n.rotation = 0.0
				n.z_index = 0

	## Le nœud de la carte i (null si elle n'est pas affichée).
	func noeud(i: int) -> NoeudCarte:
		_synchroniser()
		return noeuds[i] if i >= 0 and i < noeuds.size() else null

	## Centre de la barre de vie, dans les coordonnées du plateau.
	func point_barre() -> Vector2:
		var b := size.x
		var y := -CADRE - 14
		return Vector2(b * 0.55, y) if _camp() == 0 else Vector2(b * 0.45, y)

	func _camp() -> int:
		return 1 if role == "adverse" else 0

	## Petit rouage de cuivre (réserve de pièces de récupération).
	func _rouage(c: Vector2, r: float) -> void:
		var cuivre := Color(0.78, 0.55, 0.25)
		for n in 8:
			var a := TAU * n / 8.0 + Time.get_ticks_msec() / 4000.0
			var d := Vector2(cos(a), sin(a))
			var p := d.orthogonal() * r * 0.22
			draw_colored_polygon(PackedVector2Array([c + d * r * 0.7 - p, c + d * r * 1.25 - p * 0.8,
				c + d * r * 1.25 + p * 0.8, c + d * r * 0.7 + p]), cuivre.darkened(0.15))
		draw_circle(c, r, cuivre)
		draw_arc(c, r, 0, TAU, 24, Color(0.25, 0.15, 0.05), 1.5)
		draw_circle(c, r * 0.38, Color(0.2, 0.12, 0.05))

	func _cartes() -> Array:
		if role == "reserve":
			return ecran.inc.reserve
		if ecran.duel != null:
			return ecran.duel.camps[_camp()]["plateau"]
		return ecran.inc.plateau if role == "joueur" else []

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var b := size.x
		var c_t := b / Cartes.COLONNES
		var o := Vector2.ZERO
		if secousse > 0.0:
			o = Vector2(randf_range(-6, 6), randf_range(-4, 4)) * (secousse / 0.35)
		decalage = o
		draw_rect(Rect2(o, size), Color(0.05, 0.04, 0.03, 0.85))
		var graines := {"joueur": 11, "adverse": 18, "reserve": 31}
		var faction := ""
		if ecran.inc != null:
			faction = ecran.inc.adverse if role == "adverse" else ecran.inc.faction
		CadreBois.dessiner(self, Rect2(o, size), graines[role], 24.0, faction)
		var zone := _zone()
		for y in Cartes.RANGEES:
			for x in Cartes.COLONNES:
				var r := Rect2(o + Vector2(x, y) * c_t + Vector2(2, 2), Vector2.ONE * (c_t - 4))
				if Cartes.dans_grille(Vector2i(x, y), zone):
					_dalle(r, x, y, Color(0.78, 0.78, 0.78))
				else:
					_case_fermee(r, police, x, y)
		for k: Vector2i in debloquees:   # cases qui viennent de s'ouvrir : la barricade saute et tombe, par-dessus
			_barricade(Rect2(o + Vector2(k) * c_t + Vector2(2, 2), Vector2.ONE * (c_t - 4)), debloquees[k], k.x)
		# entre les manches, les cartes du joueur se soulèvent : leur ombre reste sur le plateau
		if role == "joueur" and ecran.entracte > 0.0 and ecran._mode_b():
			var a: float = ease(ecran.entracte, 0.5)
			for c in ecran.duel.camps[0]["cartes"]:
				if c.get("mort", false):
					continue
				var centre := Vector2.ZERO
				for cs in c.get("cases", []):
					centre += (Vector2(cs) + Vector2(0.5, 0.5)) * c_t
				centre /= maxf(1.0, c.get("cases", []).size())
				var ec := ecartement(centre) + Vector2(24, 22) * a
				for cs in c.get("cases", []):
					draw_rect(Rect2(o + Vector2(cs) * c_t + ec, Vector2.ONE * c_t), Color(0, 0, 0, 0.5 * a))
		# les cartes sont des nœuds enfants (NoeudCarte), dessinés par-dessus
		if role == "reserve":
			draw_string(police, Vector2(0, -CADRE - 14), "Réserve", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.85, 0.6))
		else:
			_portrait_et_vie(police, b)
		_dessiner_aide_b(police, b)

	## Combat B : aide sous son plateau (glissement en placement, ordre armé en résolution).
	func _dessiner_aide_b(police: Font, b: float) -> void:
		if role != "joueur" or not ecran._mode_b() or ecran.duel.fini:
			return
		var d: DuelMelee = ecran.duel as DuelMelee
		var texte := ""
		var couleur := Color(0.9, 0.82, 0.65)
		if ecran.etat_b == "placement":
			texte = "↔ ↕  Glisse une rangée ou une colonne de ton plateau (%d)" % d.glissements_restants[0] \
				if d.glissements_restants[0] > 0 else "Glissement fait pour cette manche"
		elif ecran.ordre_arme:
			texte = "%s : touche une de tes cartes qui n'a pas encore agi" % DuelMelee.NOMS_ORDRES[d.ordre_du_camp(0)]
			couleur = Color(1, 0.85, 0.4)
		if texte != "":
			draw_string(police, Vector2(0, size.y + CADRE + 26), texte, HORIZONTAL_ALIGNMENT_CENTER, b, 17, couleur)

	## Portrait au coin haut extérieur + barre de vie verte posée sur le bord haut du cadre.
	## Rainure du boîtier de barre de vie (ui/barre_vie.png) et ouverture du cadre de portrait (ui/cadre_portrait.png).
	const BARRE_RAINURE := Rect2(132, 74, 760, 64)
	const PORTRAIT_TROU := Rect2(168, 144, 584, 600)

	## Couleur de la jauge selon la vie : vert, jaune vers la moitié, rouge sous le quart.
	static func couleur_vie(f: float) -> Color:
		var vert := Color(0.3, 0.72, 0.22)
		var jaune := Color(0.9, 0.76, 0.2)
		var rouge := Color(0.86, 0.22, 0.15)
		if f >= 0.5:
			return jaune.lerp(vert, (f - 0.5) / 0.5)
		return rouge.lerp(jaune, clampf((f - 0.2) / 0.3, 0.0, 1.0))

	## Jauge de vie en relief : dégradé vertical, reflet sur le dessus, ombre contre la rainure, graduations
	## (tous les 10 PV, plus marquées tous les 50 ; tous les 25/100 pour les grosses réserves) ; elle palpite
	## quand il reste moins d'un quart de la vie.
	func _jauge(barre: Rect2, plein: Rect2, f: float, pv_max: float) -> void:
		var c := couleur_vie(f)
		if f < 0.25 and f > 0.0:
			c = c.lightened(0.1 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)))
		var h := plein.size.y
		var bandes := 8
		for j in bandes:   # du haut (clair) vers le bas (sombre)
			var t := float(j) / (bandes - 1)
			var cj := c.lightened(0.28 * (1.0 - t / 0.45)) if t < 0.45 else c.darkened(0.45 * (t - 0.45) / 0.55)
			draw_rect(Rect2(plein.position + Vector2(0, h * j / bandes), Vector2(plein.size.x, h / bandes + 0.5)), cj)
		if plein.size.x > 4.0:   # reflet brillant, un peu en retrait des bouts
			draw_rect(Rect2(plein.position + Vector2(2, h * 0.12), Vector2(plein.size.x - 4, h * 0.14)), Color(1, 1, 1, 0.28))
		# graduations, sur toute la rainure (pleine ou vide)
		var pas := 10.0 if pv_max <= 200.0 else 25.0
		var fort := 50.0 if pv_max <= 200.0 else 100.0
		var v := pas
		while v < pv_max - 0.5:
			var x := barre.position.x + barre.size.x * v / pv_max
			if _camp() == 1:
				x = barre.end.x - barre.size.x * v / pv_max
			var marque := is_zero_approx(fmod(v, fort))
			var hm := h if marque else h * 0.45
			draw_line(Vector2(x, barre.end.y - hm), Vector2(x, barre.end.y), Color(0, 0, 0, 0.5 if marque else 0.32), 2.0 if marque else 1.0)
			v += pas
		# ombre intérieure contre le bois de la rainure
		draw_rect(Rect2(barre.position, Vector2(barre.size.x, 3)), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(barre.position + Vector2(0, h - 2), Vector2(barre.size.x, 2)), Color(0, 0, 0, 0.35))

	## Image étirée en largeur : les deux bouts (`bout` pixels de l'image) gardent leurs proportions.
	func _trois_morceaux(tex: Texture2D, r: Rect2, bout: float) -> void:
		var k := r.size.y / tex.get_height()
		var w := tex.get_width()
		var bd := minf(bout * k, r.size.x / 2.0)
		draw_texture_rect_region(tex, Rect2(r.position, Vector2(bd, r.size.y)), Rect2(0, 0, bout, tex.get_height()))
		draw_texture_rect_region(tex, Rect2(r.position + Vector2(bd, 0), Vector2(r.size.x - 2.0 * bd, r.size.y)),
			Rect2(bout, 0, w - 2.0 * bout, tex.get_height()))
		draw_texture_rect_region(tex, Rect2(Vector2(r.end.x - bd, r.position.y), Vector2(bd, r.size.y)),
			Rect2(w - bout, 0, bout, tex.get_height()))

	func _portrait_et_vie(police: Font, b: float) -> void:
		var k := _camp()
		var pv := float(ecran.inc.pv_combat())
		var pv_max := pv
		var bouclier := 0.0
		var poison := 0.0
		var brulure := 0.0
		if ecran.duel != null:
			var cp: Dictionary = ecran.duel.camps[k]
			pv = cp["pv"]
			pv_max = cp["pv_max"]
			bouclier = cp["bouclier"]
			poison = cp["poison"]
			brulure = cp.get("brulure", 0.0)
		var y := -CADRE - PORTRAIT + 10
		# le cadre illustré du portrait est épais : le portrait rentre un peu pour qu'il tienne dans l'écran
		var rentre := 22.0 if Donnees.texture("ui/cadre_portrait.png") != null else 0.0
		var portrait := Rect2(Vector2(-CADRE - 16 + rentre, y + rentre * 0.3), Vector2(PORTRAIT, PORTRAIT)) if k == 0 \
			else Rect2(Vector2(b + CADRE + 16 - PORTRAIT - rentre, y + rentre * 0.3), Vector2(PORTRAIT, PORTRAIT))
		var barre: Rect2
		if k == 0:
			barre = Rect2(Vector2(portrait.end.x + 4, -CADRE - 26), Vector2(b + CADRE - portrait.end.x - 4, 24))
		else:
			barre = Rect2(Vector2(-CADRE, -CADRE - 26), Vector2(portrait.position.x - 4 + CADRE, 24))
		# boîtier illustré (fer et bois) : la barre se loge dans sa rainure, les embouts débordent de chaque côté
		var boitier: Texture2D = Donnees.texture("ui/barre_vie.png")
		if boitier != null:
			var kb := barre.size.y / BARRE_RAINURE.size.y
			var zone_b := Rect2(barre.position - Vector2(0, BARRE_RAINURE.position.y * kb),
				Vector2(barre.size.x, boitier.get_height() * kb))
			var gx := BARRE_RAINURE.position.x * kb
			var dx := (boitier.get_width() - BARRE_RAINURE.end.x) * kb
			barre = Rect2(barre.position + Vector2(gx, 0), Vector2(barre.size.x - gx - dx, barre.size.y))
			_trois_morceaux(boitier, zone_b, 300.0)
		# barre de vie (verte), qui se vide vers l'extérieur pour l'adversaire (symétrie)
		var f := clampf(pv / pv_max, 0.0, 1.0)
		if boitier == null:
			draw_rect(barre.grow(2), Color(0.05, 0.04, 0.03, 0.9))
		draw_rect(barre, Color(0.04, 0.06, 0.03, 0.75))
		var ff := clampf(maxf(pv_fantome, pv) / pv_max, 0.0, 1.0)
		var fantome := Rect2(barre.position, Vector2(barre.size.x * ff, barre.size.y))
		if k == 1:
			fantome = Rect2(Vector2(barre.end.x - barre.size.x * ff, barre.position.y), Vector2(barre.size.x * ff, barre.size.y))
		draw_rect(fantome, Color(0.95, 0.45, 0.35))
		var plein := Rect2(barre.position, Vector2(barre.size.x * f, barre.size.y))
		if k == 1:
			plein = Rect2(Vector2(barre.end.x - barre.size.x * f, barre.position.y), Vector2(barre.size.x * f, barre.size.y))
		_jauge(barre, plein, f, pv_max)
		if flash_barre > 0.0:
			draw_rect(barre.grow(2), Color(1, 1, 1, 0.55 * flash_barre))
		if bouclier > 0:
			var bl := minf(barre.size.x, barre.size.x * bouclier / pv_max)
			var rb := Rect2(barre.position, Vector2(bl, 7)) if k == 0 \
				else Rect2(Vector2(barre.end.x - bl, barre.position.y), Vector2(bl, 7))
			draw_rect(rb, Color(0.6, 0.78, 1))
		if boitier == null:
			draw_rect(barre, Color(0, 0, 0, 0.9), false, 2.0)
		draw_string_outline(police, barre.position + Vector2(8, 18), "%d / %d" % [maxf(0, pv), pv_max],
				HORIZONTAL_ALIGNMENT_LEFT if k == 0 else HORIZONTAL_ALIGNMENT_RIGHT, barre.size.x - 16, 16, 4, Color(0, 0, 0, 0.8))
		draw_string(police, barre.position + Vector2(8, 18), "%d / %d" % [maxf(0, pv), pv_max],
				HORIZONTAL_ALIGNMENT_LEFT if k == 0 else HORIZONTAL_ALIGNMENT_RIGHT, barre.size.x - 16, 16, Color.WHITE)
		# bouclier et poison
		var x := barre.position.x + 110 if k == 0 else barre.end.x - 130
		if bouclier > 0:
			RenduCarte.icone(self, Vector2(x, barre.position.y + 12), "bouclier", 9)
			draw_string(police, Vector2(x + 12, barre.position.y + 18), str(roundi(bouclier)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
			x += 60 if k == 0 else -60
		if poison > 0:
			RenduCarte.icone(self, Vector2(x, barre.position.y + 12), "poison", 9)
			draw_string(police, Vector2(x + 12, barre.position.y + 18), str(roundi(poison)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
			x += 60 if k == 0 else -60
		if brulure > 0:
			RenduCarte.icone(self, Vector2(x, barre.position.y + 12), "brulure", 9)
			draw_string(police, Vector2(x + 12, barre.position.y + 18), str(roundi(brulure)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		# pièces de récupération en réserve : un rouage sous la barre, qui grossit un instant à chaque gain ou dépense
		var pieces := float(ecran.duel.camps[k].get("pieces", 0.0)) if ecran.duel != null else 0.0
		if pieces > 0.0 or pieces_flash > 0.0:
			var gx2 := barre.position.x + 18 if k == 0 else barre.end.x - 18
			var centre := Vector2(gx2, barre.end.y + 20)
			var rr := 11.0 * (1.0 + 0.35 * pieces_flash)
			_rouage(centre, rr)
			var txt := "%d pièce%s" % [roundi(pieces), "s" if roundi(pieces) > 1 else ""]
			var px := centre.x + rr + 6 if k == 0 else centre.x - rr - 6 - police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string_outline(police, Vector2(px, centre.y + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.85))
			draw_string(police, Vector2(px, centre.y + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.98, 0.8, 0.4))
		# nom dans la barre, du côté opposé aux PV
		var nom := "Toi" if k == 0 else ("Monstres" if ecran.duel_pve else "Adversaire")
		var al := HORIZONTAL_ALIGNMENT_RIGHT if k == 0 else HORIZONTAL_ALIGNMENT_LEFT
		draw_string_outline(police, barre.position + Vector2(8, 18), nom, al, barre.size.x - 16, 17, 4, Color(0, 0, 0, 0.8))
		draw_string(police, barre.position + Vector2(8, 18), nom, al, barre.size.x - 16, 17, Color(0.98, 0.94, 0.85))
		# portrait
		var tex: Texture2D = _image_portrait(k)
		draw_rect(portrait.grow(3), Color(0.08, 0.05, 0.03))
		if tex != null:
			var cote: float = tex.get_width()
			draw_texture_rect_region(tex, portrait, Rect2(0, 0, cote, minf(cote, tex.get_height())))
		var cadre_p: Texture2D = Donnees.texture("ui/cadre_portrait.png")
		if cadre_p != null:   # cadre illustré (bois et coins de fer) : son ouverture épouse le portrait
			var kp := (portrait.size.x + 6.0) / PORTRAIT_TROU.size.x
			draw_texture_rect(cadre_p, Rect2(portrait.position - Vector2(3, 3) - PORTRAIT_TROU.position * kp,
				Vector2(cadre_p.get_width(), cadre_p.get_height()) * kp), false)
		else:
			draw_rect(portrait.grow(3), Color(0.55, 0.42, 0.25), false, 3.0)

	func _image_portrait(k: int) -> Texture2D:
		if k == 0:
			var s = Donnees.unite(Donnees.seigneur_de("HR"))
			return Donnees.texture(s.get("image", "")) if s != null else null
		if ecran.duel_pve and ecran.duel != null and not ecran.duel.camps[1]["plateau"].is_empty():
			# monstres : la carte de plus haut niveau du plateau adverse
			var p: Array = ecran.duel.camps[1]["plateau"]
			var meilleure: Dictionary = p[0]
			for c in p:
				if int(c["niveau"]) > int(meilleure["niveau"]):
					meilleure = c
			return Donnees.texture(ecran.defs[meilleure["id"]].get("image", ""))
		var s2 = Donnees.unite(Donnees.seigneur_de("G"))
		return Donnees.texture(s2.get("image", "")) if s2 != null else null

	## Partie ouverte de cette grille (la réserve est toute ouverte).
	func _zone() -> Vector2i:
		if role == "reserve":
			return Cartes.GRILLE
		if role == "adverse":
			return Cartes.zone_niveau(ecran.inc.niveau_adverse())
		return ecran.inc.zone_plateau()

	## Case encore fermée : planches clouées en travers, et le niveau qui l'ouvre.
	## Dalle d'égout sous une case ; tournée d'un quart de tour selon la case, pour casser la répétition.
	func _dalle(r: Rect2, x: int, y: int, teinte: Color) -> void:
		var tex: Texture2D = Donnees.texture("cadre/dalle.png")
		if tex == null:
			draw_rect(r, Color(0.12, 0.11, 0.1, 0.85))
			return
		draw_set_transform(r.get_center(), ((x * 3 + y * 5) % 4) * PI / 2.0, Vector2.ONE)
		draw_texture_rect(tex, Rect2(-r.size / 2.0, r.size), false, teinte)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## Planches clouées en X ; `t` > 0 : elles viennent de sauter (déblocage) et tombent en tournoyant.
	func _barricade(r: Rect2, t := -1.0, x := 0) -> void:
		var tex: Texture2D = Donnees.texture("cadre/barricade.png")
		if tex == null:
			var bois := Color(0.3, 0.21, 0.13, 0.85)
			draw_line(r.position + Vector2(8, 10), r.end - Vector2(8, 10), bois, 7.0)
			draw_line(Vector2(r.end.x - 8, r.position.y + 10), Vector2(r.position.x + 8, r.end.y - 10), bois, 7.0)
			return
		var l := r.size.x * 0.96
		var taille := Vector2(l, l * tex.get_height() / tex.get_width())
		var c := r.get_center()
		var rot := 0.0
		var alpha := 1.0
		if t >= 0.0:
			var sens := 1.0 if x % 2 == 0 else -1.0
			c += Vector2(sens * t * r.size.x * 0.25, -r.size.y * 0.25 * sin(minf(t, 0.3) / 0.3 * PI * 0.5) + t * t * r.size.y * 1.6)
			rot = sens * t * 1.4
			alpha = 1.0 - smoothstep(0.55, 1.0, t)
		draw_set_transform(c, rot, Vector2.ONE)
		draw_texture_rect(tex, Rect2(-taille / 2.0, taille), false, Color(1, 1, 1, alpha))
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _case_fermee(r: Rect2, police: Font, x: int, y: int) -> void:
		_dalle(r, x, y, Color(0.38, 0.36, 0.36))
		_barricade(r)
		if role == "joueur":
			var n := 1
			while n < Cartes.OUVERTURES.size() and not Cartes.dans_grille(Vector2i(x, y), Cartes.zone_niveau(n)):
				n += 1
			# plaque de fer clouée sur les planches, avec le niveau requis
			var p := Rect2(r.get_center() - Vector2(r.size.x * 0.26, 13), Vector2(r.size.x * 0.52, 26))
			draw_rect(Rect2(p.position + Vector2(2, 3), p.size), Color(0, 0, 0, 0.5))
			draw_rect(p, Color(0.2, 0.19, 0.19))
			draw_rect(p, Color(0.5, 0.42, 0.33), false, 2.0)
			for q in [p.position + Vector2(5, 5), Vector2(p.end.x - 5, p.position.y + 5),
					Vector2(p.position.x + 5, p.end.y - 5), p.end - Vector2(5, 5)]:
				draw_circle(q, 2.2, Color(0.62, 0.55, 0.45))
			draw_string(police, Vector2(p.position.x, p.get_center().y + 6), "Niv. %d" % n, HORIZONTAL_ALIGNMENT_CENTER,
				p.size.x, 17, Color(0.92, 0.84, 0.7))

	func _gui_input(event: InputEvent) -> void:
		if ecran.duel != null:   # en combat : toucher une carte montre son détail (ou reçoit l'ordre) ;
			# combat B, en placement, glisser le doigt sur son plateau fait glisser une rangée ou une colonne
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				var c_t0 := size.x / Cartes.COLONNES
				if event.pressed:
					appui_combat = event.position
				elif appui_combat.x > -1000.0:
					var cel := Vector2i(floori(appui_combat.x / c_t0), floori(appui_combat.y / c_t0))
					var dv: Vector2 = event.position - appui_combat
					appui_combat = Vector2(-9999, -9999)
					if role == "joueur" and ecran.etat_b == "placement" and dv.length() > c_t0 * 0.4:
						ecran.glisser_ligne(cel, dv)
					else:
						ecran.toucher_combat(role, cel)
				accept_event()
			return
		if role == "adverse":
			return
		var p: Vector2 = get_global_transform() * (event.position as Vector2) if event is InputEventMouse else Vector2.ZERO
		if event is InputEventMouseMotion:
			ecran.glisser(p)
			accept_event()
			return
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		if not event.pressed:
			ecran.relacher(p)
			accept_event()
			return
		var c_t := size.x / Cartes.COLONNES
		var c := Vector2i(floori(event.position.x / c_t), floori(event.position.y / c_t))
		if Cartes.dans_grille(c):
			if ecran.peut_arranger():
				ecran.appuyer(role, c, p)
			else:
				ecran.toucher(role, c)
		accept_event()



# =============================================================================
## Chiffres qui s'envolent, projectiles et étincelles, par-dessus tout l'écran.
class CoucheEffets extends Control:
	const DUREE := 0.9
	var items: Array = []          # textes flottants
	var traits: Array = []         # projectiles : {de, a, t, d, c, fin}
	var grains: Array = []         # étincelles : {p, v, t, d, c, r}
	var auras: Array = []          # effets posés sur une carte : {g, r, t, d, c}
	const DUREES_AURA := {"bouclier": 0.85, "soin": 0.9, "poison": 0.75, "brulure": 0.8, "emet": 0.45,
		"tic_poison": 0.45, "tic_brulure": 0.45, "impact": 0.28}
	var lumiere: Control   # calque en mode additif : les effets illustrés (fond noir = transparent)

	func _ready() -> void:
		lumiere = Control.new()
		lumiere.set_anchors_preset(Control.PRESET_FULL_RECT)
		lumiere.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lumiere.show_behind_parent = true   # les chiffres restent par-dessus la lumière
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		lumiere.material = mat
		lumiere.draw.connect(func():
			for au in auras:
				_lumiere_aura(au))
		add_child(lumiere)

	## Effet bien visible sur une carte (rectangle à l'écran) : bouclier, soin, poison, brûlure…
	func aura(genre: String, r: Rect2, couleur := Color.WHITE) -> void:
		auras.append({"g": genre, "r": r, "t": 0.0, "d": DUREES_AURA.get(genre, 0.6), "c": couleur, "s": randf() * 10.0})

	## `attente` : délai avant d'apparaître (pour tomber pile à l'impact d'un projectile).
	func ajouter(p: Vector2, texte: String, couleur: Color, taille: int, duree := DUREE, largeur := 120.0,
			attente := 0.0) -> void:
		# Deux textes récents au même endroit se gêneraient : le nouveau se range en dessous.
		for _essai in 4:
			var libre := true
			for it in items:
				if float(it["t"]) < 0.5 and (it["p"] as Vector2).distance_to(p) < 40.0:
					libre = false
					break
			if libre:
				break
			p += Vector2(0, taille + 10)
		items.append({"p": p, "t": -attente, "texte": texte, "c": couleur, "taille": taille, "d": duree, "l": largeur,
			"dx": randf_range(-18, 18)})

	## Projectile de `de` à `a` ; `fin` est appelé à l'impact.
	func tirer(de: Vector2, a: Vector2, couleur: Color, duree: float, fin: Callable) -> void:
		traits.append({"de": de, "a": a, "t": 0.0, "d": duree, "c": couleur, "fin": fin,
			"h": randf_range(-40, -10)})

	func eclats(p: Vector2, couleur: Color, nombre := 10, vitesse := 260.0, montee := false) -> void:
		for i in nombre:
			var v := Vector2.from_angle(randf() * TAU) * randf_range(0.35, 1.0) * vitesse
			if montee:
				v = Vector2(randf_range(-40, 40), -randf_range(60, 160))
			grains.append({"p": p + Vector2(randf_range(-6, 6), randf_range(-6, 6)), "v": v, "t": 0.0,
				"d": randf_range(0.35, 0.7), "c": couleur, "r": randf_range(2.0, 4.5), "monte": montee})

	func tick(delta: float) -> void:
		if items.is_empty() and traits.is_empty() and grains.is_empty() and auras.is_empty():
			return
		for au in auras:
			au["t"] += delta
		auras = auras.filter(func(au): return au["t"] < au["d"])
		if lumiere != null:
			lumiere.queue_redraw()
		for it in items:
			it["t"] += delta
		items = items.filter(func(it): return it["t"] < it["d"])
		var arrives := []
		for tr in traits:
			tr["t"] += delta
			if tr["t"] >= tr["d"]:
				arrives.append(tr)
		traits = traits.filter(func(tr): return tr["t"] < tr["d"])
		for tr in arrives:
			tr["fin"].call()
		for g in grains:
			g["t"] += delta
			g["p"] += g["v"] * delta
			if not g["monte"]:
				g["v"] = g["v"] * 0.9 + Vector2(0, 600) * delta
		grains = grains.filter(func(g): return g["t"] < g["d"])
		queue_redraw()

	func _draw() -> void:
		var police := Donnees.police_chiffres()
		for au in auras:
			_dessiner_aura(au)
		for g in grains:
			var f: float = g["t"] / g["d"]
			var c: Color = g["c"]
			c.a = 1.0 - f
			draw_circle(g["p"], g["r"] * (1.0 - f * 0.5), c)
		for tr in traits:
			var f: float = tr["t"] / tr["d"]
			var c: Color = tr["c"]
			# trajectoire en léger arc, avec une traînée
			for k in 8:
				var g := clampf(f - k * 0.04, 0.0, 1.0)
				var p: Vector2 = (tr["de"] as Vector2).lerp(tr["a"], g) + Vector2(0, tr["h"] * sin(g * PI))
				var cc := c
				cc.a = 0.85 - k * 0.1
				draw_circle(p, 13.0 - k * 1.3, cc)
			var tete: Vector2 = (tr["de"] as Vector2).lerp(tr["a"], f) + Vector2(0, tr["h"] * sin(f * PI))
			var halo := c
			halo.a = 0.35
			draw_circle(tete, 20.0, halo)
			draw_circle(tete, 7.0, Color(1, 1, 0.9, 0.95))
		for it in items:
			if it["t"] < 0.0:
				continue
			var f: float = it["t"] / it["d"]
			var c: Color = it["c"]
			c.a = 1.0 - f * f * f
			# « pop » : le chiffre arrive gros puis se pose, et monte en dérivant
			var ampleur := 0.7 if it["taille"] >= 28 else 0.25
			var pop := 1.0 + ampleur * maxf(0.0, 1.0 - it["t"] / 0.14)
			var taille := int((it["taille"] + 4) * pop)
			var l: float = it["l"]
			var p: Vector2 = it["p"] + Vector2(it["dx"] * f - l / 2.0 * (pop - 1.0), -60 * (1.0 - pow(1.0 - f, 2)))
			if l > 120.0:   # annonce : bandeau sombre derrière le texte
				draw_rect(Rect2(p + Vector2(-10, -taille - 6), Vector2(l * pop + 20, taille + 22)), Color(0, 0, 0, 0.6 * c.a))
			# annonces (VICTOIRE…) en police de titre, chiffres flottants en police de chiffres
			var pol: Font = Donnees.police_titre() if int(it["taille"]) >= 48 else police
			draw_string_outline(pol, p, it["texte"], HORIZONTAL_ALIGNMENT_CENTER, l * pop, taille, 7,
					Color(0.05, 0.02, 0.02, c.a))
			draw_string(pol, p, it["texte"], HORIZONTAL_ALIGNMENT_CENTER, l * pop, taille, c)


	func _dessiner_aura(au: Dictionary) -> void:
		var r: Rect2 = au["r"]
		var f: float = au["t"] / au["d"]
		var c := r.get_center()
		var cote := minf(r.size.x, r.size.y)
		var fin := clampf((1.0 - f) / 0.35, 0.0, 1.0)   # s'efface sur la fin
		match au["g"]:
			"bouclier":
				draw_rect(r, Color(0.45, 0.7, 1, 0.3 * fin))
			"soin":
				draw_rect(r, Color(0.55, 1, 0.6, 0.25 * fin))
			"poison":
				draw_rect(r, Color(0.35, 0.75, 0.1, 0.35 * fin))
			"brulure":
				draw_rect(r, Color(1, 0.45, 0.1, 0.3 * fin))
			"tic_poison", "tic_brulure":
				var col := Color(0.5, 0.85, 0.15) if au["g"] == "tic_poison" else Color(1, 0.5, 0.1)
				draw_rect(r, Color(col, 0.45 * (1.0 - f)))
				draw_rect(r.grow(2.0 + 6.0 * f), Color(col, 0.8 * (1.0 - f)), false, 3.0)
			"emet":
				var col: Color = au["c"]
				draw_rect(r.grow(2.0 + 10.0 * f), Color(col, 0.85 * (1.0 - f)), false, 4.0)
				draw_rect(r, Color(col, 0.3 * (1.0 - f)))

	## Image d'effet (images/vfx/<nom>.png, fond noir) centrée sur `c`, de côté `cote`, teintée et tournée.
	func _vfx(nom: String, c: Vector2, taille: Vector2, teinte: Color, angle := 0.0) -> void:
		var tex: Texture2D = Donnees.texture("vfx/%s.png" % nom)
		if tex == null:
			return
		lumiere.draw_set_transform(c, angle, Vector2.ONE)
		lumiere.draw_texture_rect(tex, Rect2(-taille / 2.0, taille), false, teinte)
		lumiere.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## Partie lumineuse (illustrée) d'un effet posé sur une carte.
	func _lumiere_aura(au: Dictionary) -> void:
		var r: Rect2 = au["r"]
		var f: float = au["t"] / au["d"]
		var c := r.get_center()
		var cote := maxf(r.size.x, r.size.y)
		var fin := clampf((1.0 - f) / 0.35, 0.0, 1.0)
		var debut := clampf(f / 0.15, 0.0, 1.0)
		match au["g"]:
			"bouclier":
				# l'écu s'abat (de grand à la taille de la carte), puis une onde bleue part de lui
				var arrive := clampf(f / 0.22, 0.0, 1.0)
				var e := cote * 1.15 * (1.6 - 0.6 * (1.0 - pow(1.0 - arrive, 3.0)))
				_vfx("ecu", c, Vector2(e, e), Color(1, 1, 1, fin * (0.6 + 0.4 * arrive)))
				if arrive >= 1.0:
					var o := (f - 0.22) / 0.78
					var t_o := cote * (0.8 + 1.4 * o)
					_vfx("onde", c, Vector2(t_o, t_o), Color(0.5, 0.75, 1, 1.0 - o))
			"soin":
				# rayon de lumière qui descend sur la carte, onde verte au pied
				var h := r.size.y * 1.9
				_vfx("soin", Vector2(c.x, r.end.y - h / 2.0 + r.size.y * 0.15), Vector2(h, h), Color(1, 1, 1, fin * debut))
				var t_o := cote * (0.6 + 1.0 * f)
				_vfx("onde", c, Vector2(t_o, t_o * 0.6), Color(0.45, 1, 0.5, 0.8 * (1.0 - f)))
			"poison":
				# l'éclaboussure jaillit du centre de la carte
				var e := cote * (0.5 + 1.0 * (1.0 - pow(1.0 - minf(1.0, f / 0.3), 2.0)))
				_vfx("poison", c, Vector2(e, e), Color(1, 1, 1, fin), au["s"])
			"brulure":
				# la gerbe de flammes monte du bas de la carte et vacille
				var h := r.size.y * 1.5 * (0.4 + 0.6 * minf(1.0, f / 0.25)) * (1.0 + 0.06 * sin(f * 40.0))
				var l := r.size.x * 1.3
				_vfx("flammes", Vector2(c.x, r.end.y - h * 0.42), Vector2(l, h), Color(1, 1, 1, fin))
			"impact":
				# éclat au point de contact d'une charge
				var e := cote * (0.9 + 1.4 * f)
				_vfx("impact", c, Vector2(e, e), Color(1, 0.85, 0.7, 1.0 - f * f), au["s"])
				_vfx("impact", c, Vector2(e, e) * 0.6, Color(1, 1, 1, (1.0 - f) * 0.8), au["s"] + 0.6)
			"tic_poison", "tic_brulure":
				var col := Color(0.5, 0.9, 0.2) if au["g"] == "tic_poison" else Color(1, 0.55, 0.15)
				var t_o := cote * (0.7 + 0.6 * f)
				_vfx("onde", c, Vector2(t_o, t_o), Color(col, 0.8 * (1.0 - f)))


# =============================================================================
## Un choix d'événement présenté comme une carte illustrée.
## Dessin de la recrue en vol (voir lancer_recrue).
class CoucheRecrue extends Control:
	const MONTEE := 0.35        # du choix jusqu'au premier plan
	const POSE := 0.75          # fin de la pause au premier plan
	const FIN_RECRUE := 1.2     # posée sur le plateau
	const RAPPROCHE := 0.8      # fusion : les deux cartes se percutent
	const TOUR := 1.35          # fin du tour sur elle-même
	const FIN_FUSION := 1.8
	const DOS_ILLUSTRES := {"HR": "cadre/dos_rats.png", "G": "cadre/dos_garde.png"}   # sinon, dos dessiné (cuir gaufré et médaillon)
	var ecran
	var _m := Transform2D.IDENTITY

	func _draw() -> void:
		var r: Dictionary = ecran.recrue
		if r.is_empty() or r["pose"]:
			return
		_m = get_global_transform().affine_inverse()
		var d: Dictionary = ecran.defs[r["id"]]
		var bb := _boite(d)
		var centre := size / 2.0
		var c_grand := minf(size.y * 0.46 / bb.y, size.x * (0.2 if r["fusion"] else 0.3) / bb.x)
		var dep := _local(r["depart"])
		var c_dep := minf(dep.size.x / bb.x, dep.size.y / bb.y)
		var t: float = r["t"]
		# voile sombre pendant le passage au premier plan, levé pendant que la carte rejoint sa place
		var fin_voile := TOUR if r["fusion"] else POSE
		var voile := smoothstep(0.0, MONTEE, t) * (1.0 - smoothstep(fin_voile, fin_voile + 0.3, t))
		if voile > 0.01:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.015, 0.01, 0.55 * voile))
		if not r["fusion"]:
			_recrue(r, d, bb, centre, c_grand, dep, c_dep, t)
		else:
			_fusion(r, d, bb, centre, c_grand, dep, c_dep, t)

	func _recrue(r: Dictionary, d: Dictionary, bb: Vector2, centre: Vector2, c_grand: float, dep: Rect2, c_dep: float, t: float) -> void:
		var n: int = r["n"]
		if t < MONTEE:
			var e := ease(t / MONTEE, 0.4)
			_carte(d, n, {}, dep.get_center().lerp(centre, e), lerpf(c_dep, c_grand, e), sin(e * PI) * 0.12, e * 0.6)
		elif t < POSE:
			var u := (t - MONTEE) / (POSE - MONTEE)
			_carte(d, n, {}, centre + Vector2(0, -sin(u * PI) * 6.0), c_grand * (1.0 + 0.03 * sin(u * PI)), 0.0, 0.6)
		else:
			var u := clampf((t - POSE) / (FIN_RECRUE - POSE), 0.0, 1.0)
			var e := smoothstep(0.0, 1.0, u)
			var valeurs := {}
			var a: Vector2
			var c_a: float
			if r["grille"] == "":   # plus de place : elle tombe et rapetisse
				a = centre + Vector2(0, size.y * 0.6)
				c_a = 0.0
			else:
				var dest := _local(ecran.rect_carte(r["grille"], r["i"]))
				a = dest.get_center()
				c_a = minf(dest.size.x / bb.x, dest.size.y / bb.y)
				var liste: Array = ecran.inc.plateau if r["grille"] == "plateau" else ecran.inc.reserve
				if r["i"] < liste.size():
					valeurs = Cartes.valeurs(d, liste[r["i"]])
			_carte(d, n, valeurs, centre.lerp(a, e) + Vector2(0, -sin(u * PI) * 70.0), lerpf(c_grand, c_a, e),
				-sin(u * PI) * 0.18, 0.6 * (1.0 - e))

	func _fusion(r: Dictionary, d: Dictionary, bb: Vector2, centre: Vector2, c_grand: float, dep: Rect2, c_dep: float, t: float) -> void:
		var n: int = r["n"]
		var ecart := c_grand * bb.x * 0.62
		var dep2 := _local(r["depart_double"])
		var c_dep2 := minf(dep2.size.x / bb.x, dep2.size.y / bb.y)
		var vd: Dictionary = r["valeurs_double"]
		if t < MONTEE:   # les deux cartes s'envolent, de part et d'autre du centre
			var e := ease(t / MONTEE, 0.4)
			_carte(d, n, vd, dep2.get_center().lerp(centre - Vector2(ecart, 0), e), lerpf(c_dep2, c_grand, e), -0.1 * e, e * 0.5)
			_carte(d, n, {}, dep.get_center().lerp(centre + Vector2(ecart, 0), e), lerpf(c_dep, c_grand, e), 0.1 * e, e * 0.5)
		elif t < RAPPROCHE:   # elles reculent un peu, puis se précipitent l'une vers l'autre
			var u := (t - MONTEE) / (RAPPROCHE - MONTEE)
			var k := 1.0 + 0.12 * sin(u * PI) - pow(u, 3.0)
			var tremble := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 3.0 * u
			_carte(d, n, vd, centre - Vector2(ecart * k, 0) + tremble, c_grand, -0.1 * (1.0 - u) + 0.15 * u, 0.5 + 0.5 * u)
			_carte(d, n, {}, centre + Vector2(ecart * k, 0) - tremble, c_grand, 0.1 * (1.0 - u) - 0.15 * u, 0.5 + 0.5 * u)
		else:
			var liste: Array = ecran.inc.plateau if r["grille"] == "plateau" else ecran.inc.reserve
			var valeurs: Dictionary = Cartes.valeurs(d, liste[r["i"]]) if r["i"] < liste.size() else {}
			if t < TOUR:   # éclair, puis la carte fusionnée fait un tour sur elle-même
				var u := (t - RAPPROCHE) / (TOUR - RAPPROCHE)
				var e := ease(u, 0.5)
				# tour complet en 3D autour de l'axe vertical : la carte s'amincit, montre son dos, revient de face
				var sx := cos(TAU * e)
				_carte(d, n + 1, valeurs, centre, c_grand * lerpf(1.0, 1.4, e) * (1.0 + 0.12 * sin(u * PI)),
					0.06 * sin(TAU * e), 1.0 - 0.4 * u, sx)
			else:
				var u := clampf((t - TOUR) / (FIN_FUSION - TOUR), 0.0, 1.0)
				var e := smoothstep(0.0, 1.0, u)
				var dest := _local(ecran.rect_carte(r["grille"], r["i"]))
				var c_a := minf(dest.size.x / bb.x, dest.size.y / bb.y)
				_carte(d, n + 1, valeurs, centre.lerp(dest.get_center(), e) + Vector2(0, -sin(u * PI) * 70.0),
					lerpf(c_grand * 1.4, c_a, e), -sin(u * PI) * 0.18, 0.6 * (1.0 - e))
			_eclair(centre, c_grand * maxf(bb.x, bb.y), t - RAPPROCHE)

	## Éclair de la fusion : un voile blanc bref sur tout l'écran et une boule de lumière qui s'étend.
	func _eclair(c: Vector2, r: float, t: float) -> void:
		if t < 0.0 or t > 0.4:   # bref : le dos de la carte doit se voir pendant son tour
			return
		var a := 1.0 - t / 0.4
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.97, 0.85, 0.55 * a * a))
		for k in 6:
			var rr := r * (0.4 + t * 2.2) * (1.0 + k * 0.18)
			draw_circle(c, rr, Color(1, 0.9, 0.55, 0.16 * a / (k + 1)))
		for k in 10:   # rayons
			var ang := k * TAU / 10.0 + t * 2.0
			draw_line(c + Vector2.from_angle(ang) * r * 0.3, c + Vector2.from_angle(ang) * r * (0.7 + t * 2.5),
				Color(1, 0.95, 0.7, 0.5 * a), 3.0)

	## Une carte en vol : centre, taille d'une case, rotation, halo doré (0 à 1).
	func _carte(d: Dictionary, n: int, valeurs: Dictionary, c: Vector2, c_t: float, rot: float, halo: float, sx := 1.0) -> void:
		if c_t < 2.0:
			return
		var dos := sx < 0.0
		var ech := Vector2(maxf(absf(sx), 0.03), 1.0 + 0.06 * (1.0 - absf(sx)))   # légère perspective sur la tranche
		var cs: Array = Cartes.cases(d, Vector2i.ZERO)
		var mini := Vector2i(999, 999)
		for k in cs:
			mini = Vector2i(mini.x if mini.x < k.x else k.x, mini.y if mini.y < k.y else k.y)
		var demi := _boite(d) * c_t / 2.0
		var cellules := []
		for k in cs:
			cellules.append(Rect2(Vector2(k - mini) * c_t - demi + Vector2(2, 2), Vector2.ONE * (c_t - 4)))
		draw_set_transform(c + Vector2(10, 16) * (c_t / 100.0), rot, ech)   # ombre portée
		for q in cellules:
			draw_rect(q, Color(0, 0, 0, 0.35))
		draw_set_transform(c, rot, ech)
		if halo > 0.01:
			for q in cellules:
				for k in 3:
					draw_rect(q.grow(3 + k * 5), Color(1, 0.82, 0.4, halo * 0.35 / (k + 1)), false, 5.0)
		if dos:
			_dos(cellules, d, n)
		else:
			RenduCarte.dessiner(self, cellules, d, n, -1.0, 0.0, false, valeurs)
		if absf(sx) < 0.999:   # plus sombre quand on la voit par la tranche
			for q in cellules:
				draw_rect(q, Color(0, 0, 0, 0.55 * (1.0 - absf(sx))))
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## Dos d'une carte : cuir sombre gaufré, filet du métal de son niveau, médaillon de la faction au centre.
	func _dos(cellules: Array, d: Dictionary, n: int) -> void:
		var m := RenduCarte.metal(n)
		var boite: Rect2 = cellules[0]
		for q: Rect2 in cellules:
			boite = boite.merge(q)
		# dos illustré de la faction : l'image couvre la carte entière, chaque case en montre sa part
		var tex: Texture2D = Donnees.texture(DOS_ILLUSTRES.get(String(d.get("faction", "")), ""))
		if tex != null:
			var e := maxf(boite.size.x / tex.get_width(), boite.size.y / tex.get_height())
			var o := (Vector2(tex.get_size()) - boite.size / e) / 2.0
			for q: Rect2 in cellules:
				draw_texture_rect_region(tex, q, Rect2(o + (q.position - boite.position) / e, q.size / e))
				draw_rect(q, m, false, maxf(3.0, q.size.x * 0.03))
			return
		for q: Rect2 in cellules:
			draw_rect(q, Color(0.17, 0.1, 0.07))
			var pas := q.size.x / 6.0
			for i in 6:   # losanges gaufrés, dans la case
				for j in int(q.size.y / pas):
					var o := q.position + Vector2(i + 0.5, j + 0.5) * pas
					var h := pas * 0.42
					draw_polyline(PackedVector2Array([o + Vector2(0, -h), o + Vector2(h, 0), o + Vector2(0, h),
						o + Vector2(-h, 0), o + Vector2(0, -h)]), Color(0.27, 0.16, 0.1), maxf(1.0, pas * 0.06))
		for q in cellules:
			draw_rect(q.grow(-q.size.x * 0.06), Color(m.darkened(0.55), 0.9), false, maxf(2.0, q.size.x * 0.02))
			draw_rect(q, m, false, maxf(3.0, q.size.x * 0.035))
		var rm := minf(boite.size.x, boite.size.y) * 0.22
		RenduCarte.medaillon(self, boite.get_center(), rm, String(d.get("faction", "")), m)

	func _boite(d: Dictionary) -> Vector2:
		var cs: Array = Cartes.cases(d, Vector2i.ZERO)
		var mini := Vector2i(999, 999)
		var maxi := Vector2i(-999, -999)
		for k in cs:
			mini = Vector2i(mini.x if mini.x < k.x else k.x, mini.y if mini.y < k.y else k.y)
			maxi = Vector2i(maxi.x if maxi.x > k.x else k.x, maxi.y if maxi.y > k.y else k.y)
		return Vector2(maxi - mini + Vector2i.ONE)

	func _local(g: Rect2) -> Rect2:
		return Rect2(_m * g.position, g.size * _m.get_scale())


class TroisPlaques extends Control:
	var ecran
	var y_detail := 0.0

	func _process(_delta: float) -> void:
		queue_redraw()

	## Sous le triangle : ce que cache la plaque désignée, ou la consigne.
	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var texte := "Touche un trou pour voir ce qui t'attend au fond."
		var couleur := Color(0.8, 0.78, 0.72)
		for o in get_children():
			if o is OptionCarte and o.indice == ecran.vise_choix and o.detail_txt != "":
				texte = o.detail_txt
				couleur = Color(0.95, 0.9, 0.8)
		draw_multiline_string_outline(police, Vector2(0, y_detail + 14), texte, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, 3, 4,
			Color(0, 0, 0, 0.85))
		draw_multiline_string(police, Vector2(0, y_detail + 14), texte, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, 3, couleur)


class OptionCarte extends Control:
	const COULEURS_DIFFICULTE := [Color(0.55, 0.85, 0.45), Color(0.95, 0.82, 0.45), Color(1.0, 0.45, 0.35)]
	var ecran
	var option: Dictionary
	var action: Callable
	var porte := false   # dessinée comme une porte entrouverte sur la récompense
	var plaque := false  # dessinée comme une plaque d'égout entrouverte sur un puits rond
	var detail_txt := ""  # détail de la récompense, affiché sous le triangle quand la plaque est désignée
	var indice := -1
	var ouverture := 0.0   # 0 → 1 quand le choix est désigné (porte qui s'ouvre, carte qui se soulève)
	var zone_carte := Rect2()   # où la carte est dessinée (pour son envol au recrutement)
	var grand := false          # vue en grand d'un trou : seule la récompense, sur toute la surface
	var en_grand := false       # toucher ce choix l'ouvre en grand (VueChoix) au lieu de le désigner
	var cases_groupe := []      # groupe de monstres : [cases à l'écran, carte] de chaque carte, pour en lire le détail

	func _init(e, o: Dictionary, a: Callable, taille := Vector2(190, 300), k := -1) -> void:
		ecran = e
		option = o
		action = a
		indice = k
		custom_minimum_size = taille
		# reprend directement l'état d'avant la reconstruction du panneau, sauf pour le choix qu'on vient de toucher
		if not (ecran.vise_neuf and ecran.vise_choix == indice):
			ouverture = 1.0 if ecran.vise_choix == indice and indice >= 0 else 0.0
			var c := _cible_echelle()
			scale = Vector2(c, c)
			modulate = _cible_teinte()

	func _cible_echelle() -> float:
		if ecran.vise_choix < 0:
			return 1.0
		return 1.05 if ecran.vise_choix == indice else 0.94

	func _cible_teinte() -> Color:
		return Color(0.5, 0.5, 0.5) if ecran.vise_choix >= 0 and ecran.vise_choix != indice else Color.WHITE

	func _process(delta: float) -> void:
		pivot_offset = size / 2.0
		var f := 1.0 - exp(-delta * 12.0)
		var c := _cible_echelle()
		scale = scale.lerp(Vector2(c, c), f)
		modulate = modulate.lerp(_cible_teinte(), f)
		ouverture = lerpf(ouverture, 1.0 if ecran.vise_choix == indice else 0.0, 1.0 - exp(-delta * 7.0))
		queue_redraw()

	func confirmer() -> void:
		ecran.vise_choix = -1
		if option.get("type", "") == "carte" and ecran.has_method("lancer_recrue") and zone_carte.size.x > 0.0:
			var g := get_global_transform()
			ecran.lancer_recrue(option, Rect2(g * zone_carte.position, zone_carte.size * g.get_scale()), action)
		else:
			action.call()

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var r := Rect2(Vector2.ZERO, size)
		if grand:
			var td := _recompense(r, police)
			detail_txt = String(td[0]) + "\n" + String(td[1])
			return
		if plaque:
			_dessiner_plaque(police)
			return
		if ouverture > 0.02:   # choix désigné : halo doré qui palpite autour
			var a := ouverture * (0.55 + 0.25 * sin(Time.get_ticks_msec() / 180.0))
			for k in 3:
				draw_rect(r.grow(3 + k * 4), Color(1, 0.8, 0.35, a / (k + 1.5)), false, 4.0)
		var groupe: bool = option.get("type", "") == "groupe"
		var zone := Rect2(Vector2(8, 8), Vector2(size.x - 16, size.y * 0.62))
		if groupe:   # le cadre illustré de la rencontre remplace le rectangle ; le texte dessous sur un voile sombre
			zone = Rect2(Vector2.ZERO, Vector2(size.x, minf(size.x * 1.15, size.y - 70.0)))
			draw_rect(Rect2(0, zone.end.y + 2, size.x, size.y - zone.end.y - 2), Color(0.05, 0.04, 0.04, 0.75))
		else:
			draw_rect(r, Color(0.1, 0.09, 0.08, 0.92))
			draw_rect(r, Color(0.6, 0.5, 0.35).lerp(Color(1, 0.85, 0.45), ouverture), false, 2.0 + 2.0 * ouverture)
		if porte:
			zone = _dessiner_porte()
		var td := _recompense(zone, police)
		var titre: String = td[0]
		var detail: String = td[1]
		if porte:
			_battant(zone)
		var tt := 22
		while tt > 13 and police.get_string_size(titre, HORIZONTAL_ALIGNMENT_LEFT, -1, tt).x > size.x - 8:
			tt -= 1
		draw_string(police, Vector2(0, zone.end.y + 28), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, tt, Color(0.95, 0.82, 0.45))
		draw_multiline_string(police, Vector2(10, zone.end.y + 52), detail, HORIZONTAL_ALIGNMENT_CENTER, size.x - 20, 14, -1,
				Color(0.85, 0.85, 0.8))

	## Cadres des groupes de monstres par difficulté : image, marge des coins, retrait de l'ouverture (px de l'image).
	const CADRES_RENCONTRE := [["ui/rencontre_facile.png", 80.0, 72.0],
		["ui/rencontre_normal.png", 100.0, 90.0], ["ui/rencontre_redoutable.png", 135.0, 124.0]]

	## Cadre étiré en 9 morceaux : les coins gardent leurs proportions, son ouverture tombe sur `ouv`.
	func _neuf_morceaux(tex: Texture2D, plein: Rect2, ouv: Rect2, marge: float, retrait: float) -> void:
		var e := (ouv.position.x - plein.position.x) / retrait
		var m := marge * e
		var ts := Vector2(tex.get_size())
		var xs := [0.0, marge, ts.x - marge, ts.x]
		var ys := [0.0, marge, ts.y - marge, ts.y]
		var xd := [plein.position.x, plein.position.x + m, plein.end.x - m, plein.end.x]
		var yd := [plein.position.y, plein.position.y + m, plein.end.y - m, plein.end.y]
		for j in 3:
			for i in 3:
				if i == 1 and j == 1:
					continue
				draw_texture_rect_region(tex, Rect2(xd[i], yd[j], xd[i + 1] - xd[i], yd[j + 1] - yd[j]),
					Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]))

	## Dessine la récompense dans `zone` ; renvoie [titre, détail].
	func _recompense(zone: Rect2, police: Font) -> Array:
		var titre := ""
		var detail := ""
		match option["type"]:
			"groupe":
				var g: Dictionary = option["groupe"]
				var k := int(g["difficulte"])
				var cadre: Array = CADRES_RENCONTRE[k]
				var tex_c: Texture2D = Donnees.texture(cadre[0])
				var plein := zone
				if tex_c != null:   # le cadre illustré occupe le pourtour de la zone, le plateau va dans l'ouverture
					zone = zone.grow(-minf(zone.size.x, zone.size.y) * 0.13)
				draw_rect(zone.grow(2), Color(0.06, 0.05, 0.05))
				var maxi := Vector2i.ONE
				for c in g["plateau"]:
					for q in Cartes.cases(ecran.defs[c["id"]], c["ancre"]):
						maxi = Vector2i(maxi.x if maxi.x > q.x + 1 else q.x + 1, maxi.y if maxi.y > q.y + 1 else q.y + 1)
				var c_t := minf((zone.size.x - 8) / maxi.x, (zone.size.y - 8) / maxi.y)
				var o := zone.position + (zone.size - Vector2(maxi) * c_t) / 2.0
				cases_groupe.clear()
				for c in g["plateau"]:
					var d: Dictionary = ecran.defs[c["id"]]
					var cellules := []
					for q in Cartes.cases(d, c["ancre"]):
						cellules.append(Rect2(o + Vector2(q) * c_t + Vector2(1, 1), Vector2.ONE * (c_t - 2)))
					RenduCarte.dessiner(self, cellules, d, int(c["niveau"]), -1.0, 0.0, false, {}, {}, false)
					cases_groupe.append([cellules, c])
				if tex_c != null:
					draw_rect(zone.grow(1), Color(COULEURS_DIFFICULTE[k], 0.55), false, 2.0)   # liseré discret de la difficulté
					_neuf_morceaux(tex_c, plein, zone, cadre[1], cadre[2])
				else:
					draw_rect(zone, COULEURS_DIFFICULTE[k], false, 3.0)
				titre = "%s · %s" % [g["nom"], Incursion.DIFFICULTES[k]["nom"]]
				detail = "%d cartes\nVictoire : +%d butin, +%d XP" % [g["plateau"].size(), g["butin"], g["xp"]]
			"carte":
				var d: Dictionary = ecran.defs[option["id"]]
				var n := int(option.get("niveau", 1))
				zone_carte = zone
				if option.get("fusion", false):
					# doublon : aperçu de la carte fusionnée, avec un halo doré
					draw_rect(zone.grow(4), Color(1, 0.8, 0.3, 0.5 + 0.2 * sin(Time.get_ticks_msec() / 250.0)), false, 4.0)
					var ex: Dictionary = ecran.inc.exemplaire(option["id"], n)
					var futur := {"niveau": n + 1, "bonus": Cartes.bonus(ex["carte"]) if not ex.is_empty() else {}}
					RenduCarte.dessiner(self, [zone], d, n + 1, -1.0, 0.0, false, Cartes.valeurs(d, futur))
					titre = "Fusionner"
					detail = "%s : niveau %d → %d\n%s" % [d["nom"], n, n + 1, Cartes.resume(d, n + 1)]
					queue_redraw()
				else:
					RenduCarte.dessiner(self, [zone], d, n)
					titre = "Recruter" if n == 1 else "Recruter (niveau %d)" % n
					detail = "%s\n%s" % [Cartes.texte_types(d), Cartes.resume(d, n)]
			"recrutement":   # les recrues en éventail, face visible
				zone_carte = zone
				var choix: Array = option.get("choix", [])
				var cw := zone.size.x * 0.5
				var ch := minf(cw / 0.81, zone.size.y * 0.9)
				var nb := choix.size()
				var fusion := false
				for j in nb:
					var o: Dictionary = choix[j]
					fusion = fusion or o.get("fusion", false)
					var u := (j - (nb - 1) / 2.0)
					draw_set_transform(zone.get_center() + Vector2(u * cw * 0.42, absf(u) * ch * 0.06), u * 0.2)
					var d: Dictionary = ecran.defs[o["id"]]
					var rc := Rect2(-cw / 2.0, -ch / 2.0, cw, ch)
					draw_rect(rc.grow(3), Color(0, 0, 0, 0.5))
					RenduCarte.dessiner(self, [rc], d, int(o.get("niveau", 1)) + (1 if o.get("fusion", false) else 0),
						-1.0, 0.0, false, {}, {}, false)
				draw_set_transform(Vector2.ZERO)
				titre = "Recruter"
				detail = "%d recrues au choix%s" % [nb, "\ndont une fusion" if fusion else ""]
			"amelioration":
				var c: Dictionary = ecran.inc.plateau[option["index"]]
				var d: Dictionary = ecran.defs[c["id"]]
				var futur := c.duplicate()
				futur["niveau"] = int(c["niveau"]) + 1
				RenduCarte.dessiner(self, [zone], d, int(c["niveau"]) + 1, -1.0, 0.0, false, Cartes.valeurs(d, futur))
				titre = "Améliorer"
				detail = "%s\nniveau %d → %d" % [d["nom"], c["niveau"], c["niveau"] + 1]
			"talent":
				var t: Dictionary = ecran.inc.talents_defs[option["id"]]
				draw_rect(zone, Color(0.12, 0.14, 0.22))
				var s = Donnees.unite(Donnees.seigneur_de(ecran.inc.faction))
				var tex: Texture2D = Donnees.texture(s.get("image", "")) if s != null else null
				if tex != null:
					var cote := minf(zone.size.x, zone.size.y)
					var r_img := Rect2(zone.get_center() - Vector2(cote, cote) / 2.0, Vector2(cote, cote))
					draw_texture_rect_region(tex, r_img, Rect2(0, 0, tex.get_width(), mini(tex.get_width(), tex.get_height())),
						Color(1, 1, 1, 0.55))
				draw_rect(zone, Color(0.55, 0.7, 1.0), false, 2.0)
				var tp := 20
				while tp > 11 and police.get_string_size(t["nom"], HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x > zone.size.x - 8:
					tp -= 1
				draw_rect(Rect2(zone.position + Vector2(0, zone.size.y - 36), Vector2(zone.size.x, 36)), Color(0, 0, 0, 0.55))
				draw_string(police, zone.position + Vector2(0, zone.size.y - 12), t["nom"], HORIZONTAL_ALIGNMENT_CENTER,
					zone.size.x, tp, Color.WHITE)
				titre = "Talent"
				detail = t["texte"]
			"effectif":
				draw_rect(zone, Color(0.2, 0.12, 0.1))
				var ke := maxf(1.0, zone.size.x / 170.0)   # plus grand dans la vue en grand
				for i in 5:
					draw_circle(zone.get_center() + Vector2(-48 + i * 24, 10 + (i % 2) * 14) * ke, 14 * ke, Color(0.55, 0.35, 0.28))
					draw_circle(zone.get_center() + Vector2(-48 + i * 24, -8 + (i % 2) * 14) * ke, 9 * ke, Color(0.65, 0.45, 0.35))
				titre = "Survivants"
				detail = "+1 effectif"
			"butin":
				draw_rect(zone, Color(0.18, 0.14, 0.08))
				var kb := maxf(1.0, zone.size.x / 170.0)   # le tas grossit dans la vue en grand
				for i in 7:
					var pc := zone.get_center() + Vector2(-36 + (i % 4) * 24, 20 - (i / 4) * 18) * kb
					draw_circle(pc, 13 * kb, Color(0.85, 0.68, 0.25))
					draw_arc(pc, 13 * kb, 0, TAU, 24, Color(0.5, 0.38, 0.1), 2 * kb)
				titre = "Fouiller"
				detail = "+%d butin" % option.get("n", 0)
		return [titre, detail]

	## Trou ouvert selon la zone (puits des égouts, tombe des catacombes, caverne de l'Underdark), la
	## récompense au fond ; l'ombre du bord mange les coins de la carte. Désigné, la récompense monte.
	## Rebords illustrés (images/cadre/trou_<nom>.png) : taille de l'image, centre et rayon du trou dedans.
	const TROUS := [
		{"image": "cadre/trou_puits.png", "centre": Vector2(239.0, 257.1), "rayon": 157.0},
		{"image": "cadre/trou_tombe.png", "centre": Vector2(259.4, 248.1), "rayon": 167.8},
		{"image": "cadre/trou_caverne.png", "centre": Vector2(254.7, 254.9), "rayon": 156.0},
	]

	func _dessiner_plaque(police: Font) -> void:
		var d := size.x
		var c := Vector2(d / 2.0, d / 2.0)
		var z: int = ecran.inc.zone()
		var trou: Dictionary = TROUS[z - 1]
		var tex: Texture2D = Donnees.texture(trou["image"])
		if tex != null:
			_dessiner_trou_illustre(police, c, d * 0.38, z, trou, tex)
			return
		var rayon := d * 0.43
		var t := Time.get_ticks_msec() / 1000.0
		var contour := _contour(c, rayon, z)
		var bord := _contour(c, rayon * 1.075, z)
		var pierre: Color = [Color(0.3, 0.28, 0.25), Color(0.36, 0.34, 0.3), Color(0.22, 0.2, 0.24)][z - 1]
		# ombre portée et fond du trou
		draw_colored_polygon(_decale(_contour(c, rayon * 1.16, z), Vector2(3, 6)), Color(0, 0, 0, 0.5))
		draw_colored_polygon(contour, Color(0.03, 0.03, 0.03))
		if z == 1:   # reflet d'eau au fond du puits
			draw_arc(c + Vector2(0, rayon * 0.35), rayon * (0.45 + 0.04 * sin(t * 2.0)), PI * 1.1, PI * 1.9, 20, Color(0.4, 0.6, 0.6, 0.25), 2.0)
		# la récompense, un peu plus grande que le trou : ses coins passent sous le bord
		var cote := rayon * (2.05 if z == 2 else 1.62) * (1.0 + 0.08 * ouverture)
		var zone := Rect2(c - Vector2(cote, cote) / 2.0 + Vector2(0, -4.0 * ouverture), Vector2(cote, cote))
		var td := _recompense(zone, police)
		# ombre intérieure : du bord vers le centre, de plus en plus légère (moins quand le choix est désigné)
		var n := 10
		for k in n:
			var f := float(k) / n
			var a := (0.92 - 0.3 * ouverture) * pow(1.0 - f, 1.7)
			draw_polyline(_contour(c, rayon * (1.0 - 0.34 * f), z), Color(0, 0, 0, a), rayon * 0.36 / n + 1.5, true)
		# margelle : un large bord qui couvre ce qui dépasse
		draw_polyline(bord, pierre, rayon * 0.17, true)
		draw_polyline(_contour(c, rayon * 1.15, z), pierre.darkened(0.4), 2.0, true)
		draw_polyline(contour, pierre.darkened(0.55), 2.0, true)
		var hl := _contour(c, rayon * 1.12, z)
		draw_polyline(hl.slice(int(hl.size() * 0.55), int(hl.size() * 0.85)), pierre.lightened(0.3), 2.0, true)
		match z:
			1:   # joints des pierres du puits
				for j in 12:
					var a := j * TAU / 12.0 + 0.13
					draw_line(c + Vector2.from_angle(a) * rayon * 1.0, c + Vector2.from_angle(a) * rayon * 1.15, pierre.darkened(0.5), 2.0)
			2:   # dalles du rebord de la tombe et crâne gravé en haut
				for k in 3:
					var x := c.x - rayon + rayon * 2.0 * (k + 1) / 4.0
					draw_line(Vector2(x, c.y - rayon * 1.15), Vector2(x, c.y - rayon), pierre.darkened(0.5), 2.0)
					draw_line(Vector2(x, c.y + rayon), Vector2(x, c.y + rayon * 1.15), pierre.darkened(0.5), 2.0)
				draw_circle(c + Vector2(0, -rayon * 1.075), rayon * 0.06, pierre.lightened(0.35))
			3:   # pointes de cristal sur le rebord de la caverne
				for k in 5:
					var a := -PI * 0.85 + k * 0.55 + indice
					var p := c + Vector2.from_angle(a) * rayon * 1.1
					var u := Vector2.from_angle(a)
					draw_colored_polygon(PackedVector2Array([p - u.orthogonal() * 4, p + u * rayon * 0.14, p + u.orthogonal() * 4]),
						Color(0.45, 0.75, 0.85, 0.8 + 0.2 * sin(t * 2.0 + k)))
		if ouverture > 0.02:   # choix désigné : liseré doré qui palpite autour
			var a := ouverture * (0.55 + 0.25 * sin(Time.get_ticks_msec() / 180.0))
			for k in 3:
				draw_polyline(_contour(c, rayon * 1.18 + 3 + k * 4, z), Color(1, 0.8, 0.35, a / (k + 1.5)), 4.0, true)
		var titre: String = td[0]
		var detail: String = td[1]
		detail_txt = titre + " — " + detail.replace("\n", " · ")
		var tt := 20
		while tt > 13 and police.get_string_size(titre, HORIZONTAL_ALIGNMENT_LEFT, -1, tt).x > size.x:
			tt -= 1
		draw_string_outline(police, Vector2(0, d + 16), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, tt, 4, Color(0, 0, 0, 0.8))
		draw_string(police, Vector2(0, d + 16), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, tt, Color(0.95, 0.82, 0.45))
		queue_redraw()

	## Trou au rebord illustré : fond noir, récompense, ombre intérieure, puis le rebord par-dessus.
	func _dessiner_trou_illustre(police: Font, c: Vector2, rayon: float, z: int, trou: Dictionary, tex: Texture2D) -> void:
		var d := size.x
		var t := Time.get_ticks_msec() / 1000.0
		var k := rayon / float(trou["rayon"])
		var r_img := Rect2(c - (trou["centre"] as Vector2) * k, tex.get_size() * k)
		draw_texture_rect(tex, Rect2(r_img.position + Vector2(4, 8), r_img.size), false, Color(0, 0, 0, 0.5))   # ombre portée
		draw_colored_polygon(_contour(c, rayon * 1.12, z), Color(0.03, 0.03, 0.03))
		if z == 1:   # reflet d'eau au fond du puits
			draw_arc(c + Vector2(0, rayon * 0.35), rayon * (0.45 + 0.04 * sin(t * 2.0)), PI * 1.1, PI * 1.9, 20, Color(0.4, 0.6, 0.6, 0.25), 2.0)
		var cote := rayon * (2.1 if z == 2 else 1.75) * (1.0 + 0.08 * ouverture)
		var zone := Rect2(c - Vector2(cote, cote) / 2.0 + Vector2(0, -4.0 * ouverture), Vector2(cote, cote))
		var td := _recompense(zone, police)
		var n := 10
		for j in n:
			var f := float(j) / n
			var a := (0.92 - 0.3 * ouverture) * pow(1.0 - f, 1.7)
			draw_polyline(_contour(c, rayon * (1.12 - 0.42 * f), z), Color(0, 0, 0, a), rayon * 0.42 / n + 1.5, true)
		draw_texture_rect(tex, r_img, false)
		if ouverture > 0.02:   # choix désigné : liseré doré qui palpite autour
			var a := ouverture * (0.55 + 0.25 * sin(Time.get_ticks_msec() / 180.0))
			for j in 3:
				draw_polyline(_contour(c, rayon * 1.58 + 3 + j * 4, z), Color(1, 0.8, 0.35, a / (j + 1.5)), 4.0, true)
		var titre: String = td[0]
		detail_txt = titre + " — " + String(td[1]).replace("\n", " · ")
		var tt := 20
		while tt > 13 and police.get_string_size(titre, HORIZONTAL_ALIGNMENT_LEFT, -1, tt).x > size.x:
			tt -= 1
		var y_t := c.y + rayon * 1.55 + 14
		draw_string_outline(police, Vector2(0, y_t), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, tt, 4, Color(0, 0, 0, 0.8))
		draw_string(police, Vector2(0, y_t), titre, HORIZONTAL_ALIGNMENT_CENTER, size.x, tt, Color(0.95, 0.82, 0.45))
		queue_redraw()

	## Contour fermé du trou : cercle (puits), rectangle aux coins arrondis (tombe), cercle bosselé (caverne).
	func _contour(c: Vector2, r: float, z: int) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var n := 48
		for k in n + 1:
			var a := TAU * k / n - PI / 2.0
			var u := Vector2.from_angle(a)
			match z:
				2:   # superellipse : un rectangle aux coins arrondis
					var e := 0.25
					pts.append(c + Vector2(signf(u.x) * pow(absf(u.x), e), signf(u.y) * pow(absf(u.y), e)) * r)
				3:
					var bosse := 1.0 + 0.07 * sin(a * 3.0 + indice * 1.7) + 0.05 * sin(a * 7.0 + indice)
					pts.append(c + u * r * bosse)
				_:
					pts.append(c + u * r)
		return pts

	func _decale(pts: PackedVector2Array, v: Vector2) -> PackedVector2Array:
		var o := PackedVector2Array()
		for p in pts:
			o.append(p + v)
		return o

	## Encadrement de pierre en arc et battant de bois entrouvert ; renvoie la zone visible derrière la porte.
	func _dessiner_porte() -> Rect2:
		var l := size.x - 16
		var h := size.y * 0.66
		var o := Vector2(8, 8)
		var pierre := Color(0.32, 0.29, 0.26)
		var joint := Color(0.16, 0.14, 0.12)
		# montants et arc de pierre
		var rayon := l / 2.0
		var centre := o + Vector2(rayon, rayon)
		draw_rect(Rect2(o + Vector2(0, rayon), Vector2(l, h - rayon)), pierre)
		draw_circle(centre, rayon, pierre)
		for j in 7:   # joints des pierres de l'arc
			var a := PI + j * PI / 6.0
			draw_line(centre + Vector2.from_angle(a) * (rayon - 16), centre + Vector2.from_angle(a) * rayon, joint, 2.0)
		for j in range(1, 5):
			var y := o.y + rayon + (h - rayon) * j / 5.0
			draw_line(Vector2(o.x, y), Vector2(o.x + 16, y), joint, 2.0)
			draw_line(Vector2(o.x + l - 16, y), Vector2(o.x + l, y), joint, 2.0)
		# ouverture : arc intérieur sombre
		var r_in := rayon - 16
		var dedans := Rect2(o + Vector2(16, rayon), Vector2(l - 32, h - rayon))
		draw_circle(centre, r_in, Color(0.04, 0.03, 0.03))
		draw_rect(dedans, Color(0.04, 0.03, 0.03))
		# lueur qui filtre de derrière la porte
		var lueur := Color(1, 0.75, 0.35, 0.10 + 0.05 * sin(Time.get_ticks_msec() / 400.0 + get_index()) + 0.25 * ouverture)
		draw_circle(dedans.get_center(), dedans.size.x * 0.55, lueur)
		queue_redraw()
		var zone := Rect2(Vector2(o.x + 22, o.y + rayon * 0.45), Vector2(l - 44, h - rayon * 0.45 - 6))
		return zone

	## Battant entrouvert, dessiné par-dessus la récompense (à gauche).
	func _battant(zone: Rect2) -> void:
		var bois := Color(0.33, 0.21, 0.12)
		var w := zone.size.x * lerpf(0.18, 0.05, ouverture)
		var pts := PackedVector2Array([zone.position + Vector2(-6, 0), zone.position + Vector2(w, 14),
			zone.position + Vector2(w, zone.size.y - 4), zone.position + Vector2(-6, zone.size.y + 6)])
		draw_colored_polygon(pts, bois)
		for j in range(1, 4):
			var t := j / 4.0
			draw_line(pts[0].lerp(pts[1], t), pts[3].lerp(pts[2], t), Color(0.18, 0.11, 0.06), 2.0)
		draw_circle(zone.position + Vector2(w - 10, zone.size.y * 0.5), 4, Color(0.75, 0.6, 0.3))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Sons.jouer("clic", -6.0, 0.03)
			accept_event()
			if plaque or en_grand:   # la récompense vient au premier plan, en grand, sur fond grisé
				VueChoix.ouvrir(ecran, self)
			elif indice < 0 or ecran.vise_choix == indice:   # second toucher sur le même choix : on confirme
				confirmer()
			else:
				ecran.vise_choix = indice
				ecran.vise_neuf = true
				ecran.rafraichir()
				ecran.vise_neuf = false



# =============================================================================
## Grande version d'une carte (carte sélectionnée pendant la préparation).
class GrandeCarte extends Control:
	var def: Dictionary
	var niveau := 1
	var valeurs := {}

	func _init(d: Dictionary, n: int, v := {}) -> void:
		def = d
		niveau = n
		valeurs = v
		custom_minimum_size = Vector2(200, 250)

	func _draw() -> void:
		RenduCarte.dessiner(self, [Rect2(Vector2.ZERO, size)], def, niveau, -1.0, 0.0, false, valeurs)


# =============================================================================
## Combat B (prototype) : la file d'initiative entre les deux plateaux. Chaque rangée est une action
## à venir (ma carte, ou « ? » pour une valeur adverse) ; la plus haute agit et la file monte.
## En placement, on touche une de ses cartes puis une autre valeur à soi pour l'y déplacer.
## Plaques en vol : de la roue vers la carte qui agit (la plaque adverse se retourne en vol et révèle
## la carte), et en fin de manche, des cartes vers la roue.
class CoucheVol extends Control:
	var ecran

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var tous: Array = ecran.vols_retour.duplicate()
		if not ecran.vol.is_empty():
			tous.append(ecran.vol)
		var adverse: String = ecran.inc.adverse if ecran.inc != null else ""
		for v in tous:
			var p := clampf(float(v["t"]) / float(v["d"]), 0.0, 1.0)
			if float(v["t"]) < 0.0:
				continue
			var retour: bool = v.get("retour", false)
			var moi: bool = v["camp"] == 0
			var de: Vector2
			var a: Vector2
			var taille_de: Vector2
			var taille_a: Vector2 = v.get("taille", Vector2(110, 26))
			if retour:
				de = v["de"]
				a = v["a"]
				taille_de = taille_a
			else:
				de = (v["de"] as Rect2).get_center()
				a = v["a"]
				taille_de = (v["de"] as Rect2).size
			var e := ease(p, -1.8)   # départ et arrivée en douceur
			var pos := de.lerp(a, e) + Vector2(0, -sin(p * PI) * 110.0)
			var taille := taille_de.lerp(taille_a, e) * (1.0 + 0.25 * sin(p * PI))
			# la plaque tournoie ; celle de l'adversaire se retourne à mi-course (et redevient cachée au retour)
			var rot := sin(p * PI * 2.0) * 0.25
			var face := true
			var sx := 1.0
			if not moi:
				sx = absf(cos(p * PI))
				face = p > 0.5 if not retour else p < 0.5
			var alpha := 1.0 - (maxf(0.0, p - 0.8) / 0.2 if retour else 0.0)
			draw_set_transform(pos + Vector2(10, 18), rot, Vector2(sx, 1))
			draw_rect(Rect2(-taille / 2.0, taille), Color(0, 0, 0, 0.4 * alpha))
			draw_set_transform(pos, rot, Vector2(maxf(0.05, sx), 1))
			FileAction.dessiner_plaque(self, taille, v["def"], moi, face, adverse)
			if alpha < 1.0:
				draw_rect(Rect2(-taille / 2.0, taille).grow(2), Color(0.1, 0.07, 0.04, 1.0 - alpha))
			draw_set_transform_matrix(Transform2D.IDENTITY)


class FileAction extends Control:
	## La file d'action est une roue de bois vue par sa tranche : les plaques sont clouées sur la bande
	## de roulement. La plaque sous le repère agit ; la roue tourne vers le haut, cran par cran,
	## et un tour de roue fait une manche. Pendant l'entracte, on la fait tourner au doigt.
	var ecran
	const HAUT_SCENE := 62.0
	const ANGLE_REPERE := -0.62       # le repère, au tiers haut de la tranche (radians, 0 = face à nous)
	const CRANS_MIN := 24             # la roue a au moins 24 crans, un par valeur d'initiative
	var flancs := false               # on voit un peu les flancs de la roue (rayons, cercle de fer)
	var _rangees: Array = []          # [{camp, carte, valeur, ini, fait, rect}]
	var rot := 0.0                    # cran affiché sous le repère (suit la cible en douceur)
	var defile := 0.0                 # entracte : rotation ajoutée au doigt, en crans
	var _appui := Vector2.INF
	var _glisse := false
	var _cran_vu := 0                 # dernier cran passé sous les griffes (pour le clic)
	var sens := 1.0                   # sens où tourne la roue (+1 vers le haut)
	var rebond := 0.0                 # 1 juste après un clic, retombe à 0 : les griffes se referment en rebondissant
	var tex_planche: Texture2D = load("res://images/roue/planche.png")   # une planche de la bande de roulement
	var tex_fer: Texture2D = load("res://images/roue/fer.png")           # bande de fer rivetée, verticale

	func _ready() -> void:
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # le fer se répète le long de la tranche

	## Une planche illustrée dans rect, un morceau différent selon la graine, assombrie par la courbure.
	func _planche_tex(rect: Rect2, lum: float, graine: int, teinte := Color.WHITE) -> void:
		var th := float(tex_planche.get_height())
		var lw := minf(float(tex_planche.get_width()), th * rect.size.x / maxf(rect.size.y, 1.0) * maxf(lum, 0.3))
		var x := fposmod(graine * 97.0, maxf(1.0, tex_planche.get_width() - lw))
		draw_texture_rect_region(tex_planche, rect, Rect2(Vector2(x, 0), Vector2(lw, th)),
			teinte.darkened(0.8 * (1.0 - lum)))

	func _rangees_a_jour() -> Array:
		var d: DuelMelee = ecran.duel as DuelMelee
		var faites := []
		var res := []
		if d == null:
			return res
		for k in 2:
			for i in d.placements[k]:
				var c: Dictionary = d.camps[k]["cartes"][i]
				if c["mort"]:
					continue
				var r := {"camp": k, "carte": i, "valeur": d.placements[k][i], "ini": d.initiative(k, i), "fait": c["agi"]}
				(faites if c["agi"] else res).append(r)
		if ecran.etat_b == "placement":
			for v in d.valeurs_libres(0):
				res.append({"camp": 0, "carte": -1, "valeur": v, "ini": float(v), "fait": false})
		var tri := func(a, b):
			if a["ini"] != b["ini"]:
				return a["ini"] < b["ini"]
			return a["camp"] < b["camp"]
		faites.sort_custom(tri)
		res.sort_custom(tri)
		return faites + res

	func _process(delta: float) -> void:
		if not visible:
			return
		if ecran.etat_b != "placement":
			defile = 0.0
		var n_faites := 0
		for r in _rangees:
			if r["fait"]:
				n_faites += 1
		var cible := float(n_faites) + defile
		var avant := rot
		rot = lerpf(rot, cible, 1.0 - exp(-delta * 7.0))
		if absf(rot - avant) > 0.0005:
			sens = signf(rot - avant)
		# cliquet : chaque joint de planches qui passe sous les griffes les soulève, puis elles retombent
		# avec un petit clic (et une vibration brève quand on fait tourner la roue au doigt)
		var cran := roundi(rot)
		if cran != _cran_vu:
			_cran_vu = cran
			rebond = 1.0
			Sons.jouer("cliquet", -6.0, 0.12)
			if _glisse:
				Input.vibrate_handheld(8)
		rebond = maxf(0.0, rebond - delta * 3.5)
		queue_redraw()

	func _draw() -> void:
		var d: DuelMelee = ecran.duel as DuelMelee
		if d == null:
			return
		var police := ThemeDB.fallback_font
		var chiffres := Donnees.police_chiffres()
		var w := size.x
		var a: float = ease(ecran.entracte, 0.5)
		var t := Time.get_ticks_msec() / 1000.0
		_rangees = _rangees_a_jour()
		var rangs: Dictionary = ecran.rangs_file()
		var n := _rangees.size()
		var crans := maxi(CRANS_MIN, n + 1)
		var pas := TAU / crans
		# la tranche : un cylindre vu de face, entre l'en-tête et le bas de la colonne
		var haut := haut_entete() + 4.0
		var bas := size.y - 4.0
		var cy := (haut + bas) / 2.0
		var R := (bas - haut) / 2.0
		var marge := 16.0 if flancs else 4.0
		var x0 := marge - 10.0 * a
		var x1 := w - marge + 10.0 * a
		# halo d'entracte
		if a > 0.0:
			for g in 3:
				draw_rect(Rect2(Vector2(x0, haut), Vector2(x1 - x0, bas - haut)).grow(3.0 + g * 4.0),
					Color(1, 0.8, 0.35, (0.35 - g * 0.1) * a), false, 3.0)
		# flancs : disques de bois à peine visibles de part et d'autre, rayons qui tournent avec la roue
		if flancs:
			for cote in [0, 1]:
				var fx := 2.0 if cote == 0 else w - marge + 2.0
				var fr := Rect2(Vector2(fx, haut), Vector2(marge - 4.0, bas - haut))
				draw_rect(fr, Color(0.17, 0.11, 0.06))
				for s in 12:
					var phi := s * TAU / 12.0 - rot * pas
					var c := cos(phi)
					if c <= 0.05:
						continue
					var y := cy + R * 0.97 * sin(phi)
					var e := maxf(2.0, 7.0 * c)
					draw_rect(Rect2(Vector2(fx, y - e / 2.0), Vector2(fr.size.x, e)), Color(0.36, 0.24, 0.13).darkened(0.5 * (1.0 - c)))
				draw_rect(fr, Color(0, 0, 0, 0.35), false, 1.0)
		# bande de roulement : planches, plus sombres vers le haut et le bas (courbure)
		var bandes := 40
		for j in bandes:
			var th0 := -PI / 2.0 + PI * j / bandes
			var th1 := -PI / 2.0 + PI * (j + 1) / bandes
			var y0 := cy + R * sin(th0)
			var y1 := cy + R * sin(th1)
			var lum := cos((th0 + th1) / 2.0)
			draw_rect(Rect2(Vector2(x0, y0), Vector2(x1 - x0, y1 - y0 + 1.0)), Color(0.3, 0.19, 0.1).darkened(0.75 * (1.0 - lum)))
		# plaques, de la plus lointaine à la plus proche
		var ordre := []
		for k in crans:
			var rel := fposmod(k - rot + crans / 2.0, crans) - crans / 2.0
			var th := ANGLE_REPERE + rel * pas
			if absf(th) < PI / 2.0 - 0.02:
				ordre.append([absf(th), k, th])
		ordre.sort_custom(func(p, q): return p[0] > q[0])
		for r in _rangees:
			r.erase("rect")
		for o in ordre:
			var k: int = o[1]
			var th: float = o[2]
			var ya := cy + R * sin(th - pas / 2.0 + 0.012)
			var yb := cy + R * sin(th + pas / 2.0 - 0.012)
			var lum := cos(th)
			var rect := Rect2(Vector2(x0 + 3.0, ya), Vector2(x1 - x0 - 6.0, yb - ya))
			if k < n:
				_plaque(_rangees[k], rect, lum, a, t, police, chiffres, rangs, d)
				if lum > 0.45:
					_rangees[k]["rect"] = rect
			elif k == n:   # la planche de départ : le tour est fini, la manche aussi
				_planche_tex(rect, lum, 5, Color(1.0, 0.45, 0.35))
				_texte_ecrase(police, rect, lum, "⟳ fin de manche", 14, Color(1, 0.85, 0.6, lum))
			else:          # cran sans plaque : du bois nu, la roue reste pleine
				_planche_nue(rect, lum, k, false)
			# joint entre deux planches, et clous sur les cercles de fer
			draw_line(Vector2(x0, ya), Vector2(x1, ya), Color(0, 0, 0, 0.55 * lum), 2.0)
		# cercles de fer le long des bords de la bande, avec leurs rivets
		for cote in [0, 1]:
			# bande de fer illustrée, découpée en tranches pour suivre la courbure (rivets écrasés vers les bords)
			var lf := 10.0
			var bx := x0 - 1.0 if cote == 0 else x1 - lf + 1.0
			var ech := float(tex_fer.get_width()) / lf   # texels par pixel en largeur
			var tranches := 24
			for j in tranches:
				var th0 := -PI / 2.0 + PI * j / tranches
				var th1 := -PI / 2.0 + PI * (j + 1) / tranches
				var y0 := cy + R * sin(th0)
				var y1 := cy + R * sin(th1)
				# position sur la circonférence (en pixels déroulés), qui défile avec la roue
				var s0 := (th0 - ANGLE_REPERE + rot * pas) * R
				var s1 := (th1 - ANGLE_REPERE + rot * pas) * R
				draw_texture_rect_region(tex_fer, Rect2(Vector2(bx, y0), Vector2(lf, y1 - y0 + 0.5)),
					Rect2(Vector2(0, s0 * ech), Vector2(tex_fer.get_width(), (s1 - s0) * ech)),
					Color.WHITE.darkened(0.8 * (1.0 - cos((th0 + th1) / 2.0))))
		# ombre de courbure, en haut et en bas
		for j in 10:
			var f := j / 10.0
			draw_rect(Rect2(Vector2(x0, haut + f * R * 0.35), Vector2(x1 - x0, R * 0.035 + 1.0)), Color(0, 0, 0, 0.45 * (1.0 - f)))
			draw_rect(Rect2(Vector2(x0, bas - (f + 0.1) * R * 0.35), Vector2(x1 - x0, R * 0.035 + 1.0)), Color(0, 0, 0, 0.45 * (1.0 - f)))
		# repère : deux griffes de fer de part et d'autre de la plaque qui agit
		var yr := cy + R * sin(ANGLE_REPERE)
		var hr := R * (sin(ANGLE_REPERE + pas / 2.0) - sin(ANGLE_REPERE - pas / 2.0))
		var lueur := 0.55 + 0.45 * sin(t * 4.0)
		draw_rect(Rect2(Vector2(x0 - 2.0, yr - hr / 2.0), Vector2(x1 - x0 + 4.0, hr)), Color(1, 0.75, 0.3, 0.55 * lueur), false, 2.5)
		var griffe := Donnees.texture("roue/griffe.png")
		for cote in [0, 1]:
			var px := x0 - 3.0 if cote == 0 else x1 + 3.0
			var dir := 1.0 if cote == 0 else -1.0
			if griffe != null:   # griffe de fer illustrée, pointe vers la plaque ; celle de droite en miroir
				var gw := 40.0
				var gh := gw * float(griffe.get_height()) / float(griffe.get_width())
				# la griffe pivote sur sa base : soulevée par le joint qui passe, puis rabattue en rebondissant
				# f : avance dans le cran (0 = plaque centrée, ±0,5 = joint sous la griffe) ; la griffe monte
				# progressivement du côté où la roue arrive, et retombe d'un coup une fois le joint passé
				var f := (rot - roundf(rot)) * sens
				var leve := smoothstep(0.05, 0.5, f)
				var claque := 0.22 * rebond * sin((1.0 - rebond) * 15.0)
				var ang := -(leve * 0.5 + claque) * dir * sens
				var base := Vector2(px - dir * gw * 0.75, yr)
				draw_set_transform_matrix(Transform2D(ang, Vector2(dir, 1.0), 0.0, base))
				draw_texture_rect(griffe, Rect2(Vector2(0.0, -gh / 2.0), Vector2(gw, gh)), false)
				draw_set_transform_matrix(Transform2D.IDENTITY)
			else:
				var pts := PackedVector2Array([Vector2(px - dir * 10.0, yr - 11.0), Vector2(px + dir * 9.0, yr), Vector2(px - dir * 10.0, yr + 11.0)])
				draw_colored_polygon(pts, Color(0.55, 0.52, 0.48))
		# en-tête, par-dessus la roue
		if haut_entete() > 1.0:
			_entete(police, w)

	## Une plaque : la tienne porte l'illustration et le nom ; celle de l'adversaire est retournée
	## (emblème de faction) ; une place libre est une planche nue cloutée.
	## Planche de la bande de roulement sans plaque : bois nu avec un peu de veinure, discret.
	func _planche_nue(rect: Rect2, lum: float, graine: int, trous: bool) -> void:
		_planche_tex(rect, lum, graine, Color(0.85, 0.85, 0.85))
		if trous:
			for x in [rect.position.x + 14.0, rect.end.x - 14.0]:
				draw_circle(Vector2(x, rect.get_center().y), 1.5 * lum + 0.3, Color(0, 0, 0, 0.7 * lum))

	func _plaque(r: Dictionary, rect: Rect2, lum: float, a: float, t: float, police: Font, chiffres: Font,
			rangs: Dictionary, d: DuelMelee) -> void:
		var moi: bool = r["camp"] == 0
		var libre: bool = r["carte"] < 0
		var sombre := 1.0 - lum
		var vole: bool = not ecran.vol.is_empty() and ecran.vol["camp"] == r["camp"] and ecran.vol["carte"] == r["carte"]
		var rentre := false
		for vr in ecran.vols_retour:
			if vr["camp"] == r["camp"] and vr["carte"] == r["carte"]:
				rentre = true
		if vole:   # la plaque vient de partir : l'encoche reste creuse le temps du vol
			draw_rect(rect, Color(0.08, 0.05, 0.03).darkened(0.5 * sombre))
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2.0)), Color(0, 0, 0, 0.6))
			for x in [rect.position.x + 8.0, rect.end.x - 8.0]:
				draw_circle(Vector2(x, rect.get_center().y), 1.6 * lum + 0.4, Color(0, 0, 0, 0.8))
			return
		if r["fait"] or rentre:   # plaque clouée sur sa carte : bois nu, seuls les trous de clous restent
			_planche_nue(rect, lum, int(r["carte"]) * 7 + int(r["camp"]) * 3, true)
			return
		if libre:
			_planche_tex(rect, lum, int(r["valeur"]) * 3, Color(1.05, 1.0, 0.95))
			_texte_ecrase(police, rect, lum, "libre", 14, Color(1, 0.92, 0.75, 0.9 * lum))
			return
		var def: Dictionary = ecran.defs[d.camps[r["camp"]]["cartes"][r["carte"]]["id"]]
		if moi:
			draw_rect(rect, Color(0.12, 0.25, 0.35))
			var tex: Texture2D = Donnees.texture(def.get("image", ""))
			if tex != null:   # une bande de l'illustration, au niveau des visages
				var tw := float(tex.get_width())
				var src_h := tw * rect.size.y / rect.size.x / maxf(0.2, lum)
				var src := Rect2(Vector2(0, tex.get_height() * 0.28 - src_h / 2.0), Vector2(tw, src_h))
				draw_texture_rect_region(tex, rect.grow(-2.0), src, Color(1, 1, 1).darkened(sombre * 0.85))
			# fondu sombre à gauche pour le numéro et le nom
			for j in 6:
				draw_rect(Rect2(rect.position + Vector2(j * rect.size.x * 0.12, 0), Vector2(rect.size.x * 0.12, rect.size.y)),
					Color(0, 0, 0, 0.6 * (1.0 - j / 6.0)))
			var bord := Color(1, 0.8, 0.35, (0.5 + 0.5 * a) * lum) if a > 0.0 else Color(0.5, 0.7, 0.85, 0.7 * lum)
			cadre_cuivre(self, rect, Color.WHITE.darkened(0.8 * sombre))
			if a > 0.0:   # entracte : liseré doré
				draw_rect(rect, Color(bord, bord.a * 0.8), false, 1.5)
			if r["carte"] == ecran.file_sel:
				draw_rect(rect.grow(2.0), Color(1, 0.95, 0.7, lum), false, 3.0)
		else:
			dos_plaque(self, rect, ecran.inc.adverse if ecran.inc != null else "", Color.WHITE.darkened(0.8 * sombre), lum)
		# numéro d'ordre (ou valeur, hors entracte), puis le nom pour mes cartes
		var rang: int = rangs.get(Vector2i(r["camp"], r["carte"]), 0)
		var num := str(rang) if rang > 0 else str(roundi(r["ini"]))
		var taille := int(clampf(rect.size.y / maxf(0.2, lum) * 0.62, 12, 30))
		_texte_ecrase(chiffres, Rect2(rect.position + Vector2(6, 0), Vector2(34, rect.size.y)), lum, num, taille,
			Color(1, 0.84, 0.35, lum) if moi else Color(1, 0.75, 0.65, lum), HORIZONTAL_ALIGNMENT_LEFT)
		if moi:
			_texte_ecrase(police, Rect2(rect.position + Vector2(40, 0), Vector2(rect.size.x - 44, rect.size.y)), lum,
				def["nom"], int(clampf(taille * 0.62, 11, 20)), Color(1, 1, 1, lum), HORIZONTAL_ALIGNMENT_LEFT)

	## Rectangle (coordonnées de l'écran) de la plaque d'une carte, s'il est visible sur la roue.
	func rect_plaque(camp: int, carte: int) -> Rect2:
		for r in _rangees:
			if r["camp"] == camp and r["carte"] == carte and r.has("rect"):
				var q: Rect2 = r["rect"]
				return Rect2(position + q.position, q.size)
		return Rect2()

	## Cadre de cuivre riveté (illustré) autour d'une plaque : découpé en 9, les coins gardent leur forme.
	static func cadre_cuivre(ci: CanvasItem, rect: Rect2, mod := Color.WHITE) -> void:
		var tex := Donnees.texture("roue/cadre_cuivre.png")
		if tex == null:
			ci.draw_rect(rect, Color(0.8, 0.5, 0.3, mod.a), false, 1.5)
			return
		var ts := Vector2(tex.get_size())
		var sm := 64.0                                         # bord du cadre dans l'image
		var dm := clampf(minf(rect.size.x, rect.size.y) * 0.2, 3.0, 9.0)   # bord à l'écran
		var xs := [0.0, sm, ts.x - sm, ts.x]
		var ys := [0.0, sm, ts.y - sm, ts.y]
		var xd := [rect.position.x, rect.position.x + dm, rect.end.x - dm, rect.end.x]
		var yd := [rect.position.y, rect.position.y + dm, rect.end.y - dm, rect.end.y]
		for i in 3:
			for j in 3:
				if i == 1 and j == 1:
					continue
				ci.draw_texture_rect_region(tex, Rect2(xd[i], yd[j], xd[i + 1] - xd[i], yd[j + 1] - yd[j]),
					Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]), mod)

	## Dos d'une plaque adverse. Garde : planche peinte en bleu, fissurée, avec le blason (lanterne dans un écu).
	## `ecrase` : 1 = vue de face, moins = plaque vue en biais sur la roue.
	static func dos_plaque(ci: CanvasItem, rect: Rect2, faction: String, mod := Color.WHITE, ecrase := 1.0) -> void:
		var planche := Donnees.texture("roue/planche_bleue.png")
		var ecu := Donnees.texture("roue/ecu_garde.png")
		if faction == "G" and planche != null and ecu != null:
			var th := float(planche.get_height())
			var lw := minf(float(planche.get_width()), th * rect.size.x / maxf(rect.size.y / maxf(ecrase, 0.3), 1.0))
			ci.draw_texture_rect_region(planche, rect, Rect2(Vector2((planche.get_width() - lw) / 2.0, 0), Vector2(lw, th)), mod)
			var h := rect.size.y * 1.08
			var w := h / maxf(ecrase, 0.3) * float(ecu.get_width()) / float(ecu.get_height())
			ci.draw_texture_rect(ecu, Rect2(rect.get_center() - Vector2(w, h) / 2.0, Vector2(w, h)), false, mod)
			return
		ci.draw_rect(rect, Color(0.38, 0.08, 0.05) * mod)
		var cote := minf(rect.size.y * 0.42, 20.0)
		if cote > 4.0:
			RenduCarte.embleme(ci, rect.get_center(), cote, faction)
		ci.draw_rect(rect, Color(0.9, 0.35, 0.2, 0.6 * mod.a), false, 1.5)

	## Une plaque hors de la roue (en vol, ou clouée sur sa carte) : face visible (illustration et nom)
	## ou dos (emblème de faction), centrée sur l'origine du dessin.
	static func dessiner_plaque(ci: CanvasItem, taille: Vector2, def: Dictionary, moi: bool, face: bool,
			faction: String) -> void:
		var rect := Rect2(-taille / 2.0, taille)
		if not face:
			dos_plaque(ci, rect, faction)
			return
		ci.draw_rect(rect, Color(0.12, 0.25, 0.35) if moi else Color(0.1, 0.18, 0.4))
		if face:
			var tex: Texture2D = Donnees.texture(def.get("image", ""))
			if tex != null:
				var tw := float(tex.get_width())
				var src_h := tw * rect.size.y / rect.size.x
				ci.draw_texture_rect_region(tex, rect.grow(-2.0),
					Rect2(Vector2(0, tex.get_height() * 0.28 - src_h / 2.0), Vector2(tw, src_h)))
			for j in 6:
				ci.draw_rect(Rect2(rect.position + Vector2(j * rect.size.x * 0.12, 0), Vector2(rect.size.x * 0.12, rect.size.y)),
					Color(0, 0, 0, 0.6 * (1.0 - j / 6.0)))
			var police := ThemeDB.fallback_font
			var ts := int(clampf(rect.size.y * 0.42, 9, 20))
			ci.draw_string_outline(police, rect.position + Vector2(6, rect.size.y / 2.0 + ts * 0.36), def.get("nom", ""),
				HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10, ts, 5, Color(0, 0, 0, 0.8))
			ci.draw_string(police, rect.position + Vector2(6, rect.size.y / 2.0 + ts * 0.36), def.get("nom", ""),
				HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10, ts, Color.WHITE)
		if moi:
			cadre_cuivre(ci, rect)
		else:   # adversaire révélé : liseré bleu et acier de la Garde
			ci.draw_rect(rect, Color(0.45, 0.6, 0.95), false, 2.0)
			for x in [rect.position.x + 5.0, rect.end.x - 5.0]:
				ci.draw_circle(Vector2(x, 0), 2.0, Color(0.8, 0.82, 0.86))

	## Texte centré verticalement dans rect et écrasé comme la plaque (vue en biais sur la roue).
	func _texte_ecrase(f: Font, rect: Rect2, lum: float, txt: String, taille: int, col: Color,
			aligne := HORIZONTAL_ALIGNMENT_CENTER) -> void:
		if lum < 0.3:
			return
		draw_set_transform(Vector2(0, rect.get_center().y), 0.0, Vector2(1.0, lum))
		draw_string_outline(f, Vector2(rect.position.x, taille * 0.36), txt, aligne, rect.size.x, taille, 5, Color(0, 0, 0, 0.8 * col.a))
		draw_string(f, Vector2(rect.position.x, taille * 0.36), txt, aligne, rect.size.x, taille, col)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## Hauteur de l'en-tête : il n'existe qu'entre les manches (consigne de placement) ; pendant la
	## manche, la plaque qui vole suffit à dire qui agit, et la roue prend toute la hauteur.
	func haut_entete() -> float:
		return HAUT_SCENE * ease(clampf(ecran.entracte, 0.0, 1.0), 0.5)

	func _entete(police: Font, w: float) -> void:
		var h := haut_entete()
		var a := h / HAUT_SCENE
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.06, 0.045, 0.03))
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.6, 0.48, 0.3, 0.8 * a), false, 2.0)
		var scene := Rect2(Vector2(4, 4), Vector2(w - 8, HAUT_SCENE - 8))
		if a > 0.6:
			var f := (a - 0.6) / 0.4
			draw_string(police, scene.position + Vector2(0, 22), "Ordre d'action", HORIZONTAL_ALIGNMENT_CENTER,
				scene.size.x, int(17 + 5 * ecran.entracte), Color(1, 0.85, 0.45, f))
			var aide := "Touche une carte, puis une place"
			var ta := int(13 + 2 * ecran.entracte)
			while ta > 9 and police.get_string_size(aide, HORIZONTAL_ALIGNMENT_LEFT, -1, ta).x > scene.size.x:
				ta -= 1
			draw_string(police, scene.position + Vector2(0, 44), aide, HORIZONTAL_ALIGNMENT_CENTER, scene.size.x, ta,
				Color(0.85, 0.8, 0.65, f))
		draw_line(Vector2(0, h), Vector2(w, h), Color(1, 0.8, 0.35, a), 2.0)

	## Un appui bref touche une plaque ; un glissement vertical fait tourner la roue (entracte).
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_appui = event.position
				_glisse = false
				accept_event()
				return
			var glisse := _glisse
			_appui = Vector2.INF
			_glisse = false
			if glisse:
				accept_event()
				return
			for r in _rangees:
				if r.has("rect") and (r["rect"] as Rect2).has_point(event.position):
					ecran.toucher_file(r)
					accept_event()
					return
		elif event is InputEventMouseMotion and _appui != Vector2.INF and ecran.etat_b == "placement":
			if not _glisse and absf(event.position.y - _appui.y) > 10.0:
				_glisse = true
			if _glisse:
				var R := (size.y - haut_entete() - 8.0) / 2.0
				var pas := TAU / maxi(CRANS_MIN, _rangees.size() + 1)
				defile = clampf(defile - event.relative.y / (R * pas), -2.0, maxf(0.0, _rangees.size() - 3.0))
				accept_event()


# =============================================================================
## Petite grille d'un motif de légendaire (grimoire) : cases colorées par famille,
## lettres des familles seulement si la légendaire est connue.
class MotifMini extends Control:
	var motif: Array = []
	var connu := false
	const COULEURS := {"vermine": Color(0.55, 0.42, 0.3), "mutation": Color(0.45, 0.6, 0.2),
		"ingenieurs": Color(0.55, 0.5, 0.35), "assassin": Color(0.45, 0.2, 0.25), "formation": Color(0.3, 0.4, 0.6),
		"entrainement": Color(0.55, 0.35, 0.2), "loyaute": Color(0.6, 0.5, 0.2), "magie": Color(0.45, 0.3, 0.6)}

	func _draw() -> void:
		var police := ThemeDB.fallback_font
		var c := minf(size.y / 2.0, 40.0)
		for e in motif:
			var k: Vector2i = e["case"]
			var r := Rect2(Vector2(k) * c + Vector2(2, 2), Vector2.ONE * (c - 4))
			var f: String = e["famille"]
			var precise := String(e.get("carte", "")) != ""   # une carte précise : case dorée, étoile
			var par_type: bool = not e.get("types", []).is_empty()   # des types (Équipement, Matériel…) : case bleu acier
			var fond: Color = Color(0.7, 0.55, 0.2) if precise else (Color(0.3, 0.42, 0.55) if par_type else COULEURS.get(f, Color.GRAY))
			draw_rect(r, fond if connu or precise else Color(0.25, 0.3, 0.4))
			draw_rect(r, Color(0.6, 0.85, 1.0, 0.8), false, 1.5)
			var lettre := "★" if precise else ("É" if par_type else (Cartes.nom_famille(f).substr(0, 1) if connu else "?"))
			draw_string(police, r.position + Vector2(0, r.size.y * 0.68), lettre, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color.WHITE)


## Plongée (prototype) : la caméra fonce dans un trou (rebord illustré de la zone), puis descend un
## tunnel fait du même rebord répété, de plus en plus sombre ; des poussières remontent, un compteur de
## profondeur défile, et une lueur grandit au fond jusqu'à remplir l'écran. `milieu` est appelé quand
## l'écran est couvert (on change ce qu'il y a derrière), `fin` quand la plongée a disparu.
class Plongee extends Control:
	const ZOOM := 0.75
	const TUNNEL := 1.9
	const SORTIE := 0.65
	var t := 0.0
	var centre0 := Vector2.ZERO
	var rayon0 := 60.0
	var z := 1
	var trou: Dictionary
	var tex: Texture2D
	var profondeur0 := 0
	var milieu := Callable()
	var fin := Callable()
	var titre := ""
	var milieu_fait := false
	var poussieres: Array = []

	static func lancer(parent: Control, centre_global: Vector2, rayon: float, zone: int, prof: int,
			au_milieu: Callable, a_la_fin: Callable, texte: String) -> void:
		var p := Plongee.new()
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.z = clampi(zone, 1, 3)
		p.trou = OptionCarte.TROUS[p.z - 1]
		p.tex = Donnees.texture(p.trou["image"])
		p.profondeur0 = prof
		p.milieu = au_milieu
		p.fin = a_la_fin
		p.titre = texte
		parent.add_child(p)
		p.centre0 = p.get_global_transform().affine_inverse() * centre_global
		p.rayon0 = rayon
		for i in 70:
			p.poussieres.append({"a": randf() * TAU, "z": randf_range(0.3, 6.0), "v": randf_range(0.7, 1.4)})

	func _process(delta: float) -> void:
		t += delta
		if not milieu_fait and t >= ZOOM + TUNNEL:
			milieu_fait = true
			if milieu.is_valid():
				milieu.call()
		if t >= ZOOM + TUNNEL + SORTIE:
			queue_free()
			if fin.is_valid():
				fin.call()
			return
		modulate.a = 1.0 - clampf((t - ZOOM - TUNNEL) / SORTIE, 0.0, 1.0)   # tout s'efface sur le nouvel écran
		queue_redraw()

	## Distance parcourue dans le tunnel (en anneaux) : accélère puis ralentit à l'approche du fond.
	func _avance() -> float:
		var u := clampf((t - ZOOM) / TUNNEL, 0.0, 1.0)
		return 0.85 + 7.0 * (u * u * (3.0 - 2.0 * u)) + 1.4 * u

	## Rotation d'un anneau au suivant (la tombe, carrée, tourne à peine).
	func _tour() -> float:
		return 0.12 if z == 2 else 0.9

	func _anneau(c: Vector2, r: float, rot: float, teinte: Color) -> void:
		var s: float = r / float(trou["rayon"])
		draw_set_transform(c, rot, Vector2(s, s))
		draw_texture(tex, -trou["centre"], teinte)
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var ecr := size
		var c := ecr / 2.0
		var police := ThemeDB.fallback_font
		var paroi: Color = [Color(0.11, 0.075, 0.05), Color(0.12, 0.115, 0.1), Color(0.075, 0.05, 0.1)][z - 1]
		var lueur: Color = [Color(1.0, 0.8, 0.5), Color(1.0, 0.92, 0.75), Color(0.6, 0.9, 1.0)][z - 1]
		if t < ZOOM:   # 1. la caméra fonce dans le trou choisi
			var u := t / ZOOM
			var e := u * u * u
			var cc := centre0.lerp(c, smoothstep(0.0, 1.0, u))
			var r := lerpf(rayon0, ecr.y * 0.3 / 0.27, e)   # finit là où le tunnel reprend (premier anneau)
			draw_rect(Rect2(Vector2.ZERO, ecr), Color(0, 0, 0, 0.75 * u))
			draw_circle(cc, r * 1.02, Color(0.02, 0.02, 0.02))
			# le premier anneau du tunnel apparaît déjà au fond
			if tex != null:
				_anneau(cc, r * 0.27 / 1.27, _tour(), Color(0.95, 0.95, 0.95, u))
				_anneau(cc, r, 0.0, Color.WHITE)
			return
		draw_rect(Rect2(Vector2.ZERO, ecr), Color(0.01, 0.01, 0.01))
		var p := _avance()
		var f := ecr.y * 0.3   # rayon à l'écran d'un anneau à la profondeur 1
		var u := clampf((t - ZOOM) / TUNNEL, 0.0, 1.0)
		# lueur au fond, qui grandit vers la fin
		var lr := f * (0.15 + 3.0 * pow(u, 3.0))
		for k in 6:
			draw_circle(c, lr * (1.0 + k * 0.35), Color(lueur, (0.05 + 0.5 * u * u) / (k + 1.5)))
		# anneaux du lointain vers le proche ; entre deux anneaux, la paroi (plus sombre au loin)
		var n := 9
		var frac := fposmod(p, 1.0)
		var base := floori(p)
		for k in range(n - 1, -1, -1):
			var zz := float(k) + 1.0 - frac + 0.12
			var r := f / zz
			var eclat := clampf(1.6 / (zz + 0.4), 0.0, 1.0) * (1.0 - 0.6 * u * u) + 0.35 * u * u / (zz + 0.5)
			var r_proche := f / maxf(zz - 1.0, 0.05)
			# paroi entre cet anneau et le suivant (vers nous)
			var ep := minf(r_proche, ecr.length()) - r * 1.02
			if ep > 0.0:
				draw_arc(c, r * 1.02 + ep / 2.0, 0.0, TAU, 64, paroi * Color(eclat, eclat, eclat), ep + 2.0)
			if tex != null:
				var a := clampf((zz - 0.12) * 8.0, 0.0, 1.0) * clampf((n - zz) / 1.5, 0.0, 1.0)
				_anneau(c, r, (base + k) * _tour(), Color(eclat, eclat, eclat, a))
		# poussières et gouttes qui remontent vers l'écran
		for q in poussieres:
			var zz: float = fposmod(q["z"] - p * 1.6 * q["v"], 6.0) + 0.25
			var d := Vector2.from_angle(q["a"])
			var r1 := f * 1.1 / zz
			var r2 := f * 1.1 / (zz + 0.25)
			var al := clampf(0.8 / zz, 0.0, 0.5) * clampf(u * 4.0, 0.0, 1.0)
			draw_line(c + d * r2, c + d * r1, Color(lueur, al), clampf(2.5 / zz, 1.0, 4.0))
		# compteur de profondeur
		var m := profondeur0 + int(15.0 * u)
		draw_string_outline(police, Vector2(0, ecr.y - 40), "−%d m" % m, HORIZONTAL_ALIGNMENT_CENTER, ecr.x, 28, 6, Color(0, 0, 0, 0.8))
		draw_string(police, Vector2(0, ecr.y - 40), "−%d m" % m, HORIZONTAL_ALIGNMENT_CENTER, ecr.x, 28, Color(0.9, 0.85, 0.7, 0.85))
		# 3. on débouche : la lueur couvre l'écran, puis s'efface sur ce qu'il y a derrière
		var s := clampf((t - ZOOM - TUNNEL * 0.8) / (TUNNEL * 0.2), 0.0, 1.0)
		var sortie := clampf((t - ZOOM - TUNNEL) / SORTIE, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, ecr), Color(lueur.lerp(Color.WHITE, 0.3), s * 0.92))
		if titre != "":
			var at := clampf(u * 3.0 - 1.2, 0.0, 1.0)
			var y := ecr.y * 0.42
			for ligne in titre.split("\n"):
				draw_string_outline(police, Vector2(0, y), ligne, HORIZONTAL_ALIGNMENT_CENTER, ecr.x, 52, 10, Color(0, 0, 0, at))
				draw_string(police, Vector2(0, y), ligne, HORIZONTAL_ALIGNMENT_CENTER, ecr.x, 52, Color(0.95, 0.85, 0.6, at))
				y += 64


## Vue en grand d'un trou touché : sa récompense monte du fond jusqu'au centre de l'écran, le reste se grise.
## « Prendre » valide le choix (une carte s'envole alors vers le plateau), « Retour » ou un toucher sur le
## fond grisé la fait redescendre dans son trou.
class VueChoix extends Control:
	const DUREE := 0.35
	var ecran
	var source: OptionCarte
	var grande: OptionCarte
	var titre: Label
	var texte: Label
	var boutons: HBoxContainer
	var t := 0.0
	var sens := 1.0
	var depart := Rect2()
	var cible := Rect2()

	static func ouvrir(e, o: OptionCarte) -> void:
		if o.option.get("type", "") == "recrutement":
			VueRecrutement.ouvrir(e, o)
			return
		var v := VueChoix.new()
		v.ecran = e
		v.source = o
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.mouse_filter = Control.MOUSE_FILTER_STOP
		e.add_child(v)
		v._construire()

	func _construire() -> void:
		var ecr := get_viewport_rect().size
		var g := source.get_global_transform()
		var zc: Rect2 = source.zone_carte if source.zone_carte.size.x > 0.0 else Rect2(source.size * 0.2, source.size * 0.6)
		depart = Rect2(g * zc.position, zc.size * g.get_scale())
		var type: String = source.option.get("type", "")
		var hg := minf(ecr.y * (0.74 if type == "groupe" else 0.66), 540.0 if type == "groupe" else 470.0)
		var larg := hg * 0.81 if type in ["carte", "amelioration"] else hg
		var largeur_txt := 330.0
		var x0 := (ecr.x - (larg + 30.0 + largeur_txt)) / 2.0
		cible = Rect2(Vector2(x0, (ecr.y - hg) / 2.0 - 20.0), Vector2(larg, hg))
		grande = OptionCarte.new(ecran, source.option, source.action, cible.size, -1)
		grande.grand = true
		grande.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grande.scale = Vector2.ONE
		grande.modulate = Color.WHITE
		add_child(grande)
		titre = Label.new()
		titre.position = Vector2(cible.end.x + 30.0, cible.position.y + 20.0)
		titre.size = Vector2(largeur_txt, 40.0)
		titre.add_theme_font_size_override("font_size", 32)
		titre.add_theme_color_override("font_color", Color(0.98, 0.82, 0.42))
		titre.add_theme_constant_override("outline_size", 6)
		titre.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		add_child(titre)
		texte = Label.new()
		texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texte.position = Vector2(cible.end.x + 30.0, cible.position.y + 70.0)
		texte.size = Vector2(largeur_txt, hg - 90.0)
		texte.add_theme_font_size_override("font_size", 21)
		texte.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
		texte.add_theme_constant_override("outline_size", 5)
		texte.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(texte)
		boutons = HBoxContainer.new()
		boutons.add_theme_constant_override("separation", 18)
		var prendre := Button.new()
		prendre.text = "Affronter" if type == "groupe" else "Prendre"
		prendre.theme_type_variation = "BoutonAction"
		prendre.custom_minimum_size = Vector2(190, 58)
		prendre.add_theme_font_size_override("font_size", 24)
		prendre.pressed.connect(_prendre)
		var retour := Button.new()
		retour.text = "Retour"
		retour.custom_minimum_size = Vector2(150, 58)
		retour.add_theme_font_size_override("font_size", 22)
		retour.pressed.connect(_retour)
		boutons.add_child(retour)
		boutons.add_child(prendre)
		boutons.position = Vector2(cible.end.x + 30.0, cible.end.y - 58.0)
		add_child(boutons)
		_placer(0.0)

	func _placer(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 3.0)
		grande.position = depart.position.lerp(cible.position, e)
		grande.size = depart.size.lerp(cible.size, e)
		grande.pivot_offset = Vector2.ZERO
		grande.scale = Vector2.ONE
		var a := clampf(u * 1.6 - 0.5, 0.0, 1.0)
		texte.modulate.a = a
		titre.modulate.a = a
		boutons.modulate.a = a
		var morceaux := grande.detail_txt.split("\n", true, 1)
		titre.text = morceaux[0]
		texte.text = morceaux[1] if morceaux.size() > 1 else ""
		if grande.option.get("type", "") == "groupe":
			texte.text += "\n\nTouche une carte pour la lire."
		queue_redraw()

	func _process(delta: float) -> void:
		t = clampf(t + sens * delta / DUREE, 0.0, 1.0)
		_placer(t)
		if sens < 0.0 and t <= 0.0:
			queue_free()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.02, 0.82 * t))
		if t > 0.6:   # panneau de cuir sous le texte et les boutons, une fois la carte presque arrivée
			var p := Rect2(titre.position - Vector2(18, 16), Vector2(texte.size.x + 36, cible.end.y - titre.position.y + 32))
			draw_style_box(Donnees.style_panneau(10), p)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and t >= 1.0:
			accept_event()
			var p: Vector2 = ev.position - grande.position
			for cg in grande.cases_groupe:   # une carte du groupe touchée : sa fiche, par-dessus
				for r in cg[0]:
					if r.has_point(p):
						_fiche(cg[1])
						return
			if Rect2(Vector2.ZERO, grande.size).has_point(p):
				return
			_retour()

	## Fiche d'une carte adverse : en grand, avec son texte ; un toucher n'importe où la referme.
	func _fiche(carte: Dictionary) -> void:
		Sons.jouer("carte", -8.0)
		var d: Dictionary = ecran.defs[carte["id"]]
		var f := ColorRect.new()
		f.color = Color(0.01, 0.01, 0.01, 0.75)
		f.set_anchors_preset(Control.PRESET_FULL_RECT)
		f.size = size
		f.mouse_filter = Control.MOUSE_FILTER_STOP
		f.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed:
				f.queue_free())
		add_child(f)
		var panneau := PanelContainer.new()
		panneau.add_theme_stylebox_override("panel", Donnees.style_panneau(14))
		panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hg := minf(size.y * 0.74, 520.0)
		var g := GrandeCarte.new(d, int(carte["niveau"]), Cartes.valeurs(d, carte))
		g.custom_minimum_size = Vector2(hg * 0.81, hg)
		var m := MarginContainer.new()
		for cote in ["left", "top", "right", "bottom"]:
			m.add_theme_constant_override("margin_" + cote, 14)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(g)
		h.add_child(m)
		var l := Label.new()
		l.text = "%s — niveau %d\n%s\n%s\n\n%s" % [d["nom"], carte["niveau"], Cartes.texte_types(d), Cartes.texte_familles(d),
			Cartes.resume(d, int(carte["niveau"]))]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(320, 0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.add_theme_font_size_override("font_size", 19)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
		panneau.add_child(h)
		f.add_child(panneau)
		panneau.reset_size()
		panneau.position = (size - panneau.get_combined_minimum_size()) / 2.0

	func _retour() -> void:
		Sons.jouer("clic", -8.0, 0.03)
		sens = -1.0
		boutons.mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _prendre() -> void:
		Sons.jouer("clic", -6.0, 0.03)
		ecran.vise_choix = -1
		var o: Dictionary = source.option
		var depuis := Rect2(grande.global_position, grande.size)
		var action: Callable = source.action
		queue_free()
		if o.get("type", "") == "carte" and ecran.has_method("lancer_recrue"):
			ecran.lancer_recrue(o, depuis, action)
		else:
			action.call()


## Fenêtre de recrutement : les recrues proposées côte à côte, chacune avec son texte. Toucher une carte la
## désigne, « Recruter » la prend (elle s'envole vers le plateau) ; « Retour » ou un toucher hors des cartes referme.
class VueRecrutement extends Control:
	const DUREE := 0.35
	var ecran
	var source: OptionCarte
	var cartes: Array = []    # OptionCarte en grand, une par recrue
	var textes: Array = []    # Label sous chaque carte
	var cibles: Array = []    # Rect2 d'arrivée de chaque carte
	var choisie := -1
	var titre: Label
	var boutons: HBoxContainer
	var recruter: Button
	var depart := Rect2()
	var t := 0.0
	var sens := 1.0

	static func ouvrir(e, o: OptionCarte) -> void:
		var v := VueRecrutement.new()
		v.ecran = e
		v.source = o
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.mouse_filter = Control.MOUSE_FILTER_STOP
		e.add_child(v)
		v._construire()

	func _construire() -> void:
		var ecr := get_viewport_rect().size
		var g := source.get_global_transform()
		var zc: Rect2 = source.zone_carte if source.zone_carte.size.x > 0.0 else Rect2(source.size * 0.2, source.size * 0.6)
		depart = Rect2(g * zc.position, zc.size * g.get_scale())
		var choix: Array = source.option.get("choix", [])
		var nb := maxi(1, choix.size())
		var ecart := 36.0
		var h := minf(ecr.y * 0.48, 420.0)
		var w := minf(h * 0.81, (ecr.x - 80.0 - ecart * (nb - 1)) / nb)
		h = w / 0.81
		var x0 := (ecr.x - (w * nb + ecart * (nb - 1))) / 2.0
		var y0 := 100.0
		titre = Label.new()
		titre.text = "Recrutement"
		titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		titre.position = Vector2(0, 22)
		titre.size = Vector2(ecr.x, 46)
		titre.add_theme_font_size_override("font_size", 36)
		titre.add_theme_color_override("font_color", Color(0.98, 0.82, 0.42))
		titre.add_theme_constant_override("outline_size", 7)
		titre.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(titre)
		var k: int = source.indice
		for j in choix.size():
			var r := Rect2(Vector2(x0 + j * (w + ecart), y0), Vector2(w, h))
			cibles.append(r)
			var jj := j
			var action := func(): ecran.inc.choisir_option(k, jj); ecran.message = ""; ecran.rafraichir()
			var c := OptionCarte.new(ecran, choix[j], action, r.size, -1)
			c.grand = true
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.scale = Vector2.ONE
			c.modulate = Color.WHITE
			add_child(c)
			cartes.append(c)
			var l := Label.new()
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.position = Vector2(r.position.x - ecart * 0.4, r.end.y + 12.0)
			l.size = Vector2(w + ecart * 0.8, maxf(60.0, ecr.y - r.end.y - 100.0))
			l.clip_text = true
			l.add_theme_font_size_override("font_size", 17)
			l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
			l.add_theme_constant_override("outline_size", 5)
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
			textes.append(l)
		boutons = HBoxContainer.new()
		boutons.add_theme_constant_override("separation", 18)
		var retour := Button.new()
		retour.text = "Retour"
		retour.custom_minimum_size = Vector2(150, 58)
		retour.add_theme_font_size_override("font_size", 22)
		retour.pressed.connect(_retour)
		recruter = Button.new()
		recruter.text = "Recruter"
		recruter.theme_type_variation = "BoutonAction"
		recruter.custom_minimum_size = Vector2(190, 58)
		recruter.add_theme_font_size_override("font_size", 24)
		recruter.disabled = true
		recruter.pressed.connect(_prendre)
		boutons.add_child(retour)
		boutons.add_child(recruter)
		boutons.position = Vector2((ecr.x - 358.0) / 2.0, ecr.y - 76.0)
		add_child(boutons)
		_placer(0.0)

	func _placer(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 3.0)
		var a := clampf(u * 1.6 - 0.5, 0.0, 1.0)
		for j in cartes.size():
			var c: OptionCarte = cartes[j]
			var r: Rect2 = cibles[j]
			if j == choisie:
				r = r.grow(6.0)
			c.position = depart.position.lerp(r.position, e) if u < 1.0 else c.position.lerp(r.position, 0.3)
			c.size = depart.size.lerp(r.size, e) if u < 1.0 else c.size.lerp(r.size, 0.3)
			c.self_modulate = Color.WHITE if choisie < 0 or choisie == j else Color(0.55, 0.55, 0.55)
			var l: Label = textes[j]
			l.modulate.a = a
			l.text = c.detail_txt
		titre.modulate.a = a
		boutons.modulate.a = a
		queue_redraw()

	func _process(delta: float) -> void:
		t = clampf(t + sens * delta / DUREE, 0.0, 1.0)
		_placer(t)
		if sens < 0.0 and t <= 0.0:
			queue_free()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.02, 0.85 * t))
		if t > 0.6:
			for j in textes.size():   # cuir sous le texte de chaque recrue
				var l: Label = textes[j]
				draw_style_box(Donnees.style_panneau(8), Rect2(l.position - Vector2(4, 4), l.size + Vector2(8, 4)))
		if choisie >= 0 and t >= 1.0:   # halo doré autour de la recrue désignée
			var r: Rect2 = Rect2(cartes[choisie].position, cartes[choisie].size)
			var al := 0.55 + 0.25 * sin(Time.get_ticks_msec() / 180.0)
			for k in 3:
				draw_rect(r.grow(4 + k * 5), Color(1, 0.8, 0.35, al / (k + 1.5)), false, 4.0)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and t >= 1.0:
			accept_event()
			for j in cartes.size():
				if Rect2(cartes[j].position, cartes[j].size).has_point(ev.position) \
						or Rect2(textes[j].position, textes[j].size).has_point(ev.position):
					if choisie == j:   # second toucher sur la même recrue : on la prend
						_prendre()
					else:
						Sons.jouer("carte", -8.0)
						choisie = j
						recruter.disabled = false
					return
			_retour()

	func _retour() -> void:
		Sons.jouer("clic", -8.0, 0.03)
		sens = -1.0
		boutons.mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _prendre() -> void:
		if choisie < 0:
			return
		Sons.jouer("clic", -6.0, 0.03)
		ecran.vise_choix = -1
		var c: OptionCarte = cartes[choisie]
		var depuis := Rect2(c.global_position, c.size)
		queue_free()
		if ecran.has_method("lancer_recrue"):
			ecran.lancer_recrue(c.option, depuis, c.action)
		else:
			c.action.call()
