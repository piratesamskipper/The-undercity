class_name RenduCarte
extends RefCounted
## Dessin des cartes JCJ : illustration, cadre du type, bandeau du nom, icônes chiffrées,
## barre de recharge. Utilisé par le plateau, la réserve, les événements et l'éditeur.

const COULEURS_ICONES := {
	"degats": Color(0.78, 0.2, 0.16), "bouclier": Color(0.3, 0.5, 0.85), "soin": Color(0.25, 0.65, 0.3),
	"poison": Color(0.45, 0.6, 0.12), "renfort": Color(0.85, 0.5, 0.15), "hate": Color(0.85, 0.75, 0.2),
	"ralentir": Color(0.3, 0.7, 0.75), "brulure": Color(0.9, 0.45, 0.1), "gel": Color(0.55, 0.8, 0.95),
	"peste": Color(0.5, 0.3, 0.6), "ferveur": Color(0.9, 0.7, 0.15),
}


## Dessine une carte qui occupe les rectangles `cellules` (une par case).
## `progression` : avancement de la recharge (0 à 1), -1 si on ne l'affiche pas.
static func dessiner(ci: CanvasItem, cellules: Array, def: Dictionary, niveau: int,
		progression := -1.0, flash := 0.0, selectionnee := false, valeurs := {}, etat := {}, details := true,
		avec_chiffres := true) -> void:
	var police := ThemeDB.fallback_font
	var type_col: Color = Cartes.COULEURS_TYPES.get(Cartes.type_principal(def), Color.GRAY)
	var bbox: Rect2 = cellules[0]
	for r in cellules:
		bbox = bbox.merge(r)
	# fond + illustration (cadrée sur le haut : têtes et bustes)
	var tex: Texture2D = Donnees.texture(def.get("image", ""))
	# les espaces entre deux cases voisines d'une même carte font partie de la carte
	var morceaux: Array = cellules.duplicate()
	for r in cellules:
		for r2 in cellules:
			if r2.get_center().distance_to(r.get_center() + Vector2(r.size.x + 4, 0)) < 6.0:
				morceaux.append(Rect2(Vector2(r.end.x, r.position.y), Vector2(4, r.size.y)))
			if r2.get_center().distance_to(r.get_center() + Vector2(0, r.size.y + 4)) < 6.0:
				morceaux.append(Rect2(Vector2(r.position.x, r.end.y), Vector2(r.size.x, 4)))
	for r in morceaux:
		ci.draw_rect(r, type_col.darkened(0.55))
	if tex != null:
		var s := maxf(bbox.size.x / tex.get_width(), bbox.size.y / tex.get_height())
		var src_w := bbox.size.x / s
		var x0 := (tex.get_width() - src_w) / 2.0
		for r in morceaux:
			var src := Rect2(x0 + (r.position.x - bbox.position.x) / s, (r.position.y - bbox.position.y) / s,
				r.size.x / s, r.size.y / s)
			ci.draw_texture_rect_region(tex, r, src)
	# assombrir légèrement le bas (recharge, durée)
	for r in morceaux:
		ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.78), Vector2(r.size.x, r.size.y * 0.22)), Color(0, 0, 0, 0.35))
	# recharge : une lueur monte du bas de la carte, crête ondulante et étincelles ; prête, la carte brille
	var rech := float(def.get("recharge", 0.0))
	var col_charge := Color(1, 0.8, 0.3)
	if float(etat.get("gel", 0.0)) > 0.0:
		col_charge = Color(0.8, 0.95, 1.0)
	elif float(etat.get("lent", 0.0)) > 0.0:
		col_charge = Color(0.35, 0.6, 1.0)
	var p := clampf(progression, 0.0, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	if progression >= 0.0 and rech > 0.0:
		_charge(ci, morceaux, bbox, p, col_charge, t)
	if flash > 0.0:
		for r in morceaux:
			ci.draw_rect(r, Color(1, 0.95, 0.8, clampf(flash * 2.2, 0.0, 0.6)))
	var bord := Color(1, 1, 1) if selectionnee else type_col.lightened(0.25)
	var ep := 4.0 if selectionnee else 3.0
	if progression >= 0.0 and rech > 0.0 and p > 0.8:   # sur le point d'agir : le cadre s'embrase
		var k := (p - 0.8) / 0.2
		bord = bord.lerp(col_charge.lightened(0.3), k * (0.6 + 0.4 * sin(t * 18.0)))
		ep += 2.0 * k
	# cadre de bois et coins de métal (selon le niveau), entièrement à l'intérieur des cases ;
	# le trait de couleur ne sert plus qu'à la sélection et à l'embrasement juste avant d'agir
	var m := epaisseur_cadre(cellules[0])
	_cadre_sobre(ci, cellules, def, niveau, m)
	var avec_trait := selectionnee or (progression >= 0.0 and rech > 0.0 and p > 0.8)
	# cadre : on ne trace que les bords extérieurs de la forme
	for r in cellules:
		if not avec_trait:
			break
		var dirs := {"h": Vector2(0, -1), "b": Vector2(0, 1), "g": Vector2(-1, 0), "d": Vector2(1, 0)}
		for k in dirs:
			var d: Vector2 = dirs[k]
			var attendu: Vector2 = r.get_center() + d * (r.size + Vector2(4, 4))
			var voisin := false
			for r2 in cellules:
				if r2.get_center().distance_to(attendu) < 6.0:
					voisin = true
			if voisin:
				continue
			match k:
				"h": ci.draw_line(r.position, r.position + Vector2(r.size.x, 0), bord, ep)
				"b": ci.draw_line(r.position + Vector2(0, r.size.y), r.end, bord, ep)
				"g": ci.draw_line(r.position, r.position + Vector2(0, r.size.y), bord, ep)
				"d": ci.draw_line(r.position + Vector2(r.size.x, 0), r.end, bord, ep)
	# bandeau du nom (sur la première rangée)
	var r0: Rect2 = cellules[0]
	var larg := 0.0
	for r in cellules:
		if absf(r.position.y - r0.position.y) < 2:
			larg = maxf(larg, r.end.x - r0.position.x)
	# le bandeau passe entre les deux coins de métal du haut
	var c := m * COIN
	ci.draw_rect(Rect2(r0.position + Vector2(c, m), Vector2(larg - 2.0 * c, 20)), Color(0, 0, 0, 0.65))
	# à droite du bandeau, la place est prise par la pastille des chiffres
	var place := rayon_pastille(r0) * 1.45
	# plus d'étoiles : le métal des coins (bronze, argent, or) montre déjà le niveau
	ci.draw_string(police, r0.position + Vector2(c + 3, 15 + m), def.get("nom", ""), HORIZONTAL_ALIGNMENT_LEFT,
			larg - place - 8 - c, 13, Color.WHITE)
	var y_mot := 34.0 + m
	# sur le plateau (details = false) ou les toutes petites cartes, pas de mots-clés : l'illustration d'abord
	var assez_grande := details and r0.size.y >= 110.0
	if assez_grande and not Cartes.familles(def).is_empty():
		ci.draw_string(police, r0.position + Vector2(5 + m, y_mot), Cartes.texte_familles(def), HORIZONTAL_ALIGNMENT_LEFT,
				larg - 10 - 2.0 * m, 11, Color(0.8, 0.9, 1.0))
		y_mot += 14
	if assez_grande:
		for r in Cartes.regles(def).slice(0, 3):
			ci.draw_string(police, r0.position + Vector2(5 + m, y_mot), Cartes.mot_regle(r, def, niveau), HORIZONTAL_ALIGNMENT_LEFT,
					larg - 10 - 2.0 * m, 11, Color(0.95, 0.8, 0.3))
			y_mot += 13
	# recharge
	if progression >= 0.0:
		var barre := Rect2(r0.position + Vector2(4 + m, r0.size.y - 9 - m), Vector2(larg - 8 - 2.0 * m, 6))
		if rech > 0.0:
			# fin liseré de rappel en bas, pour lire l'avancement d'un coup d'œil
			ci.draw_rect(Rect2(barre.position + Vector2(0, 3), Vector2(barre.size.x, 3)), Color(0, 0, 0, 0.6))
			ci.draw_rect(Rect2(barre.position + Vector2(0, 3), Vector2(barre.size.x * p, 3)), col_charge)
		else:
			ci.draw_string(police, barre.position + Vector2(0, 4), "PASSIF", HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
					Color(0.9, 0.8, 0.6))
	elif rech > 0.0 and not etat.has("pv_max"):
		ci.draw_string(police, r0.position + Vector2(larg - 40 - m, r0.size.y - 4 - m), "%.1fs" % rech, HORIZONTAL_ALIGNMENT_RIGHT,
				36, 11, Color(0.85, 0.85, 0.8))
	if avec_chiffres:
		chiffres(ci, cellules, def, niveau, valeurs, etat)


# --- Cadre des cartes : bois sombre biseauté, coins de métal selon le niveau ---------------------
# Dessiné par le jeu plutôt qu'illustré : à la taille d'une carte sur téléphone, seules des formes
# franches restent lisibles. Tout reste à l'intérieur des cases : les cartes voisines ne se chevauchent pas.
const ECART_CASES := 4.0
const COIN := 2.1   # côté des coins de métal, en épaisseurs de cadre
const BOIS := {"HR": Color(0.27, 0.17, 0.11), "G": Color(0.17, 0.2, 0.27)}
const METAUX := [Color(0.74, 0.47, 0.24), Color(0.8, 0.82, 0.86), Color(0.98, 0.78, 0.28)]   # bronze, argent, or


static func epaisseur_cadre(r: Rect2) -> float:
	return clampf(minf(r.size.x, r.size.y) * 0.06, 4.0, 9.0)


## Couleur du métal des coins : bronze au niveau 1, argent au 2, or au 3 et plus.
static func metal(niveau: int) -> Color:
	return METAUX[clampi(niveau, 1, 3) - 1]


static func _cadre_sobre(ci: CanvasItem, cellules: Array, def: Dictionary, niveau: int, ep: float) -> void:
	var bois: Color = BOIS.get(String(def.get("faction", "")), Color(0.24, 0.2, 0.16))
	var clair := bois.lightened(0.28)
	var sombre := bois.darkened(0.55)
	var pas := ECART_CASES
	var voisins := []
	for r in cellules:
		var v := {}
		for k in ["h", "b", "g", "d"]:
			var d: Vector2 = {"h": Vector2(0, -1), "b": Vector2(0, 1), "g": Vector2(-1, 0), "d": Vector2(1, 0)}[k]
			var attendu: Vector2 = r.get_center() + d * (r.size + Vector2(pas, pas))
			v[k] = false
			for r2 in cellules:
				if r2.get_center().distance_to(attendu) < 6.0:
					v[k] = true
		voisins.append(v)
	# légère ombre colorée (couleur du type de la carte) le long des bords intérieurs du cadre
	var teinte: Color = (Cartes.COULEURS_TYPES.get(Cartes.type_principal(def), Color.GRAY) as Color).lightened(0.3)
	var largeur_ombre := ep * 1.6
	var bandes := 6
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var lx := r.size.x + (pas if v["d"] else 0.0)
		var ly := r.size.y + (pas if v["b"] else 0.0)
		for j in bandes:
			var e := largeur_ombre / bandes
			var o := ep + j * e
			var col := Color(teinte.r, teinte.g, teinte.b, 0.7 * pow(1.0 - float(j) / bandes, 1.5))
			if not v["h"]:
				ci.draw_rect(Rect2(r.position + Vector2(0, o), Vector2(lx, e)), col)
			if not v["b"]:
				ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - o - e), Vector2(lx, e)), col)
			if not v["g"]:
				ci.draw_rect(Rect2(r.position + Vector2(o, 0), Vector2(e, ly)), col)
			if not v["d"]:
				ci.draw_rect(Rect2(Vector2(r.end.x - o - e, r.position.y), Vector2(e, ly)), col)
	# bordures : aplat, arête claire côté extérieur, arête sombre côté illustration
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var lx := r.size.x + (pas if v["d"] else 0.0)
		var ly := r.size.y + (pas if v["b"] else 0.0)
		if not v["h"]:
			ci.draw_rect(Rect2(r.position, Vector2(lx, ep)), bois)
			ci.draw_rect(Rect2(r.position, Vector2(lx, 1.5)), clair)
			ci.draw_rect(Rect2(r.position + Vector2(0, ep - 1.5), Vector2(lx, 1.5)), sombre)
		if not v["b"]:
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - ep), Vector2(lx, ep)), bois)
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - ep), Vector2(lx, 1.5)), sombre)
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - 1.5), Vector2(lx, 1.5)), sombre.darkened(0.3))
		if not v["g"]:
			ci.draw_rect(Rect2(r.position, Vector2(ep, ly)), bois)
			ci.draw_rect(Rect2(r.position, Vector2(1.5, ly)), clair)
			ci.draw_rect(Rect2(r.position + Vector2(ep - 1.5, 0), Vector2(1.5, ly)), sombre)
		if not v["d"]:
			ci.draw_rect(Rect2(Vector2(r.end.x - ep, r.position.y), Vector2(ep, ly)), bois)
			ci.draw_rect(Rect2(Vector2(r.end.x - ep, r.position.y), Vector2(1.5, ly)), sombre)
			ci.draw_rect(Rect2(Vector2(r.end.x - 1.5, r.position.y), Vector2(1.5, ly)), sombre.darkened(0.3))
	# coins de métal aux angles saillants, avec un rivet
	var m := metal(niveau)
	var c := ep * COIN
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var coins := [[not v["h"] and not v["g"], r.position], [not v["h"] and not v["d"], Vector2(r.end.x - c, r.position.y)],
			[not v["b"] and not v["g"], Vector2(r.position.x, r.end.y - c)], [not v["b"] and not v["d"], r.end - Vector2(c, c)]]
		for k in coins:
			if not k[0]:
				continue
			var q := Rect2(k[1], Vector2(c, c))
			ci.draw_rect(q, m.darkened(0.25))
			ci.draw_rect(q.grow(-1.2), m)
			ci.draw_rect(Rect2(q.position + Vector2(1.2, 1.2), Vector2(c - 2.4, 1.2)), m.lightened(0.45))
			ci.draw_rect(q, Color(0.05, 0.03, 0.02), false, 1.0)
			ci.draw_circle(q.get_center(), c * 0.17, m.darkened(0.45))
			ci.draw_circle(q.get_center() - Vector2(0.6, 0.6), c * 0.09, m.lightened(0.5))


