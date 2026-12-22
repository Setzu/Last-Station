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
	heading.text = "Tempête de sable" if current == "sandstorm" else str(Rules.WEATHER.get(current, game.EVENT_NAMES.get(current, "")))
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
	var limit := " (maximum %d s)" % Rules.LIMIT if game.network.mode == Rules.SURVIVAL else ""
	var sheltered: bool = game.has_method("is_in_tunnel") and bool(game.call("is_in_tunnel"))
	match current:
		"rain", "sandstorm":
			if sheltered:
				return "Abrité dans le tunnel : la perte de portée est suspendue."
			var loss := String.num(100.0 * (1.0 - game.turret_range_factor()), 1).replace(".", ",")
			return "La portée des tourelles diminue de %s %% pendant ce trajet." % loss
		"snowstorm":
			if sheltered:
				return "Abrité dans le tunnel : la perte de production est suspendue."
			return "Le trajet dure %d %% de plus%s et la production de ressources baisse de %d %%." % [roundi(100 * (Rules.SNOW_TIME - 1)), limit, roundi(100 * Rules.SNOW_LOSS)]
		"thunderstorm":
			if sheltered:
				return "Abrité dans le tunnel : votre blindage est de nouveau actif."
			return "L’orage neutralise le blindage des wagons et de la locomotive."
		"salvage":
			if game.event_resources > 0:
				return "Vous avez récupéré %d ressources dans le train abandonné." % game.event_resources
			if not game.event_pending and not game.passing_convoy.visible:
				return "Le train est passé. Aucune ressource récupérée."
			return "À 45 %% du trajet, cliquez sur le train abandonné pour récupérer jusqu’à %d ressources selon la place disponible." % (30 + depth * 5)
		"tunnel":
			return "À 45 % du trajet, le train entre dans l’obscurité et s’abrite des effets météo. La lumière revient 12 secondes avant l’arrivée."
		"ambush":
			if not game.event_pending:
				return "Les deux vagues supplémentaires ont déjà été lancées."
			return "À 45 %% du trajet, deux vagues supplémentaires attaquent le convoi, soit jusqu’à %d drones." % (2 * Rules.wave(depth))
		"breakdown":
			if game.breakdown_stopped:
				return "Production suspendue : des drones attaquent le train immobilisé. Redémarrage automatique dans %d s." % ceili(game.breakdown_remaining())
			if not game.event_pending:
				return "Panne réparée. Le train et la production ont repris."
			return "À mi-parcours, le train s’arrêtera %s s sous une attaque de drones (production suspendue). Cet arrêt est inclus dans la durée annoncée." % String.num(game.breakdown_duration, 2)
		"rich":
			return "La production de ressources double pendant ce trajet, dans la limite du stockage disponible."
		"peace":
			return "Aucune vague de drones pendant ce trajet."
		"merchant":
			if game.event_reward > 0:
				return "Le convoi marchand vous a versé %d $." % game.event_reward
			if not game.event_pending and not game.passing_convoy.visible:
				return "Le convoi est passé. Aucun paiement reçu."
			return "À 45 %% du trajet, cliquez sur le convoi marchand pour recevoir %d $." % (150 + depth * 40)
		"static":
			return "Les wagons d’énergie ne donnent plus de bonus de cadence aux tourelles voisines pendant ce trajet."
	return ""
