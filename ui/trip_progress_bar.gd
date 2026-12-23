class_name TripProgressBar
extends Control
## Barre de progression ferroviaire affichée dans le HUD supérieur pendant les trajets,
## avec signal de départ, voie en laiton illustrée, pancarte de gare et locomotive de profil.

const UI := preload("res://ui/rail_ui.gd")
const MIST := preload("res://assets/environment/soft_mist.tres")
const TRACK_TEX := preload("res://assets/ui/trip_gauge_track.png")
const START_TEX := preload("res://assets/ui/trip_gauge_start.png")
const SIGN_TEX := preload("res://assets/ui/trip_gauge_sign.png")
const BOSS_TEX := preload("res://assets/ui/trip_gauge_boss.png")

const TRACK_Y := 28.0
const TRACK_H := 22.0
const PAD_LEFT := 24.0
const PAD_RIGHT := 44.0
const LOCO_SIZE := Vector2(44.0, 24.5)

# Découpe 3-tranches exacte de trip_gauge_track.png (556x64) :
# embouts rivetés à gauche/droite (42 px chacun) + motif répétable de traverses (26 x 17 px = 442 px).
const TRACK_SRC_CAP := 42.0
const TRACK_SRC_TILE_X := 56.0
const TRACK_SRC_TILE_W := 442.0

var _loco_tex: Texture2D
var progress := 0.0
var breakdown := false
var has_boss := false
var boss_ratio := 0.35
var boss_active := false
var boss_defeated := false
var _clock := 0.0
var _last_usec := 0


func _init() -> void:
	name = "TripProgressBar"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_loco_tex = UI.wagon("locomotive")


func set_state(p_progress: float, p_breakdown: bool, p_has_boss: bool, p_boss_ratio: float, p_boss_active: bool, p_boss_defeated: bool) -> void:
	progress = clampf(p_progress, 0.0, 1.0)
	breakdown = p_breakdown
	has_boss = p_has_boss
	boss_ratio = clampf(p_boss_ratio, 0.1, 0.96)
	boss_active = p_boss_active
	boss_defeated = p_boss_defeated
	queue_redraw()


func _process(_delta: float) -> void:
	if not visible:
		return
	var now := Time.get_ticks_usec()
	var real_dt := 0.016
	if _last_usec > 0:
		real_dt = clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now
	var speed_mult := 0.55 if breakdown else (1.0 + clampf(Engine.time_scale - 1.0, 0.0, 3.0) * 0.25)
	_clock += real_dt * speed_mult
	queue_redraw()


func _draw() -> void:
	var track_left := PAD_LEFT
	var track_right := maxf(track_left + 64.0, size.x - PAD_RIGHT)
	var track_w := track_right - track_left
	var tex_h := float(TRACK_TEX.get_height())
	var scale_y := TRACK_H / tex_h
	var cap_w := TRACK_SRC_CAP * scale_y
	var rail_left := track_left + cap_w - 1.0
	var rail_right := track_right - cap_w + 1.0
	var rail_w := maxf(24.0, rail_right - rail_left)

	# 1. Voie ferroviaire encastrée en laiton riveté (3 tranches + traverses sans déformation)
	_draw_track_frame(track_left, track_right, cap_w, scale_y)

	# 2. Portion parcourue dans le rail intérieur (lueur dorée ou pulsation orange en panne)
	_draw_progress_fill(rail_left, rail_w)

	# 3. Point de départ illustré : sémaphore ferroviaire en laiton à gauche
	_draw_departure_signal(track_left)

	# 4. Pancarte de gare illustrée avec lanterne à droite
	_draw_destination_sign(track_right)

	# 5. Médaillon de rencontre de boss sur la voie (calé exactement sur la course de la locomotive)
	if has_boss:
		_draw_boss_marker(lerpf(rail_left + 12.0, rail_right - 10.0, boss_ratio))

	# 6. Petite locomotive de profil roulant sur la barre
	var loco_x := lerpf(rail_left + 12.0, rail_right - 10.0, progress)
	_draw_mini_locomotive(loco_x)