## Chiffres de l'action (dégâts, bouclier, soin…) : des pastilles rondes en haut à droite de la carte,
## qui débordent un peu du cadre. Le plateau les dessine au-dessus des cartes voisines.
static func chiffres(ci: CanvasItem, cellules: Array, def: Dictionary, niveau: int, valeurs := {}, etat := {}) -> void:
	var police := Donnees.police_chiffres()
	var r0: Rect2 = cellules[0]
	var larg := 0.0
	for r in cellules:
		if absf(r.position.y - r0.position.y) < 2:
			larg = maxf(larg, r.end.x - r0.position.x)
	# valeurs : effets déjà calculés (niveau, croissance, élan en combat) ; sinon ceux de la définition
	var m := 1.0 if not valeurs.is_empty() else Cartes.multiplicateur(niveau)
	var eff: Dictionary = valeurs if not valeurs.is_empty() else Cartes.action(def)
	var fp := Cartes.facteur_puissance(etat)
	var col_val := Color.WHITE if fp == 1.0 else (Color(0.6, 1.0, 0.5) if fp > 1.0 else Color(1.0, 0.55, 0.5))
	var ray := rayon_pastille(r0)
	var c := r0.position + Vector2(larg - ray * 0.55, ray * 0.35)
	var taille := roundi(ray * 1.05)
	for cle in Cartes.EFFETS_ACTION:
		if not eff.has(cle):
			continue
		var v: float = float(eff[cle]) * (m if valeurs.is_empty() and not cle in Cartes.EFFETS_DUREE else 1.0)
		if valeurs.is_empty() and cle in Cartes.EFFETS_DUREE:
			v = float(eff[cle]) * Cartes.multiplicateur_effet(cle, niveau)
		var col_txt := Color.WHITE
		if cle in Cartes.VALEURS_PUISSANCE:
			v = Cartes.puissance(v, fp)
			col_txt = col_val
		var txt := ("%.1f" % v) if cle in Cartes.EFFETS_DUREE else str(roundi(v))
		var col: Color = COULEURS_ICONES.get(cle, Color.GRAY)
		# ombre, anneau sombre, disque de couleur, reflet
		ci.draw_circle(c + Vector2(1.5, 2.5), ray + 1.0, Color(0, 0, 0, 0.45))
		ci.draw_circle(c, ray + 1.5, Color(0.12, 0.08, 0.05))
		ci.draw_circle(c, ray, col.darkened(0.15))
		ci.draw_circle(c + Vector2(0, -ray * 0.25), ray * 0.7, Color(col.lightened(0.35), 0.35))
		ci.draw_arc(c, ray - 1.0, 0, TAU, 24, Color(1, 0.85, 0.5, 0.8), 1.5)
		var t := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
		var pos := c + Vector2(-t.x / 2.0, t.y * 0.3 - ray * 0.08)
		ci.draw_string_outline(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.85))
		ci.draw_string(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, col_txt)
		# petit symbole de l'effet, accroché sous la pastille
		icone(ci, c + Vector2(0, ray * 1.05), cle, maxf(5.0, ray * 0.45))
		c.y += ray * 2.4 + 6.0
	if etat.has("pv_max"):
		_pastilles_vie(ci, cellules, etat, police, ray)


