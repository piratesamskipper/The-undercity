class_name CadreBois
extends RefCounted
## Cadre en bois de récupération (« bric et broc ») dessiné autour d'un rectangle :
## planches dépareillées un peu de travers, veinures, clous, cordes aux coins, pièces rapportées.

const TEINTES := [
	Color(0.46, 0.31, 0.18), Color(0.53, 0.37, 0.21), Color(0.39, 0.26, 0.15),
	Color(0.58, 0.43, 0.26), Color(0.43, 0.33, 0.23), Color(0.5, 0.39, 0.27), Color(0.35, 0.3, 0.24),
]


## Planches illustrées (jeu/images/cadre/planche_N.png) : si elles existent, le cadre est fait avec elles.
static var _planches: Array = []
static var _planches_lues := false


static func planches() -> Array:
	if not _planches_lues:
		_planches_lues = true
		for i in range(1, 10):
			var chemin := "res://images/cadre/planche_%d.png" % i
			if ResourceLoader.exists(chemin):
				_planches.append(load(chemin))
	return _planches


## Teinte du bois selon la faction (multipliée sur les planches désaturées) : sépia et rouille
## pour les Hommes-rats, bleu roi pour la Garde.
const TEINTES_FACTION := {"HR": Color(1.0, 0.7, 0.45), "G": Color(0.58, 0.7, 1.0)}
static var _desaturees: Array = []


