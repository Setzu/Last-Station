extends Node2D
## Effets purement visuels dans le repère du monde ; aucune collision ni statistique.
## Un seul nœud, un budget borné et un générateur aléatoire indépendant du gameplay.

const MAX_PARTICLES := 850
const SOOT := preload("res://assets/environment/soft_mist.tres")
const SMOKE_STYLE := 4
var _soot_delay := 0.0
var _spark_delay := 0.0
const MAX_MARKS := 120
const MAX_LIGHTS := 18

const GOLD := Color("ffcb69")
const BLUE := Color("8aeaff")
const VIOLET := Color("b8a2ff")
const GREEN := Color("a5e88b")
const FIRE := Color("ff7739")
var particles: Array[Dictionary] = []
var marks: Array[Dictionary] = []
var flashes: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var shake_enabled := true
var shake_offset := Vector2.ZERO
var shake_amount := 0.0
var damage_clock := 0.0
var salvo_points := PackedVector2Array()
var salvo_ratio := 0.0
var salvo_color := FIRE

func show_salvo(points: PackedVector2Array, ratio: float, phase: int) -> void:
	salvo_points = points
	salvo_ratio = ratio
	salvo_color = [GOLD, VIOLET, Color("ff6650")][phase]
	queue_redraw()

func _ready() -> void:
	add_to_group("combat_fx")
	rng.randomize()
	set_shake_enabled(AudioSettings.shake_enabled)
	AudioSettings.shake_changed.connect(set_shake_enabled)

func set_shake_enabled(enabled: bool) -> void:
	shake_enabled = enabled
	if not enabled:
		shake_offset = Vector2.ZERO
		shake_amount = 0.0

func _particle(p: Vector2, v: Vector2, tint: Color, life: float, size_px: float, style: int) -> void:
	if particles.size() >= MAX_PARTICLES:
		particles.pop_front()
	particles.append({"p":p, "v":v, "color":tint, "life":life, "max":life, "size":size_px, "style":style})

func _mark(p: Vector2, q: Vector2, tint: Color, life: float, size_px: float, style: int) -> void:
	if marks.size() >= MAX_MARKS:
		marks.pop_front()
	marks.append({"p":p, "q":q, "color":tint, "life":life, "max":life, "size":size_px, "style":style})

func flash(p: Vector2, radius: float, power: float, life: float, cool: bool = false) -> void:
	if flashes.size() >= MAX_LIGHTS:
		flashes.pop_front()
	flashes.append({"p":p, "radius":radius, "power":power, "cool":cool, "life":life, "max":life})

func get_lights() -> PackedVector4Array:
	var result := PackedVector4Array()
	for f in flashes:
		var p: Vector2 = f.p
		var strength := float(f.power) * sqrt(clampf(float(f.life) / float(f.max), 0.0, 1.0))
		result.append(Vector4(p.x, p.y, f.radius, -2.0 - strength if f.cool else strength))
	return result

func _shake(amount: float) -> void:
	if shake_enabled:
		shake_amount = maxf(shake_amount, amount)

func _sparks(p: Vector2, count: int, tint: Color, speed: float, size_px: float = 2.0) -> void:
	for i in AudioSettings.effect_count(count):
		var v := Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(speed * 0.35, speed)
		_particle(p, v, tint, rng.randf_range(0.15, 0.48), rng.randf_range(0.8, size_px), 0)

func _smoke(p: Vector2, count: int = 1, big: float = 1.0) -> void:
	for i in AudioSettings.effect_count(count):
		_particle(p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4)) * big,
			Vector2(rng.randf_range(-60, -18), rng.randf_range(-70, -26)) * big,
			Color("555a61"), rng.randf_range(0.65, 1.35), rng.randf_range(4, 9) * big, 1)

