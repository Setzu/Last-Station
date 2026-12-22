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

const Frame := preload("res://ui/journey_panel.gd")

signal resume_requested
signal save_requested
## Émis après confirmation du retour au menu principal.
signal to_menu_requested

## Durée d'affichage du retour visuel après sauvegarde (secondes).
const SAVE_FEEDBACK_TIME := 1.0

var handicaps_label: Label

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
	$FullScreen/Center/Panel.move_child(options, 2)
	$FullScreen/Dimmer.color = Frame.DIM
	var panel := $FullScreen/Center/Panel
	var frame := Frame.new()
	$FullScreen/Center.add_child(frame)
	frame.setup(panel, Frame.Scene.PAUSE, "PAUSE")
	Frame.action(panel.get_node("ResumeButton"), preload("res://assets/ui/play.svg"), true)
	Frame.action(save_button, preload("res://assets/ui/book.svg"))
	Frame.action(options, preload("res://assets/ui/options.svg"))
	Frame.action(panel.get_node("MainButton"), preload("res://assets/ui/resume.svg"))
	Frame.action(panel.get_node("QuitButton"), preload("res://assets/ui/exit.svg"))
	handicaps_label = Label.new()
	handicaps_label.visible = false
	handicaps_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	handicaps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	handicaps_label.add_theme_font_size_override("font_size", 12)
	handicaps_label.add_theme_color_override("font_color", Color("ffd67a"))
	handicaps_label.add_theme_stylebox_override("normal", Frame.UI.plate(Color("183538"), Color("5a6f70"), 6))
	panel.add_child(handicaps_label)
	panel.move_child(handicaps_label, 1)
	for d in [to_menu_dialog, quit_dialog]:
		Frame.UI.window(d, true, true)
		d.min_size = Vector2i(460, 175)
		d.visibility_changed.connect(func() -> void:
			if not d.visible and is_instance_valid($FullScreen/Center):
				$FullScreen/Center.show())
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


func set_survival_info(is_survival: bool, active_names: Array[String], mult: float) -> void:
	if handicaps_label == null:
		return
	if not is_survival:
		handicaps_label.visible = false
		return
	handicaps_label.visible = true
	if active_names.is_empty():
		handicaps_label.text = "Survie (×%.2f) — Aucun handicap actif" % mult
	else:
		handicaps_label.text = "Survie (×%.2f) — %d handicap(s) :\n%s" % [mult, active_names.size(), ", ".join(active_names)]


## Affiche un retour visuel bref après une sauvegarde réussie.
func flash_saved() -> void:
	var original_text := save_button.text
	save_button.text = "Sauvegardé ✓"
	get_tree().create_timer(SAVE_FEEDBACK_TIME).timeout.connect(func() -> void:
		save_button.text = original_text
	)


func _on_main_pressed() -> void:
	$FullScreen/Center.hide()
	to_menu_dialog.popup_centered(Vector2i(480, 185))


func _on_quit_pressed() -> void:
	$FullScreen/Center.hide()
	quit_dialog.popup_centered(Vector2i(480, 185))


func _on_quit_confirmed() -> void:
	await get_tree().create_timer(0.25, true, false, true).timeout
	get_tree().quit()


