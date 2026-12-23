extends SceneTree
# Test de développement seulement. Lancer avec une racine utilisateur isolée.
const B = preload("res://core/balance.gd")
const Network = preload("res://game/rail_network.gd")
var save
func _initialize():
	if not OS.has_feature("editor") or not OS.get_user_data_dir().replace("\\","/").contains("/.vone_test/"):
		printerr("Utiliser une racine .vone_test isolée.")
		quit(2)
		return
	save=root.get_node("SaveGame")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trip="):
			call_deferred("preview",clampi(arg.get_slice("=",1).to_int(),1,B.LENGTH))
			return
	call_deferred("run_checks")

func preview(trip: int):
	save.mode=B.CAMPAIGN
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	var g=current_scene
	g.network.setup(4383,B.CAMPAIGN,1)
	for step in trip-1:
		g.network.visit(g.network.here().links[0])
	g.station_number=trip
	g.route_name=B.COUNTRIES[g.network.here().country]
	g.money=500000
	g.stats.eligible=false
	g._save_game()
	save.continue_requested=true
	change_scene_to_file("res://game/main.tscn")

func check_motion():
	const Motion = preload("res://game/train_motion.gd")
	var DayNight = load("res://world/day_night.gd")
	assert(is_equal_approx(Motion.departure_distance(0.0,6.0),640.0))
	assert(is_equal_approx(Motion.departure_distance(6.0,1.0),160.0))
	assert(Motion.breakdown_distance(30.0,12.0,72.0,12.0)==0.0)
	assert(is_equal_approx(Motion.breakdown_distance(29.5,1.0,72.0,12.0),
		Motion.breakdown_distance(41.5,1.0,72.0,12.0)))
	assert(DayNight.cycle_phase(5,30.0,60.0)==4.5)
	assert(DayNight.cycle_phase(6,0.0,0.0)==0.0)