## Planches en niveaux de gris, à teinter par faction.
static func planches_grises() -> Array:
	if _desaturees.is_empty():
		for tex in planches():
			var img: Image = (tex as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.adjust_bcs(1.15, 1.1, 0.0)
			_desaturees.append(ImageTexture.create_from_image(img))
	return _desaturees


## Skins du cadre : par faction, de longues poutres illustrées (une par côté). Un nouveau skin = de nouvelles images,
## la forme du cadre (pose des poutres, coins croisés, ombres) reste celle du code.
## Chaque poutre : [image, haut du corps, bas du corps] en pixels de l'image ; le corps (sans les cordes
## qui pendent) fait l'épaisseur du cadre, le reste déborde.
const SKINS := {
	"HR": [["res://images/cadre/poutre_rats_1.png", 53, 224], ["res://images/cadre/poutre_rats_2.png", 147, 258]],
	"G": [["res://images/cadre/poutre_garde_1.png", 26, 193], ["res://images/cadre/poutre_garde_2.png", 31, 207]],
}
static var _poutres := {}


static func poutres(skin: String) -> Array:
	if not _poutres.has(skin):
		var l: Array = []
		for p in SKINS.get(skin, []):
			if ResourceLoader.exists(p[0]):
				l.append({"tex": load(p[0]), "haut": float(p[1]), "bas": float(p[2])})
		_poutres[skin] = l
	return _poutres[skin]


## Dessine le cadre autour de `r` (le cadre déborde vers l'extérieur d'environ `ep` pixels).
## `faction` : HR ou G pour teinter le bois ; vide, les planches gardent leurs couleurs d'origine.
static func dessiner(ci: CanvasItem, r: Rect2, graine: int, ep := 24.0, faction := "") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	# ombre portée douce : le cadre est décollé du décor, la lumière vient d'en haut à gauche
	for i in 8:
		var g := ep + 4.0 + i * 2.5
		ci.draw_rect(r.grow(g).grow_individual(-6, -6, 12, 16), Color(0, 0, 0, 0.09))
	if not poutres(faction).is_empty():
		_dessiner_poutres(ci, r, rng, ep, poutres(faction))
		return
	if not planches().is_empty():
		_dessiner_illustre(ci, r, rng, ep, faction)
		return
	# côtés : haut, bas, gauche, droite (le haut et le bas débordent sur les coins)
	var cotes := [
		[Vector2(r.position.x - ep - 6, r.position.y - ep), r.size.x + 2 * ep + 12, true],
		[Vector2(r.position.x - ep - 4, r.end.y), r.size.x + 2 * ep + 8, true],
		[Vector2(r.position.x - ep, r.position.y - 2), r.size.y + 4, false],
		[Vector2(r.end.x, r.position.y - 2), r.size.y + 4, false],
	]
	for c in cotes:
		_cote(ci, rng, c[0], c[1], ep, c[2])
	# pièces rapportées : une ou deux planchettes clouées en travers
	for i in rng.randi_range(1, 2):
		var horiz := rng.randf() < 0.5
		var p: Vector2
		if horiz:
			p = Vector2(rng.randf_range(r.position.x, r.end.x - 60), r.position.y - ep - 4 if rng.randf() < 0.5 else r.end.y - 2)
			_planche(ci, rng, p, Vector2(rng.randf_range(40, 70), ep * 0.6 + 6), rng.randf_range(-0.12, 0.12))
		else:
			p = Vector2(r.position.x - ep - 3 if rng.randf() < 0.5 else r.end.x - 2, rng.randf_range(r.position.y, r.end.y - 60))
			_planche(ci, rng, p, Vector2(ep * 0.6 + 6, rng.randf_range(40, 70)), rng.randf_range(-0.12, 0.12))
	# cordes ou ferrures aux coins
	var coins := [r.position - Vector2(ep / 2, ep / 2), Vector2(r.end.x + ep / 2, r.position.y - ep / 2),
		Vector2(r.position.x - ep / 2, r.end.y + ep / 2), r.end + Vector2(ep / 2, ep / 2)]
	for k in coins:
		if rng.randf() < 0.6:
			_corde(ci, rng, k, ep)
		else:
			_ferrure(ci, rng, k, ep)
	# filet sombre entre le cadre et le plateau
	ci.draw_rect(r.grow(1), Color(0.08, 0.05, 0.03), false, 3.0)


## Un côté fait de 1 à 3 planches de longueurs et teintes différentes.
static func _cote(ci: CanvasItem, rng: RandomNumberGenerator, depart: Vector2, longueur: float, ep: float,
		horiz: bool) -> void:
	var reste := longueur
	var pos := depart
	while reste > 10:
		var l := minf(reste, rng.randf_range(longueur * 0.35, longueur * 0.8))
		if reste - l < 40:
			l = reste
		var epais := ep + rng.randf_range(-3, 3)
		var taille := Vector2(l, epais) if horiz else Vector2(epais, l)
		var decal := Vector2(0, rng.randf_range(-2, 2)) if horiz else Vector2(rng.randf_range(-2, 2), 0)
		_planche(ci, rng, pos + decal, taille, rng.randf_range(-0.012, 0.012))
		pos += Vector2(l - rng.randf_range(2, 8), 0) if horiz else Vector2(0, l - rng.randf_range(2, 8))
		reste -= l - 4


## Une planche : teinte, veinures, bords éclairé/ombré, nœud éventuel, clous aux extrémités.
static func _planche(ci: CanvasItem, rng: RandomNumberGenerator, pos: Vector2, taille: Vector2, angle: float) -> void:
	var col: Color = TEINTES[rng.randi() % TEINTES.size()].darkened(rng.randf_range(0.0, 0.15))
	ci.draw_set_transform(pos + taille / 2.0, angle, Vector2.ONE)
	var r := Rect2(-taille / 2.0, taille)
	ci.draw_rect(r, col)
	var horiz := taille.x >= taille.y
	# veinures
	for i in rng.randi_range(3, 5):
		var f := rng.randf_range(0.15, 0.85)
		var c2 := col.darkened(rng.randf_range(0.15, 0.35))
		c2.a = 0.7
		if horiz:
			var y := r.position.y + taille.y * f
			ci.draw_line(Vector2(r.position.x + 2, y), Vector2(r.end.x - 2, y + rng.randf_range(-1.5, 1.5)), c2, 1.0)
		else:
			var x := r.position.x + taille.x * f
			ci.draw_line(Vector2(x, r.position.y + 2), Vector2(x + rng.randf_range(-1.5, 1.5), r.end.y - 2), c2, 1.0)
	# nœud du bois
	if rng.randf() < 0.5:
		var n := r.position + Vector2(rng.randf_range(0.2, 0.8) * taille.x, rng.randf_range(0.3, 0.7) * taille.y)
		ci.draw_arc(n, 3.5, 0, TAU, 10, col.darkened(0.4), 1.2)
		ci.draw_circle(n, 1.5, col.darkened(0.5))
	# bords
	ci.draw_rect(r, col.darkened(0.55), false, 1.5)
	if horiz:
		ci.draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), col.lightened(0.18), 1.0)
	else:
		ci.draw_line(r.position + Vector2(1, 1), Vector2(r.position.x + 1, r.end.y - 1), col.lightened(0.18), 1.0)
	# clous aux deux bouts
	var bouts := [Vector2(r.position.x + 6, 0), Vector2(r.end.x - 6, 0)] if horiz \
		else [Vector2(0, r.position.y + 6), Vector2(0, r.end.y - 6)]
	for b in bouts:
		var c: Vector2 = b + (Vector2(0, rng.randf_range(-2, 2)) if horiz else Vector2(rng.randf_range(-2, 2), 0))
		ci.draw_circle(c, 2.6, Color(0.25, 0.25, 0.27))
		ci.draw_circle(c - Vector2(0.7, 0.7), 1.1, Color(0.62, 0.6, 0.58))
		if rng.randf() < 0.35:   # trace de rouille
			ci.draw_circle(c + Vector2(1.5, 2.5), 1.8, Color(0.45, 0.2, 0.08, 0.5))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Corde enroulée en travers d'un coin.
