extends Control

var difficulty_menu := preload("res://difficulty_menu.gd").new()

@onready var new_game_button: Button = $MenuPanel/NewGameButton
@onready var continue_button: Button = $MenuPanel/ContinueButton
@onready var quit_button: Button = $MenuPanel/QuitButton
@onready var overwrite_dialog: ConfirmationDialog = $OverwriteDialog


func _ready() -> void:
	MusicManager.set_region("menu")
	difficulty_menu.hide()
	add_child(difficulty_menu)
	difficulty_menu.chosen.connect(_start_new_game)
	difficulty_menu.canceled.connect(func():
		difficulty_menu.hide()
		$MenuPanel.show()
		new_game_button.grab_focus())
	var achievements_button := Button.new()
	achievements_button.text = "Carnet du conducteur — Succès"
	achievements_button.custom_minimum_size.y = 48
	$MenuPanel.add_child(achievements_button)
	$MenuPanel.move_child(achievements_button, quit_button.get_index())
	achievements_button.pressed.connect(func(): get_tree().change_scene_to_file("res://achievement_menu.tscn"))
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
	_style_button(quit_button, preload("res://assets/ui/exit.svg"))
	new_game_button.pressed.connect(_on_new_game_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	overwrite_dialog.confirmed.connect(_choose_difficulty)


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
		overwrite_dialog.popup_centered()
	else:
		_choose_difficulty()


func _on_continue_pressed() -> void:
	# Demande à la scène du jeu de restaurer la progression sauvegardée.
	if not SaveGame.has_save():
		return
	SaveGame.continue_requested = true
	get_tree().change_scene_to_file("res://main.tscn")


func _choose_difficulty() -> void:
	$MenuPanel.hide()
	difficulty_menu.open()

func _start_new_game(mode: int) -> void:
	SaveGame.difficulty = mode
	# Lance une partie avec les valeurs initiales :
	# la sauvegarde existante est effacée et la scène du jeu
	# est rechargée à neuf.
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	SaveGame.delete_save()
	SaveGame.continue_requested = false
	get_tree().change_scene_to_file("res://main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()




