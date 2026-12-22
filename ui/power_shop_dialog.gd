class_name PowerShopDialog
extends AcceptDialog
## Interface de gestion et d'achat des pouvoirs actifs en station.
## Permet de consulter tous les pouvoirs, acheter les pouvoirs verrouillés,
## équiper / déséquiper jusqu'à 4 pouvoirs et réordonner leur affichage dans le HUD.

signal buy_requested(power_id: String)
signal equip_requested(power_id: String)
signal unequip_requested(power_id: String)
signal move_requested(power_id: String, direction: int)

const UI = preload("res://ui/rail_ui.gd")

var manager: PowerManager
var tooltip: PowerTooltip
var _header_label: Label
var _loadout_row: HBoxContainer
var _list_box: VBoxContainer
var _balance_label: Label
var _money := 0
var _station_number := 1
var _is_campaign := false
var _price_resolver: Callable


func _init() -> void:
	title = "Pouvoirs actifs"
	borderless = true
	unresizable = true
	exclusive = true
	UI.window(self)
	get_ok_button().text = "Fermer"

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(880, 520)
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	top.add_child(title_box)

	var heading := Label.new()
	heading.text = "POUVOIRS ACTIFS"
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", UI.GOLD)
	title_box.add_child(heading)

	_header_label = Label.new()
	_header_label.add_theme_font_size_override("font_size", 13)
	_header_label.add_theme_color_override("font_color", Color("d2deda"))
	title_box.add_child(_header_label)

	_balance_label = Label.new()
	_balance_label.add_theme_font_size_override("font_size", 19)
	_balance_label.add_theme_color_override("font_color", UI.GOLD)
	_balance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_balance_label)

	# Bandeau des 4 emplacements équipés (avec ordre d'affichage HUD).
	var loadout_panel := PanelContainer.new()
	loadout_panel.add_theme_stylebox_override("panel", UI.plate(Color("163035"), Color("49666a"), 10))
	root.add_child(loadout_panel)

	var loadout_col := VBoxContainer.new()
	loadout_col.add_theme_constant_override("separation", 6)
	loadout_panel.add_child(loadout_col)

	var loadout_caption := Label.new()
	loadout_caption.text = "Équipés pour le prochain trajet (max. 4 — touches 1 à 4)"
	loadout_caption.add_theme_font_size_override("font_size", 13)
	loadout_caption.add_theme_color_override("font_color", UI.PAPER)
	loadout_col.add_child(loadout_caption)

	_loadout_row = HBoxContainer.new()
	_loadout_row.add_theme_constant_override("separation", 12)
	loadout_col.add_child(_loadout_row)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 14
	bar.add_theme_stylebox_override("scroll", UI.plate(Color("192e32"), Color("385458"), 1))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.plate(UI.GOLD if state != "grabber" else Color("c49451"), UI.GOLD, 4))

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)


func setup(power_manager: PowerManager, shared_tooltip: PowerTooltip, price_resolver: Callable = Callable()) -> void:
	manager = power_manager
	tooltip = shared_tooltip
	_price_resolver = price_resolver


func present(money: int, station_number: int, is_campaign := false) -> void:
	_money = money
	_station_number = station_number
	_is_campaign = is_campaign
	refresh()
	popup_centered(Vector2i(930, 600))


func _resolve_price(base_cost: int) -> int:
	if _price_resolver.is_valid():
		return int(_price_resolver.call(base_cost))
	return base_cost


func refresh() -> void:
	if manager == null:
		return
	_balance_label.text = "%d $" % _money
	_header_label.text = "%d / %d équipés   •   %d / %d débloqués" % [
		manager.equipped_ids.size(),
		PowerManager.MAX_EQUIPPED,
		manager.unlocked_ids.size(),
		manager.catalog.size(),
	]

	for child in _loadout_row.get_children():
		child.queue_free()
	for i in range(PowerManager.MAX_EQUIPPED):
		var slot_box := PanelContainer.new()
		slot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_box.add_theme_stylebox_override("panel", UI.plate(Color("102429"), Color("3a565a"), 6))
		_loadout_row.add_child(slot_box)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		slot_box.add_child(row)
		var num := Label.new()
		num.text = "%d" % (i + 1)
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", UI.GOLD)
		row.add_child(num)
		if i < manager.equipped_ids.size():
			var pid := manager.equipped_ids[i]
			var p := manager.get_power(pid)
			var icon := PowerIconButton.new(40.0)
			icon.interactive = false
			icon.configure(p)
			icon.update_state(ActivePower.State.AVAILABLE, 0.0, p.cooldown, 0.0, p.duration, false)
			row.add_child(icon)
			var name_lbl := Label.new()
			name_lbl.text = p.display_name
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			name_lbl.add_theme_font_size_override("font_size", 11)
			name_lbl.add_theme_color_override("font_color", UI.PAPER)
			row.add_child(name_lbl)
			var arrows := VBoxContainer.new()
			arrows.add_theme_constant_override("separation", 2)
			row.add_child(arrows)
			var left_b := Button.new()
			left_b.text = "◄"
			left_b.custom_minimum_size = Vector2(24, 18)
			left_b.add_theme_font_size_override("font_size", 10)
			left_b.disabled = i == 0
			UI.button(left_b)
			left_b.pressed.connect(func(): move_requested.emit(pid, -1))
			arrows.add_child(left_b)
			var right_b := Button.new()
			right_b.text = "►"
			right_b.custom_minimum_size = Vector2(24, 18)
			right_b.add_theme_font_size_override("font_size", 10)
			right_b.disabled = i == manager.equipped_ids.size() - 1
			UI.button(right_b)
			right_b.pressed.connect(func(): move_requested.emit(pid, 1))
			arrows.add_child(right_b)
		else:
			var empty_lbl := Label.new()
			empty_lbl.text = "Emplacement libre"
			empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_lbl.add_theme_font_size_override("font_size", 12)
			empty_lbl.add_theme_color_override("font_color", Color("6f8a8e"))
			row.add_child(empty_lbl)

	for child in _list_box.get_children():
		child.queue_free()

	for p in manager.get_all_powers():
		var card := _build_power_card(p)
		_list_box.add_child(card)


