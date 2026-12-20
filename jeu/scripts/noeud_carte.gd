class_name NoeudCarte
extends Node2D
## Une carte posée sur un plateau, dans son propre nœud : on peut la déplacer, la grossir, la faire
## trembler ou lui donner un shader sans toucher aux autres. L'origine du nœud est le centre de la carte.
## Le dessin reste celui de RenduCarte ; ce nœud ne fait que porter la carte et ses animations.

var fondu := 1.0   # combat B : une carte K.O. s'efface peu à peu
var def: Dictionary = {}
var niveau := 1
var cases: Array = []            # cases occupées, relatives à la case en haut à gauche de la carte
var taille_case := 100.0
var progression := -1.0
var flash := 0.0
var selectionnee := false
var valeurs: Dictionary = {}
var etat: Dictionary = {}

## Position « au repos » (centre de la carte dans le plateau) ; les animations s'y ajoutent.
var repos := Vector2.ZERO
var decalage := Vector2.ZERO     # bond d'attaque, secousse
var _tremble := 0.0
var _tween: Tween                # échelle : gonflement, apparition
var _tween_mvt: Tween            # déplacement : bond, charge
var _impact := Callable()        # charge en cours : à appeler au contact (ou si la charge est interrompue)
var en_charge := false           # la carte fond sur sa cible : elle passe au-dessus de tout

## Carte tenue au doigt : elle suit `vise` avec un peu de retard, flotte et ondule comme au vent.
var flotte := false
var vise := Vector2.ZERO
var _temps := 0.0
var _vitesse := Vector2.ZERO

## Les chiffres débordent de la carte : sur un plateau, c'est le plateau qui les dessine,
## par-dessus toutes ses cartes (voir chiffres()), pour qu'aucune voisine ne les recouvre.
var chiffres_dedans := true


## Met à jour ce que la carte affiche (appelé à chaque image par le plateau).
func regler(d: Dictionary, n: int, ancre: Vector2i, c_t: float) -> void:
	def = d
	niveau = n
	taille_case = c_t
	var cs: Array = Cartes.cases(d, ancre)
	var mini := Vector2i(999, 999)
	var maxi := Vector2i(-999, -999)
	for k in cs:
		mini = Vector2i(mini.x if mini.x < k.x else k.x, mini.y if mini.y < k.y else k.y)
		maxi = Vector2i(maxi.x if maxi.x > k.x else k.x, maxi.y if maxi.y > k.y else k.y)
	cases = []
	for k in cs:
		cases.append(k - mini)
	repos = (Vector2(mini) + Vector2(maxi - mini + Vector2i.ONE) / 2.0) * c_t


func taille() -> Vector2:
	var maxi := Vector2i.ZERO
	for k in cases:
		maxi = Vector2i(maxi.x if maxi.x > k.x else k.x, maxi.y if maxi.y > k.y else k.y)
	return Vector2(maxi + Vector2i.ONE) * taille_case


func placer(secousse_plateau: Vector2) -> void:
	var t := Vector2.ZERO
	if _tremble > 0.0:
		t = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 5.0 * _tremble
	position = repos + decalage + secousse_plateau + t


func tick(delta: float) -> void:
	_tremble = maxf(0.0, _tremble - delta * 3.0)
	if flotte:
		_flotter(delta)
	queue_redraw()


func _flotter(delta: float) -> void:
	_temps += delta
	var avant := position
	position = position.lerp(vise + Vector2(0, sin(_temps * 2.2) * 5.0), 1.0 - exp(-delta * 16.0))
	if delta > 0.0:
		_vitesse = _vitesse.lerp((position - avant) / delta, 1.0 - exp(-delta * 10.0))
	# penche dans le sens du mouvement, et se balance doucement même immobile
	var penche := clampf(_vitesse.x * 0.00035, -0.3, 0.3)
	rotation = lerpf(rotation, penche + sin(_temps * 2.6) * 0.045, 1.0 - exp(-delta * 8.0))
	skew = sin(_temps * 1.9) * 0.07 - clampf(_vitesse.x * 0.0002, -0.15, 0.15)
	var gonfle := 1.12 + sin(_temps * 3.1) * 0.018
	scale = Vector2(gonfle + sin(_temps * 2.3) * 0.012, gonfle - sin(_temps * 2.3) * 0.012)


