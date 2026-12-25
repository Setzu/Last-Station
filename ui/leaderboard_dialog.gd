class_name LeaderboardDialog
extends AcceptDialog
## Fenêtre unifiée du classement local du mode Survie.
## Regroupe les parties standards et avec handicaps dans un seul tableau,
## met en évidence le multiplicateur de score et déplie le détail des handicaps au clic.

signal survival_requested

const B = preload("res://core/balance.gd")
const UI = preload("res://ui/rail_ui.gd")
const Frame = preload("res://ui/journey_panel.gd")

const DIALOG_SIZE := Vector2i(1020, 620)
const COL_RANK_W := 66
const COL_SCORE_W := 136
const COL_MULT_W := 102
const COL_TRIPS_W := 82
const COL_DATE_W := 108
const COL_CHEV_W := 28

const BG_OUTER := Color("0b1d22")
const BG_HEADER := Color("122a30")
const BG_ROW := Color("11272d")
const BG_ROW_ALT := Color("0e2127")
const BG_ROW_HOVER := Color("1c3d44")
const BG_ROW_OPEN := Color("19363d")
const BG_DETAIL := Color("0a191e")
const EDGE_SOFT := Color("2b464b")
const EDGE_BRASS := Color("c99853")
const TEXT_MUTED := Color("9bb1b0")
const TEXT_DIM := Color("799192")

var _cfg := SurvivalConfig.new()
var _count_pill: Label
var _record_pill: Label
var _ver_pill: Label
var _archive_btn: Button
var _showing_legacy := false
var _header_row: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _rows_ui: Array[Dictionary] = []
var _expanded_index := -1


func _init() -> void:
	exclusive = true
	borderless = true
	_build_ui()


func _build_ui() -> void:
	UI.window(self, false, false)
	var panel := UI.plate(BG_OUTER, EDGE_BRASS, 22)
	panel.border_width_top = 3
	panel.set_corner_radius_all(5)
	panel.shadow_color = Color(0, 0, 0, 0.55)
	panel.shadow_size = 16
	add_theme_stylebox_override("panel", panel)
	add_theme_constant_override("buttons_separation", 12)
	var ok := get_ok_button()
	ok.text = "Retour"
	ok.custom_minimum_size = Vector2(150, 42)
	UI.button(ok, null, 20, false)

	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(968, 500)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	add_child(body)

	# --- En-tête stylé avec emblème, titre, pastille version et KPI ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(header)

	var emblem := TextureRect.new()
	emblem.texture = UI.icon(6)
	emblem.custom_minimum_size = Vector2(40, 40)
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	header.add_child(emblem)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var title_line := HBoxContainer.new()
	title_line.add_theme_constant_override("separation", 10)
	title_col.add_child(title_line)

	var title := Frame.label("CLASSEMENT DE SURVIE", 24, UI.GOLD)
	title_line.add_child(title)

	_ver_pill = _make_pill("LOCAL • " + B.VERSION + " • " + SurvivalScoreConfig.SCORE_VERSION, Color("173238"), Color("58777a"), Color("d4e2df"), 11)
	_ver_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_line.add_child(_ver_pill)

	_archive_btn = Button.new()
	_archive_btn.text = "Archives v1"
	_archive_btn.tooltip_text = "Consulter les anciens records enregistrés avec la formule précédente (sans les mélanger)."
	_archive_btn.custom_minimum_size = Vector2(118, 28)
	_archive_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_archive_btn.visible = false
	UI.button(_archive_btn, null, 14, false)
	_archive_btn.pressed.connect(func() -> void:
		_showing_legacy = not _showing_legacy
		refresh())
	title_line.add_child(_archive_btn)

	var sub := Frame.label("Parties standards et avec handicaps réunies  •  Cliquez sur une ligne pour voir le détail des handicaps", 13, TEXT_MUTED)
	title_col.add_child(sub)

	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 8)
	kpi_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(kpi_row)

	_count_pill = _make_pill("0 partie", Color("142c32"), Color("436064"), UI.PAPER, 12)
	kpi_row.add_child(_count_pill)

	_record_pill = _make_pill("", Color("362612"), UI.GOLD, Color("ffe2a4"), 12)
	_record_pill.visible = false
	kpi_row.add_child(_record_pill)

	# Filet laiton
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = Color("c9985388")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(rule)

	# --- Barre d'en-tête des colonnes ---
	_header_row = PanelContainer.new()
	var hdr_sb := StyleBoxFlat.new()
	hdr_sb.bg_color = BG_HEADER
	hdr_sb.border_color = Color("466569")
	hdr_sb.border_width_bottom = 1
	hdr_sb.border_width_top = 1
	hdr_sb.border_width_left = 1
	hdr_sb.border_width_right = 1
	hdr_sb.set_corner_radius_all(3)
	hdr_sb.content_margin_left = 12
	hdr_sb.content_margin_right = 20
	hdr_sb.content_margin_top = 7
	hdr_sb.content_margin_bottom = 7
	_header_row.add_theme_stylebox_override("panel", hdr_sb)
	body.add_child(_header_row)

	var hcols := HBoxContainer.new()
	hcols.add_theme_constant_override("separation", 12)
	_header_row.add_child(hcols)
	hcols.add_child(_col_hdr("RANG", COL_RANK_W, HORIZONTAL_ALIGNMENT_CENTER))
	var name_hdr := _col_hdr("CONDUCTEUR", 0, HORIZONTAL_ALIGNMENT_LEFT)
	name_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcols.add_child(name_hdr)
	hcols.add_child(_col_hdr("SCORE FINAL", COL_SCORE_W, HORIZONTAL_ALIGNMENT_RIGHT))
	hcols.add_child(_col_hdr("MULTI.", COL_MULT_W, HORIZONTAL_ALIGNMENT_CENTER))
	hcols.add_child(_col_hdr("TRAJETS", COL_TRIPS_W, HORIZONTAL_ALIGNMENT_CENTER))
	hcols.add_child(_col_hdr("DATE", COL_DATE_W, HORIZONTAL_ALIGNMENT_CENTER))
	hcols.add_child(_col_hdr("", COL_CHEV_W, HORIZONTAL_ALIGNMENT_CENTER))

	# --- Liste défilable ---
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scrollbar(_scroll)
	body.add_child(_scroll)

	var wrap := MarginContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("margin_right", 8)
	_scroll.add_child(wrap)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	wrap.add_child(_list)


