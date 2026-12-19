extends Node

var shot: AudioStream
var whistle: AudioStream
var running: AudioStreamPlayer
var horn: AudioStreamPlayer

func _ready() -> void:
	shot = _load_audio("turret_shot.wav")
	running = AudioStreamPlayer.new()
	running.bus = AudioSettings.EFFECTS
	add_child(running)
	running.stream = _load_audio("train_running.wav")
	if running.stream is AudioStreamWAV:
		var wav := running.stream.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
		running.stream = wav
	running.volume_db = -15.0
	horn = AudioStreamPlayer.new()
	horn.bus = AudioSettings.EFFECTS
	add_child(horn)
	horn.stream = _load_audio("train_whistle.wav")
	horn.volume_db = -9.0

func _load_audio(filename: String) -> AudioStream:
	var path := "res://assets/audio/" + filename
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null

func set_moving(value: bool) -> void:
	if value and running.stream != null:
		if not running.playing:
			running.play()
	else:
		running.stop()

func play_whistle() -> void:
	if horn.stream != null:
		horn.play()

var weapon_sounds: Dictionary = {}
func play_shot(kind: int = 0) -> void:
	if not weapon_sounds.has(kind):
		weapon_sounds[kind] = _load_audio(["turret_shot.wav", "cannon_shot.wav", "missile_shot.wav", "laser_shot.wav", "tesla_shot.wav", "antiair_shot.wav"][kind])
	var stream: AudioStream = weapon_sounds[kind] if weapon_sounds[kind] != null else shot
	if stream == null:
		return
	# Bound simultaneous voices during large battles.
	if get_child_count() >= 18:
		return
	var player := AudioStreamPlayer.new()
	player.bus = AudioSettings.EFFECTS
	add_child(player)
	player.stream = stream
	player.volume_db = -13.0
	player.pitch_scale = randf_range(0.9, 1.1)
	player.finished.connect(player.queue_free)
	player.play()

func stop_all() -> void:
	set_weather("")
	running.stop()
	horn.stop()
	for child in get_children():
		if child != running and child != horn and child != weather_player:
			child.queue_free()

var weather_player: AudioStreamPlayer
func set_weather(kind: String) -> void:
	if weather_player == null:
		weather_player = AudioStreamPlayer.new()
		weather_player.bus = AudioSettings.EFFECTS
		add_child(weather_player)
	weather_player.stop()
	if kind == "":
		return
	var stream := _load_audio("weather_" + kind + ".wav")
	if stream is AudioStreamWAV:
		var wav := stream.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
		weather_player.stream = wav
		weather_player.volume_db = -18.0
		weather_player.play()

func play_effect(filename: String) -> void:
	var stream := _load_audio(filename)
	if stream == null:
		return
	var effect := AudioStreamPlayer.new()
	effect.bus = AudioSettings.EFFECTS
	add_child(effect)
	effect.stream = stream
	effect.volume_db = -10.0
	effect.finished.connect(effect.queue_free)
	effect.play()

# Sons optionnels de la V33. En l'absence de fichiers, les effets restent visuels.
var combat_sounds: Dictionary = {}
var combat_last_play: Dictionary = {}
func play_combat_effect(filename: String) -> void:
	if not combat_sounds.has(filename):
		combat_sounds[filename] = _load_audio(filename)
	var stream: AudioStream = combat_sounds[filename]
	if stream == null or get_child_count() >= 18:
		return
	var now := Time.get_ticks_msec()
	if now - int(combat_last_play.get(filename, -1000)) < 100:
		return
	combat_last_play[filename] = now
	var player := AudioStreamPlayer.new()
	player.bus = AudioSettings.EFFECTS
	add_child(player)
	player.stream = stream
	player.volume_db = -15.0 if filename == "impact.wav" else -11.0
	player.finished.connect(player.queue_free)
	player.play()

