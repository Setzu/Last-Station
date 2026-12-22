class_name TargetReticle
extends Node2D
## Réticule de ciblage prioritaire suivant l'ennemi verrouillé.
## Animation de verrouillage initiale + pulsation continue indépendante de Engine.time_scale.
## Dessiné avec un cadre creux à fort contraste afin de rester parfaitement lisible
## de nuit et par mauvais temps sans masquer les barres de vie ni les projectiles.

const LOCK_DURATION := 0.22
const CRIMSON := Color("ff3b30")
const CRIMSON_BRIGHT := Color("ff7a6b")
const OUTLINE_DARK := Color("0a1116")

var target: Drone = null
var _clock := 0.0
var _lock_elapsed := 0.0
var _last_usec := 0


func _init() -> void:
	name = "TargetReticle"
	visible = false
	z_index = 4


func lock_on(enemy: Drone) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.can_be_targeted():
		clear()
		return
	target = enemy
	_lock_elapsed = 0.0
	_clock = 0.0
	_last_usec = Time.get_ticks_usec()
	visible = true
	queue_redraw()


func clear() -> void:
	target = null
	visible = false
	_lock_elapsed = 0.0
	queue_redraw()


func _process(_delta: float) -> void:
	if target == null:
		if visible:
			visible = false
		return
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.can_be_targeted():
		clear()
		return
	var now := Time.get_ticks_usec()
	var real_dt := 0.016
	if _last_usec > 0:
		real_dt = clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now
	_clock += real_dt
	_lock_elapsed = minf(LOCK_DURATION, _lock_elapsed + real_dt)
	queue_redraw()


func _draw() -> void:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion() or not target.can_be_targeted():
		return

	var center := to_local(target.global_position)
	var vsize: Vector2 = target.visual_size
	var is_boss := target.is_boss

	# Dimensions adaptées à l'ennemi (compact sur petit drone, ajusté sur boss).
	var base_rx := maxf(24.0, vsize.x * 0.5 + (10.0 if is_boss else 9.0))
	var base_ry := maxf(18.0, vsize.y * 0.5 + (8.0 if is_boss else 8.0))

	# Courbe de verrouillage rapide (resserrement vers la cible + légère impulsion).
	var lock_t := clampf(_lock_elapsed / LOCK_DURATION, 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - lock_t, 3.0)
	var snap_scale := lerpf(1.58, 1.0, ease_out)
	var pulse := sin(_clock * 4.6) * (2.2 if is_boss else 1.5) * ease_out

	var rx := base_rx * snap_scale + pulse
	var ry := base_ry * snap_scale + pulse
	var alpha := clampf(lerpf(0.35, 1.0, ease_out), 0.0, 1.0)

	var dark := Color(OUTLINE_DARK.r, OUTLINE_DARK.g, OUTLINE_DARK.b, 0.78 * alpha)
	var red := Color(CRIMSON.r, CRIMSON.g, CRIMSON.b, 0.96 * alpha)
	var hot := Color(CRIMSON_BRIGHT.r, CRIMSON_BRIGHT.g, CRIMSON_BRIGHT.b, (0.75 + 0.25 * sin(_clock * 6.0)) * alpha)

	# 1. Onde de verrouillage initiale elliptique qui épouse la silhouette de la cible.
	if lock_t < 1.0:
		var ring_alpha := (1.0 - lock_t) * 0.65
		var wave_scale := lerpf(1.38, 0.96, ease_out)
		var ring_pts := PackedVector2Array()
		for step in 41:
			var ang := float(step) * TAU / 40.0
			ring_pts.append(center + Vector2(cos(ang) * base_rx * wave_scale, sin(ang) * base_ry * wave_scale))
		draw_polyline(ring_pts, Color(CRIMSON_BRIGHT.r, CRIMSON_BRIGHT.g, CRIMSON_BRIGHT.b, ring_alpha), 2.4, true)

	# 2. Anneau tactique segmenté en lente rotation (garde le centre totalement libre).
	var arc_rx := rx * 0.92
	var arc_ry := ry * 0.92
	var rot := _clock * 0.55
	var seg_col := Color(CRIMSON.r, CRIMSON.g, CRIMSON.b, 0.36 * alpha)
	for s in 4:
		var a0 := rot + float(s) * (PI * 0.5) + 0.28
		var a1 := a0 + 0.78
		var pts := PackedVector2Array()
		for step in 9:
			var ang := lerpf(a0, a1, float(step) / 8.0)
			pts.append(center + Vector2(cos(ang) * arc_rx, sin(ang) * arc_ry))
		draw_polyline(pts, Color(OUTLINE_DARK.r, OUTLINE_DARK.g, OUTLINE_DARK.b, 0.35 * alpha), 3.2, true)
		draw_polyline(pts, seg_col, 1.6, true)

	# 3. Quatre équerres de visée aux coins (lisibles jour/nuit, n'obstruent pas la barre de vie).
	var arm_x := clampf(rx * 0.36, 9.0, 28.0)
	var arm_y := clampf(ry * 0.42, 8.0, 22.0)
	var thick := 3.4 if is_boss else 2.6
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := center + Vector2(sx * rx, sy * ry)
			var h_end := corner + Vector2(-sx * arm_x, 0.0)
			var v_end := corner + Vector2(0.0, -sy * arm_y)
			var poly := PackedVector2Array([h_end, corner, v_end])
			draw_polyline(poly, dark, thick + 2.4, true)
			draw_polyline(poly, red, thick, true)
			draw_circle(corner, thick * 0.52, hot, true, -1, true)

	# 4. Repères cardinaux latéraux et inférieur (haut laissé ouvert pour la barre de vie).
	var tick := 6.5 if is_boss else 4.5
	for sx in [-1.0, 1.0]:
		var p_in := center + Vector2(sx * (rx - 2.0), 0.0)
		var p_out := center + Vector2(sx * (rx + tick), 0.0)
		draw_line(p_in, p_out, dark, thick + 2.0, true)
		draw_line(p_in, p_out, hot, thick * 0.85, true)
	var b_in := center + Vector2(0.0, ry - 2.0)
	var b_out := center + Vector2(0.0, ry + tick)
	draw_line(b_in, b_out, dark, thick + 2.0, true)
	draw_line(b_in, b_out, hot, thick * 0.85, true)

	# 5. Sur un boss avec module exposé (ex. La Citadelle), petit losange discret sur le point visé.
	if is_boss and target.module_hp > 0:
		var aim := to_local(target.aim_point())
		if aim.distance_to(center) > 10.0:
			var d := 7.0 + sin(_clock * 6.5) * 1.2
			var diamond := PackedVector2Array([
				aim + Vector2(0.0, -d),
				aim + Vector2(d, 0.0),
				aim + Vector2(0.0, d),
				aim + Vector2(-d, 0.0),
				aim + Vector2(0.0, -d),
			])
			draw_polyline(diamond, dark, 3.6, true)
			draw_polyline(diamond, hot, 1.8, true)
