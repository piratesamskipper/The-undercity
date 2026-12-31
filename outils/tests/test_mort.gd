# Test : déclencheur « quand elle meurt » (la voisine Vermine gagne +5).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_mort.gd
extends SceneTree
func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")): defs[d["id"]] = d
	defs["chair"] = {"id": "chair", "nom": "Chair", "faction": "HR", "types": ["troupe"], "familles": ["vermine"], "forme": "1", "rang": 1,
		"action": {"degats": 4}, "regles": [{"genre": "declencheur", "quand": "mort", "cible": "adjacentes", "filtre": "vermine", "effet": "principale", "valeur": 5, "duree": "combat"}]}
	var p0 := [{"id": "chair", "niveau": 1, "ancre": Vector2i(1, 0)}, {"id": "esclaves_manutentionnaires", "niveau": 1, "ancre": Vector2i(0, 0)}]
	var p1 := [{"id": "esclaves", "niveau": 1, "ancre": Vector2i(1, 0)}]
	var d := DuelMelee.new(defs, p0, p1, [100, 100])
	var avant: float = d.camps[0]["cartes"][1]["effets"]["degats"]
	d._blesser(0, 0, 999.0)
	var ok: bool = d.camps[0]["cartes"][0]["mort"] and d.camps[0]["cartes"][1]["effets"]["degats"] == avant + 5.0
	print("test_mort : ", "RÉUSSI" if ok else "ÉCHOUÉ")
	quit()