func _cellules() -> Array:
	var demi := taille() / 2.0
	var cellules := []
	for k in cases:
		cellules.append(Rect2(Vector2(k) * taille_case - demi + Vector2(2, 2), Vector2.ONE * (taille_case - 4)))
	return cellules


## Dessine les chiffres de la carte sur `ci` (le calque du plateau), avec la position, la rotation
## et l'échelle de la carte à cet instant.
func chiffres(ci: CanvasItem) -> void:
	if def.is_empty() or self_modulate.a < 0.99:
		return
	ci.draw_set_transform_matrix(transform)
	RenduCarte.chiffres(ci, _cellules(), def, niveau, valeurs, etat)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw() -> void:
	if def.is_empty():
		return
	var cellules := _cellules()
	if selectionnee or flotte:   # ombre portée : la carte « se soulève »
		var o := Vector2(16, 24) if flotte else Vector2(6, 8)
		for r in cellules:
			draw_rect(Rect2(r.position + o, r.size), Color(0, 0, 0, 0.4 if flotte else 0.45))
	RenduCarte.dessiner(self, cellules, def, niveau, progression, flash, selectionnee, valeurs, etat, false, chiffres_dedans)
	if float(etat.get("gel", 0.0)) > 0.0:
		RenduCarte.givre(self, cellules)
	if not etat.is_empty():
		RenduCarte.aura(self, cellules, etat)
	if etat.has("pv_max"):   # combat B : PV et armure en pastilles (RenduCarte) ; ici poison et brûlure
		var bas: Rect2 = cellules[0]
		for r in cellules:
			bas = bas.merge(r)
		_etats_visibles(bas)
		var m := RenduCarte.epaisseur_cadre(cellules[0])
		# poison et brûlure : petites pastilles en bas à gauche
		var x := bas.position.x + 6.0 + m
		var y := bas.end.y - 16.0 - m
		var police := Donnees.police_chiffres()
		for cle in [["poison_c", "poison", Color(0.7, 0.9, 0.3)], ["brulure_c", "brulure", Color(1, 0.6, 0.25)]]:
			var val := float(etat.get(cle[0], 0.0))
			if val < 0.5:
				continue
			draw_circle(Vector2(x + 7, y), 9.0, Color(0, 0, 0, 0.7))
			RenduCarte.icone(self, Vector2(x + 7, y), cle[1], 6)
			var t := str(roundi(val))
			draw_string_outline(police, Vector2(x + 17, y + 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
			draw_string(police, Vector2(x + 17, y + 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, cle[2])
			x += 26.0 + 9.0 * t.length()


## Ce qui pèse sur la carte, visible d'un coup d'œil : bouclier (liseré bleu qui miroite), poison
## (voile vert et bulles qui montent), brûlure (flammèches au bas de la carte).
func _etats_visibles(r: Rect2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var graine := float(get_instance_id() % 97)
	if float(etat.get("poison_c", 0.0)) >= 0.5:
		draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.55), Vector2(r.size.x, r.size.y * 0.45)), Color(0.35, 0.7, 0.1, 0.22))
		for b in 5:
			var u := fmod(t * 0.35 + b * 0.21 + graine * 0.13, 1.0)
			var x := r.position.x + r.size.x * fmod(0.15 + b * 0.19 + graine * 0.07, 0.85)
			var p := Vector2(x + sin(t * 3.0 + b) * 4.0, r.end.y - 6.0 - u * r.size.y * 0.75)
			draw_circle(p, 2.5 + 2.5 * (1.0 - u), Color(0.6, 0.95, 0.25, 0.75 * (1.0 - u)))
			draw_arc(p, 2.5 + 2.5 * (1.0 - u), 0, TAU, 10, Color(0.85, 1, 0.5, 0.8 * (1.0 - u)), 1.0)
	if float(etat.get("brulure_c", 0.0)) >= 0.5:
		var n := maxi(4, int(r.size.x / 22.0))
		for b in n:
			var x := r.position.x + r.size.x * (b + 0.5) / n
			var h := r.size.y * (0.14 + 0.07 * sin(t * 9.0 + b * 1.7 + graine))
			var l := r.size.x / n * 0.55
			var base := r.end.y - 3.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - l, base), Vector2(x + sin(t * 7.0 + b) * 3.0, base - h),
				Vector2(x + l, base)]), Color(1, 0.4, 0.1, 0.75))
			draw_colored_polygon(PackedVector2Array([Vector2(x - l * 0.5, base), Vector2(x, base - h * 0.55),
				Vector2(x + l * 0.5, base)]), Color(1, 0.85, 0.3, 0.85))
	if float(etat.get("bouclier_c", 0.0)) >= 0.5:
		var a := 0.55 + 0.25 * sin(t * 4.0 + graine)
		draw_rect(r, Color(0.45, 0.65, 1, 0.1))
		draw_rect(r.grow(1.0), Color(0.55, 0.78, 1, a), false, 3.0)
		draw_rect(r.grow(4.0), Color(0.55, 0.78, 1, a * 0.35), false, 3.0)
		# reflet qui glisse le long du bord
		var u := fmod(t * 0.5 + graine * 0.1, 1.0)
		var long := (r.size.x + r.size.y) * 2.0
		var d := u * long
		var q := r.position + (Vector2(d, 0) if d < r.size.x else Vector2(r.size.x, d - r.size.x) if d < r.size.x + r.size.y
			else Vector2(r.size.x - (d - r.size.x - r.size.y), r.size.y) if d < 2.0 * r.size.x + r.size.y
			else Vector2(0, r.size.y - (d - 2.0 * r.size.x - r.size.y)))
		draw_circle(q, 5.0, Color(0.9, 0.97, 1, 0.9))
		draw_circle(q, 10.0, Color(0.6, 0.8, 1, 0.3))