## Couleur des PV : vert, puis rouge sous 35 %.
static func couleur_pv(f: float) -> Color:
	return Color(0.35, 0.8, 0.3) if f > 0.35 else Color(0.9, 0.3, 0.22)


## Combat B : PV dans le coin bas droit de la carte, armure (bouclier) au-dessus, en bleu.
static func _pastilles_vie(ci: CanvasItem, cellules: Array, etat: Dictionary, police: Font, ray: float) -> void:
	var coin: Rect2 = cellules[0]
	for r in cellules:   # la case la plus basse, puis la plus à droite
		if r.end.y > coin.end.y + 1.0 or (absf(r.end.y - coin.end.y) <= 1.0 and r.end.x > coin.end.x):
			coin = r
	var m := epaisseur_cadre(coin)
	var c := coin.end - Vector2(m + ray * 0.95, m + ray * 0.95)
	var pv := float(etat["pv"])
	var f := clampf(pv / maxf(1.0, float(etat["pv_max"])), 0.0, 1.0)
	_pastille(ci, c, ray, couleur_pv(f), str(ceili(pv)), police, f)   # la couleur descend avec les PV
	var bouclier := float(etat.get("bouclier_c", 0.0))
	if bouclier >= 0.5:
		_pastille(ci, c - Vector2(0, ray * 2.3), ray, Color(0.35, 0.55, 0.95), str(roundi(bouclier)), police)
		icone(ci, c - Vector2(ray * 1.15, ray * 2.3), "bouclier", maxf(5.0, ray * 0.45))


