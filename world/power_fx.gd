class_name PowerFX
extends Node2D
## Couche d'effets visuels pour les pouvoirs actifs et le ciblage.
## Entièrement pilotée par le temps de simulation (_process(delta)), donc
## synchronisée avec la pause et les vitesses ×1/×2/×4.

const GOLD := Color("ffd65c")
const AMBER := Color("ff9f43")
const EMBER := Color("ff6b1a")
const WHITE_HOT := Color("fff8dc")
const CYAN := Color("59c7ff")
const EMP_CYAN := Color("72e1ff")
const EMERALD := Color("6ee095")

const MIST := preload("res://assets/environment/soft_mist.tres")
const OVERLOAD_CORONA_TEX := preload("res://assets/vfx/overload_corona.png")
const OVERLOAD_SURGE_TEX := preload("res://assets/vfx/overload_surge_ring.png")

const MAX_OVERLOAD_SPARKS := 130

var manager: PowerManager
var game: Node
var _anim_time := 0.0
var _spark_accum := 0.0
var _emp_waves: Array[Dictionary] = []
var _surge_waves: Array[Dictionary] = []
var _overload_sparks: Array[Dictionary] = []
var _repair_bursts: Array[Dictionary] = []
var _floating_texts: Array[Dictionary] = []
var _glow_layer: Node2D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	z_index = 18
	_rng.randomize()
	# Sous-couche additive dédiée aux auras plasma, arcs électriques et étincelles incandescentes.
	_glow_layer = Node2D.new()
	_glow_layer.name = "AdditiveGlowLayer"
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_glow_layer.material = mat
	_glow_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_glow_layer.draw.connect(_draw_additive_layer)
	add_child(_glow_layer)


func setup(power_manager: PowerManager, game_node: Node) -> void:
	manager = power_manager
	game = game_node


func spawn_emp_wave(origin: Vector2) -> void:
	_emp_waves.append({
		"origin": origin,
		"age": 0.0,
		"max_age": 1.15,
		"max_radius": 980.0,
	})
	_emp_waves.append({
		"origin": origin,
		"age": -0.14,
		"max_age": 0.95,
		"max_radius": 720.0,
	})


func spawn_repair_burst(world_pos: Vector2, healed_amount: int) -> void:
	for i in range(18):
		var angle := randf_range(0.0, TAU)
		var speed := randf_range(40.0, 125.0)
		_repair_bursts.append({
			"pos": world_pos + Vector2(randf_range(-24.0, 24.0), randf_range(-10.0, 18.0)),
			"vel": Vector2.from_angle(angle) * speed * Vector2(0.75, 1.0) + Vector2(0.0, -45.0),
			"age": 0.0,
			"max_age": randf_range(0.55, 1.05),
			"size": randf_range(3.0, 6.0),
		})
	if healed_amount > 0:
		_floating_texts.append({
			"pos": world_pos + Vector2(0.0, -34.0),
			"text": "+%d PV" % healed_amount,
			"color": EMERALD,
			"age": 0.0,
			"max_age": 1.4,
		})


func spawn_activation_flash(world_pos: Vector2, tint: Color) -> void:
	_emp_waves.append({
		"origin": world_pos,
		"age": 0.0,
		"max_age": 0.55,
		"max_radius": 115.0,
		"color": tint,
	})


## Onde de choc plasma + gerbe d'étincelles dédiée au déclenchement de la Surcharge.
func spawn_overload_surge(world_pos: Vector2, delay: float = 0.0, max_size: float = 148.0) -> void:
	_surge_waves.append({
		"origin": world_pos,
		"age": -maxf(0.0, delay),
		"max_age": 0.58,
		"max_size": max_size,
		"rot": _rng.randf_range(0.0, TAU),
		"spin": _rng.randf_range(-2.6, 2.6),
		"burst_done": false,
	})


func clear_transient() -> void:
	_emp_waves.clear()
	_surge_waves.clear()
	_overload_sparks.clear()
	_repair_bursts.clear()
	_floating_texts.clear()
	queue_redraw()
	if is_instance_valid(_glow_layer):
		_glow_layer.queue_redraw()


