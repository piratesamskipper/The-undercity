# Test : pièces de récupération (gain, dépense pour l'action, mémoire d'incursion, échelle par pièce),
# riposte des pièges (« quand elle est frappée ») et « quand une carte meurt » (n'importe laquelle).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_pieces.gd
extends SceneTree


func _c(id: String, x: int, y: int) -> Dictionary:
	return {"id": id, "niveau": 1, "ancre": Vector2i(x, y)}


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")):
		defs[d["id"]] = d
	var base := {"faction": "HR", "familles": ["ingenieurs"], "forme": "1", "rang": 1}
	defs["ferrailleur"] = base.merged({"id": "ferrailleur", "nom": "F", "types": ["troupe"], "action": {"degats": 5}, "portee": "melee",
		"regles": [{"genre": "declencheur", "quand": "agit", "source": "soi", "effet": "pieces", "valeur": 1, "cible": "soi"},
			{"genre": "declencheur", "quand": "mort", "source": "tout", "effet": "pieces", "valeur": 1, "cible": "soi"}]})
	defs["arbalete"] = base.merged({"id": "arbalete", "nom": "A", "types": ["equipement"], "action": {"degats": 10}, "portee": "distance",
		"regles": [{"genre": "declencheur", "quand": "agit", "source": "soi", "cout": 1, "duree": "action", "memoire": 1,
			"effet": "principale", "valeur": 8, "cible": "soi"}]})
	defs["innovateur"] = base.merged({"id": "innovateur", "nom": "I", "types": ["troupe"], "action": {"bouclier": 4}, "portee": "soutien",
		"regles": [{"genre": "passif", "par": "pieces", "effet": "principale", "valeur": 1, "cible": "toutes", "filtre": "equipement"}]})
	defs["piege"] = base.merged({"id": "piege", "nom": "P", "types": ["materiel"], "action": {}, "passive": true, "robustesse": "rempart",
		"regles": [{"genre": "declencheur", "quand": "frappee", "effet": "riposte", "valeur": 6, "cible": "attaquant"}]})
	var echecs := []
	# 1. gain, puis dépense pour l'action avec mémoire
	var p0 := [_c("ferrailleur", 0, 0), _c("arbalete", 1, 0)]
	var d := DuelMelee.new(defs, p0, [_c("pavois", 0, 0)], [100, 100])
	d._appliquer_regle(0, 0, defs["ferrailleur"]["regles"][0])
	if d.camps[0]["pieces"] != 1.0:
		echecs.append("gain : %s pièces" % d.camps[0]["pieces"])
	var b: Dictionary = d._bonus_action(0, 1)
	if b.get("principale", 0.0) != 8.0 or d.camps[0]["pieces"] != 0.0:
		echecs.append("dépense pour l'action : %s, reste %s" % [b, d.camps[0]["pieces"]])
	if Cartes.bonus(p0[1]).get("principale", 0.0) != 1.0 or d.camps[0]["cartes"][1]["effets"]["degats"] != 11.0:
		echecs.append("mémoire d'incursion : %s / %s" % [Cartes.bonus(p0[1]), d.camps[0]["cartes"][1]["effets"]])
	if not d._bonus_action(0, 1).is_empty():
		echecs.append("dépense sans pièce")
	# 2. échelle par pièce en réserve
	var d2 := DuelMelee.new(defs, [_c("innovateur", 0, 0), _c("arbalete", 1, 0)], [_c("pavois", 0, 0)], [100, 100])
	d2.camps[0]["pieces"] = 3.0
	var b2: Dictionary = d2._bonus_action(0, 1)   # paie 1 pièce (il en reste 2), puis +1 par pièce restante
	if b2.get("principale", 0.0) != 8.0 + 2.0:
		echecs.append("échelle par pièce : %s" % b2)
	# 3. riposte d'un piège frappé
	var d3 := DuelMelee.new(defs, [_c("piege", 0, 0)], [_c("pavois", 0, 0)], [100, 100])
	var pv_avant: float = d3.camps[1]["cartes"][0]["pv"]
	d3._frappee(0, 0, Vector2i(1, 0))
	if d3.camps[1]["cartes"][0]["pv"] != pv_avant - 6.0:
		echecs.append("riposte : %s -> %s" % [pv_avant, d3.camps[1]["cartes"][0]["pv"]])
	# 4. une carte adverse meurt : le ferrailleur ramasse une pièce
	var d4 := DuelMelee.new(defs, [_c("ferrailleur", 0, 0)], [_c("pavois", 0, 0), _c("bleusaille", 1, 0)], [100, 100])
	d4._blesser(1, 1, 999.0)
	if d4.camps[0]["pieces"] != 1.0:
		echecs.append("carte morte : %s pièces" % d4.camps[0]["pieces"])
	for e in echecs:
		print("ÉCHEC : ", e)
	print("test_pieces : ", "RÉUSSI" if echecs.is_empty() else "ÉCHOUÉ")
	quit(0 if echecs.is_empty() else 1)
