# Test : cartes légendaires (motifs, invocation, une fois par incursion, hors recrutement).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_legendaires.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	var inc := Incursion.new(defs)
	inc.niveau = 4
	var ok := true
	var echecs := []
	# 1. carré de 4 Vermine d'une case : le Roi des rats
	inc.plateau = [_c("nuee", 1, 0), _c("matrone", 2, 0), _c("sifflet", 1, 1), _c("rongeur_biais", 2, 1), _c("surineur", 0, 0)]
	var m := inc.motifs_realises()
	if not (m.size() == 1 and m[0]["id"] == "roi_des_rats" and m[0]["ancre"] == Vector2i(1, 0)):
		echecs.append("carré de 4 Vermine : %s" % str(m))
	if inc.invoquer("roi_des_rats") != "roi_des_rats" or inc.plateau.size() != 2:
		echecs.append("invocation : %s" % str(inc.plateau))
	# 2. une seule fois par incursion
	inc.plateau = [_c("nuee", 0, 0), _c("matrone", 1, 0), _c("sifflet", 0, 1), _c("rongeur_biais", 1, 1)]
	if not inc.motifs_realises().is_empty():
		echecs.append("le Roi des rats revient une deuxième fois")
	# 3. deux Esclaves en masse (2 cases) l'un sur l'autre : le carré, sur une nouvelle incursion
	inc.legendaires.clear()
	inc.plateau = [_c("esclaves", 0, 0), _c("esclaves", 0, 1)]
	m = inc.motifs_realises()
	if m.size() != 1:
		echecs.append("deux Esclaves en masse : %s" % str(m))
	# 4. une carte qui dépasse du motif l'annule
	inc.plateau = [_c("esclaves", 1, 0), _c("nuee", 0, 0), _c("matrone", 0, 1), _c("sifflet", 1, 1)]
	if not inc.motifs_realises().is_empty():
		echecs.append("carte qui dépasse acceptée")
	# 5. T de l'Abomination : Vermine, Mutation (Festin, 2 cases en colonne), Vermine
	inc.plateau = [_c("nuee", 0, 0), _c("charogne", 1, 0), _c("matrone", 2, 0)]
	m = inc.motifs_realises()
	if not (m.size() == 1 and m[0]["id"] == "abomination"):
		echecs.append("T de l'Abomination : %s" % str(m))
	inc.invoquer("abomination")
	var cs := Cartes.cases(defs["abomination"], inc.plateau[0]["ancre"])
	if cs.size() != 4 or not Cartes.peut_placer([], defs, "abomination", Vector2i(0, 0), -1, Vector2i(4, 3)):
		echecs.append("forme T4")
	# 6. jamais proposée au recrutement ni chez l'adversaire
	for e in 20:
		inc.etage = 9
		inc.generer_options()
		for o in inc.options[0]["choix"]:
			if o.get("type", "") == "carte" and Cartes.legendaire(defs[o["id"]]):
				echecs.append("légendaire proposée au recrutement")
	# 7. case qui demande une carte précise : seule cette carte la remplit
	var duo := {"id": "duo", "nom": "Duo", "faction": "HR", "legendaire": true, "forme": "2h", "familles": ["vermine"],
		"motif": [[0, 0, "carte:sifflet"], [1, 0, "vermine"]]}
	defs["duo"] = duo
	inc.legendaires = ["roi_des_rats", "abomination"]
	inc.plateau = [_c("sifflet", 0, 2), _c("matrone", 1, 2)]
	m = inc.motifs_realises()
	if not (m.size() == 1 and m[0]["id"] == "duo"):
		echecs.append("carte précise : %s" % str(m))
	inc.plateau = [_c("nuee", 0, 2), _c("matrone", 1, 2)]
	if inc.motifs_realises().any(func(x): return x["id"] == "duo"):
		echecs.append("une autre Vermine prend la place d'une carte précise")
	defs.erase("duo")
	# 7. clan Nagorath : Gal't'hor (Lieutenant, Avant-garde, Piétaille) et Nagorath'ia (carré de quatre cartes précises)
	inc.legendaires.clear()
	inc.plateau = [_c("lieutenant_de_la_meute", 0, 0), _c("avant_garde_de_la_meute", 2, 0), _c("pietaille_de_la_meute", 1, 1)]
	m = inc.motifs_realises()
	if not m.any(func(x): return x["id"] == "gal_t_hor"):
		echecs.append("motif de Gal't'hor : %s" % str(m))
	inc.plateau = [_c("matrone_du_cercle", 0, 0), _c("garde_de_nagorath_ia", 1, 0), _c("totem_de_la_mere_des_rats", 0, 1), _c("jeunes_rats", 1, 1)]
	m = inc.motifs_realises()
	if not m.any(func(x): return x["id"] == "nagorath_ia"):
		echecs.append("motif de Nagorath'ia : %s" % str(m))
	# 8. clan Igiliron : Nettoyeuse (3 Équipements ou Matériels en ligne), Ilgon (coin), Igilira (carré)
	inc.plateau = [_c("lanceur_de_feu", 0, 0), _c("piege_mortel", 1, 0), _c("arbalete_rafistolee", 2, 0)]
	m = inc.motifs_realises()
	if not m.any(func(x): return x["id"] == "nettoyeuse_de_tunnel"):
		echecs.append("motif de la Nettoyeuse : %s" % str(m))
	inc.plateau = [_c("lanceur_de_feu", 0, 0), _c("reparateur", 1, 0), _c("arbalete_rafistolee", 2, 0)]
	if inc.motifs_realises().any(func(x): return x["id"] == "nettoyeuse_de_tunnel"):
		echecs.append("une Troupe prend la place d'un Équipement dans le motif de la Nettoyeuse")
	inc.plateau = [_c("innovateur_grandiose", 0, 0), _c("mecanicien_du_clan", 1, 0), _c("arbalete_rafistolee", 0, 1)]
	if not inc.motifs_realises().any(func(x): return x["id"] == "ilgon"):
		echecs.append("motif d'Ilgon")
	inc.plateau = [_c("chef_ingenieur", 0, 0), _c("reparateur", 1, 0), _c("assistant_mecanicien", 0, 1), _c("detritus", 1, 1)]
	if not inc.motifs_realises().any(func(x): return x["id"] == "igilira"):
		echecs.append("motif d'Igilira")
	# 9. Garde impériale : Légat (T, Centurion au centre), Mur d'airain (Pavois + Garde du corps), Lames de la Couronne
	var ig := Incursion.new(defs, "G")
	ig.plateau = [_c("legionnaire_imperial", 0, 0), _c("centurion", 1, 0), _c("cadets_imperiaux", 2, 0), _c("archers_de_la_tour", 1, 1)]
	if not ig.motifs_realises().any(func(x): return x["id"] == "legat_de_l_empereur"):
		echecs.append("motif du Légat : %s" % str(ig.motifs_realises()))
	ig.plateau = [_c("pavois", 0, 0), _c("legionnaire_imperial", 0, 1), _c("garde_du_corps", 1, 1)]
	if not ig.motifs_realises().any(func(x): return x["id"] == "mur_d_airain"):
		echecs.append("motif du Mur d'airain : %s" % str(ig.motifs_realises()))
	ig.plateau = [_c("lames_jumelles", 0, 0), _c("centurion", 1, 0), _c("lames_jumelles", 2, 0)]
	if not ig.motifs_realises().any(func(x): return x["id"] == "lames_de_la_couronne"):
		echecs.append("motif des Lames de la Couronne : %s" % str(ig.motifs_realises()))
	ok = echecs.is_empty()
	for e in echecs:
		print("ÉCHEC : ", e)
	print("test_legendaires : ", "RÉUSSI" if ok else "ÉCHOUÉ")
	quit(0 if ok else 1)


func _c(id: String, x: int, y: int) -> Dictionary:
	return {"id": id, "niveau": 1, "ancre": Vector2i(x, y)}
