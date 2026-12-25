class_name ExplosiveBarrel
extends Node2D
## Rendu et effets visuels d'un groupe de tonneaux explosifs sur le plan 2 (Terrain).
## Aucune logique métier de dégâts : contrôlé par GroundAmbushManager.

enum VisualState { INTACT, PREPARING, DISARMED, EXPLODED }

const SHEET := preload("res://assets/sprites/explosive_barrels.png")
const EXPLOSION_SHEET := preload("res://assets/vfx/barrel_explosion.png")
const FRAME_SIZE := Vector2(256.0, 256.0)
const DRAW_SIZE := GroundAmbushConfig.BARREL_DRAW_SIZE

var state: int = VisualState.INTACT
var hovered: bool = false
var danger_ratio: float = 0.0
var _clock: float = 0.0
var _click_flash: float = 0.0
var _explosion_elapsed: float = -1.0
var _debris_particles: Array[Dictionary] = []
var _smoke_particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func set_visual_state(new_state: int, new_danger_ratio: float = 0.0) -> void:
	var prev := state
	state = new_state
	danger_ratio = clampf(new_danger_ratio, 0.0, 1.0)
	if state == VisualState.EXPLODED and prev != VisualState.EXPLODED:
		_trigger_explosion_vfx()
	queue_redraw()


func trigger_click_feedback() -> void:
	_click_flash = 0.24
	queue_redraw()


func set_hovered(value: bool) -> void:
	if hovered != value:
		hovered = value
		queue_redraw()


func is_clickable() -> bool:
	return state == VisualState.INTACT or state == VisualState.PREPARING


func get_hit_rect_world() -> Rect2:
	var sz := GroundAmbushConfig.BARREL_HIT_SIZE
	return Rect2(global_position + Vector2(-sz.x * 0.5, -sz.y + 8.0), sz)


func tick_visual(delta: float, real_dt: float) -> void:
	_clock += real_dt
	if _click_flash > 0.0:
		_click_flash = maxf(0.0, _click_flash - real_dt)
	if _explosion_elapsed >= 0.0:
		_explosion_elapsed += delta
		if _explosion_elapsed > GroundAmbushConfig.EXPLOSION_VFX_DURATION:
			_explosion_elapsed = -1.0
	for i in range(_debris_particles.size() - 1, -1, -1):
		var p: Dictionary = _debris_particles[i]
		p.life -= delta
		if p.life <= 0.0:
			_debris_particles.remove_at(i)
			continue
		var v: Vector2 = p.v
		v.y += 380.0 * delta
		p.v = v
		p.pos = p.pos + v * delta
		p.rot = float(p.rot) + float(p.spin) * delta
	for i in range(_smoke_particles.size() - 1, -1, -1):
		var s: Dictionary = _smoke_particles[i]
		s.life -= delta
		if s.life <= 0.0:
			_smoke_particles.remove_at(i)
			continue
		s.pos = s.pos + s.v * delta
	queue_redraw()


func get_light() -> Vector4:
	if _explosion_elapsed >= 0.0:
		var t := 1.0 - clampf(_explosion_elapsed / GroundAmbushConfig.EXPLOSION_VFX_DURATION, 0.0, 1.0)
		return Vector4(global_position.x, global_position.y - 26.0, 165.0, 1.55 * t)
	if state == VisualState.PREPARING:
		var pulse := 0.85 + 0.30 * sin(_clock * 14.0)
		return Vector4(global_position.x, global_position.y - 30.0, 108.0 * pulse, 1.15)
	if state == VisualState.INTACT:
		var shimmer := 0.72 + 0.16 * sin(_clock * 6.5)
		return Vector4(global_position.x, global_position.y - 32.0, 76.0, shimmer)
	return Vector4.ZERO


func _trigger_explosion_vfx() -> void:
	_explosion_elapsed = 0.0
	_debris_particles.clear()
	_smoke_particles.clear()
	for i in 14:
		var ang := _rng.randf_range(-PI * 0.92, -PI * 0.08)
		var spd := _rng.randf_range(95.0, 250.0)
		var is_wood := (i % 3 != 0)
		_debris_particles.append({
			"pos": Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-34.0, -8.0)),
			"v": Vector2.from_angle(ang) * spd,
			"size": Vector2(_rng.randf_range(5.0, 10.0), _rng.randf_range(2.5, 4.5)),
			"rot": _rng.randf_range(0.0, TAU),
			"spin": _rng.randf_range(-10.0, 10.0),
			"color": Color("8e2b1d") if is_wood else Color("545860"),
			"life": _rng.randf_range(0.38, 0.78),
			"max": 0.78,
		})
	for i in 10:
		_smoke_particles.append({
			"pos": Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-36.0, -10.0)),
			"v": Vector2(_rng.randf_range(-42.0, 28.0), _rng.randf_range(-74.0, -34.0)),
			"r": _rng.randf_range(9.0, 18.0),
			"life": _rng.randf_range(0.45, 0.95),
			"max": 0.95,
		})


