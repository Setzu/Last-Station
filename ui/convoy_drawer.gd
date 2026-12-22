class_name ConvoyDrawer
extends PanelContainer
## Panneau contextuel non modal positionné sous les rails, au-dessus du HUD inférieur.
## Affiche les niveaux d'amélioration indépendants, les cases de progression,
## les paliers de maîtrise (Survie), l'état MAX et des tooltips détaillées
## (survol PC + appui prolongé mobile sans achat accidentel).

signal close_requested()
signal action_pressed(action_id: String, payload: Variant)

const UI = preload("res://ui/rail_ui.gd")
const PANEL_HEIGHT := 204.0
const FOOTER_CLEARANCE := 80.0
const SIDE_MARGIN := 16.0
const OPEN_DURATION := 0.145
const CLOSE_DURATION := 0.115
const SLIDE_OFFSET := 8.0
const LONG_PRESS_DURATION := 0.42

var is_open := false
var _closing := false
var _anim_t := 0.0
var _anim_start_offset := 0.0
var _anim_target_offset := 0.0
var _anim_start_alpha := 0.0
var _anim_target_alpha := 1.0
var _last_usec := 0

var _preview: TextureRect
var _title_label: Label
var _subtitle_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _armor_label: Label
var _stats_label: Label
var _move_row: HBoxContainer
var _move_left_btn: Button
var _move_right_btn: Button
var _actions_host: HBoxContainer
var _close_btn: Button
var _actions_scroll: ScrollContainer
var _hint_label: Label
var _hint_tween: Tween
var _last_mode := ""
var _last_target_id := ""

# Tooltips enrichies (flottantes, jamais coupées par les bords de l'écran)
var _tooltip_layer: CanvasLayer
var _tooltip_panel: PanelContainer
var _tooltip_title: Label
var _tooltip_body: Label
var _tooltip_anchor: Control
var _long_press_btn: Control
var _long_press_timer := 0.0
var _long_press_text := ""
var _long_press_title := ""
var _long_press_fired := false

# Flash visuel après achat d'une amélioration
var _pending_flash_key := ""
var _pending_flash_idx := -1
var _pending_flash_all := false


func _init() -> void:
	name = "ConvoyDrawer"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	modulate.a = 0.0
	z_index = 40

	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = SIDE_MARGIN
	offset_right = -SIDE_MARGIN
	offset_bottom = -FOOTER_CLEARANCE
	offset_top = -(FOOTER_CLEARANCE + PANEL_HEIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("0e2227f5")
	panel_style.border_color = UI.GOLD
	panel_style.set_border_width_all(1)
	panel_style.border_width_top = 3
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	panel_style.shadow_color = Color(0, 0, 0, 0.48)
	panel_style.shadow_size = 10
	panel_style.shadow_offset = Vector2(0, -2)
	add_theme_stylebox_override("panel", panel_style)

	var main_row := HBoxContainer.new()
	main_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 10)
	add_child(main_row)

	# --- Zone 1 : Identité, PV, blindage, statistique principale ---
	var identity := VBoxContainer.new()
	identity.custom_minimum_size = Vector2(214, 0)
	identity.size_flags_vertical = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 4)
	main_row.add_child(identity)

	var id_top := HBoxContainer.new()
	id_top.add_theme_constant_override("separation", 8)
	identity.add_child(id_top)

	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(68, 46)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	id_top.add_child(_preview)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.alignment = BoxContainer.ALIGNMENT_CENTER
	title_col.add_theme_constant_override("separation", 1)
	id_top.add_child(title_col)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 14)
	_title_label.add_theme_color_override("font_color", UI.GOLD)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 11)
	_subtitle_label.add_theme_color_override("font_color", Color("d5e0dd"))
	_subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_col.add_child(_subtitle_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	identity.add_child(hp_row)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(96, 9)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hp_bar.show_percentage = false
	_hp_bar.add_theme_stylebox_override("background", UI.plate(Color("071519"), Color("415d62"), 0))
	hp_row.add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 11)
	_hp_label.add_theme_color_override("font_color", UI.PAPER)
	hp_row.add_child(_hp_label)

	_armor_label = Label.new()
	_armor_label.add_theme_font_size_override("font_size", 11)
	_armor_label.add_theme_color_override("font_color", Color("9fd6ec"))
	identity.add_child(_armor_label)

	_stats_label = Label.new()
	_stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.add_theme_font_size_override("font_size", 11)
	_stats_label.add_theme_color_override("font_color", Color("e4decb"))
	identity.add_child(_stats_label)

	_move_row = HBoxContainer.new()
	_move_row.add_theme_constant_override("separation", 6)
	identity.add_child(_move_row)

	_move_left_btn = _make_simple_button("◄ Queue", "Rapprocher ce wagon de la queue du train.", false, 26)
	_move_left_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_left_btn.pressed.connect(func(): action_pressed.emit("move", 1))
	_move_row.add_child(_move_left_btn)

	_move_right_btn = _make_simple_button("Loco ►", "Rapprocher ce wagon de la locomotive.", false, 26)
	_move_right_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_right_btn.pressed.connect(func(): action_pressed.emit("move", -1))
	_move_row.add_child(_move_right_btn)

	var divider := ColorRect.new()
	divider.custom_minimum_size.x = 1
	divider.color = Color("3c595e")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.add_child(divider)

	# --- Zone 2 : Groupes d'actions horizontaux ---
	var actions_col := VBoxContainer.new()
	actions_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_col.add_theme_constant_override("separation", 2)
	main_row.add_child(actions_col)

	_actions_scroll = ScrollContainer.new()
	_actions_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_actions_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	actions_col.add_child(_actions_scroll)

	_actions_host = HBoxContainer.new()
	_actions_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_actions_host.add_theme_constant_override("separation", 10)
	_actions_scroll.add_child(_actions_host)

	_hint_label = Label.new()
	_hint_label.visible = false
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", UI.GOLD)
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	actions_col.add_child(_hint_label)

	var close_col := VBoxContainer.new()
	close_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	main_row.add_child(close_col)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(34, 34)
	_close_btn.tooltip_text = "Fermer le panneau (Échap)"
	_close_btn.add_theme_font_size_override("font_size", 15)
	UI.button(_close_btn)
	_close_btn.pressed.connect(func(): close_requested.emit())
	close_col.add_child(_close_btn)


