# Règles du combat B (fiche système) : portée, cibles, bouclier par carte, soin contre poison,
# glissements et ordres de faction.
# Lancer depuis jeu/ : godot --headless --path . --script ../outils/tests/test_melee.gd
extends SceneTree

var echecs := 0


func _verifier(ok: bool, quoi: String) -> void:
	print(("  ok    " if ok else "  ÉCHEC ") + quoi)
	if not ok:
		echecs += 1


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	# joueur : surineur derrière l'esclave (rangée 0), frondeurs à l'arrière ; adversaire : bleusaille et pavois
	var moi := [{"id": "esclaves", "niveau": 1, "ancre": Vector2i(1, 0)}, {"id": "surineur", "niveau": 1, "ancre": Vector2i(0, 0)},
		{"id": "fronde", "niveau": 1, "ancre": Vector2i(0, 1)}]
	var lui := [{"id": "bleusaille", "niveau": 1, "ancre": Vector2i(0, 1)}, {"id": "pavois", "niveau": 1, "ancre": Vector2i(0, 0)}]
	var d := DuelMelee.new(defs, moi, lui, [100, 100], [[], []], ["malin", "malin"], 1)
	d.zones = [Vector2i(3, 3), Vector2i(3, 3)]
	d.reflexes = [false, false]
	print("— Portée")
	_verifier(d.camps[0]["cartes"][1]["portee"] == "melee" and d.camps[0]["cartes"][2]["portee"] == "distance"
		and d.camps[1]["cartes"][1]["portee"] == "soutien", "mêlée / distance / soutien")
	_verifier(d.peut_agir(0, 0) and not d.peut_agir(0, 1), "le surineur, derrière l'esclave, ne peut pas frapper")
	_verifier(d.peut_agir(0, 2), "les frondeurs (distance) agissent depuis l'arrière")
	print("— Cibles")
	_verifier(d._cible_frappe(0, 0) == 1, "l'esclave (rangée 0) vise la carte d'en face (pavois)")
	_verifier(d._cible_frappe(1, 0) == 2, "la bleusaille (rangée 1) vise les frondeurs, seuls sur sa rangée")
	print("— Glissement")
	_verifier(d.glisser(0, "colonne", 0, 1), "la colonne 0 glisse d'une case")
	_verifier(d.camps[0]["plateau"][1]["ancre"] == Vector2i(0, 1) and d.camps[0]["plateau"][2]["ancre"] == Vector2i(0, 2),
		"la case vide passe en tête : le surineur descend en (0,1), les frondeurs en (0,2)")
	_verifier(d.peut_agir(0, 1), "le surineur est maintenant en tête de sa rangée")
	_verifier(not d.glisser(0, "rangee", 0, 1), "un seul glissement par manche")
	d.glissements_restants[0] = 1
	var moi2 := [{"id": "esclaves", "niveau": 1, "ancre": Vector2i(0, 0)}]
	var d2 := DuelMelee.new(defs, moi2, lui.duplicate(true), [100, 100])
	d2.zones = [Vector2i(3, 3), Vector2i(3, 3)]
	_verifier(not d2.glissement_possible(0, "colonne", 0), "colonne refusée : l'esclave (2 cases) déborde")
	_verifier(d2.glisser(0, "rangee", 0, 1) and d2.camps[0]["plateau"][0]["ancre"] == Vector2i(1, 0), "rangée : l'esclave avance")
	print("— Carte K.O. : elle quitte le plateau")
	var moi3 := [{"id": "surineur", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "bleusaille", "niveau": 1, "ancre": Vector2i(1, 0)},
		{"id": "surineur", "niveau": 1, "ancre": Vector2i(2, 0)}]
	var d3 := DuelMelee.new(defs, moi3, lui.duplicate(true), [100, 100])
	d3.zones = [Vector2i(3, 3), Vector2i(3, 3)]
	d3.reflexes = [false, false]
	d3._blesser(0, 2, 999.0, false)
	_verifier(not d3.occupation(0).has(Vector2i(2, 0)), "sa case est libre")
	_verifier(d3.peut_agir(0, 1), "la carte derrière elle est maintenant en tête")
	_verifier(d3.glisser(0, "rangee", 0, 1) and d3.camps[0]["plateau"][1]["ancre"] == Vector2i(2, 0),
		"la rangée glisse dans la place laissée libre")
	print("— Bouclier par carte")
	d.camps[1]["cartes"][1]["bouclier_c"] = 10.0
	var pv: float = d.camps[1]["cartes"][1]["pv"]
	d._blesser(1, 1, 15.0, true, Vector2i(0, 0))
	_verifier(d.camps[1]["cartes"][1]["bouclier_c"] == 0.0 and d.camps[1]["cartes"][1]["pv"] == pv - 5.0,
		"10 de bouclier absorbent 15 dégâts → 5 PV perdus")
	print("— Soin contre poison")
	var c: Dictionary = d.camps[0]["cartes"][0]
	c["poison_c"] = 2.0
	c["pv"] = c["pv_max"] - 4.0
	d._soigner(0, 12.0)
	_verifier(c["poison_c"] == 0.0 and c["pv"] == c["pv_max"] - 2.0, "12 de soin : 2 poison retirés (10), +2 PV")
	print("— Ordres")
	d.preparer_manche()
	d.debut_resolution()
	_verifier(d.ordre_du_camp(0) == "fouet" and d.ordre_du_camp(1) == "cri", "Fouet pour les Hommes-rats, Ordre crié pour la Garde")
	var cible: int = d.placements[0].keys()[0]
	var avant: float = d.camps[0]["cartes"][cible]["pv"]
	_verifier(d.ordre(0, cible), "le fouet fait agir la carte")
	_verifier(d.camps[0]["cartes"][cible]["agi"] and d.camps[0]["cartes"][cible]["pv"] < avant, "elle a agi et perdu des PV")
	_verifier(d.ordres_restants[0] == 2 and not d.ordre(0, cible), "2 ordres restants ; pas deux fois la même carte")
	d.remettre_en_place()
	_verifier(moi[1]["ancre"] == Vector2i(0, 0), "après le combat, les cartes reprennent leur place")
	print("%s (%d échec%s)" % ["RÉUSSI" if echecs == 0 else "ÉCHOUÉ", echecs, "s" if echecs > 1 else ""])
	quit(1 if echecs > 0 else 0)
