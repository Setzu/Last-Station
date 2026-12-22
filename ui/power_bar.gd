class_name PowerBar
extends Control
## Barre compacte de pouvoirs actifs intégrée au HUD inférieur.
## En trajet : activation des pouvoirs équipés, ciblage, effets actifs et recharges.
## En station : accès direct à la gestion depuis les 4 emplacements (« + » si vide)
## et depuis le bouton engrenage compact situé à droite.

signal power_pressed(power_id: String)
signal slot_manage_requested(slot_index: int)
signal manage_requested()
signal targeting_cancel_requested()

const ICON_SIZE := 50.0
const SLOT_GAP := 7.0
const GEAR_SIZE := 32.0
const GEAR_GAP := 7.0
const UI = preload("res://ui/rail_ui.gd")

var manager: PowerManager
var tooltip: PowerTooltip
var buttons: Array[PowerIconButton] = []
var empty_slots: Array[Control] = []
var gear_button: Control
var targeting_banner: PanelContainer
var targeting_label: Label
var cancel_button: Button

var _slots_row: HBoxContainer
var _tooltip_owner_id := ""
var _tooltip_anchor: Control
var _in_station := true
var _station_number := 1
var _is_campaign := false
var _price_resolver: Callable
var _highlighted_slot := -2 # -2 = aucun, -1 = engrenage (vue générale), 0..3 = slot
var _hovered_slot := -1
var _gear_hovered := false
var _last_touch_msec := -1000


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_w := PowerManager.MAX_EQUIPPED * ICON_SIZE + (PowerManager.MAX_EQUIPPED - 1) * SLOT_GAP
	custom_minimum_size = Vector2(bar_w + GEAR_GAP + GEAR_SIZE, ICON_SIZE)
	size = custom_minimum_size

	_slots_row = HBoxContainer.new()
	_slots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots_row.add_theme_constant_override("separation", int(SLOT_GAP))
	_slots_row.size = Vector2(bar_w, ICON_SIZE)
	add_child(_slots_row)

	for i in range(PowerManager.MAX_EQUIPPED):
		var slot := _create_empty_slot(i)
		_slots_row.add_child(slot)
		empty_slots.append(slot)

		var btn := PowerIconButton.new(ICON_SIZE)
		btn.visible = false
		btn.activated.connect(_on_button_activated.bind(i))
		btn.tooltip_requested.connect(_on_tooltip_requested)
		btn.tooltip_dismissed.connect(_on_tooltip_dismissed)
		slot.add_child(btn)
		btn.position = Vector2.ZERO
		buttons.append(btn)

	# Petit bouton engrenage (gestion générale des pouvoirs, visible en station uniquement).
	gear_button = Control.new()
	gear_button.custom_minimum_size = Vector2(GEAR_SIZE, GEAR_SIZE)
	gear_button.size = Vector2(GEAR_SIZE, GEAR_SIZE)
	gear_button.position = Vector2(bar_w + GEAR_GAP, (ICON_SIZE - GEAR_SIZE) * 0.5)
	gear_button.mouse_filter = Control.MOUSE_FILTER_STOP
	gear_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gear_button.tooltip_text = "Gérer les pouvoirs actifs"
	gear_button.draw.connect(_draw_gear_button)
	gear_button.gui_input.connect(_on_gear_input)
	gear_button.mouse_entered.connect(func():
		_gear_hovered = true
		gear_button.queue_redraw()
	)
	gear_button.mouse_exited.connect(func():
		_gear_hovered = false
		gear_button.queue_redraw()
	)
	add_child(gear_button)

	# Bannière discrète de ciblage (au-dessus du pied de page, avec bouton Annuler tactile).
	targeting_banner = PanelContainer.new()
	targeting_banner.top_level = true
	targeting_banner.visible = false
	targeting_banner.z_index = 90
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color("0d2228f0")
	b_style.border_color = UI.GOLD
	b_style.set_border_width_all(1)
	b_style.border_width_left = 3
	b_style.set_corner_radius_all(4)
	b_style.content_margin_left = 14
	b_style.content_margin_right = 10
	b_style.content_margin_top = 6
	b_style.content_margin_bottom = 6
	targeting_banner.add_theme_stylebox_override("panel", b_style)

	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 12)
	banner_row.alignment = BoxContainer.ALIGNMENT_CENTER
	targeting_banner.add_child(banner_row)

	targeting_label = Label.new()
	targeting_label.add_theme_font_size_override("font_size", 15)
	targeting_label.add_theme_color_override("font_color", UI.PAPER)
	banner_row.add_child(targeting_label)

	cancel_button = Button.new()
	cancel_button.text = "Annuler"
	cancel_button.custom_minimum_size = Vector2(96, 32)
	UI.button(cancel_button, null, 20, false)
	cancel_button.add_theme_font_size_override("font_size", 13)
	cancel_button.pressed.connect(func(): targeting_cancel_requested.emit())
	banner_row.add_child(cancel_button)

	add_child(targeting_banner)