static func _corde(ci: CanvasItem, rng: RandomNumberGenerator, c: Vector2, ep: float) -> void:
	var col := Color(0.62, 0.52, 0.34)
	var t := ep * 0.75
	for i in 4:
		var o := (i - 1.5) * 4.0
		ci.draw_line(c + Vector2(-t, -t + o), c + Vector2(t, t + o), col.darkened(0.45), 4.0)
		ci.draw_line(c + Vector2(-t, -t + o), c + Vector2(t, t + o), col, 2.5)
	ci.draw_line(c + Vector2(t * 0.6, t * 0.6), c + Vector2(t * 0.9, t * 1.5 + rng.randf_range(0, 6)), col.darkened(0.2), 2.0)


## Ferrure de coin rouillée avec rivets.
static func _ferrure(ci: CanvasItem, rng: RandomNumberGenerator, c: Vector2, ep: float) -> void:
	var t := ep * 0.8
	var fer := Color(0.28, 0.27, 0.27).lerp(Color(0.42, 0.22, 0.1), rng.randf_range(0.1, 0.5))
	ci.draw_rect(Rect2(c - Vector2(t, t), Vector2(t * 2, t * 2)), fer)
	ci.draw_rect(Rect2(c - Vector2(t, t), Vector2(t * 2, t * 2)), fer.darkened(0.5), false, 1.5)
	for k in [Vector2(-0.55, -0.55), Vector2(0.55, -0.55), Vector2(-0.55, 0.55), Vector2(0.55, 0.55)]:
		ci.draw_circle(c + k * t, 2.2, Color(0.55, 0.53, 0.5))