## Pastille ronde avec un nombre. `plein` < 1 : elle se vide par le haut, comme une jauge.
static func _pastille(ci: CanvasItem, c: Vector2, ray: float, col: Color, txt: String, police: Font,
		plein := 1.0) -> void:
	ci.draw_circle(c + Vector2(1.5, 2.5), ray + 1.0, Color(0, 0, 0, 0.45))
	ci.draw_circle(c, ray + 1.5, Color(0.12, 0.08, 0.05))
	if plein >= 0.999:
		ci.draw_circle(c, ray, col.darkened(0.15))
		ci.draw_circle(c + Vector2(0, -ray * 0.25), ray * 0.7, Color(col.lightened(0.35), 0.35))
	else:
		ci.draw_circle(c, ray, Color(0.07, 0.05, 0.04))   # partie vide
		if plein > 0.0:
			# segment de disque sous le niveau : angles où le cercle passe sous la ligne
			var h := clampf(1.0 - 2.0 * plein, -1.0, 1.0)
			var a0 := asin(h)
			var pts := PackedVector2Array()
			for n in 25:
				var a := lerpf(a0, PI - a0, n / 24.0)
				pts.append(c + Vector2(cos(a), sin(a)) * ray)
			if pts.size() >= 3 and absf(PI - 2.0 * a0) > 0.05:
				ci.draw_colored_polygon(pts, col.darkened(0.15))
				# surface du liquide : un liseré clair
				ci.draw_line(pts[0], pts[pts.size() - 1], Color(col.lightened(0.45), 0.8), 1.5)
	ci.draw_arc(c, ray - 1.0, 0, TAU, 24, Color(1, 0.85, 0.5, 0.8), 1.5)
	var taille := roundi(ray * (1.05 if txt.length() < 3 else 0.85))
	var t := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
	var pos := c + Vector2(-t.x / 2.0, t.y * 0.3 - ray * 0.08)
	ci.draw_string_outline(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.85))
	ci.draw_string(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, Color.WHITE)