func muzzle(p: Vector2, direction: Vector2, kind: int) -> void:
	var bright := BLUE if kind == 3 else (VIOLET if kind == 4 else (GREEN if kind == 5 else GOLD))
	var length_px := 38.0 if kind == 1 else (25.0 if kind == 2 else 18.0)
	_mark(p, p + direction * length_px, bright, 0.14 if kind == 1 else 0.095, length_px, 0)
	flash(p, 115.0 if kind == 1 else 76.0, 1.1, 0.16, kind in [3, 4])
	if kind in [0, 5]:
		# Douilles éjectées vers l'arrière du canon.
		_particle(p - direction * 13.0, -direction * 36.0 + Vector2(0, -80), Color("cda45c"), 0.55, 2.5, 2)
		_sparks(p, 4, GOLD, 85.0)
	elif kind in [1, 2]:
		_smoke(p, 3 if kind == 1 else 2)
		_sparks(p, 8, GOLD, 145.0)
		_shake(2.0 if kind == 1 else 1.0)

func projectile_trail(p: Vector2, q: Vector2, kind: int) -> void:
	if kind == 2:
		_smoke(p)
		_particle(p, Vector2(rng.randf_range(-20, 20), rng.randf_range(-18, 18)), FIRE, 0.19, 3.5, 3)
	elif kind == 3:
		_mark(p, q, BLUE, 0.15, 3.0, 1)
	elif kind == 4:
		_mark(p, q, VIOLET, 0.12, 2.4, 2)
	else:
		_mark(p, q, GREEN if kind == 5 else GOLD, 0.07, 2.0 if kind != 1 else 3.5, 1)

func enemy_shot(p: Vector2, q: Vector2, kind: int) -> void:
	var tint := FIRE if kind == 2 else BLUE
	if kind == 0:
		_mark(p, q, tint, 0.17, 3.0, 1)
	else:
		var direction := (q - p).normalized()
		_mark(p, p + direction * 17.0, tint, 0.12, 18.0, 0)
	flash(p, 72.0, 0.92, 0.16, kind != 2)

func enemy_trail(p: Vector2, q: Vector2, kind: int) -> void:
	_mark(p, q, FIRE if kind == 2 else BLUE, 0.12, 3.0 if kind == 2 else 1.8, 1)

func arc(p: Vector2, q: Vector2) -> void:
	_mark(p, q, VIOLET, 0.23, rng.randf_range(0.0, TAU), 2)
	flash(q, 75.0, 1.0, 0.18, true)
	_sparks(q, 6, VIOLET, 105.0)

func impact(p: Vector2, kind: int, train: bool = false, play_sound: bool = true) -> void:
	if not train and kind in [1, 2]:
		explosion(p, 0.6 if kind == 1 else 0.85)
		return
	var tint := GOLD if train or kind not in [3, 4] else (BLUE if kind == 3 else VIOLET)
	_sparks(p, 11 if train else 6, tint, 160.0 if train else 100.0)
	_mark(p, p, tint, 0.20, 17.0 if train else 11.0, 3)
	flash(p, 80.0 if train else 60.0, 1.1, 0.18, not train and kind in [3, 4])
	if train:
		_shake(2.0)
		_smoke(p)
		if play_sound:
			_sound("impact.wav")

func _sound(filename: String) -> void:
	var audio := get_tree().get_first_node_in_group("game_audio")
	if audio != null:
		audio.call("play_combat_effect", filename)

func explosion(p: Vector2, size_px: float = 1.0, sound: String = "enemy_explosion.wav") -> void:
	# Bosses already play their dedicated explosion sound via main.gd.
	if size_px < 2.5 and sound != "":
		_sound(sound)
	_mark(p, p, FIRE, 0.40, 35.0 * size_px, 3)
	_mark(p, p, GOLD, 0.22, 22.0 * size_px, 3)
	flash(p, 145.0 * size_px, 1.4, 0.45, false)
	_sparks(p, mini(48, int(16 * size_px)), GOLD, 210.0 * sqrt(size_px), 3.0)
	for i in AudioSettings.effect_count(mini(28, int(9 * size_px))):
		_particle(p, Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(40, 145) * sqrt(size_px),
			FIRE, rng.randf_range(0.18, 0.5), rng.randf_range(4, 10) * sqrt(size_px), 3)
	for i in AudioSettings.effect_count(mini(20, int(6 * size_px))):
		_particle(p, Vector2.from_angle(rng.randf_range(-PI, 0.0)) * rng.randf_range(55, 170) * sqrt(size_px),
			Color("77808a"), rng.randf_range(0.35, 0.8), rng.randf_range(2, 5) * sqrt(size_px), 2)
	_smoke(p, mini(16, int(5 * size_px)), sqrt(size_px))
	_shake(minf(5.5, size_px * 2.0))

