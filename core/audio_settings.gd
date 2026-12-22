extends Node

signal shake_changed(enabled: bool)

const VISUAL_PATH := "user://visual_settings.cfg"
const UHD := Vector2i(3840, 2160)
const WIDTHS := [960, 1024, 1152, 1280, 1360, 1440, 1536, 1600, 1760, 1920, 2048, 2240, 2560, 3200, 3840]
const DEFAULT_SHAKE := true
const DISPLAY_MODES := [Window.MODE_WINDOWED, Window.MODE_EXCLUSIVE_FULLSCREEN, Window.MODE_FULLSCREEN]
const FPS_LIMITS := [30, 60, 120, 0]
const DEFAULT_MODE := Window.MODE_WINDOWED
const DEFAULT_QUALITY := 2
const DEFAULT_FPS := 0
const DEFAULT_VSYNC := true
const DEFAULT_WINDOW_SIZE := Vector2i(1600, 900)
const DEFAULT_MUSIC := 100
const DEFAULT_EFFECTS := 100

const FLAGS := {"fr": preload("res://assets/ui/flag_fr.svg"), "en": preload("res://assets/ui/flag_gb.svg")}
var source_language := "en" if ProjectSettings.get_setting("application/config/name") == "Last Station EN" else "fr"
var language := source_language
var _pending_language := source_language
var _language_buttons := {}
var _catalog := preload("res://core/locale_catalog.gd").new()

var shake_enabled := DEFAULT_SHAKE
var display_mode := DEFAULT_MODE
var quality := DEFAULT_QUALITY
var fps_limit := DEFAULT_FPS
var vsync := DEFAULT_VSYNC
var window_size := DEFAULT_WINDOW_SIZE
var _last_rendered_size := Vector2i.ZERO
var resolution: OptionButton
var mode_choice: OptionButton
var quality_choice: OptionButton
var fps_choice: OptionButton
var vsync_toggle: CheckButton
var shake_toggle: CheckButton
var visual_dirty := false

const UI := preload("res://ui/rail_ui.gd")
const MUSIC := &"Music"
const EFFECTS := &"Effects"
const PATH := "user://audio_settings.cfg"

var volumes := {MUSIC: DEFAULT_MUSIC, EFFECTS: DEFAULT_EFFECTS}
var sliders := {}
var percent_labels := {}
var _pending_shake := DEFAULT_SHAKE
var _pending_mode := DEFAULT_MODE
var _pending_quality := DEFAULT_QUALITY
var _pending_fps := DEFAULT_FPS
var _pending_vsync := DEFAULT_VSYNC
var _pending_window_size := DEFAULT_WINDOW_SIZE
var _pending_volumes := {MUSIC: DEFAULT_MUSIC, EFFECTS: DEFAULT_EFFECTS}
var _syncing_ui := false

var dialog: AcceptDialog
var apply_button: Button
var defaults_button: Button
var back_button: Button
var status_label: Label
var embedded_hint: Label
var preview: AudioStreamPlayer
var menu_click := AudioStreamPlayer.new()
var menu_hover := AudioStreamPlayer.new()
const MENU_SCENES := ["res://ui/menu.tscn", "res://ui/achievement_menu.tscn",
	"res://ui/pause_menu.tscn", "res://ui/game_over.tscn"]
var dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	preload("res://core/cursor_theme.gd").apply(get_window())
	preload("res://world/station_crew.gd").register_dialogue()
	_catalog.setup(source_language)
	var prefs := ConfigFile.new()
	prefs.load(VISUAL_PATH)
	_set_language(str(prefs.get_value("visual", "language", source_language)))
	_load_settings()
	# Le clic doit finir de jouer même si le bouton change immédiatement de scène.
	menu_click.bus = EFFECTS
	menu_click.stream = preload("res://assets/audio/menu_button_click.wav")
	menu_click.volume_db = -10.0
	add_child(menu_click)
	menu_hover.bus = EFFECTS
	menu_hover.stream = preload("res://assets/audio/menu_button_hover.wav")
	menu_hover.volume_db = -10.0
	add_child(menu_hover)
	get_tree().node_added.connect(_bind_menu_audio)
	var visual := ConfigFile.new()
	if visual.load(VISUAL_PATH) == OK:
		shake_enabled = bool(visual.get_value("visual", "shake", DEFAULT_SHAKE))
		# Older settings used the non-exclusive fullscreen mode.
		var old_mode := Window.MODE_FULLSCREEN if visual.get_value("visual", "fullscreen", false) else DEFAULT_MODE
		var saved_mode = visual.get_value("visual", "display_mode", old_mode)
		if saved_mode in DISPLAY_MODES:
			display_mode = saved_mode
		quality = clampi(int(visual.get_value("visual", "quality", DEFAULT_QUALITY)), 0, 2)
		var saved_fps = visual.get_value("visual", "fps_limit", DEFAULT_FPS)
		if saved_fps in FPS_LIMITS:
			fps_limit = saved_fps
		vsync = bool(visual.get_value("visual", "vsync", DEFAULT_VSYNC))
		var saved = visual.get_value("visual", "window_size", DEFAULT_WINDOW_SIZE)
		if saved is Vector2i and saved.x >= 640 and saved.y >= 360:
			window_size = saved
	elif not _is_embedded_window() and DisplayServer.get_name() != "headless":
		window_size = get_window().size
	_apply_timing()
	if not OS.has_feature("movie") and not _is_embedded_window() and (display_mode != DEFAULT_MODE or visual.has_section_key("visual", "window_size")):
		_apply_display.call_deferred()

func effect_count(maximum: int) -> int:
	return roundi(maximum * [0.35, 0.65, 1.0][quality])

func _apply_timing() -> void:
	if OS.has_feature("movie") or DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = fps_limit
	if not _is_embedded_window():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)

func _is_embedded_window() -> bool:
	var window := get_window()
	return window != null and window.has_method("is_embedded") and bool(window.call("is_embedded"))

func _bind_menu_audio(node: Node) -> void:
	if not (node is BaseButton or node is TabBar):
		return
	var parent := node.get_parent()
	while parent != null and parent != dialog and parent.scene_file_path not in MENU_SCENES:
		parent = parent.get_parent()
	if parent == null:
		return
	if node is TabBar:
		if not node.tab_clicked.is_connected(_tab_click):
			node.tab_clicked.connect(_tab_click)
			node.tab_hovered.connect(_tab_hover)
		return
	var hover := _hover_button.bind(node)
	if not node.mouse_entered.is_connected(hover):
		node.mouse_entered.connect(hover)
	if not node.has_meta("manual_menu_click") and not node.pressed.is_connected(play_menu_click):
		node.pressed.connect(play_menu_click)

func _hover_button(button: BaseButton) -> void:
	if not button.disabled and button.is_visible_in_tree():
		menu_hover.play()

func _tab_hover(index: int) -> void:
	if index >= 0:
		menu_hover.play()

func _tab_click(_index: int) -> void:
	play_menu_click()

func play_menu_click() -> void:
	menu_hover.stop()
	menu_click.play()

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		for bus in volumes:
			var raw = config.get_value("audio", bus, _default_volume(bus))
			var parsed := _default_volume(bus)
			if raw is int or raw is float:
				parsed = clampi(int(round(float(raw))), 0, 100)
			volumes[bus] = parsed
			_apply_bus(bus, parsed)
	else:
		for bus in volumes:
			volumes[bus] = _default_volume(bus)
			_apply_bus(bus, volumes[bus])

func _default_volume(bus: StringName) -> int:
	return DEFAULT_MUSIC if bus == MUSIC else DEFAULT_EFFECTS

func _apply_bus(bus: StringName, percent: int) -> void:
	var clamped := clampi(percent, 0, 100)
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		push_warning("Bus audio introuvable : %s" % bus)
		return
	AudioServer.set_bus_mute(index, clamped == 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxi(1, clamped) / 100.0))

func _apply(bus: StringName, percent: int) -> void:
	var clamped := clampi(percent, 0, 100)
	volumes[bus] = clamped
	_apply_bus(bus, clamped)