## Fournit des lumières dynamiques ambrées au shader jour/nuit lorsque la Surcharge est active.
func get_lights() -> PackedVector4Array:
	var result := PackedVector4Array()
	if manager == null or game == null or bool(game.get("station_reached")):
		return result
	var intensity := _overload_intensity()
	if intensity > 0.01:
		var anchors := _overload_turret_anchors()
		for i in range(anchors.size()):
			var a: Dictionary = anchors[i]
			var pos: Vector2 = a["pos"]
			var flicker := 0.88 + 0.14 * sin(_anim_time * 19.0 + float(i) * 2.3) + 0.06 * sin(_anim_time * 31.0 + float(i))
			var radius := (92.0 if bool(a["is_loco"]) else 78.0) * (0.85 + 0.15 * intensity)
			result.append(Vector4(pos.x, pos.y, radius, 1.05 * intensity * flicker))
	for sw in _surge_waves:
		var age := float(sw["age"])
		if age <= 0.0:
			continue
		var t := clampf(age / float(sw["max_age"]), 0.0, 1.0)
		var pos_s: Vector2 = sw["origin"]
		result.append(Vector4(pos_s.x, pos_s.y, float(sw["max_size"]) * 0.95, (1.0 - t) * 1.45))
	return result


func _process(delta: float) -> void:
	_anim_time += delta
	for i in range(_emp_waves.size() - 1, -1, -1):
		_emp_waves[i]["age"] = float(_emp_waves[i]["age"]) + delta
		if float(_emp_waves[i]["age"]) >= float(_emp_waves[i]["max_age"]):
			_emp_waves.remove_at(i)
	for i in range(_surge_waves.size() - 1, -1, -1):
		var sw: Dictionary = _surge_waves[i]
		sw["age"] = float(sw["age"]) + delta
		if float(sw["age"]) >= 0.0 and not bool(sw["burst_done"]):
			sw["burst_done"] = true
			_spawn_overload_spark_burst(sw["origin"] as Vector2, 14)
		if float(sw["age"]) >= float(sw["max_age"]):
			_surge_waves.remove_at(i)
	_update_overload_sparks(delta)
	for i in range(_repair_bursts.size() - 1, -1, -1):
		var b: Dictionary = _repair_bursts[i]
		b["age"] = float(b["age"]) + delta
		if float(b["age"]) >= float(b["max_age"]):
			_repair_bursts.remove_at(i)
			continue
		var v: Vector2 = b["vel"]
		v *= exp(-delta * 2.2)
		b["vel"] = v
		b["pos"] = (b["pos"] as Vector2) + v * delta
	for i in range(_floating_texts.size() - 1, -1, -1):
		var t: Dictionary = _floating_texts[i]
		t["age"] = float(t["age"]) + delta
		if float(t["age"]) >= float(t["max_age"]):
			_floating_texts.remove_at(i)
			continue
		t["pos"] = (t["pos"] as Vector2) + Vector2(0.0, -36.0 * delta)
	queue_redraw()
	if is_instance_valid(_glow_layer):
		_glow_layer.queue_redraw()


func _overload_intensity() -> float:
	if manager == null or game == null or bool(game.get("station_reached")):
		return 0.0
	if not manager.is_active("overload"):
		return 0.0
	var rem := manager.get_active_remaining("overload")
	var dur := maxf(0.1, manager.get_active_duration("overload"))
	var elapsed := maxf(0.0, dur - rem)
	var fade_in := smoothstep(0.0, 0.22, elapsed)
	var fade_out := smoothstep(0.0, minf(1.1, dur * 0.25), rem)
	return fade_in * fade_out