static func rayon_pastille(r0: Rect2) -> float:
	return clampf(r0.size.x * 0.11, 7.0, 15.0)


## Lueur de recharge : un voile coloré monte du bas de la carte jusqu'à `p`, avec une crête droite,
## des étincelles qui s'en échappent et une poussière lumineuse dans la partie chargée.
static func _charge(ci: CanvasItem, morceaux: Array, bbox: Rect2, p: float, col: Color, t: float) -> void:
	# la lueur ne monte que dans le bas de la carte (là où sont les chiffres) : le visage reste dégagé
	var y := bbox.end.y - minf(bbox.size.y, 140.0) * 0.4 * p
	var plein := Rect2(Vector2(bbox.position.x, y), Vector2(bbox.size.x, bbox.end.y - y))
	for r in morceaux:
		var z: Rect2 = r.intersection(plein)
		if z.has_area():
			# dégradé : plus dense près de la crête
			ci.draw_rect(z, Color(col, 0.06 + 0.08 * p))
			var haut := Rect2(z.position, Vector2(z.size.x, minf(z.size.y, 10.0)))
			ci.draw_rect(haut, Color(col, 0.12))
	if p <= 0.01 or p >= 0.999:
		return
	for r in morceaux:
		if y < r.position.y or y > r.end.y or r.size.x < 10:
			continue
		# crête droite, avec un léger halo
		var g := Vector2(r.position.x, y)
		var d := Vector2(r.end.x, y)
		ci.draw_line(g, d, Color(col, 0.3), 6.0)
		ci.draw_line(g, d, Color(col.lightened(0.5), 0.95), 2.0)
		# étincelles qui s'échappent de la crête et montent en dérivant
		for k in 6:
			var phase: float = t * 0.8 + k / 6.0 + r.position.x * 0.01
			var f: float = fmod(phase, 1.0)
			var tirage: float = floorf(phase) * 0.61 + k * 0.37 + r.position.y * 0.013
			var sx: float = r.position.x + 4 + (r.size.x - 8) * fmod(tirage, 1.0) + sin(t * 3.0 + k) * 3.0
			var sy: float = y - f * 18.0
			if sy > r.position.y + 2:
				ci.draw_circle(Vector2(sx, sy), 2.2 * (1.0 - f) + 0.6, Color(col.lightened(0.6), 0.9 * (1.0 - f)))
		# poussière lumineuse qui flotte dans la partie chargée
		for k in 4:
			var phase: float = t * 0.35 + k / 4.0 + r.position.y * 0.007
			var f: float = fmod(phase, 1.0)
			var tirage: float = floorf(phase) * 0.43 + k * 0.29 + r.position.x * 0.017
			var mx: float = r.position.x + 6 + (r.size.x - 12) * fmod(tirage, 1.0)
			var my: float = r.end.y - 4 - f * (r.end.y - 4 - y)
			if my > y + 3:
				ci.draw_circle(Vector2(mx, my), 1.4, Color(col.lightened(0.4), 0.5 * sin(f * PI)))


