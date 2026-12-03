# Test : familles et effets déclenchés (meute, élan, charge, croissance).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_familles.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")):
		defs[d["id"]] = d
	var ok := true
	# meute : Esclaves (10 dégâts, +2 par autre Vermine) avec Engraisseur et Frondeurs → 14
	var p := [{"id": "esclaves", "niveau": 1, "ancre": Vector2i(0, 0)},
		{"id": "engraisseur", "niveau": 1, "ancre": Vector2i(2, 0)},
		{"id": "fronde", "niveau": 1, "ancre": Vector2i(0, 1)},
		{"id": "detritus", "niveau": 1, "ancre": Vector2i(1, 1)}]
	var duel := DuelCartes.new(defs, p, [], 100)
	var deg: float = duel.camps[0]["cartes"][0]["effets"]["degats"]
	print("meute : ", deg)
	ok = ok and deg == 14.0
	# élan : les Tireurs d'élite (Entraînement, +2) gagnent à chaque action de la Bleusaille (3 s)
	var pe := [{"id": "tireurs_elite", "niveau": 1, "ancre": Vector2i(0, 0)},
		{"id": "bleusaille", "niveau": 1, "ancre": Vector2i(2, 2)}]
	var de := DuelCartes.new(defs, pe, [], 100)
	de.avancer(3.1)
	var s: float = de.camps[0]["cartes"][0]["effets"]["degats"]
	print("élan : ", s)
	ok = ok and s == 10.0
	# charge : le Sifflet avance les autres Vermine de 1 s
	var p2 := [{"id": "sifflet", "niveau": 1, "ancre": Vector2i(0, 0)},
		{"id": "rat_mute", "niveau": 1, "ancre": Vector2i(1, 1)}]
	var d2 := DuelCartes.new(defs, p2, [], 100)
	d2.avancer(5.2)
	var t: float = d2.camps[0]["cartes"][1]["temps"]
	print("charge : ", snappedf(t, 0.01))
	ok = ok and absf(t - 6.2) < 0.06
	# croissance : le Rat muté (Mutation) gagne +3 quand on recrute une Mutation (Fiole de mutagène)
	var inc := Incursion.new(defs)
	inc.plateau.clear()
	inc.plateau.append({"id": "rat_mute", "niveau": 1, "ancre": Vector2i(0, 0)})
	inc.recruter("mutagene", 1)
	inc.recruter("fronde", 1)   # Vermine : pas de croissance pour le Rat muté (famille principale Mutation)
	print("croissance : ", Cartes.bonus(inc.plateau[0]))
	ok = ok and Cartes.bonus(inc.plateau[0]).get("principale", 0) == 3.0
	ok = ok and Cartes.valeurs(defs["rat_mute"], inc.plateau[0])["degats"] == 35.0
	print("familles : ", "OK" if ok else "ÉCHEC")
	quit()
