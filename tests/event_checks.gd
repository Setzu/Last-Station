extends SceneTree
# Simule les itinéraires et toutes les offres, sans lancer de combat ni écrire de partie.
const Network = preload("res://game/rail_network.gd")
const Rules = preload("res://game/event_rules.gd")
const B = preload("res://core/balance.gd")
const RUNS := 500
const CLIMATES := ["rain", "snowstorm", "sandstorm", "thunderstorm"]

func _initialize():
	call_deferred("run")


func run():
	for weather in CLIMATES:
		for event in B.EVENTS:
			var dangerous: bool = event in ["ambush","breakdown"] or (event=="static" and weather in ["sandstorm","thunderstorm"])
			var pair := [event,weather]
			assert(not Rules.eligible(9,pair))
			assert(Rules.eligible(10,pair)==not dangerous)
			assert(Rules.eligible(19,pair)==not dangerous)
			assert(Rules.eligible(20,pair))
			assert(Rules.eligible(19,["future",weather,event])==not dangerous)
			assert(Rules.eligible(20,["future",weather,event]))
			assert(Rules.select(20,[weather,event,0],0.5,weather,false)==[weather,event])
			assert(not Rules.boss_event_allowed(true, "ambush"))
			assert(not Rules.boss_event_allowed(true, "peace"))
			assert(Rules.boss_event_allowed(false, "ambush"))
			assert(Rules.boss_event_allowed(false, "peace"))

	for event in B.EVENTS:
		if event not in ["ambush", "peace"]:
			assert(Rules.boss_event_allowed(true, event))

	for trip in [4, 10, 20, 40]:
		assert(Rules.select(trip, ["", "ambush", 0], 0.5, "rain", true) == ["", ""])
		assert(Rules.select(trip, ["rain", "ambush", 0], 0.5, "rain", true) == ["rain", ""])
		assert(Rules.select(trip, ["", "ambush", 0], 0.5, "rain", false) == ["", "ambush"])

	for level in 3:
		simulate(B.CAMPAIGN,level,[])
	var all_ids := []
	for h in SurvivalHandicap.create_catalog():
		all_ids.append(h.id)
	simulate(B.SURVIVAL,1,[])
	simulate(B.SURVIVAL,1,["hostile_climate"])
	simulate(B.SURVIVAL,1,all_ids)
	print("EVENT CHECKS PASSED")
	quit()


func simulate(mode: String, level: int, handicaps: Array) -> void:
	var config := SurvivalConfig.new()
	config.configure_for_new_run(mode==B.SURVIVAL,handicaps)
	var offers := [0,0,0,0]
	var singles := [0,0,0,0]
	var doubles := [0,0,0,0]
	var pairs := {}
	var first_four := 0
	var at_twenty := 0
	var trips := 0
	for i in RUNS:
		var net := Network.new()
		net.setup(524287+i*37,mode,level,config.weather_odds_mult())
		var rng := RandomNumberGenerator.new()
		rng.seed=1234+i
		while not net.here().final and net.path.size()<=48:
			var n := net.path.size()
			var band := 0 if n<4 else (1 if n<10 else (2 if n<20 else 3))
			var options := net.choices()
			assert(not options.is_empty())
			for leg in options:
				if leg.boss:
					assert(leg.event not in ["ambush", "peace"])
				offers[band]+=1
				var count := int(leg.weather!="")+int(leg.event!="")
				if n<=3 or leg.final: assert(count==0)
				if n<10: assert(count<=1)
				if count==1: singles[band]+=1
				if count==2:
					doubles[band]+=1
					if n<20:
						assert(leg.event not in ["ambush","breakdown"])
						assert(leg.event!="static" or leg.weather not in ["sandstorm","thunderstorm"])
					else:
						pairs[leg.weather+"/"+leg.event]=true
						if n==20: at_twenty+=1
				if n==4 and count>0: first_four+=1
			if i<4 and n in [4,9,10,19,20,21]:
				var copy := Network.new()
				var encoded := JSON.stringify(net.snapshot())
				var snapshot: Dictionary = JSON.parse_string(encoded)
				assert(Network.valid(snapshot))
				copy.restore(snapshot)
				assert(JSON.stringify(copy.snapshot())==encoded)
				assert(JSON.stringify(copy.choices())==JSON.stringify(options))
			var id: int = net.here().links[rng.randi_range(0,options.size()-1)]
			var chosen := net.leg_for_id(id)
			assert(net.visit(id))
			for field in ["weather","event","duration","output"]:
				assert(net.here()[field]==chosen[field])
			trips+=1
	assert(first_four>0 and at_twenty>0)
	assert(doubles[2]>0 and pairs.size()==32)
	print(mode," level=",level," handicaps=",handicaps.size()," runs=",RUNS," trips=",trips," offers=",offers," singles=",singles," doubles=",doubles," pairs=",pairs.size()," at20=",at_twenty)
