extends Node2D

var facade: Sprite2D
var clock := 0.0
const SOFT := preload("res://assets/environment/soft_mist.tres")

func _init(building: Sprite2D) -> void:
	facade = building

func _process(delta: float) -> void:
	if is_visible_in_tree():
		clock += delta
		queue_redraw()

func _mist(center: Vector2, radius: Vector2, tint: Color) -> void:
	draw_texture_rect(SOFT, Rect2(center - radius, radius * 2), false, tint)

func _draw() -> void:
	var roof := facade.region_rect.position.y
	var tiled := roof == 722
	var frozen := roof == 372
	for side: int in [-1, 1]:
		var phase := clock + side * 4.7
		var outlet := Vector2(640 + side * 193, 239 if frozen else 244)
		if tiled:
			outlet = Vector2(640 + side * 344, 343)
		var count := AudioSettings.effect_count(12)
		for i in count:
			var age := fposmod(phase * 0.28 + float(i) / count, 1.0)
			var drift := -age * (86 + 21 * sin(clock * 0.72)) + sin(phase * 2 - age * 8) * age * 10
			var p := outlet + Vector2(drift, -age * (55 if tiled else 43))
			var radius := 5 + age * 28
			var opacity := sin(PI * pow(age, 0.67)) * (0.13 if tiled else 0.23)
			_mist(p, Vector2(radius, radius * 0.8), Color(0.83, 0.88, 0.94, opacity))
		var lamp := Vector2(640 + side * 434, 360 if tiled else 367)
		var flame := 0.46 + 0.07 * sin(phase * 4.7) + 0.04 * sin(phase * 10)
		_mist(lamp, Vector2(30, 39), Color(1.0, 0.55, 0.12, flame))
		_mist(lamp, Vector2(6, 11), Color(1.0, 0.96, 0.6, flame + 0.32))
		_mist(Vector2(640 + side * 388, 382), Vector2(49, 50), Color(1, 0.65, 0.21, flame * 0.56))
		_mist(Vector2(640 + side * 401, 430), Vector2(78, 8), Color(1, 0.59, 0.15, flame * 0.8))
	for x: int in [451, 640, 829]:
		var y := 341 if frozen else 345
		var pulse := 0.26 + 0.065 * sin(clock * 1.9 + x)
		_mist(Vector2(x, y), Vector2(85, 24), Color(1, 0.62, 0.13, pulse))
		# Reflet mobile derrière les carreaux.
		_mist(Vector2(x + 47 * sin(clock * 0.73 + x), y), Vector2(22, 12), Color(1, 0.81, 0.36, pulse))