func run_checks():
	check_motion()
	assert(AudioServer.get_bus_index("Music")>=0 and AudioServer.get_bus_index("Effects")>=0)
	var ids := {}
	for item in root.get_node("Achievements").definitions:
		assert(not ids.has(item.id))
		ids[item.id]=true
	assert(ids.size()==57 and ids.has("trip1"))
	print("signature ", B.signature())
	assert(B.is_standard())
	assert(B.CAPITAL==[1200,600,400])
	for n in range(1,41):
		var ramp=clampf((n-5)/15.0,0.0,1.0)
		assert(is_equal_approx(B._factor(n,2,B.HEALTH),1.0+0.10*ramp))
		assert(is_equal_approx(B._factor(n,2,B.DAMAGE),1.0+0.10*ramp))
		assert(is_equal_approx(B.interval(n,1,1.0)/B.interval(n,2,1.0),1.0+0.05*ramp))
		assert(is_equal_approx(B.severity(n,2)/B.severity(n,1),1.0+0.10*ramp))
		assert(is_equal_approx(B.interval(n,1,1.0)/B.interval(n,0,1.0),0.90))
		assert(is_equal_approx(B.severity(n,0)/B.severity(n,1),0.85))
	assert(B.enemy(40,0,1.0,true,true)==Vector2i(23955,35))
	assert(B.enemy(40,2,1.0,true,true)==Vector2i(31000,48))
	assert(B.wave(16)==6 and B.wave(24)==7 and B.wave(32)==8 and B.wave(40)==9)
	assert(is_equal_approx(B.interval(40,1,1.0),3.5))
	assert(B.enemy(20,1,1.0,false).x==144)
	assert(B.enemy(40,1,1.0,false)==Vector2i(298,29))
	assert(B.enemy(40,1,1.0,true,true).x==28182)
	assert(is_equal_approx(UpgradeConfig.effective_repair_rate(10),5.0))
	assert(is_equal_approx(UpgradeConfig.effective_energy_bonus_pct(10),60.0))
	var associations := {}
	for value in 1000:
		var net=Network.new()
		net.setup(value,B.CAMPAIGN,value%3)
		var last := Network.CAMPAIGN_BOSSES * Network.SECTOR_COLS
		assert(net.rows.size()==last+1)
		var reachable={Vector2i.ZERO:true}
		for step in range(last+1):
			for lane in net.rows[step].size():
				var node=net.rows[step][lane]
				assert(reachable.has(Vector2i(step,lane)))
				assert(node.boss==(step>0 and step%Network.SECTOR_COLS==0))
				assert(node.final==(step==last))
				var exits=net.outgoing(step,lane)
				assert(exits.is_empty()==(step==last))
				for edge in exits:
					assert(edge.col>step and edge.col<=last)
					assert(edge.lane>=0 and edge.lane<net.rows[edge.col].size())
					reachable[Vector2i(edge.col,edge.lane)]=true
				if step>0:
					if node.weather!="" and node.event!="":
						assert(Network.Events.eligible(node.depth,[node.weather,node.event]))
					associations[Vector2i(node.country,node.kind)]=true
					if node.depth<Network.Events.FIRST_TRIP: assert(node.weather=="" and node.event=="")
		while not net.here().final:
			assert(not net.visit(-1))
			assert(net.visit(net.here().links.back()))
		assert(net.here().final)
	assert(associations.size()==42)
	var legacy_map=Network.new()
	legacy_map.setup(1641,B.CAMPAIGN,1)
	var snapshot=legacy_map.snapshot().duplicate(true)
	var target=legacy_map.outgoing(0,0)[0]
	var destination=snapshot.rows[target.col][target.lane]
	destination.erase("event_ticket")
	destination.weather="sandstorm"
	destination.event="ambush"
	legacy_map.restore(snapshot)
	var clean=legacy_map.leg_for_id(target.id)
	assert(clean.weather=="" and clean.event=="")
	print("1000 graphs OK")
	var boards={}
	for level in 3:
		var n=Network.new()
		n.setup(345,B.SURVIVAL,level)
		for j in 160:
			assert(n.visit(n.here().links[0]))
			assert(n.here().duration<=180)
		var entry={"level":level,"id":"check","trips":level+2}
		assert(save.scores.rank(boards,entry).begins_with("Nouveau"))
		assert(save.scores.rank(boards,entry)=="")
		save.scores.rank(boards,{"level":level,"id":"low","trips":1})
		assert(boards[str(level)][0].trips==level+2)
		assert(B.enemy(60,level,0.88,false).x>B.enemy(40,level,0.88,false).x)
	print("Survival + boards OK")
	var migrated=Network.new()
	migrated.migrate({"1":B.COUNTRIES[0],"2":B.COUNTRIES[1]},45,B.COUNTRIES[2])
	assert(migrated.path.size()==45 and migrated.here().country==2 and Network.valid(migrated.snapshot()))
	var bad=migrated.snapshot().duplicate(true)
	bad.rows[2][0].links=[99]
	assert(not Network.valid(bad))
	assert(save.scores.rank(boards,{"level":0,"trips":-1,"id":"bad"})=="")
	for mode in [B.CAMPAIGN,B.SURVIVAL]:
		for level in 3:
			save.mode=mode
			save.difficulty=level
			save.continue_requested=false
			change_scene_to_file("res://game/main.tscn")
			await scene_changed
			var g=current_scene
			g.set_process(false)
			assert(g.money==B.CAPITAL[1 if mode==B.SURVIVAL else level])
			assert(g.network.mode==mode)
			var original=JSON.stringify(g.network.snapshot())
			assert(not save.load_game().modified)
			save.continue_requested=true
			change_scene_to_file("res://game/main.tscn")
			await scene_changed
			g=current_scene
			g.set_process(false)
			assert(JSON.stringify(g.network.snapshot())==original)
			assert(g.network.level==(1 if mode==B.SURVIVAL else level))
			g._open_world_map()
			await process_frame
			g.map_content._pick(0)
			g.map_dialog.hide()
			g._on_restart_pressed()
			assert(not g.station_reached)
			g._boost()
			assert(g.stats.data.overloads==1)
			g._spawn_drone()
			var drone=g.enemies.get_child(0)
			drone.take_damage(99999,2)
			assert(g.stats.data.kills[2]==1)
			assert(g.stats.data.damage[2]==drone.max_hp)
			g._process(1.0)
			assert(g.cooldown==B.COOLDOWN-1.0)
			g.time_left=0.01
			g._process(0.02)
			assert(g.station_number==2)
			g.resources=100
			g._on_sell_pressed()
			assert(g.stats.data.sold==100)
			g.summary_dialog.hide()
			g._save_game()
			var restored=Network.new()
			restored.restore(save.load_game().network)
			assert(JSON.stringify(restored.snapshot())==JSON.stringify(g.network.snapshot()))
			print(mode," ",level," OK")
			g.sound_manager.stop_all()
	for test in [economy_and_time,combat,repair_delay,convoy_layout,bosses,endless]:
		if not await test.call():
			quit(1)
			return
	await create_timer(3.0).timeout
	root.get_node("MusicManager").player.stop()
	unload_current_scene()
	await create_timer(0.8).timeout
	print("ALL CHECKS PASSED")
	quit()

