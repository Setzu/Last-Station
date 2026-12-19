extends Node2D
## Rendu procédural indépendant des collisions et des statistiques.
var kind := "production"
var damaged := false
var armor_level := 1
var health_ratio := 1.0
var moving := false
var phase := 0.0

func _process(delta: float) -> void:
	if moving:
		phase = fmod(phase + delta * 16.0, TAU * 100.0)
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

func _draw() -> void:
	var engine := kind == "locomotive"
	var dest := Rect2(-2, -40, 94, 65) if engine else Rect2(0, 5, 110, 76)
	var tint := Color("77716e") if damaged else Color.WHITE
	draw_rect(Rect2(-10, 6, 18, 5) if engine else Rect2(103, 58, 23, 5), Color("343c42"))
	draw_texture_rect_region(SHEET, dest, REGIONS[kind], tint)
	if moving:
		var hubs := [12, 26, 56, 68] if engine else [15, 30, 80, 95]
		for x in hubs:
			var center := Vector2(x, 18 if engine else 73)
			draw_line(center, center + Vector2.from_angle(phase) * 3, Color("b18c60"), 1.0, true)
		if engine:
			for i in range(5):
				var t := fmod(phase * 0.10 + i * 0.2, 1.0)
				draw_circle(Vector2(72 - t * 65, -35 - t * 42), 4 + t * 9, Color(0.25, 0.29, 0.32, (1.0 - t) * 0.45))
	for i in range(armor_level - 1):
		draw_rect(Rect2(10 + i * 17, 55, 14, 5), Color("19262b"))
		draw_rect(Rect2(11 + i * 17, 56, 12, 3), Color("f5b451"))

