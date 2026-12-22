class_name SurvivalMenu
extends ColorRect
## Écran de configuration du mode Survie : difficulté dédiée au mode Survie
## et sélection facultative/cumulable des 12 handicaps pour augmenter le score.

signal launched(handicap_ids: Array)
signal canceled()

const UI := preload("res://ui/rail_ui.gd")

var config := SurvivalConfig.new()
var cards: Dictionary = {}
var _checks: Dictionary = {}
var _count_label: Label
var _mult_label: Label
var _category_label: Label
var _grid: GridContainer
var _last_touch_msec := -1000


func _ready() -> void:
	color = Color("041517ea")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# --- En-tête ---
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	root.add_child(header)

	var title := Label.new()
	title.text = "MODE SURVIE — CONFIGURATION"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Difficulté dédiée au mode Survie  •  Activez des handicaps facultatifs pour augmenter votre score"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color("d4e2de"))
	header.add_child(subtitle)

	# --- Barre récapitulative en temps réel ---
	var summary_panel := PanelContainer.new()
	summary_panel.add_theme_stylebox_override("panel", UI.plate(Color("132d33"), Color("4a6b70"), 8))
	root.add_child(summary_panel)

	var summary_row := HBoxContainer.new()
	summary_row.add_theme_constant_override("separation", 14)
	summary_row.alignment = BoxContainer.ALIGNMENT_CENTER
	summary_panel.add_child(summary_row)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 16)
	_count_label.add_theme_color_override("font_color", UI.PAPER)
	summary_row.add_child(_count_label)

	_mult_label = Label.new()
	_mult_label.add_theme_font_size_override("font_size", 18)
	_mult_label.add_theme_color_override("font_color", UI.GOLD)
	summary_row.add_child(_mult_label)

	_category_label = Label.new()
	_category_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_label.add_theme_font_size_override("font_size", 14)
	_category_label.add_theme_color_override("font_color", Color("79dcbb"))
	summary_row.add_child(_category_label)

	var reset_btn := Button.new()
	reset_btn.text = "Réinitialiser"
	reset_btn.custom_minimum_size = Vector2(138, 36)
	reset_btn.add_theme_font_size_override("font_size", 13)
	UI.button(reset_btn)
	reset_btn.pressed.connect(func():
		config.set_all(false)
		_refresh_all()
	)
	summary_row.add_child(reset_btn)

	var all_btn := Button.new()
	all_btn.text = "Tout activer"
	all_btn.custom_minimum_size = Vector2(138, 36)
	all_btn.add_theme_font_size_override("font_size", 13)
	UI.button(all_btn)
	all_btn.pressed.connect(func():
		config.set_all(true)
		_refresh_all()
	)
	summary_row.add_child(all_btn)

	# --- Grille responsive des 12 handicaps ---
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	config.configure_for_new_run(true, [])
	config.locked = false
	for h in config.catalog:
		_build_card(h)

	# --- Barre d'actions inférieure ---
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 18)
	root.add_child(footer)

	var back_btn := Button.new()
	back_btn.text = "Retour"
	back_btn.custom_minimum_size = Vector2(200, 48)
	back_btn.add_theme_font_size_override("font_size", 17)
	UI.button(back_btn, preload("res://assets/ui/exit.svg"), 22)
	back_btn.pressed.connect(func(): canceled.emit())
	footer.add_child(back_btn)

	var start_btn := Button.new()
	start_btn.text = "Lancer la survie"
	start_btn.custom_minimum_size = Vector2(280, 48)
	start_btn.add_theme_font_size_override("font_size", 18)
	UI.button(start_btn, UI.icon(5), 28, true)
	start_btn.pressed.connect(func(): launched.emit(config.active_ids.duplicate()))
	footer.add_child(start_btn)

	_refresh_all()


func open(initial_ids: Array = []) -> void:
	config.configure_for_new_run(true, initial_ids)
	config.locked = false
	_refresh_all()
	show()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		canceled.emit()