func _damage_effect(p: Vector2, hp: float) -> void:
	if hp >= 0.5:
		return
	_smoke(p, 2 if hp < 0.25 else 1)
	if hp < 0.25:
		_particle(p + Vector2(rng.randf_range(-9, 9), 0), Vector2(rng.randf_range(-18, 5), -rng.randf_range(36, 90)),
			FIRE, rng.randf_range(0.25, 0.46), rng.randf_range(4, 8), 3)
		flash(p, 62.0, 0.65, 0.20)

func _breakdown_fx(delta: float) -> void:
	var game := get_parent()
	if not game.breakdown_stopped or game.ended:
		_soot_delay = 0.0
		_spark_delay = 0.0
		return
	var engine: Node2D = game.locomotive
	_soot_delay -= delta
	if _soot_delay <= 0.0:
		_soot_delay += 0.075
		var chimney := to_local(engine.to_global(Vector2(66, -37)))
		var wind := Vector2(rng.randf_range(-32, -12), rng.randf_range(-86, -62))
		_particle(chimney, wind, Color("101015"), rng.randf_range(1.2, 1.65), rng.randf_range(8, 12), SMOKE_STYLE)
	_spark_delay -= delta
	if _spark_delay <= 0.0:
		_spark_delay = rng.randf_range(0.19, 0.55)
		var motor := to_local(engine.to_global(Vector2(rng.randf_range(44, 71), -5)))
		flash(motor, 68, 1.2, 0.18)
		_particle(motor, Vector2.ZERO, FIRE, 0.15, 9, 3)
		for i in 12:
			var velocity := Vector2.from_angle(rng.randf_range(-PI, 0.5)) * rng.randf_range(68, 157)
			_particle(motor, velocity, GOLD if i % 2 else FIRE, rng.randf_range(0.18, 0.46), rng.randf_range(1, 2), 0)

