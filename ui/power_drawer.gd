class_name PowerDrawer
extends PanelContainer
## Panneau contextuel non modal de gestion des pouvoirs actifs, ancré sous les rails
## exactement comme ConvoyDrawer. N'assombrit pas l'écran et ne bloque pas la scène.

signal close_requested()
signal slot_picked(slot_index: int)
signal buy_requested(power_id: String, target_slot: int)
signal equip_requested(power_id: String, target_slot: int)
signal unequip_requested(power_id: String)

const UI = preload("res://ui/rail_ui.gd")
const PANEL_HEIGHT := 204.0
const FOOTER_CLEARANCE := 80.0
const SIDE_MARGIN := 16.0
const OPEN_DURATION := 0.145
const CLOSE_DURATION := 0.115
const SLIDE_OFFSET := 8.0

var is_open := false
var selected_slot := -1 # -1 = vue générale (bouton engrenage), 0..3 = emplacement ciblé
var manager: PowerManager
var tooltip: PowerTooltip
var _money := 0
var _station_number := 1
var _is_campaign := false
var _price_resolver: Callable

var _closing := false
var _anim_t := 0.0
var _anim_start_offset := 0.0
var _anim_target_offset := 0.0
var _anim_start_alpha := 0.0
var _anim_target_alpha := 1.0
var _last_usec := 0

var _context_label: Label
var _slot_pills_row: HBoxContainer
var _balance_label: Label
var _cards_row: HBoxContainer
var _cards_scroll: ScrollContainer
var _close_btn: Button


func _init() -> void:
	name = "PowerDrawer"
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
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	panel_style.shadow_color = Color(0, 0, 0, 0.48)
	panel_style.shadow_size = 10
	panel_style.shadow_offset = Vector2(0, -2)
	add_theme_stylebox_override("panel", panel_style)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# --- Barre supérieure compacte ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	var title := Label.new()
	title.text = "POUVOIRS ACTIFS"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(title)

	_context_label = Label.new()
	_context_label.add_theme_font_size_override("font_size", 12)
	_context_label.add_theme_color_override("font_color", Color("cfe0dd"))
	header.add_child(_context_label)

	_slot_pills_row = HBoxContainer.new()
	_slot_pills_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_pills_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slot_pills_row.add_theme_constant_override("separation", 6)
	header.add_child(_slot_pills_row)

	_balance_label = Label.new()
	_balance_label.add_theme_font_size_override("font_size", 14)
	_balance_label.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(_balance_label)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(30, 28)
	_close_btn.tooltip_text = "Fermer le panneau (Échap)"
	_close_btn.add_theme_font_size_override("font_size", 14)
	UI.button(_close_btn)
	_close_btn.pressed.connect(func(): close_requested.emit())
	header.add_child(_close_btn)

	# --- Rangée horizontale des pouvoirs ---
	_cards_scroll = ScrollContainer.new()
	_cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(_cards_scroll)

	_cards_row = HBoxContainer.new()
	_cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_row.add_theme_constant_override("separation", 8)
	_cards_scroll.add_child(_cards_row)


func setup(power_manager: PowerManager, shared_tooltip: PowerTooltip, price_resolver: Callable = Callable()) -> void:
	manager = power_manager
	tooltip = shared_tooltip
	_price_resolver = price_resolver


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
	if _anim_t >= 1.0:
		return
	var dur := CLOSE_DURATION if _closing else OPEN_DURATION
	_anim_t = minf(1.0, _anim_t + real_dt / maxf(0.01, dur))
	var eased := pow(_anim_t, 2.2) if _closing else (1.0 - pow(1.0 - _anim_t, 2.5))
	var slide := lerpf(_anim_start_offset, _anim_target_offset, eased)
	var alpha := lerpf(_anim_start_alpha, _anim_target_alpha, eased)
	offset_bottom = -FOOTER_CLEARANCE + slide
	offset_top = -(FOOTER_CLEARANCE + PANEL_HEIGHT) + slide
	modulate.a = alpha
	if _anim_t >= 1.0 and _closing:
		_closing = false
		visible = false


func open_for_slot(slot_index: int, money: int, station_number: int, is_campaign := false) -> void:
	selected_slot = slot_index
	_money = money
	_station_number = station_number
	_is_campaign = is_campaign
	refresh()
	var switching := is_open and not _closing and visible
	if not switching:
		_begin_open()


func close_drawer(immediate := false) -> void:
	if not is_open and not visible:
		return
	is_open = false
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


func _resolve_price(base_cost: int) -> int:
	if _price_resolver.is_valid():
		return int(_price_resolver.call(base_cost))
	return base_cost


func refresh(money := -1, station_number := -1, is_campaign: Variant = null) -> void:
	if manager == null:
		return
	if money >= 0:
		_money = money
	if station_number >= 0:
		_station_number = station_number
	if is_campaign != null:
		_is_campaign = bool(is_campaign)

	_balance_label.text = "%d $" % _money
	var slot_occupied := selected_slot >= 0 and selected_slot < manager.equipped_ids.size()
	if selected_slot >= 0:
		if slot_occupied:
			var cur_p := manager.get_power(manager.equipped_ids[selected_slot])
			_context_label.text = "• Emplacement %d (%s)" % [selected_slot + 1, cur_p.display_name if cur_p != null else ""]
		else:
			_context_label.text = "• Emplacement %d (vide)" % (selected_slot + 1)
	else:
		_context_label.text = "• %d / %d équipés" % [manager.equipped_ids.size(), PowerManager.MAX_EQUIPPED]

	for c in _slot_pills_row.get_children():
		c.queue_free()
	var all_btn := Button.new()
	all_btn.text = "Tous"
	all_btn.custom_minimum_size = Vector2(54, 24)
	all_btn.add_theme_font_size_override("font_size", 11)
	UI.button(all_btn, null, 12, selected_slot == -1)
	all_btn.pressed.connect(func(): slot_picked.emit(-1))
	_slot_pills_row.add_child(all_btn)

	for i in range(PowerManager.MAX_EQUIPPED):
		var pill := Button.new()
		pill.text = "%d" % (i + 1) if i < manager.equipped_ids.size() else "%d +" % (i + 1)
		pill.custom_minimum_size = Vector2(40, 24)
		pill.add_theme_font_size_override("font_size", 11)
		UI.button(pill, null, 12, selected_slot == i)
		pill.pressed.connect(func(): slot_picked.emit(i))
		_slot_pills_row.add_child(pill)

	for c in _cards_row.get_children():
		c.queue_free()
	for p in manager.get_all_powers():
		_cards_row.add_child(_build_card(p))


