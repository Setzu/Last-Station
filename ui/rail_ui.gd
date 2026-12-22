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
	return crop(preload("res://assets/sprites/convoy.png"), preload("res://entities/train_art.gd").REGIONS[kind])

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

static func popup_menu(menu: PopupMenu) -> void:
	if menu == null:
		return
	var panel := plate(Color("0e2227"), Color("c99853"), 6)
	panel.border_width_top = 2
	panel.shadow_color = Color(0, 0, 0, 0.55)
	panel.shadow_size = 8
	menu.add_theme_stylebox_override("panel", panel)
	var hover := plate(Color("244a50"), GOLD, 4)
	menu.add_theme_stylebox_override("hover", hover)
	menu.add_theme_color_override("font_color", PAPER)
	menu.add_theme_color_override("font_hover_color", GOLD)
	menu.add_theme_color_override("font_disabled_color", Color("7a8e91"))
	menu.add_theme_font_size_override("font_size", 14)

static func window(d: AcceptDialog, primary_ok := false, add_header := false) -> void:
	d.borderless = true
	d.exclusive = true
	var panel := plate(STEEL, Color("c99853"), 20)
	panel.border_width_top = 3
	panel.set_corner_radius_all(4)
	d.add_theme_stylebox_override("panel", panel)
	var border := plate(Color("163035"), GOLD, 1)
	border.set_corner_radius_all(4)
	d.add_theme_stylebox_override("embedded_border", border)
	d.add_theme_stylebox_override("embedded_unfocused_border", plate(Color("12262b"), Color("7f6a46"), 1))
	d.add_theme_color_override("title_color", GOLD)
	d.add_theme_font_size_override("title_font_size", 17)
	d.add_theme_constant_override("buttons_separation", 18)
	d.add_theme_constant_override("buttons_min_width", 142)
	d.add_theme_constant_override("buttons_min_height", 40)
	var msg := d.get_label()
	if msg != null and (add_header or d.dialog_text != ""):
		msg.add_theme_color_override("font_color", PAPER)
		msg.add_theme_font_size_override("font_size", 15)
		msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.custom_minimum_size.x = 380.0
	var ok := d.get_ok_button()
	ok.custom_minimum_size = Vector2(142, 40)
	ok.add_theme_font_size_override("font_size", 15)
	button(ok, null, 24, primary_ok)
	if d is ConfirmationDialog:
		var cancel: Button = (d as ConfirmationDialog).get_cancel_button()
		cancel.custom_minimum_size = Vector2(142, 40)
		cancel.add_theme_font_size_override("font_size", 15)
		button(cancel, null, 24, false)
	if add_header and not d.has_meta("styled_header"):
		d.set_meta("styled_header", true)
		var body := VBoxContainer.new()
		body.name = "StyledBody"
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_theme_constant_override("separation", 12)
		var hdr := VBoxContainer.new()
		hdr.name = "StyledHeader"
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_theme_constant_override("separation", 8)
		var title_lbl := Label.new()
		title_lbl.name = "TitleLabel"
		title_lbl.text = d.title.to_upper()
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 18)
		title_lbl.add_theme_color_override("font_color", GOLD)
		hdr.add_child(title_lbl)
		var sep := ColorRect.new()
		sep.custom_minimum_size.y = 1
		sep.color = Color("c9985388")
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(sep)
		body.add_child(hdr)
		var msg_lbl := Label.new()
		msg_lbl.name = "MessageLabel"
		msg_lbl.text = d.dialog_text
		msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg_lbl.custom_minimum_size = Vector2(430, 48)
		msg_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		msg_lbl.add_theme_color_override("font_color", PAPER)
		msg_lbl.add_theme_font_size_override("font_size", 15)
		msg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(msg_lbl)
		if msg != null:
			msg.hide()
		d.add_child(body)
		var sync := func() -> void:
			if is_instance_valid(title_lbl):
				title_lbl.text = d.title.to_upper()
			if is_instance_valid(msg_lbl):
				msg_lbl.text = d.dialog_text
			if msg != null and is_instance_valid(msg):
				msg.hide()
		d.about_to_popup.connect(sync)
		d.visibility_changed.connect(func() -> void:
			if d.visible:
				sync.call())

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