## Voile violet (peste) ou halo doré (ferveur) sur une carte en combat.
static func aura(ci: CanvasItem, cellules: Array, etat: Dictionary) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if float(etat.get("peste", 0.0)) > 0.0:
		for r in cellules:
			ci.draw_rect(r, Color(0.45, 0.2, 0.55, 0.3))
			for b in 3:   # bulles qui montent
				var p: Vector2 = r.position + Vector2(r.size.x * (0.25 + 0.25 * b), r.size.y * (1.0 - fmod(t * 0.4 + b * 0.33, 1.0)))
				ci.draw_circle(p, 3.0, Color(0.7, 0.45, 0.8, 0.6))
	if float(etat.get("ferveur", 0.0)) > 0.0:
		var a := 0.55 + 0.35 * sin(t * 6.0)
		for r in cellules:
			ci.draw_rect(r.grow(-2), Color(1.0, 0.8, 0.25, a), false, 4.0)


## Givre sur une carte gelée.
static func givre(ci: CanvasItem, cellules: Array) -> void:
	for r in cellules:
		ci.draw_rect(r, Color(0.7, 0.88, 1.0, 0.35))
		var c: Vector2 = r.get_center()
		for a in 3:
			var d: Vector2 = Vector2.from_angle(a * PI / 3.0) * r.size.x * 0.22
			ci.draw_line(c - d, c + d, Color(1, 1, 1, 0.8), 2.0)