func _build_card(p: ActivePower) -> Control:
	var unlocked := manager.is_unlocked(p.id)
	var eq_slot := manager.equipped_ids.find(p.id)
	var is_equipped := eq_slot >= 0
	var is_in_selected_slot := (selected_slot >= 0 and eq_slot == selected_slot)
	var price := _resolve_price(p.unlock_cost)
	var station_ok := _station_number >= p.unlock_station
	var can_afford := _money >= price
	var selected_slot_occupied := (selected_slot >= 0 and selected_slot < manager.equipped_ids.size())

	var border_col := UI.GOLD if is_in_selected_slot else (Color("c7974d") if is_equipped else (Color("48696e") if unlocked else Color("2e4044")))
	var bg_col := Color("1c3d44") if is_in_selected_slot else (Color("18343a") if unlocked else Color("102226"))
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(186, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st := UI.plate(bg_col, border_col, 7)
	if is_in_selected_slot:
		st.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", st)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)

	# En-tête : icône circulaire + nom + pastille d'état
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	col.add_child(top)

	var icon := PowerIconButton.new(40.0)
	icon.interactive = false
	icon.configure(p)
	icon.update_state(
		ActivePower.State.SELECTED if is_in_selected_slot else (ActivePower.State.AVAILABLE if unlocked else ActivePower.State.LOCKED),
		0.0,
		p.cooldown,
		0.0,
		p.duration,
		false
	)
	icon.tooltip_requested.connect(func(pid: String, anchor: Control):
		if tooltip != null:
			var tp := manager.get_power(pid)
			tooltip.show_for_power(tp, manager, anchor, _station_number, _resolve_price(tp.unlock_cost), true, "", _is_campaign)
	)
	icon.tooltip_dismissed.connect(func(_pid: String):
		if tooltip != null:
			tooltip.hide()
	)
	top.add_child(icon)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 1)
	top.add_child(title_box)

	var name_lbl := Label.new()
	name_lbl.text = p.display_name
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.max_lines_visible = 2
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", UI.GOLD if unlocked else Color("9eb0b0"))
	title_box.add_child(name_lbl)

	var state_text := "Verrouillé"
	var state_col := Color("b89678")
	if is_equipped:
		state_text = "Équipé (%d)" % (eq_slot + 1)
		state_col = UI.GOLD
	elif unlocked:
		state_text = "Disponible"
		state_col = Color("7ae59c")
	var badge := Label.new()
	badge.text = state_text
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", state_col)
	title_box.add_child(badge)

	# Description courte & statistiques clés
	var stats_lbl := Label.new()
	stats_lbl.text = "%s\n%s  •  Rech. %s  •  %s" % [
		p.bonus_summary,
		p.duration_label(),
		p.cooldown_label(),
		"Ciblé" if p.is_targeted() else "Global",
	]
	stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_lbl.add_theme_font_size_override("font_size", 10)
	stats_lbl.add_theme_color_override("font_color", Color("dce5e0") if unlocked else Color("859798"))
	stats_lbl.tooltip_text = p.description
	col.add_child(stats_lbl)

	# Bouton d'action contextuel
	var action := Button.new()
	action.custom_minimum_size.y = 32
	action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action.add_theme_font_size_override("font_size", 11)
	action.tooltip_text = p.description
	if not unlocked:
		if not station_ok:
			action.text = "%s — %d $" % [CampaignProgress.unlock_requirement_label(p.unlock_station, _is_campaign, _station_number, true), price]
			action.disabled = true
			UI.button(action)
		else:
			action.text = "Acheter — %d $" % price
			action.disabled = not can_afford
			UI.button(action, UI.icon(2), 14, can_afford)
			action.pressed.connect(func(): buy_requested.emit(p.id, selected_slot))
	elif is_in_selected_slot:
		action.text = "Déséquiper"
		UI.button(action)
		action.pressed.connect(func(): unequip_requested.emit(p.id))
	elif is_equipped:
		if selected_slot >= 0:
			action.text = "Déjà équipé (%d)" % (eq_slot + 1)
			action.disabled = true
			UI.button(action)
		else:
			action.text = "Déséquiper"
			UI.button(action)
			action.pressed.connect(func(): unequip_requested.emit(p.id))
	else:
		if selected_slot >= 0:
			action.text = "Remplacer" if selected_slot_occupied else "Équiper ici"
			UI.button(action, null, 14, true)
			action.pressed.connect(func(): equip_requested.emit(p.id, selected_slot))
		else:
			var full := manager.equipped_ids.size() >= PowerManager.MAX_EQUIPPED
			action.text = "Plein (4/4)" if full else "Équiper"
			action.disabled = full
			UI.button(action, null, 14, not full)
			action.pressed.connect(func(): equip_requested.emit(p.id, -1))
	col.add_child(action)
	return card