func _create_empty_slot(index: int) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	slot.size = Vector2(ICON_SIZE, ICON_SIZE)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.draw.connect(_draw_empty_slot.bind(index))
	slot.gui_input.connect(_on_empty_slot_input.bind(index))
	slot.mouse_entered.connect(func():
		_hovered_slot = index
		slot.queue_redraw()
	)
	slot.mouse_exited.connect(func():
		if _hovered_slot == index:
			_hovered_slot = -1
		slot.queue_redraw()
	)
	return slot


func _draw_empty_slot(index: int) -> void:
	var slot := empty_slots[index]
	var center := slot.size * 0.5
	var radius := minf(slot.size.x, slot.size.y) * 0.5 - 2.0
	var is_selected := _in_station and _highlighted_slot == index
	var is_hover := _in_station and _hovered_slot == index
	var bg := Color(0.08, 0.19, 0.23, 0.72) if (is_hover or is_selected) else Color(0.06, 0.14, 0.17, 0.48)
	var edge := UI.GOLD if is_selected else (Color("dfa451") if is_hover else Color(0.32, 0.45, 0.47, 0.45))
	var edge_w := 2.6 if is_selected else (1.8 if is_hover else 1.2)
	slot.draw_circle(center, radius, bg)
	slot.draw_arc(center, radius, 0.0, TAU, 40, edge, edge_w, true)
	# Symbole « + » discret en station uniquement.
	if _in_station:
		var plus_col := UI.GOLD if (is_selected or is_hover) else Color(0.82, 0.74, 0.56, 0.68)
		var arm := 7.0
		slot.draw_line(center + Vector2(-arm, 0.0), center + Vector2(arm, 0.0), plus_col, 2.0, true)
		slot.draw_line(center + Vector2(0.0, -arm), center + Vector2(0.0, arm), plus_col, 2.0, true)


func _draw_gear_button() -> void:
	var center := gear_button.size * 0.5
	var r := minf(gear_button.size.x, gear_button.size.y) * 0.5 - 1.5
	var active := _highlighted_slot == -1
	var bg := Color("27494f") if (active or _gear_hovered) else Color("163035")
	var edge := UI.GOLD if active else (Color("e7b863") if _gear_hovered else Color("5f7d80"))
	gear_button.draw_circle(center, r, bg)
	gear_button.draw_arc(center, r, 0.0, TAU, 32, edge, 2.0 if active else 1.4, true)
	# Icône vectorielle d'engrenage (cohérente avec la direction artistique laiton/acier).
	var col := UI.GOLD if (active or _gear_hovered) else Color("d9c499")
	var outer_r := 8.8
	var inner_r := 6.0
	for i in range(8):
		var a := float(i) * (TAU / 8.0)
		var p0 := center + Vector2.from_angle(a) * (inner_r - 0.5)
		var p1 := center + Vector2.from_angle(a) * outer_r
		gear_button.draw_line(p0, p1, col, 3.0, true)
	gear_button.draw_circle(center, inner_r, col)
	gear_button.draw_circle(center, 2.6, bg)


func _is_dedup_press(event: InputEvent) -> bool:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_touch_msec = now
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return now - _last_touch_msec >= 220
	return false


func _on_empty_slot_input(event: InputEvent, index: int) -> void:
	if not _in_station:
		return
	if manager != null and index < manager.equipped_ids.size():
		return
	if _is_dedup_press(event):
		empty_slots[index].accept_event()
		slot_manage_requested.emit(index)


func _on_gear_input(event: InputEvent) -> void:
	if not _in_station:
		return
	if _is_dedup_press(event):
		gear_button.accept_event()
		manage_requested.emit()


func setup(power_manager: PowerManager, shared_tooltip: PowerTooltip, price_resolver: Callable = Callable()) -> void:
	manager = power_manager
	tooltip = shared_tooltip
	_price_resolver = price_resolver
	if manager != null:
		manager.loadout_changed.connect(rebuild)
		manager.state_changed.connect(refresh)
		manager.targeting_changed.connect(_on_targeting_changed)
		manager.power_ready.connect(_on_power_ready)
	rebuild()


func set_context(in_station: bool, station_number: int, is_campaign := false) -> void:
	_in_station = in_station
	_station_number = station_number
	_is_campaign = is_campaign
	if is_instance_valid(gear_button):
		gear_button.visible = in_station
	for i in range(empty_slots.size()):
		var occupied := manager != null and i < manager.equipped_ids.size()
		empty_slots[i].mouse_filter = Control.MOUSE_FILTER_STOP if (in_station and not occupied) else Control.MOUSE_FILTER_IGNORE
		empty_slots[i].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (in_station and not occupied) else Control.CURSOR_ARROW
		empty_slots[i].tooltip_text = "Configurer cet emplacement de pouvoir" if (in_station and not occupied) else ""
		empty_slots[i].queue_redraw()
	if not in_station:
		_highlighted_slot = -2
	refresh()