func _overload_turret_anchors() -> Array[Dictionary]:
	var anchors: Array[Dictionary] = []
	if game == null:
		return anchors
	var loco: Node2D = game.get("locomotive")
	if is_instance_valid(loco):
		var lt: Turret = game.get("turret") as Turret
		var loco_pos := lt.global_position if is_instance_valid(lt) else (loco.global_position + Vector2(46.0, -24.0))
		var loco_rot := lt.barrel.rotation if (is_instance_valid(lt) and is_instance_valid(lt.barrel)) else 0.0
		anchors.append({
			"id": PowerManager.LOCOMOTIVE_TARGET_ID,
			"pos": loco_pos,
			"roof": loco.global_position + Vector2(44.0, -18.0),
			"rot": loco_rot,
			"is_loco": true,
			"rect": _entity_rect(PowerManager.LOCOMOTIVE_TARGET_ID),
		})
	var views: Dictionary = game.get("wagon_views")
	var wagons: Array = game.get("wagons")
	for w in wagons:
		if w.is_destroyed() or (w.turret_stats == null and w.second_turret_stats == null):
			continue
		var view: WagonView = views.get(w.id) as WagonView
		if not is_instance_valid(view):
			continue
		var w_rect := _entity_rect(w.id)
		var found := false
		for child in view.get_children():
			if child is Turret:
				var t := child as Turret
				var rot := t.barrel.rotation if is_instance_valid(t.barrel) else 0.0
				anchors.append({
					"id": w.id,
					"pos": t.global_position,
					"roof": Vector2(t.global_position.x, w_rect.position.y + 4.0),
					"rot": rot,
					"is_loco": false,
					"rect": w_rect,
				})
				found = true
		if not found:
			var fallback := view.to_global(Vector2(55.0, -6.0))
			anchors.append({
				"id": w.id,
				"pos": fallback,
				"roof": Vector2(fallback.x, w_rect.position.y + 4.0),
				"rot": 0.0,
				"is_loco": false,
				"rect": w_rect,
			})
	return anchors


func _spawn_overload_spark(origin: Vector2, burst: bool = false) -> void:
	if _overload_sparks.size() >= MAX_OVERLOAD_SPARKS:
		_overload_sparks.pop_front()
	var vx: float
	var vy: float
	if burst:
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(70.0, 185.0)
		vx = cos(ang) * spd - 35.0
		vy = sin(ang) * spd - 35.0
	else:
		# Étincelles emportées vers l'arrière par le vent relatif du convoi.
		vx = _rng.randf_range(-150.0, -42.0)
		vy = _rng.randf_range(-95.0, -20.0)
	_overload_sparks.append({
		"pos": origin + Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-6.0, 6.0)),
		"vel": Vector2(vx, vy),
		"age": 0.0,
		"max_age": _rng.randf_range(0.24, 0.62) if not burst else _rng.randf_range(0.28, 0.58),
		"size": _rng.randf_range(1.2, 2.5),
		"ember": _rng.randf() < 0.38,
	})


func _spawn_overload_spark_burst(origin: Vector2, count: int) -> void:
	var n := AudioSettings.effect_count(count)
	for _i in range(n):
		_spawn_overload_spark(origin, true)


func _update_overload_sparks(delta: float) -> void:
	var intensity := _overload_intensity()
	if intensity > 0.05:
		var anchors := _overload_turret_anchors()
		var spawn_rate := 16.0 * maxf(1.0, float(anchors.size()) * 0.65)
		_spark_accum += delta * spawn_rate
		var to_spawn := mini(6, int(_spark_accum))
		_spark_accum -= float(to_spawn)
		for _i in range(to_spawn):
			if anchors.is_empty():
				break
			var a: Dictionary = anchors[_rng.randi_range(0, anchors.size() - 1)]
			var pos: Vector2 = a["pos"]
			_spawn_overload_spark(pos + Vector2(0.0, 2.0), false)
	else:
		_spark_accum = 0.0

	for i in range(_overload_sparks.size() - 1, -1, -1):
		var s: Dictionary = _overload_sparks[i]
		s["age"] = float(s["age"]) + delta
		if float(s["age"]) >= float(s["max_age"]):
			_overload_sparks.remove_at(i)
			continue
		var v: Vector2 = s["vel"]
		if bool(s["ember"]):
			v.x -= delta * 55.0
			v.y += delta * 24.0
			v *= exp(-delta * 1.4)
		else:
			v.y += delta * 145.0
			v *= exp(-delta * 0.8)
		s["vel"] = v
		s["pos"] = (s["pos"] as Vector2) + v * delta