func _save_settings() -> void:
	if visual_dirty:
		var visual := ConfigFile.new()
		visual.load(VISUAL_PATH)
		visual.set_value("visual", "language", language)
		visual.set_value("visual", "shake", shake_enabled)
		visual.set_value("visual", "fullscreen", display_mode != DEFAULT_MODE)
		visual.set_value("visual", "display_mode", display_mode)
		visual.set_value("visual", "quality", quality)
		visual.set_value("visual", "fps_limit", fps_limit)
		visual.set_value("visual", "vsync", vsync)
		visual.set_value("visual", "window_size", window_size)
		var v_err := visual.save(VISUAL_PATH)
		visual_dirty = v_err != OK
		if visual_dirty:
			push_warning("Impossible de sauvegarder les réglages vidéo (%s)." % error_string(v_err))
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

func _save_all_now() -> bool:
	visual_dirty = true
	dirty = true
	_save_settings()
	return not visual_dirty and not dirty

func _exit_tree() -> void:
	preload("res://core/cursor_theme.gd").clear()
	TranslationServer.remove_translation(_catalog)
	_save_settings()

func _set_language(code: String) -> void:
	language = code if FLAGS.has(code) else source_language
	if language == source_language:
		TranslationServer.remove_translation(_catalog)
	else:
		TranslationServer.add_translation(_catalog)
	TranslationServer.set_locale(language)

func _add_languages(heading: Label) -> void:
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var group := ButtonGroup.new()
	for code in FLAGS:
		var b := Button.new()
		b.name = "Language_" + code
		b.text = "Français" if code == "fr" else "English"
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(138,38)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UI.button(b, FLAGS[code], 32)
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_hover_pressed_color", UI.STEEL)
		b.add_theme_stylebox_override("hover_pressed", b.get_theme_stylebox("pressed"))
		heading.get_parent().add_child(b)
		_language_buttons[code] = b
		b.pressed.connect(func():
			_pending_language = code
			_on_pending_changed())

func open_options() -> void:
	if dialog == null:
		_build_dialog()
	# Ne pas écraser la taille/mode sauvegardés si le jeu tourne dans l'onglet intégré de l'éditeur.
	if not _is_embedded_window() and DisplayServer.get_name() != "headless":
		if get_window().mode in DISPLAY_MODES:
			display_mode = get_window().mode
		if get_window().mode == Window.MODE_WINDOWED and not visual_dirty:
			var current_size := get_window().size
			if current_size.x >= 640 and current_size.y >= 360 and current_size != _last_rendered_size:
				window_size = current_size
	_load_pending_from_applied()
	_sync_ui_from_pending()
	_set_status("", UI.PAPER)
	_update_embedded_hint()
	_update_action_buttons()
	dialog.reset_size()
	dialog.popup_centered()

func _load_pending_from_applied() -> void:
	_pending_language = language
	_pending_shake = shake_enabled
	_pending_mode = display_mode
	_pending_quality = quality
	_pending_fps = fps_limit
	_pending_vsync = vsync
	_pending_window_size = window_size
	_pending_volumes = volumes.duplicate()

func _has_pending_changes() -> bool:
	if _pending_language != language or _pending_shake != shake_enabled:
		return true
	if _pending_mode != display_mode or _pending_quality != quality or _pending_fps != fps_limit or _pending_vsync != vsync:
		return true
	if _pending_window_size != window_size:
		return true
	for bus in volumes:
		if int(_pending_volumes.get(bus, 100)) != int(volumes[bus]):
			return true
	return false

func _matches_defaults() -> bool:
	return (
		_pending_language == source_language
		and _pending_shake == DEFAULT_SHAKE
		and _pending_mode == DEFAULT_MODE
		and _pending_quality == DEFAULT_QUALITY
		and _pending_fps == DEFAULT_FPS
		and _pending_vsync == DEFAULT_VSYNC
		and _pending_window_size == DEFAULT_WINDOW_SIZE
		and int(_pending_volumes.get(MUSIC, DEFAULT_MUSIC)) == DEFAULT_MUSIC
		and int(_pending_volumes.get(EFFECTS, DEFAULT_EFFECTS)) == DEFAULT_EFFECTS
	)