func economy_and_time():
	save.mode=B.SURVIVAL
	save.difficulty=1
	for speed in [1,2,4]:
		change_scene_to_file("res://game/main.tscn")
		await scene_changed
		var g=current_scene
		g.set_process(false)
		g.network.setup(2480,B.SURVIVAL,1)
		var node=g.network.here()
		g.money=5000
		node.kind=2
		g._on_wagon_clicked(g.wagons[0])
		var cost=g.selected_wagon.upgrade_cost
		g._on_wagon_upgrade_pressed()
		assert(g.money==5000-roundi(0.8*cost))
		g._on_wagon_close_pressed()
		node.kind=3
		var price=g.loco_stats.cost_of("damage")
		g._buy_loco_upgrade("damage")
		assert(g.stats.data.spent==roundi(cost*0.8)+roundi(price*0.8))
		node.kind=4
		g.locomotive_hp-=10
		var money=g.money
		g._repair_loco()
		assert(g.money==money-10 and g.locomotive_hp==100)
		node.kind=5
		assert(g._price(100)==125)
		node.kind=1
		node.sale=1.2
		g.resources=100
		g._on_sell_pressed()
		assert(g.stats.data.earned==600 and g.stats.data.sold==100)
		g._select_destination(0)
		g._boost()
		var fx=g.night.weather_fx
		g.weather="rain"
		assert(g.turret_range_factor()<1)
		Engine.time_scale=speed
		for i in 720/speed:
			g._process(speed/60.0)
			fx._process(speed/60.0)
		assert(is_equal_approx(g.stats.data.sim,12.0))
		assert(is_equal_approx(g.stats.data.real,12.0/speed))
		assert(is_equal_approx(g.cooldown,B.COOLDOWN-12.0))
		assert(g.stats.data.produced==floori(12*g.leg.output*g.total_production()))
		assert(is_equal_approx(g.time_left,g.trip_duration-12))
		assert(g.overdrive==0.0)
		assert(is_equal_approx(fx.elapsed,12.0) and is_equal_approx(fx.strength,1.0))
		Engine.time_scale=1
		g.sound_manager.stop_all()
		print("Economy and speed x",speed," OK")
	return true

func combat():
	for speed in [1,2,4]:
		change_scene_to_file("res://game/main.tscn")
		await scene_changed
		var g=current_scene
		g.set_process(false)
		g._select_destination(0)
		g.turret.set_process(false)
		g._spawn_drone()
		var victim=g.enemies.get_child(0)
		victim.set_process(false)
		victim.global_position=g.turret.global_position+Vector2(100,0)
		victim.configure_difficulty(10000,1)
		Engine.time_scale=speed
		var dt=speed/60.0
		# 6,8 s : sept tirs à 0,9 s, avec le temps de vol du dernier.
		for i in 408/speed:
			g.turret._process(dt)
			for child in g.locomotive.get_children():
				if child is Projectile and not child.is_queued_for_deletion():
					child._process(dt)
		assert(g.stats.data.damage[0]==7*g.turret.damage)
		for j in 100: g._spawn_drone()
		assert(g.enemies.get_child_count()<B.ENEMY_LIMIT)
		g.sound_manager.stop_all()
		Engine.time_scale=1
		print("Automatic combat and enemy cap x",speed," OK")
	return true