# ---------------------------------------------------------------------------------------------
# Animations

func _nouveau_mvt() -> Tween:
	if _tween_mvt != null and _tween_mvt.is_valid():
		_tween_mvt.kill()
	en_charge = false
	_lacher_impact()
	_tween_mvt = create_tween()
	return _tween_mvt


func _lacher_impact() -> void:
	if _impact.is_valid():
		var f := _impact
		_impact = Callable()
		f.call()


## Attaque au contact : la carte se ramasse, fond sur sa cible (décalage `vers`), frappe (`impact`),
## rebondit au choc puis revient à sa place. `acc` accélère le tout (combat en x3).
func charger(vers: Vector2, acc: float, impact: Callable) -> void:
	var tw := _nouveau_mvt()
	en_charge = true
	_impact = impact
	var d := vers.normalized()
	tw.tween_property(self, "decalage", -d * 16.0, 0.09 / acc).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2(0.92, 0.92), 0.09 / acc)
	tw.tween_property(self, "decalage", vers, 0.15 / acc).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "scale", Vector2(1.15, 1.15), 0.15 / acc)
	tw.tween_callback(_lacher_impact)
	tw.tween_property(self, "decalage", vers - d * 22.0, 0.06 / acc).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.06 / acc)
	tw.tween_interval(0.05 / acc)
	tw.tween_property(self, "decalage", Vector2.ZERO, 0.3 / acc).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): en_charge = false)

func _nouveau_tween() -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# un gonflement qui coupe l'apparition ne doit pas laisser la carte transparente
	modulate.a = 1.0
	_tween = create_tween()
	return _tween


## Attaque : recul bref, élan vers `direction`, puis retour en douceur.
func bondir(direction: Vector2) -> void:
	var d := direction.normalized()
	var tw := _nouveau_mvt()
	tw.tween_property(self, "decalage", -d * 8.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2(0.94, 0.94), 0.06)
	tw.tween_property(self, "decalage", d * 30.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "scale", Vector2(1.08, 1.08), 0.08)
	tw.tween_property(self, "decalage", Vector2.ZERO, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Petit gonflement (bouclier, soin, élan reçu).
func pulser(force := 1.12) -> void:
	var tw := _nouveau_tween()
	tw.tween_property(self, "scale", Vector2(force, force), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Tremblement (gel, peste, ralentissement reçus).
func trembler(force := 1.0) -> void:
	_tremble = maxf(_tremble, force)


## Apparition (carte posée, recrutée ou fusionnée).
func apparaitre() -> void:
	scale = Vector2(0.6, 0.6)
	modulate.a = 0.0
	var tw := _nouveau_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "modulate:a", 1.0, 0.15)