func _process(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var a: Dictionary = particles[i]
		a.life -= delta
		if a.life <= 0.0:
			particles.remove_at(i)
			continue
		var v: Vector2 = a.v
		if a.style in [0, 2]:
			v.y += delta * (230.0 if a.style == 2 else 100.0)
		elif a.style != SMOKE_STYLE:
			v *= exp(-delta * 1.5)
		a.v = v
		a.p += v * delta
	for collection in [marks, flashes]:
		for i in range(collection.size() - 1, -1, -1):
			collection[i].life -= delta
			if collection[i].life <= 0.0:
				collection.remove_at(i)
	_breakdown_fx(delta)
	damage_clock += delta
	if damage_clock >= 0.14:
		damage_clock = fmod(damage_clock, 0.14)
		var game := get_parent()
		var loco: Node2D = game.get("locomotive")
		if is_instance_valid(loco):
			_damage_effect(loco.global_position + Vector2(46, -22), float(game.get("locomotive_hp")) / maxf(1, float(game.get("locomotive_max_hp"))))
		var views: Dictionary = game.get("wagon_views")
		for view in views.values():
			if is_instance_valid(view):
				_damage_effect(view.to_global(Vector2(55, 12)), float(view.wagon.hp) / maxf(1, view.wagon.max_hp))
	shake_amount = move_toward(shake_amount, 0.0, delta * 21.0)
	shake_offset = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake_amount if shake_enabled and shake_amount > 0 else Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	# La fumée est dessinée avant les particules chaudes afin de garder les éclats nets.
	for a in particles:
		if a.style == SMOKE_STYLE:
			var age := 1.0 - float(a.life) / float(a.max)
			var extent := Vector2.ONE * float(a.size) * (1.0 + age * 3.8)
			var opacity := 0.94 * (1.0 - smoothstep(0.26, 1.0, age))
			draw_texture_rect(SOOT, Rect2(a.p - extent, extent * 2), false, Color(a.color, opacity))
			continue
		if a.style != 1:
			continue
		var t := clampf(float(a.life) / float(a.max), 0, 1)
		var p: Vector2 = a.p
		var radius := float(a.size) * (1.0 + (1.0 - t) * 1.4)
		draw_circle(p, radius, Color(a.color, t * 0.34), true, -1, true)
		draw_circle(p + Vector2(2, -2), radius * 0.64, Color("838187", t * 0.18), true, -1, true)
	for m in marks:
		var p: Vector2 = m.p
		var q: Vector2 = m.q
		var t := clampf(float(m.life) / float(m.max), 0, 1)
		var tint := Color(m.color, t)
		var size_px: float = m.size
		match int(m.style):
			0:
				var axis := (q - p).normalized()
				var side := axis.orthogonal() * size_px * 0.26 * t
				draw_colored_polygon(PackedVector2Array([p-axis*5, p+side, q, p-side]), tint)
				draw_line(p, q, Color(1, 0.98, 0.85, t), maxf(1.0, size_px * 0.16 * t), true)
			1:
				draw_line(p, q, Color(m.color, t * 0.30), size_px * 3.0, true)
				draw_line(p, q, Color(1, 0.97, 0.85, t), size_px, true)
			2:
				var points := PackedVector2Array([p])
				var normal := (q-p).normalized().orthogonal()
				for n in range(1, 7):
					var z := float(n) / 7.0
					points.append(p.lerp(q, z) + normal * sin(n * 2.4 + size_px) * minf(13.0, p.distance_to(q) * 0.15))
				points.append(q)
				draw_polyline(points, Color(m.color, t * 0.4), 7.0, true)
				draw_polyline(points, Color(0.86, 0.9, 1.0, t), 2.2, true)
			3:
				var radius := size_px * (0.25 + 0.9 * (1.0 - t))
				draw_circle(p, radius * 0.8, Color(m.color, t * 0.23), true, -1, true)
				draw_arc(p, radius, 0, TAU, 28, Color(m.color, t * 0.75), maxf(1.0, t * 3.0), true)
				draw_circle(p, radius * t * 0.38, Color(1, 0.92, 0.65, t), true, -1, true)
	for a in particles:
		if a.style == 1 or a.style == SMOKE_STYLE:
			continue
		var t := clampf(float(a.life) / float(a.max), 0, 1)
		var p: Vector2 = a.p
		var v: Vector2 = a.v
		var size_px: float = a.size
		var tint := Color(a.color, t)
		match int(a.style):
			0: draw_line(p, p - v.normalized() * (3.0 + 11.0 * t), tint, size_px, true)
			2: draw_line(p, p + Vector2.from_angle(t * 19.0) * (size_px * 2.5), tint, size_px, true)
			3:
				draw_circle(p, size_px * (0.5 + t), Color(a.color, t * 0.3), true, -1, true)
				draw_circle(p, size_px * t, tint, true, -1, true)
				draw_circle(p, size_px * t * 0.4, Color(1, 0.87, 0.48, t), true, -1, true)
	if salvo_points.is_empty():
		return
	for point in salvo_points:
		var center := to_local(point)
		draw_circle(center, 36, Color(salvo_color, 0.18))
		draw_arc(center, 36, 0, TAU, 48, Color("182027"), 6, true)
		draw_arc(center, 36, -PI / 2, TAU * salvo_ratio - PI / 2, 48, salvo_color, 4, true)
		for i in 4:
			var axis := Vector2.from_angle(i * PI / 2)
			draw_line(center + axis * 24, center + axis * 44, salvo_color, 3, true)


