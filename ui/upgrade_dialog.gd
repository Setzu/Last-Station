extends AcceptDialog

const UI = preload("res://ui/rail_ui.gd")
const FRAME := Vector2i(500, 436)
var actions := VBoxContainer.new()
var scroll := ScrollContainer.new()
var preview := TextureRect.new()
var heading := Label.new()
var detail := Label.new()
var balance := Label.new()

func _ready() -> void:
	borderless = true
	unresizable = true
	exclusive = true
	UI.window(self)
	var close := get_ok_button()
	close.text = "Fermer"
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	preview.custom_minimum_size = Vector2(90, 58)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	header.add_child(preview)
	var captions := VBoxContainer.new()
	captions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	captions.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(captions)
	var row := HBoxContainer.new()
	captions.add_child(row)
	row.add_child(heading)
	row.add_child(balance)
	captions.add_child(detail)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label in [heading, balance, detail]:
		label.add_theme_font_size_override("font_size", 15 if label == detail else 18)
		label.add_theme_color_override("font_color", UI.GOLD if label == balance else UI.PAPER)
		if label != balance:
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	layout.add_child(scroll)
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 14
	bar.add_theme_stylebox_override("scroll", UI.plate(Color("192e32"), Color("385458"), 1))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.plate(UI.GOLD if state != "grabber" else Color("c49451"), UI.GOLD, 4))
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 7)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inset)
	inset.add_child(actions)
	bar.visibility_changed.connect(func():
		inset.add_theme_constant_override("margin_right", 8 if bar.visible else 0))

func present() -> void:
	scroll.scroll_vertical = 0
	popup_centered(FRAME)