func _ready() -> void:
	_tooltip_layer = CanvasLayer.new()
	_tooltip_layer.layer = 95
	add_child(_tooltip_layer)

	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.add_theme_stylebox_override("panel", preload("res://assets/ui/tooltip_frame.tres"))
	_tooltip_layer.add_child(_tooltip_panel)

	var t_box := VBoxContainer.new()
	t_box.custom_minimum_size.x = 250.0
	t_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_box.add_theme_constant_override("separation", 4)
	_tooltip_panel.add_child(t_box)

	_tooltip_title = Label.new()
	_tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_title.add_theme_font_size_override("font_size", 13)
	_tooltip_title.add_theme_color_override("font_color", UI.GOLD)
	t_box.add_child(_tooltip_title)

	_tooltip_body = Label.new()
	_tooltip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_body.custom_minimum_size.x = 250.0
	_tooltip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_body.add_theme_font_size_override("font_size", 12)
	_tooltip_body.add_theme_color_override("font_color", UI.PAPER)
	t_box.add_child(_tooltip_body)


func queue_upgrade_flash(key: String, idx: int, all := false) -> void:
	_pending_flash_key = key
	_pending_flash_idx = idx
	_pending_flash_all = all


func show_notice(text: String) -> void:
	_show_hint(text)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()


func _process(_delta: float) -> void:
	if _last_usec == 0:
		_last_usec = Time.get_ticks_usec()
		return
	var now := Time.get_ticks_usec()
	var real_dt := clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now

	if _long_press_btn != null and is_instance_valid(_long_press_btn) and not _long_press_fired:
		_long_press_timer += real_dt
		if _long_press_timer >= LONG_PRESS_DURATION:
			_long_press_fired = true
			_show_tooltip(_long_press_btn, _long_press_title, _long_press_text)

	if _anim_t >= 1.0:
		return
	var dur := CLOSE_DURATION if _closing else OPEN_DURATION
	_anim_t = minf(1.0, _anim_t + real_dt / maxf(0.01, dur))
	var eased := (pow(_anim_t, 2.2) if _closing else 1.0 - pow(1.0 - _anim_t, 2.5))
	var slide := lerpf(_anim_start_offset, _anim_target_offset, eased)
	var alpha := lerpf(_anim_start_alpha, _anim_target_alpha, eased)
	offset_bottom = -FOOTER_CLEARANCE + slide
	offset_top = -(FOOTER_CLEARANCE + PANEL_HEIGHT) + slide
	modulate.a = alpha
	if _anim_t >= 1.0 and _closing:
		_closing = false
		visible = false


func show_wagon(data: Dictionary) -> void:
	_hide_tooltip()
	_populate_wagon(data)
	var new_id := "wagon:" + str(data.get("id", ""))
	var switching := is_open and not _closing and visible
	_last_mode = "wagon"
	_last_target_id = new_id
	if not switching:
		_begin_open()


func show_locomotive(data: Dictionary) -> void:
	_hide_tooltip()
	_populate_locomotive(data)
	var switching := is_open and not _closing and visible
	_last_mode = "locomotive"
	_last_target_id = "locomotive"
	if not switching:
		_begin_open()


func close_drawer(immediate := false) -> void:
	_hide_tooltip()
	_long_press_btn = null
	if not is_open and not visible:
		return
	is_open = false
	_last_mode = ""
	_last_target_id = ""
	if immediate:
		_closing = false
		_anim_t = 1.0
		visible = false
		modulate.a = 0.0
		offset_bottom = -FOOTER_CLEARANCE
		offset_top = -(FOOTER_CLEARANCE + PANEL_HEIGHT)
		return
	_closing = true
	_last_usec = Time.get_ticks_usec()
	_anim_t = 0.0
	_anim_start_offset = offset_bottom + FOOTER_CLEARANCE
	_anim_target_offset = SLIDE_OFFSET
	_anim_start_alpha = modulate.a
	_anim_target_alpha = 0.0


func _begin_open() -> void:
	is_open = true
	_closing = false
	visible = true
	_last_usec = Time.get_ticks_usec()
	_anim_t = 0.0
	_anim_start_offset = SLIDE_OFFSET
	_anim_target_offset = 0.0
	_anim_start_alpha = 0.0
	_anim_target_alpha = 1.0
	offset_bottom = -FOOTER_CLEARANCE + SLIDE_OFFSET
	offset_top = -(FOOTER_CLEARANCE + PANEL_HEIGHT) + SLIDE_OFFSET
	modulate.a = 0.0


func _set_hp_visual(hp: int, max_hp: int) -> void:
	_hp_bar.max_value = maxi(1, max_hp)
	_hp_bar.value = clampi(hp, 0, max_hp)
	var ratio := float(hp) / float(maxi(1, max_hp))
	var col := Color(0.3, 0.85, 0.3) if ratio > 0.5 else (Color(0.95, 0.65, 0.2) if ratio > 0.25 else Color(0.9, 0.25, 0.2))
	_hp_bar.add_theme_stylebox_override("fill", UI.plate(col, col, 0))
	_hp_label.text = "%d/%d" % [hp, max_hp]


func _clear_actions() -> void:
	for child in _actions_host.get_children():
		child.queue_free()


func _make_group(title: String, min_width := 240.0) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = min_width
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)

	var header := Label.new()
	header.text = title
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override("font_color", Color("c9b485"))
	col.add_child(header)

	_actions_host.add_child(col)
	return col


