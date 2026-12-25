class_name GroundAmbushManager
extends Node
## Gestionnaire logique des embuscades terrestres (tonneaux explosifs + bandits).
## Sépare intégralement la logique gameplay (coordonnées canoniques, états, planification,
## déclenchements, interactions) du rendu réparti sur les deux plans de parallax.

signal explosion_triggered(barrel_world_pos: Vector2, damage: int, blast_radius: float, caused_by_player: bool)
signal bandit_neutralized(bandit_world_pos: Vector2)

const Cfg := preload("res://game/ground_ambush_config.gd")

var barrel_layer: Node2D
var bandit_layer: Node2D

var _units: Array[Dictionary] = []
var _scheduled_times: Array[float] = []
var _trip_elapsed: float = 0.0
var _trip_duration: float = 0.0
var _depth: int = 1
var _difficulty: int = 1
var _is_survival: bool = false
var _is_boss: bool = false
var _trip_event: String = ""
var _boss_trigger_elapsed: float = -1.0
var _active_trip: bool = false
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func setup_layers(p_barrel_layer: Node2D, p_bandit_layer: Node2D) -> void:
	barrel_layer = p_barrel_layer
	bandit_layer = p_bandit_layer


func start_trip(
	depth: int,
	duration: float,
	difficulty: int,
	is_survival: bool,
	is_boss: bool,
	trip_event: String,
	boss_trigger_remaining: float = -1.0
) -> void:
	clear_all()
	_depth = depth
	_trip_duration = duration
	_trip_elapsed = 0.0
	_difficulty = difficulty
	_is_survival = is_survival
	_is_boss = is_boss
	_trip_event = trip_event
	_boss_trigger_elapsed = (duration - boss_trigger_remaining) if (is_boss and boss_trigger_remaining > 0.0) else -1.0
	_active_trip = true
	_plan_spawns()


func clear_all() -> void:
	_active_trip = false
	_scheduled_times.clear()
	for u in _units:
		var b: Node = u.get("barrel")
		var d: Node = u.get("bandit")
		if is_instance_valid(b):
			b.queue_free()
		if is_instance_valid(d):
			d.queue_free()
	_units.clear()


func active_count() -> int:
	return _units.size()


func scheduled_count() -> int:
	return _scheduled_times.size()


func get_active_units_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u in _units:
		var barrel: ExplosiveBarrel = u.barrel
		var bandit: BanditAmbusher = u.bandit
		out.append({
			"id": u.id,
			"state": u.state,
			"rail_dist": u.rail_dist,
			"encounter_x": u.encounter_x,
			"exploded": u.exploded,
			"barrel_x": barrel.position.x if is_instance_valid(barrel) else -9999.0,
			"barrel_y": barrel.position.y if is_instance_valid(barrel) else -9999.0,
			"bandit_x": bandit.position.x if is_instance_valid(bandit) else -9999.0,
			"bandit_y": bandit.position.y if is_instance_valid(bandit) else -9999.0,
		})
	return out


func _plan_spawns() -> void:
	_scheduled_times.clear()
	var max_count := Cfg.max_threats_for_trip(_depth, _is_boss, _trip_event)
	if max_count <= 0:
		return
	var usable_start := Cfg.START_SAFE_MARGIN_SEC
	var usable_end := _trip_duration - Cfg.END_SAFE_MARGIN_SEC
	if usable_end <= usable_start + 3.0:
		return

	var base_chance := Cfg.spawn_chance_for_trip(_depth, _is_boss, _trip_event, _is_survival)
	var planned: Array[float] = []
	for slot in max_count:
		var slot_chance := base_chance * pow(0.68, float(slot))
		if _rng.randf() > slot_chance:
			continue
		for _attempt in 16:
			var t := _rng.randf_range(usable_start, usable_end)
			if _boss_trigger_elapsed > 0.0 and absf(t - _boss_trigger_elapsed) < Cfg.BOSS_ENTRY_BUFFER_SEC:
				continue
			var too_close := false
			for prev_t in planned:
				if absf(t - prev_t) < Cfg.MIN_SPACING_SEC:
					too_close = true
					break
			if not too_close:
				planned.append(t)
				break
	planned.sort()
	_scheduled_times = planned


