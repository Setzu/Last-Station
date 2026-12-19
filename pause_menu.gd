extends CanvasLayer
## Menu pause (touche Échap) : la suspension complète de la partie
## (chronomètre, production, défilement) est gérée par main.gd via
## get_tree().paused ; cette scène (PROCESS_MODE_WHEN_PAUSED) reste
## interactive pendant la pause.
##
## Structure : un CanvasLayer contenant un Control qui occupe toute la
## fenêtre — un fond noir semi-transparent (ColorRect) qui bloque les
## interactions avec les éléments situés derrière le menu — et un
## CenterContainer qui centre le VBoxContainer des boutons, quelle que
## soit la résolution de la fenêtre.

signal resume_requested
signal save_requested
## Émis après confirmation du retour au menu principal.
signal to_menu_requested

## Durée d'affichage du retour visuel après sauvegarde (secondes).
const SAVE_FEEDBACK_TIME := 1.0

@onready var save_button: Button = $FullScreen/Center/Panel/SaveButton
@onready var to_menu_dialog: ConfirmationDialog = $ToMenuDialog
@onready var quit_dialog: ConfirmationDialog = $QuitDialog


func _ready() -> void:
	$FullScreen/Center/Panel/ResumeButton.pressed.connect(func() -> void: resume_requested.emit())
	save_button.pressed.connect(func() -> void: save_requested.emit())
	$FullScreen/Center/Panel/MainButton.pressed.connect(_on_main_pressed)
	$FullScreen/Center/Panel/QuitButton.pressed.connect(_on_quit_pressed)
	to_menu_dialog.confirmed.connect(func() -> void: to_menu_requested.emit())
	quit_dialog.confirmed.connect(_on_quit_confirmed)
	var options := Button.new()
	options.name = "OptionsButton"
	options.text = "Options"
	options.custom_minimum_size.y = 48
	$FullScreen/Center/Panel.add_child(options)
	$FullScreen/Center/Panel.move_child(options, 3)
	preload("res://rail_ui.gd").button(options, preload("res://assets/ui/options.svg"), 22)
	options.pressed.connect(func():
		$FullScreen/Center.hide()
		AudioSettings.open_options()
		AudioSettings.dialog.visibility_changed.connect(func():
			$FullScreen/Center.show()
			options.grab_focus()
		, CONNECT_ONE_SHOT))
## Appelé par main.gd à l'ouverture du menu :
## « Sauvegarder » n'est disponible qu'en station.
func set_save_enabled(enabled: bool) -> void:
	save_button.text = "Sauvegarder"
	save_button.disabled = not enabled


## Affiche un retour visuel bref après une sauvegarde réussie.
func flash_saved() -> void:
	var original_text := save_button.text
	save_button.text = "Sauvegardé ✓"
	get_tree().create_timer(SAVE_FEEDBACK_TIME).timeout.connect(func() -> void:
		save_button.text = original_text
	)


func _on_main_pressed() -> void:
	to_menu_dialog.popup_centered()


func _on_quit_pressed() -> void:
	quit_dialog.popup_centered()


func _on_quit_confirmed() -> void:
	get_tree().quit()

