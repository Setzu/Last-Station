extends Node

signal shake_changed(enabled: bool)

const VISUAL_PATH := "user://visual_settings.cfg"
const UHD := Vector2i(3840, 2160)
const WIDTHS := [960, 1024, 1152, 1280, 1360, 1440, 1536, 1600, 1760, 1920, 2048, 2240, 2560, 3200, 3840]
var shake_enabled := true
var fullscreen := false
var window_size := Vector2i(1600, 900)
var resolution: OptionButton
var screen_toggle: CheckButton
var visual_dirty := false

const UI := preload("res://rail_ui.gd")
const MUSIC := &"Music"
const EFFECTS := &"Effects"
const PATH := "user://audio_settings.cfg"

var volumes := {MUSIC: 100, EFFECTS: 100}
var dialog: AcceptDialog
var preview: AudioStreamPlayer
var dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	var visual := ConfigFile.new()
	visual.load(VISUAL_PATH)
	shake_enabled = bool(visual.get_value("visual", "shake", true))
	fullscreen = bool(visual.get_value("visual", "fullscreen", false))
	window_size = get_window().size
	var saved = visual.get_value("visual", "window_size", window_size)
	if saved is Vector2i and saved.x >= 640 and saved.y >= 360:
		window_size = saved
	if fullscreen or visual.has_section_key("visual", "window_size"):
		_apply_display.call_deferred()

func _load_settings() -> void:
	var config := ConfigFile.new()
	config.load(PATH)
	for bus in volumes:
		var value = config.get_value("audio", bus, 100)
		_apply(bus, clampi(value, 0, 100) if value is int else 100)

func _apply(bus: StringName, percent: int) -> void:
	volumes[bus] = percent
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, percent == 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxi(1, percent) / 100.0))

func _save_settings() -> void:
	if visual_dirty:
		var visual := ConfigFile.new()
		visual.load(VISUAL_PATH)
		visual.set_value("visual", "shake", shake_enabled)
		visual.set_value("visual", "fullscreen", fullscreen)
		visual.set_value("visual", "window_size", window_size)
		visual_dirty = visual.save(VISUAL_PATH) != OK
		if visual_dirty:
			push_warning("Impossible de sauvegarder les réglages vidéo.")
	if not dirty:
		return
	var config := ConfigFile.new()
	for bus in volumes:
		config.set_value("audio", bus, volumes[bus])
	var error := config.save(PATH)
	if error == OK:
		dirty = false
	else:
		push_warning("Impossible de sauvegarder les réglages audio (%s)." % error_string(error))

func _exit_tree() -> void:
	_save_settings()

func open_options() -> void:
	if dialog == null:
		_build_dialog()
	fullscreen = get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	screen_toggle.set_pressed_no_signal(fullscreen)
	if get_window().mode == Window.MODE_WINDOWED:
		window_size = get_window().size
	_refresh_resolutions()
	dialog.popup_centered()

func _usable_screen() -> Rect2i:
	var window := get_window()
	var area := DisplayServer.screen_get_usable_rect(window.current_screen)
	var border := window.get_size_with_decorations() - window.size if window.mode == Window.MODE_WINDOWED else Vector2i(16, 40)
	area.size -= border
	return area

func _refresh_resolutions() -> void:
	resolution.clear()
	var native := DisplayServer.screen_get_size(get_window().current_screen)
	resolution.disabled = fullscreen and native != UHD
	if resolution.disabled:
		resolution.add_item("%d × %d  ·  native" % [native.x, native.y])
		return
	var available := _usable_screen().size
	var current := native if fullscreen else window_size
	var selected := -1
	for width: int in WIDTHS:
		var size := Vector2i(width, width * 9 / 16)
		var native_4k := size == UHD and native == UHD
		if not native_4k and (size.x > available.x or size.y > available.y):
			continue
		if size == current:
			selected = resolution.item_count
		var suffix := " · 4K" if size == UHD else ""
		resolution.add_item("%d × %d" % [size.x, size.y] + suffix)
		resolution.set_item_metadata(resolution.item_count - 1, size)
		if native_4k:
			resolution.get_popup().set_item_tooltip(resolution.item_count - 1, "4K en plein écran")
	if selected == -1:
		selected = resolution.item_count
		resolution.add_item("%d × %d" % [window_size.x, window_size.y])
		resolution.set_item_metadata(selected, window_size)
	resolution.select(selected)