func open() -> void:
	_showing_legacy = false
	refresh()
	popup_centered(DIALOG_SIZE)


func refresh() -> void:
	_expanded_index = -1
	_rows_ui.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var has_legacy: bool = SaveGame.scores.has_legacy_v2()
	if not has_legacy:
		_showing_legacy = false
	if is_instance_valid(_archive_btn):
		_archive_btn.visible = has_legacy
		_archive_btn.text = "Classement actuel" if _showing_legacy else "Archives v1"
	if is_instance_valid(_ver_pill):
		_ver_pill.text = ("ARCHIVES • score-v1") if _showing_legacy else ("LOCAL • " + B.VERSION + " • " + SurvivalScoreConfig.SCORE_VERSION)

	var rows: Array = SaveGame.scores.list_legacy_v2() if _showing_legacy else SaveGame.scores.list_unified()
	if SaveGame.scores.error != "":
		_header_row.hide()
		_count_pill.text = "Erreur"
		_record_pill.hide()
		_list.add_child(_build_message_card("Lecture impossible", SaveGame.scores.error, false))
		return

	var total := rows.size()
	_count_pill.text = "%d partie%s" % [total, "s" if total > 1 else ""]
	if rows.is_empty():
		_header_row.hide()
		_record_pill.hide()
		_list.add_child(_build_message_card(
			"Aucune expédition enregistrée",
			"Terminez une partie en mode Survie pour inscrire votre premier score dans le classement.\nVotre multiplicateur indiquera automatiquement si des handicaps étaient actifs.",
			true
		))
		return

	_header_row.show()
	var best_score := int((rows[0] as Dictionary).get("score", 0))
	_record_pill.text = "Record : %s pts" % _fmt_int(best_score)
	_record_pill.show()

	for i in rows.size():
		var entry: Dictionary = rows[i]
		_add_entry_row(i, entry)
	_sync_header_margin.call_deferred()


func _sync_header_margin() -> void:
	if _header_row == null or _scroll == null:
		return
	var sb := _header_row.get_theme_stylebox("panel") as StyleBoxFlat
	var vb := _scroll.get_v_scroll_bar()
	if sb == null or vb == null:
		return
	var bar_w := int(vb.size.x) if vb.visible else 0
	sb.content_margin_right = 20 + bar_w