func _is_dedup_press(event: InputEvent) -> bool:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_touch_msec = now
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return now - _last_touch_msec >= 220
	return false


func _build_card(h: SurvivalHandicap) -> void:
	var card := Button.new()
	card.set_meta("manual_menu_click", true)
	card.custom_minimum_size = Vector2(270, 146)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = "%s (%s)\n%s" % [h.display_name, h.bonus_label(), h.description]
	_grid.add_child(card)
	cards[h.id] = card

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	card.add_child(pad)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 5)
	pad.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)

	var icon := TextureRect.new()
	icon.texture = h.load_icon()
	icon.custom_minimum_size = Vector2(58, 58)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(icon)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.alignment = BoxContainer.ALIGNMENT_CENTER
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_theme_constant_override("separation", 3)
	top.add_child(title_col)

	var name_lbl := Label.new()
	name_lbl.text = h.display_name
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", UI.PAPER)
	title_col.add_child(name_lbl)

	var bonus_lbl := Label.new()
	bonus_lbl.text = "Score " + h.bonus_label()
	bonus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_lbl.add_theme_font_size_override("font_size", 12)
	bonus_lbl.add_theme_color_override("font_color", UI.GOLD)
	title_col.add_child(bonus_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = h.description
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override("font_color", Color("d2deda"))
	col.add_child(desc_lbl)

	var check := Label.new()
	check.text = "✓"
	check.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	check.offset_left = -32
	check.offset_right = -6
	check.offset_top = 6
	check.offset_bottom = 32
	check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	check.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	check.add_theme_font_size_override("font_size", 15)
	check.add_theme_color_override("font_color", UI.STEEL)
	var cs := StyleBoxFlat.new()
	cs.bg_color = UI.GOLD
	cs.set_corner_radius_all(13)
	cs.border_color = Color("fff0c4")
	cs.set_border_width_all(1)
	check.add_theme_stylebox_override("normal", cs)
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.visible = false
	card.add_child(check)
	_checks[h.id] = check

	card.gui_input.connect(func(ev: InputEvent):
		if _is_dedup_press(ev):
			card.accept_event()
			AudioSettings.play_menu_click()
			config.toggle(h.id)
			_refresh_all()
	)


func _refresh_all() -> void:
	for h in config.catalog:
		var is_on := config.has(h.id)
		var card: Button = cards[h.id]
		var border := UI.GOLD if is_on else Color("3b575c")
		var bg := Color("1f4247") if is_on else Color("102429")
		for st in ["normal", "hover", "focus", "pressed"]:
			var sb := UI.plate(bg if st == "normal" else bg.lightened(0.08), border if is_on or st != "normal" else Color("3b575c"), 0)
			sb.set_border_width_all(3 if is_on else 1)
			sb.set_corner_radius_all(5)
			card.add_theme_stylebox_override(st, sb)
		_checks[h.id].visible = is_on

	var n := config.count()
	_count_label.text = "%d / %d handicaps actifs" % [n, config.catalog.size()]
	_mult_label.text = "Multiplicateur : ×%.2f" % config.score_multiplier()
	var syn_pct := roundi(config.synergy_bonus() * 100.0)
	if n == 0:
		_category_label.text = "Classement : Distance (standard)"
		_category_label.add_theme_color_override("font_color", Color("79dcbb"))
	elif config.has_all_initial():
		_category_label.text = "Défi suprême (12/12)  •  Synergie +%d %%" % syn_pct
		_category_label.add_theme_color_override("font_color", Color("ff9e52"))
	elif syn_pct > 0:
		_category_label.text = "Challenge  •  Bonus synergie +%d %%" % syn_pct
		_category_label.add_theme_color_override("font_color", UI.GOLD)
	else:
		_category_label.text = "Classement : Challenge (score pondéré)"
		_category_label.add_theme_color_override("font_color", UI.GOLD)
