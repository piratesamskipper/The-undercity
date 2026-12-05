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


## Dessine le cadre autour de `r` (le cadre déborde vers l'extérieur d'environ `ep` pixels).
static func dessiner(ci: CanvasItem, r: Rect2, graine: int, ep := 24.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	# ombre portée
	ci.draw_rect(r.grow(ep + 4).grow_individual(0, 0, 4, 6), Color(0, 0, 0, 0.35))
	if not planches().is_empty():
		_dessiner_illustre(ci, r, rng, ep)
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
static func _dessiner_illustre(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, ep: float) -> void:
	var th := ep * 1.45   # les planches débordent un peu de la bande du cadre, comme du bois rapporté
	_bande(ci, rng, Vector2(r.position.x - ep / 2.0, r.position.y - ep), r.size.y + 2 * ep, th, false)
	_bande(ci, rng, Vector2(r.end.x + ep / 2.0, r.position.y - ep), r.size.y + 2 * ep, th, false)
	_bande(ci, rng, Vector2(r.position.x - ep - 8, r.position.y - ep / 2.0), r.size.x + 2 * ep + 16, th, true)
	_bande(ci, rng, Vector2(r.position.x - ep - 8, r.end.y + ep / 2.0), r.size.x + 2 * ep + 16, th, true)
	ci.draw_rect(r.grow(1), Color(0.03, 0.03, 0.04), false, 3.0)


## Une bande de planches mises bout à bout. `depart` est le début de l'axe central de la bande.
static func _bande(ci: CanvasItem, rng: RandomNumberGenerator, depart: Vector2, longueur: float, th: float,
		horiz: bool) -> void:
	ci.draw_set_transform(depart, 0.0 if horiz else PI / 2.0, Vector2.ONE)
	var x := 0.0
	while x < longueur - 2.0:
		var tex: Texture2D = _planches[rng.randi() % _planches.size()]
		var s := th / tex.get_height()
		var l := tex.get_width() * s
		var part := minf(l, longueur - x)
		# d'une planche à l'autre : petit décalage et légère inclinaison
		var dy := rng.randf_range(-2.0, 2.0)
		var src := Rect2(0, 0, part / s, tex.get_height())
		ci.draw_texture_rect_region(tex, Rect2(x, -th / 2.0 + dy, part, th), src)
		if part < l:   # dernière planche, coupée à la longueur de la bande
			break
		x += part - rng.randf_range(6.0, 14.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
