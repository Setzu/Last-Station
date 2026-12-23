extends VBoxContainer

signal destination_selected(lane: int)
signal random_line_selected

const UI = preload("res://ui/rail_ui.gd")
const B = preload("res://core/balance.gd")
const NEXT := Color("71e4cd")
const BOSS_COLOR := Color("ff9763")
const FUTURE := Color("8caab3")
const OLD := Color("465a5e")
const RISK_COLORS := [Color("74d89b"), Color("ffd67a"), Color("ff7f66")]
const ARCH_BADGE_COLORS := {
	"short": Color("ff9a6c"),
	"medium": Color("ffd67a"),
	"long": Color("71e4cd"),
}
const TRACK_HIT_RADIUS := 16.0

var selected := -1
var graph: Control
var random_button: Button
var status_label: Label
var detail_host: Control
var line_nodes := {} # edge_id -> Array[Button]
var line_tracks := {} # edge_id -> Array[Line2D]
var scroll: ScrollContainer
var game
var net
var open := false
var _at_junction := false
var _manual_blocked := false
var _last_touch_msec := -1000
var _line_opts: Array = []
var _line_info: Dictionary = {}


func service_text(kind: int) -> String:
	var costs: Dictionary = B.SERVICES[kind]
	match kind:
		1: return "Vente +%d %%" % roundi((costs.sale - 1) * 100)
		2: return "Améliorations wagons −%d %%" % roundi((1 - costs.wagon) * 100)
		3: return "Armement et blindage −%d %%" % roundi((1 - costs.defense) * 100)
		4: return "Réparations −%d %%" % roundi((1 - costs.repair) * 100)
		5: return "Services +%d %%  •  Production +%d %%" % [roundi((costs.all - 1) * 100), roundi((costs.output - 1) * 100)]
	return "Services au tarif standard"


