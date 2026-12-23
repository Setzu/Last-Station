extends SceneTree
# Test de développement. Utiliser un APPDATA isolé sous .vone_test/.
const B = preload("res://core/balance.gd")
const Network = preload("res://game/rail_network.gd")
const ORDER = [0,1,2,3,4,6,7,5]

func _initialize():
	if not OS.has_feature("editor") or not OS.get_user_data_dir().replace("\\","/").contains("/.vone_test/"):
		quit(2)
		return
	call_deferred("_run")

func _run():
	assert(B.is_standard())
	for n in [5,10,15]:
		assert(B.survival_escort(n) == maxi(1, B.survival_wave(n) - (2 if n == 10 else 1)))
		assert(B.survival_spacing(n,true) > B.survival_spacing(n,false))
		assert(is_equal_approx(B.survival_boss_health(n), 1.0 - 0.36 * clampf((20.0 - n) / 15.0, 0.0, 1.0)))
	for n in [20,25,40,80]:
		assert(B.survival_escort(n) == B.survival_wave(n))
		assert(is_equal_approx(B.survival_spacing(n,true), B.SURVIVAL_BASE_SPACING) and is_equal_approx(B.survival_spacing(n,false), B.SURVIVAL_BASE_SPACING))
		assert(B.survival_boss_health(n) == 1.0)
	for k in 30:
		for route in 3:
			var net=Network.new()
			net.setup(k,B.CAMPAIGN,k%3)
			var seen=[]
			while not net.here().final:
				var exits=net.outgoing(net.current_col(),net.path.back())
				var pick := 0
				if route == 1:
					pick = exits.size() - 1
				elif route == 2:
					pick = int(exits.size() / 2)
				var node=net.leg_for_id(exits[pick].id)
				if node.boss:
					seen.append(B.boss_for(node,net.path.size()))
				assert(net.visit(exits[pick].id))
			assert(seen==ORDER)
			assert(net.path.size() >= 1 + 8 * 4 and net.path.size() <= 1 + 8 * 6)
	print("90 campaign paths OK")
	var save=root.get_node("SaveGame")
	for mode in [B.CAMPAIGN,B.SURVIVAL]:
		save.mode=mode
		save.continue_requested=false
		change_scene_to_file("res://game/main.tscn")
		await scene_changed
		var g=current_scene
		g.set_process(false)
		g.network.setup(1641,mode,1)
		var sequence=ORDER if mode==B.CAMPAIGN else B.BOSS_ROTATION+B.BOSS_ROTATION
		for expected in sequence:
			while not g.network.next_is_boss():
				assert(g.network.visit(g.network.here().links[0]))
			g.station_number=g.network.path.size()
			var lane=g.network.here().links[0]
			var leg=g.network.leg_for_id(lane)
			assert(B.boss_for(leg,g.station_number)==expected)
			if mode==B.SURVIVAL:
				var legacy_leg=leg.duplicate()
				legacy_leg.boss_index=-1
				legacy_leg.depth=(int(leg.boss_index)+1)*B.BOSS_INTERVAL
				assert(B.boss_for(legacy_leg,legacy_leg.depth)==expected)
			g._select_destination(lane)
			g.station_root.hide()
			g.time_left=20
			g._process(0.1)
			assert(g.boss_kind==expected and not g.boss.can_be_targeted())
			if expected==B.TRACKER:
				g.wagons[1].hp=90
			g._process(Drone.ENTRANCE_DURATION)
			assert(g.boss.position.x==640 and g.boss.can_be_targeted())
			if expected==B.BASTION:
				assert(g.boss.shielded)
				if mode==B.CAMPAIGN: await capture("bastion")
				g.boss.take_damage(100,0)
				assert(g.boss.hp==g.boss.max_hp-50)
				g._update_boss(2.6)
				assert(not g.boss.shielded)
				g.boss.take_damage(100,0)
				assert(g.boss.hp==g.boss.max_hp-150)
			if expected==B.TRACKER:
				var victim=g.wagons[1]
				assert(g.salvo_targets[0].wagon==victim)
				if mode==B.CAMPAIGN: await capture("tracker")
				var hp=victim.hp
				g._update_boss(2.1)
				assert(victim.hp<hp and g.salvo_targets.is_empty())
				victim.hp=victim.max_hp
			g.boss.take_damage(999999,0)
			assert(g.boss_defeated and g.salvo_targets.is_empty())
			g.time_left=0.01
			g._process(0.02)
			g.summary_dialog.hide()
			g.sound_manager.stop_all()
			await process_frame
		assert(g.ended==(mode==B.CAMPAIGN))
		paused=false
		print(mode," OK ",sequence)
	root.get_node("MusicManager").player.stop()
	unload_current_scene()
	await create_timer(0.5).timeout
	print("BOSS CHECKS PASSED")
	quit()

func capture(key):
	if not OS.get_cmdline_user_args().has("--capture"): return
	var path="res://assets/previews/encounter_"+key+".png"
	if FileAccess.file_exists(path): return
	root.get_node("Achievements").layer.hide()
	current_scene.combat_fx.particles.clear()
	current_scene.combat_fx.marks.clear()
	current_scene.combat_fx.flashes.clear()
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	im.resize(900,506)
	im.save_png(path)