func _sync_ui_from_pending() -> void:
	_syncing_ui = true
	for code in _language_buttons:
		_language_buttons[code].set_pressed_no_signal(code == _pending_language)
	if is_instance_valid(mode_choice):
		mode_choice.select(DISPLAY_MODES.find(_pending_mode))
		quality_choice.select(_pending_quality)
		fps_choice.select(FPS_LIMITS.find(_pending_fps))
		vsync_toggle.set_pressed_no_signal(_pending_vsync)
	if is_instance_valid(shake_toggle):
		shake_toggle.set_pressed_no_signal(_pending_shake)
	for bus in [MUSIC, EFFECTS]:
		var val := int(_pending_volumes.get(bus, _default_volume(bus)))
		if sliders.has(bus) and is_instance_valid(sliders[bus]):
			(sliders[bus] as HSlider).set_value_no_signal(val)
		if percent_labels.has(bus) and is_instance_valid(percent_labels[bus]):
			(percent_labels[bus] as Label).text = "%d %%" % val
	_refresh_resolutions()
	_syncing_ui = false

func _update_action_buttons() -> void:
	var has_changes := _has_pending_changes()
	if is_instance_valid(apply_button):
		apply_button.disabled = not has_changes
		UI.button(apply_button, null, 20, has_changes)
	if is_instance_valid(defaults_button):
		defaults_button.disabled = _matches_defaults()

func _set_status(text: String, color: Color) -> void:
	if not is_instance_valid(status_label):
		return
	status_label.text = text
	status_label.add_theme_color_override("font_color", color)

func _update_embedded_hint() -> void:
	if not is_instance_valid(embedded_hint):
		return
	embedded_hint.visible = _is_embedded_window()

func _on_pending_changed() -> void:
	_update_action_buttons()
	if _has_pending_changes():
		_set_status("Modifications non appliquées", UI.GOLD)
	else:
		_set_status("", UI.PAPER)

func apply_pending() -> void:
	var display_changed := _pending_mode != display_mode or _pending_window_size != window_size
	var shake_did_change := _pending_shake != shake_enabled
	if _pending_language != language:
		_set_language(_pending_language)
	shake_enabled = _pending_shake
	display_mode = _pending_mode
	quality = _pending_quality
	fps_limit = _pending_fps
	vsync = _pending_vsync
	window_size = _pending_window_size
	for bus in volumes:
		_apply(bus, int(_pending_volumes.get(bus, _default_volume(bus))))
	if shake_did_change:
		shake_changed.emit(shake_enabled)
	var clamped_to := Vector2i.ZERO
	if display_changed:
		clamped_to = _apply_display()
	_apply_timing()
	var saved_ok := _save_all_now()
	_update_action_buttons()
	if not saved_ok:
		_set_status("Appliqué, mais échec de sauvegarde sur disque", Color("ff8a6b"))
	elif display_changed and _is_embedded_window():
		_set_status("✓ Sauvegardé (fenêtre intégrée : taille pilotée par l'éditeur)", UI.GOLD)
	elif clamped_to != Vector2i.ZERO:
		_set_status("✓ Appliqué (ajusté à %d × %d pour votre écran)" % [clamped_to.x, clamped_to.y], UI.GOLD)
	else:
		_set_status("✓ Réglages appliqués et sauvegardés", Color("a9e59c"))

func load_defaults_pending() -> void:
	_pending_language = source_language
	_pending_shake = DEFAULT_SHAKE
	_pending_mode = DEFAULT_MODE
	_pending_quality = DEFAULT_QUALITY
	_pending_fps = DEFAULT_FPS
	_pending_vsync = DEFAULT_VSYNC
	_pending_window_size = DEFAULT_WINDOW_SIZE
	_pending_volumes = {MUSIC: DEFAULT_MUSIC, EFFECTS: DEFAULT_EFFECTS}
	for bus in [MUSIC, EFFECTS]:
		_apply_bus(bus, int(_pending_volumes[bus]))
	_sync_ui_from_pending()
	_update_action_buttons()
	if _has_pending_changes():
		_set_status("Valeurs par défaut chargées — cliquez sur Appliquer", UI.GOLD)
	else:
		_set_status("Les réglages sont déjà par défaut", Color("a9e59c"))

func cancel_pending() -> void:
	if _has_pending_changes():
		for bus in volumes:
			_apply_bus(bus, int(volumes[bus]))
		_load_pending_from_applied()
		_sync_ui_from_pending()
		_update_action_buttons()
	_set_status("", UI.PAPER)

