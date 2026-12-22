extends ColorRect

signal chosen(mode: int)
signal canceled

const UI := preload("res://ui/rail_ui.gd")
const ART := preload("res://assets/ui/difficulty_cards.png")
const MODES := ["FACILE", "NORMAL", "DIFFICILE"]
const COLORS := [Color("79dcbb"), Color("ffb342"), Color("ff7352")]

var cards: Array[Button] = []

func _ready() -> void:
	color = Color("041517d9")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(self, "CHOISIS TA DIFFICULTÉ", Rect2(0, 27, 1280, 62), 40, UI.PAPER)
	_label(self, "Capital de départ, résistance des ennemis et intensité des intempéries", Rect2(0, 89, 1280, 30), 19, Color("d0ddd7"))
	for i in MODES.size():
		_add_card(i)
	var back := Button.new()
	back.name = "Back"
	back.text = "Retour"
	back.position = Vector2(539, 625)
	back.size = Vector2(202, 48)
	UI.button(back)
	add_child(back)
	back.pressed.connect(canceled.emit)
	for card in cards:
		card.focus_neighbor_bottom = card.get_path_to(back)
	back.focus_neighbor_top = back.get_path_to(cards[1])

func open() -> void:
	show()
	cards[1].grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		canceled.emit()

func _label(parent: Control, caption: String, area: Rect2, font_size: int, tint: Color) -> void:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = area.position
	label.size = area.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)

func _add_card(index: int) -> void:
	var accent: Color = COLORS[index]
	var card := Button.new()
	card.name = "Mode%d" % index
	card.size = Vector2(304, 442)
	card.position = Vector2(156 + index * 332, 150)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cash := str(SaveGame.STARTING_MONEY[index])
	if cash.length() > 3:
		cash = cash.insert(cash.length() - 3, " ")
	cash += " $"
	card.accessibility_name = MODES[index] + " — " + cash
	for state in ["normal", "hover", "pressed", "focus"]:
		var focus: bool = state == "focus"
		var style := UI.plate(UI.STEEL if state == "normal" else Color("204046"), accent, 0)
		style.set_border_width_all(2 if state == "normal" else 4)
		style.draw_center = not focus
		if focus:
			style.set_expand_margin_all(4)
		else:
			style.shadow_size = 9
			style.shadow_color = Color("00000080")
			style.shadow_offset = Vector2(0, 5)
		card.add_theme_stylebox_override(state, style)
	add_child(card)
	cards.append(card)
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.texture = UI.crop(ART, Rect2(index * 724 + 3, 3, 718, 718))
	picture.position = Vector2(6, 6)
	picture.size = Vector2(292, 292)
	card.add_child(picture)
	_label(card, MODES[index], Rect2(0, 309, 304, 36), 23, accent)
	_label(card, cash, Rect2(0, 342, 304, 58), 44, UI.PAPER)
	var descriptions := ["Moins de drones, météo clémente", "Menace et météo de référence", "Drones renforcés, météo sévère"]
	_label(card, descriptions[index], Rect2(0, 403, 304, 26), 15, UI.PAPER)
	card.mouse_entered.connect(card.grab_focus)
	card.pressed.connect(chosen.emit.bind(index))