func spawn_ambush_now(loco_center_x: float, tail_center_x: float, forced_encounter_x: float = -1.0) -> Dictionary:
	if not is_instance_valid(barrel_layer) or not is_instance_valid(bandit_layer):
		return {}
	var encounter_x := forced_encounter_x if forced_encounter_x > 0.0 else Cfg.compute_encounter_x(loco_center_x, tail_center_x)
	var start_rail_dist := (Cfg.SPAWN_EDGE_X - encounter_x) / Cfg.TERRAIN_SPEED

	var barrel := ExplosiveBarrel.new()
	barrel.name = "ExplosiveBarrel_%d" % _next_id
	barrel.position = Vector2(encounter_x + Cfg.TERRAIN_SPEED * start_rail_dist, Cfg.BARREL_GROUND_Y)
	barrel_layer.add_child(barrel)

	var bandit := BanditAmbusher.new()
	bandit.name = "BanditAmbusher_%d" % _next_id
	bandit.position = Vector2((encounter_x + Cfg.BANDIT_ENCOUNTER_OFFSET_X) + Cfg.FOREGROUND_SPEED * start_rail_dist, Cfg.BANDIT_GROUND_Y)
	bandit_layer.add_child(bandit)

	var unit := {
		"id": _next_id,
		"barrel": barrel,
		"bandit": bandit,
		"encounter_x": encounter_x,
		"rail_dist": start_rail_dist,
		"state": BanditAmbusher.State.WAITING,
		"exploded": false,
		"detonate_timer": 0.0,
	}
	_next_id += 1
	_units.append(unit)
	return unit


func advance(
	pixels: float,
	delta: float,
	time_left: float,
	loco_center_x: float,
	tail_center_x: float,
	allow_spawns: bool = true
) -> void:
	if not _active_trip:
		return
	_trip_elapsed += delta
	var scale := maxf(0.25, Engine.time_scale)
	var real_dt := delta / scale

	# Déclenchement des embuscades planifiées (jamais en gare, en approche gare ou lors d'un arrêt).
	if allow_spawns and pixels > 0.001 and time_left > Cfg.END_SAFE_MARGIN_SEC:
		while not _scheduled_times.is_empty() and _trip_elapsed >= _scheduled_times[0]:
			_scheduled_times.pop_front()
			spawn_ambush_now(loco_center_x, tail_center_x)

	var prepare_dist := Cfg.prepare_distance_pixels(scale)

	for i in range(_units.size() - 1, -1, -1):
		var u: Dictionary = _units[i]
		var barrel: ExplosiveBarrel = u.barrel
		var bandit: BanditAmbusher = u.bandit
		if not is_instance_valid(barrel) or not is_instance_valid(bandit):
			_units.remove_at(i)
			continue

		u.rail_dist = float(u.rail_dist) - pixels
		var rdist: float = float(u.rail_dist)
		var enc_x: float = float(u.encounter_x)

		# Position exacte synchronisée sur les deux plans de parallax (0.68 et 1.00).
		barrel.position.x = enc_x + Cfg.TERRAIN_SPEED * rdist
		barrel.position.y = Cfg.BARREL_GROUND_Y

		var st: int = int(u.state)
		bandit.position.x = (enc_x + Cfg.BANDIT_ENCOUNTER_OFFSET_X) + Cfg.FOREGROUND_SPEED * rdist
		bandit.position.y = Cfg.BANDIT_GROUND_Y

		# Machine à états logique du binôme bandit + tonneau.
		match st:
			BanditAmbusher.State.WAITING:
				if rdist <= prepare_dist and bandit.position.x <= 1265.0:
					u.state = BanditAmbusher.State.PREPARING
					var ratio := clampf(1.0 - rdist / maxf(1.0, prepare_dist), 0.0, 1.0)
					bandit.set_state(BanditAmbusher.State.PREPARING, ratio)
					barrel.set_visual_state(ExplosiveBarrel.VisualState.PREPARING, ratio)
			BanditAmbusher.State.PREPARING:
				var ratio := clampf(1.0 - rdist / maxf(1.0, prepare_dist), 0.0, 1.0)
				bandit.set_state(BanditAmbusher.State.PREPARING, ratio)
				barrel.set_visual_state(ExplosiveBarrel.VisualState.PREPARING, ratio)
				if rdist <= 0.0:
					u.state = BanditAmbusher.State.DETONATING
					u.detonate_timer = Cfg.DETONATE_HOLD_SIM
					bandit.set_state(BanditAmbusher.State.DETONATING, 1.0)
					_detonate_unit(u, false)
			BanditAmbusher.State.DETONATING:
				u.detonate_timer = float(u.detonate_timer) - delta
				if float(u.detonate_timer) <= 0.0:
					u.state = BanditAmbusher.State.DONE
					bandit.set_hovered(false)
					bandit.set_state(BanditAmbusher.State.DONE, 0.0)
			BanditAmbusher.State.DONE, BanditAmbusher.State.NEUTRALIZED:
				pass

		barrel.tick_visual(delta, real_dt)
		bandit.tick_visual(delta, real_dt)

		# Nettoyage propre dès que les deux éléments sont sortis de l'écran.
		var barrel_gone := barrel.position.x < Cfg.DESPAWN_LEFT_X
		var bandit_gone := (not bandit.visible) or bandit.position.x < Cfg.DESPAWN_LEFT_X
		if barrel_gone and bandit_gone:
			barrel.queue_free()
			bandit.queue_free()
			_units.remove_at(i)


