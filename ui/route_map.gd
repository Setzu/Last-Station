extends VBoxContainer

signal destination_selected(lane: int)
signal depart(lane: int)

const UI = preload("res://ui/rail_ui.gd")
const B = preload("res://core/balance.gd")
const NEXT := Color("71e4cd")
const BOSS_COLOR := Color("ff9763")
const FUTURE := Color("8caab3")
const OLD := Color("465a5e")
const STEP := 208

var selected := -1
var graph: Control
var random_button: Button
var status_label: Label
var cards := {}
var nodes := {}
var tracks := {}
var check_badges := {}
var scroll: ScrollContainer
var game
var net
var open := false
var _last_touch_msec := -1000


func service_text(kind: int) -> String:
	var costs: Dictionary = B.SERVICES[kind]
	match kind:
		1: return "Vente +%d %%" % roundi((costs.sale - 1) * 100)
		2: return "Améliorations wagons −%d %%" % roundi((1 - costs.wagon) * 100)
		3: return "Armement et blindage −%d %%" % roundi((1 - costs.defense) * 100)
		4: return "Réparations −%d %%" % roundi((1 - costs.repair) * 100)
		5: return "Services +%d %%  •  Production +%d %%" % [roundi((costs.all - 1) * 100), roundi((costs.output - 1) * 100)]
	return "Services au tarif standard"