func _entity_rect(target_id: String) -> Rect2:
	if game == null:
		return Rect2()
	if target_id == PowerManager.LOCOMOTIVE_TARGET_ID:
		var loco: Node2D = game.get("locomotive")
		if is_instance_valid(loco):
			var gp := loco.global_position
			return Rect2(gp.x - 4.0, gp.y - 44.0, 98.0, 72.0)
		return Rect2()
	var views: Dictionary = game.get("wagon_views")
	var view: WagonView = views.get(target_id) as WagonView
	if is_instance_valid(view):
		var top_left := view.to_global(Vector2(0.0, 4.0))
		var bottom_right := view.to_global(Vector2(110.0, 78.0))
		return Rect2(top_left, bottom_right - top_left)
	return Rect2()


func _draw() -> void:
	if manager == null or game == null:
		return
	var in_station := bool(game.get("station_reached"))

	# 1) Effets persistants non-additifs sur les entités (la Surcharge est rendue sur _glow_layer).
	if not in_station:
		var prod_active := manager.is_active("intensive_production")
		var overact_active := manager.is_active("overactivation")
		var overact_target := manager.get_active_target("overactivation") if overact_active else ""
		var fort_active := manager.is_active("fortification")
		var fort_target := manager.get_active_target("fortification") if fort_active else ""

		if prod_active:
			for w in game.get("wagons"):
				if not w.is_destroyed() and w.type == Wagon.TYPE_PRODUCTION:
					_draw_production_on(w.id)

		if overact_active and overact_target != "":
			_draw_overactivation_on(overact_target)

		if fort_active and fort_target != "":
			_draw_fortification_on(fort_target)

	# 2) Surbrillance de ciblage sur la locomotive et les wagons compatibles.
	if not in_station and manager.selected_power_id != "":
		var sel := manager.selected_power_id
		var loco_hp := int(game.get("locomotive_hp"))
		var loco_max := int(game.get("locomotive_max_hp"))
		var loco_ok := manager.is_target_compatible(sel, PowerManager.LOCOMOTIVE_TARGET_ID, null, loco_hp, loco_max, true)
		_draw_target_highlight(_entity_rect(PowerManager.LOCOMOTIVE_TARGET_ID), loco_ok)
		for w in game.get("wagons"):
			var ok := manager.is_target_compatible(sel, w.id, w, loco_hp, loco_max, true)
			_draw_target_highlight(_entity_rect(w.id), ok)

	# 3) Ondes électromagnétiques et flashs d'activation génériques.
	for wave in _emp_waves:
		var age := float(wave["age"])
		if age < 0.0:
			continue
		var max_age := float(wave["max_age"])
		var t := clampf(age / max_age, 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 2.2)
		var radius := ease_t * float(wave["max_radius"])
		var alpha := (1.0 - t) * 0.85
		var col: Color = wave.get("color", EMP_CYAN)
		var origin: Vector2 = wave["origin"]
		draw_arc(origin, radius, 0.0, TAU, 72, Color(col, alpha * 0.35), 14.0 * (1.0 - t) + 2.0, true)
		draw_arc(origin, radius, 0.0, TAU, 72, Color(col, alpha), 3.5 * (1.0 - t) + 1.0, true)
		draw_arc(origin, radius * 0.96, 0.0, TAU, 64, Color(1, 1, 1, alpha * 0.55), 1.4, true)

	# 4) Particules de réparation (petites croix/étincelles émeraude).
	for b in _repair_bursts:
		var age_b := float(b["age"])
		var t_b := clampf(age_b / float(b["max_age"]), 0.0, 1.0)
		var alpha_b := 1.0 - t_b
		var p_b: Vector2 = b["pos"]
		var s_b := float(b["size"])
		var c_b := Color(EMERALD, alpha_b)
		draw_line(p_b + Vector2(-s_b, 0.0), p_b + Vector2(s_b, 0.0), c_b, 2.0, true)
		draw_line(p_b + Vector2(0.0, -s_b), p_b + Vector2(0.0, s_b), c_b, 2.0, true)

	# 5) Textes flottants ("+XX PV").
	var font := ThemeDB.fallback_font
	if font != null:
		for ft in _floating_texts:
			var t_f := clampf(float(ft["age"]) / float(ft["max_age"]), 0.0, 1.0)
			var alpha_f := clampf(1.0 - pow(t_f, 1.8), 0.0, 1.0)
			var pos_f: Vector2 = ft["pos"]
			var text_f: String = str(ft["text"])
			var col_f: Color = ft["color"]
			draw_string_outline(font, pos_f + Vector2(-36.0, 0.0), text_f, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 17, 5, Color(0.04, 0.1, 0.12, alpha_f))
			draw_string(font, pos_f + Vector2(-36.0, 0.0), text_f, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 17, Color(col_f, alpha_f))


