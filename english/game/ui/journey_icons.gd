extends Control
## Indicateurs du trajet, visibles uniquement pendant le voyage.
const Rules = preload("res://core/balance.gd")
const UI = preload("res://ui/rail_ui.gd")
const SHEET := preload("res://assets/ui/journey_events.png")
const KEYS := ["rain", "snowstorm", "sandstorm", "thunderstorm",
	"salvage", "tunnel", "ambush", "breakdown", "rich", "peace", "merchant", "static"]
var slots: Array[Button] = []
var tip := PanelContainer.new()
var heading := Label.new()
var detail := Label.new()
var current := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(782, 15)
	for i in 2:
		var button := Button.new()
		button.position.x = i * 58
		button.size = Vector2(52, 52)
		button.focus_mode = Control.FOCUS_NONE
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = true
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.mouse_default_cursor_shape = Control.CURSOR_HELP
		for state in ["normal", "hover", "pressed"]:
			var frame := UI.plate(Color("092026"), Color("547071") if state == "normal" else UI.GOLD, 4)
			frame.set_corner_radius_all(9)
			button.add_theme_stylebox_override(state, frame)
		button.mouse_entered.connect(_show_tip.bind(button))
		button.mouse_exited.connect(_leave.bind(button))
		button.pressed.connect(_show_tip.bind(button))
		add_child(button)
		slots.append(button)
	tip.position = Vector2(-36, 75)
	tip.z_index = 20
	var style := UI.plate(UI.STEEL, UI.GOLD, 14)
	style.shadow_color = Color(0,0,0,0.5)
	style.shadow_size = 5
	style.set_corner_radius_all(7)
	tip.add_theme_stylebox_override("panel", style)
	add_child(tip)
	var stack := VBoxContainer.new()
	tip.add_child(stack)
	stack.add_child(heading)
	stack.add_child(detail)
	heading.add_theme_color_override("font_color", UI.GOLD)
	heading.add_theme_font_size_override("font_size", 19)
	detail.add_theme_color_override("font_color", UI.PAPER)
	detail.add_theme_font_size_override("font_size", 16)
	detail.custom_minimum_size.x = 295
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for node in [tip, stack, heading, detail]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()

func clear() -> void:
	current = ""
	tip.hide()
	hide()
	for button in slots:
		button.hide()

func show_effects(weather: String, event: String) -> void:
	clear()
	var count := 0
	for key in [weather, event]:
		var index := KEYS.find(key)
		if index < 0:
			continue
		var art := AtlasTexture.new()
		art.atlas = SHEET
		art.region = Rect2((index % 4) * 362, (index / 4) * 362, 362, 362)
		art.filter_clip = true
		var button := slots[count]
		button.icon = art
		button.set_meta("effect", key)
		button.show()
		count += 1
	visible = count > 0
	position.x = 840 if count == 1 else 782

func _show_tip(button: Button) -> void:
	current = button.get_meta("effect")
	var game = get_parent()
	heading.text = "Sandstorm" if current == "sandstorm" else str(Rules.WEATHER.get(current, game.EVENT_NAMES.get(current, "")))
	tip.position.x = 806 - position.x
	tip.show()
	_process(0.0)

func _leave(button: Button) -> void:
	if button.get_meta("effect", "") == current:
		tip.hide()

func _input(event: InputEvent) -> void:
	if tip.visible and event is InputEventScreenTouch and event.pressed:
		tip.hide()

func _process(_delta: float) -> void:
	if tip.visible:
		var message := _description(get_parent())
		if message != detail.text:
			detail.text = message
			tip.reset_size()

func _description(game) -> String:
	var depth: int = game._leg_depth()
	var limit := " (max %d s)" % Rules.LIMIT if game.network.mode == Rules.SURVIVAL else ""
	match current:
		"rain", "sandstorm":
			var loss := String.num(100.0 * (1.0 - game.turret_range_factor()), 1)
			return "Turret range drops by %s%% this trip." % loss
		"snowstorm":
			return "Travel takes %d%% longer%s and resource production drops by %d%%." % [roundi(100 * (Rules.SNOW_TIME - 1)), limit, roundi(100 * Rules.SNOW_LOSS)]
		"thunderstorm":
			return "The storm disables all car and engine armor."
		"salvage":
			if game.event_resources > 0:
				return "You recovered %d resources from the abandoned train." % game.event_resources
			if not game.event_pending and not game.passing_convoy.visible:
				return "The train has passed. No resources recovered."
			return "At 45%% of the trip, click the abandoned train to salvage up to %d resources, depending on free storage." % (30 + depth * 5)
		"tunnel":
			return "At 45% of the trip, the train enters darkness. Daylight returns 12 seconds before arrival."
		"ambush":
			if not game.event_pending:
				return "Both extra waves have already launched."
			return "At 45%% of the trip, two extra waves attack your train with up to %d drones." % (2 * Rules.wave(depth))
		"breakdown":
			if game.breakdown_stopped:
				return "Production halted while drones attack the stalled train. Automatic restart in %d s." % ceili(game.breakdown_remaining())
			if not game.event_pending:
				return "Repairs complete. Travel and production have resumed."
			return "Halfway through the trip, your train will stop for %s s under drone attack. Production will pause. Travel time includes this stop." % String.num(game.breakdown_duration, 2)
		"rich":
			return "Resource production doubles for this trip until storage is full."
		"peace":
			return "No drone waves this trip."
		"merchant":
			if game.event_reward > 0:
				return "The merchant convoy paid you $%d." % game.event_reward
			if not game.event_pending and not game.passing_convoy.visible:
				return "The convoy has passed. No payment received."
			return "At 45%% of the trip, click the merchant convoy to receive $%d." % (150 + depth * 40)
		"static":
			return "Energy cars no longer boost nearby turret fire rates this trip."
	return ""
