# Test : robustesse des cartes (PV par case selon la carte) en combat B.
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_robustesse.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	var echecs := []
	var attendus := {"surineur": 9.0, "pavois": 60.0, "esclaves": 45.0, "fronde": 15.0, "roi_des_rats": 90.0}
	for id in attendus:
		if Cartes.pv(defs[id], 1) != attendus[id]:
			echecs.append("%s : %s PV au lieu de %s" % [id, Cartes.pv(defs[id], 1), attendus[id]])
	if Cartes.pv(defs["pavois"], 2) != 120.0:
		echecs.append("une fusion double les PV")
	# en combat : les PV des cartes suivent leur robustesse
	var p0 := [{"id": "pavois", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "surineur", "niveau": 2, "ancre": Vector2i(0, 1)}]
	var p1 := [{"id": "bleusaille", "niveau": 1, "ancre": Vector2i(0, 0)}]
	var d := DuelMelee.new(defs, p0, p1, 100)
	if d.camps[0]["cartes"][0]["pv_max"] != 60.0 or d.camps[0]["cartes"][1]["pv_max"] != 18.0:
		echecs.append("PV en combat : %s / %s" % [d.camps[0]["cartes"][0]["pv_max"], d.camps[0]["cartes"][1]["pv_max"]])
	for e in echecs:
		print("ÉCHEC : ", e)
	print("test_robustesse : ", "RÉUSSI" if echecs.is_empty() else "ÉCHOUÉ")
	quit(0 if echecs.is_empty() else 1)
