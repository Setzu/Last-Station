class_name SpeedSelector
extends PanelContainer
## Sélecteur de vitesse de simulation inspiré d'un tableau de commande ferroviaire.
## Remplace le menu déroulant générique par un cadran mécanique cuivré animé
## et une rangée horizontale de boutons directs (×1, ×2, ×4).

signal speed_selected(speed: int)

const UI = preload("res://ui/rail_ui.gd")
const DIAL_TEX = preload("res://assets/ui/speed_gauge_dial.png")
const SPEEDS := [1, 2, 4]
const NEEDLE_ANGLES_DEG := [-105.0, 0.0, 105.0] # 0° = vers le haut (cadran ×1 / ×2 / ×4)

var _buttons: Array[Button] = []
var _gauge: _SpeedGauge
var _current_index := 0
var _last_usec := 0
var _title_lbl: Label


class _SpeedGauge:
	extends Control
	var dial: Texture2D
	var angle_deg := -105.0
	var target_deg := -105.0
	var velocity := 0.0
	var glow_strength := 0.0
	var target_glow := 0.0

	func _init(p_dial: Texture2D) -> void:
		dial = p_dial
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(44, 44)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_target_index(idx: int, instant := false) -> void:
		var clamped := clampi(idx, 0, NEEDLE_ANGLES_DEG.size() - 1)
		target_deg = NEEDLE_ANGLES_DEG[clamped]
		target_glow = [0.15, 0.45, 0.90][clamped]
		if instant:
			angle_deg = target_deg
			velocity = 0.0
			glow_strength = target_glow
			queue_redraw()

	func step_real(dt: float) -> void:
		# Ressort amorti doux, indépendant de Engine.time_scale.
		var diff := target_deg - angle_deg
		var needs := absf(diff) > 0.08 or absf(velocity) > 0.08 or absf(target_glow - glow_strength) > 0.01
		if not needs:
			angle_deg = target_deg
			velocity = 0.0
			glow_strength = target_glow
			return
		var stiffness := 180.0
		var damping := 18.0
		velocity += (diff * stiffness - velocity * damping) * dt
		angle_deg += velocity * dt
		glow_strength = lerpf(glow_strength, target_glow, clampf(dt * 10.0, 0.0, 1.0))
		queue_redraw()

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var center := size * 0.5
		var r := side * 0.5
		if dial != null:
			var rect := Rect2(center - Vector2(r, r), Vector2(side, side))
			draw_texture_rect(dial, rect, false)

		# Halo chaud discret au centre selon la vitesse sélectionnée.
		if glow_strength > 0.02:
			var glow_col := Color(1.0, 0.62, 0.22, 0.22 * glow_strength)
			draw_circle(center, r * 0.56, glow_col)

		# Aiguille dorée / orangée.
		var rad := deg_to_rad(angle_deg - 90.0)
		var dir := Vector2(cos(rad), sin(rad))
		var perp := Vector2(-dir.y, dir.x)
		var tip := center + dir * (r * 0.72)
		var tail := center - dir * (r * 0.22)
		var shadow_off := Vector2(1.0, 1.5)
		draw_line(tail + shadow_off, tip + shadow_off, Color(0, 0, 0, 0.5), 2.8, true)
		var tri := PackedVector2Array([
			center + perp * 2.4,
			tip,
			center - perp * 2.4,
			tail,
		])
		var needle_col := Color("ffbd57").lerp(Color("ff7034"), clampf(glow_strength * 0.85, 0.0, 1.0))
		draw_colored_polygon(tri, needle_col)
		draw_line(center, tip, Color("ffe9ad"), 1.0, true)

		# Pivot central en laiton.
		draw_circle(center, 4.2, Color("5c3b16"))
		draw_circle(center, 3.0, Color("f0be67"))
		draw_circle(center - Vector2(0.8, 0.8), 1.1, Color("fff0c2"))