## Cadre fait des planches illustrées : montants d'abord, traverses par-dessus (elles couvrent les coins).
static func _dessiner_illustre(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, ep: float,
		faction := "") -> void:
	var th := ep * 1.45   # les planches débordent un peu de la bande du cadre, comme du bois rapporté
	var texs: Array = planches_grises() if TEINTES_FACTION.has(faction) else _planches
	var teinte: Color = TEINTES_FACTION.get(faction, Color.WHITE)
	# paroi intérieure du bac : le bois descend vers les cases (bande sombre sous les planches)
	ci.draw_rect(r.grow(5), teinte * Color(0.22, 0.2, 0.18), false, 10.0)
	_bande(ci, rng, Vector2(r.position.x - ep / 2.0, r.position.y - ep), r.size.y + 2 * ep, th, false, texs, teinte)
	_bande(ci, rng, Vector2(r.end.x + ep / 2.0, r.position.y - ep), r.size.y + 2 * ep, th, false, texs, teinte)
	_bande(ci, rng, Vector2(r.position.x - ep - 8, r.position.y - ep / 2.0), r.size.x + 2 * ep + 16, th, true, texs, teinte)
	_bande(ci, rng, Vector2(r.position.x - ep - 8, r.end.y + ep / 2.0), r.size.x + 2 * ep + 16, th, true, texs, teinte)
	ci.draw_rect(r.grow(1), Color(0.03, 0.03, 0.04), false, 3.0)
	# arêtes intérieures : celles du bas et de droite font face à la lumière, celles du haut et de gauche sont dans l'ombre
	ci.draw_line(Vector2(r.position.x, r.end.y + 3), r.end + Vector2(3, 3), Color(1, 0.95, 0.85, 0.22), 2.0)
	ci.draw_line(Vector2(r.end.x + 3, r.position.y), r.end + Vector2(3, 3), Color(1, 0.95, 0.85, 0.22), 2.0)


## Cadre fait d'une longue poutre par côté : montants d'abord, traverses par-dessus, les bouts se croisent aux coins.
static func _dessiner_poutres(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, ep: float, texs: Array) -> void:
	var th := ep * 1.5
	var ext := ep * 0.55   # les bouts dépassent du coin
	ci.draw_rect(r.grow(5), Color(0.05, 0.045, 0.04), false, 10.0)   # paroi intérieure du bac
	var g := r.position.x - ep / 2.0
	var d := r.end.x + ep / 2.0
	var h := r.position.y - ep / 2.0
	var b := r.end.y + ep / 2.0
	# montants tournés d'un quart de tour vers la gauche : le dessus éclairé de la poutre regarde à gauche
	var cotes := [
		[Vector2(g, r.end.y + ep + ext), r.size.y + 2 * (ep + ext), -PI / 2.0],
		[Vector2(d, r.end.y + ep + ext), r.size.y + 2 * (ep + ext), -PI / 2.0],
		[Vector2(r.position.x - ep - ext, h), r.size.x + 2 * (ep + ext), 0.0],
		[Vector2(r.position.x - ep - ext, b), r.size.x + 2 * (ep + ext), 0.0],
	]
	for c in cotes:
		var tex: Dictionary = texs[rng.randi() % texs.size()]
		var inverse := rng.randf() < 0.5
		var dy := rng.randf_range(-2.0, 2.0)
		_poutre(ci, tex, c[0] + Vector2(5, 6), c[1], th, c[2], inverse, dy, Color(0, 0, 0, 0.55))   # ombre portée
		_poutre(ci, tex, c[0], c[1], th, c[2], inverse, dy, Color.WHITE)
	ci.draw_rect(r.grow(1), Color(0.03, 0.03, 0.04), false, 3.0)


