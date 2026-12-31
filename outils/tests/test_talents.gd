# Test : talents du seigneur et montées de niveau.
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_talents.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	var ok := true
	var p := [{"id": "surineur", "niveau": 1, "ancre": Vector2i(0, 0)}]
	var talents := [{"degats_plus": 2}, {"pv_plus": 20}, {"bouclier_depart": 15}, {"valeurs_pct": 0.5, "famille": "assassin"}, {"frenesie": 1}]
	var duel := DuelCartes.new(defs, p, [], 100, [talents, []])
	var c: Dictionary = duel.camps[0]["cartes"][0]
	# surineur : 10 dégâts, +2 puis +50 % (famille assassin) = 18
	ok = ok and c["effets"]["degats"] == 18.0 and duel.camps[0]["pv_max"] == 120.0 and duel.camps[0]["bouclier"] == 15.0
	duel.avancer(DuelInitiative.MANCHE + 0.1)
	ok = ok and c["effets"]["degats"] == 19.0     # frénésie après la première action
	# montées de niveau : 8 XP au niveau 1 (seuil 6) → niveau 2, un choix en attente
	var inc := Incursion.new(defs)
	inc.gagner_xp(8)
	ok = ok and inc.niveau == 2 and inc.xp == 2 and inc.niveaux_a_choisir == 1
	inc.phase_apres = "preparation_jcj"
	inc.phase = "niveau"
	inc.generer_choix_niveau()
	ok = ok and inc.choix_niveau.size() == 3 and inc.choix_niveau[0]["type"] == "talent"
	inc.choisir_niveau(0)
	ok = ok and inc.talents.size() == 1 and inc.phase == "preparation_jcj"
	print("talents : ", "OK" if ok else "ÉCHEC")
	quit()