func _show_tooltip(anchor: Control, title: String, body: String) -> void:
	if _tooltip_panel == null or not is_instance_valid(anchor) or body == "":
		return
	_tooltip_anchor = anchor
	_tooltip_title.text = title
	_tooltip_body.text = body
	_tooltip_panel.visible = true
	_tooltip_panel.reset_size()
	call_deferred("_position_tooltip")


func _position_tooltip() -> void:
	if _tooltip_panel == null or not _tooltip_panel.visible or _tooltip_anchor == null or not is_instance_valid(_tooltip_anchor):
		return
	var vp := get_viewport_rect().size
	var t_size := _tooltip_panel.get_combined_minimum_size()
	var a_rect := _tooltip_anchor.get_global_rect()
	var x := clampf(a_rect.position.x + (a_rect.size.x - t_size.x) * 0.5, 8.0, maxf(8.0, vp.x - t_size.x - 8.0))
	var y := a_rect.position.y - t_size.y - 8.0
	if y < 8.0:
		y = minf(vp.y - t_size.y - 8.0, a_rect.end.y + 8.0)
	_tooltip_panel.position = Vector2(x, y)


func _hide_tooltip() -> void:
	_tooltip_anchor = null
	if _tooltip_panel != null:
		_tooltip_panel.visible = false


func _bind_tooltip(ctrl: Control, title: String, body: String) -> void:
	if body == "":
		return
	ctrl.mouse_entered.connect(func(): _show_tooltip(ctrl, title, body))
	ctrl.mouse_exited.connect(_hide_tooltip)
	ctrl.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch:
			if ev.pressed:
				_long_press_btn = ctrl
				_long_press_title = title
				_long_press_text = body
				_long_press_timer = 0.0
				_long_press_fired = false
			else:
				if _long_press_btn == ctrl:
					_long_press_btn = null
					if _long_press_fired:
						ctrl.accept_event()
						_long_press_fired = false
	)


func _make_simple_button(label: String, hint: String, primary := false, min_height := 62.0, icon_tex: Texture2D = null, tip_title := "") -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = min_height
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 11)
	UI.button(b, icon_tex, 16, primary)
	b.add_theme_constant_override("h_separation", 5)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(st) as StyleBoxFlat
		if sb != null:
			var dup := sb.duplicate() as StyleBoxFlat
			dup.content_margin_left = 6
			dup.content_margin_right = 6
			dup.content_margin_top = 4
			dup.content_margin_bottom = 4
			b.add_theme_stylebox_override(st, dup)
	if hint != "":
		_bind_tooltip(b, tip_title if tip_title != "" else label.replace("\n", " "), hint)
	return b


## Crée un bouton d'amélioration enrichi : illustration, intitulé explicite,
## compteur numérique / palier, rangée de cases UpgradePips, gain immédiat
## et prix (ou badge MAX / indisponible / handicap).
func _make_upgrade_button(cfg: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(142, 68)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var state: String = str(cfg.get("state", "available")) # available | unaffordable | locked | handicap | max
	var accent: Color = cfg.get("accent", UI.GOLD)
	var is_primary: bool = bool(cfg.get("primary", false))
	var is_clickable: bool = state == "available"
	b.disabled = not is_clickable

	# Style distinct selon les 5 états demandés.
	for st in ["normal", "hover", "pressed", "disabled"]:
		var bg := Color("1f3f45")
		var edge := accent if state == "max" else Color("587273")
		var left_w := 3
		if state == "max":
			bg = Color("2b2413")
			edge = UI.GOLD
			left_w = 3
		elif state == "handicap":
			bg = Color("2a1a1d")
			edge = Color("824349")
			left_w = 3
		elif state == "locked":
			bg = Color("18282c")
			edge = Color("3a4d50")
			left_w = 2
		elif state == "unaffordable":
			bg = Color("182d31")
			edge = Color("4b5e61")
			left_w = 3
		elif is_primary:
			bg = Color("2e4d3a") if st == "normal" else (Color("3a624a") if st == "hover" else Color("233b2d"))
			edge = accent
		elif st == "hover":
			bg = Color("2b545c")
			edge = accent
		elif st == "pressed":
			bg = Color("193237")
			edge = accent
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = edge
		sb.set_border_width_all(2 if state == "max" else 1)
		sb.border_width_left = left_w
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 7
		sb.content_margin_right = 7
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		b.add_theme_stylebox_override(st, sb)
	var focus := UI.plate(Color.TRANSPARENT, UI.GOLD, 0)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 7
	v.offset_right = -7
	v.offset_top = 5
	v.offset_bottom = -5
	v.add_theme_constant_override("separation", 3)
	b.add_child(v)

	# Ligne 1 : icône + titre + compteur / palier
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 5)
	v.add_child(top)

	var icon_tex: Texture2D = cfg.get("icon")
	if icon_tex != null:
		var pic := TextureRect.new()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.custom_minimum_size = Vector2(16, 16)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.texture = icon_tex
		pic.modulate = Color(1, 1, 1, 0.55 if state in ["locked", "handicap"] else 1.0)
		top.add_child(pic)

	var title_lbl := Label.new()
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.text = str(cfg.get("title", ""))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_font_size_override("font_size", 11)
	var title_col := UI.GOLD if state == "max" else (UI.PAPER if state == "available" else (Color("f09c9c") if state == "handicap" else Color("bfd0cd")))
	title_lbl.add_theme_color_override("font_color", title_col)
	top.add_child(title_lbl)

	var badge_lbl := Label.new()
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.text = str(cfg.get("counter_text", ""))
	badge_lbl.add_theme_font_size_override("font_size", 10)
	badge_lbl.add_theme_color_override("font_color", UI.GOLD if state == "max" else accent)
	top.add_child(badge_lbl)

	# Ligne 2 : cases de progression
	var pips := UpgradePips.new()
	pips.configure(
		int(cfg.get("pip_total", 10)),
		int(cfg.get("pip_filled", 0)),
		accent,
		state in ["available", "unaffordable"],
		state == "max"
	)
	v.add_child(pips)

	var flash_key := str(cfg.get("flash_key", ""))
	if flash_key != "" and flash_key == _pending_flash_key:
		pips.trigger_purchase_flash(_pending_flash_idx, _pending_flash_all or state == "max")
		_pending_flash_key = ""
		_pending_flash_idx = -1
		_pending_flash_all = false

	# Ligne 3 : gain immédiat + prix / statut
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 4)
	v.add_child(bottom)

	var gain_lbl := Label.new()
	gain_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gain_lbl.text = str(cfg.get("gain_text", ""))
	gain_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gain_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gain_lbl.add_theme_font_size_override("font_size", 10)
	gain_lbl.add_theme_color_override("font_color", Color("9fe3b0") if state in ["available", "unaffordable"] else Color("9db0ae"))
	bottom.add_child(gain_lbl)

	var price_lbl := Label.new()
	price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_lbl.text = str(cfg.get("right_text", ""))
	price_lbl.add_theme_font_size_override("font_size", 11)
	var p_col := UI.GOLD
	if state == "unaffordable":
		p_col = Color("ff9d8a")
	elif state == "handicap":
		p_col = Color("ff8080")
	elif state == "locked":
		p_col = Color("8fa3a6")
	elif state == "available":
		p_col = Color("ffe09c")
	price_lbl.add_theme_color_override("font_color", p_col)
	bottom.add_child(price_lbl)

	var tip_body := str(cfg.get("tooltip_body", ""))
	if tip_body != "":
		_bind_tooltip(b, str(cfg.get("tooltip_title", cfg.get("title", ""))), tip_body)

	var cb: Callable = cfg.get("on_press", Callable())
	if cb.is_valid():
		b.pressed.connect(func():
			if not _long_press_fired:
				cb.call()
		)
	return b