func _build_power_card(p: ActivePower) -> Control:
	var unlocked := manager.is_unlocked(p.id)
	var equipped := manager.is_equipped(p.id)
	var price := _resolve_price(p.unlock_cost)
	var station_ok := _station_number >= p.unlock_station
	var can_afford := _money >= price

	var border_col := UI.GOLD if equipped else (Color("4e6f73") if unlocked else Color("344649"))
	var bg_col := Color("19363c") if unlocked else Color("112327")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.plate(bg_col, border_col, 10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var icon := PowerIconButton.new(58.0)
	icon.interactive = false
	icon.configure(p)
	icon.update_state(
		ActivePower.State.AVAILABLE if unlocked else ActivePower.State.LOCKED,
		0.0,
		p.cooldown,
		0.0,
		p.duration,
		false
	)
	icon.tooltip_requested.connect(func(pid: String, anchor: Control):
		if tooltip != null:
			var tip_p := manager.get_power(pid)
			tooltip.show_for_power(tip_p, manager, anchor, _station_number, _resolve_price(tip_p.unlock_cost), true, "", _is_campaign)
	)
	icon.tooltip_dismissed.connect(func(_pid: String):
		if tooltip != null:
			tooltip.hide()
	)
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	row.add_child(info)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	info.add_child(title_row)

	var name_lbl := Label.new()
	name_lbl.text = p.display_name
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", UI.GOLD if unlocked else Color("a8b6b5"))
	title_row.add_child(name_lbl)

	var tag := Label.new()
	tag.text = p.targeting_label()
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", UI.PAPER)
	tag.add_theme_stylebox_override("normal", UI.plate(Color("22444a"), Color("49666a"), 3))
	title_row.add_child(tag)

	if equipped:
		var slot_idx := manager.equipped_ids.find(p.id) + 1
		var eq_tag := Label.new()
		eq_tag.text = "Équipé (%d)" % slot_idx
		eq_tag.add_theme_font_size_override("font_size", 11)
		eq_tag.add_theme_color_override("font_color", UI.STEEL)
		eq_tag.add_theme_stylebox_override("normal", UI.plate(UI.GOLD, Color("ffe5a0"), 3))
		title_row.add_child(eq_tag)

	var desc := Label.new()
	desc.text = p.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color("e4decb") if unlocked else Color("8ea0a1"))
	info.add_child(desc)

	var stats_lbl := Label.new()
	stats_lbl.text = "%s   •   Durée : %s   •   Recharge : %s" % [p.bonus_summary, p.duration_label(), p.cooldown_label()]
	stats_lbl.add_theme_font_size_override("font_size", 12)
	stats_lbl.add_theme_color_override("font_color", p.accent_color if unlocked else Color("7b8f91"))
	info.add_child(stats_lbl)

	var action_col := VBoxContainer.new()
	action_col.alignment = BoxContainer.ALIGNMENT_CENTER
	action_col.custom_minimum_size.x = 178
	row.add_child(action_col)

	var action := Button.new()
	action.custom_minimum_size = Vector2(174, 42)
	action.add_theme_font_size_override("font_size", 13)
	if not unlocked:
		if not station_ok:
			action.text = "%s\n%d $" % [CampaignProgress.unlock_requirement_label(p.unlock_station, _is_campaign, _station_number, false), price]
			action.disabled = true
			UI.button(action)
		else:
			action.text = "Débloquer — %d $" % price
			action.disabled = not can_afford
			UI.button(action, UI.icon(2), 20, can_afford)
			action.pressed.connect(func(): buy_requested.emit(p.id))
	elif equipped:
		action.text = "Déséquiper"
		UI.button(action)
		action.pressed.connect(func(): unequip_requested.emit(p.id))
	else:
		var full := manager.equipped_ids.size() >= PowerManager.MAX_EQUIPPED
		action.text = "Emplacements pleins" if full else "Équiper"
		action.disabled = full
		UI.button(action, null, 20, not full)
		action.pressed.connect(func(): equip_requested.emit(p.id))
	action_col.add_child(action)
	return card
