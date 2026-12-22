extends Node2D

const MODES := {"rain": 0, "snowstorm": 1, "sandstorm": 2, "thunderstorm": 3}
var elapsed := 0.0
var wind := 0.0
var strength := 0.0
var mode := ""
var seeds: Array[Vector3] = []
var flash := 0.0
var next_flash := 4.0
var bolt := PackedVector2Array()
var fork := PackedVector2Array()
var rng := RandomNumberGenerator.new()
var haze := ColorRect.new()
var mist := ShaderMaterial.new()
var rain_mask := ShaderMaterial.new()

var _tunnel_bounds := Vector2(-2000.0, -2000.0)

func set_tunnel(bounds: Vector2) -> void:
	_tunnel_bounds = bounds
	material = rain_mask if bounds.y > 0 else null
	rain_mask.set_shader_parameter("tunnel_bounds", bounds)
	mist.set_shader_parameter("tunnel_bounds", bounds)

func _ready() -> void:
	rain_mask.shader = preload("res://shaders/tunnel_weather.gdshader")
	rng.randomize()
	for i in 560:
		seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.019
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	mist.shader = preload("res://shaders/weather_haze.gdshader")
	mist.set_shader_parameter("clouds", texture)
	haze.size = Vector2(1280, 720)
	haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	haze.show_behind_parent = true
	haze.material = mist
	haze.hide()
	add_child(haze)

func _process(delta: float) -> void:
	var wanted := str(get_parent().get("weather"))
	if wanted == "" and strength <= 0.0:
		return
	if wanted != "" and wanted != mode:
		mode = wanted
		strength = 0.0
		flash = 0.0
		next_flash = 3.0
		mist.set_shader_parameter("mode", MODES.get(mode, 0))
	strength = move_toward(strength, 0.0 if wanted == "" else float(get_parent().get("weather_intensity")), delta * 0.42)
	haze.visible = strength > 0.0
	elapsed += delta
	wind += delta * (1.0 + 0.37 * sin(elapsed * 1.41) + 0.23 * sin(elapsed * 0.57))
	mist.set_shader_parameter("elapsed", elapsed)
	mist.set_shader_parameter("wind", wind)
	mist.set_shader_parameter("intensity", strength)
	mist.set_shader_parameter("night", get_parent().get("night").darkness)
	flash = move_toward(flash, 0.0, delta * 3.0)
	if mode == "thunderstorm" and wanted != "":
		next_flash -= delta
		if next_flash <= 0.0:
			if _tunnel_bounds.x <= 0.0 and _tunnel_bounds.y >= 1280.0:
				next_flash = 1.5
			else:
				_lightning()
	if strength <= 0.0:
		mode = ""
	queue_redraw()

func _lightning() -> void:
	flash = 1.0
	next_flash = rng.randf_range(5.5, 12.0)
	var pos := Vector2(rng.randf_range(170, 1110), 75)
	bolt = PackedVector2Array([pos])
	var direction := rng.randf_range(-10, 10)
	for i in 15:
		pos += Vector2(direction + rng.randf_range(-19, 19), rng.randf_range(10, 18))
		bolt.append(pos)
	pos = bolt[6]
	fork = PackedVector2Array([pos])
	for i in 6:
		pos += Vector2(-direction + rng.randf_range(-13, 13), 12)
		fork.append(pos)

func _draw() -> void:
	if strength <= 0.0:
		return
	match mode:
		"rain", "thunderstorm": _rain()
		"snowstorm": _snow()
		"sandstorm": _sand()

func _rain() -> void:
	var storm := mode == "thunderstorm"
	var slant := 0.26 + 0.07 * sin(elapsed * 1.41) + (0.18 if storm else 0.0)
	for i in AudioSettings.effect_count(490 if storm else 350):
		var s := seeds[i]
		var depth := s.z * s.z
		var speed := 540.0 + 580.0 * depth
		var x := fposmod(s.x * 1360 - wind * speed * (0.44 if storm else 0.26), 1360) - 30
		var y := fposmod(s.y * 750 + elapsed * speed, 750) - 25
		var p := Vector2(x, y)
		var drop := Vector2(-slant, 1.0) * (8.0 + 24.0 * depth)
		draw_line(p, p + drop, Color(0.76, 0.89, 1, strength * (0.17 + depth * 0.37)), 0.65 + depth * 0.85, true)
	for i in range(490, 490 + AudioSettings.effect_count(70)):
		var s := seeds[i]
		var age := fposmod(elapsed * 3.6 + s.z, 1.0)
		var x := fposmod(s.x * 1280 - elapsed * 160, 1280)
		var p := Vector2(x, 392 + s.y * 260)
		var color := Color(0.76, 0.9, 1, strength * 0.55 * (1.0 - age))
		var splash := Vector2(1.0 + age * 5, -12 * age * (1.0 - age))
		draw_line(p, p + splash, color, 1, true)
		draw_line(p, p + Vector2(-splash.x, splash.y), color, 1, true)
	if flash > 0.0:
		var alpha := flash * strength
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.74, 0.84, 1, alpha * 0.19))
		draw_polyline(bolt, Color(0.48, 0.71, 1, alpha * 0.24), 9, true)
		draw_polyline(bolt, Color(0.95, 0.98, 1, alpha), 2.4, true)
		draw_polyline(fork, Color(0.75, 0.9, 1, alpha * 0.8), 1.3, true)

func _snow() -> void:
	for index in AudioSettings.effect_count(seeds.size()):
		var s := seeds[index]
		var depth := s.z * s.z
		var phase := elapsed * (1.1 + depth) + s.x * 48
		var x := fposmod(s.x * 1400 - wind * (65 + 230 * depth) + 24 * sin(phase), 1400) - 60
		var y := fposmod(s.y * 760 + elapsed * (49 + 116 * depth) + 10 * cos(phase), 760) - 20
		var p := Vector2(x, y)
		var radius := 0.65 + depth * 2.25
		if depth > 0.78:
			draw_circle(p, radius * 1.8, Color(0.88, 0.95, 1, strength * 0.14), true, -1, true)
		draw_circle(p, radius, Color(0.94, 0.98, 1, strength * (0.44 + depth * 0.45)), true, -1, true)

func _sand() -> void:
	for index in AudioSettings.effect_count(seeds.size()):
		var s := seeds[index]
		var depth := s.z * s.z
		var x := fposmod(s.x * 1360 - wind * (220 + 590 * depth), 1360) - 40
		var y := s.y * 690 + 21 * sin(x * 0.009 + elapsed * 2.3 + s.y * 32)
		var p := Vector2(x, y)
		var trail := Vector2(2 + 19 * depth, 1.8 * sin(elapsed + s.x * 16))
		var tint := Color("ffe2a1") if s.x > 0.36 else Color("66391e")
		tint.a = strength * (0.19 + depth * 0.4)
		draw_line(p, p + trail, tint, 0.7 + depth, true)