func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(roundi(v))
	return "%.1f" % v


func _counter_text(prog: Dictionary, is_survival: bool, hard_capped := false) -> String:
	if bool(prog["is_max"]):
		return "%d/%d" % [prog["count"], prog.get("max_count", prog["tier_size"])]
	if is_survival and bool(prog.get("mastery_allowed", not hard_capped)) and int(prog["tier"]) > 0:
		return "M.%s · %d" % [UpgradeConfig.roman(int(prog["tier"])), int(prog["count"])]
	return "%d/%d" % [prog["filled"], prog["tier_size"]]


func _tier_summary_line(prog: Dictionary, is_survival: bool, hard_capped := false) -> String:
	if bool(prog["is_max"]):
		return "Améliorations : %d / %d (MAXIMUM)" % [prog["count"], prog.get("max_count", prog["tier_size"])]
	if is_survival and bool(prog.get("mastery_allowed", not hard_capped)):
		return "Palier : %s — %d améliorations (%d / %d dans ce palier)" % [prog["tier_name"], prog["count"], prog["filled"], prog["tier_size"]]
	return "Améliorations : %d / %d" % [prog["count"], prog["tier_size"]]


func _state_for(can_buy_rule: bool, is_max: bool, price: int, money: int, disabled_by_handicap := false, service_ok := true) -> String:
	if disabled_by_handicap:
		return "handicap"
	if is_max:
		return "max"
	if not service_ok or not can_buy_rule:
		return "locked"
	if money < price:
		return "unaffordable"
	return "available"


func _price_text(state: String, price: int) -> String:
	match state:
		"max":
			return "MAX"
		"handicap":
			return "Interdit"
		"locked":
			return "Indispo."
	return "%d $" % price


