extends PanelContainer
## Cadre commun aux trois étapes du voyage.
const UI := preload("res://ui/rail_ui.gd")
const POSTERS := preload("res://assets/ui/journey_panels.png")
enum Scene { PAUSE, DEFEAT, ARRIVAL }
const ACCENTS := [Color("76d7c3"), Color("ff7754"), UI.GOLD]
const DIM := Color("031217d9")

static func label(caption: String, size: int, tint: Color) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", tint)
	return item

func setup(box: VBoxContainer, scene: Scene, heading: String) -> void:
	var accent: Color = ACCENTS[scene]
	var frame := UI.plate(Color("0b2025"), accent, 2)
	frame.shadow_color = Color("00000095")
	frame.shadow_size = 16
	frame.shadow_offset = Vector2(0, 8)
	add_theme_stylebox_override("panel", frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	var poster := TextureRect.new()
	poster.texture = UI.crop(POSTERS, Rect2(4 + 591 * scene, 2, 583, 883))
	poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	poster.custom_minimum_size = Vector2(350, 526)
	row.add_child(poster)
	var margins := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 34 if edge in ["left","right"] else 26)
	row.add_child(margins)
	if box.get_parent():
		box.reparent(margins, false)
	else:
		margins.add_child(box)
	box.custom_minimum_size = Vector2(400, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	var title := label(heading, 37, UI.PAPER)
	box.add_child(title)
	box.move_child(title, 0)
	var stripe := ColorRect.new()
	stripe.color = accent
	stripe.custom_minimum_size.y = 3
	box.add_child(stripe)
	box.move_child(stripe, 1)

static func action(button: Button, icon: Texture2D, primary := false) -> void:
	UI.button(button, icon, 23, primary)
	button.custom_minimum_size.y = 50
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("icon_normal_color", UI.STEEL if primary else UI.PAPER)
	button.add_theme_color_override("icon_focus_color", UI.STEEL if primary else UI.PAPER)
	button.add_theme_color_override("icon_hover_color", UI.STEEL)
	button.add_theme_color_override("icon_pressed_color", UI.STEEL)

static func stat(box: VBoxContainer, caption: String, icon: Texture2D) -> Label:
	var line := PanelContainer.new()
	line.add_theme_stylebox_override("panel", UI.plate(Color("163137"), Color("27484a"), 8))
	box.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	line.add_child(row)
	var pic := TextureRect.new()
	pic.texture = icon
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size = Vector2(38, 32)
	row.add_child(pic)
	var key := label(caption, 17, UI.PAPER)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	var value := label("", 21, UI.GOLD)
	row.add_child(value)
	return value
