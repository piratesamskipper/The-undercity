# Test du prototype « file d'initiative » (DuelInitiative) :
#  1. le placement compte-t-il ? même duel joué avec deux façons de placer, en échangeant les côtés ;
#  2. équilibre d'une incursion complète avec ce moteur, à comparer au moteur en secondes.
# Lancer depuis jeu/ : godot --headless --path . --script ../outils/tests/test_initiative.gd
extends SceneTree


func _initialize():
	var defs := {}
	for d in JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes.json")) + JSON.parse_string(FileAccess.get_file_as_string("res://donnees/cartes_retirees.json")):
		defs[d["id"]] = d
	print("— 1. Le placement compte-t-il ? (même duel, côtés échangés)")
	for paire in [["hasard", "hasard"], ["malin", "hasard"], ["malin", "pire"]]:
		_comparer(defs, paire[0], paire[1])
	for paire in [["hasard", "hasard"], ["malin", "hasard"], ["malin", "pire"]]:
		_comparer(defs, paire[0], paire[1], true)
	if OS.get_cmdline_user_args().has("court"):
		quit()
		return
	print("— 2. Incursions complètes (placement « malin » des deux côtés)")
	for m in ["temps", "initiative", "melee"]:
		Incursion.moteur = m
		_incursions(defs, m)
	quit()


## Duels miroirs : plateau Hommes-rats contre plateau de la Garde, de l'étage 1 à 9.
func _comparer(defs: Dictionary, a: String, b: String, melee := false) -> void:
	var gains := 0.0
	var n := 0
	var manches := 0
	var serre := 0
	for essai in 600:
		var etage := 1 + essai % 9
		var hr := Incursion.new(defs, "G")
		var g := Incursion.new(defs, "HR")
		hr.etage = etage
		g.etage = etage
		var p_hr := hr.generer_adversaire(false)
		var p_g := g.generer_adversaire(false)
		var pv := Incursion.pv_niveau(hr.niveau_adverse())
		var issues := []
		var gagnants := []
		for sens in 2:
			var strat := [a, b] if sens == 0 else [b, a]
			var d: DuelInitiative
			if melee:
				d = DuelMelee.new(defs, p_hr.duplicate(true), p_g.duplicate(true), pv, [[], []], strat, essai)
			else:
				d = DuelInitiative.new(defs, p_hr.duplicate(true), p_g.duplicate(true), pv, [[], []], strat, essai)
			d.resoudre()
			manches += d.manche
			# victoire de la stratégie a
			var camp_a := 0 if sens == 0 else 1
			gagnants.append(d.vainqueur)
			issues.append(1.0 if d.vainqueur == camp_a else (0.5 if d.vainqueur == 2 else 0.0))
		gains += issues[0] + issues[1]
		n += 2
		if gagnants[0] != gagnants[1]:
			serre += 1
	print("  %s%-6s contre %-6s : %d %% de victoires · %.1f manches · placement décisif dans %d %% des duels" % [
		"B · " if melee else "A · ", a, b, roundi(gains * 100.0 / n), float(manches) / n, roundi(serre * 100.0 / 600.0)])


func _incursions(defs: Dictionary, m: String) -> void:
	var combats := 0
	var victoires := 0
	var duree := 0.0
	var par_etage := {}
	var franchis := {}
	var pertes := []
	var issues := {}
	for k in 200:
		var inc := Incursion.new(defs)
		var garde := 0
		while inc.phase != "fin" and garde < 100:
			garde += 1
			match inc.phase:
				"evenement":
					inc.choisir_option(0)
				"monstres":
					inc.choisir_monstre(1)
				"preparation_pve", "preparation_jcj":
					var pve: bool = inc.phase == "preparation_pve"
					var d := inc.nouveau_duel(pve)
					d.resoudre()
					var t: float = (d as DuelInitiative).manche if d is DuelInitiative else d.temps
					if d is DuelMelee and d.vainqueur != 0:
						pertes.append((d as DuelMelee).perte_effectifs)
					duree += t
					var pe: Array = par_etage.get(inc.etage, [0, 0])
					pe[0] += 1
					pe[1] += 1 if d.vainqueur == 0 else 0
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
	var ligne := ""
	for e in range(1, 10):
		if par_etage.has(e):
			ligne += " %d:%d%%" % [e, par_etage[e][1] * 100 / par_etage[e][0]]
	print("  moteur %-10s : %d %% gagnés · durée moyenne %.1f %s · par étage%s" % [m, victoires * 100 / combats,
		duree / combats, "s" if m == "temps" else "manches", ligne])
	print("    étages franchis : ", franchis, " · issues : ", issues)
	if not pertes.is_empty():
		var tot := 0
		for x in pertes:
			tot += x
		pertes.sort()
		print("    effectifs perdus par défaite : moyenne %.1f, médiane %d, max %d" % [float(tot) / pertes.size(),
			pertes[pertes.size() / 2], pertes[-1]])
