class_name RenduCarte
extends RefCounted
## Dessin des cartes JCJ : illustration, cadre du type, bandeau du nom, icônes chiffrées,
## barre de recharge. Utilisé par le plateau, la réserve, les événements et l'éditeur.

const COULEURS_ICONES := {
	"degats": Color(0.78, 0.2, 0.16), "bouclier": Color(0.3, 0.5, 0.85), "soin": Color(0.25, 0.65, 0.3),
	"poison": Color(0.45, 0.6, 0.12), "renfort": Color(0.85, 0.5, 0.15), "hate": Color(0.85, 0.75, 0.2),
	"ralentir": Color(0.3, 0.7, 0.75), "brulure": Color(0.9, 0.45, 0.1), "gel": Color(0.55, 0.8, 0.95),
	"peste": Color(0.5, 0.3, 0.6), "ferveur": Color(0.9, 0.7, 0.15),
	"pieces": Color(0.72, 0.45, 0.2),   # pièces de récupération : rouage d'ivoire sur disque de cuivre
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
	# recharge : une lueur monte du bas de la carte, crête ondulante et étincelles ; prête, la carte brille
	var rech := Cartes.recharge(def)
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
	# filet de métal (selon le niveau) aux coins arrondis, médaillon de faction ;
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
	# le bandeau du nom monte au ras du haut du cadre et s'ouvre de part et d'autre du crâne (ou du médaillon)
	var c := m
	var atlas_ := cadre_illustre(String(def.get("faction", "")), niveau, Cartes.legendaire(def))
	var rm_ := rayon_medaillon(r0)
	var geo := geometrie(String(def.get("faction", "")))
	var y_nom := r0.size.y * float(geo["nom"]) if atlas_ != null else m + 1.0
	var mx := r0.position.x + larg / 2.0
	var trou := ((geo["embleme"] as Rect2).size.x * r0.size.x / (geo["cadre"] as Rect2).size.x * float(geo["embleme_k"]) * 0.36
		if atlas_ != null else rm_ + 1.0) + 2.0
	# à droite du bandeau, la place est prise par la pastille des chiffres
	var place := rayon_pastille(r0) * 1.45
	var g0 := r0.position.x + c
	var gauche := Rect2(Vector2(g0, r0.position.y + y_nom), Vector2(mx - trou - g0, 18))
	var droite := Rect2(Vector2(mx + trou, r0.position.y + y_nom), Vector2(r0.position.x + larg - c - mx - trou, 18))
	ci.draw_rect(gauche, Color(0, 0, 0, 0.6))
	ci.draw_rect(droite, Color(0, 0, 0, 0.6))
	# blasons des familles dans le coin supérieur gauche (en miroir des pastilles de l'action)
	var sans_blason := []
	var ray_b := rayon_pastille(r0)
	var cb := r0.position + Vector2(ray_b * 0.35, ray_b * 0.3)
	var n_blasons := 0
	for f in Cartes.familles(def):
		var tex_b: Texture2D = Donnees.texture("blasons/%s.png" % f)
		if tex_b == null:
			sans_blason.append(f)
			continue
		var cote := ray_b * 2.25
		ci.draw_texture_rect(tex_b, Rect2(cb - Vector2(cote, cote) / 2.0 + Vector2(1.5, 2.5), Vector2(cote, cote)), false, Color(0, 0, 0, 0.5))
		ci.draw_texture_rect(tex_b, Rect2(cb - Vector2(cote, cote) / 2.0, Vector2(cote, cote)), false)
		cb.y += cote * 0.95
		n_blasons += 1
	_nom_coupe(ci, police, String(def.get("nom", "")), gauche.grow_individual(-3.0 - (ray_b * 0.75 if n_blasons > 0 else 0.0), 0, -2, 0),
		droite.grow_individual(-3, 0, -place + 2.0, 0))
	var y_mot := 32.0 + y_nom
	# sur le plateau (details = false) ou les toutes petites cartes, pas de mots-clés : l'illustration d'abord
	var assez_grande := details and r0.size.y >= 110.0
	if assez_grande and not sans_blason.is_empty():   # familles sans blason : leur nom, en attendant
		var noms := sans_blason.map(func(f): return Cartes.nom_famille(f))
		ci.draw_string(police, r0.position + Vector2(5 + m + (ray_b * 2.2 if n_blasons > 0 else 0.0), y_mot), " · ".join(noms),
				HORIZONTAL_ALIGNMENT_LEFT, larg - 10 - 2.0 * m, 11, Color(0.8, 0.9, 1.0))
		y_mot += 14
	if assez_grande:
		# chaque règle passe à la ligne si besoin ; on s'arrête avant la pastille des PV
		var w_txt := larg - 10 - 2.0 * m
		var bas := r0.size.y - rayon_pastille(r0) * 1.9
		for r in Cartes.regles(def):
			var reste := int((bas - y_mot) / 12.0)
			if reste < 1:
				break
			var tr := Cartes.mot_regle(r, def, niveau)
			var h := police.get_multiline_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, w_txt, 11, mini(reste, 3)).y
			ci.draw_multiline_string_outline(police, r0.position + Vector2(5 + m, y_mot), tr, HORIZONTAL_ALIGNMENT_LEFT,
					w_txt, 11, mini(reste, 3), 3, Color(0, 0, 0, 0.7))
			ci.draw_multiline_string(police, r0.position + Vector2(5 + m, y_mot), tr, HORIZONTAL_ALIGNMENT_LEFT,
					w_txt, 11, mini(reste, 3), Color(0.95, 0.8, 0.3))
			y_mot += h + 2.0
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
	if avec_chiffres:
		chiffres(ci, cellules, def, niveau, valeurs, etat)