class _SpeedButton:
	extends Button
	var chevron_count := 1
	var is_active_speed := false
	var flash_t := 0.0

	func _init(p_chevrons: int, speed_val: int) -> void:
		chevron_count = p_chevrons
		text = ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(68, 30)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_NONE
		set_meta("speed_value", speed_val)
		tooltip_text = "Vitesse de simulation ×%d" % speed_val

	func set_active(active: bool, animate := false) -> void:
		is_active_speed = active
		if animate and active:
			flash_t = 1.0
		_apply_style()
		queue_redraw()

	func step_real(dt: float) -> void:
		if flash_t > 0.0:
			flash_t = maxf(0.0, flash_t - dt * 4.5)
			queue_redraw()

	func _apply_style() -> void:
		for st in ["normal", "hover", "pressed", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(3)
			if is_active_speed:
				sb.bg_color = Color("ffbd57") if st != "hover" else Color("ffd17a")
				sb.border_color = Color("ffe6a8")
				sb.set_border_width_all(1)
				sb.border_width_top = 2
				sb.border_width_bottom = 1
				sb.shadow_color = Color(1.0, 0.72, 0.25, 0.30)
				sb.shadow_size = 4
			else:
				sb.bg_color = Color("162d32") if st == "normal" else (Color("22444b") if st == "hover" else Color("0f2226"))
				sb.border_color = Color("c99853") if st == "hover" else Color("4a6366")
				sb.set_border_width_all(1)
				sb.border_width_top = 2
			add_theme_stylebox_override(st, sb)

	func _draw() -> void:
		var press_off := Vector2(0.0, 1.0) if is_active_speed else Vector2.ZERO
		if flash_t > 0.0:
			var glow := StyleBoxFlat.new()
			glow.bg_color = Color(1.0, 0.94, 0.75, 0.45 * flash_t)
			glow.set_corner_radius_all(3)
			draw_style_box(glow, Rect2(Vector2.ZERO, size))

		var ink := Color("10252a") if is_active_speed else Color("f0e2c6")
		var chev_col := Color("3b2a10") if is_active_speed else Color("c99050")
		var speed_val := int(get_meta("speed_value", 1))
		var label := "×%d" % speed_val
		var font := get_theme_default_font()
		var font_size := 13
		var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)

		var chev_w := 5.0
		var chev_gap := 3.0
		var chev_total := float(chevron_count) * chev_w + float(maxi(0, chevron_count - 1)) * chev_gap
		var group_gap := 5.0
		var total_w := text_size.x + group_gap + chev_total
		var start_x := (size.x - total_w) * 0.5
		var cy := size.y * 0.5 + press_off.y

		# Dessin du multiplicateur
		var text_pos := Vector2(start_x, cy + text_size.y * 0.34)
		draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)

		# Dessin vectoriel des chevrons d'accélération
		var cx := start_x + text_size.x + group_gap
		for i in range(chevron_count):
			var ox := cx + float(i) * (chev_w + chev_gap)
			var pts := PackedVector2Array([
				Vector2(ox, cy - 4.0),
				Vector2(ox + chev_w - 1.0, cy),
				Vector2(ox, cy + 4.0),
			])
			draw_polyline(pts, chev_col, 1.8 if is_active_speed else 1.5, true)


func _init() -> void:
	name = "SpeedSelector"
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Accélère la simulation du trajet, y compris les combats."

	var housing := StyleBoxFlat.new()
	housing.bg_color = Color("0a1a1f")
	housing.border_color = Color("c28d50")
	housing.set_border_width_all(1)
	housing.border_width_top = 2
	housing.set_corner_radius_all(5)
	housing.content_margin_left = 8
	housing.content_margin_right = 8
	housing.content_margin_top = 3
	housing.content_margin_bottom = 4
	housing.shadow_color = Color(0, 0, 0, 0.45)
	housing.shadow_size = 6
	housing.shadow_offset = Vector2(0, 1)
	add_theme_stylebox_override("panel", housing)

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	add_child(row)

	_gauge = _SpeedGauge.new(DIAL_TEX)
	row.add_child(_gauge)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 2)
	row.add_child(right)

	_title_lbl = Label.new()
	_title_lbl.text = "VITESSE"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 9)
	_title_lbl.add_theme_color_override("font_color", Color("d8b272"))
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_title_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn_row.add_theme_constant_override("separation", 5)
	right.add_child(btn_row)

	for i in range(SPEEDS.size()):
		var spd: int = SPEEDS[i]
		var btn := _SpeedButton.new(i + 1, spd)
		btn_row.add_child(btn)
		_buttons.append(btn)
		var idx := i
		btn.pressed.connect(func(): _on_button_pressed(idx))

	select(0, true)


func _draw() -> void:
	# 4 rivets cuivrés discrets dans les angles du boîtier.
	var col := Color("c99853")
	var inset := 4.5
	for p in [
		Vector2(inset, inset),
		Vector2(size.x - inset, inset),
		Vector2(inset, size.y - inset),
		Vector2(size.x - inset, size.y - inset),
	]:
		draw_circle(p, 1.5, col)


func _process(_delta: float) -> void:
	if _last_usec == 0:
		_last_usec = Time.get_ticks_usec()
		return
	var now := Time.get_ticks_usec()
	var real_dt := clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now

	# Synchronisation automatique si Engine.time_scale est modifié ailleurs.
	var actual_idx := _index_for_scale(Engine.time_scale)
	if actual_idx != _current_index:
		select(actual_idx, false)

	_gauge.step_real(real_dt)
	for btn in _buttons:
		(btn as _SpeedButton).step_real(real_dt)


func _index_for_scale(scale: float) -> int:
	var best := 0
	var best_diff := INF
	for i in range(SPEEDS.size()):
		var d := absf(float(SPEEDS[i]) - scale)
		if d < best_diff:
			best_diff = d
			best = i
	return best


func _on_button_pressed(idx: int) -> void:
	if idx == _current_index:
		return
	var spd: int = SPEEDS[idx]
	select(idx, false, true)
	speed_selected.emit(spd)


func select(idx: int, instant := false, animate := true) -> void:
	var clamped := clampi(idx, 0, SPEEDS.size() - 1)
	_current_index = clamped
	for i in range(_buttons.size()):
		(_buttons[i] as _SpeedButton).set_active(i == clamped, animate and not instant)
	_gauge.set_target_index(clamped, instant)


func get_selected_index() -> int:
	return _current_index


func get_selected_speed() -> int:
	return SPEEDS[_current_index]


func set_compact_mode(compact: bool) -> void:
	_gauge.visible = not compact
	_title_lbl.visible = not compact