func _label(parent: Control, caption: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _point_x(x_idx: int, col: int, lane: int) -> Vector2:
	var count: int = net.rows[col].size()
	return Vector2(96 + STEP * x_idx, 122 + (lane - (count - 1) / 2.0) * 68)


func _country(node: Dictionary) -> String:
	return UI.COUNTRIES[B.COUNTRIES[node.country]]


func _is_dedup_press(event: InputEvent) -> bool:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_touch_msec = now
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return now - _last_touch_msec >= 220
	return false


func _compute_transit_reach(start_col: int, start_lane: int, max_steps: int) -> Dictionary:
	var dist := {"%d:%d" % [start_col, start_lane]: 1}
	var queue := [{"col": start_col, "lane": start_lane, "d": 1}]
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front()
		var d: int = int(cur.d)
		if d >= max_steps:
			continue
		for e in net.outgoing(int(cur.col), int(cur.lane)):
			var key := "%d:%d" % [int(e.col), int(e.lane)]
			var nd := d + 1
			if not dist.has(key) or nd < int(dist[key]):
				dist[key] = nd
				queue.append({"col": int(e.col), "lane": int(e.lane), "d": nd})
	return dist


func _compute_next_links_preview(col: int, lane: int) -> String:
	var outs: Array = net.outgoing(col, lane)
	if outs.is_empty():
		return ""
	var parts: Array[String] = []
	for e in outs:
		var target_node: Dictionary = net.rows[int(e.col)][int(e.lane)]
		if bool(target_node.boss):
			parts.append("La Citadelle" if bool(target_node.final) else ("Boss · " + _country(target_node)))
		else:
			parts.append(B.KINDS[target_node.kind])
	if parts.size() == 1:
		return "Suite : " + parts[0]
	return "Embranchements : " + " · ".join(parts)


func present(owner_game: Node) -> void:
	game = owner_game
	net = game.network
	var manual_blocked: bool = bool(game.survival_config.manual_route_disabled())
	open = game.station_reached and not game.ended
	selected = (-1 if manual_blocked else int(game.planned_lane)) if open else -1
	if open and selected >= 0 and not net.here().links.has(selected):
		selected = -1
	for child in get_children():
		remove_child(child)
		child.queue_free()
	cards.clear()
	nodes.clear()
	tracks.clear()
	check_badges.clear()

	add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	add_child(header)

	var title := _label(header, "ITINÉRAIRE   /   " + game._progress(), 20, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = SIZE_EXPAND_FILL

	_label(header, "Parcours", 13, UI.GOLD)
	_label(header, "Accessible", 13, NEXT)
	_label(header, "À venir", 13, FUTURE)
	_label(header, "Boss", 13, BOSS_COLOR)
	_label(header, "Inaccessible", 13, Color("7f9496"))
	_label(header, game._warning(), 13, UI.PAPER)

	if open and not manual_blocked:
		random_button = Button.new()
		random_button.text = "Laisser le hasard décider"
		random_button.custom_minimum_size = Vector2(210, 32)
		random_button.add_theme_font_size_override("font_size", 12)
		UI.button(random_button, null, 14, selected == -1)
		random_button.pressed.connect(_clear_selection)
		header.add_child(random_button)

	scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = 248
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_h_scrollbar(scroll)
	add_child(scroll)

	var cur_col: int = net.current_col()
	var cur_lane: int = int(net.path.back())

	# Cartographie du chemin parcouru : col -> indice de trajet / voie visitée.
	var visited_trip := {}
	var visited_lane := {}
	for i in net.path.size():
		var c: int = int(net.path_cols[i]) if i < net.path_cols.size() else i
		visited_trip[c] = i
		visited_lane[c] = int(net.path[i])

	# Horizon visible (1..B.FORECAST trajets en avant).
	var reach_dist := {}
	var locked_target_key := ""
	if open:
		reach_dist = net.visible_reach(B.FORECAST)
	else:
		var chosen_edge: Dictionary = net.edge_for_id(cur_col, cur_lane, game.chosen_lane)
		if not chosen_edge.is_empty():
			locked_target_key = "%d:%d" % [int(chosen_edge.col), int(chosen_edge.lane)]
			reach_dist = _compute_transit_reach(int(chosen_edge.col), int(chosen_edge.lane), B.FORECAST)

	# Arêtes actives immédiatement sélectionnables depuis la position courante.
	var active_edge_for_key := {}
	if open:
		for e in net.outgoing(cur_col, cur_lane):
			var k := "%d:%d" % [int(e.col), int(e.lane)]
			active_edge_for_key[k] = int(e.id)

	# Colonnes affichées : colonnes visitées + colonnes futures contenant des nœuds atteignables.
	var col_set := {}
	for c in visited_trip.keys():
		col_set[int(c)] = true
	for key in reach_dist.keys():
		var c := int(str(key).get_slice(":", 0))
		col_set[c] = true
	var display_cols: Array[int] = []
	for c in col_set.keys():
		display_cols.append(int(c))
	display_cols.sort()

	var col_to_x := {}
	for i in display_cols.size():
		col_to_x[display_cols[i]] = i
	var cur_x: int = int(col_to_x.get(cur_col, 0))

	graph = Control.new()
	graph.custom_minimum_size = Vector2(maxi(1110, display_cols.size() * STEP + 20), 236)
	scroll.add_child(graph)

	for x_idx in display_cols.size():
		var col: int = display_cols[x_idx]
		var row: Array = net.rows[col]
		for lane in row.size():
			var node: Dictionary = row[lane]
			var key := "%d:%d" % [col, lane]
			var visited: bool = visited_lane.has(col) and int(visited_lane[col]) == lane
			var here: bool = visited and col == cur_col
			var possible: bool = col > cur_col and reach_dist.has(key)
			var active_edge_id: int = int(active_edge_for_key.get(key, -1))
			var active: bool = open and active_edge_id >= 0
			var locked: bool = not open and key == locked_target_key
			var is_sel: bool = active and active_edge_id == selected
			var is_boss_node: bool = bool(node.boss)
			var base_color := UI.GOLD if (visited or locked or is_sel) else (NEXT if active else (BOSS_COLOR if (possible and is_boss_node) else (FUTURE if possible else OLD)))

			for e in net.outgoing(col, lane):
				var tc: int = int(e.col)
				var tl: int = int(e.lane)
				if not col_to_x.has(tc):
					continue
				var tx: int = int(col_to_x[tc])
				var tkey := "%d:%d" % [tc, tl]
				var taken: bool = visited and col < cur_col and visited_lane.get(tc, -1) == tl and int(visited_trip.get(tc, -99)) == int(visited_trip[col]) + 1
				var is_here_active: bool = here and open
				var is_here_locked: bool = here and not open and int(e.id) == game.chosen_lane
				var live: bool = is_here_active or is_here_locked or (possible and reach_dist.has(tkey))
				var target_is_boss: bool = bool(net.rows[tc][tl].boss)
				var sel_track: bool = is_here_active and int(e.id) == selected
				var tint := UI.GOLD if (taken or sel_track or is_here_locked) else (NEXT if is_here_active else (Color("c47555") if (live and target_is_boss) else (Color("5e7f88") if live else Color("2a3c42"))))
				var p_a := _point_x(x_idx, col, lane)
				var p_b := _point_x(tx, tc, tl)
				var span := tx - x_idx > 1
				var line := _track(p_a, p_b, tint, 4.5 if sel_track else (3.5 if is_here_active else (2.6 if live else 2.0)), span)
				if is_here_active:
					tracks[int(e.id)] = line

			var marker := Button.new()
			marker.position = _point_x(x_idx, col, lane) - Vector2(82, 26)
			marker.size = Vector2(164, 52)
			if is_boss_node:
				marker.text = ("CITADELLE\n" if bool(node.final) else "BOSS\n") + _country(node)
			else:
				marker.text = _country(node) + "\n" + B.KINDS[node.kind]
			UI.button(marker, UI.icon(B.ICONS[node.kind]), 26)
			marker.add_theme_font_size_override("font_size", 13)
			var bg_col := Color("3b1e1b") if (is_boss_node and not here) else (Color("2b4744") if (here or is_sel) else Color("142f35"))
			var m_style := UI.plate(bg_col, base_color, 4)
			if is_sel or here:
				m_style.set_border_width_all(3 if is_sel else 2)
			marker.add_theme_stylebox_override("normal", m_style)
			marker.add_theme_color_override("font_color", base_color)
			var tip_head := ""
			if visited_trip.has(col) and visited:
				tip_head = "Gare %d  ·  %s" % [int(visited_trip[col]) + 1, _country(node) + " / " + B.KINDS[node.kind]]
			elif possible:
				tip_head = "%s / %s" % [_country(node), B.KINDS[node.kind]]
			else:
				tip_head = "Inaccessible  ·  %s / %s" % [_country(node), B.KINDS[node.kind]]
			if is_boss_node:
				var b_name: String = B.BOSS_NAMES[B.boss_for(node, col)]
				tip_head = ("BOSS FINAL · " if bool(node.final) else "BOSS · ") + b_name + "\n" + tip_head
			marker.tooltip_text = "%s\n%s" % [tip_head, service_text(node.kind)]
			graph.add_child(marker)
			if active and not manual_blocked:
				nodes[active_edge_id] = marker
				var captured_id := active_edge_id
				marker.gui_input.connect(func(ev: InputEvent):
					if _is_dedup_press(ev):
						marker.accept_event()
						_pick(captured_id)
				)
			else:
				marker.focus_mode = FOCUS_NONE
				marker.mouse_default_cursor_shape = CURSOR_ARROW
				if not visited and not possible:
					marker.modulate.a = 0.42

		var text := ""
		var col_is_boss: bool = bool(row[0].boss)
		var col_is_final: bool = bool(row[0].final)
		if col == 0:
			text = "DÉPART"
		elif col == cur_col:
			text = "VOUS ÊTES ICI" if open else "DÉPART ACTUEL"
		elif visited_trip.has(col):
			text = "TRAJET %d" % int(visited_trip[col])
			if col_is_boss:
				text += " • FINAL" if col_is_final else " • BOSS"
		elif col_is_boss:
			text = "CITADELLE" if col_is_final else "BOSS"
		if text != "":
			var tag_col := UI.GOLD if col == cur_col else (BOSS_COLOR if col_is_boss else UI.PAPER)
			var tag := _label(graph, text, 13, tag_col)
			tag.position = Vector2(x_idx * STEP + 6, 4)
			tag.size.x = 180

	scroll.set_deferred("scroll_horizontal", maxi(0, (cur_x - 1) * STEP))

	if open:
		status_label = _label(self, "", 13, Color("d4e2de"))
		_update_status_line()

	var options := HBoxContainer.new()
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	options.add_theme_constant_override("separation", 16)
	options.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(options)

	for e in net.outgoing(cur_col, cur_lane):
		var edge_id: int = int(e.id)
		if open or edge_id == game.chosen_lane:
			_card(options, edge_id, e, net.leg_for_id(edge_id))

	_refresh_selection_visuals()


func _update_status_line() -> void:
	if status_label == null:
		return
	if bool(game.survival_config.manual_route_disabled()):
		status_label.text = "Handicap « Au gré des rails » actif — Destinations tirées aléatoirement"
		status_label.add_theme_color_override("font_color", UI.GOLD)
		return
	if selected >= 0:
		var node: Dictionary = net.leg_for_id(selected)
		if not node.is_empty():
			status_label.text = "Destination prévue : %s · Gare %s — Cliquez de nouveau ou utilisez « Laisser le hasard décider » pour annuler" % [_country(node), B.KINDS[node.kind].to_lower()]
			status_label.add_theme_color_override("font_color", UI.GOLD)
			return
	status_label.text = "Aucune destination sélectionnée — Le bouton « Repartir » choisira aléatoirement parmi les voies accessibles"
	status_label.add_theme_color_override("font_color", Color("c9dbd7"))


func _cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps := 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		pts.append(u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3)
	return pts


func _track(a: Vector2, b: Vector2, tint: Color, width := 3.0, span := false) -> Line2D:
	var line := Line2D.new()
	if span:
		# Ligne reliant deux gares non adjacentes : passe proprement à l'extérieur des voies intermédiaires.
		var mid_y := (a.y + b.y) * 0.5
		var rail_y := 26.0 if mid_y <= 122.0 else 222.0
		var c1 := Vector2(a.x + (b.x - a.x) * 0.22, rail_y)
		var c2 := Vector2(b.x - (b.x - a.x) * 0.22, rail_y)
		line.points = _cubic_bezier(a, c1, c2, b, 18)
	else:
		var dx := (b.x - a.x) * 0.45
		line.points = _cubic_bezier(a, a + Vector2(dx, 0), b - Vector2(dx, 0), b, 14)
	line.width = width
	line.default_color = tint
	line.antialiased = true
	graph.add_child(line)
	graph.move_child(line, 0)
	return line


func _card(parent: Control, edge_id: int, edge: Dictionary, node: Dictionary) -> void:
	var card := Button.new()
	card.custom_minimum_size = Vector2(360, 290)
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND if open else CURSOR_ARROW
	UI.button(card)
	parent.add_child(card)
	cards[edge_id] = card

	var col := VBoxContainer.new()
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.position = Vector2(10, 9)
	col.size = Vector2(340, 272)
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)

	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.custom_minimum_size.y = 74
	var i: int = node.country
	image.texture = UI.crop(preload("res://world/biome_art.gd").MAPS[i >> 2], Rect2(3 + 887 * (i % 2), 75 + 443 * ((i >> 1) % 2), 881, 210))
	col.add_child(image)

	var name_row := HBoxContainer.new()
	name_row.mouse_filter = MOUSE_FILTER_IGNORE
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 8)
	col.add_child(name_row)

	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = UI.icon(B.ICONS[node.kind])
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(24, 24)
	name_row.add_child(icon)

	_label(name_row, _country(node) + "   •   " + B.KINDS[node.kind], 17, UI.GOLD)

	_label(col, "%d s   •   %s   •   Menace ×%.2f" % [node.duration, B.RISK[node.risk], node.threat], 15, UI.PAPER)

	var climate: String = B.WEATHER[node.weather]
	if node.weather != "":
		var depth_for_node: int = int(node.get("depth", net.path.size()))
		climate += " ×%.2f" % B.severity(depth_for_node, net.level)
	_label(col, climate + "   •   " + str(game.EVENT_NAMES.get(node.event, "Sans aléa")), 14, Color("dce7e4"))

	var est: Dictionary = game.estimate_trip_production(node)
	var rate: float = float(est["rate"])
	var theoretical: int = int(est["theoretical"])
	var available: int = int(est["available"])
	var storable: int = int(est["storable"])
	if available <= 0:
		_label(col, "Production ×%.2f   •  0 stockable (plein)" % rate, 15, Color("ffab6b"))
	elif storable < theoretical:
		_label(col, "Production ×%.2f   ≈ %d stockable (théor. %d)" % [rate, storable, theoretical], 14, Color("ffd28a"))
	else:
		_label(col, "Production ×%.2f   ≈ %d unités" % [rate, theoretical], 15, NEXT if rate >= 1 else Color("ffac8c"))
	_label(col, "Vente ×%.2f" % node.sale, 15, UI.PAPER)
	_label(col, service_text(node.kind), 14, UI.GOLD)

	if bool(node.boss):
		var warning: String = ("DERNIER COMBAT • " if node.final else "BOSS • ") + B.BOSS_NAMES[B.boss_for(node, net.path.size())]
		var boss_lbl := _label(col, warning, 14, Color("ffb38e"))
		boss_lbl.add_theme_stylebox_override("normal", UI.plate(Color("45221e"), Color("e07b55"), 4))
	else:
		var preview := _compute_next_links_preview(int(edge.col), int(edge.lane))
		if preview != "":
			var p_lbl := _label(col, preview, 12, Color("a9c4c8"))
			p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Petite coche dorée en haut à droite lorsque la carte est sélectionnée.
	var check := Label.new()
	check.text = "✓"
	check.position = Vector2(318, 12)
	check.size = Vector2(28, 28)
	check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	check.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	check.add_theme_font_size_override("font_size", 17)
	check.add_theme_color_override("font_color", UI.STEEL)
	var check_style := StyleBoxFlat.new()
	check_style.bg_color = UI.GOLD
	check_style.set_corner_radius_all(14)
	check_style.border_color = Color("fff0c2")
	check_style.set_border_width_all(1)
	check.add_theme_stylebox_override("normal", check_style)
	check.mouse_filter = MOUSE_FILTER_IGNORE
	check.visible = false
	card.add_child(check)
	check_badges[edge_id] = check

	if open and not bool(game.survival_config.manual_route_disabled()):
		card.gui_input.connect(func(ev: InputEvent):
			if _is_dedup_press(ev):
				card.accept_event()
				_pick(edge_id)
		)