# --- Cadre des cartes : filet de métal fin, coins arrondis, médaillon de faction -----------------
# Dessiné par le jeu plutôt qu'illustré : à la taille d'une carte sur téléphone, seules des formes
# franches restent lisibles. Le métal (bronze, argent, or) montre le niveau. Tout reste dans les cases,
# sauf le médaillon qui mord à peine sur l'espace entre deux cartes.
const ECART_CASES := 4.0
const ARRONDI := 2.6   # rayon des coins, en épaisseurs de cadre
const FOND_COIN := Color(0.08, 0.07, 0.06)   # ce qu'on voit derrière un coin arrondi (case du plateau)
const METAUX := [Color(0.74, 0.47, 0.24), Color(0.8, 0.82, 0.86), Color(0.98, 0.78, 0.28)]   # bronze, argent, or
const OS_ := Color(0.93, 0.89, 0.8)


## Nom réparti sur les deux morceaux du bandeau (de part et d'autre du crâne) : on coupe entre deux mots
## là où les deux moitiés tiennent le mieux, et on réduit la police si besoin.
static func _nom_coupe(ci: CanvasItem, police: Font, nom: String, g: Rect2, d: Rect2) -> void:
	var mots := nom.split(" ", false)
	if mots.is_empty():
		return
	var meilleur := [nom, "", INF]
	for k in range(1, mots.size() + 1):
		var a := " ".join(mots.slice(0, k))
		var b := " ".join(mots.slice(k))
		var ra := police.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / maxf(1.0, g.size.x)
		var rb := police.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / maxf(1.0, d.size.x) if b != "" else 0.0
		if maxf(ra, rb) < meilleur[2]:
			meilleur = [a, b, maxf(ra, rb)]
	var taille := clampi(int(13.0 / maxf(1.0, meilleur[2])), 9, 13)
	ci.draw_string(police, g.position + Vector2(0, 13), meilleur[0], HORIZONTAL_ALIGNMENT_LEFT, g.size.x, taille, Color.WHITE)
	if meilleur[1] != "":
		ci.draw_string(police, d.position + Vector2(0, 13), meilleur[1], HORIZONTAL_ALIGNMENT_LEFT, d.size.x, taille, Color.WHITE)


static func epaisseur_cadre(r: Rect2) -> float:
	return clampf(minf(r.size.x, r.size.y) * 0.022, 2.0, 3.5)


## Couleur du métal : bronze au niveau 1, argent au 2, or au 3 et plus.
static func metal(niveau: int) -> Color:
	return METAUX[clampi(niveau, 1, 3) - 1]