func _draw_track_frame(track_left: float, track_right: float, cap_w: float, scale_y: float) -> void:
	var tex_w := float(TRACK_TEX.get_width())
	var tex_h := float(TRACK_TEX.get_height())
	var tint := Color(1.06, 0.84, 0.72) if breakdown else Color(1.04, 1.02, 1.0)

	# Ombre douce sous le cadre en laiton
	draw_rect(
		Rect2(track_left + 4.0, TRACK_Y + TRACK_H - 2.0, (track_right - track_left) - 8.0, 3.0),
		Color(0.01, 0.04, 0.05, 0.55)
	)

	# Embout gauche
	draw_texture_rect_region(
		TRACK_TEX,
		Rect2(track_left, TRACK_Y, cap_w, TRACK_H),
		Rect2(0.0, 0.0, TRACK_SRC_CAP, tex_h),
		tint
	)

	# Section centrale répétée sans étirement des traverses
	var mid_left := track_left + cap_w
	var mid_right := track_right - cap_w
	var tile_dst_w := TRACK_SRC_TILE_W * scale_y
	var cursor := mid_left
	while cursor < mid_right - 0.5:
		var seg_w := minf(tile_dst_w, mid_right - cursor)
		var seg_src_w := seg_w / scale_y
		draw_texture_rect_region(
			TRACK_TEX,
			Rect2(cursor, TRACK_Y, seg_w, TRACK_H),
			Rect2(TRACK_SRC_TILE_X, 0.0, seg_src_w, tex_h),
			tint
		)
		cursor += seg_w

	# Embout droit
	draw_texture_rect_region(
		TRACK_TEX,
		Rect2(track_right - cap_w, TRACK_Y, cap_w, TRACK_H),
		Rect2(tex_w - TRACK_SRC_CAP, 0.0, TRACK_SRC_CAP, tex_h),
		tint
	)


func _draw_progress_fill(rail_left: float, rail_w: float) -> void:
	var fill_w := maxf(0.0, rail_w * progress)
	if fill_w <= 1.5:
		return
	var inner_y := TRACK_Y + TRACK_H * 0.25
	var inner_h := TRACK_H * 0.50
	var fill_rect := Rect2(rail_left, inner_y, fill_w, inner_h)
	var pulse := 0.5 + 0.5 * sin(_clock * 6.5)

	# Voile lumineux laissant deviner les traverses en bois en dessous
	var fill_col := Color(0.88, 0.34, 0.14, 0.68).lerp(Color(1.0, 0.60, 0.22, 0.78), pulse) if breakdown else Color(0.88, 0.58, 0.16, 0.66)
	draw_rect(fill_rect, fill_col)

	# Reflets brillants le long des deux rails d'acier parcourus
	var hi_col := Color(1.0, 0.78, 0.52, 0.90) if breakdown else Color(1.0, 0.90, 0.56, 0.92)
	var rail_top_y := TRACK_Y + TRACK_H * 0.375
	var rail_bot_y := TRACK_Y + TRACK_H * 0.625
	draw_line(Vector2(rail_left + 1.0, rail_top_y), Vector2(rail_left + fill_w, rail_top_y), hi_col, 1.5, true)
	draw_line(Vector2(rail_left + 1.0, rail_bot_y), Vector2(rail_left + fill_w, rail_bot_y), Color(hi_col.r, hi_col.g, hi_col.b, 0.65), 1.2, true)

	# Pointe lumineuse à l'avant de la progression
	var tip_pos := Vector2(rail_left + fill_w, TRACK_Y + TRACK_H * 0.5)
	var tip_col := Color(1.0, 0.60, 0.24, 0.55) if breakdown else Color(1.0, 0.84, 0.38, 0.50)
	draw_texture_rect(MIST, Rect2(tip_pos - Vector2(10.0, 9.0), Vector2(20.0, 18.0)), false, tip_col)


func _draw_departure_signal(track_left: float) -> void:
	var sig_h := 40.0
	var sig_w := sig_h * (float(START_TEX.get_width()) / float(START_TEX.get_height()))
	var sig_rect := Rect2(track_left - sig_w * 0.86, TRACK_Y + TRACK_H - sig_h, sig_w, sig_h)

	# Lueur douce derrière le fanal vert-or du sémaphore de départ
	var lamp_center := sig_rect.position + Vector2(sig_w * 0.44, sig_h * 0.27)
	var glow_a := 0.34 + 0.08 * sin(_clock * 3.2)
	draw_texture_rect(MIST, Rect2(lamp_center - Vector2(12.0, 12.0), Vector2(24.0, 24.0)), false, Color(0.42, 0.95, 0.58, glow_a))

	draw_texture_rect(START_TEX, sig_rect, false, Color(1.06, 1.05, 1.02))


