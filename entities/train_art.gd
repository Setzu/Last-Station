extends Node2D
## Rendu procédural indépendant des collisions et des statistiques.
var kind := "production"
var damaged := false
var armor_level := 1
var health_ratio := 1.0
var moving := false
var selected := false
var phase := 0.0
const MIST := preload("res://assets/environment/soft_mist.tres")
var _steam_time := 0.0
var _travel := 0.0
var _emission_points := PackedFloat32Array()

func advance(pixels: float) -> void:
	if moving:
		_travel += pixels
		phase = fmod(phase + pixels / 10.0, TAU * 100.0)
		queue_redraw()

const SHEET := preload("res://assets/sprites/convoy.png")
const REGIONS := {
	"locomotive": Rect2(13, 46, 522, 291),
	"production": Rect2(552, 64, 526, 273),
	"stockage": Rect2(8, 430, 529, 264),
	"defense": Rect2(549, 415, 537, 279),
	"reparation": Rect2(6, 774, 530, 284),
	"energie": Rect2(551, 760, 531, 298),
	"raffinage": Rect2(7, 1106, 533, 299),
}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(kind == "locomotive")
	if kind == "locomotive":
		_emission_points.resize(14)

func _process(delta: float) -> void:
	var previous := _steam_time
	_steam_time = fposmod(_steam_time + delta * 0.62, 1.0)
	for i in _emission_points.size():
		var offset := float(i) / _emission_points.size()
		if fposmod(_steam_time + offset, 1.0) < fposmod(previous + offset, 1.0):
			_emission_points[i] = _travel
	queue_redraw()

func _draw_steam() -> void:
	for i in _emission_points.size():
		var age := fposmod(_steam_time + float(i) / _emission_points.size(), 1.0)
		var trail := (_travel - _emission_points[i]) * 0.48
		var center := Vector2(66 - trail - age * (22 + 7 * sin(i * 2.7)), -37 - 59 * age)
		var radius := Vector2.ONE * (5 + age * 18)
		var tint := Color("dee5e9").lerp(Color("585562"), smoothstep(0, 42, trail))
		tint.a = 0.32 * sin(PI * pow(age, 0.58))
		draw_texture_rect(MIST, Rect2(center - radius, radius * 2), false, tint)

func _draw() -> void:
	var engine := kind == "locomotive"
	var dest := Rect2(-2, -40, 94, 65) if engine else Rect2(0, 5, 110, 76)
	var tint := Color("77716e") if damaged else Color.WHITE
	if engine:
		_draw_steam()
	draw_rect(Rect2(-10, 6, 18, 5) if engine else Rect2(103, 58, 23, 5), Color("343c42"))
	draw_texture_rect_region(SHEET, dest, REGIONS[kind], tint)
	if moving:
		var hubs := [12, 26, 56, 68] if engine else [15, 30, 80, 95]
		for x in hubs:
			var center := Vector2(x, 18 if engine else 73)
			draw_line(center, center + Vector2.from_angle(phase) * 3, Color("b18c60"), 1.0, true)
	var plate_count := armor_level - 1
	for i in range(plate_count):
		if engine:
			draw_rect(Rect2(6 + i * 15, 7, 13, 5), Color("19262b"))
			draw_rect(Rect2(7 + i * 15, 8, 11, 3), Color("f5b451"))
		else:
			draw_rect(Rect2(10 + i * 17, 55, 14, 5), Color("19262b"))
			draw_rect(Rect2(11 + i * 17, 56, 12, 3), Color("f5b451"))
	if selected:
		var sel_rect := Rect2(-4, -42, 98, 69) if engine else Rect2(-2, 3, 114, 80)
		var sel_col := Color("ffd65c")
		draw_rect(sel_rect, Color(sel_col, 0.12), true)
		# Barre inférieure dorée + petit indicateur au-dessus (distinct du ciblage).
		draw_rect(Rect2(sel_rect.position.x, sel_rect.end.y - 3, sel_rect.size.x, 3), sel_col)
		var corner := 10.0
		draw_line(sel_rect.position, sel_rect.position + Vector2(corner, 0), sel_col, 2.5, true)
		draw_line(sel_rect.position, sel_rect.position + Vector2(0, corner), sel_col, 2.5, true)
		draw_line(Vector2(sel_rect.end.x, sel_rect.position.y), Vector2(sel_rect.end.x - corner, sel_rect.position.y), sel_col, 2.5, true)
		draw_line(Vector2(sel_rect.end.x, sel_rect.position.y), Vector2(sel_rect.end.x, sel_rect.position.y + corner), sel_col, 2.5, true)
		var cx := sel_rect.position.x + sel_rect.size.x * 0.5
		var top_y := sel_rect.position.y - 6.0
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 7.0, top_y - 8.0), Vector2(cx + 7.0, top_y - 8.0), Vector2(cx, top_y)]), sel_col)