## Petite icône ronde pour un effet (dessinée, sans police spéciale).
static func icone(ci: CanvasItem, c: Vector2, cle: String, r: float) -> void:
	var col: Color = COULEURS_ICONES.get(cle, Color.GRAY)
	ci.draw_circle(c, r, col)
	ci.draw_arc(c, r, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
	var b := Color(1, 1, 1, 0.95)
	match cle:
		"degats":   # épée
			ci.draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), b, 2.0)
			ci.draw_line(c + Vector2(-5, 1), c + Vector2(-1, 5), b, 2.0)
		"bouclier":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -5), c + Vector2(5, -5), c + Vector2(5, 0),
				c + Vector2(0, 6), c + Vector2(-5, 0)]), b)
		"soin":
			ci.draw_rect(Rect2(c + Vector2(-1.5, -5), Vector2(3, 10)), b)
			ci.draw_rect(Rect2(c + Vector2(-5, -1.5), Vector2(10, 3)), b)
		"poison":   # goutte
			ci.draw_circle(c + Vector2(0, 2), 3.5, b)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-3.4, 1), c + Vector2(0, -6), c + Vector2(3.4, 1)]), b)
		"renfort":   # flèche vers le haut
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(-5, 0)]), b)
			ci.draw_rect(Rect2(c + Vector2(-1.5, 0), Vector2(3, 5)), b)
		"hate":   # double chevron
			ci.draw_polyline(PackedVector2Array([c + Vector2(-5, -4), c + Vector2(-1, 0), c + Vector2(-5, 4)]), b, 2.0)
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4)]), b, 2.0)
		"brulure":   # flamme
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(4.5, 1), c + Vector2(2.5, 5),
				c + Vector2(-2.5, 5), c + Vector2(-4.5, 1)]), b)
		"gel":   # flocon
			for a in 3:
				var d := Vector2.from_angle(a * PI / 3.0) * 5.5
				ci.draw_line(c - d, c + d, b, 1.6)
		"peste":   # crâne
			ci.draw_circle(c + Vector2(0, -1), 4.5, b)
			ci.draw_rect(Rect2(c + Vector2(-2.5, 2), Vector2(5, 3.5)), b)
			ci.draw_circle(c + Vector2(-1.8, -1.5), 1.3, col)
			ci.draw_circle(c + Vector2(1.8, -1.5), 1.3, col)
		"ferveur":   # soleil
			ci.draw_circle(c, 3.0, b)
			for a in 8:
				var d := Vector2.from_angle(a * PI / 4.0)
				ci.draw_line(c + d * 4.0, c + d * 6.5, b, 1.5)
		"ralentir":   # sablier
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -5), c + Vector2(4, -5), c + Vector2(0, 0)]), b)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, 5), c + Vector2(4, 5), c + Vector2(0, 0)]), b)
