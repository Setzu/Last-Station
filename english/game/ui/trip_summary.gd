extends CanvasLayer

const Frame := preload("res://ui/journey_panel.gd")
const UI := preload("res://ui/rail_ui.gd")

var station := Frame.label("", 18, UI.GOLD)
var event := Frame.label("", 16, UI.PAPER)
var values: Array[Label] = []
var close := Button.new()

func _ready() -> void:
	layer = 5
	hide()
	var dim := ColorRect.new()
	dim.color = Frame.DIM
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := Frame.new()
	center.add_child(frame)
	var box := VBoxContainer.new()
	frame.setup(box, Frame.Scene.ARRIVAL, "TRIP SUMMARY")
	box.add_child(station)
	values.append(Frame.stat(box, "Resources produced", UI.icon(0)))
	values.append(Frame.stat(box, "Enemies destroyed", UI.weapon(0)))
	values.append(Frame.stat(box, "Damage taken", UI.icon(6)))
	values.append(Frame.stat(box, "Furthest station", UI.icon(1)))
	event.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(event)
	close.text = "Continue"
	Frame.action(close, preload("res://assets/ui/play.svg"), true)
	box.add_child(close)
	close.pressed.connect(hide)
	close.focus_next = NodePath(".")
	close.focus_previous = NodePath(".")

func present(game: Node) -> void:
	station.text = "Station %d   /   %s" % [game.station_number, game._route_display(game.route_name)]
	var results := [game.trip_produced, game.trip_kills, game.trip_damage, game.best_station]
	for i in values.size():
		values[i].text = str(results[i])
	event.visible = game.trip_event != ""
	event.text = "Event  ·  " + str(game.EVENT_NAMES.get(game.trip_event, ""))
	if game.event_reward > 0:
		event.text += "    +$%d" % game.event_reward
	elif game.event_resources > 0:
		event.text += "    +%d resources" % game.event_resources
	elif game.trip_event in ["salvage", "merchant"]:
		event.text += "    No reward"
	if game.network.mode == game.Rules.CAMPAIGN and game.network.next_is_final():
		event.visible = true
		event.text = "Final departure • Prepare your train for the Citadel."
	show()
	close.grab_focus()
