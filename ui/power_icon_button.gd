class_name PowerIconButton
extends Control
## Bouton circulaire compact représentant un pouvoir actif.
## Gère les 5 états visuels (disponible, sélectionné, actif, en recharge, verrouillé),
## l'illustration circulaire masquée par shader, le voile radial de recharge,
## le flash de disponibilité, le survol PC et l'appui prolongé tactile.

signal activated(power_id: String)
signal tooltip_requested(power_id: String, anchor: Control)
signal tooltip_dismissed(power_id: String)

const ICON_SHADER := preload("res://shaders/power_icon.gdshader")
const UI = preload("res://ui/rail_ui.gd")
const LONG_PRESS_DURATION := 0.42

var power: ActivePower
var power_id := ""
var state: int = ActivePower.State.AVAILABLE
var cooldown_ratio := 0.0
var cooldown_seconds := 0.0
var active_ratio := 0.0
var in_station := false
var locked_display := false
var interactive := true

var _icon_rect: TextureRect
var _icon_material: ShaderMaterial
var _overlay: Control
var _countdown_label: Label
var _hovered := false
var _pressing := false
var _press_elapsed := 0.0
var _long_press_triggered := false
var _anim_time := 0.0
var _ready_flash := 0.0
var _press_scale := 1.0


func _init(slot_size := 54.0) -> void:
	custom_minimum_size = Vector2(slot_size, slot_size)
	size = Vector2(slot_size, slot_size)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pivot_offset = Vector2(slot_size * 0.5, slot_size * 0.5)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_icon_material = ShaderMaterial.new()
	_icon_material.shader = ICON_SHADER
	_icon_rect.material = _icon_material
	add_child(_icon_rect)

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_countdown_label = Label.new()
	_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 18)
	_countdown_label.add_theme_color_override("font_color", Color("fff7e6"))
	_countdown_label.add_theme_color_override("font_outline_color", Color("071317"))
	_countdown_label.add_theme_constant_override("outline_size", 5)
	_countdown_label.visible = false
	add_child(_countdown_label)

	resized.connect(_layout_children)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_layout_children()


func _layout_children() -> void:
	var side := minf(size.x, size.y)
	var base := (size - Vector2(side, side)) * 0.5
	var inset := 3.5
	_icon_rect.position = base + Vector2(inset, inset)
	_icon_rect.size = Vector2(maxf(0.0, side - inset * 2.0), maxf(0.0, side - inset * 2.0))
	_overlay.position = Vector2.ZERO
	_overlay.size = size
	_countdown_label.position = Vector2.ZERO
	_countdown_label.size = size
	pivot_offset = size * 0.5


func configure(new_power: ActivePower) -> void:
	power = new_power
	power_id = new_power.id if new_power != null else ""
	if new_power != null:
		_icon_rect.texture = new_power.load_icon()
		visible = true
	else:
		_icon_rect.texture = null
	_apply_shader_state()
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func update_state(
	new_state: int,
	cd_remaining: float,
	cd_total: float,
	act_remaining: float,
	act_total: float,
	station_mode: bool
) -> void:
	state = new_state
	cooldown_seconds = cd_remaining
	cooldown_ratio = clampf(cd_remaining / maxf(0.001, cd_total), 0.0, 1.0) if cd_total > 0.0 else 0.0
	active_ratio = clampf(act_remaining / maxf(0.001, act_total), 0.0, 1.0) if act_total > 0.0 else 0.0
	in_station = station_mode

	var show_cd := state == ActivePower.State.COOLDOWN and cd_remaining > 0.0
	_countdown_label.visible = show_cd
	if show_cd:
		_countdown_label.text = "%d" % ceili(cd_remaining)

	_apply_shader_state()
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func flash_ready() -> void:
	_ready_flash = 1.0
	_press_scale = 1.18
	queue_redraw()


