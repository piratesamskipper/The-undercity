# Test : fusion des doublons (recrutement et dépôt d'une carte sur son double).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_fusion.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	var inc := Incursion.new(defs)
	var ok := true
	# plateau : 2x2 au niveau 1, case fermée refusée, 4x3 au niveau 4
	ok = ok and inc.zone_plateau() == Vector2i(2, 2)
	ok = ok and not Cartes.peut_placer(inc.plateau, defs, "soldat_d_egenon", Vector2i(2, 0), -1, inc.zone_plateau())
	inc.niveau = 4
	ok = ok and inc.zone_plateau() == Vector2i(4, 3)
	var n := inc.plateau.size()
	# recruter un doublon de niveau 1 : pas de nouvelle carte, la carte passe niveau 2
	inc.recruter("soldat_d_egenon", 1)
	ok = ok and inc.plateau.size() == n and _niveau(inc, "soldat_d_egenon") == 2
	# un deuxième exemplaire de niveau 1 se pose à côté (niveaux différents)
	inc.recruter("soldat_d_egenon", 1)
	ok = ok and inc.plateau.size() + inc.reserve.size() == n + 1
	# le poser sur une carte de niveau 2 ne fusionne pas
	var i1 := -1
	var i2 := -1
	for i in inc.plateau.size():
		if inc.plateau[i]["id"] == "soldat_d_egenon":
			if inc.plateau[i]["niveau"] == 1: i1 = i
			else: i2 = i
	ok = ok and not inc.deplacer_carte("plateau", i1, "plateau", inc.plateau[i2]["ancre"])
	# on le monte au niveau 2 par recrutement, puis on le dépose sur l'autre : niveau 3
	inc.recruter("soldat_d_egenon", 1)
	i1 = -1
	for i in inc.plateau.size():
		if inc.plateau[i]["id"] == "soldat_d_egenon" and i1 == -1:
			i1 = i
	var autre := -1
	for i in inc.plateau.size():
		if inc.plateau[i]["id"] == "soldat_d_egenon" and i != i1:
			autre = i
	ok = ok and inc.deplacer_carte("plateau", i1, "plateau", inc.plateau[autre]["ancre"])
	ok = ok and _niveau(inc, "soldat_d_egenon") == 3 and inc.plateau.size() == n
	# niveau 3 : plus de fusion, l'option propose une nouvelle carte
	ok = ok and inc.exemplaire("soldat_d_egenon", 3).is_empty()
	print("fusion : ", "OK" if ok else "ÉCHEC", " — annonce : ", inc.annonce)
	quit()


func _niveau(inc: Incursion, id: String) -> int:
	var m := 0
	for c in inc.plateau:
		if c["id"] == id:
			m = maxi(m, int(c["niveau"]))
	return m
