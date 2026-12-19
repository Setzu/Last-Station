extends Node2D

var current := 1
var history: Dictionary = {}
var region := "Vallée centrale"
var destination := ""

const UI := preload("res://rail_ui.gd")
const REGIONS := ["Vallée centrale", "Col du Nord", "Plaine du Sud", "Forêt tropicale", "Côte maritime", "Terres volcaniques", "Zone industrielle"]
const COLORS := [Color("d8a16c"), Color("a5d4ed"), Color("e8a7c0"), Color("75bc82"), Color("76c5da"), Color("e67e56"), Color("b8b2a1")]
const ACTIVE := Color("71e4df")
const INK := Color("10252a")

func _point(column: int, lane: int) -> Vector2:
	return Vector2(126 + column * 87, 67 + lane * 34)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 780, 330), INK)
	var start := maxi(1, current - 4)
	var lanes: Array[int] = []
	for i in 8:
		var number := start + i
		var name_at_stop := str(history.get(str(number), "")) if number < current else ""
		if number == current:
			name_at_stop = region
		elif number == current + 1:
			name_at_stop = destination
		lanes.append(REGIONS.find(name_at_stop))
	# Dessiner le réseau avant le parcours pour ne pas recouvrir les correspondances.
	for lane in REGIONS.size():
		var p := _point(0, lane)
		draw_string(font, Vector2(7, p.y + 5), UI.COUNTRIES[REGIONS[lane]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COLORS[lane])
		draw_line(p, _point(7, lane), Color("40595d"), 2)
		for i in 8:
			p = _point(i, lane)
			if (start + i) % 3 == 0 and i < 7:
				for other in REGIONS.size():
					if other != lane:
						draw_line(p, _point(i + 1, other), Color("294347"), 1, true)
			draw_circle(p, 4, Color("587073"), true, -1, true)
	for i in 7:
		if lanes[i] < 0 or lanes[i + 1] < 0:
			continue
		var a := _point(i, lanes[i])
		var b := _point(i + 1, lanes[i + 1])
		draw_line(a, b, INK, 9, true)
		if start + i == current:
			draw_dashed_line(a, b, ACTIVE, 4, 8, true, true)
		else:
			draw_line(a, b, UI.GOLD, 5, true)
	for i in 8:
		var number := start + i
		var color := UI.GOLD if lanes[i] >= 0 else Color("adbec0")
		if number > current and lanes[i] >= 0:
			color = ACTIVE
		if lanes[i] >= 0:
			var p := _point(i, lanes[i])
			draw_circle(p, 9, INK, true, -1, true)
			draw_circle(p, 6, color, true, -1, true)
			if number == current:
				draw_arc(p, 12, 0, TAU, 48, UI.PAPER, 2.5, true)
		draw_string(font, Vector2(_point(i, 0).x - 37, 311), str(number) + ("*" if number % 5 == 0 else ""), HORIZONTAL_ALIGNMENT_CENTER, 74, 15, color)
	draw_string(font, Vector2(7, 25), "Station %d" % current, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.PAPER)
	draw_line(Vector2(162, 19), Vector2(197, 19), UI.GOLD, 4)
	draw_string(font, Vector2(207, 25), "Trajet effectué", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.PAPER)
	draw_dashed_line(Vector2(355, 19), Vector2(396, 19), ACTIVE, 4, 6)
	draw_string(font, Vector2(406, 25), "En cours", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.PAPER)
	draw_arc(Vector2(530, 19), 8, 0, TAU, 32, UI.PAPER, 2, true)
	draw_string(font, Vector2(548, 25), "Position", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.PAPER)
	draw_string(font, Vector2(686, 25), "* Boss", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.PAPER)
