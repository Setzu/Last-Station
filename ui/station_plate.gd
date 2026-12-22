extends Button

const SIGNS := [
	preload("res://assets/ui/workshop.svg"),
	preload("res://assets/ui/garage.svg"),
	preload("res://assets/ui/trade.svg"),
]
const BAY_CENTERS := [451, 640, 829]
const FONT_SIZE := 14
var available := false:
	set(value):
		if available != value:
			available = value
			queue_redraw()

var _index: int
var _plate := StyleBoxFlat.new()
var _halo := Sprite2D.new()
var _fade: Tween


func _init(index: int, title: String) -> void:
	_index = index
	name = title
	accessibility_name = title
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size = Vector2(196, 32)
	position = Vector2(337 + index * 205, 298)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# La plaque et son contenu bougent ensemble, la zone de clic reste fixe.
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)
	_plate.set_corner_radius_all(4)
	_plate.set_border_width_all(1)
	_plate.shadow_size = 2
	_plate.shadow_offset = Vector2(0, 2)
	_plate.shadow_color = Color("050a0dd0")

	var glow := GradientTexture2D.new()
	glow.width = 192
	glow.height = 76
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1, 0.5)
	glow.gradient = Gradient.new()
	glow.gradient.offsets = PackedFloat32Array([0, 0.5, 1])
	glow.gradient.colors = PackedColorArray([Color("ffb64f90"), Color("ff922c50"), Color("ff790000")])
	_halo.texture = glow
	_halo.position = Vector2(BAY_CENTERS[index], 351) - position
	_halo.show_behind_parent = true
	_halo.modulate.a = 0
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo.material = light
	add_child(_halo)
	mouse_entered.connect(_light_bay.bind(true))
	mouse_exited.connect(_light_bay.bind(false))


func _light_bay(active: bool) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_halo, "modulate:a", 1.0 if active and not disabled else 0.0, 0.14)


func _draw() -> void:
	var down := is_pressed() and not disabled
	var hot := not disabled and (is_hovered() or down or has_focus(true))
	_halo.visible = not disabled
	var offset := Vector2(0, 2 if down else 0)
	draw_set_transform(offset)
	_plate.bg_color = Color("091419") if down else Color("20353a") if hot else Color("111e23")
	_plate.border_color = Color("ffb43d") if hot else Color("ae824e")
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	draw_line(Vector2(4, 1.5), Vector2(size.x - 4, 1.5), Color("050d11") if down else Color("ffffff42"))
	draw_line(Vector2(4, size.y - 1.5), size - Vector2(4, 1.5), Color("03090b"))

	var ink := Color("fff9df") if hot else Color("f5e4bd")
	if disabled:
		ink = Color("948f80")
	var font := get_theme_font("font")
	var title := tr(accessibility_name)
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var x := roundf((size.x - width - 30) / 2)
	var baseline := roundf((size.y - font.get_height(FONT_SIZE)) / 2 + font.get_ascent(FONT_SIZE))
	draw_texture_rect(SIGNS[_index], Rect2(x, 6, 20, 20), false, ink)
	draw_string(font, Vector2(x + 30, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
	for px in [9, 187]:
		var pin := Vector2(px, 9)
		draw_circle(pin, 2.8, Color("060f13"), true, -1, true)
		if px == 187 and available and not disabled:
			for radius in [8, 6, 4]:
				draw_circle(pin, radius, Color("ff9f2130"), true, -1, true)
			draw_circle(pin, 2.6, Color("ffb738"), true, -1, true)
			draw_circle(pin, 1.4, Color("fff3af"), true, -1, true)
		else:
			draw_circle(pin, 1.6, Color("927451"), true, -1, true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()