## Couche additive : Surcharge (couronnes plasma, éclairs ramifiés, conduits d'énergie, ondes et étincelles).
func _draw_additive_layer() -> void:
	if _glow_layer == null or manager == null or game == null:
		return
	var g := _glow_layer
	var intensity := _overload_intensity()

	if intensity > 0.01:
		var anchors := _overload_turret_anchors()
		_draw_overload_conduit_surges(g, anchors, intensity)
		for i in range(anchors.size()):
			_draw_overload_turret(g, anchors[i], i, intensity)

	# Ondes de choc d'activation illustrées (overload_surge_ring.png)
	for sw in _surge_waves:
		var age := float(sw["age"])
		if age < 0.0:
			continue
		var t := clampf(age / float(sw["max_age"]), 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 2.6)
		var sz := lerpf(24.0, float(sw["max_size"]), ease_t)
		var alpha := pow(1.0 - t, 1.4) * 0.78
		var origin: Vector2 = sw["origin"]
		var rot := float(sw["rot"]) + age * float(sw["spin"])
		g.draw_set_transform(origin, rot, Vector2.ONE)
		g.draw_texture_rect(
			OVERLOAD_SURGE_TEX,
			Rect2(-sz * 0.5, -sz * 0.5, sz, sz),
			false,
			Color(1.0, 0.86, 0.58, alpha)
		)
		# Flash central rapide au démarrage de l'onde
		if t < 0.30:
			var flash_a := (1.0 - t / 0.30) * 0.52
			var flash_r := 26.0 + t * 44.0
			g.draw_texture_rect(MIST, Rect2(-flash_r, -flash_r, flash_r * 2.0, flash_r * 2.0), false, Color(1.0, 0.80, 0.38, flash_a))
		g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Étincelles incandescentes et braises soufflées par la vitesse du train
	for s in _overload_sparks:
		var t_s := clampf(float(s["age"]) / float(s["max_age"]), 0.0, 1.0)
		var life_a := sin(PI * pow(1.0 - t_s, 0.65))
		var p: Vector2 = s["pos"]
		var v: Vector2 = s["vel"]
		var sz_s := float(s["size"])
		if bool(s["ember"]):
			var r_e := sz_s * (1.2 + (1.0 - t_s) * 1.4)
			g.draw_texture_rect(MIST, Rect2(p - Vector2(r_e * 3.0, r_e * 3.0), Vector2(r_e * 6.0, r_e * 6.0)), false, Color(EMBER, life_a * 0.55))
			g.draw_circle(p, sz_s * 0.75, Color(WHITE_HOT, life_a * 0.9), true, -1, true)
		else:
			var tail := p - v.normalized() * (4.5 + 11.0 * (1.0 - t_s))
			g.draw_line(p, tail, Color(EMBER, life_a * 0.55), sz_s * 2.4, true)
			g.draw_line(p, tail, Color(GOLD, life_a * 0.9), sz_s * 1.15, true)
			g.draw_circle(p, sz_s * 0.65, Color(WHITE_HOT, life_a), true, -1, true)