func _draw_destination_sign(track_right: float) -> void:
	var near := progress >= 0.85
	var sign_h := 43.0
	var sign_w := sign_h * (float(SIGN_TEX.get_width()) / float(SIGN_TEX.get_height()))
	var sign_rect := Rect2(track_right + 1.0, TRACK_Y + TRACK_H - sign_h + 1.0, sign_w, sign_h)

	# Halo chaleureux autour de la lanterne au sommet de la pancarte (s'intensifie à l'approche)
	var lantern_pos := sign_rect.position + Vector2(sign_w * 0.5, sign_h * 0.16)
	var pulse := 0.5 + 0.5 * sin(_clock * (5.2 if near else 2.6))
	var glow_r := 20.0 if near else 13.0
	var glow_a := (0.48 + 0.18 * pulse) if near else (0.24 + 0.06 * pulse)
	draw_texture_rect(
		MIST,
		Rect2(lantern_pos - Vector2(glow_r, glow_r), Vector2(glow_r * 2.0, glow_r * 2.0)),
		false,
		Color(1.0, 0.76, 0.28, glow_a)
	)

	var tint := Color(1.14, 1.10, 1.02) if near else Color(1.03, 1.02, 1.0)
	draw_texture_rect(SIGN_TEX, sign_rect, false, tint)


func _draw_boss_marker(bx: float) -> void:
	var by := TRACK_Y + TRACK_H * 0.5
	var pulse := 0.5 + 0.5 * sin(_clock * 7.5)
	var sz := 18.0 if boss_defeated else ((23.5 + pulse * 3.0) if boss_active else 21.5)
	if boss_active and not boss_defeated:
		draw_texture_rect(
			MIST,
			Rect2(Vector2(bx, by) - Vector2(18.0, 18.0), Vector2(36.0, 36.0)),
			false,
			Color(1.0, 0.28, 0.18, 0.42 + 0.24 * pulse)
		)
	var tint := Color(0.54, 0.96, 0.72, 0.78) if boss_defeated else (Color(1.18, 1.05, 0.98) if boss_active else Color(1.04, 1.0, 0.98))
	draw_texture_rect(BOSS_TEX, Rect2(bx - sz * 0.5, by - sz * 0.5, sz, sz), false, tint)


func _draw_mini_locomotive(track_x: float) -> void:
	var chug := 0.0 if breakdown else sin(_clock * 11.0) * 0.65
	var loco_rect := Rect2(
		track_x - LOCO_SIZE.x * 0.56,
		TRACK_Y - LOCO_SIZE.y + 7.5 + chug,
		LOCO_SIZE.x,
		LOCO_SIZE.y
	)

	# Petits nuages de vapeur (blanc/crème en marche, fumée sombre + étincelles en panne)
	var chimney := Vector2(loco_rect.position.x + LOCO_SIZE.x * 0.72, loco_rect.position.y + 2.5)
	for i in 4:
		var age := fposmod(_clock * (0.95 if not breakdown else 0.7) + float(i) * 0.25, 1.0)
		var drift_x := (-age * 24.0) if not breakdown else (sin(_clock * 3.0 + float(i) * 2.1) * 4.0)
		var drift_y := -age * 6.5
		var p := chimney + Vector2(drift_x, drift_y)
		var radius := 1.9 + age * 3.2
		var a := sin(PI * age) * (0.48 if not breakdown else 0.62)
		var puff_col := Color(0.88, 0.92, 0.94, a) if not breakdown else Color(0.28, 0.26, 0.30, a)
		draw_circle(p, radius, puff_col, true, -1, true)
	if breakdown:
		var spark_a := 0.5 + 0.5 * sin(_clock * 14.0)
		draw_circle(chimney + Vector2(0.0, 2.0), 3.0, Color(1.0, 0.55, 0.18, spark_a * 0.8), true, -1, true)

	# Halo discret pour détacher nettement la locomotive sur le fond bleu pétrole
	var body_center := loco_rect.get_center()
	draw_texture_rect(MIST, Rect2(body_center - Vector2(28.0, 16.0), Vector2(56.0, 32.0)), false, Color(1.0, 0.78, 0.38, 0.16))

	# Lueur du phare avant
	var nose := Vector2(loco_rect.end.x - 1.5, loco_rect.position.y + LOCO_SIZE.y * 0.52)
	var beam_a := 0.30 if breakdown else 0.62
	draw_texture_rect(MIST, Rect2(nose - Vector2(6.0, 8.0), Vector2(22.0, 16.0)), false, Color(1.0, 0.78, 0.32, beam_a))

	# Petite ombre de contact sur la bordure supérieure de la voie
	draw_line(
		Vector2(loco_rect.position.x + 5.0, TRACK_Y + 4.5),
		Vector2(loco_rect.end.x - 5.0, TRACK_Y + 4.5),
		Color(0.02, 0.05, 0.06, 0.72),
		2.0,
		false
	)

	# Sprite de la locomotive de profil
	if _loco_tex != null:
		var tint := Color(1.22, 1.18, 1.10) if not breakdown else Color(1.08, 0.88, 0.78)
		draw_texture_rect(_loco_tex, loco_rect, false, tint)
