extends SceneTree
# Teste la règle Évènement/boss : Embuscade et Trajet paisible interdits sur
# tous les boss (Campagne et Survie), quel que soit le trajet ou la difficulté.
const Network = preload("res://game/rail_network.gd")
const Rules = preload("res://game/event_rules.gd")
const B = preload("res://core/balance.gd")


func _initialize():
	call_deferred("run")


func run():
	test_boss_event_allowed()
	test_draw_boss()
	test_select_boss()
	test_reassignment_no_forbidden()
	test_legacy_saves()
	test_campaign_simulation()
	test_determinism()
	print("ALL BOSS AMBUSH TESTS PASSED")
	quit()


## Règle centralisée : Embuscade et Trajet paisible interdits sur tous les
## boss (Campagne et Survie, tous trajets) ; autorisés hors boss ; les autres
## évènements inchangés sur les boss.
func test_boss_event_allowed():
	assert(not Rules.boss_event_allowed(true, "ambush"))
	assert(not Rules.boss_event_allowed(true, "peace"))
	assert(Rules.boss_event_allowed(false, "ambush"))
	assert(Rules.boss_event_allowed(false, "peace"))
	for event in ["salvage", "tunnel", "breakdown", "rich", "merchant", "static"]:
		assert(Rules.boss_event_allowed(true, event))
	assert(Rules.boss_event_allowed(true, ""))
	print("boss_event_allowed OK")


## draw() : tirage aléatoire restauré ; sur un boss, l'évènement tiré
## (Embuscade ou Trajet paisible) est simplement effacé.
func test_draw_boss():
	var ticket := Rules.draw(_rng(1), 30, 0.5, "rain", false, 2)
	assert(ticket.size() == 3)
	for i in 50:
		var t := Rules.draw(_rng(1 + i), 30, 0.5, "rain", true, 2)
		assert(t[1] not in ["ambush", "peace"], "draw boss interdit : %s" % t[1])
	print("draw boss OK")


## select() avec tickets explicites : les évènements interdits sont retirés,
## la météo conservée ; les autres évènements inchangés sur les boss.
func test_select_boss():
	for trip in [5, 20, 40]:
		assert(Rules.select(trip, ["rain", "ambush", 1], 0.5, "rain", true) == ["rain", ""])
	for trip in [5, 20, 40]:
		assert(Rules.select(trip, ["rain", "peace", 1], 0.5, "rain", true) == ["rain", ""])
	assert(Rules.select(20, ["rain", "ambush", 1], 0.5, "rain", false) == ["rain", "ambush"])
	assert(Rules.select(20, ["rain", "peace", 1], 0.5, "rain", false) == ["rain", "peace"])
	assert(Rules.select(20, ["rain", "tunnel", 1], 0.5, "rain", true) == ["rain", "tunnel"])
	assert(Rules.select(20, ["rain", "merchant", 1], 0.5, "rain", true) == ["rain", "merchant"])
	assert(Rules.select(5, ["rain", "salvage", 1], 0.5, "rain", true) == ["rain", "salvage"])
	assert(Rules.select(3, ["rain", "ambush", 1], 0.5, "rain", true) == ["", ""])
	print("select boss OK")


## Mécanisme de réaffectation : les évènements interdits ne doivent jamais
## être réintroduits sur un boss.
func test_reassignment_no_forbidden():
	for trip in [5, 15, 20, 25]:
		var result := Rules.select(trip, ["", "", int(0.6 * Rules.ROLL_SCALE)], 0.5, "rain", true)
		assert(result[0] == "", "réaffectation météo inattendue : %s" % str(result))
		assert(result[1] not in ["ambush", "peace"], "réaffectation interdit %s" % result[1])
	var free := Rules.select(25, ["", "", int(0.6 * Rules.ROLL_SCALE)], 0.5, "rain", false)
	assert(free[1] != "", "hors boss la réaffectation doit produire un évènement")
	print("réaffectation OK")


## Compatibilité des anciennes sauvegardes (sans event_ticket) :
## l'Embuscade et le Trajet paisible sont retirés des boss, la météo est
## conservée ; les autres évènements restent.
func test_legacy_saves():
	var boss_node := {
		"country": 0, "kind": 0, "risk": 1, "sale": 1.0, "threat": 1.0,
		"boss": true, "final": false, "links": [], "edges": [],
		"depth": 5, "boss_index": 0,
		"weather": "rain", "event": "ambush",
	}
	var net := Network.new()
	net.setup(5000, B.SURVIVAL, 1)
	net._apply_events(boss_node, 5)
	assert(boss_node.event != "ambush", "ancienne sauvegarde : boss avec Embuscade")
	assert(boss_node.weather == "rain", "ancienne sauvegarde : météo conservée")

	var peace_node := boss_node.duplicate(true)
	peace_node.event = "peace"
	net._apply_events(peace_node, 5)
	assert(peace_node.event != "peace", "ancienne sauvegarde : boss avec Trajet paisible")
	assert(peace_node.weather == "rain", "ancienne sauvegarde : météo conservée (peace)")

	var no_depth := boss_node.duplicate(true)
	no_depth.erase("depth")
	net._apply_events(no_depth, 5)
	assert(no_depth.event != "ambush", "ancienne sauvegarde sans depth : Embuscade conservée")
	assert(no_depth.weather == "rain", "ancienne sauvegarde sans depth : météo conservée")

	var free_node := boss_node.duplicate(true)
	free_node.boss = false
	net._apply_events(free_node, 5)
	assert(free_node.event == "ambush", "hors boss : Embuscade conservée")
	assert(free_node.weather == "rain", "hors boss : météo conservée")
	print("anciennes sauvegardes OK")


## Simulation complète en Campagne : aucun boss avec Embuscade ni Trajet paisible.
func test_campaign_simulation():
	for level in 3:
		var net := Network.new()
		net.setup(1000 + level, B.CAMPAIGN, level)
		for i in 50:
			while not net.here().final and net.path.size() <= 48:
				var options := net.choices()
				assert(not options.is_empty())
				for leg in options:
					if leg.boss:
						assert(leg.event not in ["ambush", "peace"], "boss interdit : %s" % leg.event)
				var id: int = net.here().links[0]
				assert(net.visit(id))
	print("Campagne : aucun boss avec Embuscade ou Trajet paisible")


## Déterminisme : la séquence RNG est conservée, le snapshot/restore est identique.
func test_determinism():
	var net := Network.new()
	net.setup(6000, B.SURVIVAL, 1)
	var original := JSON.stringify(net.snapshot())
	var restored := Network.new()
	restored.restore(JSON.parse_string(original) as Dictionary)
	assert(JSON.stringify(restored.snapshot()) == original)
	print("déterminisme OK")


func _rng(seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r