## Rayon du médaillon de faction.
static func rayon_medaillon(r0: Rect2) -> float:
	return clampf(minf(r0.size.x, r0.size.y) * 0.1, 8.0, 13.0)


static func _cadre_sobre(ci: CanvasItem, cellules: Array, def: Dictionary, niveau: int, ep: float) -> void:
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
	var legende := Cartes.legendaire(def)
	var atlas := cadre_illustre(String(def.get("faction", "")), niveau, legende)
	if legende:
		_halo(ci, cellules, voisins)
	# légère ombre colorée (couleur du type de la carte) le long des bords intérieurs
	var teinte: Color = (Cartes.COULEURS_TYPES.get(Cartes.type_principal(def), Color.GRAY) as Color).lightened(0.3)
	var largeur_ombre := ep * 3.2
	var bandes := 6
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var lx := r.size.x + (pas if v["d"] else 0.0)
		var ly := r.size.y + (pas if v["b"] else 0.0)
		for j in bandes:
			var e := largeur_ombre / bandes
			var o := ep + j * e
			var col := Color(teinte.r, teinte.g, teinte.b, 0.6 * pow(1.0 - float(j) / bandes, 1.5))
			if not v["h"]:
				ci.draw_rect(Rect2(r.position + Vector2(0, o), Vector2(lx, e)), col)
			if not v["b"]:
				ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - o - e), Vector2(lx, e)), col)
			if not v["g"]:
				ci.draw_rect(Rect2(r.position + Vector2(o, 0), Vector2(e, ly)), col)
			if not v["d"]:
				ci.draw_rect(Rect2(Vector2(r.end.x - o - e, r.position.y), Vector2(e, ly)), col)
	if atlas != null:
		_cadre_atlas(ci, cellules, voisins, atlas, geometrie(String(def.get("faction", ""))))
		if legende:
			_eclats(ci, cellules, voisins)
		return
	# filet de métal : aplat, reflet côté extérieur, arête sombre côté illustration
	var m := DIAMANT if legende else metal(niveau)
	var clair := m.lightened(0.5)
	var sombre := m.darkened(0.55)
	var f := maxf(1.0, ep * 0.35)
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var lx := r.size.x + (pas if v["d"] else 0.0)
		var ly := r.size.y + (pas if v["b"] else 0.0)
		if not v["h"]:
			ci.draw_rect(Rect2(r.position, Vector2(lx, ep)), m)
			ci.draw_rect(Rect2(r.position, Vector2(lx, f)), clair)
			ci.draw_rect(Rect2(r.position + Vector2(0, ep - f), Vector2(lx, f)), sombre)
		if not v["b"]:
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - ep), Vector2(lx, ep)), m.darkened(0.15))
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - ep), Vector2(lx, f)), sombre)
		if not v["g"]:
			ci.draw_rect(Rect2(r.position, Vector2(ep, ly)), m)
			ci.draw_rect(Rect2(r.position, Vector2(f, ly)), clair)
			ci.draw_rect(Rect2(r.position + Vector2(ep - f, 0), Vector2(f, ly)), sombre)
		if not v["d"]:
			ci.draw_rect(Rect2(Vector2(r.end.x - ep, r.position.y), Vector2(ep, ly)), m.darkened(0.15))
			ci.draw_rect(Rect2(Vector2(r.end.x - ep, r.position.y), Vector2(f, ly)), sombre)
	# coins saillants arrondis : on masque l'angle, puis un quart de cercle de métal
	var rc := ep * ARRONDI
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		# [saillant, angle, centre de l'arrondi, angle de départ]
		var coins := [[not v["h"] and not v["g"], r.position, r.position + Vector2(rc, rc), PI],
			[not v["h"] and not v["d"], Vector2(r.end.x, r.position.y), Vector2(r.end.x - rc, r.position.y + rc), PI * 1.5],
			[not v["b"] and not v["d"], r.end, r.end - Vector2(rc, rc), 0.0],
			[not v["b"] and not v["g"], Vector2(r.position.x, r.end.y), Vector2(r.position.x + rc, r.end.y - rc), PI * 0.5]]
		for k in coins:
			if not k[0]:
				continue
			var centre: Vector2 = k[2]
			var a0: float = k[3]
			var masque := PackedVector2Array([k[1]])
			for n in 9:
				var a := a0 + PI * 0.5 * n / 8.0
				masque.append(centre + Vector2(cos(a), sin(a)) * rc)
			ci.draw_colored_polygon(masque, FOND_COIN)
			ci.draw_arc(centre, rc - ep * 0.5, a0, a0 + PI * 0.5, 10, m, ep, true)
			ci.draw_arc(centre, rc - ep + f * 0.5, a0, a0 + PI * 0.5, 10, sombre, f, true)
	# médaillon de faction, au milieu du bord du haut
	var haut := INF
	for r in cellules:
		haut = minf(haut, r.position.y)
	var g := INF
	var d_ := -INF
	for r in cellules:
		if absf(r.position.y - haut) < 2.0:
			g = minf(g, r.position.x)
			d_ = maxf(d_, r.end.x)
	var rm := rayon_medaillon(cellules[0])
	medaillon(ci, Vector2((g + d_) / 2.0, haut + rm * 0.62), rm, String(def.get("faction", "")), m)
	if legende:
		_eclats(ci, cellules, voisins)


