extends Node2D

const WALL := preload("res://assets/environment/tunnel_wall.png")
const PORTAL := preload("res://assets/environment/tunnel_portal.png")
const GLOW := preload("res://assets/environment/soft_mist.tres")
const EXIT_LEAD := 12.0
const SPAN := 384.0
const TILE := SPAN * 3
var bounds := Vector2(-2000, -2000)
var lamps := PackedVector4Array()
var _distance := 0.0
var _clock := 0.0
var _lamp_uv := PackedVector2Array()
var _lamp_shape := PackedVector2Array()

func _init() -> void:
	hide()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Réutiliser la lanterne du portail sans la pierre autour de son support.
	for pixel: Vector2 in [Vector2(193, 692), Vector2(214, 666), Vector2(228, 628),
			Vector2(242, 615), Vector2(242, 575), Vector2(265, 546), Vector2(292, 545),
			Vector2(375, 569), Vector2(375, 610), Vector2(278, 576), Vector2(275, 615),
			Vector2(302, 643), Vector2(326, 691), Vector2(311, 703), Vector2(308, 793),
			Vector2(272, 833), Vector2(249, 833), Vector2(205, 792), Vector2(204, 702)]:
		_lamp_uv.append(pixel / PORTAL.get_size())
		_lamp_shape.append((pixel - Vector2(258, 751)) * 0.21)

func is_point_inside(world_x: float) -> bool:
	return visible and world_x >= bounds.x and world_x <= bounds.y

func update_passage(game, delta: float) -> void:
	var active: bool = not game.station_reached and game.trip_event == "tunnel" and not game.event_pending and game.time_left > EXIT_LEAD
	lamps.clear()
	if not active:
		hide()
		bounds = Vector2(-2000, -2000)
		return
	show()
	_clock += delta
	_distance = game.biome_art.distance
	# Les deux seuils traversent le cadre à la vitesse de croisière des rails.
	var entrance: float = game.SCREEN_W - (game.trip_duration * 0.55 - game.time_left) * game.RAIL_SPEED
	var exit_x: float = (game.time_left - EXIT_LEAD) * game.RAIL_SPEED
	bounds = Vector2(entrance, exit_x)
	for x: float in [entrance, exit_x]:
		if x > -100 and x < 1380:
			lamps.append(Vector4(x + (-24 if x == entrance else 24), 272, 155, 1.65))
	var first := floori((_distance - 180) / SPAN)
	for i in range(first, first + 6):
		var x := i * SPAN - _distance
		if x > entrance + 96 and x < exit_x - 96:
			var pulse := 1.38 + 0.08 * sin(_clock * 6 + i * 7.3)
			lamps.append(Vector4(x, 245, 215, pulse))
	queue_redraw()

func _draw() -> void:
	# Le raccord passe par le milieu des poutres métalliques.
	var start := -fposmod(_distance, TILE)
	var left := maxf(0, bounds.x)
	var right := minf(1280, bounds.y)
	draw_rect(Rect2(left, 0, right - left, 720), Color("080d14"))
	for i in 3:
		var x := start + i * TILE
		var a := maxf(x, left)
		var b := minf(x + TILE, right)
		if b <= a:
			continue
		var src := Rect2(87 + (a - x) * 1600 / TILE, 0, (b - a) * 1600 / TILE, 887)
		draw_texture_rect_region(WALL, Rect2(a, -12, b - a, 680), src)
	for x: float in [bounds.x, bounds.y]:
		if x > -100 and x < 1380:
			draw_texture_rect(PORTAL, Rect2(x - 86, 62, -172 if x == bounds.y else 172, 606), false)
	for lamp in lamps:
		var p := Vector2(lamp.x, lamp.y)
		if lamp.y == 245:
			draw_set_transform(p)
			draw_colored_polygon(_lamp_shape, Color.WHITE, _lamp_uv, PORTAL)
			draw_set_transform(Vector2.ZERO)
		draw_texture_rect(GLOW, Rect2(p - Vector2(79, 70), Vector2(158, 140)), false, Color("ff9c3438"))
		draw_texture_rect(GLOW, Rect2(p.x - 108, 361, 216, 42), false, Color("ffad483d"))