func endless():
	save.mode=B.SURVIVAL
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	while g.network.path.size() < 40 or not g.network.next_is_boss():
		g.network.visit(g.network.here().links[0])
	var before_boss_station: int = g.network.path.size()
	g.station_number=before_boss_station
	g._select_destination(0)
	g.time_left=10
	g._process(0.1)
	assert(not g.leg.final and g.boss_kind!=5)
	g._process(Drone.ENTRANCE_DURATION)
	assert(g.boss.can_be_targeted() and g.boss.position.x==640)
	g.boss.take_damage(999999,0)
	g.time_left=0.01
	g._process(0.02)
	assert(g.station_number==before_boss_station+1 and g.station_number>=41 and not g.ended and not g.network.choices().is_empty())
	g.summary_dialog.hide()
	g._select_destination(g.network.here().links[0])
	assert(g.trip_duration<=180)
	g._game_over()
	assert(g.game_over_menu.visible and not save.has_save())
	assert(save.scores.list(save.difficulty).is_empty())
	paused=false
	print("Survival beyond 40, defeat and debug exclusion OK")
	var legacy={"money":234,"resources":10,"production_level":3,"storage_level":1}
	var old_file=FileAccess.open(save.SAVE_PATH,FileAccess.WRITE)
	old_file.store_string(JSON.stringify(legacy))
	old_file.close()
	var upgraded=save.load_game()
	assert(upgraded.wagons[0].level==3 and upgraded.money==234)
	assert(FileAccess.file_exists(save.SAVE_PATH+".legacy"))
	save.delete_save()
	print("Legacy save backup and conversion OK")
	return true

func repair_delay():
	save.mode=B.CAMPAIGN
	save.continue_requested=false
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	g._select_destination(0)
	var a=g.wagons[0]
	var b=g.wagons[1]
	b.type="reparation"
	b.role_upgrades=1
	b.hp-=20
	var start=b.hp
	g._spawn_drone()
	g._on_drone_hit(g.wagon_views[a.id],g.enemies.get_child(0))
	var damaged=a.hp
	assert(damaged<a.max_hp)
	for i in 5:
		g._repair_in_transit()
	assert(a.hp==damaged and b.hp==start+7)
	g.stats.data.sim+=B.REPAIR_DELAY
	g._repair_in_transit()
	assert(a.hp==damaged+1)
	g.sound_manager.stop_all()
	print("Per-wagon repair delay and fractional healing OK")
	return true

func convoy_layout():
	save.mode=B.CAMPAIGN
	save.continue_requested=false
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	for step in 27:
		g.network.visit(g.network.here().links[0])
	g.station_number=g.network.path.size()
	g.money=500000
	for count in range(2,11):
		if count>8:
			# Simuler un convoi enregistré avant la nouvelle limite.
			var extra=Wagon.create_initial_wagons()[0]
			extra.id="wagon_%d" % count
			g.wagons.append(extra)
			g._save_game()
			g.sound_manager.stop_all()
			save.continue_requested=true
			change_scene_to_file("res://game/main.tscn")
			await scene_changed
			g=current_scene
			g.set_process(false)
		assert(g.wagons.size()==count)
		var front=g.locomotive.position.x
		assert(front+94<=1280 and g.loco_health_bar.position.x==front)
		for wagon in g.wagons:
			var view=g.wagon_views[wagon.id]
			assert(view.scale==Vector2.ONE and view.position.y==304)
			assert(view.position.x>=0 and view.position.x+110<=front)
			front=view.position.x
		var money=g.money
		g._buy_wagon(Wagon.TYPE_STORAGE)
		if count>=8:
			assert(g.money==money and g.wagons.size()==count)
		await process_frame
	g.sound_manager.stop_all()
	var config=SurvivalConfig.new()
	config.configure_for_new_run(true,[])
	assert(config.max_wagons()==8)
	config.configure_for_new_run(true,["reduced_convoy"])
	assert(config.max_wagons()==6)
	print("Convoy size, purchase cap and legacy layouts OK")
	return true