# --- Légendaires : cadre de diamant, halo qui respire, éclats qui courent le long du cadre ---------
const DIAMANT := Color(0.72, 0.9, 1.0)


## Bords extérieurs de la forme : [[début, fin]], dans l'ordre des cases.
static func _bords_exterieurs(cellules: Array, voisins: Array) -> Array:
	var res := []
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var lx := r.size.x + (ECART_CASES if v["d"] else 0.0)
		var ly := r.size.y + (ECART_CASES if v["b"] else 0.0)
		if not v["h"]:
			res.append([r.position, r.position + Vector2(lx, 0)])
		if not v["d"]:
			res.append([Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + ly)])
		if not v["b"]:
			res.append([Vector2(r.position.x, r.end.y), Vector2(r.position.x + lx, r.end.y)])
		if not v["g"]:
			res.append([r.position, r.position + Vector2(0, ly)])
	return res


static func _halo(ci: CanvasItem, cellules: Array, voisins: Array) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var souffle := 0.5 + 0.5 * sin(t * 2.2)
	for b in _bords_exterieurs(cellules, voisins):
		for k in 4:
			var e := 3.0 + k * 3.5
			var a := (0.3 - k * 0.065) * (0.6 + 0.4 * souffle)
			ci.draw_line(b[0], b[1], Color(0.55, 0.85, 1.0, a), e)


static func _eclats(ci: CanvasItem, cellules: Array, voisins: Array) -> void:
	var bords := _bords_exterieurs(cellules, voisins)
	var total := 0.0
	for b in bords:
		total += (b[1] - b[0]).length() as float
	if total <= 0.0:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var taille := clampf((cellules[0] as Rect2).size.x * 0.08, 6.0, 12.0)
	for k in 3:
		var d := fmod(t * 60.0 + total * k / 3.0, total)
		for b in bords:
			var l: float = (b[1] - b[0]).length()
			if d <= l:
				var p: Vector2 = b[0] + (b[1] - b[0]) * (d / l)
				var pulse := 0.6 + 0.4 * sin(t * 7.0 + k * 2.0)
				_etoile(ci, p, taille * pulse, Color(1, 1, 1, 0.9))
				break
			d -= l


static func _etoile(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var f := s * 0.18
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(f, 0), c + Vector2(0, s), c + Vector2(-f, 0)]), col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s, 0), c + Vector2(0, -f), c + Vector2(s, 0), c + Vector2(0, f)]), col)
	ci.draw_circle(c, f * 1.4, Color(0.8, 0.95, 1.0, col.a))