func _clear_selection() -> void:
	if not open or bool(game.survival_config.manual_route_disabled()):
		return
	if selected == -1:
		return
	selected = -1
	game.sound_manager.play_effect("game_effect_variant_1.wav", -13.0)
	_refresh_selection_visuals()
	destination_selected.emit(-1)


func _pick(edge_id: int) -> void:
	if not open or not (edge_id in cards) or bool(game.survival_config.manual_route_disabled()):
		return
	# Cliquer à nouveau sur la destination sélectionnée la désélectionne (retour aléatoire).
	if selected == edge_id:
		_clear_selection()
		return
	selected = edge_id
	game.sound_manager.play_effect("game_effect_variant_1.wav", -11.0)
	_refresh_selection_visuals()
	destination_selected.emit(edge_id)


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


func _refresh_selection_visuals() -> void:
	for k in cards:
		var is_sel: bool = open and k == selected
		var border := UI.GOLD if is_sel else (UI.GOLD if (not open and k == game.chosen_lane) else OLD)
		var bg := Color("24474a") if is_sel else Color("18363b")
		for state in ["normal", "focus", "hover", "pressed"]:
			var style := UI.plate(bg, border if state == "normal" or is_sel else NEXT, 5)
			style.set_border_width_all(3 if is_sel else 1)
			cards[k].add_theme_stylebox_override(state, style)
		if check_badges.has(k):
			check_badges[k].visible = is_sel or (not open and k == game.chosen_lane)
	for k in nodes:
		var n_sel: bool = open and k == selected
		var col := UI.GOLD if n_sel else NEXT
		var ns := UI.plate(Color("2b4744") if n_sel else Color("142f35"), col, 4)
		ns.set_border_width_all(3 if n_sel else 1)
		nodes[k].add_theme_stylebox_override("normal", ns)
		nodes[k].add_theme_color_override("font_color", col)
	for k in tracks:
		var t_sel: bool = open and k == selected
		tracks[k].default_color = UI.GOLD if t_sel else NEXT
		tracks[k].width = 4.5 if t_sel else 3.5
	if is_instance_valid(random_button):
		UI.button(random_button, null, 14, selected == -1)
	_update_status_line()