func _draw() -> void:
	# Ombre portée ancrée au sol (évite toute sensation de flottement).
	var shadow_w := 30.0 if state != VisualState.EXPLODED else 34.0
	draw_set_transform(Vector2(0.0, -2.0), 0.0, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, shadow_w, Color(0.05, 0.04, 0.03, 0.42))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Retour visuel au survol / menace imminente (lisible même de nuit ou par tempête).
	if is_clickable():
		if state == VisualState.PREPARING:
			var pulse := 0.5 + 0.5 * sin(_clock * 15.0)
			var ring_r := 30.0 + pulse * 8.0 + danger_ratio * 5.0
			draw_arc(Vector2(0.0, -26.0), ring_r, 0.0, TAU, 32, Color(1.0, 0.34, 0.16, 0.48 + 0.38 * pulse), 2.8, true)
			draw_arc(Vector2(0.0, -26.0), ring_r - 6.0, 0.0, TAU, 28, Color(1.0, 0.84, 0.28, 0.34 + 0.32 * pulse), 1.8, true)
		if hovered:
			var h_pulse := 0.82 + 0.18 * sin(_clock * 8.0)
			draw_arc(Vector2(0.0, -26.0), 33.0, 0.0, TAU, 32, Color(1.0, 0.88, 0.42, 0.82 * h_pulse), 2.4, true)

	# Sprite principal (frame 0 = intact / désarmé, frame 1 = débris carbonisés).
	var frame_idx := 1 if state == VisualState.EXPLODED else 0
	var src := Rect2(Vector2(float(frame_idx) * FRAME_SIZE.x, 0.0), FRAME_SIZE)
	var shake := Vector2.ZERO
	if state == VisualState.PREPARING:
		var amp := 1.0 + danger_ratio * 2.0
		shake = Vector2(sin(_clock * 46.0) * amp, cos(_clock * 39.0) * amp * 0.4)
	var dst := Rect2(Vector2(-DRAW_SIZE.x * 0.5, -DRAW_SIZE.y + 6.0) + shake, DRAW_SIZE)
	var tint := Color.WHITE
	if state == VisualState.DISARMED:
		tint = Color(0.66, 0.68, 0.72, 0.90)
	elif state == VisualState.PREPARING:
		var glow := 0.5 + 0.5 * sin(_clock * 16.0)
		tint = Color.WHITE.lerp(Color(1.22, 0.92, 0.78, 1.0), 0.35 + 0.45 * glow)
	elif hovered and is_clickable():
		tint = Color(1.14, 1.10, 1.02, 1.0)
	if _click_flash > 0.0:
		tint = tint.lerp(Color(1.4, 1.32, 1.0, 1.0), clampf(_click_flash / 0.24, 0.0, 1.0))
	draw_texture_rect_region(SHEET, dst, src, tint)

	# Étincelles de mèche allumée (intact = discret, préparation = vif et lisible).
	if is_clickable():
		var fuse_tip := Vector2(11.0, -56.0) + shake
		var spark_scale := 1.55 if state == VisualState.PREPARING else 0.90
		var flick := 0.7 + 0.3 * sin(_clock * 28.0)
		draw_circle(fuse_tip, 5.5 * spark_scale * flick, Color(1.0, 0.48, 0.12, 0.55))
		draw_circle(fuse_tip, 3.0 * spark_scale * flick, Color(1.0, 0.92, 0.52, 0.95))
		var spark_count := 6 if state == VisualState.PREPARING else 3
		for i in spark_count:
			var ang := _clock * 9.0 + float(i) * TAU / float(spark_count)
			var r1 := 3.5 * spark_scale
			var r2 := (8.0 + 4.0 * sin(_clock * 22.0 + float(i))) * spark_scale
			draw_line(fuse_tip + Vector2.from_angle(ang) * r1, fuse_tip + Vector2.from_angle(ang) * r2, Color(1.0, 0.85, 0.36, 0.88), 1.5, true)

	# Fumée post-explosion & projection de débris.
	for s in _smoke_particles:
		var t := clampf(float(s.life) / float(s.max), 0.0, 1.0)
		var r := float(s.r) * (1.0 + (1.0 - t) * 1.15)
		draw_circle(s.pos, r, Color(0.24, 0.22, 0.21, t * 0.46))
	for p in _debris_particles:
		var t := clampf(float(p.life) / float(p.max), 0.0, 1.0)
		var col: Color = p.color
		col.a = clampf(t * 1.35, 0.0, 1.0)
		draw_set_transform(p.pos, float(p.rot), Vector2.ONE)
		draw_rect(Rect2(-p.size * 0.5, p.size), col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Animation sprite d'explosion (4 frames sur barrel_explosion.png).
	if _explosion_elapsed >= 0.0:
		var prog := clampf(_explosion_elapsed / GroundAmbushConfig.EXPLOSION_VFX_DURATION, 0.0, 0.999)
		var ef := clampi(int(prog * 4.0), 0, 3)
		var exp_src := Rect2(Vector2(float(ef) * 256.0, 0.0), Vector2(256.0, 256.0))
		var exp_scale := 1.05 + prog * 0.42
		var exp_sz := Vector2(148.0, 148.0) * exp_scale
		var exp_dst := Rect2(Vector2(-exp_sz.x * 0.5, -exp_sz.y * 0.68), exp_sz)
		var alpha := 1.0 - smoothstep(0.68, 1.0, prog)
		draw_texture_rect_region(EXPLOSION_SHEET, exp_dst, exp_src, Color(1.0, 1.0, 1.0, alpha))

	# Onde brève de confirmation au clic.
	if _click_flash > 0.0:
		var cf := 1.0 - clampf(_click_flash / 0.24, 0.0, 1.0)
		draw_arc(Vector2(0.0, -26.0), 22.0 + cf * 24.0, 0.0, TAU, 28, Color(1.0, 0.90, 0.45, (1.0 - cf) * 0.9), 2.5, true)