func _usable_screen() -> Rect2i:
	var window := get_window()
	var area := DisplayServer.screen_get_usable_rect(window.current_screen)
	var border := window.get_size_with_decorations() - window.size if (window.mode == Window.MODE_WINDOWED and not _is_embedded_window()) else Vector2i(16, 40)
	area.size -= border
	return area

func _refresh_resolutions() -> void:
	if not is_instance_valid(resolution):
		return
	resolution.clear()
	var native := DisplayServer.screen_get_size(get_window().current_screen)
	resolution.disabled = _pending_mode != DEFAULT_MODE or _is_embedded_window()
	if resolution.disabled:
		resolution.add_item("—" if _is_embedded_window() else "%d × %d  ·  native" % [native.x, native.y])
		resolution.set_item_metadata(0, native)
		return
	var available := _usable_screen().size
	var current := _pending_window_size
	var selected := -1
	for width: int in WIDTHS:
		var size := Vector2i(width, width * 9 / 16)
		if size.x > available.x or size.y > available.y:
			continue
		if size == current:
			selected = resolution.item_count
		resolution.add_item("%d × %d" % [size.x, size.y] + ("  ·  4K" if size == UHD else ""))
		resolution.set_item_metadata(resolution.item_count - 1, size)
	if selected == -1:
		selected = resolution.item_count
		resolution.add_item("%d × %d" % [_pending_window_size.x, _pending_window_size.y])
		resolution.set_item_metadata(selected, _pending_window_size)
	resolution.select(selected)

## Retourne la taille réellement appliquée si elle a dû être réduite pour tenir dans l'écran, sinon Vector2i.ZERO.
func _apply_display() -> Vector2i:
	if DisplayServer.get_name() == "headless" or _is_embedded_window():
		return Vector2i.ZERO
	var window := get_window()
	var clamped_to := Vector2i.ZERO
	if display_mode != DEFAULT_MODE:
		if window.mode != display_mode and window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
			window.mode = Window.MODE_WINDOWED
		window.mode = display_mode
		_last_rendered_size = Vector2i.ZERO
	else:
		var leaving_fullscreen := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
		window.mode = Window.MODE_WINDOWED
		var area := _usable_screen()
		var target := window_size
		if target.x > area.size.x or target.y > area.size.y:
			var unit := maxi(1, mini(area.size.x / 16, area.size.y / 9))
			target = Vector2i(16, 9) * unit
			clamped_to = target
		_last_rendered_size = target
		_place_window(window, target, area)
		if leaving_fullscreen:
			_finish_windowed_transition.call_deferred(target)
	if dialog != null and dialog.visible:
		_refresh_resolutions()
	return clamped_to

func _place_window(window: Window, target: Vector2i, area: Rect2i) -> void:
	window.size = target
	var deco_offset := window.position - window.get_position_with_decorations()
	window.position = area.position + (area.size - target) / 2 + deco_offset

func _finish_windowed_transition(target: Vector2i) -> void:
	if display_mode != DEFAULT_MODE or DisplayServer.get_name() == "headless" or _is_embedded_window():
		return
	var window := get_window()
	if window.mode == Window.MODE_WINDOWED:
		_place_window(window, target, _usable_screen())

func _choice(box: VBoxContainer, caption: String, items: Array) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", UI.PAPER)
	row.add_child(label)
	var choice := OptionButton.new()
	choice.custom_minimum_size = Vector2(260, 36)
	UI.button(choice)
	UI.popup_menu(choice.get_popup())
	for item in items:
		choice.add_item(item)
	row.add_child(choice)
	return choice