func _apply_shader_state() -> void:
	if _icon_material == null:
		return
	var desat := 0.0
	var bright := 1.0
	if state == ActivePower.State.LOCKED:
		desat = 1.0
		bright = 0.62
	elif state == ActivePower.State.COOLDOWN:
		desat = 0.35
		bright = 0.72
	elif state == ActivePower.State.SELECTED:
		bright = 1.18
	elif state == ActivePower.State.ACTIVE:
		bright = 1.22
	elif in_station and interactive:
		bright = 0.80
	if _hovered and state != ActivePower.State.LOCKED and state != ActivePower.State.COOLDOWN:
		bright = minf(1.32, bright + 0.12)
	_icon_material.set_shader_parameter("desaturate", desat)
	_icon_material.set_shader_parameter("brightness", bright)


func _process(delta: float) -> void:
	var needs_redraw := false
	_anim_time += delta

	if _ready_flash > 0.0:
		_ready_flash = maxf(0.0, _ready_flash - delta * 1.9)
		needs_redraw = true

	if not is_equal_approx(_press_scale, 1.0):
		_press_scale = move_toward(_press_scale, 1.0, delta * 2.2)
		scale = Vector2.ONE * _press_scale

	if state == ActivePower.State.SELECTED or state == ActivePower.State.ACTIVE:
		needs_redraw = true

	if _pressing and not _long_press_triggered:
		_press_elapsed += delta
		if _press_elapsed >= LONG_PRESS_DURATION:
			_long_press_triggered = true
			tooltip_requested.emit(power_id, self)

	if needs_redraw:
		queue_redraw()
		if _overlay != null:
			_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if power == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = true
			_press_elapsed = 0.0
			_long_press_triggered = false
			_press_scale = 0.92
			accept_event()
		else:
			var was_long := _long_press_triggered
			var was_pressing := _pressing
			_pressing = false
			_press_elapsed = 0.0
			_long_press_triggered = false
			_press_scale = 1.0
			if was_long:
				tooltip_dismissed.emit(power_id)
			elif was_pressing and interactive and get_local_rect().has_point(event.position):
				activated.emit(power_id)
			accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pressing = true
			_press_elapsed = 0.0
			_long_press_triggered = false
			_press_scale = 0.92
			accept_event()
		else:
			var was_long_t := _long_press_triggered
			var was_pressing_t := _pressing
			_pressing = false
			_press_elapsed = 0.0
			_long_press_triggered = false
			_press_scale = 1.0
			if was_long_t:
				tooltip_dismissed.emit(power_id)
			elif was_pressing_t and interactive and get_local_rect().has_point(event.position):
				activated.emit(power_id)
			accept_event()


func get_local_rect() -> Rect2:
	return Rect2(Vector2.ZERO, size)


func _on_mouse_entered() -> void:
	_hovered = true
	_apply_shader_state()
	if power != null:
		tooltip_requested.emit(power_id, self)
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	_pressing = false
	_press_elapsed = 0.0
	if _long_press_triggered:
		_long_press_triggered = false
	_apply_shader_state()
	tooltip_dismissed.emit(power_id)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	# Ombre douce et fond circulaire sous l'illustration.
	draw_circle(center + Vector2(0, 1.5), radius + 1.0, Color(0, 0, 0, 0.45))
	draw_circle(center, radius, Color("0f2429"))


