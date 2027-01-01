# Test : conditions de placement de la Garde impériale (Rang serré sur rangée ou colonne, Miroir),
# jugées sur le plateau de départ ; les cases ouvertes sont déduites du plateau.
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_formations.gd
extends SceneTree


func _c(id: String, x: int, y: int) -> Dictionary:
	return {"id": id, "niveau": 1, "ancre": Vector2i(x, y)}


func _initialize():
	var defs := {}
	var base := {"faction": "G", "familles": ["imperiale"], "forme": "1", "rang": 1, "types": ["troupe"], "portee": "melee"}
	defs["serre"] = base.merged({"id": "serre", "nom": "S", "action": {"degats": 10},
		"regles": [{"genre": "passif", "effet": "principale", "valeur": 5, "cible": "soi", "condition": "rangee_pleine", "condition_filtre": "imperiale"}]})
	defs["col"] = base.merged({"id": "col", "nom": "C", "action": {"degats": 10},
		"regles": [{"genre": "passif", "effet": "principale", "valeur": 5, "cible": "soi", "condition": "colonne_pleine", "condition_filtre": "imperiale"}]})
	defs["miroir"] = base.merged({"id": "miroir", "nom": "M", "action": {"degats": 10},
		"regles": [{"genre": "passif", "effet": "principale", "valeur": 5, "cible": "soi", "condition": "miroir", "condition_filtre": "meme_carte"}]})
	defs["imp"] = base.merged({"id": "imp", "nom": "I", "action": {"degats": 10}, "regles": []}, true)
	defs["rat"] = base.merged({"id": "rat", "nom": "R", "faction": "HR", "familles": ["vermine"], "action": {"degats": 10}, "regles": []}, true)
	var echecs := []
	var ok := func(p: Array, i: int) -> bool:
		return Cartes.condition_ok(p, defs, i, defs[p[i]["id"]]["regles"][0])
	# Rang serré (rangée) : plateau 3x3 (une carte en (2,2)), rangée 0 pleine d'impériales
	var p := [_c("serre", 0, 0), _c("imp", 1, 0), _c("imp", 2, 0), _c("imp", 2, 2)]
	if not ok.call(p, 0): echecs.append("rangée pleine non vue")
	p[1] = _c("rat", 1, 0)
	if ok.call(p, 0): echecs.append("une carte hors famille compte dans la rangée")
	p = [_c("serre", 0, 0), _c("imp", 1, 0), _c("imp", 2, 2)]
	if ok.call(p, 0): echecs.append("rangée avec un trou vue pleine")
	# petit plateau 2x2 : deux cartes suffisent
	p = [_c("serre", 0, 0), _c("imp", 1, 0)]
	if not ok.call(p, 0): echecs.append("rangée pleine sur un plateau 2x2")
	# Rang serré (colonne)
	p = [_c("col", 0, 0), _c("imp", 0, 1), _c("imp", 0, 2)]
	if not ok.call(p, 0): echecs.append("colonne pleine non vue")
	# Miroir : haut ↔ bas sur 3 rangées ; le milieu n'a pas de symétrique
	p = [_c("miroir", 1, 0), _c("miroir", 1, 2)]
	if not ok.call(p, 0): echecs.append("miroir non vu")
	p = [_c("miroir", 1, 0), _c("imp", 1, 2), _c("miroir", 0, 1)]
	if ok.call(p, 0): echecs.append("miroir accepté avec une autre carte (filtre : identique)")
	if ok.call(p, 2): echecs.append("une carte du milieu a trouvé un symétrique")
	# dans le duel : la règle ne compte que si la condition est remplie
	var d := DuelMelee.new(defs, [_c("serre", 0, 0), _c("imp", 1, 0)], [_c("rat", 0, 0)], [100, 100])
	if absf(float(d.camps[0]["cartes"][0]["effets"]["degats"]) - 15.0) > 0.01:
		echecs.append("bonus de rang serré non appliqué : %s" % str(d.camps[0]["cartes"][0]["effets"]))
	d = DuelMelee.new(defs, [_c("serre", 0, 0), _c("rat", 1, 0)], [_c("rat", 0, 0)], [100, 100])
	if absf(float(d.camps[0]["cartes"][0]["effets"]["degats"]) - 10.0) > 0.01:
		echecs.append("bonus de rang serré appliqué à tort")
	var t := Cartes.texte_regle(defs["serre"]["regles"][0], 1)
	if not "rangée est pleine" in t: echecs.append("texte : " + t)
	for e in echecs:
		print("ÉCHEC : ", e)
	print("test_formations : ", "RÉUSSI" if echecs.is_empty() else "ÉCHOUÉ")
	quit(0 if echecs.is_empty() else 1)
