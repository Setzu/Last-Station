extends SceneTree
# Tournage uniquement. APPDATA isolé et mode Movie Maker obligatoires.
var g
var shot
var frame = 0
var lane
var station
var shots = {
	"opening":[22,6,0,"","ambush"],
	"first":[2,2,0,"",""],
	"produce":[7,3,2,"","rich"],
	"sell":[9,3,2,"",""],
	"buy":[9,3,2,"",""],
	"upgrade":[9,4,2,"",""],
	"depart":[13,5,1,"",""],
	"snow":[14,5,1,"snowstorm",""],
	"merchant":[17,5,4,"","merchant"],
	"jungle":[19,6,3,"thunderstorm",""],
	"tunnel":[24,6,6,"","tunnel"],
	"emp":[26,7,6,"","ambush"],
	"volcano":[30,7,5,"",""],
	"boss":[25,7,3,"",""],
	"final":[40,8,6,"",""],
	"night":[29,7,1,"",""],
	"end":[1,2,0,"",""]
}

func _initialize():
	if not OS.get_user_data_dir().replace("\\","/").contains("/marketing/trailer/work/") or not OS.has_feature("movie"):
		printerr("CAPTURE GUARD ",OS.get_user_data_dir())
		quit(2)
		return
	shot=OS.get_cmdline_user_args()[0]
	call_deferred("run")

func run():
	var save=root.get_node("SaveGame")
	root.get_node("Achievements").definitions.clear()
	save.continue_requested=false
	save.mode="Campagne"
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"),true)
	seed(76231)
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	g=current_scene
	g.set_process(false)
	var cfg=shots[shot]
	station=cfg[0]
	g.network.setup(1641,save.mode,1)
	var n=0
	while not g.network.here().final:
		if shot=="boss" or shot=="final":
			if g.network.next_is_boss():
				n+=1
				if n==(8 if shot=="final" else 6): break
		elif g._unlock_rank()>=station and not g.network.next_is_boss(): break
		g.network.visit(g.network.here().links[0])
	g.station_number=g.network.path.size()
	lane=g.network.here().links[0]
	var edge=g.network.edge_for_id(g.network.current_col(),g.network.path.back(),lane)
	var dest=g.network.rows[edge.col][edge.lane]
	if shot!="final":
		dest.country=cfg[2]
		dest.weather=cfg[3]
		dest.event=cfg[4]
	g.route_name=g.ROUTES[cfg[2]]
	g.money=90000
	for i in range(cfg[1]-2):
		g._buy_wagon(["defense","reparation","energie","raffinage","stockage","defense"][i])
	var gun=load("res://entities/turret_stats.gd")
	for i in g.wagons.size():
		var w=g.wagons[i]
		for j in mini(6,int(station/5)): w.upgrade()
		if station<5 or shot in ["sell","buy","produce","upgrade"]: continue
		var t=gun.new()
		t.kind=[1,0,5,2,3,4,0,1][i]
		if gun.UNLOCKS[t.kind]>station: t.kind=0
		for j in mini(6,int(station/5)):
			for cat in ["damage","rate","range"]: t.buy(cat,false)
		w.turret_stats=t
		g._mount_wagon_turret(w,g.wagon_views[w.id])
		if w.type=="defense":
			w.second_turret_stats=gun.new()
			g._mount_wagon_turret(w,g.wagon_views[w.id],2)
	g.money=3200 if station>5 else 600
	g.resources=int(g.total_storage()*0.72) if shot!="first" else 0
	g.restart_button.text=g._departure_name()
	if shot in ["buy","upgrade"]:
		g.resources=0
		g.money=4035
		if shot=="upgrade": g.money=535
	g._refresh_station_identity()
	g._refresh_travel_ui()
	g._update_counter()
	g._update_money()
	g._update_sell_button()
	g.timer_label.text=g._progress()
	g.biome_art.set_region(g.route_name,true)
	g.power_manager.unlock_power("emp_pulse")
	g.power_manager.unlock_power("intensive_production")
	await process_frame
	seed(12345+station)
	g.combat_fx.rng.seed=1234
	g.night.weather_fx.rng.seed=5678
	g.set_process(true)
	if shot not in ["sell","buy","upgrade","end"]:
		g._select_destination(lane)
		g.biome_art.set_region(g.destination,true)
		if shot!="depart":
			g.station_root.hide()
			g.time_left=g.trip_duration*0.68
			if shot in ["boss","final"]: g.time_left=36
			if shot in ["merchant","opening","emp"]: g.time_left=g.trip_duration*0.55
			if shot=="tunnel": g.time_left=g.trip_duration*0.55-6
			if shot in ["opening","emp","jungle","snow","volcano","night","tunnel"]:
				g._spawn_wave()
			if shot=="first": g._spawn_drone()
			if cfg[3]!="":
				g.night.weather_fx.mode=cfg[3]
				g.night.weather_fx.mist.set_shader_parameter("mode",g.night.weather_fx.MODES[cfg[3]])
				g.night.weather_fx.strength=0.72
	print("TAKE ",shot," ",g.destination," ",g.wagons.size()," ",root.size)
	while true:
		await process_frame
		frame+=1
		if shot=="sell":
			if frame==32: g._open_trade()
			if frame==142:
				g.trade_dialog.hide()
				g._on_sell_pressed()
		if shot=="buy":
			if frame==20: g._open_shop()
			if frame==130:
				g.shop_dialog.hide()
				g._buy_wagon("reparation")
		if shot=="upgrade":
			if frame==18: g._open_loco_dialog()
			if frame in [85,141]: g._buy_loco_upgrade("damage")
		if shot=="produce" and frame==65: g._activate_power("intensive_production","")
		if shot=="merchant" and frame==158: g._collect_convoy()
		if shot=="emp" and frame==109: g._activate_power("emp_pulse","")
		if shot in ["opening","final","boss","volcano"] and frame==135: g._activate_power("overload","")