func _draw_overload_turret(g: Node2D, anchor: Dictionary, index: int, intensity: float) -> void:
	var pos: Vector2 = anchor["pos"]
	var roof: Vector2 = anchor["roof"]
	var rot: float = float(anchor["rot"])
	var is_loco: bool = bool(anchor["is_loco"])
	var phase := float(index) * 1.93
	var pulse := 0.5 + 0.5 * sin(_anim_time * 9.5 + phase)
	var shimmer := 0.5 + 0.5 * sin(_anim_time * 18.0 + phase * 1.7)

	# 1. Halo thermique organique doux sous la tourelle (aucun rectangle plat)
	var hull_glow_w := 98.0 if is_loco else 86.0
	var hull_glow_h := 44.0 if is_loco else 38.0
	var hull_center := Vector2(pos.x, roof.y + (12.0 if is_loco else 10.0))
	g.draw_texture_rect(
		MIST,
		Rect2(hull_center - Vector2(hull_glow_w * 0.5, hull_glow_h * 0.5), Vector2(hull_glow_w, hull_glow_h)),
		false,
		Color(EMBER, (0.16 + 0.06 * pulse) * intensity)
	)
	if is_loco:
		# Incandescence supplémentaire de la chaudière et de la cheminée de la locomotive
		var boiler_pos := pos + Vector2(18.0, 12.0)
		g.draw_texture_rect(
			MIST,
			Rect2(boiler_pos - Vector2(32.0, 22.0), Vector2(64.0, 44.0)),
			false,
			Color(AMBER, (0.18 + 0.07 * shimmer) * intensity)
		)

	# 2. Couronne énergétique illustrée rotative encadrant la tourelle sans la masquer
	var corona_center := pos + Vector2(0.0, 1.5)
	var corona_sz := (64.0 if is_loco else 58.0) * (0.95 + 0.08 * pulse)
	var corona_rot := _anim_time * (1.55 if index % 2 == 0 else -1.45) + phase
	g.draw_set_transform(corona_center, corona_rot, Vector2.ONE)
	g.draw_texture_rect(
		OVERLOAD_CORONA_TEX,
		Rect2(-corona_sz * 0.5, -corona_sz * 0.5, corona_sz, corona_sz),
		false,
		Color(1.0, 0.84, 0.56, (0.42 + 0.12 * pulse) * intensity)
	)

	# 3. Contre-anneau plasma fin pour un léger relief rotatif autour de la culasse
	var inner_sz := corona_sz * 0.84
	g.draw_set_transform(corona_center, -corona_rot * 1.35 + 0.8, Vector2.ONE)
	g.draw_texture_rect(
		OVERLOAD_SURGE_TEX,
		Rect2(-inner_sz * 0.5, -inner_sz * 0.5, inner_sz, inner_sz),
		false,
		Color(1.0, 0.78, 0.36, (0.22 + 0.10 * shimmer) * intensity)
	)

	# 4. Lueur chaude discrète le long du canon surchauffé
	g.draw_set_transform(pos, rot, Vector2.ONE)
	g.draw_texture_rect(
		MIST,
		Rect2(-4.0, -9.0, 32.0, 18.0),
		false,
		Color(GOLD, (0.20 + 0.09 * shimmer) * intensity)
	)
	g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 5. Arcs électriques fins crépitant sur le pourtour de la couronne (silhouette de la tourelle nette)
	var tick := int(floor(_anim_time * 13.0)) + index * 37
	for k in range(2):
		var seed_k := tick * 17 + k * 53 + index * 11
		var ang0 := _hash_f(seed_k) * TAU
		var span := _hash_f(seed_k + 3) * 1.15 + 0.65
		var r0 := 15.0 + _hash_f(seed_k + 5) * 6.0
		var r1 := 21.0 + _hash_f(seed_k + 7) * 9.0
		var p0 := corona_center + Vector2.from_angle(ang0) * r0
		var p1 := corona_center + Vector2.from_angle(ang0 + span) * r1
		_draw_jagged_bolt(g, p0, p1, 5, 5.2, seed_k + 11, intensity * (0.58 + 0.24 * shimmer), k == 0)

	# Petit arc occasionnel qui remonte de l'affût vers la tourelle
	if (tick + index * 3) % 3 == 0:
		var seed_b := tick * 29 + index * 71
		var base_pt := roof + Vector2((_hash_f(seed_b) - 0.5) * 26.0, 4.0)
		var rim_pt := corona_center + Vector2((_hash_f(seed_b + 2) - 0.5) * 24.0, 6.0)
		_draw_jagged_bolt(g, base_pt, rim_pt, 4, 4.0, seed_b + 7, intensity * 0.56, false)


