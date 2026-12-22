class_name UpgradePips
extends Control
## Rangée compacte de cases de progression intégrable dans un bouton d'amélioration.
## Gère les états : remplie (couleur du palier), vide (sombre), prochaine case
## accessible (pulsation lumineuse), MAX (ensemble doré valorisé) et flash d'achat.

var total := 10
var filled := 0
var accent := Color("ffbd57")
var highlight_next := false
var is_max := false
var flash_t := 0.0 # 1.0 -> 0.0 lors d'un achat / MAX / changement de palier
var flash_index := -1
var pulse_all := false
var _time := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(72, 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func configure(p_total: int, p_filled: int, p_accent: Color, p_highlight_next: bool, p_is_max: bool) -> void:
	total = clampi(p_total, 1, 20)
	filled = clampi(p_filled, 0, total)
	accent = p_accent
	highlight_next = p_highlight_next and not p_is_max
	is_max = p_is_max
	queue_redraw()


func trigger_purchase_flash(idx: int, all := false) -> void:
	flash_index = idx
	pulse_all = all
	flash_t = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	var real_dt := delta / maxf(0.01, Engine.time_scale)
	var needs_redraw := false
	if highlight_next or is_max:
		_time += real_dt
		needs_redraw = true
	if flash_t > 0.0:
		flash_t = maxf(0.0, flash_t - real_dt * 3.0)
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	if total <= 0:
		return
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return
	var gap := 2.0 if total <= 10 else 1.5
	var pip_w := (w - gap * float(total - 1)) / float(total)
	pip_w = maxf(3.0, pip_w)
	var pip_h := clampf(h - 2.0, 5.0, 9.0)
	var y := (h - pip_h) * 0.5
	var total_drawn_w := pip_w * float(total) + gap * float(total - 1)
	var start_x := maxf(0.0, (w - total_drawn_w) * 0.5)

	for i in range(total):
		var x := start_x + float(i) * (pip_w + gap)
		var rect := Rect2(x, y, pip_w, pip_h)
		if is_max or i < filled:
			var col := accent
			if is_max:
				var shimmer := 0.5 + 0.5 * sin(_time * 2.4 - float(i) * 0.35)
				col = accent.lightened(0.10 + 0.14 * shimmer)
			if flash_t > 0.0 and (pulse_all or i == flash_index):
				col = col.lerp(Color.WHITE, flash_t * 0.85)
			draw_rect(rect, col, true)
			draw_rect(rect, col.lightened(0.28), false, 1.0)
		elif highlight_next and i == filled:
			var pulse := 0.45 + 0.55 * (0.5 + 0.5 * sin(_time * 5.0))
			var fill_col := Color(accent.r, accent.g, accent.b, 0.22 + 0.35 * pulse)
			draw_rect(rect, Color("071519"), true)
			draw_rect(rect, fill_col, true)
			draw_rect(rect, accent.lightened(0.2 * pulse), false, 1.0)
		else:
			draw_rect(rect, Color("08161a"), true)
			draw_rect(rect, Color("3c595e"), false, 1.0)