# --- Cadre illustré (Hommes-rats, Garde) : un cadre peint, découpé en coins, bords et emblème --------
# L'image (images/cadre/cadre_<faction>_<métal>.png) est un cadre : on en tire les quatre coins, un bout
# de chaque bord (étiré le long des bords extérieurs de la forme) et l'emblème du haut (crâne des rats,
# lanterne de la Garde). Ainsi le même cadre habille toutes les formes, coins en L compris. Le métal suit
# le niveau (bronze, argent, or), diamant pour les légendaires.
const CADRES_ILLUSTRES := {"HR": "cadre/cadre_rats_%s.png", "G": "cadre/cadre_garde_%s.png"}
const NOMS_METAUX := ["bronze", "argent", "or"]
# Repères dans chaque image : cadre = bords extérieurs ; haut, bas, gauche, droite = bouts de bord (dont la
# ligne extérieure tombe sur celle du cadre) ; emblème, son centre x et son agrandissement.
const GEOMETRIES := {
	"HR": {"cadre": Rect2(51.5, 79.0, 713.5, 628.0),
		"coins": [Rect2(0, 0, 131, 131), Rect2(685, 0, 135, 131), Rect2(685, 627, 135, 133), Rect2(0, 627, 131, 133)],
		"haut": Rect2(135, 66, 200, 50), "bas": Rect2(150, 666, 500, 50),
		"gauche": Rect2(40, 166, 50, 400), "droite": Rect2(725, 166, 50, 400),
		"embleme": Rect2(335, 30, 120, 120), "embleme_x": 395.0, "embleme_k": 1.25, "nom": 0.065},
	# Garde : les bords sont tous tirés du bord du bas (retourné, tourné), le seul long et nu
	"G": {"cadre": Rect2(45.75, 66.75, 549, 610.5),
		"coins": [Rect2(0, 22.5, 153.75, 180), Rect2(487.5, 22.5, 153.75, 180), Rect2(487.5, 540, 153.75, 183.75),
			Rect2(0, 540, 153.75, 183.75)],
		"haut": Rect2(645, 54, 326.25, 67.5), "bas": Rect2(157.5, 622.5, 326.25, 67.5),
		"gauche": Rect2(33.75, 735, 67.5, 326.25), "droite": Rect2(540, 735, 67.5, 326.25),
		"embleme": Rect2(251.25, 0, 142.5, 187.5), "embleme_x": 320.25, "embleme_k": 1.0, "nom": 0.085},
}
const PIQUES := 0.8   # les pointes des coins, un peu réduites pour ne pas trop mordre sur les voisines

static var _atlas_cadres := {}


static func cadre_illustre(faction: String, niveau: int, legende := false) -> Texture2D:
	if not CADRES_ILLUSTRES.has(faction):
		return null
	var metal_: String = "diamant" if legende else NOMS_METAUX[clampi(niveau, 1, 3) - 1]
	var chemin: String = "res://images/" + CADRES_ILLUSTRES[faction] % metal_
	if not _atlas_cadres.has(chemin):
		_atlas_cadres[chemin] = load(chemin) if ResourceLoader.exists(chemin) else null
	return _atlas_cadres[chemin]


## Repères du cadre illustré d'une faction (ceux des rats par défaut).
static func geometrie(faction: String) -> Dictionary:
	return GEOMETRIES.get(faction, GEOMETRIES["HR"])


