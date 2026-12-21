# Test : 300 incursions jouées automatiquement (premier choix, on continue toujours).
# Lancer depuis la racine : godot --headless --path jeu --script ../outils/tests/test_incursion.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")):
		defs[d["id"]] = d
	var franchis := {}
	var issues := {}
	var butin := 0
	var duree := 0.0
	var combats := 0
	var victoires := 0
	var niveaux := 0
	var par_etage := {}   # étage -> [durée totale, combats, victoires]
	for n in 300:
		var inc := Incursion.new(defs)
		var garde := 0
		while inc.phase != "fin" and garde < 100:
			garde += 1
			match inc.phase:
				"evenement":   # recrutement : la fusion si elle est proposée, sinon la première recrue
					var choix: Array = inc.options[0].get("choix", [])
					var j := 0
					for q in choix.size():
						if choix[q].get("fusion", false):
							j = q
					inc.choisir_option(0, j)
				"monstres":
					inc.choisir_monstre(1)
				"preparation_pve", "preparation_jcj":
					var pve: bool = inc.phase == "preparation_pve"
					var d := inc.nouveau_duel(pve)
					d.resoudre()
					duree += d.temps
					var pe: Array = par_etage.get(inc.etage, [0.0, 0, 0])
					pe[0] += d.temps
					pe[1] += 1
					pe[2] += 1 if d.vainqueur == 0 else 0
					par_etage[inc.etage] = pe
					combats += 1
					victoires += 1 if d.vainqueur == 0 else 0
					inc.fin_combat(d, pve)
				"palier":
					inc.continuer()
				"niveau":
					inc.choisir_niveau(0)
		franchis[inc.etages_franchis()] = franchis.get(inc.etages_franchis(), 0) + 1
		issues[inc.issue] = issues.get(inc.issue, 0) + 1
		butin += inc.butin_final()
		niveaux += inc.niveau
	for e in range(1, 10):
		if par_etage.has(e):
			var pe: Array = par_etage[e]
			print("étage %d : %.1f s, %d %% gagnés (%d combats)" % [e, pe[0] / pe[1], pe[2] * 100 / pe[1], pe[1]])
	print("niveau moyen du seigneur : %.1f" % (niveaux / 300.0))
	print("étages franchis : ", franchis)
	print("issues : ", issues, " · butin moyen ", butin / 300.0)
	print("combats gagnés : %d %% · durée moyenne d'un combat %.1f s" % [victoires * 100 / combats, duree / combats])
	quit()