## Flux d'énergie courant entre les attelages de la locomotive et des wagons armés.
func _draw_overload_conduit_surges(g: Node2D, anchors: Array[Dictionary], intensity: float) -> void:
	if anchors.size() < 2:
		return
	# Déduplique par identifiant de véhicule pour relier uniquement les véhicules distincts.
	var vehicles: Array[Dictionary] = []
	var seen := {}
	for a in anchors:
		var vid := str(a.get("id", ""))
		if seen.has(vid):
			continue
		seen[vid] = true
		vehicles.append(a)
	if vehicles.size() < 2:
		return

	var tick := int(floor(_anim_time * 11.0))
	for i in range(vehicles.size() - 1):
		var r_front: Rect2 = vehicles[i]["rect"]
		var r_back: Rect2 = vehicles[i + 1]["rect"]
		if r_front.size == Vector2.ZERO or r_back.size == Vector2.ZERO:
			continue
		# Relie proprement l'espace d'attelage / bord de toiture entre deux véhicules consécutifs.
		var bridge_y := maxf(r_front.position.y, r_back.position.y) + 8.0
		var p_from := Vector2(r_front.position.x + 6.0, bridge_y)
		var p_to := Vector2(r_back.end.x - 6.0, bridge_y)
		if p_from.distance_to(p_to) > 170.0:
			continue
		# Impulsion lumineuse qui file de la locomotive vers les wagons arrière
		var wave_t := fposmod(_anim_time * 2.1 - float(i) * 0.28, 1.0)
		var pulse_pt := p_from.lerp(p_to, wave_t)
		var pulse_a := sin(wave_t * PI) * 0.55 * intensity
		g.draw_texture_rect(
			MIST,
			Rect2(pulse_pt - Vector2(18.0, 11.0), Vector2(36.0, 22.0)),
			false,
			Color(GOLD, pulse_a)
		)
		# Arc de transfert haute tension crépitant dans l'interstice entre véhicules
		if (tick + i * 5) % 2 == 0:
			_draw_jagged_bolt(g, p_from, p_to, 4, 4.2, tick * 19 + i * 41, intensity * 0.52, false)


func _draw_jagged_bolt(g: Node2D, p0: Vector2, p1: Vector2, segments: int, jitter: float, seed_val: int, alpha: float, with_branch: bool) -> void:
	if alpha <= 0.02 or p0.distance_squared_to(p1) < 9.0:
		return
	var dir := p1 - p0
	var normal := dir.normalized().orthogonal()
	var pts := PackedVector2Array()
	pts.append(p0)
	for s in range(1, segments):
		var frac := float(s) / float(segments)
		var taper := sin(frac * PI)
		var disp := (_hash_f(seed_val + s * 13) * 2.0 - 1.0) * jitter * taper
		pts.append(p0.lerp(p1, frac) + normal * disp)
	pts.append(p1)

	# 3 passes additives : halo orange, corps doré, cœur blanc incandescent
	g.draw_polyline(pts, Color(EMBER, alpha * 0.34), 3.8, true)
	g.draw_polyline(pts, Color(GOLD, alpha * 0.78), 1.5, true)
	g.draw_polyline(pts, Color(WHITE_HOT, alpha * 0.92), 0.75, true)

	if with_branch and pts.size() >= 4:
		var mid_idx := 1 + (absi(seed_val) % (pts.size() - 2))
		var b0 := pts[mid_idx]
		var side := 1.0 if (_hash_f(seed_val + 97) > 0.5) else -1.0
		var b_dir := (dir.normalized() * 0.45 + normal * side * 0.85).normalized()
		var b_len := dir.length() * (0.28 + _hash_f(seed_val + 101) * 0.22)
		var b_mid := b0 + b_dir * (b_len * 0.5) + normal * ((_hash_f(seed_val + 107) - 0.5) * jitter * 0.7)
		var b_end := b0 + b_dir * b_len
		var branch := PackedVector2Array([b0, b_mid, b_end])
		g.draw_polyline(branch, Color(EMBER, alpha * 0.26), 2.6, true)
		g.draw_polyline(branch, Color(GOLD, alpha * 0.66), 1.1, true)
		g.draw_polyline(branch, Color(WHITE_HOT, alpha * 0.78), 0.6, true)


func _hash_f(n: int) -> float:
	var x := sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floor(x)