func _label(parent: Control, caption: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = align
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _icon_rect(parent: Control, tex: Texture2D, sz: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(sz, sz)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	parent.add_child(icon)
	return icon


func _country(node: Dictionary) -> String:
	return UI.COUNTRIES[B.COUNTRIES[int(node.country)]]


func _is_dedup_press(event: InputEvent) -> bool:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_touch_msec = now
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return now - _last_touch_msec >= 220
	return false


func present(owner_game: Node) -> void:
	game = owner_game
	net = game.network
	_manual_blocked = bool(game.survival_config.manual_route_disabled())
	open = game.station_reached and not game.ended
	_at_junction = net.is_at_junction()
	_line_info = net.active_line_info()
	_line_opts = net.line_options()

	selected = (-1 if _manual_blocked else int(game.planned_lane)) if (open and _at_junction) else -1
	if open and selected >= 0 and not net.here().links.has(selected):
		selected = -1

	for child in get_children():
		remove_child(child)
		child.queue_free()
	line_nodes.clear()
	line_tracks.clear()

	add_theme_constant_override("separation", 8)

	# --- En-tête ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	add_child(header)

	var sector_num: int = net.current_sector() + 1
	var head_title := "AIGUILLAGE  •  SECTEUR %d" % sector_num
	if not _at_junction:
		if bool(_line_info.before_boss):
			var b_node: Dictionary = _line_info.boss
			var b_name: String = B.BOSS_NAMES[B.boss_for(b_node, net.path.size())] if not b_node.is_empty() else "Boss"
			head_title = "APPROCHE DU BOSS  •  " + b_name.to_upper()
		elif str(_line_info.name) != "":
			head_title = "%s  •  ÉTAPE %d / %d" % [str(_line_info.name).to_upper(), int(_line_info.step), int(_line_info.length)]
		else:
			head_title = "ITINÉRAIRE  •  " + game._progress()

	var title := _label(header, head_title, 19, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = SIZE_EXPAND_FILL

	_label(header, "Parcours", 12, UI.GOLD)
	_label(header, "Lignes", 12, NEXT)
	_label(header, "Boss", 12, BOSS_COLOR)
	_label(header, game._warning(), 12, UI.PAPER)

	if open and _at_junction and not _manual_blocked:
		random_button = Button.new()
		random_button.text = "Ligne aléatoire"
		random_button.tooltip_text = "Sélectionner le tirage aléatoire au départ (ne lance pas le train ; préserve le succès « Au gré des rails » en Campagne)."
		random_button.custom_minimum_size = Vector2(166, 32)
		random_button.add_theme_font_size_override("font_size", 12)
		UI.button(random_button, null, 14, selected == -1)
		random_button.pressed.connect(_select_random_mode)
		header.add_child(random_button)

	# --- Schéma horizontal du secteur courant (traits & gares cliquables) ---
	_build_sector_graph()

	# --- Ligne d'état ---
	status_label = _label(self, "", 13, Color("d4e2de"))

	# --- Zone inférieure : détail uniquement de l'itinéraire sélectionné (ou mode aléatoire) ---
	detail_host = VBoxContainer.new()
	detail_host.size_flags_vertical = SIZE_EXPAND_FILL
	detail_host.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(detail_host)

	_refresh_selection_visuals()


func _build_sector_graph() -> void:
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = 224
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_h_scrollbar(scroll)
	add_child(scroll)

	var cur_col: int = net.current_col()
	var cur_lane: int = int(net.path.back())
	var bounds: Vector2i = net.current_sector_bounds()
	var start_col: int = bounds.x
	var end_col: int = bounds.y

	var visited_lane := {}
	for i in net.path.size():
		var c: int = int(net.path_cols[i]) if i < net.path_cols.size() else i
		visited_lane[c] = int(net.path[i])

	var cols_count := maxi(2, end_col - start_col + 1)
	var graph_w := 1126.0
	var pad_x := 82.0
	var step_x := (graph_w - pad_x * 2.0) / float(maxi(1, cols_count - 1))

	graph = Control.new()
	graph.custom_minimum_size = Vector2(graph_w, 218)
	graph.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.add_child(graph)

	var first_row: Array = net.rows[mini(start_col + 1, end_col)]
	var total_lines := maxi(1, first_row.size())
	var lane_y := func(line_id: int) -> float:
		if total_lines == 1:
			return 116.0
		if total_lines == 2:
			return 74.0 if line_id == 0 else 158.0
		return 54.0 + float(line_id) * 62.0

	var node_pos := func(col: int, lane: int) -> Vector2:
		var x := pad_x + float(col - start_col) * step_x
		if col == start_col or col == end_col:
			return Vector2(x, 116.0)
		var nd: Dictionary = net.rows[col][lane]
		var lid := int(nd.get("line_id", lane))
		return Vector2(x, lane_y.call(clampi(lid, 0, total_lines - 1)))

	# Associer chaque nœud du secteur à sa ligne (edge_id du carrefour)
	var node_owner_line := {}
	var junction_outs: Array = net.outgoing(start_col, 0)
	for je in junction_outs:
		var eid := int(je.id)
		line_nodes[eid] = []
		line_tracks[eid] = []
		var c := int(je.col)
		var l := int(je.lane)
		var guard := 0
		while c < end_col and guard < 10:
			guard += 1
			node_owner_line["%d:%d" % [c, l]] = eid
			var nouts: Array = net.outgoing(c, l)
			if nouts.is_empty():
				break
			c = int(nouts[0].col)
			l = int(nouts[0].lane)

	var committed_line := -1
	if not _at_junction and cur_col > start_col and cur_col < end_col:
		committed_line = int(node_owner_line.get("%d:%d" % [cur_col, cur_lane], -1))

	# 1. Tracer les voies (arêtes) sans croisement
	for col in range(start_col, end_col):
		var row: Array = net.rows[col]
		for lane in row.size():
			var p_a: Vector2 = node_pos.call(col, lane)
			var src_visited: bool = visited_lane.has(col) and int(visited_lane[col]) == lane
			for e in net.outgoing(col, lane):
				var tc := int(e.col)
				var tl := int(e.lane)
				if tc > end_col:
					continue
				var p_b: Vector2 = node_pos.call(tc, tl)
				var owner_eid: int = int(e.id) if col == start_col else int(node_owner_line.get("%d:%d" % [col, lane], -1))
				var dst_visited: bool = visited_lane.has(tc) and int(visited_lane[tc]) == tl
				var taken := src_visited and dst_visited
				var is_committed := (committed_line >= 0 and owner_eid == committed_line)
				var dimmed := (committed_line >= 0 and owner_eid != committed_line)
				var target_boss: bool = bool(net.rows[tc][tl].boss)
				var col_line := UI.GOLD if taken else (BOSS_COLOR if (target_boss and is_committed) else (NEXT if (_at_junction or is_committed) else Color("2b3e43")))
				if dimmed:
					col_line = Color("26373c")
				var w := 4.5 if taken else (3.5 if (_at_junction or is_committed) else 2.2)
				var ln := _track(p_a, p_b, col_line, w)
				if owner_eid >= 0 and line_tracks.has(owner_eid):
					(line_tracks[owner_eid] as Array).append(ln)

	# 2. Gares (nœuds)
	for col in range(start_col, end_col + 1):
		var row: Array = net.rows[col]
		for lane in row.size():
			var nd: Dictionary = row[lane]
			var key := "%d:%d" % [col, lane]
			var owner_eid: int = int(node_owner_line.get(key, -1))
			var is_here := (col == cur_col and lane == cur_lane)
			var is_visited: bool = visited_lane.has(col) and int(visited_lane[col]) == lane
			var is_boss: bool = bool(nd.boss)
			var dimmed := (committed_line >= 0 and owner_eid >= 0 and owner_eid != committed_line)

			var marker := Button.new()
			var sz := Vector2(138, 42) if is_boss else (Vector2(134, 42) if col == start_col else Vector2(126, 38))
			marker.position = (node_pos.call(col, lane) as Vector2) - sz * 0.5
			marker.size = sz
			if is_boss:
				var b_name: String = B.BOSS_NAMES[B.boss_for(nd, col)]
				marker.text = ("CITADELLE\n" if bool(nd.final) else "BOSS\n") + b_name
			elif col == start_col:
				marker.text = ("CARREFOUR\n" if is_here else "DÉPART\n") + _country(nd)
			else:
				marker.text = _country(nd) + "\n" + B.KINDS[int(nd.kind)]
			UI.button(marker, UI.icon(B.ICONS[int(nd.kind)]), 20)
			marker.add_theme_font_size_override("font_size", 11)

			var accent := UI.GOLD if (is_here or is_visited) else (BOSS_COLOR if is_boss else (OLD if dimmed else NEXT))
			var bg := Color("3b1e1b") if (is_boss and not is_here) else (Color("2b4744") if is_here else Color("142f35"))
			var sb := UI.plate(bg, accent, 4)
			sb.set_border_width_all(2 if (is_here or is_boss) else 1)
			marker.add_theme_stylebox_override("normal", sb)
			marker.add_theme_color_override("font_color", accent)

			var tip := "%s · Gare %s\n%s" % [_country(nd), B.KINDS[int(nd.kind)], service_text(int(nd.kind))]
			if col > start_col and not is_boss:
				var risk_idx := int(nd.get("risk", 1))
				var weather_txt: String = B.WEATHER.get(str(nd.get("weather", "")), "Dégagé")
				var ev_txt: String = str(game.EVENT_NAMES.get(str(nd.get("event", "")), "Sans aléa"))
				tip = "%s (étape %d/%d)\n%s\nRisque : %s  •  %s  •  %s" % [
					str(nd.get("line_name", "")), int(nd.get("line_step", 1)), int(nd.get("line_len", 3)),
					tip, B.RISK[risk_idx], weather_txt, ev_txt
				]
			elif is_boss:
				var bn: String = B.BOSS_NAMES[B.boss_for(nd, col)]
				tip = ("BOSS FINAL · " if bool(nd.final) else "BOSS · ") + bn + "\n" + tip
			marker.tooltip_text = tip
			graph.add_child(marker)

			if dimmed:
				marker.modulate.a = 0.36
				marker.focus_mode = FOCUS_NONE
				marker.mouse_default_cursor_shape = CURSOR_ARROW
			elif open and _at_junction and not _manual_blocked and owner_eid >= 0:
				(line_nodes[owner_eid] as Array).append(marker)
				var cap_eid := owner_eid
				marker.mouse_default_cursor_shape = CURSOR_POINTING_HAND
				marker.gui_input.connect(func(ev: InputEvent):
					if _is_dedup_press(ev):
						marker.accept_event()
						_pick(cap_eid)
				)
			else:
				marker.focus_mode = FOCUS_NONE
				marker.mouse_default_cursor_shape = CURSOR_ARROW

		# Étiquette de colonne en haut
		var col_tag := ""
		if col == start_col:
			col_tag = "CARREFOUR" if (col == cur_col and _at_junction) else "DÉPART"
		elif col == end_col:
			col_tag = "CITADELLE" if bool(row[0].final) else "BOSS"
		else:
			col_tag = "ÉTAPE %d" % (col - start_col)
		var tag_col := UI.GOLD if col == cur_col else (BOSS_COLOR if col == end_col else Color("8aa8ad"))
		var tag := _label(graph, col_tag, 11, tag_col)
		tag.position = Vector2(pad_x + float(col - start_col) * step_x - 62.0, 2)
		tag.size.x = 124

	# 4. Clic et survol direct sur les traits reliant les destinations !
	if open and _at_junction and not _manual_blocked:
		graph.gui_input.connect(_on_graph_gui_input)


func _hit_test_track_line(local_pos: Vector2) -> int:
	var best_eid := -1
	var best_dist := TRACK_HIT_RADIUS
	for eid in line_tracks:
		for ln in line_tracks[eid]:
			var pts: PackedVector2Array = (ln as Line2D).points
			for i in range(pts.size() - 1):
				var closest := Geometry2D.get_closest_point_to_segment(local_pos, pts[i], pts[i + 1])
				var d := local_pos.distance_to(closest)
				if d < best_dist:
					best_dist = d
					best_eid = int(eid)
	return best_eid


func _on_graph_gui_input(ev: InputEvent) -> void:
	if not open or not _at_junction or _manual_blocked:
		return
	if ev is InputEventMouseMotion:
		var hit_hover := _hit_test_track_line((ev as InputEventMouseMotion).position)
		graph.mouse_default_cursor_shape = CURSOR_POINTING_HAND if hit_hover >= 0 else CURSOR_ARROW
		return
	if _is_dedup_press(ev):
		var pos: Vector2 = ev.position if ev is InputEventMouseButton else (ev as InputEventScreenTouch).position
		var hit := _hit_test_track_line(pos)
		if hit >= 0:
			graph.accept_event()
			_pick(hit)


func _rebuild_detail_panel() -> void:
	if detail_host == null:
		return
	for child in detail_host.get_children():
		detail_host.remove_child(child)
		child.queue_free()

	if _at_junction:
		if _manual_blocked:
			_build_random_panel(true)
			return
		if selected >= 0:
			for opt in _line_opts:
				if int(opt.edge_id) == selected:
					_build_selected_line_panel(opt)
					return
		_build_random_panel(false)
		return

	if bool(_line_info.before_boss) and not _line_opts.is_empty():
		var boss_opt: Dictionary = _line_opts[0]
		if not boss_opt.boss.is_empty():
			_build_boss_panel(boss_opt.boss)
	elif not _line_opts.is_empty():
		_build_committed_line_panel(_line_opts[0])


func _build_random_panel(is_handicap: bool) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var sb := UI.plate(Color("142c31"), UI.GOLD if is_handicap else Color("4a6b70"), 8)
	sb.set_border_width_all(2 if is_handicap else 1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", sb)
	detail_host.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 10)
	vbox.add_child(title_row)

	_icon_rect(title_row, UI.icon(3), 28.0)
	var heading := "LIGNE ALÉATOIRE (HANDICAP)" if is_handicap else "ITINÉRAIRE ALÉATOIRE"
	_label(title_row, heading, 20, UI.GOLD)

	var desc_text := ""
	if is_handicap:
		desc_text = "Le handicap « Au gré des rails » est actif : au clic sur le bouton de départ, votre convoi s'engagera au hasard sur l'une des %d lignes du secteur." % _line_opts.size()
	else:
		desc_text = "Aucune ligne précise n'est sélectionnée — le bouton de départ engagera votre convoi au hasard sur l'une des %d lignes disponibles.\nCliquez sur une gare ou directement sur un rail ci-dessus pour inspecter et choisir un itinéraire." % _line_opts.size()
	var desc := _label(vbox, desc_text, 14, Color("d4e2de"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Résumé rapide des lignes en jeu (boutons de sélection directe si non bloqué)
	var pills_row := HBoxContainer.new()
	pills_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pills_row.add_theme_constant_override("separation", 12)
	vbox.add_child(pills_row)

	for opt in _line_opts:
		var eid: int = int(opt.edge_id)
		var arch: String = str(opt.archetype)
		var b := Button.new()
		b.text = "%s  •  %d trajets" % [str(opt.name), int(opt.length)]
		b.custom_minimum_size = Vector2(236, 40)
		b.add_theme_font_size_override("font_size", 13)
		UI.button(b, null, 14, false)
		b.add_theme_color_override("font_color", ARCH_BADGE_COLORS.get(arch, UI.GOLD))
		if open and not is_handicap:
			var cap_eid := eid
			b.pressed.connect(func(): _pick(cap_eid))
		else:
			b.disabled = true
		pills_row.add_child(b)

	# Rappel du boss qui attend au bout du secteur
	if not _line_opts.is_empty() and not (_line_opts[0].boss as Dictionary).is_empty():
		var boss_n: Dictionary = _line_opts[0].boss
		var b_name: String = B.BOSS_NAMES[B.boss_for(boss_n, int(boss_n.get("depth", net.path.size())))]
		var b_txt := ("Boss final en bout de secteur : " if bool(boss_n.final) else "Boss en bout de secteur : ") + b_name + " (" + _country(boss_n) + ")"
		var b_lbl := _label(vbox, b_txt, 13, Color("ffb38e"))
		var bs := UI.plate(Color("3a1d1a"), Color("b86144"), 4)
		bs.content_margin_left = 14
		bs.content_margin_right = 14
		bs.content_margin_top = 4
		bs.content_margin_bottom = 4
		b_lbl.size_flags_horizontal = SIZE_SHRINK_CENTER
		b_lbl.add_theme_stylebox_override("normal", bs)


func _build_selected_line_panel(opt: Dictionary) -> void:
	var stops: Array = opt.stops
	var boss_node: Dictionary = opt.boss
	var arch: String = str(opt.archetype)
	var line_name: String = str(opt.name)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var sb := UI.plate(Color("163237"), UI.GOLD, 8)
	sb.set_border_width_all(2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	detail_host.add_child(panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	panel.add_child(root_box)

	# Bandeau résumé de la ligne sélectionnée
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root_box.add_child(head)

	var name_lbl := _label(head, "✓  " + line_name, 18, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	var len_badge := _label(head, "%d trajets" % stops.size(), 12, UI.STEEL)
	var lb_style := UI.plate(ARCH_BADGE_COLORS.get(arch, UI.GOLD), Color("fff0c2"), 4)
	lb_style.content_margin_left = 8
	lb_style.content_margin_right = 8
	lb_style.content_margin_top = 2
	lb_style.content_margin_bottom = 2
	len_badge.add_theme_stylebox_override("normal", lb_style)

	var risk_counts := [0, 0, 0]
	var total_est_units := 0
	var sale_sum := 0.0
	var total_dur := 0
	for st in stops:
		risk_counts[int(st.risk)] += 1
		var est: Dictionary = game.estimate_trip_production(st)
		total_est_units += int(est["theoretical"])
		sale_sum += float(st.sale)
		total_dur += int(st.duration)
	var avg_sale := sale_sum / maxf(1.0, float(stops.size()))
	var risk_parts: Array[String] = []
	for r_i in range(3):
		if risk_counts[r_i] > 0:
			risk_parts.append("%d %s" % [risk_counts[r_i], B.RISK[r_i]])

	var summary := _label(head, "%s  •  %d s  •  Prod. cumulée ≈ %d u.  •  Vente moy. ×%.2f" % [" · ".join(risk_parts), total_dur, total_est_units, avg_sale], 13, NEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL

	# Cartes d'étapes côte à côte (3 à 5 trajets + carte boss)
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	cards_row.size_flags_vertical = SIZE_EXPAND_FILL
	root_box.add_child(cards_row)

	for idx in stops.size():
		_add_stop_card(cards_row, idx + 1, stops.size(), stops[idx], idx == 0)

	if not boss_node.is_empty():
		_add_boss_mini_card(cards_row, boss_node)


func _build_committed_line_panel(cur_opt: Dictionary) -> void:
	var stops: Array = cur_opt.stops
	var boss_node: Dictionary = cur_opt.boss
	var base_step := int(_line_info.step)
	var total_len := int(_line_info.length)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var sb := UI.plate(Color("163237"), NEXT, 8)
	sb.set_border_width_all(2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	detail_host.add_child(panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	panel.add_child(root_box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root_box.add_child(head)
	_label(head, "LIGNE ENGAGÉE  •  " + str(_line_info.name).to_upper(), 17, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	var rem_lbl := _label(head, "Encore %d trajet(s) avant le boss" % stops.size(), 13, NEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	rem_lbl.size_flags_horizontal = SIZE_EXPAND_FILL

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	cards_row.size_flags_vertical = SIZE_EXPAND_FILL
	root_box.add_child(cards_row)

	for idx in stops.size():
		_add_stop_card(cards_row, base_step + idx + 1, total_len, stops[idx], idx == 0)

	if not boss_node.is_empty():
		_add_boss_mini_card(cards_row, boss_node)


func _add_stop_card(parent: Control, step_num: int, total_steps: int, st: Dictionary, is_next: bool) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.size_flags_vertical = SIZE_EXPAND_FILL
	var border := UI.GOLD if is_next else Color("34545a")
	var bg := Color("1a3b40") if is_next else Color("11272c")
	var cs := UI.plate(bg, border, 6)
	cs.set_border_width_all(2 if is_next else 1)
	cs.content_margin_left = 8
	cs.content_margin_right = 8
	cs.content_margin_top = 6
	cs.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", cs)
	parent.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)

	# Bandeau d'étape + pastille risque
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	col.add_child(top)
	var step_lbl := _label(top, ("PROCHAIN · %d/%d" if is_next else "ÉTAPE %d/%d") % [step_num, total_steps], 11, UI.GOLD if is_next else Color("8cb0b5"), HORIZONTAL_ALIGNMENT_LEFT)
	step_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	_label(top, B.RISK[int(st.risk)], 11, RISK_COLORS[int(st.risk)], HORIZONTAL_ALIGNMENT_RIGHT)

	# Bandeau biome (proportionné, jamais écrasé)
	var img := TextureRect.new()
	img.mouse_filter = MOUSE_FILTER_IGNORE
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.custom_minimum_size.y = 44
	var ci: int = int(st.country)
	img.texture = UI.crop(preload("res://world/biome_art.gd").MAPS[ci >> 2], Rect2(3 + 887 * (ci % 2), 75 + 443 * ((ci >> 1) % 2), 881, 210))
	col.add_child(img)

	# Icône de gare bien carrée (STRETCH_KEEP_ASPECT_CENTERED + SIZE_SHRINK_CENTER) + Pays/Gare
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	col.add_child(title_row)
	_icon_rect(title_row, UI.icon(B.ICONS[int(st.kind)]), 22.0)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	title_row.add_child(names)
	_label(names, _country(st), 13, UI.PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	_label(names, "Gare " + B.KINDS[int(st.kind)].to_lower(), 11, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)

	# Météo, aléa & durée
	var w_key: String = str(st.get("weather", ""))
	var e_key: String = str(st.get("event", ""))
	var w_txt: String = B.WEATHER[w_key]
	if w_key != "":
		w_txt += " ×%.2f" % B.severity(int(st.get("depth", net.path.size())), net.level)
	var ev_txt: String = str(game.EVENT_NAMES.get(e_key, "Sans aléa"))
	_label(col, "%d s  •  Menace ×%.2f" % [int(st.duration), float(st.threat)], 11, Color("c9dbd7"), HORIZONTAL_ALIGNMENT_LEFT)
	_label(col, w_txt + "  •  " + ev_txt, 11, Color("dce7e4"), HORIZONTAL_ALIGNMENT_LEFT)

	# Production & vente
	var est: Dictionary = game.estimate_trip_production(st)
	var rate: float = float(est["rate"])
	var theoretical: int = int(est["theoretical"])
	_label(col, "Prod. ×%.2f (≈ %d u.)" % [rate, theoretical], 11, NEXT if rate >= 1.0 else Color("ffac8c"), HORIZONTAL_ALIGNMENT_LEFT)
	_label(col, "Vente ×%.2f" % float(st.sale), 11, UI.PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	var srv := _label(col, service_text(int(st.kind)), 10, Color("c9b98b"), HORIZONTAL_ALIGNMENT_LEFT)
	srv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _add_boss_mini_card(parent: Control, boss_node: Dictionary) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 166
	card.size_flags_vertical = SIZE_EXPAND_FILL
	var cs := UI.plate(Color("2b191a"), BOSS_COLOR, 6)
	cs.set_border_width_all(2)
	cs.content_margin_left = 8
	cs.content_margin_right = 8
	cs.content_margin_top = 8
	cs.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", cs)
	parent.add_child(card)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)

	var b_name: String = B.BOSS_NAMES[B.boss_for(boss_node, int(boss_node.get("depth", net.path.size())))]
	_label(col, "BOSS FINAL" if bool(boss_node.final) else "BOSS", 11, BOSS_COLOR)
	_icon_rect(col, UI.icon(B.ICONS[int(boss_node.kind)]), 26.0)
	_label(col, b_name, 14, UI.GOLD)
	_label(col, _country(boss_node), 12, UI.PAPER)
	_label(col, "Gare " + B.KINDS[int(boss_node.kind)].to_lower(), 11, Color("d4e2de"))
	_label(col, "%d s  •  ×%.2f" % [int(boss_node.duration), float(boss_node.threat)], 11, Color("ffb38e"))
	var w_txt: String = B.WEATHER[str(boss_node.get("weather", ""))]
	_label(col, w_txt, 11, Color("c9dbd7"))


func _build_boss_panel(node: Dictionary) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 290)
	card.size_flags_horizontal = SIZE_SHRINK_CENTER
	card.size_flags_vertical = SIZE_EXPAND_FILL
	var cs := UI.plate(Color("241a1d"), BOSS_COLOR, 8)
	cs.set_border_width_all(2)
	cs.content_margin_left = 18
	cs.content_margin_right = 18
	cs.content_margin_top = 12
	cs.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", cs)
	detail_host.add_child(card)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 7)
	card.add_child(col)

	var b_name: String = B.BOSS_NAMES[B.boss_for(node, net.path.size())]
	var head_txt := ("DERNIER COMBAT  •  " if bool(node.final) else "RENCONTRE BOSS  •  ") + b_name.to_upper()
	_label(col, head_txt, 17, BOSS_COLOR)

	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.custom_minimum_size.y = 84
	var i: int = int(node.country)
	image.texture = UI.crop(preload("res://world/biome_art.gd").MAPS[i >> 2], Rect2(3 + 887 * (i % 2), 75 + 443 * ((i >> 1) % 2), 881, 210))
	col.add_child(image)

	var info_row := HBoxContainer.new()
	info_row.alignment = BoxContainer.ALIGNMENT_CENTER
	info_row.add_theme_constant_override("separation", 8)
	col.add_child(info_row)
	_icon_rect(info_row, UI.icon(B.ICONS[int(node.kind)]), 22.0)
	_label(info_row, _country(node) + "   •   Gare " + B.KINDS[int(node.kind)].to_lower() + "   •   " + service_text(int(node.kind)), 14, UI.GOLD)

	_label(col, "%d s   •   Menace ×%.2f" % [int(node.duration), float(node.threat)], 14, UI.PAPER)
	var climate: String = B.WEATHER[str(node.weather)]
	if str(node.weather) != "":
		climate += " ×%.2f" % B.severity(int(node.get("depth", net.path.size())), net.level)
	_label(col, climate + "   •   " + str(game.EVENT_NAMES.get(str(node.event), "Sans aléa")), 14, Color("dce7e4"))
	_label(col, "Fermez la carte et cliquez sur « Affronter le boss » lorsque votre convoi est prêt.", 12, Color("ffb38e"))


func _update_status_line() -> void:
	if status_label == null:
		return
	if _manual_blocked:
		status_label.text = "Handicap « Au gré des rails » actif — Une ligne est tirée aléatoirement au départ"
		status_label.add_theme_color_override("font_color", UI.GOLD)
		return
	if not _at_junction:
		if bool(_line_info.before_boss):
			status_label.text = "Ligne terminée — Préparez votre convoi puis cliquez sur le bouton de départ pour affronter le boss"
			status_label.add_theme_color_override("font_color", BOSS_COLOR)
		else:
			var rem: int = (_line_info.remaining_stops as Array).size()
			status_label.text = "Engagé sur « %s » — Encore %d trajet(s) avant le boss du secteur" % [str(_line_info.name), rem]
			status_label.add_theme_color_override("font_color", NEXT)
		return
	if selected >= 0:
		for opt in _line_opts:
			if int(opt.edge_id) == selected:
				status_label.text = "Ligne sélectionnée : « %s » (%d trajets) — Fermez la carte puis cliquez sur le bouton de départ" % [str(opt.name), int(opt.length)]
				status_label.add_theme_color_override("font_color", UI.GOLD)
				return
	status_label.text = "Mode aléatoire — Cliquez sur une gare ou un rail pour inspecter une ligne, ou fermez et cliquez sur le bouton de départ"
	status_label.add_theme_color_override("font_color", Color("d4e2de"))


func _cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		pts.append(u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3)
	return pts


func _track(a: Vector2, b: Vector2, tint: Color, width := 3.0) -> Line2D:
	var line := Line2D.new()
	var dx := (b.x - a.x) * 0.45
	line.points = _cubic_bezier(a, a + Vector2(dx, 0), b - Vector2(dx, 0), b, 14)
	line.width = width
	line.default_color = tint
	line.antialiased = true
	graph.add_child(line)
	graph.move_child(line, 0)
	return line


func _select_random_mode() -> void:
	if not open or not _at_junction or _manual_blocked:
		return
	selected = -1
	game.sound_manager.play_effect("game_effect_variant_1.wav", -13.0)
	_refresh_selection_visuals()
	random_line_selected.emit()


func _pick(edge_id: int) -> void:
	if not open or not _at_junction or _manual_blocked or not line_nodes.has(edge_id):
		return
	if selected == edge_id:
		_select_random_mode()
		return
	selected = edge_id
	game.sound_manager.play_effect("game_effect_variant_1.wav", -11.0)
	_refresh_selection_visuals()
	destination_selected.emit(edge_id)


func _refresh_selection_visuals() -> void:
	var any_sel := open and _at_junction and selected >= 0
	if _at_junction:
		for eid in line_tracks:
			var is_sel: bool = any_sel and int(eid) == selected
			for ln in line_tracks[eid]:
				(ln as Line2D).default_color = UI.GOLD if is_sel else (Color("2d4247") if any_sel else NEXT)
				(ln as Line2D).width = 5.0 if is_sel else (2.2 if any_sel else 3.4)
		for eid in line_nodes:
			var is_sel: bool = any_sel and int(eid) == selected
			for nd_btn in line_nodes[eid]:
				var col := UI.GOLD if is_sel else (OLD if any_sel else NEXT)
				var ns := UI.plate(Color("274543") if is_sel else Color("142f35"), col, 4)
				ns.set_border_width_all(2 if is_sel else 1)
				(nd_btn as Button).add_theme_stylebox_override("normal", ns)
				(nd_btn as Button).add_theme_color_override("font_color", col)
				(nd_btn as Button).modulate.a = 1.0 if (not any_sel or is_sel) else 0.45

	if is_instance_valid(random_button):
		UI.button(random_button, null, 14, selected == -1)

	_update_status_line()
	_rebuild_detail_panel()


func _style_h_scrollbar(s: ScrollContainer) -> void:
	var hb := s.get_h_scroll_bar()
	if hb == null:
		return
	hb.custom_minimum_size.y = 7
	var track := StyleBoxFlat.new()
	track.bg_color = Color("0c1c20")
	track.set_corner_radius_all(3)
	hb.add_theme_stylebox_override("scroll", track)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = UI.GOLD if st != "grabber" else Color("8a7144")
		g.set_corner_radius_all(3)
		hb.add_theme_stylebox_override(st, g)