## Une poutre étirée sur `longueur` : les deux bouts (ferrures, cordes) gardent leurs proportions, seul le milieu s'allonge.
static func _poutre(ci: CanvasItem, p: Dictionary, depart: Vector2, longueur: float, th: float, angle: float,
		inverse: bool, dy: float, mod: Color) -> void:
	var t := Transform2D(angle, depart)
	if inverse:   # retournée bout pour bout, dessus toujours du même côté
		t = t * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(longueur, 0))
	ci.draw_set_transform_matrix(t)
	var tex: Texture2D = p["tex"]
	var w := float(tex.get_width())
	var hh := float(tex.get_height())
	var s: float = th / (float(p["bas"]) - float(p["haut"]))
	var ht := hh * s
	var e_src := w * 0.2
	var e := minf(e_src * s, longueur * 0.45)
	var y: float = -th / 2.0 - float(p["haut"]) * s + dy
	ci.draw_texture_rect_region(tex, Rect2(0, y, e, ht), Rect2(0, 0, e_src, hh), mod)
	ci.draw_texture_rect_region(tex, Rect2(e, y, longueur - 2 * e, ht), Rect2(e_src, 0, w - 2 * e_src, hh), mod)
	ci.draw_texture_rect_region(tex, Rect2(longueur - e, y, e, ht), Rect2(w - e_src, 0, e_src, hh), mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Ombre que le rebord du cadre projette dans le bac, par-dessus les cartes : forte sous le bord du haut,
## plus légère le long du bord gauche (lumière venant d'en haut à gauche).
static func ombre_interieure(ci: CanvasItem, r: Rect2) -> void:
	var noir := Color(0, 0, 0, 0.78)
	var rien := Color(0, 0, 0, 0)
	var h := 52.0
	var l := 34.0
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.position.y + h), Vector2(r.position.x + l, r.position.y + h)]),
		PackedColorArray([noir, noir, rien, rien]))
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.position.x + l, r.position.y + h),
		Vector2(r.position.x + l, r.end.y), Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0.6), rien, rien, Color(0, 0, 0, 0.6)]))
	# léger reflet le long des bords du bas et de droite
	var clair := Color(1, 0.9, 0.75, 0.14)
	var clair0 := Color(1, 0.9, 0.75, 0)
	ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y - 6), Vector2(r.end.x - 6, r.end.y - 6),
		r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([clair0, clair0, clair, clair]))
	ci.draw_polygon(PackedVector2Array([Vector2(r.end.x - 6, r.position.y), Vector2(r.end.x, r.position.y),
		r.end, Vector2(r.end.x - 6, r.end.y - 6)]), PackedColorArray([clair0, clair, clair, clair0]))


## Une bande de planches mises bout à bout. `depart` est le début de l'axe central de la bande.
static func _bande(ci: CanvasItem, rng: RandomNumberGenerator, depart: Vector2, longueur: float, th: float,
		horiz: bool, texs: Array = [], teinte := Color.WHITE) -> void:
	if texs.is_empty():
		texs = _planches
	ci.draw_set_transform(depart, 0.0 if horiz else PI / 2.0, Vector2.ONE)
	var x := 0.0
	while x < longueur - 2.0:
		var tex: Texture2D = texs[rng.randi() % texs.size()]
		var s := th / tex.get_height()
		var l := tex.get_width() * s
		var part := minf(l, longueur - x)
		# d'une planche à l'autre : petit décalage et légère inclinaison
		var dy := rng.randf_range(-2.0, 2.0)
		var src := Rect2(0, 0, part / s, tex.get_height())
		var rp := Rect2(x, -th / 2.0 + dy, part, th)
		ci.draw_texture_rect_region(tex, rp, src, teinte)
		_relief(ci, rp, horiz)
		if part < l:   # dernière planche, coupée à la longueur de la bande
			break
		x += part - rng.randf_range(6.0, 14.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Épaisseur d'une planche : arête claire du côté de la lumière (haut, gauche), arête et dégradé sombres de l'autre.
## Une bande verticale est tournée d'un quart de tour : son « haut » local est à droite à l'écran.
static func _relief(ci: CanvasItem, rp: Rect2, horiz: bool) -> void:
	var haut_eclaire := horiz
	var y_clair := rp.position.y + 1.5 if haut_eclaire else rp.end.y - 1.5
	var y_sombre := rp.end.y - 1.5 if haut_eclaire else rp.position.y + 1.5
	ci.draw_line(Vector2(rp.position.x + 2, y_clair), Vector2(rp.end.x - 2, y_clair), Color(1, 0.95, 0.85, 0.55), 3.0)
	var e := rp.size.y * 0.5
	var bord := y_sombre
	var dedans := y_sombre - e if haut_eclaire else y_sombre + e
	var s0 := Color(0, 0, 0, 0.6)
	var s1 := Color(0, 0, 0, 0)
	ci.draw_polygon(PackedVector2Array([Vector2(rp.position.x, dedans), Vector2(rp.end.x, dedans),
		Vector2(rp.end.x, bord), Vector2(rp.position.x, bord)]), PackedColorArray([s1, s1, s0, s0]))
	ci.draw_line(Vector2(rp.position.x + 1, y_sombre), Vector2(rp.end.x - 1, y_sombre), Color(0, 0, 0, 0.75), 3.0)
