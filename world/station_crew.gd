extends BaseButton

const DATA := preload("res://resources/station_dialogue.tres")
const ART := preload("res://assets/sprites/station_crew.png")
const UI := preload("res://ui/rail_ui.gd")
const HISTORY := "user://station_tips.cfg"
const TEXT_SIZE := 16
const LANGUAGES := ["fr", "en"]

var game
var actor := Sprite2D.new()
var bubble := Node2D.new()
var paragraph := TextParagraph.new()
var frame := StyleBoxFlat.new()
var groups: Dictionary = DATA.get_meta("dialogue")
var crew: Array = DATA.get_meta("crew")
var rng := RandomNumberGenerator.new()
var seen: Array = []
var last_tip := ""
var ambient_seen: Array = []
var ambient_pool: Array = []
var tips: Array = []
var wait_time := 0.0
var remaining := 0.0
var active := ""
var touch_index := -1
var overlays: Array[Node] = []

# Native Translation resources use stable IDs in both editions.
static func register_dialogue() -> void:
	var groups: Dictionary = DATA.get_meta("dialogue")
	for i in LANGUAGES.size():
		var book := Translation.new()
		book.locale = LANGUAGES[i]
		for group in groups.values():
			for id in group:
				assert(book.get_message("crew." + id) == "", "Duplicate station line: " + id)
				book.add_message("crew." + id, group[id][i])
		TranslationServer.add_translation(book)

func _init(owner_game) -> void:
	game = owner_game
	name = "StationCrew"
	# Deuxième plan (Terrain, juste sous les rails) : centre horizontal x = 740, pieds au sol y = 484.
	position = Vector2(710, 486)
	size = Vector2(60, 64)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	actor.texture = ART
	actor.region_enabled = true
	actor.region_filter_clip_enabled = true
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	actor.centered = false
	actor.offset = Vector2(-256,-512)
	actor.position = Vector2(30,60)
	actor.scale = Vector2.ONE * 0.105
	add_child(actor)
	bubble.z_index = 8
	bubble.modulate = Color(1.24,1.20,1.17)
	bubble.hide()
	add_child(bubble)
	bubble.draw.connect(_paint_bubble)
	frame = UI.plate(Color("0b2025"), UI.GOLD, 0)
	frame.set_corner_radius_all(8)
	frame.set_border_width_all(1)
	frame.shadow_color = Color(0,0,0,0.42)
	frame.shadow_size = 5
	pressed.connect(_teach)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	var file := ConfigFile.new()
	if file.load(HISTORY) == OK:
		seen = file.get_value("log","seen",[])
		last_tip = file.get_value("log","last","")

func _ready() -> void:
	# Watch dynamically created windows too (armory, confirmations and options).
	for parent in [game, AudioSettings]:
		parent.child_entered_tree.connect(_watch_window)
		for child in parent.get_children():
			_watch_window(child)
	for panel in [game.pause_menu,game.game_over_menu,game.summary_dialog,game.convoy_drawer,game.power_drawer,game.power_tooltip]:
		_watch(panel)
	var rules = game.survival_config
	tips = groups.basic.keys() + groups.tips.keys()
	tips.append_array(groups.survival.keys() if game._is_survival_run() else groups.campaign.keys())
	if not rules.powers_disabled():
		tips.append_array(groups.powers.keys())
	if not rules.manual_route_disabled():
		tips.append_array(groups.route.keys())
	if rules.armor_disabled():
		tips.erase("armor")
		tips.erase("storm")
	if rules.station_repair_disabled():
		tips.erase("service")
		tips.erase("repair_bill")

func _watch_window(node: Node) -> void:
	if node is Window:
		_watch(node)

func _watch(node: Node) -> void:
	if node == null or node in overlays:
		return
	overlays.append(node)
	node.visibility_changed.connect(_check_overlay)
	node.tree_exiting.connect(overlays.erase.bind(node), CONNECT_ONE_SHOT)
	_check_overlay()

func _blocked() -> bool:
	if not game.station_reached or game.ended or get_tree().paused:
		return true
	for item in overlays:
		if item.visible:
			return true
	return false

func _check_overlay() -> void:
	if _blocked():
		silence()

const POSES := [
	ART,
	preload("res://assets/sprites/station_crew_prepare.png"),
	preload("res://assets/sprites/station_crew_lift.png"),
	preload("res://assets/sprites/station_crew_gesture.png")
]
# Each pair selects a drawing and its exposure in seconds. Feet stay anchored.
const GESTURES := {
	"chief": [[1,0.16],[2,0.14],[3,1.05],[2,0.19],[1,0.16]],
	"trader": [[1,0.24],[2,0.18],[3,0.65],[1,0.22],[3,0.48],[1,0.22]],
	"foreman": [[2,0.14],[3,0.64],[2,0.16]],
	"guard": [[1,0.15],[2,0.16],[3,2.1],[2,0.2],[1,0.16]],
	"mechanic": [[1,0.14],[2,0.19],[3,0.9],[2,0.28],[1,0.18]],
	"traveler": [[1,0.24],[2,1.15],[1,0.28]]
}
var gesture: Array = []
var pose_index := 0
var pose_time := 0.0

