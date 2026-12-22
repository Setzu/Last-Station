extends Node
const PATH := "user://achievements.json"
var definitions: Array = []
var stats: Dictionary = {}
var unlocked: Dictionary = {}
var pending: Array = []
var busy := false
var layer: CanvasLayer
var audio: AudioStreamPlayer
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://resources/achievements.json"))
	if raw is Array:
		definitions = raw
	if FileAccess.file_exists(PATH):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if saved is Dictionary:
			stats = saved.get("stats", {})
			unlocked = saved.get("unlocked", {})
	layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	audio = AudioStreamPlayer.new()
	audio.bus = AudioSettings.EFFECTS
	add_child(audio)
func record(values: Dictionary, increments: Dictionary = {}) -> void:
	for key in values:
		stats[key] = maxi(int(stats.get(key, 0)), int(values[key]))
	for key in increments:
		stats[key] = int(stats.get(key, 0)) + int(increments[key])
	for d in definitions:
		if not unlocked.has(d.id) and int(stats.get(d.key, 0)) >= int(d.target):
			unlocked[d.id] = true
			pending.append(d)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"stats": stats, "unlocked": unlocked}))
	if not busy and not pending.is_empty():
		_show_next()
func finish_trip(region: String, weather: String, damage: int, hp_ratio: float, produced: int) -> void:
	var key: String = {"Vallée centrale": "texas", "Col du Nord": "siberia", "Plaine du Sud": "japan", "Forêt tropicale": "tropical", "Côte maritime": "coast", "Terres volcaniques": "volcanic", "Zone industrielle": "industrial"}.get(region, "texas")
	var streak := int(stats.get("current_clean", 0)) + 1 if damage == 0 else 0
	stats["current_clean"] = streak
	var inc := {"trips": 1, "produced": produced}
	inc[key] = 1
	if weather != "":
		inc[weather] = 1
	var count := 0
	for w in ["rain", "sandstorm", "snowstorm", "thunderstorm"]:
		if int(stats.get(w, 0)) > 0 or weather == w:
			count += 1
	record({"clean": streak, "edge": int(hp_ratio < 0.05), "weatherall": count}, inc)
func style(tint: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = tint
	s.border_color = edge
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s
func _show_next() -> void:
	if pending.is_empty():
		busy = false
		return
	busy = true
	var d: Dictionary = pending.pop_front()
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -425
	panel.offset_right = -20
	panel.offset_top = 85
	panel.add_theme_stylebox_override("panel", style(Color("20282e"), Color("d6b278")))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(preload("res://ui/achievement_badges.gd").make(d.id, 56))
	var label := Label.new()
	label.text = "SUCCÈS DÉBLOQUÉ\n" + str(d.name)
	label.add_theme_color_override("font_color", Color("e5c38c"))
	label.add_theme_font_size_override("font_size", 17)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	var path := "res://assets/audio/achievement_unlock.wav"
	if ResourceLoader.exists(path):
		audio.stream = load(path) as AudioStream
		audio.play()
	var tween := create_tween().set_ignore_time_scale(true)
	panel.modulate.a = 0
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(3.0)
	tween.tween_property(panel, "modulate:a", 0.0, 0.3)
	await tween.finished
	panel.queue_free()
	_show_next()


