extends Node
var player: AudioStreamPlayer
var current := ""
var fade: Tween
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.bus = AudioSettings.MUSIC
	add_child(player)
	set_region("menu")
func set_region(region: String) -> void:
	var key: String = "station" if region == "" else {"Vallée centrale": "texas", "Col du Nord": "siberia", "Plaine du Sud": "japan", "Forêt tropicale": "tropical", "Côte maritime": "coast", "Terres volcaniques": "volcanic", "Zone industrielle": "industrial"}.get(region, "texas")
	if region == "menu":
		key = "menu"
	elif region == "boss":
		key = "boss"
	var path := "res://assets/audio/music_" + key + ".wav"
	if region == "boss" and not ResourceLoader.exists(path):
		return
	if not ResourceLoader.exists(path):
		path = "res://assets/audio/background_music.wav"
	if path == current:
		return
	current = path
	if fade != null:
		fade.kill()
	fade = create_tween()
	fade.tween_property(player, "volume_db", -60.0, 0.6)
	fade.tween_callback(_switch.bind(path))
	fade.tween_property(player, "volume_db", -20.0, 0.8)
func _switch(path: String) -> void:
	player.stop()
	if not ResourceLoader.exists(path):
		return
	var wav := load(path).duplicate() as AudioStreamWAV
	if wav == null:
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	player.stream = wav
	player.play()