static func _cadre_atlas(ci: CanvasItem, cellules: Array, voisins: Array, tex: Texture2D, geo: Dictionary) -> void:
	var A_CADRE: Rect2 = geo["cadre"]
	var A_COINS: Array = geo["coins"]
	var A_HAUT: Rect2 = geo["haut"]
	var A_BAS: Rect2 = geo["bas"]
	var A_GAUCHE: Rect2 = geo["gauche"]
	var A_DROITE: Rect2 = geo["droite"]
	var A_EMBLEME: Rect2 = geo["embleme"]
	var pas := ECART_CASES
	var echelle := (cellules[0] as Rect2).size.x / A_CADRE.size.x
	var s := echelle
	# bords : du coin intérieur au coin intérieur, ou jusqu'à la case voisine (et par-dessus l'écart)
	var c0: Rect2 = A_COINS[0]
	var rentre_x := (c0.end.x - A_CADRE.position.x) * s * PIQUES
	var rentre_y := (c0.end.y - A_CADRE.position.y) * s * PIQUES
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var x0 := r.position.x + (0.0 if v["g"] else rentre_x * 0.9)
		var x1 := r.end.x + (pas if v["d"] else -rentre_x * 0.9)
		var y0 := r.position.y + (0.0 if v["h"] else rentre_y * 0.9)
		var y1 := r.end.y + (pas if v["b"] else -rentre_y * 0.9)
		if not v["h"]:
			ci.draw_texture_rect_region(tex, Rect2(x0, r.position.y - (A_CADRE.position.y - A_HAUT.position.y) * s,
				x1 - x0, A_HAUT.size.y * s), A_HAUT)
		if not v["b"]:
			ci.draw_texture_rect_region(tex, Rect2(x0, r.end.y - (A_CADRE.end.y - A_BAS.position.y) * s,
				x1 - x0, A_BAS.size.y * s), A_BAS)
		if not v["g"]:
			ci.draw_texture_rect_region(tex, Rect2(r.position.x - (A_CADRE.position.x - A_GAUCHE.position.x) * s, y0,
				A_GAUCHE.size.x * s, y1 - y0), A_GAUCHE)
		if not v["d"]:
			ci.draw_texture_rect_region(tex, Rect2(r.end.x - (A_CADRE.end.x - A_DROITE.position.x) * s, y0,
				A_DROITE.size.x * s, y1 - y0), A_DROITE)
	# coins saillants : le coin de l'image, son angle extérieur posé sur l'angle de la case
	for i in cellules.size():
		var r: Rect2 = cellules[i]
		var v: Dictionary = voisins[i]
		var angles := [[not v["h"] and not v["g"], r.position, A_CADRE.position],
			[not v["h"] and not v["d"], Vector2(r.end.x, r.position.y), Vector2(A_CADRE.end.x, A_CADRE.position.y)],
			[not v["b"] and not v["d"], r.end, A_CADRE.end],
			[not v["b"] and not v["g"], Vector2(r.position.x, r.end.y), Vector2(A_CADRE.position.x, A_CADRE.end.y)]]
		for k in 4:
			if not angles[k][0]:
				continue
			var src: Rect2 = A_COINS[k]
			var coin_src: Vector2 = angles[k][2]
			var e := s * PIQUES
			var dest := Rect2(angles[k][1] + (src.position - coin_src) * e, src.size * e)
			ci.draw_texture_rect_region(tex, dest, src)
	# le crâne au milieu du bord du haut
	var haut := INF
	for r in cellules:
		haut = minf(haut, r.position.y)
	var g := INF
	var d_ := -INF
	for r in cellules:
		if absf(r.position.y - haut) < 2.0:
			g = minf(g, r.position.x)
			d_ = maxf(d_, r.end.x)
	var t := s * float(geo["embleme_k"])
	var centre := Vector2((g + d_) / 2.0, haut)
	ci.draw_texture_rect_region(tex, Rect2(centre + (A_EMBLEME.position - Vector2(geo["embleme_x"], A_CADRE.position.y)) * t,
		A_EMBLEME.size * t), A_EMBLEME)


## Médaillon de faction : anneau de métal, fond sombre, emblème en os ou en métal clair.
static func medaillon(ci: CanvasItem, c: Vector2, rm: float, faction: String, m: Color) -> void:
	ci.draw_circle(c + Vector2(0.8, 1.5), rm + 0.8, Color(0, 0, 0, 0.5))
	ci.draw_circle(c, rm + 0.8, m.darkened(0.6))
	ci.draw_circle(c, rm, m)
	ci.draw_arc(c, rm - 0.6, PI * 1.1, PI * 1.9, 10, m.lightened(0.55), 1.0, true)
	ci.draw_circle(c, rm * 0.84, Color(0.1, 0.08, 0.07))
	embleme(ci, c, rm * 0.74, faction)


