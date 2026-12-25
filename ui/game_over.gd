extends CanvasLayer

signal menu_requested
signal retry_survival_requested
signal configure_survival_requested
signal leaderboard_requested

const Frame = preload("res://ui/journey_panel.gd")
const UI = preload("res://ui/rail_ui.gd")
const B = preload("res://core/balance.gd")

@onready var panel: VBoxContainer = $FullScreen/Center/Panel
@onready var menu_button: Button = $FullScreen/Center/Panel/MenuButton
var _survival_actions: HBoxContainer


func _ready() -> void:
	$FullScreen/Dimmer.color = Frame.DIM
	Frame.action(menu_button, preload("res://assets/ui/exit.svg"), true)
	menu_button.pressed.connect(menu_requested.emit)


func _time(seconds: float) -> String:
	return "%02d:%02d:%02d" % [int(seconds / 3600), int(seconds / 60) % 60, int(seconds) % 60]


func _fmt_int(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = " " + out
		out = s[i] + out
		count += 1
	return ("-" + out) if value < 0 else out


func _style_tabs(pages: TabContainer, accent: Color) -> void:
	var body := StyleBoxFlat.new()
	body.bg_color = Color("0d2025")
	body.border_color = Color("3a565b")
	body.set_border_width_all(1)
	body.border_width_top = 2
	body.set_corner_radius_all(4)
	body.content_margin_left = 16
	body.content_margin_right = 16
	body.content_margin_top = 14
	body.content_margin_bottom = 14
	pages.add_theme_stylebox_override("panel", body)

	var sel := StyleBoxFlat.new()
	sel.bg_color = Color("132d33")
	sel.border_color = accent
	sel.set_border_width_all(1)
	sel.border_width_top = 2
	sel.border_width_bottom = 0
	sel.corner_radius_top_left = 4
	sel.corner_radius_top_right = 4
	sel.content_margin_left = 18
	sel.content_margin_right = 18
	sel.content_margin_top = 7
	sel.content_margin_bottom = 7
	pages.add_theme_stylebox_override("tab_selected", sel)

	var unsel := StyleBoxFlat.new()
	unsel.bg_color = Color("08161a")
	unsel.border_color = Color("2b4348")
	unsel.set_border_width_all(1)
	unsel.border_width_bottom = 0
	unsel.corner_radius_top_left = 4
	unsel.corner_radius_top_right = 4
	unsel.content_margin_left = 18
	unsel.content_margin_right = 18
	unsel.content_margin_top = 7
	unsel.content_margin_bottom = 7
	pages.add_theme_stylebox_override("tab_unselected", unsel)

	var hov := unsel.duplicate() as StyleBoxFlat
	hov.bg_color = Color("17343b")
	hov.border_color = Color("6b8b90")
	pages.add_theme_stylebox_override("tab_hovered", hov)

	pages.add_theme_stylebox_override("tabbar_background", StyleBoxEmpty.new())
	pages.add_theme_color_override("font_selected_color", UI.GOLD)
	pages.add_theme_color_override("font_unselected_color", Color("9cb2b0"))
	pages.add_theme_color_override("font_hovered_color", UI.PAPER)
	pages.add_theme_font_size_override("font_size", 14)


func _style_scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 10
	bar.add_theme_stylebox_override("scroll", UI.plate(Color("071519"), Color("284045"), 0))
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var col := Color("c99853") if st == "grabber" else UI.GOLD
		var sb := UI.plate(col, col, 2)
		sb.set_corner_radius_all(3)
		bar.add_theme_stylebox_override(st, sb)


func _kpi_card(title: String, value: String, subtitle: String, accent: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("132b31")
	sb.border_color = Color("365257")
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.border_color = accent.darkened(0.25)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)

	var t := Frame.label(title, 10, Color("9ab1b0"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var val := Frame.label(value, 22, accent)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(val)

	var sub := Frame.label(subtitle, 11, Color("c8d8d5"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	return card


func _stat_row(caption: String, value: String, value_color: Color = UI.PAPER) -> PanelContainer:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("11262c")
	sb.border_color = Color("264045")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	box.add_theme_stylebox_override("panel", sb)

	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	box.add_child(r)

	var k := Frame.label(caption, 12, Color("a9bebc"))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(k)

	var v := Frame.label(value, 13, value_color)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(v)
	return box


func present(net, stats, total: int, win: bool, result: String, best_station: int, survival_report: Dictionary = {}) -> void:
	var frame := Frame.new()
	$FullScreen/Center.add_child(frame)
	var accent: Color = Frame.ACCENTS[Frame.Scene.ARRIVAL if win else Frame.Scene.DEFEAT]
	frame.setup(panel, Frame.Scene.ARRIVAL if win else Frame.Scene.DEFEAT, "LAST STATION" if win else "GAME OVER")
	panel.custom_minimum_size.x = 690

	var is_survival: bool = (net.mode == B.SURVIVAL)
	var subtitle := "Destination atteinte" if win else "La locomotive est détruite"
	var mode_tag: String = ("Survie" if is_survival else (net.mode + " / " + B.LEVELS[net.level]))
	panel.add_child(Frame.label(subtitle + "   •   " + mode_tag, 17, UI.GOLD))

	if not survival_report.is_empty():
		var is_rec := bool(survival_report.get("is_record", false))
		var msg := str(survival_report.get("message", result))
		if is_rec:
			var rec_badge := Frame.label("★  " + msg.to_upper() + "  ★", 15, UI.STEEL)
			rec_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rec_badge.add_theme_stylebox_override("normal", UI.plate(UI.GOLD, Color("fff0c2"), 5))
			panel.add_child(rec_badge)
		elif msg != "":
			panel.add_child(Frame.label(msg, 14, Color("79dcbb")))
	elif result != "":
		panel.add_child(Frame.label(result, 15, Color("79dcbb")))

	var d: Dictionary = stats.data
	var countries := {}
	var kinds := {}
	var visited_list: Array = net.visited_nodes()
	for node in visited_list:
		countries[UI.COUNTRIES[B.COUNTRIES[node.country]]] = true
		kinds[B.KINDS[node.kind]] = true

	var pages := TabContainer.new()
	pages.custom_minimum_size = Vector2(690, 344)
	_style_tabs(pages, accent)
	panel.add_child(pages)

	# ===================== ONGLET 1 : BILAN =====================
	var summary_scroll := ScrollContainer.new()
	summary_scroll.name = "Bilan"
	summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scrollbar(summary_scroll)
	pages.add_child(summary_scroll)

	var summary_wrap := MarginContainer.new()
	summary_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_wrap.add_theme_constant_override("margin_right", 6)
	summary_scroll.add_child(summary_wrap)

	var summary := VBoxContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_constant_override("separation", 7 if is_survival else 9)
	summary_wrap.add_child(summary)

	if is_survival and not survival_report.is_empty():
		var trips_done: int = int(survival_report.get("trips", net.path.size() - 1))
		var trip_pts: int = int(survival_report.get("trip_points", trips_done * SurvivalScoreConfig.POINTS_PER_TRIP))
		var enemy_pts: int = int(survival_report.get("enemy_points", 0))
		var boss_pts: int = int(survival_report.get("boss_points", 0))
		var boss_kills: int = int(survival_report.get("boss_kills", int(d.bosses)))
		var enemy_kills: int = int(survival_report.get("enemy_kills", maxi(0, total - boss_kills)))
		var raw_pts: int = int(survival_report.get("raw_score", survival_report.get("base_score", trip_pts + enemy_pts + boss_pts)))
		var mult_val: float = float(survival_report.get("multiplier", 1.0))
		var final_pts: int = int(survival_report.get("score", roundi(float(raw_pts) * mult_val)))
		var prev_dict: Dictionary = survival_report.get("previous_best", {})
		var prev_text := "Aucun"
		if not prev_dict.is_empty():
			prev_text = "%s pts (%d tr.)" % [_fmt_int(int(prev_dict.get("score", 0))), int(prev_dict.get("trips", 0))]
		var h_names: Array = survival_report.get("handicap_names", [])
		var h_line := "Aucun" if h_names.is_empty() else ", ".join(h_names)

		var surv_card := PanelContainer.new()
		var s_sb := UI.plate(Color("162e34"), UI.GOLD, 8)
		s_sb.border_width_left = 3
		surv_card.add_theme_stylebox_override("panel", s_sb)
		summary.add_child(surv_card)

		var sc_v := VBoxContainer.new()
		sc_v.add_theme_constant_override("separation", 5)
		surv_card.add_child(sc_v)

		var sc_top := HBoxContainer.new()
		sc_v.add_child(sc_top)
		var sc_score := Frame.label("SCORE FINAL : %s pts" % _fmt_int(final_pts), 16, UI.GOLD)
		sc_score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc_top.add_child(sc_score)
		sc_top.add_child(Frame.label("Score brut : %s pts  •  ×%.2f" % [_fmt_int(raw_pts), mult_val], 12, Color("d4e2df")))

		var score_grid := GridContainer.new()
		score_grid.columns = 2
		score_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		score_grid.add_theme_constant_override("h_separation", 10)
		score_grid.add_theme_constant_override("v_separation", 4)
		sc_v.add_child(score_grid)

		score_grid.add_child(_stat_row("Trajets terminés (%d)" % trips_done, "+%s pts" % _fmt_int(trip_pts), UI.PAPER))
		score_grid.add_child(_stat_row("Ennemis vaincus (%d)" % enemy_kills, "+%s pts" % _fmt_int(enemy_pts), Color("a8e6b8")))
		score_grid.add_child(_stat_row("Boss vaincus (%d)" % boss_kills, "+%s pts" % _fmt_int(boss_pts), Color("ffbe76")))
		score_grid.add_child(_stat_row("Multiplicateur de malus", "×%.2f" % mult_val, UI.GOLD if mult_val > 1.005 else Color("c4d5d4")))

		var sc_meta := Frame.label("Record : %s   •   Cause : %s" % [prev_text, str(survival_report.get("cause", "Locomotive détruite"))], 11, Color("b4cac7"))
		sc_v.add_child(sc_meta)
		var sc_h := Frame.label("Handicaps : " + h_line, 11, Color("ffd992"))
		sc_h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sc_v.add_child(sc_h)

	# Bandeau KPI 3 colonnes
	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 10)
	summary.add_child(kpi_row)
	kpi_row.add_child(_kpi_card("TRAJETS TERMINÉS", str(net.path.size() - 1), "Dernière gare : %d" % best_station, UI.GOLD))
	kpi_row.add_child(_kpi_card("ENNEMIS ÉLIMINÉS", _fmt_int(total), "%d boss vaincu%s" % [int(d.bosses), "s" if int(d.bosses) > 1 else ""], Color("ff9e68") if not win else UI.GOLD))
	kpi_row.add_child(_kpi_card("TEMPS RÉEL", _time(d.real), "Simulé : " + _time(d.sim), Color("79dcbb")))

	# Grille 2 colonnes de statistiques détaillées
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	summary.add_child(grid)

	grid.add_child(_stat_row("Or gagné", "%s $" % _fmt_int(int(d.earned)), UI.GOLD))
	grid.add_child(_stat_row("Dépenses", "%s $" % _fmt_int(int(d.spent)), UI.PAPER))
	grid.add_child(_stat_row("Production", _fmt_int(int(d.produced)), Color("a8e6b8")))
	grid.add_child(_stat_row("Marchandises vendues", _fmt_int(int(d.sold)), UI.PAPER))
	grid.add_child(_stat_row("Améliorations", _fmt_int(int(d.upgrades)), UI.PAPER))
	grid.add_child(_stat_row("Pouvoirs / Surcharges", _fmt_int(int(d.overloads)), Color("9dd9ff")))
	grid.add_child(_stat_row("Dégâts subis", _fmt_int(int(d.received)), Color("ffab96")))
	grid.add_child(_stat_row("Wagons hors service", _fmt_int(int(d.lost)), Color("ff9180") if int(d.lost) > 0 else UI.PAPER))
	grid.add_child(_stat_row("Distance parcourue", "%s px" % _fmt_int(int(d.pixels)), UI.PAPER))
	grid.add_child(_stat_row("Exploration", "%d/7 pays • %d/6 gares" % [countries.size(), kinds.size()], UI.PAPER))

	var seed_lbl := Frame.label("Seed du réseau : %d" % int(net.network_seed), 11, Color("7f999d"))
	seed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_child(seed_lbl)

	# ===================== ONGLET 2 : TOURELLES =====================
	var weapons := VBoxContainer.new()
	weapons.name = "Tourelles"
	weapons.add_theme_constant_override("separation", 6)
	pages.add_child(weapons)

	var w_header_wrap := MarginContainer.new()
	w_header_wrap.add_theme_constant_override("margin_left", 8)
	w_header_wrap.add_theme_constant_override("margin_right", 10)
	weapons.add_child(w_header_wrap)
	var w_header := HBoxContainer.new()
	w_header.add_theme_constant_override("separation", 10)
	w_header_wrap.add_child(w_header)
	var h_arm := Frame.label("ARME", 11, UI.GOLD)
	h_arm.custom_minimum_size.x = 200
	w_header.add_child(h_arm)
	var h_bar := Frame.label("PART DES DÉGÂTS", 11, UI.GOLD)
	h_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_header.add_child(h_bar)
	var h_dmg := Frame.label("DÉGÂTS", 11, UI.GOLD)
	h_dmg.custom_minimum_size.x = 76
	h_dmg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	w_header.add_child(h_dmg)
	var h_kill := Frame.label("ÉLIM.", 11, UI.GOLD)
	h_kill.custom_minimum_size.x = 58
	h_kill.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	w_header.add_child(h_kill)

	var w_sep := ColorRect.new()
	w_sep.custom_minimum_size.y = 1
	w_sep.color = Color("c9985366")
	weapons.add_child(w_sep)

	var max_dmg: float = maxf(1.0, float(d.damage.max()))
	for i in 6:
		var dmg_val: int = int(d.damage[i])
		var kill_val: int = int(d.kills[i])
		var used := dmg_val > 0 or kill_val > 0

		var row_panel := PanelContainer.new()
		var r_sb := StyleBoxFlat.new()
		r_sb.bg_color = Color("132b31") if used else Color("0a191e")
		r_sb.border_color = Color(TurretStats.COLORS[i]).darkened(0.35) if used else Color("1f3439")
		r_sb.set_border_width_all(1)
		r_sb.border_width_left = 3 if used else 1
		r_sb.set_corner_radius_all(3)
		r_sb.content_margin_left = 8
		r_sb.content_margin_right = 10
		r_sb.content_margin_top = 4
		r_sb.content_margin_bottom = 4
		row_panel.add_theme_stylebox_override("panel", r_sb)
		weapons.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_panel.add_child(row)

		var art := TextureRect.new()
		art.texture = UI.weapon(i)
		art.custom_minimum_size = Vector2(54, 29)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.modulate = Color.WHITE if used else Color(1, 1, 1, 0.42)
		row.add_child(art)

		var name_lbl := Frame.label(TurretStats.NAMES[i], 13, UI.PAPER if used else Color("778e91"))
		name_lbl.custom_minimum_size.x = 136
		row.add_child(name_lbl)

		var bar := ProgressBar.new()
		bar.max_value = max_dmg
		bar.value = float(dmg_val)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", UI.plate(Color("071418"), Color("253c41"), 0))
		var fill := UI.plate(Color(TurretStats.COLORS[i]), Color(TurretStats.COLORS[i]).lightened(0.2), 0)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)

		var dmg_lbl := Frame.label(_fmt_int(dmg_val), 13, UI.GOLD if used else Color("6c8285"))
		dmg_lbl.custom_minimum_size.x = 76
		dmg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(dmg_lbl)

		var kill_lbl := Frame.label(_fmt_int(kill_val), 13, UI.PAPER if used else Color("6c8285"))
		kill_lbl.custom_minimum_size.x = 58
		kill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(kill_lbl)

	# ===================== ONGLET 3 : ITINÉRAIRE =====================
	var history := ScrollContainer.new()
	history.name = "Itinéraire"
	history.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scrollbar(history)
	pages.add_child(history)

	var list_wrap := MarginContainer.new()
	list_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_wrap.add_theme_constant_override("margin_right", 8)
	history.add_child(list_wrap)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	list_wrap.add_child(list)

	for step in visited_list.size():
		var node: Dictionary = visited_list[step]
		var country: String = UI.COUNTRIES[B.COUNTRIES[node.country]]
		var is_boss: bool = bool(node.boss)

		var item_panel := PanelContainer.new()
		var i_sb := StyleBoxFlat.new()
		i_sb.bg_color = Color("231d19") if is_boss else (Color("122a30") if step % 2 == 0 else Color("0e2127"))
		i_sb.border_color = Color("d88352") if is_boss else Color("253f44")
		i_sb.set_border_width_all(1)
		i_sb.border_width_left = 3 if is_boss else 2
		i_sb.set_corner_radius_all(3)
		i_sb.content_margin_left = 10
		i_sb.content_margin_right = 12
		i_sb.content_margin_top = 5
		i_sb.content_margin_bottom = 5
		item_panel.add_theme_stylebox_override("panel", i_sb)
		list.add_child(item_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		item_panel.add_child(row)

		var num_lbl := Frame.label("%02d" % (step + 1), 13, UI.GOLD if is_boss else Color("85a5a8"))
		num_lbl.custom_minimum_size.x = 28
		row.add_child(num_lbl)

		var country_lbl := Frame.label(country, 14, UI.PAPER)
		country_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(country_lbl)

		var kind_lbl := Frame.label(B.KINDS[node.kind], 13, Color("bed1ce"))
		row.add_child(kind_lbl)

		if is_boss:
			var boss_tag := Frame.label("BOSS", 10, Color("ffcfb3"))
			var b_sb := UI.plate(Color("45221e"), Color("e07b55"), 2)
			b_sb.content_margin_left = 7
			b_sb.content_margin_right = 7
			boss_tag.add_theme_stylebox_override("normal", b_sb)
			row.add_child(boss_tag)

	if is_survival:
		if _survival_actions != null:
			_survival_actions.queue_free()
		_survival_actions = HBoxContainer.new()
		_survival_actions.add_theme_constant_override("separation", 8)
		panel.add_child(_survival_actions)
		var retry := Button.new()
		retry.text = "Recommencer"
		retry.tooltip_text = "Relancer une nouvelle Survie avec les mêmes handicaps."
		retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		retry.custom_minimum_size.y = 42
		UI.button(retry, preload("res://assets/ui/play.svg"), 20, true)
		retry.pressed.connect(retry_survival_requested.emit)
		_survival_actions.add_child(retry)
		var config_btn := Button.new()
		config_btn.text = "Configurer"
		config_btn.tooltip_text = "Ouvrir l'écran de configuration des handicaps."
		config_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		config_btn.custom_minimum_size.y = 42
		UI.button(config_btn, preload("res://assets/ui/options.svg"), 20)
		config_btn.pressed.connect(configure_survival_requested.emit)
		_survival_actions.add_child(config_btn)
		var board_btn := Button.new()
		board_btn.text = "Classement"
		board_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board_btn.custom_minimum_size.y = 42
		UI.button(board_btn, preload("res://assets/ui/book.svg"), 20)
		board_btn.pressed.connect(leaderboard_requested.emit)
		_survival_actions.add_child(board_btn)
	panel.move_child(menu_button, -1)
	show()
	menu_button.grab_focus()
