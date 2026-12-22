extends Node2D

const TINT := {
	"Vallée centrale": Color("ffd597"),
	"Col du Nord": Color("def2ff"),
	"Plaine du Sud": Color("ffbad0"),
	"Forêt tropicale": Color("dfff76"),
	"Côte maritime": Color("c6f4ff"),
	"Terres volcaniques": Color("ff852c"),
	"Zone industrielle": Color("ffbf64"),
}
var seeds: Array[Vector3] = []
var elapsed := 0.0
var distance := 0.0
var biome := ""
var opacity := 0.0
var night := 0.0
var station_x := -2000.0

func _init() -> void:
	# Ne pas consommer les tirages aléatoires de la partie.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7519
	for i in 78:
		seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))

func update_air(delta: float, game, darkness: float, storm: float, tunnel: bool, shake: Vector2) -> void:
	elapsed += delta
	distance = game.biome_art.distance
	biome = game.route_name if game.station_reached else game.destination
	night = darkness
	position = -shake
	station_x = game.station_root.position.x if game.station_root.visible else -2000.0
	var density := 1.0 if game.station_reached else 0.46
	opacity = move_toward(opacity, 0.0 if tunnel else density * (1.0 - clampf(storm, 0, 1)), delta)
	queue_redraw()

func _spark(p: Vector2, radius: float, tint: Color, brightness: float) -> void:
	draw_circle(p, radius * 4, Color(tint, brightness * 0.09), true, -1, true)
	draw_circle(p, radius * 2, Color(tint, brightness * 0.22), true, -1, true)
	draw_circle(p, radius, Color(tint, brightness), true, -1, true)

func _draw() -> void:
	if opacity <= 0.0:
		return
	var tint: Color = TINT.get(biome, Color.WHITE)
	var hot := biome in ["Terres volcaniques", "Zone industrielle"]
	var firefly := biome == "Forêt tropicale"
	for index in AudioSettings.effect_count(seeds.size()):
		var s := seeds[index]
		var phase := s.x * TAU
		var depth := 0.23 + s.z * 0.77
		var t := elapsed * (0.7 + s.z * 0.6)
		var age := fposmod(s.y + t * (0.12 if hot else 0.058), 1.0)
		var x := fposmod(s.x * 1320 - distance * depth - t * 14 + sin(t + phase) * 13, 1320) - 20
		var y := 135 + age * 500
		if hot:
			y = 550 - 350 * age + 74 * sin(phase)
		elif firefly or biome == "Côte maritime":
			y = 410 + 152 * cos(phase * 9) + 22 * sin(t * 1.4 + phase)
		elif biome == "Vallée centrale":
			y = 374 + age * 220 + 15 * cos(t + phase)
		var p := Vector2(x, y)
		var alpha := opacity * sin(PI * age) * (0.42 + depth * 0.56)
		var radius := 0.45 + depth * 0.95
		if hot or firefly:
			var blink := 0.56 + 0.44 * sin(phase + t * 3)
			_spark(p, radius, tint, alpha * blink * (0.6 + night * 0.4))
			if hot:
				draw_line(p, p + Vector2(1, 4) * depth, Color(tint, alpha * 0.5), 1, true)
		elif biome == "Plaine du Sud":
			var wing := Vector2.from_angle(phase + t * 2) * radius * 1.7
			draw_line(p - wing, p + wing, Color(tint, alpha), 1.7 + sin(t * 4), true)
		else:
			var glint := pow(maxf(0, sin(t * 2 + phase)), 8)
			_spark(p, radius, tint, alpha * (0.38 + glint * 0.52))
	# Poussières dorées au voisinage des deux appliques et de la lanterne.
	if station_x > -1200 and station_x < 1150:
		for source: Vector2 in [Vector2(206, 305), Vector2(1074, 305), Vector2(1020, 442)]:
			for i in AudioSettings.effect_count(9):
				var a := elapsed * (0.8 + seeds[i].z) + source.x + i * 7.3
				var drift := Vector2(34 * sin(a), 23 * cos(a * 1.37))
				var light := opacity * (0.32 + night * 0.48) * pow(sin(a * 1.8), 2)
				_spark(source + Vector2(station_x, 0) + drift, 0.85, Color("ffdc82"), light)