func _advance_gesture(delta: float) -> void:
	if gesture.is_empty():
		return
	pose_time -= delta
	if pose_time > 0.0:
		return
	if pose_index == gesture.size():
		actor.texture = ART
		pose_index = 0
		pose_time = rng.randf_range(6.0,12.0)
		return
	var pose: Array = gesture[pose_index]
	actor.texture = POSES[pose[0]]
	pose_time = pose[1]
	pose_index += 1

func arrive(kind: int, country: int) -> void:
	silence()
	actor.texture = ART
	gesture = GESTURES.get(crew[kind], [])
	pose_index = 0
	pose_time = rng.randf_range(1.2,3.0)
	actor.region_rect = Rect2((kind % 3)*512, (kind / 3)*512, 512, 512)
	ambient_pool = groups[crew[kind]].keys() + groups["place%d" % country].keys() + groups.common.keys()
	wait_time = rng.randf_range(24.0,41.0)

func silence() -> void:
	touch_index = -1
	bubble.hide()
	active = ""
	remaining = 0.0
	wait_time = maxf(wait_time, 16.0)

func _gui_input(event: InputEvent) -> void:
	# Godot normally maps a tap to a mouse click. Also support direct touch
	# when that project setting is disabled, without double advancement.
	if event is InputEventScreenTouch and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
		if event.pressed:
			touch_index = event.index
		elif event.index == touch_index:
			touch_index = -1
			if not event.canceled and Rect2(Vector2.ZERO,size).has_point(event.position):
				_teach()
		accept_event()

func _teach() -> void:
	if _blocked():
		return
	var next := ""
	for id in tips:
		if id not in seen:
			next = id
			break
	if next.is_empty():
		seen.clear()
		next = tips[0] if last_tip != tips[0] else tips[1]
	last_tip = next
	seen.append(next)
	var file := ConfigFile.new()
	file.set_value("log","seen",seen)
	file.set_value("log","last",next)
	file.save(HISTORY)
	_say(next)

func _ambient() -> void:
	var available := ambient_pool.filter(func(id): return id not in ambient_seen)
	if available.is_empty():
		available = ambient_pool.duplicate()
		available.erase(ambient_seen.back())
		ambient_seen.clear()
	var id: String = available[rng.randi_range(0,available.size()-1)]
	ambient_seen.append(id)
	_say(id)

func _say(id: String) -> void:
	active = id
	var line := tr("crew." + id)
	paragraph.clear()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var natural_width := ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	paragraph.width = minf(ceilf(natural_width)+1, minf(340.0, get_viewport_rect().size.x - 56))
	paragraph.add_string(line, ThemeDB.fallback_font, TEXT_SIZE)
	remaining = clampf(2.2 + line.length() * 0.064, 4.0, 14.0)
	wait_time = rng.randf_range(45.0,83.0)
	bubble.show()
	bubble.queue_redraw()

func _paint_bubble() -> void:
	var extent := paragraph.get_size().ceil() + Vector2(28,20)
	var anchor := Vector2(30,-2)
	var x := clampf(anchor.x - extent.x * 0.55, 10-global_position.x, get_viewport_rect().size.x - global_position.x - extent.x - 10)
	var rect := Rect2(Vector2(x,anchor.y-extent.y),extent)
	bubble.draw_style_box(frame,rect)
	bubble.draw_colored_polygon(PackedVector2Array([anchor+Vector2(-8,-1),anchor+Vector2(0,8),anchor+Vector2(8,-1)]),frame.bg_color)
	bubble.draw_polyline(PackedVector2Array([anchor+Vector2(-8,0),anchor+Vector2(0,8),anchor+Vector2(8,0)]),UI.GOLD,1.5,true)
	paragraph.draw(bubble.get_canvas_item(),rect.position+Vector2(14,10),UI.PAPER)

func _process(delta: float) -> void:
	if not game.station_reached or game.ended:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		actor.modulate = Color.WHITE
		if bubble.visible:
			silence()
		return
	var blocked := _blocked()
	mouse_filter = Control.MOUSE_FILTER_IGNORE if blocked else Control.MOUSE_FILTER_STOP
	if blocked:
		if bubble.visible:
			silence()
		actor.modulate = Color.WHITE
		return
	_advance_gesture(delta)
	actor.modulate = Color(1.34,1.23,1.08) if is_hovered() else Color.WHITE
	if bubble.visible:
		remaining -= delta
		if remaining <= 0:
			silence()
	else:
		wait_time -= delta
		if wait_time <= 0:
			_ambient()

func _draw() -> void:
	if is_hovered() and not _blocked():
		draw_set_transform(Vector2(30,32),0,Vector2(0.65,1))
		for radius in [34,29,24]:
			draw_circle(Vector2.ZERO,radius,Color(1.0,0.68,0.24,0.075),true,-1,true)
	draw_set_transform(Vector2(30,59.5),0,Vector2(1,0.20))
	draw_circle(Vector2.ZERO,18,Color(0.03,0.04,0.06,0.34),true,-1,true)
	draw_circle(Vector2.ZERO,12,Color(0.03,0.04,0.06,0.38),true,-1,true)

