extends Node2D

var current := "Texas"
var target := "Texas"
var blend := 1.0
var distance := 0.0
var moving := false

func set_region(region: String, immediate: bool = false) -> void:
	var next: String = {"Col du Nord":"Sibérie", "Plaine du Sud":"Japon", "Vallée centrale":"Texas"}.get(region, region)
	if immediate:
		current = next
		target = next
		blend = 1.0
	elif next != target:
		current = target
		target = next
		blend = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	if not moving:
		return
	distance += delta * 160.0
	blend = minf(1.0, blend + delta / 12.0)
	queue_redraw()

const MAPS := [preload("res://assets/biomes/landscapes.png"), preload("res://assets/biomes/horizons.png")]
const REGIONS := ["Texas", "Sibérie", "Japon", "Forêt tropicale", "Côte maritime", "Terres volcaniques", "Zone industrielle"]

func _draw() -> void:
	_landscape(current, 1.0)
	if target != current:
		_landscape(target, blend)

func _landscape(region: String, opacity: float) -> void:
	var index := maxi(0, REGIONS.find(region))
	var sheet: Texture2D = MAPS[index >> 2]
	var origin := Vector2(3 + 887 * (index % 2), 3 + 443 * ((index >> 1) % 2))
	# Les rails masquent la jonction des deux plans.
	_strip(sheet, Rect2(origin, Vector2(881, 310)), 82, 320, distance * 0.085, opacity)
	var ground_y: int = [340, 317, 317, 332, 336, 300, 290][index]
	var inset: int = [0, 0, 0, 125, 0, 0, 0][index]
	_strip(sheet, Rect2(origin + Vector2(inset, ground_y), Vector2(881 - inset, 436 - ground_y)), 402, 253, distance * 0.75, opacity)

func _strip(sheet: Texture2D, source: Rect2, y: float, height: float, scroll: float, opacity: float) -> void:
	# Alterner les sens pour raccorder les bords du panorama.
	var width := 1344.0
	var left := -fposmod(scroll, width)
	for i in 2:
		var flipped := (floori(scroll / width) + i) % 2 == 1
		var x := left + width * i
		draw_set_transform(Vector2(x + width if flipped else x, y), 0, Vector2(-1 if flipped else 1, 1))
		draw_texture_rect_region(sheet, Rect2(0, 0, width, height), source, Color(1, 1, 1, opacity))
	draw_set_transform(Vector2.ZERO)