func _switch(box: Container, caption: String) -> CheckButton:
	var button := CheckButton.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["font_color", "font_pressed_color"]:
		button.add_theme_color_override(state, UI.PAPER)
	for state in ["font_hover_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, UI.GOLD)
	box.add_child(button)
	return button

func _video_controls(box: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "AFFICHAGE"
	title.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(title)
	mode_choice = _choice(box, "Mode d’affichage", ["Fenêtré", "Plein écran exclusif", "Plein écran sans bordure"])
	mode_choice.disabled = _is_embedded_window()
	mode_choice.item_selected.connect(func(index: int):
		_pending_mode = DISPLAY_MODES[index]
		_refresh_resolutions()
		_on_pending_changed())
	resolution = _choice(box, "Taille de la fenêtre", [])
	resolution.item_selected.connect(func(index: int):
		_pending_window_size = resolution.get_item_metadata(index)
		_on_pending_changed())
	quality_choice = _choice(box, "Qualité des effets", ["Faible", "Moyenne", "Élevée"])
	quality_choice.tooltip_text = "Ajuste la densité des particules de météo, de décor et de combat."
	quality_choice.item_selected.connect(func(index: int):
		_pending_quality = index
		_on_pending_changed())
	fps_choice = _choice(box, "Limite de FPS", ["30 FPS", "60 FPS", "120 FPS", "Illimité"])
	fps_choice.item_selected.connect(func(index: int):
		_pending_fps = FPS_LIMITS[index]
		_on_pending_changed())
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 20)
	box.add_child(toggles)
	vsync_toggle = _switch(toggles, "Synchronisation verticale")
	vsync_toggle.tooltip_text = "Synchronise les images avec l’écran. Sa fréquence peut limiter les FPS."
	vsync_toggle.disabled = _is_embedded_window()
	vsync_toggle.toggled.connect(func(enabled: bool):
		_pending_vsync = enabled
		_on_pending_changed())
	shake_toggle = _switch(toggles, "Secousses de caméra")
	shake_toggle.toggled.connect(func(enabled: bool):
		_pending_shake = enabled
		_on_pending_changed())
	embedded_hint = Label.new()
	embedded_hint.text = "Détachez la fenêtre de Godot pour régler le mode, la taille et la synchronisation verticale."
	embedded_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	embedded_hint.add_theme_font_size_override("font_size", 11)
	embedded_hint.add_theme_color_override("font_color", Color("ffd27f"))
	embedded_hint.visible = false
	box.add_child(embedded_hint)

func _build_dialog() -> void:
	dialog = AcceptDialog.new()
	dialog.title = "Options"
	dialog.borderless = true
	dialog.exclusive = true
	add_child(dialog)
	UI.window(dialog)
	dialog.get_ok_button().hide()
	var ok_bar := dialog.get_ok_button().get_parent()
	if ok_bar is Control:
		(ok_bar as Control).hide()
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 564
	box.add_theme_constant_override("separation", 6)
	dialog.add_child(box)
	_add_languages(UI.heading(box, "OPTIONS", UI.icon(7), 54))
	_video_controls(box)
	var sep := ColorRect.new()
	sep.custom_minimum_size.y = 1
	sep.color = Color("58727366")
	box.add_child(sep)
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
	test.custom_minimum_size.y = 38
	UI.button(test, preload("res://assets/ui/play.svg"), 20)
	box.add_child(test)
	test.pressed.connect(func(): preview.play())
	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 18
	status_label.add_theme_font_size_override("font_size", 12)
	box.add_child(status_label)
	var footer_sep := ColorRect.new()
	footer_sep.custom_minimum_size.y = 1
	footer_sep.color = Color("c9985366")
	box.add_child(footer_sep)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	defaults_button = Button.new()
	defaults_button.name = "DefaultsButton"
	defaults_button.text = "Par défaut"
	defaults_button.tooltip_text = "Rétablir tous les réglages par défaut"
	defaults_button.custom_minimum_size = Vector2(126, 40)
	UI.button(defaults_button)
	defaults_button.pressed.connect(load_defaults_pending)
	actions.add_child(defaults_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	apply_button = Button.new()
	apply_button.name = "ApplyButton"
	apply_button.text = "Appliquer"
	apply_button.custom_minimum_size = Vector2(128, 40)
	UI.button(apply_button, null, 20, false)
	apply_button.pressed.connect(apply_pending)
	actions.add_child(apply_button)
	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.text = "Retour"
	back_button.custom_minimum_size = Vector2(116, 40)
	UI.button(back_button)
	back_button.pressed.connect(func(): dialog.hide())
	actions.add_child(back_button)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			preview.stop()
			cancel_pending())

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
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 274
	percent.custom_minimum_size.x = 58
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(slider)
	row.move_child(slider, 1)
	sliders[bus] = slider
	percent_labels[bus] = percent
	slider.value_changed.connect(func(value: float):
		if _syncing_ui:
			return
		var v := int(round(value))
		_pending_volumes[bus] = v
		_apply_bus(bus, v)
		percent.text = "%d %%" % v
		_on_pending_changed())