func _populate_wagon(d: Dictionary) -> void:
	var wagon: Wagon = d["wagon"]
	var money: int = d["money"]
	var is_survival: bool = bool(d.get("is_survival", false))
	var can_move_left: bool = d["can_move_left"]
	var can_move_right: bool = d["can_move_right"]
	var garage_ok: bool = d["garage_ok"]
	var armor_disabled: bool = bool(d.get("armor_disabled", false))
	var repair_disabled: bool = bool(d.get("repair_disabled", false))
	var prod_mult: float = float(d.get("production_mult", 1.0))

	_preview.texture = UI.wagon(wagon.type)
	_title_label.text = wagon.type_label()
	_subtitle_label.text = ("DÉTRUIT — à réparer" if wagon.is_destroyed() else "Niveau général %d" % wagon.level)
	_subtitle_label.add_theme_color_override("font_color", Color("ff8070") if wagon.is_destroyed() else Color("d5e0dd"))
	_set_hp_visual(wagon.hp, wagon.max_hp)
	_armor_label.visible = not armor_disabled
	_armor_label.text = "Blindage : %d %% (max. %d %%)" % [roundi(wagon.armor_reduction() * 100.0), roundi(UpgradeConfig.wagon_max_armor_reduction(wagon.type) * 100.0)]

	var role_line := ""
	match wagon.type:
		Wagon.TYPE_PRODUCTION:
			var base_p := wagon.production_at(wagon.role_upgrades)
			if prod_mult < 0.999:
				role_line = "Prod. : %s/s (base %s)" % [_fmt_num(base_p * prod_mult), _fmt_num(base_p)]
			else:
				role_line = "Production : %s res./s" % _fmt_num(base_p)
		Wagon.TYPE_STORAGE:
			role_line = "Capacité : %d ressources" % wagon.storage_at(wagon.role_upgrades)
		"defense":
			role_line = "2 tourelles • %d %% blindage intégré" % roundi(wagon.armor_reduction() * 100.0)
		"reparation":
			role_line = "Réparation : %s PV/s" % _fmt_num(wagon.repair_rate_at(wagon.role_upgrades))
		"energie":
			role_line = "Cadence adj. : +%s %%" % _fmt_num(wagon.energy_bonus_pct_at(wagon.role_upgrades))
		"raffinage":
			role_line = "Vente : +%s $/res." % _fmt_num(wagon.refining_bonus_at(wagon.role_upgrades))
	if wagon.is_destroyed():
		role_line = "Inactif jusqu'à réparation."
	_stats_label.text = role_line

	_move_row.visible = true
	_move_left_btn.disabled = not can_move_right
	_move_right_btn.disabled = not can_move_left

	_clear_actions()

	# --- Colonne 1 : Structure & Rôle (2×2 boutons compacts) ---
	var struct_col := _make_group("STRUCTURE & RÔLE", 312.0)
	var struct_grid := GridContainer.new()
	struct_grid.columns = 2
	struct_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	struct_grid.add_theme_constant_override("h_separation", 6)
	struct_grid.add_theme_constant_override("v_separation", 6)
	struct_col.add_child(struct_grid)

	# 1. Fonction principale du wagon
	var role_cap := UpgradeConfig.wagon_role_cap(wagon.type)
	var role_is_hard_cap := wagon.type == "defense"
	var role_can := wagon.can_upgrade_role(is_survival)
	var role_prog := UpgradeConfig.progress_info(wagon.role_upgrades, role_cap, is_survival and not role_is_hard_cap, role_is_hard_cap)
	if role_is_hard_cap and not role_can:
		role_prog["is_max"] = true
		role_prog["filled"] = role_cap
	var up_cost: int = d["upgrade_cost"]
	var role_state := _state_for(role_can, bool(role_prog["is_max"]), up_cost, money, role_is_hard_cap and armor_disabled)
	var role_cur := ""
	var role_nxt := ""
	var role_gain := ""
	match wagon.type:
		Wagon.TYPE_PRODUCTION:
			var cp := wagon.production_at(wagon.role_upgrades)
			var np := wagon.production_at(wagon.role_upgrades + 1)
			role_cur = "%s res./s" % _fmt_num(cp * prod_mult)
			role_nxt = "%s res./s" % _fmt_num(np * prod_mult)
			role_gain = "+%s/s" % _fmt_num((np - cp) * prod_mult)
		Wagon.TYPE_STORAGE:
			var cs := wagon.storage_at(wagon.role_upgrades)
			var ns := wagon.storage_at(wagon.role_upgrades + 1)
			role_cur = "%d res." % cs
			role_nxt = "%d res." % ns
			role_gain = "+%d res." % (ns - cs)
		"defense":
			var ca := roundi(wagon.armor_reduction_at(wagon.armor_level, wagon.role_upgrades) * 100.0)
			var na := roundi(wagon.armor_reduction_at(wagon.armor_level, wagon.role_upgrades + 1) * 100.0)
			role_cur = "%d %%" % ca
			role_nxt = "%d %%" % na
			role_gain = "+%d %%" % maxi(0, na - ca)
		"reparation":
			var cr := wagon.repair_rate_at(wagon.role_upgrades)
			var nr := wagon.repair_rate_at(wagon.role_upgrades + 1)
			role_cur = "%s PV/s" % _fmt_num(cr)
			role_nxt = "%s PV/s" % _fmt_num(nr)
			role_gain = "+%s PV/s" % _fmt_num(nr - cr)
		"energie":
			var ce := wagon.energy_bonus_pct_at(wagon.role_upgrades)
			var ne := wagon.energy_bonus_pct_at(wagon.role_upgrades + 1)
			role_cur = "+%s %%" % _fmt_num(ce)
			role_nxt = "+%s %%" % _fmt_num(ne)
			role_gain = "+%s %%" % _fmt_num(ne - ce)
		"raffinage":
			var cf := wagon.refining_bonus_at(wagon.role_upgrades)
			var nf := wagon.refining_bonus_at(wagon.role_upgrades + 1)
			role_cur = "+%s $/res." % _fmt_num(cf)
			role_nxt = "+%s $/res." % _fmt_num(nf)
			role_gain = "+%s $" % _fmt_num(nf - cf)
	var role_tip := "%s\n%s\nActuel : %s" % [Wagon.role_description(wagon.type), _tier_summary_line(role_prog, is_survival and not role_is_hard_cap, role_is_hard_cap), role_cur]
	if wagon.type == "defense" and armor_disabled:
		role_tip = "Bonus de blindage neutralisé par le handicap « Sans protection » (les 200 PV et les 2 tourelles restent actifs)."
		role_state = "handicap"
	elif role_state != "max":
		role_tip += "\nAprès achat : %s (%s)\nPrix : %d $" % [role_nxt, role_gain, up_cost]
	if role_state == "unaffordable":
		role_tip += "\nFonds insuffisants."
	var role_counter := ("%d/%d" % [role_cap if (role_is_hard_cap and not role_can) else mini(wagon.role_upgrades, role_cap), role_cap]) if role_is_hard_cap else _counter_text(role_prog, is_survival, false)
	struct_grid.add_child(_make_upgrade_button({
		"title": UpgradeConfig.role_upgrade_title(wagon.type),
		"icon": UI.icon(6) if role_is_hard_cap else UI.icon(7),
		"accent": role_prog["tier_color"],
		"state": role_state,
		"primary": true,
		"pip_total": role_prog["tier_size"],
		"pip_filled": role_prog["filled"],
		"counter_text": role_counter,
		"gain_text": "" if role_state in ["max", "handicap"] else role_gain,
		"right_text": _price_text(role_state, up_cost),
		"tooltip_title": UpgradeConfig.role_upgrade_title(wagon.type),
		"tooltip_body": role_tip,
		"flash_key": "wagon_role",
		"on_press": func(): action_pressed.emit("wagon_upgrade", null),
	}))

	# 2. Réparation (PAS de cases de progression !)
	var rep_text: String = str(d["repair_text"]).replace(" — ", "\n")
	var rep_ok: bool = d["repair_enabled"]
	var rep_hint := "Répare le wagon au tarif de la gare (pas une amélioration permanente)."
	if repair_disabled:
		rep_hint = "Réparations en station désactivées par le handicap « Sans assistance »."
	elif wagon.is_destroyed():
		rep_hint = "Wagon détruit : réparation complète obligatoire en station (aucune réparation partielle possible)."
		if not rep_ok:
			rep_hint += "\nFonds insuffisants."
	var rep_btn := _make_simple_button(rep_text, rep_hint, false, 68.0, UI.icon(4), "Réparation")
	rep_btn.disabled = repair_disabled or (not rep_ok) or (not garage_ok)
	rep_btn.pressed.connect(func(): action_pressed.emit("wagon_repair", null))
	struct_grid.add_child(rep_btn)

	# 3. PV maximum du wagon
	var hp_prog := UpgradeConfig.progress_info(wagon.hp_upgrades, UpgradeConfig.WAGON_HP_CAP, is_survival, false)
	var hp_gain := UpgradeConfig.hp_step(int(hp_prog["tier"]) if is_survival else 0)
	var res_cost: int = d["resistance_cost"]
	var hp_state := _state_for(wagon.can_upgrade_hp(is_survival), bool(hp_prog["is_max"]), res_cost, money)
	var hp_tip := "Augmente définitivement les points de vie maximum de ce wagon.\n%s\nPV max actuels : %d" % [_tier_summary_line(hp_prog, is_survival, false), wagon.max_hp]
	if hp_state != "max":
		hp_tip += "\nAprès achat : %d (+%d PV)\nPrix : %d $" % [wagon.max_hp + hp_gain, hp_gain, res_cost]
	if repair_disabled:
		hp_tip += "\nHandicap Sans assistance : les PV manquants ne sont pas restaurés."
	if hp_state == "unaffordable":
		hp_tip += "\nFonds insuffisants."
	struct_grid.add_child(_make_upgrade_button({
		"title": "Points de vie",
		"icon": UI.icon(6),
		"accent": hp_prog["tier_color"],
		"state": hp_state,
		"pip_total": hp_prog["tier_size"],
		"pip_filled": hp_prog["filled"],
		"counter_text": _counter_text(hp_prog, is_survival, false),
		"gain_text": "" if hp_state == "max" else ("+%d PV" % hp_gain),
		"right_text": _price_text(hp_state, res_cost),
		"tooltip_title": "Points de vie maximum",
		"tooltip_body": hp_tip,
		"flash_key": "wagon_hp",
		"on_press": func(): action_pressed.emit("wagon_resistance", null),
	}))

	# 4. Blindage (plafond absolu dans les deux modes ; masqué sur le wagon de défense dont le blindage intégré suffit)
	var arm_cap := UpgradeConfig.wagon_armor_cap(wagon.type)
	if arm_cap > 0:
		var arm_hard_max := not wagon.can_upgrade_armor()
		var arm_prog := UpgradeConfig.progress_info(wagon.armor_upgrades, arm_cap, false, true)
		if arm_hard_max:
			arm_prog["is_max"] = true
			arm_prog["filled"] = arm_cap
		var arm_cost: int = d["armor_cost"]
		var arm_state := _state_for(wagon.can_upgrade_armor(), arm_hard_max, arm_cost, money, armor_disabled)
		var arm_cur := roundi(wagon.armor_reduction() * 100.0)
		var arm_nxt := roundi(wagon.armor_reduction_at(mini(Wagon.MAX_ARMOR_LEVEL, wagon.armor_level + 1), wagon.role_upgrades) * 100.0)
		var arm_diff := maxi(0, arm_nxt - arm_cur)
		var arm_tip := "Réduit définitivement les dégâts subis (plafond absolu : %d %%).\n%s\nProtection actuelle : %d %%" % [roundi(UpgradeConfig.wagon_max_armor_reduction(wagon.type) * 100.0), _tier_summary_line(arm_prog, false, true), arm_cur]
		if armor_disabled:
			arm_tip = "Blindage entièrement désactivé par le handicap « Sans protection »."
		elif arm_state != "max":
			arm_tip += "\nAprès achat : %d %% (+%d pts)\nPrix : %d $" % [arm_nxt, arm_diff, arm_cost]
		if arm_state == "unaffordable":
			arm_tip += "\nFonds insuffisants."
		struct_grid.add_child(_make_upgrade_button({
			"title": "Blindage",
			"icon": UI.icon(6),
			"accent": UI.GOLD,
			"state": arm_state,
			"pip_total": arm_cap,
			"pip_filled": arm_prog["filled"],
			"counter_text": "%d/%d" % [wagon.armor_upgrades, arm_cap],
			"gain_text": ("+%d %%" % arm_diff) if (arm_state in ["available", "unaffordable"]) else "",
			"right_text": _price_text(arm_state, arm_cost),
			"tooltip_title": "Blindage du wagon",
			"tooltip_body": arm_tip,
			"flash_key": "wagon_armor",
			"on_press": func(): action_pressed.emit("wagon_armor", null),
		}))

	# --- Colonne 2 : Armement T1 ---
	_add_turret_group("ARMEMENT T1", wagon.turret_stats, 1, d["t1_install_cost"], d["t1_costs"], money, is_survival, "wagon_t1")

	# --- Colonne 3 : Armement T2 (wagons de défense) ---
	if wagon.type == "defense":
		_add_turret_group("ARMEMENT T2", wagon.second_turret_stats, 2, d["t2_install_cost"], d["t2_costs"], money, is_survival, "wagon_t2")