func bosses():
	save.mode=B.CAMPAIGN
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false)
	var n := 0
	while not game.ended and n < 48:
		game._select_destination(game.network.here().links[0])
		assert(not game.station_reached)
		if game.leg.boss:
			game.time_left=9.0
			game._process(0.2)
			assert(game.time_left==9 and game.boss!=null)
			var entering=game.boss
			var module_hp=entering.module_hp
			game._process(1.7)
			assert(entering.position.x>640 and not entering.can_be_targeted())
			assert(game.turret._closest_enemy()!=entering)
			entering.take_damage(999999,2)
			entering.apply_emp(3.0)
			entering._process(4.0)
			assert(entering.hp==entering.max_hp and entering.module_hp==module_hp)
			assert(not entering.is_stunned() and entering.shots.is_empty())
			assert(game.boss_clock==0.0 and game.salvo_targets.is_empty())
			game._process(0.6)
			assert(entering.position.x==640 and entering.can_be_targeted())
			assert(game.turret._closest_enemy()==entering)
			entering.fly_to(game.locomotive)
			entering._process(0.01)
			assert(entering.position.x==640 and entering.state==Drone.State.ATTACKING)
			var pending=game._spawn_interval()
			game.drone_spawn_timer=pending
			game._process(0.1)
			assert(is_equal_approx(game.drone_spawn_timer,0.1))
			if game.leg.final:
				assert(game.leg.final and game.boss_kind==5)
				assert(game.boss.module_hp>0)
				assert(game.salvo_targets.size()==2 and game.combat_fx.salvo_points.size()==2)
				var remaining=game.salvo_remaining
				game.boss.apply_emp(3.0)
				game._update_boss(1.0)
				assert(game.salvo_remaining==remaining)
				game.boss.emp_remaining=0
				for w in game.wagons:
					w.hp=300
					w.max_hp=300
					w.turret_stats=TurretStats.new()
					game._mount_wagon_turret(w,game.wagon_views[w.id])
				game._update_boss(1.7)
				assert(game.wagons[0].hp<300 and game.wagons[1].hp<300)
				game.boss.take_damage(int(game.boss.hp*0.4),1)
				game._process(0.1)
				assert(game.phase==1 and not game.boss.get_node("Module0").visible)
				assert(game.salvo_targets.size()==2)
				game._update_boss(1.7)
				for view in game.wagon_views.values():
					assert(view.get_child(-1).jam_remaining==2.0)
				game.boss.take_damage(int(game.boss.hp*0.6),1)
				game._process(0.1)
				assert(game.phase==2 and game.boss.module_hp==0)
				assert(game.salvo_targets==[game.locomotive])
				game.locomotive_max_hp=350
				game.locomotive_hp=350
				game._update_boss(2.1)
				assert(game.locomotive_hp<350)
				game._update_salvo(4.1)
				assert(not game.salvo_targets.is_empty())
			game.boss.take_damage(999999,1)
			assert(game.boss_defeated)
			assert(game.salvo_targets.is_empty() and game.combat_fx.salvo_points.is_empty())
			game._process(0.1)
			assert(is_equal_approx(game.drone_spawn_timer,0.4 if game.leg.final else 0.2))
		game.time_left=0.01
		game._process(0.05)
		assert(game.station_number==n+2)
		n+=1
		game.summary_dialog.hide()
		game.sound_manager.stop_all()
		await process_frame
	assert(game.ended and game.game_over_menu.visible and game.stats.data.bosses==8)
	paused=false
	print("Campaign / 8 mandatory bosses OK")
	return true

