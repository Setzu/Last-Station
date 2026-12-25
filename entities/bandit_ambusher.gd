class_name BanditAmbusher
extends Node2D
## Rendu et animation d'un bandit sur le plan 1 (Foreground).
## États : Attente, Préparation, Déclenchement, Post-explosion (attente immobile) et Neutralisation.

enum State { WAITING, PREPARING, DETONATING, DONE, NEUTRALIZED }

const SHEET := preload("res://assets/sprites/bandit_ambusher.png")
const FRAME_SIZE := Vector2(256.0, 256.0)
const DRAW_SIZE := GroundAmbushConfig.BANDIT_DRAW_SIZE

var state: int = State.WAITING
var hovered: bool = false
var danger_ratio: float = 0.0
var _clock: float = 0.0
var _click_flash: float = 0.0


func set_state(new_state: int, new_danger_ratio: float = 0.0) -> void:
	state = new_state
	danger_ratio = clampf(new_danger_ratio, 0.0, 1.0)
	queue_redraw()


func trigger_click_feedback() -> void:
	_click_flash = 0.28
	queue_redraw()


func set_hovered(value: bool) -> void:
	if hovered != value:
		hovered = value
		queue_redraw()


func is_clickable() -> bool:
	return state == State.WAITING or state == State.PREPARING


func get_hit_rect_world() -> Rect2:
	var sz := GroundAmbushConfig.BANDIT_HIT_SIZE
	return Rect2(global_position + Vector2(-sz.x * 0.5, -sz.y + 10.0), sz)


func tick_visual(_delta: float, real_dt: float) -> void:
	_clock += real_dt
	if _click_flash > 0.0:
		_click_flash = maxf(0.0, _click_flash - real_dt)
	queue_redraw()


func get_light() -> Vector4:
	if state == State.PREPARING:
		var pulse := 0.88 + 0.28 * sin(_clock * 14.0)
		return Vector4(global_position.x, global_position.y - 44.0, 96.0 * pulse, 1.05)
	if state == State.DETONATING:
		return Vector4(global_position.x - 16.0, global_position.y - 30.0, 115.0, 1.35)
	if state == State.WAITING:
		return Vector4(global_position.x, global_position.y - 44.0, 74.0, 0.78)
	return Vector4.ZERO


func _draw() -> void:
	# Ombre d'ancrage au sol.
	var shadow_r := 32.0 if state == State.NEUTRALIZED else 26.0
	draw_set_transform(Vector2(0.0, -2.0), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, shadow_r, Color(0.05, 0.04, 0.03, 0.46))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Halo de menace imminente / survol (clairement lisible même de nuit ou par tempête).
	if state == State.PREPARING:
		var pulse := 0.5 + 0.5 * sin(_clock * 15.0)
		var ring_r := 38.0 + pulse * 7.0
		draw_arc(Vector2(0.0, -40.0), ring_r, 0.0, TAU, 32, Color(1.0, 0.36, 0.18, 0.46 + 0.36 * pulse), 2.8, true)
		# Symbole d'alerte visuel (point d'exclamation discret sans texte).
		var badge_pos := Vector2(0.0, -90.0 - pulse * 4.0)
		draw_circle(badge_pos, 10.5, Color(0.14, 0.08, 0.06, 0.88))
		draw_arc(badge_pos, 10.5, 0.0, TAU, 20, Color(1.0, 0.68, 0.22, 0.95), 2.0, true)
		draw_line(badge_pos + Vector2(0.0, -5.5), badge_pos + Vector2(0.0, 1.5), Color(1.0, 0.86, 0.32, 1.0), 2.6, true)
		draw_circle(badge_pos + Vector2(0.0, 5.2), 1.6, Color(1.0, 0.86, 0.32, 1.0))
	elif hovered and is_clickable():
		var h_pulse := 0.82 + 0.18 * sin(_clock * 8.0)
		draw_arc(Vector2(0.0, -40.0), 40.0, 0.0, TAU, 32, Color(1.0, 0.88, 0.42, 0.84 * h_pulse), 2.4, true)

	# Micro-animation dynamique selon l'état (attente immobile au sol après explosion).
	var offset := Vector2.ZERO
	var scale_mod := Vector2.ONE
	var frame_idx := 0
	match state:
		State.WAITING, State.DONE:
			frame_idx = 0
			scale_mod.y = 1.0 + 0.02 * sin(_clock * 3.8)
		State.PREPARING:
			frame_idx = 1
			var tense := 1.0 + danger_ratio * 1.4
			offset = Vector2(sin(_clock * 44.0) * tense, -absf(sin(_clock * 14.0)) * 2.2)
		State.DETONATING:
			frame_idx = 2
			offset = Vector2(-2.0, 3.0)
			scale_mod = Vector2(1.04, 0.95)
		State.NEUTRALIZED:
			frame_idx = 4
			offset = Vector2(sin(_clock * 5.0) * 1.0, 0.0)

	var src := Rect2(Vector2(float(frame_idx) * FRAME_SIZE.x, 0.0), FRAME_SIZE)
	var sz := Vector2(DRAW_SIZE.x * scale_mod.x, DRAW_SIZE.y * scale_mod.y)
	var dst := Rect2(Vector2(-sz.x * 0.5, -sz.y + 8.0) + offset, sz)
	var tint := Color.WHITE
	if state == State.PREPARING:
		var glow := 0.5 + 0.5 * sin(_clock * 15.0)
		tint = Color.WHITE.lerp(Color(1.16, 0.98, 0.86, 1.0), 0.25 + 0.35 * glow)
	elif hovered and is_clickable():
		tint = Color(1.14, 1.10, 1.02, 1.0)
	if _click_flash > 0.0:
		tint = tint.lerp(Color(1.38, 1.32, 1.0, 1.0), clampf(_click_flash / 0.28, 0.0, 1.0))

	draw_texture_rect_region(SHEET, dst, src, tint)

	# Petites étoiles dorées tournoyantes au-dessus du bandit neutralisé (comique, non gore).
	if state == State.NEUTRALIZED:
		var orbit_center := Vector2(2.0, -70.0)
		for i in 3:
			var ang := _clock * 4.4 + float(i) * TAU / 3.0
			var sp := orbit_center + Vector2(cos(ang) * 15.0, sin(ang) * 5.5)
			draw_circle(sp, 3.0, Color(1.0, 0.88, 0.34, 0.95))
			draw_circle(sp, 1.4, Color(1.0, 0.98, 0.84, 1.0))

	# Onde de confirmation lors d'une neutralisation réussie.
	if _click_flash > 0.0:
		var cf := 1.0 - clampf(_click_flash / 0.28, 0.0, 1.0)
		draw_arc(Vector2(0.0, -40.0), 24.0 + cf * 28.0, 0.0, TAU, 28, Color(0.54, 0.96, 0.62, (1.0 - cf) * 0.92), 2.8, true)