func _build_message_card(heading_text: String, body_text: String, show_cta: bool) -> Control:
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.custom_minimum_size.y = 330

	var card := PanelContainer.new()
	var csb := UI.plate(Color("10252b"), Color("3e5a5f"), 28)
	csb.border_width_top = 2
	csb.set_corner_radius_all(6)
	csb.shadow_color = Color(0, 0, 0, 0.35)
	csb.shadow_size = 10
	card.add_theme_stylebox_override("panel", csb)
	card.custom_minimum_size = Vector2(540, 0)
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)

	var icon := TextureRect.new()
	icon.texture = UI.icon(6)
	icon.custom_minimum_size = Vector2(52, 52)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.modulate = Color(1, 1, 1, 0.85)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)

	var h := Frame.label(heading_text, 20, UI.GOLD)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)

	var desc := Frame.label(body_text, 14, Color("c4d4d3"))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)

	if show_cta:
		var cta := Button.new()
		cta.text = "Configurer une survie"
		cta.custom_minimum_size = Vector2(236, 44)
		cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		UI.button(cta, preload("res://assets/ui/play.svg"), 20, true)
		cta.pressed.connect(func() -> void:
			hide()
			survival_requested.emit())
		v.add_child(cta)

	return center


func _add_entry_row(index: int, entry: Dictionary) -> void:
	var h_ids: Array = entry.get("handicaps", [])
	var h_count := h_ids.size()
	var mult := float(entry.get("multiplier", 1.0))
	var has_handicaps := h_count > 0 or mult > 1.005
	var score := int(entry.get("score", 0))
	var trips := int(entry.get("trips", 0))
	var player := str(entry.get("player", "Conducteur"))
	var date_str := str(entry.get("date", "—"))
	var seed_val := int(entry.get("seed", 0))

	var entry_box := VBoxContainer.new()
	entry_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry_box.add_theme_constant_override("separation", 0)
	_list.add_child(entry_box)

	var row_btn := Button.new()
	row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_btn.custom_minimum_size.y = 54
	row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row_btn.text = ""
	row_btn.clip_contents = true
	_apply_row_style(row_btn, index, false)
	entry_box.add_child(row_btn)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	row_btn.add_child(pad)

	var cols := HBoxContainer.new()
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_theme_constant_override("separation", 12)
	pad.add_child(cols)

	# Rang (médaillon podium pour top 3)
	var rank_wrap := CenterContainer.new()
	rank_wrap.custom_minimum_size.x = COL_RANK_W
	rank_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(rank_wrap)
	var rank_colors := _rank_colors(index)
	var rank_pill := _make_pill("#%02d" % (index + 1), rank_colors[0], rank_colors[1], rank_colors[2], 13)
	rank_pill.custom_minimum_size = Vector2(50, 26)
	rank_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_wrap.add_child(rank_pill)

	# Conducteur + sous-titre compact
	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.alignment = BoxContainer.ALIGNMENT_CENTER
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_theme_constant_override("separation", 1)
	cols.add_child(name_col)

	var p_lbl := Frame.label(player, 15, UI.GOLD if index == 0 else UI.PAPER)
	p_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(p_lbl)

	var meta_text := "Standard"
	if has_handicaps:
		meta_text = "%d handicap%s" % [h_count, "s" if h_count > 1 else ""]
	if seed_val != 0:
		meta_text += "  •  Seed %d" % seed_val
	var meta_lbl := Frame.label(meta_text, 11, Color("9fc8d4") if has_handicaps else TEXT_DIM)
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(meta_lbl)

	# Score final
	var score_lbl := Frame.label("%s pts" % _fmt_int(score), 16, UI.GOLD if index == 0 else UI.PAPER)
	score_lbl.custom_minimum_size.x = COL_SCORE_W
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(score_lbl)

	# Multiplicateur de score (indicateur clair des handicaps)
	var mult_wrap := CenterContainer.new()
	mult_wrap.custom_minimum_size.x = COL_MULT_W
	mult_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(mult_wrap)
	var mult_txt := _fmt_mult(mult)
	var mult_pill: Label
	if has_handicaps:
		mult_pill = _make_pill(mult_txt, Color("3c2810"), UI.GOLD, Color("ffe099"), 13)
	else:
		mult_pill = _make_pill(mult_txt, Color("173137"), Color("435f63"), Color("b8c8c7"), 13)
	mult_pill.custom_minimum_size = Vector2(78, 26)
	mult_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mult_pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mult_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mult_wrap.add_child(mult_pill)

	# Trajets
	var trips_lbl := Frame.label(str(trips), 15, Color("dce7e4"))
	trips_lbl.custom_minimum_size.x = COL_TRIPS_W
	trips_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trips_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(trips_lbl)

	# Date
	var date_lbl := Frame.label(date_str, 13, TEXT_MUTED)
	date_lbl.custom_minimum_size.x = COL_DATE_W
	date_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	date_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(date_lbl)

	# Chevron
	var chev_lbl := Frame.label("▸", 15, TEXT_MUTED)
	chev_lbl.custom_minimum_size.x = COL_CHEV_W
	chev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chev_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(chev_lbl)

	# Panneau de détails (handicaps + télémétrie), masqué par défaut
	var detail := _build_detail_panel(entry, has_handicaps, index)
	detail.hide()
	entry_box.add_child(detail)

	row_btn.pressed.connect(_toggle_row.bind(index))
	_rows_ui.append({
		"button": row_btn,
		"detail": detail,
		"chevron": chev_lbl,
		"index": index,
	})


