# Test : règles des cartes (cibles, filtres, passifs, déclencheurs).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_regles.gd
extends SceneTree


func _carte(id: String, types: Array, recharge: float, action: Dictionary, regles := [], forme := "1") -> Dictionary:
	return {"id": id, "nom": id, "faction": "HR", "types": types, "familles": ["vermine"], "forme": forme,
		"rang": 1, "recharge": recharge, "action": action, "regles": regles}


func _initialize():
	var ok := true
	var defs := {}
	# arme : +3 dégâts à la Troupe à gauche
	defs["epee"] = _carte("epee", ["equipement"], 0.0, {}, [
		{"genre": "passif", "effet": "degats", "valeur": 3, "cible": "gauche", "filtre": "troupe"}])
	defs["rat"] = _carte("rat", ["troupe"], 4.0, {"degats": 10})
	defs["tour"] = _carte("tour", ["materiel"], 4.0, {"degats": 10})
	# tambour : au début du combat, 5 bouclier à mon seigneur ; à chaque action d'une carte de sa ligne, +1 dégât à elle
	defs["cri"] = _carte("cri", ["tactique"], 2.0, {"degats": 2}, [
		{"genre": "declencheur", "quand": "debut", "effet": "bouclier", "valeur": 5, "cible": "mon_seigneur"},
		{"genre": "declencheur", "quand": "agit", "source": "ligne", "effet": "degats", "valeur": 1, "cible": "soi"}])
	# rage : sous 50 % de PV, 20 dégâts au seigneur adverse
	defs["rage"] = _carte("rage", ["sort"], 0.0, {}, [
		{"genre": "declencheur", "quand": "pv_moitie", "effet": "degats", "valeur": 20, "cible": "seigneur_adverse"}])

	# gauche + filtre : le rat à gauche de l'épée gagne +3, la tour à gauche d'une autre épée non
	var p := [{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "epee", "niveau": 1, "ancre": Vector2i(1, 0)},
		{"id": "tour", "niveau": 1, "ancre": Vector2i(0, 1)}, {"id": "epee", "niveau": 2, "ancre": Vector2i(1, 1)}]
	var d := DuelCartes.new(defs, p, [], 100)
	ok = ok and d.camps[0]["cartes"][0]["effets"]["degats"] == 13.0 and d.camps[0]["cartes"][2]["effets"]["degats"] == 10.0
	print("gauche + filtre : ", d.camps[0]["cartes"][0]["effets"]["degats"], " / ", d.camps[0]["cartes"][2]["effets"]["degats"])

	# zones : lignes et colonnes
	var z := [{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "rat", "niveau": 1, "ancre": Vector2i(2, 0)},
		{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 2)}]
	ok = ok and Cartes.zone_cartes(z, defs, 0, "ligne") == [1] and Cartes.zone_cartes(z, defs, 0, "colonne") == [2]
	ok = ok and Cartes.zone_cartes(z, defs, 0, "adjacentes").is_empty()

	# début du combat + élan de ligne
	var pc := [{"id": "cri", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "rat", "niveau": 1, "ancre": Vector2i(2, 0)}]
	var dc := DuelCartes.new(defs, pc, [], 100)
	ok = ok and dc.camps[0]["bouclier"] == 5.0
	dc.avancer(4.05)   # le cri agit à 2 s et 4 s (elle-même hors de sa ligne), le rat à 4 s → +1
	print("début : bouclier ", dc.camps[0]["bouclier"], " · cri ", dc.camps[0]["cartes"][0]["effets"]["degats"])
	ok = ok and dc.camps[0]["cartes"][0]["effets"]["degats"] == 3.0

	# sous 50 % de PV : 20 dégâts directs
	var dr := DuelCartes.new(defs, [{"id": "rage", "niveau": 1, "ancre": Vector2i(0, 0)}],
		[{"id": "rat", "niveau": 3, "ancre": Vector2i(0, 0)}], 100)
	dr.avancer(8.1)   # deux coups de 40 → 20 PV
	print("rage : PV adverses ", dr.camps[1]["pv"])
	ok = ok and dr.camps[1]["pv"] == 80.0

	# brûlure : 10 charges, absorbées par le bouclier, ×0,75 chaque seconde (10 + 7,5 + 5,6 = 23,1 en 3 s)
	defs["torche"] = _carte("torche", ["sort"], 30.0, {}, [
		{"genre": "declencheur", "quand": "debut", "effet": "brulure", "valeur": 10, "cible": "seigneur_adverse"}])
	var db := DuelCartes.new(defs, [{"id": "torche", "niveau": 1, "ancre": Vector2i(0, 0)}], [], 100)
	db.avancer(3.01)
	print("brûlure : PV ", snappedf(db.camps[1]["pv"], 0.1), " charges ", snappedf(db.camps[1]["brulure"], 0.01))
	ok = ok and absf(db.camps[1]["pv"] - 76.875) < 0.01
	# gel et ralentir : action sur la carte adverse la plus proche d'agir
	defs["givre"] = _carte("givre", ["sort"], 1.0, {"gel": 2.0})
	defs["glu"] = _carte("glu", ["sort"], 1.0, {"ralentir": 4.0})
	var dg := DuelCartes.new(defs, [{"id": "givre", "niveau": 1, "ancre": Vector2i(0, 0)}],
		[{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}], 100)
	dg.avancer(1.5)   # gel à 1 s : le rat est figé à 1 s de recharge
	print("gel : ", snappedf(dg.camps[1]["cartes"][0]["temps"], 0.01))
	ok = ok and absf(dg.camps[1]["cartes"][0]["temps"] - 1.0) < 0.06
	var dl := DuelCartes.new(defs, [{"id": "glu", "niveau": 1, "ancre": Vector2i(0, 0)}],
		[{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}], 100)
	dl.avancer(2.5)   # ralenti à partir de 1 s : 1 + 1,5 / 1,5 = 2 s de recharge
	print("ralentir : ", snappedf(dl.camps[1]["cartes"][0]["temps"], 0.01))
	ok = ok and absf(dl.camps[1]["cartes"][0]["temps"] - 2.0) < 0.06
	# cible de l'action : la plus rapide, puis toutes les cartes adverses
	defs["vif"] = _carte("vif", ["troupe"], 3.0, {"degats": 1})
	var givre_r: Dictionary = defs["givre"].duplicate(true)
	givre_r["id"] = "givre_r"
	givre_r["cible"] = "adverse_rapide"
	defs["givre_r"] = givre_r
	var givre_t: Dictionary = defs["givre"].duplicate(true)
	givre_t["id"] = "givre_t"
	givre_t["cible"] = "adverses"
	defs["givre_t"] = givre_t
	var deux := [{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}, {"id": "vif", "niveau": 1, "ancre": Vector2i(1, 0)}]
	var dr2 := DuelCartes.new(defs, [{"id": "givre_r", "niveau": 1, "ancre": Vector2i(0, 0)}], deux.duplicate(true), 100)
	dr2.avancer(1.5)
	print("gel rapide : ", dr2.camps[1]["cartes"][0]["gel"], " ", dr2.camps[1]["cartes"][1]["gel"])
	ok = ok and dr2.camps[1]["cartes"][0]["gel"] == 0.0 and dr2.camps[1]["cartes"][1]["gel"] > 0.0
	var dt := DuelCartes.new(defs, [{"id": "givre_t", "niveau": 1, "ancre": Vector2i(0, 0)}], deux.duplicate(true), 100)
	dt.avancer(1.5)
	print("gel tous : ", dt.camps[1]["cartes"][0]["gel"], " ", dt.camps[1]["cartes"][1]["gel"])
	ok = ok and dt.camps[1]["cartes"][0]["gel"] > 0.0 and dt.camps[1]["cartes"][1]["gel"] > 0.0
	print(Cartes.resume(givre_t, 1))
	# peste : le rat (10 dégâts, recharge 4) frappe à 5 ; ferveur : la carte adjacente frappe à 15
	defs["miasme"] = _carte("miasme", ["sort"], 1.0, {"peste": 5.0})
	var dp := DuelCartes.new(defs, [{"id": "miasme", "niveau": 1, "ancre": Vector2i(0, 0)}],
		[{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 0)}], 100)
	dp.avancer(4.05)
	print("peste : PV ", dp.camps[0]["pv"])
	ok = ok and dp.camps[0]["pv"] == 95.0
	defs["fanion"] = _carte("fanion", ["tactique"], 1.0, {"ferveur": 5.0})
	var df := DuelCartes.new(defs, [{"id": "fanion", "niveau": 1, "ancre": Vector2i(0, 0)},
		{"id": "rat", "niveau": 1, "ancre": Vector2i(1, 0)}], [{"id": "tour", "niveau": 1, "ancre": Vector2i(2, 2)}], 100)
	df.avancer(4.05)
	print("ferveur : PV adverses ", df.camps[1]["pv"])
	ok = ok and df.camps[1]["pv"] == 85.0
	ok = ok and Cartes.puissance(1.0, 0.5) == 1.0 and Cartes.puissance(5.0, 0.75) == 4.0
	# filtre « Vermine ou Ingénieurs » et une seule cible : la plus proche d'agir
	var inge := _carte("inge", ["troupe"], 3.0, {"degats": 1})
	inge["familles"] = ["ingenieurs"]
	defs["inge"] = inge
	var garde := _carte("garde", ["troupe"], 2.0, {"degats": 1})
	garde["familles"] = ["formation"]
	defs["garde"] = garde
	defs["contremaitre"] = _carte("contremaitre", ["troupe"], 1.0, {"degats": 1}, [{"genre": "declencheur", "quand": "agit",
		"source": "soi", "effet": "hate", "valeur": 1.0, "cible": "adjacentes", "filtre": "vermine,ingenieurs", "nombre": "un"}])
	var dh := DuelCartes.new(defs, [{"id": "contremaitre", "niveau": 1, "ancre": Vector2i(1, 1)},
		{"id": "rat", "niveau": 1, "ancre": Vector2i(0, 1)}, {"id": "inge", "niveau": 1, "ancre": Vector2i(2, 1)},
		{"id": "garde", "niveau": 1, "ancre": Vector2i(1, 0)}], [{"id": "tour", "niveau": 1, "ancre": Vector2i(0, 0)}], 100)
	dh.avancer(1.02)
	var tps := []
	for c in dh.camps[0]["cartes"]:
		tps.append(snappedf(c["temps"], 0.01))
	print("une seule cible : ", tps)
	ok = ok and tps[1] < 1.1 and tps[2] > 1.9 and tps[3] < 1.1
	ok = ok and Cartes.nom_filtre("vermine,ingenieurs") == "Vermine ou Ingénieurs"
	print(Cartes.texte_regle(defs["contremaitre"]["regles"][0], 1))
	print(Cartes.mot_regle(defs["contremaitre"]["regles"][0], defs["contremaitre"], 1))
	print(Cartes.resume(defs["miasme"], 1))
	print(Cartes.resume(defs["fanion"], 2))
	ok = ok and Cartes.multiplicateur_effet("gel", 3) == 2.0 and Cartes.multiplicateur_effet("degats", 3) == 4.0

	# textes
	print(Cartes.resume(defs["cri"], 1))
	print(Cartes.texte_regle(defs["epee"]["regles"][0], 2))
	print("règles : ", "OK" if ok else "ÉCHEC")
	quit()
