class_name WagonView
extends Area2D
## Représentation graphique cliquable d'un wagon du train.
## Émet `clicked` ; main.gd décide d'ouvrir le panneau de gestion
## (en station uniquement) et gère l'amélioration, la résistance
## et la réparation.
## La petite barre de vie au-dessus du wagon n'est visible que
## lorsqu'il est endommagé.

signal clicked(wagon: Wagon)

## Couleurs d'identification par type de wagon.
const COLOR_PRODUCTION := Color(0.75, 0.45, 0.2)
const COLOR_STORAGE := Color(0.3, 0.5, 0.75)
## Couleur d'un wagon détruit (inactif jusqu'à sa réparation en station).
const COLOR_DESTROYED := Color(0.32, 0.32, 0.36)

## Largeur de la barre de vie (px), égale à la largeur du wagon.
const BAR_WIDTH := 110.0

## Couleurs de la barre selon le pourcentage de vie restant.
const BAR_COLOR_HEALTHY := Color(0.3, 0.85, 0.3)
const BAR_COLOR_WOUNDED := Color(0.95, 0.65, 0.2)
const BAR_COLOR_CRITICAL := Color(0.9, 0.25, 0.2)

var wagon: Wagon
var art
var tooltip_area: Control

@onready var body: ColorRect = $Body
@onready var hover: ColorRect = $Hover
@onready var label: Label = $Label
@onready var health_bar: Node2D = $HealthBar
@onready var bar_fill: ColorRect = $HealthBar/BarFill


func _ready() -> void:
	art = preload("res://train_art.gd").new()
	add_child(art)
	move_child(art, 2)
	body.hide()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_outline_color", Color("17232b"))
	label.add_theme_constant_override("outline_size", 4)
	label.position.y = -4
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	tooltip_area = Control.new()
	tooltip_area.size = Vector2(110, 76)
	tooltip_area.mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(tooltip_area)
	tooltip_area.gui_input.connect(_tooltip_input)
	refresh()


## Met à jour la couleur, le libellé et la barre de vie d'après
## le wagon (à appeler aussi après amélioration, résistance, réparation
## ou destruction par les drones).
func refresh() -> void:
	if wagon != null:
		if wagon.is_destroyed():
			body.color = COLOR_DESTROYED
			label.text = "Détruit\nà réparer"
		elif wagon.type == Wagon.TYPE_PRODUCTION:
			body.color = COLOR_PRODUCTION
			label.text = "Production\nNiv. %d" % wagon.level
		elif wagon.type == Wagon.TYPE_STORAGE:
			body.color = COLOR_STORAGE
			label.text = "Stockage\nNiv. %d" % wagon.level
		else:
			body.color = Color.GRAY
			label.text = wagon.type.capitalize() + "\nNiv. %d" % wagon.level
	if art != null and wagon != null:
		art.kind = wagon.type
		art.damaged = wagon.is_destroyed()
		art.armor_level = wagon.armor_level
		art.health_ratio = float(wagon.hp) / maxf(1.0, wagon.max_hp)
		art.queue_redraw()
	if tooltip_area != null and wagon != null:
		tooltip_area.tooltip_text = wagon.type_label() + " — Niv. %d\n" % wagon.level + Wagon.role_description(wagon.type) + "\n" + wagon.stats_text()
	_refresh_health_bar()


## La barre de vie est masquée tant que le wagon n'est pas endommagé ;
## sinon sa longueur et sa couleur reflètent les PV restants.
func _refresh_health_bar() -> void:
	if wagon == null or wagon.hp >= wagon.max_hp:
		health_bar.visible = false
		return
	health_bar.visible = true
	var ratio := float(wagon.hp) / float(maxi(wagon.max_hp, 1))
	# La largeur du remplissage est pilotée uniquement par le code :
	# aucun minimum ne doit la retenir (elle resterait « pleine »).
	bar_fill.custom_minimum_size = Vector2(0, 0)
	bar_fill.set_deferred("size", Vector2(BAR_WIDTH * ratio, 8.0))
	bar_fill.color = _bar_color(ratio)


## Vert au-delà de 50 % de vie, orange au-delà de 25 %, sinon rouge.
func _bar_color(ratio: float) -> Color:
	if ratio > 0.5:
		return BAR_COLOR_HEALTHY
	if ratio > 0.25:
		return BAR_COLOR_WOUNDED
	return BAR_COLOR_CRITICAL


func _input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(wagon)


func _on_mouse_entered() -> void:
	hover.visible = true
	# Curseur « main » : le wagon est interactif.
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _on_mouse_exited() -> void:
	hover.visible = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func _tooltip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tooltip_area.accept_event()
		clicked.emit(wagon)
