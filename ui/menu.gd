extends Control

const B = preload("res://core/balance.gd")
const UI = preload("res://ui/rail_ui.gd")
const Frame = preload("res://ui/journey_panel.gd")
var mode_dialog := AcceptDialog.new()
var leaderboard := LeaderboardDialog.new()
var difficulty_menu := preload("res://ui/difficulty_menu.gd").new()
var survival_menu := SurvivalMenu.new()
var atmosphere := MenuAtmosphere.new()

@onready var new_game_button: Button = $MenuPanel/NewGameButton
@onready var continue_button: Button = $MenuPanel/ContinueButton
@onready var quit_button: Button = $MenuPanel/QuitButton
@onready var overwrite_dialog: ConfirmationDialog = $OverwriteDialog


func _ready() -> void:
	MusicManager.set_region("menu")
	atmosphere.setup($Landscape)
	add_child(atmosphere)
	move_child(atmosphere, $Landscape.get_index() + 1)
	var ver_lbl := Frame.label("v" + B.VERSION.trim_prefix("v"), 13, Color("ffefcb99"))
	ver_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver_lbl.offset_left = -90
	ver_lbl.offset_top = -34
	ver_lbl.offset_right = -20
	ver_lbl.offset_bottom = -12
	ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ver_lbl)
	$MenuPanel.offset_top = -306
	$MenuPanel.offset_bottom = 306
	_setup_modes()
	difficulty_menu.hide()
	add_child(difficulty_menu)
	difficulty_menu.chosen.connect(_start_new_game)
	difficulty_menu.canceled.connect(func():
		difficulty_menu.hide()
		$MenuPanel.show()
		new_game_button.grab_focus())
	survival_menu.hide()
	add_child(survival_menu)
	survival_menu.launched.connect(_start_survival_game)
	survival_menu.canceled.connect(func():
		survival_menu.hide()
		$MenuPanel.show()
		new_game_button.grab_focus())
	var achievements_button := Button.new()
	achievements_button.text = "Carnet du conducteur — Succès"
	achievements_button.custom_minimum_size.y = 48
	$MenuPanel.add_child(achievements_button)
	$MenuPanel.move_child(achievements_button, quit_button.get_index())
	var options := Button.new()
	options.name = "OptionsButton"
	options.text = "Options"
	$MenuPanel.add_child(options)
	$MenuPanel.move_child(options, quit_button.get_index())
	_style_button(options, preload("res://assets/ui/options.svg"))
	options.pressed.connect(func():
		$MenuPanel.hide()
		$Landscape.modulate = Color("80878c")
		AudioSettings.open_options()
		AudioSettings.dialog.visibility_changed.connect(func():
			$Landscape.modulate = Color.WHITE
			$MenuPanel.show()
			options.grab_focus()
		, CONNECT_ONE_SHOT))
	# « Continuer » n'est actif que si une sauvegarde valide existe.
	continue_button.disabled = not SaveGame.has_save()
	_style_button(new_game_button, preload("res://assets/ui/play.svg"), continue_button.disabled)
	_style_button(continue_button, preload("res://assets/ui/resume.svg"), not continue_button.disabled)
	_style_button(achievements_button, preload("res://assets/ui/book.svg"))
	achievements_button.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/achievement_menu.tscn"))
	_style_button(quit_button, preload("res://assets/ui/exit.svg"))
	new_game_button.pressed.connect(_on_new_game_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	overwrite_dialog.confirmed.connect(_choose_difficulty)
	UI.window(overwrite_dialog, true, true)
	overwrite_dialog.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overwrite_dialog.min_size = Vector2i(480, 175)
	_animate_menu_entrance()
	if SaveGame.open_survival_config_requested:
		SaveGame.open_survival_config_requested = false
		SaveGame.mode = B.SURVIVAL
		$MenuPanel.hide()
		survival_menu.open(SaveGame.pending_handicaps)
	elif SaveGame.open_leaderboard_requested:
		SaveGame.open_leaderboard_requested = false
		leaderboard.open()


func _animate_menu_entrance() -> void:
	var delay := 0.0
	for child in $MenuPanel.get_children():
		if not (child is Control):
			continue
		var c := child as Control
		c.modulate.a = 0.0
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_interval(delay)
		tw.tween_property(c, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		delay += 0.055


func _style_button(button: Button, icon: Texture2D, primary := false) -> void:
	button.icon = icon
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 54
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	button.add_theme_constant_override("h_separation", 18)
	button.add_theme_font_size_override("font_size", 18)
	var ink := Color("102226")
	var cream := Color("ffefcb")
	var amber := Color("ffad38")
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.content_margin_left = 22
		box.border_width_left = 4
		box.border_color = amber
		box.bg_color = amber if primary else Color("123034f5")
		var foreground := ink if primary else cream
		match state:
			"hover", "pressed":
				box.bg_color = cream if state == "hover" else Color("ef8832")
				foreground = ink
			"disabled":
				box.bg_color = Color("101e21dd")
				box.border_color = Color("526365")
				foreground = Color("92a09f")
		button.add_theme_stylebox_override(state, box)
		var suffix := "" if state == "normal" else "_" + str(state)
		button.add_theme_color_override("font" + suffix + "_color", foreground)
		button.add_theme_color_override("icon_" + str(state) + "_color", foreground)
	button.add_theme_color_override("font_focus_color", ink if primary else cream)
	button.add_theme_color_override("icon_focus_color", ink if primary else cream)


func _on_new_game_pressed() -> void:
	# Demande confirmation avant d'écraser une sauvegarde existante.
	if SaveGame.has_save():
		overwrite_dialog.popup_centered(Vector2i(500, 185))
	else:
		_choose_difficulty()


func _on_continue_pressed() -> void:
	# Demande à la scène du jeu de restaurer la progression sauvegardée.
	if not SaveGame.has_save():
		return
	SaveGame.continue_requested = true
	get_tree().change_scene_to_file("res://game/main.tscn")


func _choose_difficulty() -> void:
	mode_dialog.popup_centered(Vector2i(802, 386))

func _setup_modes() -> void:
	mode_dialog.exclusive = true
	mode_dialog.borderless = true
	add_child(mode_dialog)
	UI.window(mode_dialog)
	mode_dialog.get_ok_button().text = "Retour"
	add_child(leaderboard)
	leaderboard.survival_requested.connect(func():
		SaveGame.mode = B.SURVIVAL
		$MenuPanel.hide()
		survival_menu.open([]))
	var box := VBoxContainer.new()
	mode_dialog.add_child(box)
	box.add_theme_constant_override("separation",16)
	box.add_child(Frame.label("CHOISIS TON VOYAGE",27,UI.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	box.add_child(row)
	for i in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var art := TextureRect.new()
		art.texture = UI.crop(Frame.POSTERS,Rect2(4+591*(2 if i==0 else 1),165,583,310))
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.custom_minimum_size.y = 126
		col.add_child(art)
		var choose := Button.new()
		choose.text = B.CAMPAIGN if i==0 else B.SURVIVAL
		choose.custom_minimum_size.y = 48
		UI.button(choose,UI.icon(1 if i==0 else 6),34,i==0)
		col.add_child(choose)
		col.add_child(Frame.label("Trace ta route jusqu’à la dernière gare.\nAffronte la Citadelle." if i==0 else "Défi sans fin à difficulté fixe.\nHandicaps cumulables et classements.",16,UI.PAPER))
		choose.pressed.connect(func():
			SaveGame.mode = choose.text
			mode_dialog.hide()
			$MenuPanel.hide()
			if SaveGame.mode == B.SURVIVAL:
				survival_menu.open([])
			else:
				difficulty_menu.open())
	var records := Button.new()
	records.text = "Classement de survie"
	_style_button(records,preload("res://assets/ui/book.svg"))
	$MenuPanel.add_child(records)
	$MenuPanel.move_child(records,quit_button.get_index())
	records.pressed.connect(func(): leaderboard.open())

func _start_survival_game(handicap_ids: Array) -> void:
	SaveGame.mode = B.SURVIVAL
	SaveGame.difficulty = SurvivalConfig.REFERENCE_DIFFICULTY
	SaveGame.pending_handicaps.clear()
	for hid in handicap_ids:
		SaveGame.pending_handicaps.append(str(hid))
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	SaveGame.delete_save()
	SaveGame.continue_requested = false
	get_tree().change_scene_to_file("res://game/main.tscn")

func _start_new_game(mode: int) -> void:
	SaveGame.difficulty = mode
	# Lance une partie avec les valeurs initiales :
	# la sauvegarde existante est effacée et la scène du jeu
	# est rechargée à neuf.
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	SaveGame.delete_save()
	SaveGame.continue_requested = false
	get_tree().change_scene_to_file("res://game/main.tscn")


func _on_quit_pressed() -> void:
	# Laisser passer les deux impulsions du clic avant la fermeture.
	$MenuPanel.hide()
	await get_tree().create_timer(0.25).timeout
	get_tree().quit()
