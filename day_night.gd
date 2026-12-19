extends Node2D

var sky := ShaderMaterial.new()
var elapsed := 0.0
var lighting: ShaderMaterial
var darkness: float = 0.0
var shake_offset := Vector2.ZERO

func _ready() -> void:
	# Le ciel reste derrière la gare, les drones et les effets de combat.
	var sky_layer := ColorRect.new()
	sky_layer.position.y = 82
	sky_layer.size = Vector2(1280, 200)
	sky_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.shader = preload("res://sky.gdshader")
	sky_layer.material = sky
	get_parent().get("biome_art").add_child(sky_layer)
	var overlay := ColorRect.new()
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.show_behind_parent = true
	lighting = ShaderMaterial.new()
	lighting.shader = preload("res://night_lighting.gdshader")
	overlay.material = lighting
	add_child(overlay)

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
	if not bool(game.get("station_reached")) and str(game.get("trip_event")) == "tunnel" and not bool(game.get("event_pending")) and float(game.get("time_left")) > 12.0:
		darkness = 1.0
		sky.set_shader_parameter("night", 0.0)
		sky.set_shader_parameter("twilight", 0.0)
	var lights := PackedVector4Array()
	var head := Vector2(-1000, -1000)
	var loco: Node2D = game.get("locomotive")
	if is_instance_valid(loco):
		head = loco.position + Vector2(81, -10)
		var cabin := loco.position + Vector2(16, -22)
		lights.append(Vector4(cabin.x, cabin.y, 59, 0.88))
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
		lights.append(Vector4(p.x, p.y, 79 * view.scale.x, intensity))
	var sign_pos := Vector2(-2000, -2000)
	var station: Node2D = game.get("station_root")
	if is_instance_valid(station) and station.visible:
		# Coordonnées locales des fenêtres, appliques et lampes du quai.
		for x in [206, 251, 451, 640, 829, 1029, 1074]:
			var p := station.position + Vector2(x, 369 if x in [206, 251, 1029, 1074] else 343)
			if p.x > -150 and p.x < 1430:
				lights.append(Vector4(p.x, p.y, 106 if x in [251, 1029] else 137, 1.02))
		sign_pos = station.position + Vector2(640, 233)
	lighting.set_shader_parameter("station_sign", sign_pos)
	var fx := get_tree().get_first_node_in_group("combat_fx")
	if fx != null:
		var effects: PackedVector4Array = fx.call("get_lights")
		for effect in effects:
			if lights.size() < 48:
				lights.append(effect)
		shake_offset = fx.get("shake_offset")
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