func _build_detail_panel(entry: Dictionary, has_handicaps: bool, index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_DETAIL
	sb.border_color = UI.GOLD if index == 0 else Color("587478")
	sb.border_width_left = 4 if index == 0 else 3
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_width_top = 0
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	# Bandeau télémétrie de la partie
	var base_score := int(entry.get("base_score", int(entry.get("trips", 0)) * SurvivalConfig.BASE_POINTS_PER_TRIP))
	var mult := float(entry.get("multiplier", 1.0))
	var bonus_pct := roundi((mult - 1.0) * 100.0)
	var bosses := int(entry.get("bosses", 0))
	var kills := int(entry.get("enemy_kills", entry.get("kills", 0)))
	var sim_sec := int(roundf(float(entry.get("time", 0.0))))
	var cause := str(entry.get("cause", "")).strip_edges()
	var seed_val := int(entry.get("seed", 0))
	var has_v2 := entry.has("trip_points") or str(entry.get("score_version", "")) == SurvivalScoreConfig.SCORE_VERSION

	var stats_parts: Array[String] = []
	if has_v2:
		stats_parts.append("Trajets : +%s pts" % _fmt_int(int(entry.get("trip_points", int(entry.get("trips", 0)) * SurvivalScoreConfig.POINTS_PER_TRIP))))
		stats_parts.append("Ennemis : +%s pts (%d)" % [_fmt_int(int(entry.get("enemy_points", 0))), kills])
		stats_parts.append("Boss : +%s pts (%d)" % [_fmt_int(int(entry.get("boss_points", 0))), bosses])
		stats_parts.append("Score brut : %s pts" % _fmt_int(base_score))
	else:
		stats_parts.append("Score de base : %s pts" % _fmt_int(base_score))
		stats_parts.append("Boss : %d" % bosses)
		stats_parts.append("Éliminations : %d" % int(entry.get("kills", 0)))
	stats_parts.append("Multiplicateur : %s (%+d %%)" % [_fmt_mult(mult), bonus_pct] if bonus_pct > 0 else "Multiplicateur : %s" % _fmt_mult(mult))
	stats_parts.append("Durée : %s" % _fmt_time(sim_sec))
	if seed_val != 0:
		stats_parts.append("Seed %d" % seed_val)
	if cause != "":
		stats_parts.append(cause)

	var stats_bar := PanelContainer.new()
	stats_bar.add_theme_stylebox_override("panel", UI.plate(Color("10242a"), Color("2a454a"), 7))
	var stats_lbl := Frame.label("   •   ".join(stats_parts), 12, Color("c4d5d4"))
	stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_bar.add_child(stats_lbl)
	v.add_child(stats_bar)

	# Section handicaps
	var h_ids: Array = entry.get("handicaps", [])
	if not has_handicaps or h_ids.is_empty():
		var std_lbl := Frame.label("Aucun handicap actif  —  Expédition standard sans bonus de multiplicateur (×1,00).", 13, TEXT_MUTED)
		v.add_child(std_lbl)
		return panel

	var hdr_lbl := Frame.label("HANDICAPS ACTIFS (%d)" % h_ids.size(), 12, UI.GOLD)
	v.add_child(hdr_lbl)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)

	for raw_hid in h_ids:
		var hid := str(raw_hid)
		var h := _cfg.get_handicap(hid)
		grid.add_child(_build_handicap_card(hid, h))

	return panel