func _draw_overlay() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	var accent := power.accent_color if power != null else UI.GOLD

	# Voile sombre radial PAR-DESSUS l'illustration pour l'état en recharge.
	if state == ActivePower.State.COOLDOWN and cooldown_ratio > 0.0:
		var start_angle := -PI * 0.5
		var end_angle := start_angle + TAU * cooldown_ratio
		_draw_radial_sector_on(_overlay, center, radius - 1.5, start_angle, end_angle, Color(0.02, 0.06, 0.08, 0.76))

	# Halo lumineux externe pour les états actif / sélectionné / prêt.
	if state == ActivePower.State.SELECTED:
		var pulse := 0.5 + 0.5 * sin(_anim_time * 7.0)
		_overlay.draw_arc(center, radius + 2.5 + pulse * 2.5, 0.0, TAU, 48, Color(UI.GOLD, 0.35 + pulse * 0.45), 2.5, true)
	elif state == ActivePower.State.ACTIVE:
		var pulse_a := 0.5 + 0.5 * sin(_anim_time * 5.0)
		_overlay.draw_arc(center, radius + 2.0 + pulse_a * 2.0, 0.0, TAU, 48, Color(accent, 0.28 + pulse_a * 0.35), 2.5, true)
	if _ready_flash > 0.0:
		var r_flash := radius + (1.0 - _ready_flash) * 14.0
		_overlay.draw_arc(center, r_flash, 0.0, TAU, 48, Color(UI.GOLD, _ready_flash * 0.85), 3.0 * _ready_flash + 1.0, true)

	# Bordure circulaire principale cohérente avec la DA.
	var border_color := Color("c28d50")
	var border_width := 2.5
	match state:
		ActivePower.State.LOCKED:
			border_color = Color("43565a")
			border_width = 2.0
		ActivePower.State.COOLDOWN:
			border_color = Color("4d6b70")
			border_width = 2.2
		ActivePower.State.SELECTED:
			border_color = Color("ffe074")
			border_width = 3.2
		ActivePower.State.ACTIVE:
			border_color = accent
			border_width = 3.0
		_:
			if in_station and interactive:
				border_color = Color("6e6752")
			elif _hovered:
				border_color = Color("ffe294")
				border_width = 3.0
	_overlay.draw_arc(center, radius, 0.0, TAU, 48, border_color, border_width, true)
	# Fine gravure intérieure laiton.
	_overlay.draw_arc(center, radius - 2.6, 0.0, TAU, 40, Color(0.05, 0.12, 0.14, 0.85), 1.0, true)

	# Arc animé de durée restante pour les pouvoirs actifs.
	if state == ActivePower.State.ACTIVE and active_ratio > 0.0:
		var arc_start := -PI * 0.5
		var arc_end := arc_start + TAU * active_ratio
		_overlay.draw_arc(center, radius + 0.5, arc_start, arc_end, 48, Color(accent, 0.95), 3.6, true)
		var tip := center + Vector2.from_angle(arc_end) * (radius + 0.5)
		_overlay.draw_circle(tip, 3.0, Color(1, 0.98, 0.88, 0.95))

	# Petit cadenas vectoriel dessiné proprement par-dessus pour l'état verrouillé.
	if state == ActivePower.State.LOCKED:
		var lock_pos := Vector2(size.x - 13.0, size.y - 13.0)
		_overlay.draw_circle(lock_pos, 9.5, Color("102226"))
		_overlay.draw_arc(lock_pos, 9.5, 0.0, TAU, 24, Color("7d8d90"), 1.5, true)
		_overlay.draw_arc(lock_pos + Vector2(0, -1.5), 3.2, PI, TAU, 16, Color("e6bd6e"), 1.8, true)
		_overlay.draw_rect(Rect2(lock_pos.x - 4.5, lock_pos.y - 1.0, 9.0, 6.8), Color("e6bd6e"))
		_overlay.draw_circle(lock_pos + Vector2(0, 2.2), 1.1, Color("18292e"))


func _draw_radial_sector_on(canvas: CanvasItem, center: Vector2, radius: float, start_angle: float, end_angle: float, color: Color) -> void:
	var span := end_angle - start_angle
	if span <= 0.01:
		return
	var steps := maxi(6, int(ceilf(span / 0.14)))
	var points := PackedVector2Array([center])
	for i in range(steps + 1):
		var a := start_angle + span * (float(i) / float(steps))
		points.append(center + Vector2.from_angle(a) * radius)
	canvas.draw_colored_polygon(points, color)
