extends Node2D

var sky := ShaderMaterial.new()
const WeatherFX = preload("res://world/weather_fx.gd")
var weather_fx: WeatherFX
var elapsed := 0.0
var lighting: ShaderMaterial
var darkness: float = 0.0
var clear_sky := 1.0
var shake_offset := Vector2.ZERO
var air := preload("res://world/ambient_particles.gd").new()

func _ready() -> void:
	# Le ciel reste derrière la gare, les drones et les effets de combat.
	var sky_layer := ColorRect.new()
	sky_layer.position.y = 82
	sky_layer.size = Vector2(1280, 200)
	sky_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.shader = preload("res://shaders/sky.gdshader")
	sky.set_shader_parameter("cloud_noise", weather_fx.mist.get_shader_parameter("clouds"))
	sky_layer.material = sky
	get_parent().get("biome_art").sky_root.add_child(sky_layer)
	var overlay := ColorRect.new()
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.show_behind_parent = true
	lighting = ShaderMaterial.new()
	lighting.shader = preload("res://shaders/night_lighting.gdshader")
	overlay.material = lighting
	add_child(overlay)
	add_child(air)

func _process(delta: float) -> void:
	var game := get_parent()
	var clock: float = float(game.get("day_clock"))
	elapsed += delta
	var night := smoothstep(3.76, 4.0, clock) * (1.0 - smoothstep(4.78, 5.0, clock))
	var twilight := smoothstep(3.56, 3.85, clock) * (1.0 - smoothstep(4.89, 5.0, clock))
	darkness = night
	sky.set_shader_parameter("elapsed", elapsed)
	sky.set_shader_parameter("night", night)
	sky.set_shader_parameter("twilight", twilight)
	sky.set_shader_parameter("orbit", clampf((clock - 4.0) / 0.8, 0.0, 1.0))
	lighting.set_shader_parameter("twilight", twilight * (1.0 - night))
	var tunnel = game.tunnel
	tunnel.update_passage(game, delta)
	var in_tunnel: bool = tunnel.visible
	lighting.set_shader_parameter("tunnel_bounds", tunnel.bounds)
	weather_fx.set_tunnel(tunnel.bounds)
	var audio = game.get("sound_manager")
	if is_instance_valid(audio) and audio.has_method("set_weather_muffled") and game.has_method("is_in_tunnel"):
		audio.call("set_weather_muffled", bool(game.call("is_in_tunnel")))
	# La couverture des intempéries prend le relais des nuages de beau temps.
	sky.set_shader_parameter("cloud_visibility", maxf(0.0, 1.0 - weather_fx.strength / float(game.get("weather_intensity"))))
	# Le soleil revient progressivement après une intempérie ou un tunnel.
	if game.get("weather") != "" or darkness >= 1.0:
		clear_sky = 0.0
	else:
		clear_sky = move_toward(clear_sky, 1.0, delta * 0.42)
	sky.set_shader_parameter("sun_visibility", clear_sky * (1.0 - smoothstep(3.75, 4.0, clock)))
	sky.set_shader_parameter("sun_orbit", clampf(clock / 4.0, 0.0, 1.0))
	var lights := PackedVector4Array()
	lights.append_array(tunnel.lamps)
	var head := Vector2(-1000, -1000)
	var loco: Node2D = game.get("locomotive")
	if is_instance_valid(loco):
		head = loco.position + Vector2(81, -10)
		var cabin := loco.position + Vector2(16, -22)
		lights.append(Vector4(cabin.x, cabin.y, 59, 0.88 + 0.09 * sin(elapsed * 4.2)))
		lights.append(Vector4(head.x, head.y, 82, 1.15))
	var views: Dictionary = game.get("wagon_views")
	for view in views.values():
		if not is_instance_valid(view) or view.wagon.is_destroyed():
			continue
		var point := Vector2(55, 37)
		var intensity := 0.76
		match view.wagon.type:
			"production": point = Vector2(55, 43)
			"stockage":
				point = Vector2(55, 17)
				intensity = 0.45
			"reparation": point = Vector2(24, 33)
			"energie":
				point = Vector2(22, 30)
				intensity = -2.95
				var coil: Vector2 = view.position + Vector2(88, 30) * view.scale
				lights.append(Vector4(coil.x, coil.y, 58 * view.scale.x, intensity))
			"raffinage": point = Vector2(91, 34)
		var p: Vector2 = view.position + point * view.scale
		var pulse := 1.0 + 0.12 * sin(elapsed * 3.2 + p.x)
		lights.append(Vector4(p.x, p.y, 79 * view.scale.x * pulse, intensity))
	var sign_pos := Vector2(-2000, -2000)
	var station: Node2D = game.get("station_root")
	if is_instance_valid(station) and station.visible:
		# Coordonnées locales des fenêtres, appliques et lampes du quai.
		for x in [206, 251, 451, 640, 829, 1029, 1074]:
			var p := station.position + Vector2(x, 369 if x in [206, 251, 1029, 1074] else 343)
			if p.x > -150 and p.x < 1430:
				var shimmer := 0.09 * sin(elapsed * 2.4 + x) + 0.04 * sin(elapsed * 5.3 + x)
				lights.append(Vector4(p.x, p.y, 106 if x in [251, 1029] else 137, 1.02 + shimmer))
		sign_pos = game.station_sign.global_position
	lighting.set_shader_parameter("station_sign", sign_pos)
	lighting.set_shader_parameter("station_sign_scale", game.station_sign.SIGN_SCALE if is_instance_valid(game.get("station_sign")) else 1.0)
	var fx := get_tree().get_first_node_in_group("combat_fx")
	if fx != null:
		var effects: PackedVector4Array = fx.call("get_lights")
		for effect in effects:
			if lights.size() < 48:
				lights.append(effect)
		shake_offset = fx.get("shake_offset")
	var pfx = game.get("power_fx")
	if is_instance_valid(pfx) and pfx.has_method("get_lights"):
		var power_lights: PackedVector4Array = pfx.call("get_lights")
		for pl in power_lights:
			if lights.size() < 48:
				lights.append(pl)
	var gam = game.get("ground_ambush_manager")
	if is_instance_valid(gam) and gam.has_method("get_lights"):
		var ambush_lights: PackedVector4Array = gam.call("get_lights")
		for al in ambush_lights:
			if lights.size() < 48:
				lights.append(al)
	var enemies: Node2D = game.get("enemies")
	if is_instance_valid(enemies):
		for enemy in enemies.get_children():
			if enemy is Node2D and lights.size() < 48:
				var p: Vector2 = enemy.position + Vector2(0, 4)
				lights.append(Vector4(p.x, p.y, 95 if bool(enemy.get("is_boss")) else 55, -0.95))
	var count: int = mini(lights.size(), 48)
	lights.resize(48)
	lighting.set_shader_parameter("darkness", darkness)
	lighting.set_shader_parameter("shake_offset", shake_offset)
	lighting.set_shader_parameter("headlight", head)
	lighting.set_shader_parameter("light_count", count)
	lighting.set_shader_parameter("lights", lights)
	lighting.set_shader_parameter("lantern", 1.0 + 0.14 * sin(elapsed * 4.1) + 0.07 * sin(elapsed * 8.7))
	air.update_air(delta, game, darkness, weather_fx.strength, in_tunnel, shake_offset)


static func cycle_phase(station: int, remaining: float, duration: float) -> float:
	# La gare suffit à retrouver la phase des anciennes sauvegardes.
	var progress := 1.0 - clampf(remaining / duration, 0.0, 1.0) if duration > 0 else 0.0
	return fposmod(float((station - 1) % 5) + progress, 5.0)
