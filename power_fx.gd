class_name PowerFX
extends Node2D
## Couche légère d'effets visuels pour les pouvoirs actifs et le ciblage.
## Entièrement pilotée par le temps de simulation (_process(delta)), donc
## synchronisée avec la pause et les vitesses ×1/×2/×4.

const GOLD := Color("ffd65c")
const AMBER := Color("ff9f43")
const CYAN := Color("59c7ff")
const EMP_CYAN := Color("72e1ff")
const EMERALD := Color("6ee095")

var manager: PowerManager
var game: Node
var _anim_time := 0.0
var _emp_waves: Array[Dictionary] = []
var _repair_bursts: Array[Dictionary] = []
var _floating_texts: Array[Dictionary] = []


func _ready() -> void:
	z_index = 18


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


func clear_transient() -> void:
	_emp_waves.clear()
	_repair_bursts.clear()
	_floating_texts.clear()
	queue_redraw()


func _process(delta: float) -> void:
	_anim_time += delta
	for i in range(_emp_waves.size() - 1, -1, -1):
		_emp_waves[i]["age"] = float(_emp_waves[i]["age"]) + delta
		if float(_emp_waves[i]["age"]) >= float(_emp_waves[i]["max_age"]):
			_emp_waves.remove_at(i)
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

	# 1) Effets persistants sur les entités (uniquement en trajet).
	if not in_station:
		var overload_active := manager.is_active("overload")
		var prod_active := manager.is_active("intensive_production")
		var overact_active := manager.is_active("overactivation")
		var overact_target := manager.get_active_target("overactivation") if overact_active else ""
		var fort_active := manager.is_active("fortification")
		var fort_target := manager.get_active_target("fortification") if fort_active else ""

		if overload_active:
			_draw_overload_on(PowerManager.LOCOMOTIVE_TARGET_ID)
			for w in game.get("wagons"):
				if not w.is_destroyed() and (w.turret_stats != null or w.second_turret_stats != null):
					_draw_overload_on(w.id)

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

	# 3) Ondes électromagnétiques et flashs d'activation.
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


func _draw_overload_on(target_id: String) -> void:
	var r := _entity_rect(target_id)
	if r.size == Vector2.ZERO:
		return
	var pulse := 0.5 + 0.5 * sin(_anim_time * 14.0)
	draw_rect(r.grow(2.0), Color(AMBER, 0.08 + pulse * 0.09), true)
	# Petits arcs électriques ambre sur le toit (zone tourelle).
	var cx := r.position.x + r.size.x * 0.5
	var top_y := r.position.y + 2.0
	for i in range(2):
		var phase := _anim_time * 16.0 + float(i) * 3.1
		var x0 := cx + sin(phase) * (r.size.x * 0.28)
		var x1 := x0 + cos(phase * 1.7) * 14.0
		var y1 := top_y - 6.0 - absf(sin(phase * 2.1)) * 10.0
		draw_line(Vector2(x0, top_y), Vector2(x1, y1), Color(AMBER, 0.78), 2.0, true)
		draw_circle(Vector2(x1, y1), 1.8, Color(1.0, 0.96, 0.8, 0.85))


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