func _populate_locomotive(d: Dictionary) -> void:
	var hp: int = d["hp"]
	var max_hp: int = d["max_hp"]
	var hp_upgrades: int = int(d.get("hp_upgrades", 0))
	var armor_level: int = d["armor_level"]
	var armor_upgrades: int = int(d.get("armor_upgrades", maxi(0, armor_level - 1)))
	var armor_reduction: float = d["armor_reduction"]
	var can_armor: bool = d["can_upgrade_armor"]
	var armor_cost: int = d["armor_cost"]
	var money: int = d["money"]
	var garage_ok: bool = d["garage_ok"]
	var is_survival: bool = bool(d.get("is_survival", false))
	var armor_disabled: bool = bool(d.get("armor_disabled", false))
	var repair_disabled: bool = bool(d.get("repair_disabled", false))
	var stats: TurretStats = d["stats"]

	_preview.texture = UI.wagon("locomotive")
	_title_label.text = "Locomotive"
	_subtitle_label.text = "Arme : " + TurretStats.NAMES[stats.kind]
	_subtitle_label.add_theme_color_override("font_color", Color("d5e0dd"))
	_set_hp_visual(hp, max_hp)
	_armor_label.visible = not armor_disabled
	_armor_label.text = "Blindage : %d %% (max. 50 %%)" % roundi(armor_reduction * 100.0)
	var prod_mult: float = float(d.get("production_mult", 1.0))
	var native_prod := UpgradeConfig.LOCOMOTIVE_NATIVE_PRODUCTION * prod_mult
	var native_prod_str := ("%.2f" % native_prod).replace(".", ",") if absf(native_prod * 10.0 - roundf(native_prod * 10.0)) > 0.05 else _fmt_num(native_prod).replace(".", ",")
	var native_line := "Stockage natif : %d res. • Prod. : %s/s" % [UpgradeConfig.LOCOMOTIVE_NATIVE_STORAGE, native_prod_str]
	_stats_label.text = "Dég. %d • %.2f/s • Portée %d px\n%s" % [stats.damage(), stats.shots_per_sec(), roundi(stats.target_range()), native_line]
	_move_row.visible = false

	_clear_actions()

	# Colonne 1 : Structure de la locomotive
	var struct_col := _make_group("STRUCTURE & DÉFENSE", 324.0)
	var struct_grid := GridContainer.new()
	struct_grid.columns = 2
	struct_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	struct_grid.add_theme_constant_override("h_separation", 6)
	struct_grid.add_theme_constant_override("v_separation", 6)
	struct_col.add_child(struct_grid)

	var rep_text: String = str(d["repair_text"]).replace(" — ", "\n")
	var rep_ok: bool = d["repair_enabled"]
	var rep_hint := "Répare la locomotive au tarif de la gare (pas une amélioration permanente)."
	if repair_disabled:
		rep_hint = "Réparations en station désactivées par le handicap « Sans assistance »."
	var rep_btn := _make_simple_button(rep_text, rep_hint, rep_ok and garage_ok and not repair_disabled, 68.0, UI.icon(4), "Réparation locomotive")
	rep_btn.disabled = repair_disabled or (not rep_ok) or (not garage_ok)
	rep_btn.pressed.connect(func(): action_pressed.emit("loco_repair", null))
	struct_grid.add_child(rep_btn)

	# PV max locomotive (plafond 15 en Campagne, Maîtrise par 15 en Survie)
	var hp_prog := UpgradeConfig.progress_info(hp_upgrades, UpgradeConfig.LOCO_HP_CAP, is_survival, false)
	var hp_gain := UpgradeConfig.hp_step(int(hp_prog["tier"]) if is_survival else 0)
	var res_cost: int = d["resistance_cost"]
	var hp_state := _state_for(is_survival or hp_upgrades < UpgradeConfig.LOCO_HP_CAP, bool(hp_prog["is_max"]), res_cost, money, false, garage_ok)
	var hp_tip := "Renforce la coque de la locomotive.\n%s\nPV max actuels : %d" % [_tier_summary_line(hp_prog, is_survival, false), max_hp]
	if hp_state != "max":
		hp_tip += "\nAprès achat : %d (+%d PV)\nPrix : %d $" % [max_hp + hp_gain, hp_gain, res_cost]
	if repair_disabled:
		hp_tip += "\nHandicap Sans assistance : les PV manquants ne sont pas restaurés."
	struct_grid.add_child(_make_upgrade_button({
		"title": "Points de vie",
		"icon": UI.icon(6),
		"accent": hp_prog["tier_color"],
		"state": hp_state,
		"pip_total": hp_prog["tier_size"],
		"pip_filled": hp_prog["filled"],
		"counter_text": _counter_text(hp_prog, is_survival, false),
		"gain_text": "" if hp_state == "max" else ("+%d PV" % hp_gain),
		"right_text": _price_text(hp_state, res_cost),
		"tooltip_title": "PV maximum de la locomotive",
		"tooltip_body": hp_tip,
		"flash_key": "loco_hp",
		"on_press": func(): action_pressed.emit("loco_resistance", null),
	}))

	# Blindage locomotive (plafond absolu 5 / 50 %)
	var arm_prog := UpgradeConfig.progress_info(armor_upgrades, UpgradeConfig.LOCO_ARMOR_CAP, false, true)
	var arm_state := _state_for(can_armor, not can_armor, armor_cost, money, armor_disabled, garage_ok)
	var cur_pct := roundi(armor_reduction * 100.0)
	var nxt_pct := mini(50, cur_pct + 10)
	var arm_tip := "Réduit définitivement les dégâts subis par la locomotive (plafond absolu : 50 %%).\n%s\nProtection actuelle : %d %%" % [_tier_summary_line(arm_prog, false, true), cur_pct]
	if armor_disabled:
		arm_tip = "Blindage entièrement désactivé par le handicap « Sans protection »."
	elif arm_state != "max":
		arm_tip += "\nAprès achat : %d %% (+%d pts)\nPrix : %d $" % [nxt_pct, nxt_pct - cur_pct, armor_cost]
	struct_grid.add_child(_make_upgrade_button({
		"title": "Blindage",
		"icon": UI.icon(6),
		"accent": UI.GOLD,
		"state": arm_state,
		"pip_total": UpgradeConfig.LOCO_ARMOR_CAP,
		"pip_filled": arm_prog["filled"],
		"counter_text": "%d/%d" % [armor_upgrades, UpgradeConfig.LOCO_ARMOR_CAP],
		"gain_text": "+10 %" if (arm_state in ["available", "unaffordable"]) else "",
		"right_text": _price_text(arm_state, armor_cost),
		"tooltip_title": "Blindage de la locomotive",
		"tooltip_body": arm_tip,
		"flash_key": "loco_armor",
		"on_press": func(): action_pressed.emit("loco_armor", null),
	}))

	var armory_btn := _make_simple_button("Armurerie\n" + TurretStats.NAMES[stats.kind], "Changer l'arme montée sur la locomotive.", true, 68.0, UI.icon(8), "Armurerie")
	armory_btn.pressed.connect(func(): action_pressed.emit("loco_armory", null))
	struct_grid.add_child(armory_btn)

	# Colonne 2 : Améliorations d'arme de la locomotive
	_add_turret_group("ARMEMENT — " + str(TurretStats.NAMES[stats.kind]).to_upper(), stats, 0, 0, d["weapon_costs"], money, is_survival, "loco_turret")