## Emblème d'une faction, dans un carré de demi-côté s : crâne de rat (Hommes-rats), poing fermé (Garde),
## crâne humain (Nécromants), losange sinon.
static func embleme(ci: CanvasItem, c: Vector2, s: float, faction: String) -> void:
	var trou := Color(0.1, 0.08, 0.07)
	match faction:
		"HR":   # crâne de rat vu de face : boîte crânienne large et basse, long museau en pointe, incisives
			var pts := PackedVector2Array()
			for n in 13:
				var a := PI + PI * n / 12.0
				pts.append(c + Vector2(cos(a) * 0.7, sin(a) * 0.48 - 0.3) * s)
			pts.append(c + Vector2(0.62, -0.05) * s)
			pts.append(c + Vector2(0.14, 0.72) * s)
			pts.append(c + Vector2(-0.14, 0.72) * s)
			pts.append(c + Vector2(-0.62, -0.05) * s)
			ci.draw_colored_polygon(pts, OS_)
			# pommettes saillantes, orbites rondes, narines, incisives
			ci.draw_circle(c + Vector2(-0.6, -0.08) * s, 0.15 * s, OS_)
			ci.draw_circle(c + Vector2(0.6, -0.08) * s, 0.15 * s, OS_)
			ci.draw_circle(c + Vector2(-0.3, -0.24) * s, 0.17 * s, trou)
			ci.draw_circle(c + Vector2(0.3, -0.24) * s, 0.17 * s, trou)
			ci.draw_circle(c + Vector2(-0.06, 0.5) * s, 0.05 * s, trou)
			ci.draw_circle(c + Vector2(0.06, 0.5) * s, 0.05 * s, trou)
			ci.draw_rect(Rect2(c + Vector2(-0.12, 0.7) * s, Vector2(0.11, 0.32) * s), OS_)
			ci.draw_rect(Rect2(c + Vector2(0.01, 0.7) * s, Vector2(0.11, 0.32) * s), OS_)
		"G":   # lanterne dans un écu : la Garde apporte la lumière et repousse les ténèbres
			var ecu := PackedVector2Array()
			for q in [Vector2(-0.72, -0.82), Vector2(0.72, -0.82), Vector2(0.72, 0.15), Vector2(0.5, 0.62),
					Vector2(0.0, 0.95), Vector2(-0.5, 0.62), Vector2(-0.72, 0.15)]:
				ecu.append(c + q * s)
			ci.draw_colored_polygon(ecu, Color(0.14, 0.27, 0.58))
			var bord := ecu.duplicate()
			bord.append(ecu[0])
			ci.draw_polyline(bord, Color(0.82, 0.84, 0.88), maxf(1.0, s * 0.1))
			var laiton := Color(0.9, 0.7, 0.32)
			var l := maxf(1.0, s * 0.08)
			ci.draw_arc(c + Vector2(0, -0.6) * s, 0.1 * s, 0, TAU, 12, laiton, l)   # anneau
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.12, -0.5) * s, c + Vector2(0.12, -0.5) * s,
				c + Vector2(0.24, -0.34) * s, c + Vector2(-0.24, -0.34) * s]), laiton)   # chapeau
			ci.draw_circle(c + Vector2(0, -0.02) * s, 0.42 * s, Color(1, 0.8, 0.35, 0.25))   # halo
			ci.draw_rect(Rect2(c + Vector2(-0.2, -0.34) * s, Vector2(0.4, 0.58) * s), Color(1, 0.88, 0.5))   # verre allumé
			ci.draw_circle(c + Vector2(0, -0.02) * s, 0.09 * s, Color(1, 1, 0.9))   # flamme
			for x in [-0.2, 0.0, 0.2]:   # montants
				ci.draw_line(c + Vector2(x, -0.34) * s, c + Vector2(x, 0.24) * s, laiton.darkened(0.2), l * (0.6 if x == 0.0 else 1.0))
			ci.draw_rect(Rect2(c + Vector2(-0.26, 0.24) * s, Vector2(0.52, 0.12) * s), laiton)   # socle
		"N", "NEC":   # crâne humain : boîte crânienne, mâchoire, orbites, nez, dents
			ci.draw_circle(c + Vector2(0, -0.2) * s, 0.68 * s, OS_)
			ci.draw_rect(Rect2(c + Vector2(-0.38, 0.2) * s, Vector2(0.76, 0.62) * s), OS_)
			ci.draw_circle(c + Vector2(-0.28, -0.08) * s, 0.2 * s, trou)
			ci.draw_circle(c + Vector2(0.28, -0.08) * s, 0.2 * s, trou)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0.12) * s, c + Vector2(-0.1, 0.34) * s,
				c + Vector2(0.1, 0.34) * s]), trou)
			for x in [-0.2, 0.0, 0.2]:
				ci.draw_line(c + Vector2(x, 0.55) * s, c + Vector2(x, 0.82) * s, trou, maxf(1.0, s * 0.08))
		_:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.7) * s, c + Vector2(0.55, 0) * s,
				c + Vector2(0, 0.7) * s, c + Vector2(-0.55, 0) * s]), OS_)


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
		anneau(ci, c, ray)
		var t := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
		var pos := c + Vector2(-t.x / 2.0, t.y * 0.3 - ray * 0.08)
		ci.draw_string_outline(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.85))
		ci.draw_string(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, col_txt)
		# petit symbole de l'effet, accroché sous la pastille
		icone(ci, c + Vector2(0, ray * 1.05), cle, maxf(5.0, ray * 0.45))
		c.y += ray * 2.4 + 6.0
	# carte qui rapporte des pièces de récupération : leur sigle sous les chiffres
	if donne_pieces(def):
		icone(ci, c + Vector2(0, -ray * 0.35), "pieces", maxf(6.0, ray * 0.72))
	if etat.has("pv_max"):
		_pastilles_vie(ci, cellules, etat, police, ray)
	elif Incursion.moteur == "melee":   # hors combat (choix, réserve, plateau) : les PV pleins de la carte
		var e := {"pv": Cartes.pv(def, niveau), "pv_max": Cartes.pv(def, niveau)}
		_pastilles_vie(ci, cellules, e, police, ray)


