extends Node2D

const WOOD := preload("res://assets/environment/platform_sign.svg")
const DETAILS := {
	"Vallée centrale": preload("res://assets/environment/platform_sign_desert.svg"),
	"Col du Nord": preload("res://assets/environment/platform_sign_snow.svg"),
	"Plaine du Sud": preload("res://assets/environment/platform_sign_cherry.svg"),
	"Forêt tropicale": preload("res://assets/environment/platform_sign_jungle.svg"),
	"Côte maritime": preload("res://assets/environment/platform_sign_coast.svg"),
	"Terres volcaniques": preload("res://assets/environment/platform_sign_volcanic.svg"),
	"Zone industrielle": preload("res://assets/environment/platform_sign_industrial.svg"),
}
const FRAME := Rect2(-90, -62, 180, 122)
var _number: int
var _country: String
var _details: Texture2D
var _paint := FontVariation.new()

func _init() -> void:
	_paint.base_font = ThemeDB.fallback_font
	_paint.variation_embolden = 0.55
	_paint.spacing_glyph = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func set_destination(number: int, country: String, biome: String) -> void:
	_number = number
	_country = country.to_upper()
	_details = DETAILS.get(biome)
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(WOOD, FRAME, false)
	if _details:
		draw_texture_rect(_details, FRAME, false)
	_lettering(tr("GARE %d") % _number, -13, 14)
	_lettering(tr(_country), 14, 18)

func _lettering(caption: String, y: int, pixels: int) -> void:
	while pixels > 9 and _paint.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > 132:
		pixels -= 1
	var origin := Vector2(-66, y + roundf((_paint.get_ascent(pixels) - _paint.get_descent(pixels)) / 2))
	draw_string(_paint, origin + Vector2(0, 1), caption, HORIZONTAL_ALIGNMENT_CENTER, 132, pixels, Color("21120f"))
	draw_string(_paint, origin, caption, HORIZONTAL_ALIGNMENT_CENTER, 132, pixels, Color("fff0ca"))

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()
