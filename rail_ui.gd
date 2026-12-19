extends RefCounted

# Les clés historiques restent celles des sauvegardes et de la musique.
const COUNTRIES := {
	"Vallée centrale": "États-Unis", "Col du Nord": "Canada", "Plaine du Sud": "Japon",
	"Forêt tropicale": "Brésil", "Côte maritime": "Portugal",
	"Terres volcaniques": "Islande", "Zone industrielle": "Allemagne"
}
const ICONS := preload("res://assets/ui/equipment.png")
const GOLD := Color("ffbd57")
const PAPER := Color("fff0d1")
const STEEL := Color("10252a")

static func crop(sheet: Texture2D, frame: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = sheet
	texture.region = frame
	texture.filter_clip = true
	return texture

static func icon(index: int) -> AtlasTexture:
	return crop(ICONS, Rect2((index % 3) * 418, floori(index / 3.0) * 418, 418, 418))

static func wagon(kind: String) -> AtlasTexture:
	return crop(preload("res://assets/sprites/convoy.png"), preload("res://train_art.gd").REGIONS[kind])

static func weapon(kind: int) -> AtlasTexture:
	return crop(preload("res://assets/sprites/turrets.png"), Turret.FRAMES[kind])

static func plate(bg: Color, edge: Color, margin := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(margin)
	return s

static func button(b: Button, art: Texture2D = null, width := 28, primary := false) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if art:
		b.icon = art
		b.add_theme_constant_override("icon_max_width", width)
		b.add_theme_constant_override("h_separation", 12)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal", "hover", "pressed", "disabled"]:
		var bg := Color("214147")
		var edge := Color("587273")
		var ink := PAPER
		if state == "disabled":
			bg = Color("192e32")
			edge = Color("384d4f")
			ink = Color("afbfbc")
		elif primary or state != "normal":
			bg = Color("ffdb88") if state == "hover" else (Color("df8432") if state == "pressed" else GOLD)
			edge = Color("ffe6ac")
			ink = STEEL
		var style := plate(bg, edge, 4)
		style.border_width_left = 3
		style.content_margin_left = 10
		style.content_margin_right = 10
		b.add_theme_stylebox_override(state, style)
		b.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", ink)
	b.add_theme_color_override("font_focus_color", STEEL if primary else PAPER)
	b.add_theme_color_override("icon_disabled_color", Color("ffffffcc"))
	var focus := plate(Color.TRANSPARENT, GOLD, 0)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)

static func window(d: AcceptDialog) -> void:
	var panel := plate(STEEL, Color("bc9157"), 16)
	panel.border_width_top = 3
	d.add_theme_stylebox_override("panel", panel)
	d.add_theme_stylebox_override("embedded_border", plate(Color("203a3c"), GOLD, 1))
	d.add_theme_color_override("title_color", PAPER)
	d.get_label().add_theme_color_override("font_color", PAPER)
	button(d.get_ok_button())
	if d is ConfirmationDialog:
		button(d.get_cancel_button())

static func heading(parent: Container, title: String, art: Texture2D, width := 76) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(width, 54)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.texture = art
	row.add_child(pic)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", GOLD)
	row.add_child(label)
	return label