## La carte a une règle qui rapporte des pièces de récupération.
static func donne_pieces(def: Dictionary) -> bool:
	return Cartes.regles(def).any(func(r): return String(r.get("effet", "")) == "pieces" and float(r.get("valeur", 0)) > 0.0)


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
	anneau(ci, c, ray)
	var taille := roundi(ray * (1.05 if txt.length() < 3 else 0.85))
	var t := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
	var pos := c + Vector2(-t.x / 2.0, t.y * 0.3 - ray * 0.08)
	ci.draw_string_outline(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.85))
	ci.draw_string(police, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, Color.WHITE)


## Anneau de fer riveté autour d'une pastille de rayon `ray` (images/ui/anneau.png : diamètre extérieur
## 253 px sur 256, bord intérieur à 80 %) ; à défaut, un liseré doré.
static func anneau(ci: CanvasItem, c: Vector2, ray: float) -> void:
	var tex: Texture2D = Donnees.texture("ui/anneau.png")
	if tex == null:
		ci.draw_arc(c, ray - 1.0, 0, TAU, 24, Color(1, 0.85, 0.5, 0.8), 1.5)
		return
	var re := (ray + 1.0) / 0.8 * 128.0 / 126.8
	ci.draw_texture_rect(tex, Rect2(c - Vector2(re, re), Vector2(re, re) * 2.0), false)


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


## Petite icône ronde pour un effet : disque de la couleur de l'effet, symbole d'ivoire gravé
## (images/icones/<clé>.png) ; s'il manque, un symbole dessiné.
static func icone(ci: CanvasItem, c: Vector2, cle: String, r: float) -> void:
	var col: Color = COULEURS_ICONES.get(cle, Color.GRAY)
	ci.draw_circle(c, r, col)
	ci.draw_arc(c, r, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
	var tex: Texture2D = Donnees.texture("icones/%s.png" % cle)
	if tex != null:
		var cote := r * 1.6
		ci.draw_texture_rect(tex, Rect2(c + Vector2(1, 1.5) - Vector2(cote, cote) / 2.0, Vector2(cote, cote)), false,
			Color(0, 0, 0, 0.55))   # ombre
		ci.draw_texture_rect(tex, Rect2(c - Vector2(cote, cote) / 2.0, Vector2(cote, cote)), false)
		return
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