func _add_turret_group(title: String, stats: TurretStats, slot: int, install_cost: int, costs: Dictionary, money: int, is_survival: bool, flash_prefix: String) -> void:
	var col := _make_group(title, 312.0 if slot == 0 else 296.0)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)

	if slot > 0:
		var install_text := (str(TurretStats.NAMES[stats.kind]) + "\nChanger d'arme") if stats != null else ("Installer arme\n%d $" % install_cost)
		var install_tip := "Emplacement libre : installez une tourelle défensive (6 modèles disponibles selon votre station)." if stats == null else ("Arme équipée : %s (modèle %d / %d).\nCliquez pour changer d'arme. Les niveaux d'amélioration de cet emplacement sont conservés." % [TurretStats.NAMES[stats.kind], stats.kind + 1, TurretStats.NAMES.size()])
		var install_btn := _make_simple_button(install_text, install_tip, stats == null and money >= install_cost, 68.0, UI.icon(8), "Armement")
		install_btn.custom_minimum_size = Vector2(142, 68)
		install_btn.disabled = (stats == null and money < install_cost)
		install_btn.pressed.connect(func(): action_pressed.emit("wagon_turret_shop", slot))
		grid.add_child(install_btn)

	if stats == null:
		# Espaceur invisible de même largeur que les autres cartes pour harmoniser la taille du bouton « Installer arme ».
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(142, 68)
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(spacer)
		return

	var defs := [
		{"cat": "damage", "title": "Dégâts", "desc": "Augmente les dégâts infligés par chaque tir."},
		{"cat": "rate", "title": "Cadence", "desc": "Augmente le nombre de tirs par seconde (5 niveaux maximum)."},
		{"cat": "range", "title": "Portée", "desc": "Augmente la distance maximale de ciblage des ennemis."},
	]
	for item in defs:
		var cat: String = item["cat"]
		var is_rate := (cat == "rate")
		var lvl := stats.level_of(cat)
		var cap := UpgradeConfig.turret_cap(cat)
		var hard_cap := stats.is_hard_capped(cat)
		var max_upgrades := stats.effective_cap(cat, is_survival) if is_rate else -1
		var prog := UpgradeConfig.progress_info(lvl, cap, is_survival and not is_rate, hard_cap, max_upgrades)
		var c: int = int(costs[cat])
		var can_up := stats.can_upgrade(cat, is_survival)
		var st := _state_for(can_up, bool(prog["is_max"]), c, money)

		var cur_s := ""
		var nxt_s := ""
		var gain_s := ""
		if cat == "damage":
			var cv := stats.damage_at(lvl)
			var nv := stats.damage_at(lvl + 1)
			cur_s = "%d dég." % cv
			nxt_s = "%d dég." % nv
			gain_s = "+%d dég." % (nv - cv)
		elif cat == "rate":
			var cr := stats.shots_per_sec_at(lvl)
			var nr := stats.shots_per_sec_at(lvl + 1)
			cur_s = "%.2f /s" % cr
			nxt_s = "%.2f /s" % nr
			gain_s = "+%.2f/s" % (nr - cr)
		else:
			var cg := roundi(stats.target_range_at(lvl))
			var ng := roundi(stats.target_range_at(lvl + 1))
			cur_s = "%d px" % cg
			nxt_s = "%d px" % ng
			gain_s = "+%d px" % (ng - cg)

		var tip := "%s\n%s\nActuel : %s" % [item["desc"], _tier_summary_line(prog, is_survival and not is_rate, hard_cap or is_rate), cur_s]
		if cat == "rate" and lvl > int(prog.get("max_count", cap)):
			tip += "\n(%d niveaux conservés pour les autres armes)" % lvl
		if st != "max":
			tip += "\nAprès achat : %s (%s)\nPrix : %d $" % [nxt_s, gain_s, c]
		if st == "unaffordable":
			tip += "\nFonds insuffisants."
		var is_loco := (slot == 0)
		var captured_slot := slot
		var captured_cat := cat
		var upgrade := _make_upgrade_button({
			"title": item["title"],
			"icon": UI.icon(7),
			"accent": prog["tier_color"],
			"state": st,
			"pip_total": prog["tier_size"],
			"pip_filled": prog["filled"],
			"counter_text": _counter_text(prog, is_survival and not is_rate, hard_cap or is_rate),
			"gain_text": "" if st == "max" else gain_s,
			"right_text": _price_text(st, c),
			"tooltip_title": "%s (%s)" % [item["title"], TurretStats.NAMES[stats.kind]],
			"tooltip_body": tip,
			"flash_key": flash_prefix + "_" + cat,
			"on_press": func():
				if is_loco:
					action_pressed.emit("loco_upgrade", captured_cat)
				else:
					action_pressed.emit("turret_upgrade", {"slot": captured_slot, "category": captured_cat}),
		})
		if is_loco and cat == "range":
			# La portée occupe la seconde ligne sous Dégâts et Cadence.
			col.add_child(upgrade)
		else:
			grid.add_child(upgrade)


func _show_hint(text: String) -> void:
	if _hint_label == null:
		return
	_hint_label.text = text
	_hint_label.visible = true
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint_tween = create_tween().set_ignore_time_scale(true)
	_hint_tween.tween_interval(2.8)
	_hint_tween.tween_callback(func(): _hint_label.visible = false)