func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = Window.MODE_WINDOWED
		var area := _usable_screen()
		if window_size.x > area.size.x or window_size.y > area.size.y:
			var unit := maxi(1, mini(area.size.x / 16, area.size.y / 9))
			window_size = Vector2i(16, 9) * unit
		window.size = window_size
		window.position = area.position + (area.size - window_size) / 2 + window.position - window.get_position_with_decorations()
	if dialog != null:
		_refresh_resolutions()

func _video_controls(box: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "AFFICHAGE"
	title.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(title)
	screen_toggle = CheckButton.new()
	screen_toggle.text = "Plein écran"
	box.add_child(screen_toggle)
	screen_toggle.toggled.connect(func(enabled: bool):
		fullscreen = enabled
		visual_dirty = true
		_apply_display())
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = "Résolution"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	resolution = OptionButton.new()
	resolution.custom_minimum_size = Vector2(238, 36)
	row.add_child(resolution)
	resolution.item_selected.connect(func(index: int):
		var size: Vector2i = resolution.get_item_metadata(index)
		fullscreen = size == UHD and DisplayServer.screen_get_size(get_window().current_screen) == UHD
		screen_toggle.set_pressed_no_signal(fullscreen)
		if not fullscreen:
			window_size = size
		visual_dirty = true
		_apply_display())
	var shake := CheckButton.new()
	shake.text = "Secousses de caméra"
	shake.button_pressed = shake_enabled
	box.add_child(shake)
	shake.toggled.connect(func(enabled: bool):
		shake_enabled = enabled
		visual_dirty = true
		shake_changed.emit(enabled))

func _build_dialog() -> void:
	dialog = AcceptDialog.new()
	dialog.title = "Options"
	dialog.borderless = true
	dialog.exclusive = true
	add_child(dialog)
	UI.window(dialog)
	dialog.get_ok_button().text = "Retour"
	dialog.get_ok_button().custom_minimum_size = Vector2(158, 38)
	UI.button(dialog.get_ok_button(), null, 28, true)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 462
	box.add_theme_constant_override("separation", 10)
	dialog.add_child(box)
	UI.heading(box, "OPTIONS", UI.icon(7), 54)
	_video_controls(box)
	var audio := Label.new()
	audio.text = "AUDIO"
	audio.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(audio)
	_add_slider(box, MUSIC, "Musique")
	_add_slider(box, EFFECTS, "Effets sonores")
	preview = AudioStreamPlayer.new()
	preview.bus = EFFECTS
	preview.stream = preload("res://assets/audio/upgrade_purchase.wav")
	preview.volume_db = -10.0
	add_child(preview)
	var test := Button.new()
	test.text = "Tester les effets sonores"
	test.custom_minimum_size.y = 40
	UI.button(test, preload("res://assets/ui/play.svg"), 20)
	box.add_child(test)
	test.pressed.connect(func(): preview.play())
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			preview.stop()
			_save_settings())

func _add_slider(box: VBoxContainer, bus: StringName, caption: String) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var title := Label.new()
	title.text = caption
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", UI.PAPER)
	row.add_child(title)
	var percent := Label.new()
	percent.text = "%d %%" % volumes[bus]
	percent.add_theme_color_override("font_color", UI.GOLD)
	row.add_child(percent)
	var slider := HSlider.new()
	slider.name = bus
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = volumes[bus]
	slider.custom_minimum_size.y = 24
	slider.accessibility_name = caption
	slider.add_theme_stylebox_override("slider", UI.plate(Color("071519"), Color("48626a"), 4))
	for key in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(key, UI.plate(UI.GOLD, UI.GOLD, 4))
	box.add_child(slider)
	slider.value_changed.connect(func(value: float):
		_apply(bus, int(value))
		percent.text = "%d %%" % int(value)
		dirty = true)
