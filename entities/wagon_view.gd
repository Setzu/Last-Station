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
var tooltip_area: WagonHover
var is_selected := false
var armor_hidden := false
var _last_touch_msec := -1000

@onready var body: ColorRect = $Body
@onready var hover: ColorRect = $Hover
@onready var label: Label = $Label
@onready var health_bar: Node2D = $HealthBar
@onready var bar_fill: ColorRect = $HealthBar/BarFill


func _ready() -> void:
	art = preload("res://entities/train_art.gd").new()
	add_child(art)
	move_child(art, 2)
	body.hide()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_outline_color", Color("17232b"))
	label.add_theme_constant_override("outline_size", 4)
	label.position.y = -4
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	tooltip_area = WagonHover.new()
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
		label.visible = wagon.is_destroyed()
		if wagon.is_destroyed():
			body.color = COLOR_DESTROYED
		elif wagon.type == Wagon.TYPE_PRODUCTION:
			body.color = COLOR_PRODUCTION
		elif wagon.type == Wagon.TYPE_STORAGE:
			body.color = COLOR_STORAGE
		else:
			body.color = Color.GRAY
	if art != null and wagon != null:
		art.kind = wagon.type
		art.damaged = wagon.is_destroyed()
		art.armor_level = 1 if armor_hidden else (mini(Wagon.MAX_ARMOR_LEVEL, 1 + roundi(wagon.armor_reduction() * 10.0)) if wagon.type == "defense" else wagon.armor_level)
		art.selected = is_selected
		art.health_ratio = float(wagon.hp) / maxf(1.0, wagon.max_hp)
		art.queue_redraw()
	if tooltip_area != null and wagon != null:
		tooltip_area.configure(wagon)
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


func set_selected(value: bool) -> void:
	is_selected = value
	if art != null:
		art.selected = value
		art.queue_redraw()


func set_targeting_state(active: bool, compatible: bool) -> void:
	if not active:
		modulate = Color.WHITE
	elif compatible:
		modulate = Color.WHITE
	else:
		modulate = Color(0.55, 0.60, 0.62, 0.92)


func _emit_click_dedup(event: InputEvent) -> bool:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_touch_msec = now
		clicked.emit(wagon)
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if now - _last_touch_msec < 220:
			return true
		clicked.emit(wagon)
		return true
	return false


func _is_wagon_click_active() -> bool:
	var game := get_tree().current_scene
	if game == null:
		return true
	if bool(game.get("station_reached")):
		return true
	var pm = game.get("power_manager")
	return pm != null and str(pm.selected_power_id) != ""


func _input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if not _is_wagon_click_active():
		return
	_emit_click_dedup(event)


func _on_mouse_entered() -> void:
	hover.visible = true
	# Curseur « main » : le wagon est interactif.
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _on_mouse_exited() -> void:
	hover.visible = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

class WagonHover extends Control:
	const UI = preload("res://ui/rail_ui.gd")
	const CONTENT_WIDTH := 340
	const ICON_WIDTH := 48
	const HEADER_GAP := 10
	var kind: String

	func configure(item: Wagon) -> void:
		kind = item.type
		tooltip_text = "%s — Niv. %d\n%s\n%s" % [
			item.type_label(), item.level, Wagon.role_description(kind), item.stats_text(true)]

	func _make_custom_tooltip(for_text: String) -> Object:
		var parts := for_text.split("\n", true, 2)
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = CONTENT_WIDTH
		box.add_theme_constant_override("separation", 7)
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", HEADER_GAP)
		box.add_child(header)
		var icon := TextureRect.new()
		icon.texture = UI.wagon(kind)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(ICON_WIDTH, 32)
		header.add_child(icon)
		header.add_child(_line(parts[0], UI.GOLD, 16, CONTENT_WIDTH - ICON_WIDTH - HEADER_GAP))
		box.add_child(_line(parts[1], Color("bfd5d6"), 13))
		var rule := ColorRect.new()
		rule.color = Color("48646a")
		rule.custom_minimum_size.y = 1
		box.add_child(rule)
		for stat in parts[2].split("\n", false):
			var tint := Color("ff997f") if stat.begins_with("DÉTRUIT") else UI.PAPER
			box.add_child(_line(stat, tint, 14))
		return box

	func _line(value: String, tint: Color, font_size: int, width: int = CONTENT_WIDTH) -> Label:
		var line := Label.new()
		# Godot mesure la fenêtre avant que les conteneurs répartissent la largeur.
		line.size.x = width
		line.text = value
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_color_override("font_color", tint)
		line.add_theme_font_size_override("font_size", font_size)
		return line


func _tooltip_input(event: InputEvent) -> void:
	if not _is_wagon_click_active():
		return
	if _emit_click_dedup(event):
		tooltip_area.accept_event()