func set_highlighted_slot(slot_index: int) -> void:
	_highlighted_slot = slot_index
	for s in empty_slots:
		s.queue_redraw()
	if is_instance_valid(gear_button):
		gear_button.queue_redraw()
	refresh()


func rebuild() -> void:
	if manager == null:
		return
	var equipped := manager.equipped_ids
	for i in range(PowerManager.MAX_EQUIPPED):
		var btn := buttons[i]
		if i < equipped.size():
			var p := manager.get_power(equipped[i])
			btn.configure(p)
			btn.visible = p != null
		else:
			btn.configure(null)
			btn.visible = false
		var occupied := i < equipped.size()
		empty_slots[i].mouse_filter = Control.MOUSE_FILTER_STOP if (_in_station and not occupied) else Control.MOUSE_FILTER_IGNORE
		empty_slots[i].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (_in_station and not occupied) else Control.CURSOR_ARROW
		empty_slots[i].queue_redraw()
	refresh()


func refresh() -> void:
	if manager == null:
		return
	var equipped := manager.equipped_ids
	for i in range(PowerManager.MAX_EQUIPPED):
		var btn := buttons[i]
		if i < equipped.size():
			var pid := equipped[i]
			var p := manager.get_power(pid)
			if p == null:
				continue
			var display_state := manager.get_power_state(pid)
			if _in_station and _highlighted_slot == i:
				display_state = ActivePower.State.SELECTED
			btn.update_state(
				display_state,
				manager.get_cooldown_remaining(pid),
				p.cooldown,
				manager.get_active_remaining(pid),
				manager.get_active_duration(pid),
				_in_station
			)
	_update_targeting_banner()
	# Met à jour la tooltip si elle est ouverte (pour le décompte en temps réel).
	if tooltip != null and tooltip.visible and _tooltip_owner_id != "" and is_instance_valid(_tooltip_anchor):
		var p_tip := manager.get_power(_tooltip_owner_id)
		if p_tip != null and _tooltip_anchor.get_parent() != null and empty_slots.has(_tooltip_anchor.get_parent()):
			_show_tooltip_for(p_tip, _tooltip_anchor)


func _on_button_activated(power_id: String, slot_index: int) -> void:
	if _in_station:
		slot_manage_requested.emit(slot_index)
	else:
		power_pressed.emit(power_id)


func _on_power_ready(power_id: String) -> void:
	for btn in buttons:
		if btn.visible and btn.power_id == power_id:
			btn.flash_ready()
			break


func _on_targeting_changed(_power_id: String) -> void:
	_update_targeting_banner()


func _update_targeting_banner() -> void:
	if manager == null or _in_station or manager.selected_power_id == "":
		targeting_banner.visible = false
		return
	var p := manager.get_power(manager.selected_power_id)
	if p == null:
		targeting_banner.visible = false
		return
	targeting_label.text = "%s — Sélectionnez un wagon compatible" % p.display_name
	targeting_banner.reset_size()
	var vp := get_viewport_rect().size
	var bsize := targeting_banner.get_combined_minimum_size()
	targeting_banner.global_position = Vector2(
		(vp.x - bsize.x) * 0.5,
		vp.y - 70.0 - bsize.y - 14.0
	)
	targeting_banner.visible = true


func _shortcut_for_power(power_id: String) -> String:
	if manager == null:
		return ""
	var idx := manager.equipped_ids.find(power_id)
	return "Touche %d" % (idx + 1) if idx >= 0 and idx < PowerManager.MAX_EQUIPPED else ""


func _show_tooltip_for(p: ActivePower, anchor: Control) -> void:
	if tooltip == null or manager == null:
		return
	var price := p.unlock_cost
	if _price_resolver.is_valid():
		price = int(_price_resolver.call(p.unlock_cost))
	tooltip.show_for_power(p, manager, anchor, _station_number, price, _in_station, _shortcut_for_power(p.id), _is_campaign)


func _on_tooltip_requested(power_id: String, anchor: Control) -> void:
	if manager == null:
		return
	var p := manager.get_power(power_id)
	if p == null:
		return
	_tooltip_owner_id = power_id
	_tooltip_anchor = anchor
	_show_tooltip_for(p, anchor)


func _on_tooltip_dismissed(power_id: String) -> void:
	if _tooltip_owner_id == power_id and tooltip != null:
		tooltip.hide()
		_tooltip_owner_id = ""
		_tooltip_anchor = null