func _draw_overactivation_on(target_id: String) -> void:
	var r := _entity_rect(target_id)
	if r.size == Vector2.ZERO:
		return
	var center := r.get_center()
	var pulse := 0.5 + 0.5 * sin(_anim_time * 6.5)
	var grow_r := r.grow(5.0 + pulse * 3.0)
	draw_rect(grow_r, Color(GOLD, 0.14 + pulse * 0.1), true)
	draw_rect(grow_r, Color(GOLD, 0.75 + pulse * 0.2), false, 2.2)
	# Petites flèches/étincelles ascendantes dorées.
	for i in range(4):
		var frac := fposmod(_anim_time * 1.15 + float(i) * 0.25, 1.0)
		var px := r.position.x + r.size.x * (0.2 + 0.2 * float(i))
		var py := r.end.y - frac * (r.size.y + 18.0)
		var a := sin(frac * PI) * 0.9
		draw_line(Vector2(px, py), Vector2(px, py - 8.0), Color(GOLD, a), 2.0, true)
		draw_line(Vector2(px, py - 8.0), Vector2(px - 3.5, py - 4.0), Color(1, 0.97, 0.8, a), 1.5, true)
		draw_line(Vector2(px, py - 8.0), Vector2(px + 3.5, py - 4.0), Color(1, 0.97, 0.8, a), 1.5, true)
	draw_arc(center, maxf(r.size.x, r.size.y) * 0.52, _anim_time * 2.2, _anim_time * 2.2 + PI * 0.65, 24, Color(GOLD, 0.55), 2.0, true)


func _draw_fortification_on(target_id: String) -> void:
	var r := _entity_rect(target_id)
	if r.size == Vector2.ZERO:
		return
	var center := r.get_center()
	var pulse := 0.5 + 0.5 * sin(_anim_time * 4.5)
	var shield_r := r.size.x * 0.58 + pulse * 2.5
	# Dôme de bouclier translucide cyan.
	draw_circle(center, shield_r * 0.92, Color(CYAN, 0.12 + pulse * 0.05))
	draw_arc(center, shield_r, -PI * 0.96, PI * 0.04, 36, Color(CYAN, 0.82), 3.0, true)
	draw_arc(center, shield_r, PI * 0.04, PI * 1.04, 36, Color(CYAN, 0.45), 2.0, true)
	draw_arc(center, shield_r - 3.5, -PI * 0.78, -PI * 0.22, 24, Color(0.85, 0.96, 1.0, 0.65), 1.8, true)


func _draw_production_on(target_id: String) -> void:
	var r := _entity_rect(target_id)
	if r.size == Vector2.ZERO:
		return
	var pulse := 0.5 + 0.5 * sin(_anim_time * 7.5)
	draw_rect(r.grow(2.0), Color(GOLD, 0.08 + pulse * 0.07), true)
	for i in range(3):
		var frac := fposmod(_anim_time * 0.9 + float(i) * 0.33, 1.0)
		var px := r.position.x + r.size.x * (0.28 + 0.22 * float(i))
		var py := r.position.y + 4.0 - frac * 24.0
		var a := (1.0 - frac) * 0.75
		draw_circle(Vector2(px, py), 2.6 + frac * 3.0, Color(GOLD, a * 0.45))
		draw_circle(Vector2(px, py), 1.6, Color(1.0, 0.94, 0.72, a))


func _draw_target_highlight(r: Rect2, compatible: bool) -> void:
	if r.size == Vector2.ZERO:
		return
	if compatible:
		var pulse := 0.5 + 0.5 * sin(_anim_time * 8.0)
		var gr := r.grow(4.0 + pulse * 3.0)
		draw_rect(gr, Color(GOLD, 0.14 + pulse * 0.14), true)
		draw_rect(gr, Color(GOLD, 0.85 + pulse * 0.15), false, 3.0)
		# Petits coins dorés de visée.
		var corner := 10.0
		for c in [
			[gr.position, Vector2(corner, 0), Vector2(0, corner)],
			[Vector2(gr.end.x, gr.position.y), Vector2(-corner, 0), Vector2(0, corner)],
			[Vector2(gr.position.x, gr.end.y), Vector2(corner, 0), Vector2(0, -corner)],
			[gr.end, Vector2(-corner, 0), Vector2(0, -corner)],
		]:
			draw_line(c[0], c[0] + c[1], Color(1, 0.97, 0.82), 3.0, true)
			draw_line(c[0], c[0] + c[2], Color(1, 0.97, 0.82), 3.0, true)
	else:
		# Légèrement assombri/neutre pour signaler l'incompatibilité.
		draw_rect(r, Color(0.05, 0.1, 0.12, 0.48), true)