func _detonate_unit(u: Dictionary, caused_by_player: bool) -> void:
	if bool(u.exploded):
		return
	u.exploded = true
	var barrel: ExplosiveBarrel = u.barrel
	if is_instance_valid(barrel):
		barrel.set_visual_state(ExplosiveBarrel.VisualState.EXPLODED, 0.0)
		var dmg := Cfg.explosion_damage(_depth, _difficulty, _is_survival)
		explosion_triggered.emit(barrel.global_position, dmg, Cfg.BLAST_RADIUS, caused_by_player)


func try_interact(world_pos: Vector2) -> bool:
	if not _active_trip or _units.is_empty():
		return false
	# 1. Priorité au bandit (premier plan, plus proche de la caméra).
	for u in _units:
		var bandit: BanditAmbusher = u.bandit
		if is_instance_valid(bandit) and bandit.visible and bandit.is_clickable():
			if bandit.position.x > -30.0 and bandit.position.x < 1305.0 and bandit.get_hit_rect_world().has_point(world_pos):
				_neutralize_bandit(u)
				return true
	# 2. Puis tonneau explosif (second plan).
	for u in _units:
		var barrel: ExplosiveBarrel = u.barrel
		if is_instance_valid(barrel) and barrel.visible and barrel.is_clickable():
			if barrel.position.x > -30.0 and barrel.position.x < 1305.0 and barrel.get_hit_rect_world().has_point(world_pos):
				_detonate_barrel_by_player(u)
				return true
	return false


func _neutralize_bandit(u: Dictionary) -> void:
	u.state = BanditAmbusher.State.NEUTRALIZED
	var bandit: BanditAmbusher = u.bandit
	var barrel: ExplosiveBarrel = u.barrel
	if is_instance_valid(bandit):
		bandit.set_hovered(false)
		bandit.set_state(BanditAmbusher.State.NEUTRALIZED, 0.0)
		bandit.trigger_click_feedback()
		bandit_neutralized.emit(bandit.global_position)
	if is_instance_valid(barrel) and not bool(u.exploded):
		barrel.set_hovered(false)
		barrel.set_visual_state(ExplosiveBarrel.VisualState.DISARMED, 0.0)


func _detonate_barrel_by_player(u: Dictionary) -> void:
	var barrel: ExplosiveBarrel = u.barrel
	var bandit: BanditAmbusher = u.bandit
	if is_instance_valid(barrel):
		barrel.set_hovered(false)
		barrel.trigger_click_feedback()
	_detonate_unit(u, true)
	if is_instance_valid(bandit) and int(u.state) != BanditAmbusher.State.NEUTRALIZED:
		u.state = BanditAmbusher.State.DONE
		bandit.set_hovered(false)
		bandit.set_state(BanditAmbusher.State.DONE, 0.0)


func update_hover(world_pos: Vector2, allow_hover: bool) -> bool:
	var any_hover := false
	for u in _units:
		var bandit: BanditAmbusher = u.bandit
		var barrel: ExplosiveBarrel = u.barrel
		var b_hit := false
		var t_hit := false
		if allow_hover and _active_trip and not any_hover:
			if is_instance_valid(bandit) and bandit.visible and bandit.is_clickable() and bandit.position.x > -30.0 and bandit.position.x < 1305.0:
				if bandit.get_hit_rect_world().has_point(world_pos):
					b_hit = true
					any_hover = true
			if not b_hit and is_instance_valid(barrel) and barrel.visible and barrel.is_clickable() and barrel.position.x > -30.0 and barrel.position.x < 1305.0:
				if barrel.get_hit_rect_world().has_point(world_pos):
					t_hit = true
					any_hover = true
		if is_instance_valid(bandit):
			bandit.set_hovered(b_hit)
		if is_instance_valid(barrel):
			barrel.set_hovered(t_hit)
	return any_hover


func get_lights() -> PackedVector4Array:
	var out := PackedVector4Array()
	if not _active_trip:
		return out
	for u in _units:
		var barrel: ExplosiveBarrel = u.barrel
		if is_instance_valid(barrel) and barrel.visible:
			var bl := barrel.get_light()
			if bl.z > 0.0:
				out.append(bl)
		var bandit: BanditAmbusher = u.bandit
		if is_instance_valid(bandit) and bandit.visible:
			var dl := bandit.get_light()
			if dl.z > 0.0:
				out.append(dl)
	return out
