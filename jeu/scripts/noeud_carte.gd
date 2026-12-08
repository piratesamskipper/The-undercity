class_name NoeudCarte
extends Node2D
## Une carte posée sur un plateau, dans son propre nœud : on peut la déplacer, la grossir, la faire
## trembler ou lui donner un shader sans toucher aux autres. L'origine du nœud est le centre de la carte.
## Le dessin reste celui de RenduCarte ; ce nœud ne fait que porter la carte et ses animations.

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
var _tween: Tween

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
	if etat.has("pv_max"):   # combat B : barre de PV en bas de la carte
		var bas: Rect2 = cellules[0]
		for r in cellules:
			bas = bas.merge(r)
		var f := clampf(float(etat["pv"]) / maxf(1.0, float(etat["pv_max"])), 0.0, 1.0)
		# au-dessus de la bordure du bas du cadre
		var m := RenduCarte.epaisseur_cadre(cellules[0])
		var barre := Rect2(Vector2(bas.position.x + 4 + m, bas.end.y - 10 - m), Vector2(bas.size.x - 8 - 2.0 * m, 7))
		draw_rect(barre, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(barre.position, Vector2(barre.size.x * f, barre.size.y)),
			Color(0.35, 0.85, 0.35) if f > 0.35 else Color(0.95, 0.35, 0.25))
		# bouclier de la carte : liseré bleu sur la barre, et sa valeur ; poison et brûlure à côté
		var bouclier := float(etat.get("bouclier_c", 0.0))
		if bouclier > 0.0:
			var fb := clampf(bouclier / maxf(1.0, float(etat["pv_max"])), 0.0, 1.0)
			draw_rect(Rect2(barre.position - Vector2(0, 4), Vector2(barre.size.x * fb, 4)), Color(0.6, 0.8, 1))
		var x := barre.position.x + 2.0
		var y := barre.position.y - 14.0
		var police := Donnees.police_chiffres()
		for cle in [["bouclier_c", "bouclier", Color(0.75, 0.88, 1)], ["poison_c", "poison", Color(0.7, 0.9, 0.3)],
				["brulure_c", "brulure", Color(1, 0.6, 0.25)]]:
			var val := float(etat.get(cle[0], 0.0))
			if val < 0.5:
				continue
			draw_circle(Vector2(x + 7, y), 9.0, Color(0, 0, 0, 0.7))
			RenduCarte.icone(self, Vector2(x + 7, y), cle[1], 6)
			var t := str(roundi(val))
			draw_string_outline(police, Vector2(x + 17, y + 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
			draw_string(police, Vector2(x + 17, y + 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, cle[2])
			x += 26.0 + 9.0 * t.length()


# ---------------------------------------------------------------------------------------------
# Animations

func _nouveau_tween() -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	return _tween


## Attaque : recul bref, élan vers `direction`, puis retour en douceur.
func bondir(direction: Vector2) -> void:
	var d := direction.normalized()
	var tw := _nouveau_tween()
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