func _build_handicap_card(hid: String, h: SurvivalHandicap) -> PanelContainer:
	var accent := h.accent_color if h != null else Color("75d5ff")
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("11282e")
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var icon_tex := h.load_icon() if h != null else null
	if icon_tex != null:
		var pic := TextureRect.new()
		pic.texture = icon_tex
		pic.custom_minimum_size = Vector2(36, 36)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)

	var name_lbl := Frame.label(h.display_name if h != null else hid, 13, UI.PAPER)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)

	if h != null:
		var bonus_bg := Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.25, 0.95)
		var bonus_pill := _make_pill(h.bonus_label(), bonus_bg, accent, Color("ffecc2"), 11)
		bonus_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(bonus_pill)

	if h != null and h.description != "":
		var desc_lbl := Frame.label(h.description, 11, TEXT_MUTED)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(desc_lbl)

	return card


func _toggle_row(index: int) -> void:
	var next_index := -1 if _expanded_index == index else index
	var prev_index := _expanded_index
	_expanded_index = next_index

	if prev_index >= 0 and prev_index < _rows_ui.size():
		var prev_ui: Dictionary = _rows_ui[prev_index]
		(prev_ui["detail"] as Control).hide()
		var prev_chev: Label = prev_ui["chevron"]
		prev_chev.text = "▸"
		prev_chev.add_theme_color_override("font_color", TEXT_MUTED)
		_apply_row_style(prev_ui["button"] as Button, prev_index, false)

	if next_index >= 0 and next_index < _rows_ui.size():
		var cur_ui: Dictionary = _rows_ui[next_index]
		var detail: Control = cur_ui["detail"]
		detail.modulate.a = 0.0
		detail.show()
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(detail, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var chev: Label = cur_ui["chevron"]
		chev.text = "▾"
		chev.add_theme_color_override("font_color", UI.GOLD)
		_apply_row_style(cur_ui["button"] as Button, next_index, true)
	_sync_header_margin.call_deferred()


func _apply_row_style(btn: Button, index: int, expanded: bool) -> void:
	var base_bg := BG_ROW if index % 2 == 0 else BG_ROW_ALT
	var accent_edge := EDGE_SOFT
	var left_w := 2
	if index == 0:
		base_bg = Color("1b342d")
		accent_edge = UI.GOLD
		left_w = 4
	elif index == 1:
		base_bg = Color("163036")
		accent_edge = Color("b9c9cd")
		left_w = 3
	elif index == 2:
		base_bg = Color("1b2c2d")
		accent_edge = Color("cf8d58")
		left_w = 3

	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = BG_ROW_OPEN if expanded and state == "normal" else (BG_ROW_HOVER if state != "normal" else base_bg)
		sb.border_color = UI.GOLD if (expanded or state != "normal" or index == 0) else accent_edge
		sb.set_border_width_all(1)
		sb.border_width_left = left_w
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 0 if expanded else 4
		sb.corner_radius_bottom_right = 0 if expanded else 4
		btn.add_theme_stylebox_override(state, sb)

	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = UI.GOLD
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("focus", focus)


func _rank_colors(index: int) -> Array[Color]:
	match index:
		0:
			return [Color("473110"), UI.GOLD, Color("ffe5a3")]
		1:
			return [Color("273940"), Color("c6d4d8"), Color("eef5f6")]
		2:
			return [Color("3a261a"), Color("d38e58"), Color("f5cfa9")]
		_:
			return [Color("142b31"), Color("3d595e"), Color("b7c9c8")]


func _col_hdr(text: String, min_w: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = text
	if min_w > 0:
		l.custom_minimum_size.x = min_w
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("9cb7b6"))
	return l


func _make_pill(text: String, bg: Color, edge: Color, ink: Color, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", ink)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", sb)
	return l


func _style_scrollbar(scroll: ScrollContainer) -> void:
	var vb := scroll.get_v_scroll_bar()
	if vb == null:
		return
	vb.custom_minimum_size.x = 8
	var track := StyleBoxFlat.new()
	track.bg_color = Color("0c1c20")
	track.set_corner_radius_all(4)
	vb.add_theme_stylebox_override("scroll", track)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = UI.GOLD if st != "grabber" else Color("8a7144")
		g.set_corner_radius_all(4)
		vb.add_theme_stylebox_override(st, g)


static func _fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = " " + out
		out = s[i] + out
		count += 1
	return ("-" + out) if v < 0 else out


static func _fmt_mult(m: float) -> String:
	return ("×%.2f" % m).replace(".", ",")


static func _fmt_time(total_sec: int) -> String:
	var s := maxi(0, total_sec)
	var hrs := int(s / 3600)
	var mins := int((s % 3600) / 60)
	var secs := s % 60
	if hrs > 0:
		return "%d:%02d:%02d" % [hrs, mins, secs]
	return "%02d:%02d" % [mins, secs]
