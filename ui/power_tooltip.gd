class_name PowerTooltip
extends PanelContainer
## Info-bulle dédiée aux pouvoirs actifs.
## Affiche le nom, la description, la valeur du bonus, la durée,
## la recharge, le ciblage, la recharge restante et le déblocage si verrouillé.
## Se repositionne automatiquement pour ne jamais dépasser des bordures de l'écran.

const UI = preload("res://ui/rail_ui.gd")

var _title_label: Label
var _badge_label: Label
var _desc_label: Label
var _stats_label: Label
var _status_label: Label
var _separator: ColorRect


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 200
	top_level = true
	visible = false
	add_theme_stylebox_override("panel", preload("res://assets/ui/tooltip_frame.tres"))
	custom_minimum_size = Vector2(268, 0)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size.x = 256.0
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	box.add_child(header)

	_title_label = Label.new()
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(_title_label)

	_badge_label = Label.new()
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.add_theme_font_size_override("font_size", 11)
	_badge_label.add_theme_color_override("font_color", UI.PAPER)
	_badge_label.add_theme_stylebox_override("normal", UI.plate(Color("1c393e"), Color("4f6e72"), 4))
	header.add_child(_badge_label)

	_desc_label = Label.new()
	_desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size.x = 256.0
	_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_label.add_theme_font_size_override("font_size", 13)
	_desc_label.add_theme_color_override("font_color", Color("e4decb"))
	box.add_child(_desc_label)

	_separator = ColorRect.new()
	_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_separator.custom_minimum_size.y = 1
	_separator.color = Color("3c5a5f")
	box.add_child(_separator)

	_stats_label = Label.new()
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.custom_minimum_size.x = 256.0
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", UI.PAPER)
	_stats_label.add_theme_constant_override("line_spacing", 3)
	box.add_child(_stats_label)

	_status_label = Label.new()
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size.x = 256.0
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("ffbc50"))
	box.add_child(_status_label)


func show_for_power(
	power: ActivePower,
	manager: PowerManager,
	anchor: Control,
	station_number: int = 1,
	unlock_price: int = -1,
	in_station: bool = false,
	shortcut_hint: String = "",
	is_campaign: bool = false
) -> void:
	if power == null or manager == null:
		hide()
		return
	var pstate := manager.get_power_state(power.id)
	var cd_rem := manager.get_cooldown_remaining(power.id)
	var act_rem := manager.get_active_remaining(power.id)
	var actual_price := power.unlock_cost if unlock_price < 0 else unlock_price

	_title_label.text = power.display_name
	_badge_label.text = power.targeting_label()
	_desc_label.text = power.description

	var lines: Array[String] = [
		"Effet : %s" % power.bonus_summary,
		"Durée : %s" % power.duration_label(),
		"Recharge : %s" % power.cooldown_label(),
		"Ciblage : %s" % power.targeting_label(),
	]
	if shortcut_hint != "":
		lines.append("Raccourci : %s" % shortcut_hint)
	_stats_label.text = "\n".join(lines)

	var status_text := ""
	var status_color := Color("ffbc50")
	if pstate == ActivePower.State.LOCKED:
		if station_number < power.unlock_station:
			status_text = "Verrouillé — %s (%d $)" % [CampaignProgress.unlock_requirement_label(power.unlock_station, is_campaign, station_number, false), actual_price]
		else:
			status_text = "Verrouillé — Déblocable en gare (%d $)" % actual_price
		status_color = Color("d99b6a")
	elif pstate == ActivePower.State.ACTIVE:
		status_text = "Actif — %d s restante(s)" % ceili(act_rem)
		status_color = power.accent_color
	elif pstate == ActivePower.State.COOLDOWN:
		status_text = "En recharge — %d s restante(s)" % ceili(cd_rem)
		status_color = Color("9fb8bc")
	elif pstate == ActivePower.State.SELECTED:
		status_text = "Sélectionnez un wagon compatible"
		status_color = UI.GOLD
	elif in_station:
		status_text = "Disponible en trajet uniquement"
		status_color = Color("9fb8bc")
	else:
		status_text = "Prêt à l'activation"
		status_color = Color("7ae59c")

	_status_label.text = status_text
	_status_label.add_theme_color_override("font_color", status_color)
	_status_label.visible = status_text != ""

	size = Vector2(custom_minimum_size.x, 0.0)
	reset_size()
	visible = true
	_position_near(anchor)
	call_deferred("_position_near", anchor)


func _position_near(anchor: Control) -> void:
	if anchor == null or not is_instance_valid(anchor) or not visible:
		return
	var vp_rect := get_viewport_rect()
	var margin := 10.0
	var tip_size := get_combined_minimum_size()
	if size.x > tip_size.x:
		tip_size.x = size.x
	if size.y > tip_size.y:
		tip_size.y = size.y
	size = tip_size
	var anchor_rect := anchor.get_global_rect()

	# Place par défaut au-dessus du bouton, centré horizontalement.
	var pos := Vector2(
		anchor_rect.position.x + (anchor_rect.size.x - tip_size.x) * 0.5,
		anchor_rect.position.y - tip_size.y - 12.0
	)
	# Si coupé en haut, bascule en dessous.
	if pos.y < margin:
		pos.y = anchor_rect.end.y + 12.0
	# Garde l'info-bulle intégralement visible à l'écran.
	pos.x = clampf(pos.x, margin, maxf(margin, vp_rect.size.x - tip_size.x - margin))
	pos.y = clampf(pos.y, margin, maxf(margin, vp_rect.size.y - tip_size.y - margin))
	global_position = pos
