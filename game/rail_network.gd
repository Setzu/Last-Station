extends RefCounted

const Events = preload("res://game/event_rules.gd")
const B = preload("res://core/balance.gd")
const CAMPAIGN_BOSSES := CampaignProgress.CAMPAIGN_SECTORS # Sept rencontres distinctes, puis la Citadelle.
const SECTOR_COLS := 6 # Colonnes internes par secteur (c = 1..5 branches + c = 6 boss obligatoire)

# Paramètres centralisés de génération du DAG de campagne (faciles à équilibrer).
const TOPOLOGY_COUNTS := [
	[2, 3, 2, 2, 2], # 0 : Vallée principale + ligne parallèle directe (5 ou 6 trajets)
	[2, 2, 3, 2, 2], # 1 : Bifurcation à deux embranchements + nœud central (4 à 6 trajets)
	[3, 2, 3, 2, 2], # 2 : Grand échangeur + ligne panoramique (5 ou 6 trajets)
	[2, 2, 2, 2, 2], # 3 : Double corridor avec jonction centrale (4 ou 5 trajets)
]
const RISK_POOLS_2_STD := [[0, 1], [0, 2], [1, 2], [1, 1], [1, 2]]
const RISK_POOLS_2_HARD := [[1, 2], [1, 1], [1, 2], [2, 2]]
const RISK_POOLS_3_STD := [[0, 1, 2], [1, 1, 2], [0, 2, 2], [1, 2, 2]]
const RISK_POOLS_3_HARD := [[1, 1, 2], [1, 2, 2], [1, 1, 2], [0, 2, 2]]
const LATE_SECTOR_START := 2

var mode := B.CAMPAIGN
var level := 1
var network_seed := 0
var weather_odds_mult := 1.0
var rows: Array = []
var path: Array = [0]
var path_cols: Array = [0]


func setup(value: int, game_mode: String, difficulty: int, weather_mult := 1.0) -> void:
	network_seed = value
	mode = game_mode
	level = difficulty
	weather_odds_mult = maxf(0.0, weather_mult)
	var root_node := {
		"country": 0, "kind": 0, "sale": 1.0, "links": [],
		"boss": false, "final": false, "depth": 0, "boss_index": -1,
	}
	if mode == B.CAMPAIGN:
		root_node["edges"] = []
	rows = [[root_node]]
	path = [0]
	path_cols = [0]
	extend()


func is_flexible_campaign() -> bool:
	return mode == B.CAMPAIGN and not rows.is_empty() and rows[0][0].has("edges")


func current_col() -> int:
	if not path_cols.is_empty():
		return int(path_cols.back())
	return maxi(0, path.size() - 1)


func extend() -> void:
	if mode == B.CAMPAIGN:
		if rows.size() <= 1:
			_build_campaign()
		return
	var horizon := path.size() + B.FORECAST
	while rows.size() <= horizon:
		var n := rows.size()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d/%d" % [network_seed, n])
		var boss := n % B.BOSS_INTERVAL == 0
		var count := 1 if boss else (3 if n == 1 or rng.randf() < 0.63 else 2)
		var offset := rng.randi_range(0, 5)
		var region := rng.randi_range(0, 6)
		var reverse := rng.randf() < 0.5
		var row := []
		for i in count:
			var risk := (1 if boss else (i * 2 if count == 2 else i))
			if reverse:
				risk = 2 - risk
			var boss_index := n / B.BOSS_INTERVAL - 1 if boss else -1
			row.append(_destination(rng, n, (region + i * 3) % 7, (offset + i * 2) % 6, risk, boss, false, boss_index))
		var prev: Array = rows.back()
		for lane in prev.size():
			var links := []
			for j in count:
				if prev.size() == 1 or count == 1:
					links.append(j)
				elif count == 3 and (j in [lane, lane + 1] if prev.size() == 2 else absi(lane - j) <= 1):
					links.append(j)
				elif count == 2 and (prev.size() == 2 or lane == 1 or j == lane / 2):
					links.append(j)
			prev[lane].links = links
		rows.append(row)


func _build_campaign() -> void:
	# 8 secteurs fermés chacun par un boss obligatoire (colonnes 6, 12, ..., 48).
	# Chaque secteur génère un véritable réseau de branches interconnectées
	# de longueurs naturellement variables, sans raccourci, détour ni voie express.
	var prev_had_prudent := false
	for s in range(CAMPAIGN_BOSSES):
		var base_col := s * SECTOR_COLS
		var base_depth := s * B.BOSS_INTERVAL
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d/sector/%d" % [network_seed, s])
		var topology := rng.randi_range(0, 3)
		var flip := rng.randf() < 0.5

		var counts: Array = TOPOLOGY_COUNTS[topology]

		for step in range(1, SECTOR_COLS):
			var depth := CampaignProgress.depth_for_sector_step(s, step, SECTOR_COLS, false)
			var built := _make_branch_row(rng, depth, int(counts[step - 1]), prev_had_prudent, s)
			rows.append(built["row"])
			prev_had_prudent = bool(built["has_prudent"])

		# c = 6 : Boss obligatoire du secteur (La Citadelle sur s == 7).
		var boss_depth := CampaignProgress.depth_for_sector_step(s, SECTOR_COLS, SECTOR_COLS, true)
		var is_final := (s == CAMPAIGN_BOSSES - 1)
		var boss_country := rng.randi_range(0, 6)
		var boss_kind := rng.randi_range(0, 5)
		rows.append([_destination(rng, boss_depth, boss_country, boss_kind, 1, true, is_final, s)])
		prev_had_prudent = false

		# Câblage naturel des branches (toutes convergent vers le boss de fin de secteur).
		_connect_all(base_col, base_col + 1)
		match topology:
			0:
				# Vallée principale (6 trajets) + ligne parallèle directe passant de c2 à c4 (5 trajets).
				_connect_adjacent(base_col + 1, base_col + 2)
				_connect_adjacent(base_col + 2, base_col + 3)
				_connect_adjacent(base_col + 3, base_col + 4)
				_connect_adjacent(base_col + 4, base_col + 5)
				if not flip:
					_add_edge(base_col + 2, 0, base_col + 4, 0)
				else:
					_add_edge(base_col + 2, 2, base_col + 4, 1)
			1:
				# Bifurcation à deux embranchements + nœud central (4 à 6 trajets).
				_connect_adjacent(base_col + 1, base_col + 2)
				_connect_adjacent(base_col + 2, base_col + 3)
				_connect_adjacent(base_col + 3, base_col + 4)
				_connect_adjacent(base_col + 4, base_col + 5)
				if not flip:
					_add_edge(base_col + 1, 0, base_col + 3, 0)
					_add_edge(base_col + 3, 0, base_col + 5, 0)
					_add_edge(base_col + 2, 1, base_col + 4, 1)
				else:
					_add_edge(base_col + 1, 1, base_col + 3, 2)
					_add_edge(base_col + 3, 2, base_col + 5, 1)
					_add_edge(base_col + 2, 0, base_col + 4, 0)
			2:
				# Grand échangeur (5 ou 6 trajets) avec embranchement panoramique en c1 -> c3.
				_connect_adjacent(base_col + 1, base_col + 2)
				_connect_adjacent(base_col + 2, base_col + 3)
				_connect_adjacent(base_col + 3, base_col + 4)
				_connect_adjacent(base_col + 4, base_col + 5)
				if not flip:
					_add_edge(base_col + 1, 2, base_col + 3, 2)
				else:
					_add_edge(base_col + 1, 0, base_col + 3, 0)
			3:
				# Double corridor avec jonction centrale (4 ou 5 trajets).
				if not flip:
					_set_edges(base_col + 1, 0, [
						{"col": base_col + 2, "lane": 0},
						{"col": base_col + 3, "lane": 0},
					])
					_set_edges(base_col + 1, 1, [
						{"col": base_col + 2, "lane": 1},
						{"col": base_col + 3, "lane": 1},
					])
					_set_edges(base_col + 2, 0, [
						{"col": base_col + 4, "lane": 0},
						{"col": base_col + 3, "lane": 0},
					])
					_set_edges(base_col + 2, 1, [
						{"col": base_col + 3, "lane": 1},
						{"col": base_col + 4, "lane": 1},
					])
					_set_edges(base_col + 3, 0, [
						{"col": base_col + 4, "lane": 0},
						{"col": base_col + 5, "lane": 0},
					])
					_set_edges(base_col + 3, 1, [
						{"col": base_col + 4, "lane": 1},
						{"col": base_col + 5, "lane": 1},
					])
					_connect_adjacent(base_col + 4, base_col + 5)
				else:
					_set_edges(base_col + 1, 0, [
						{"col": base_col + 2, "lane": 0},
						{"col": base_col + 3, "lane": 0},
					])
					_set_edges(base_col + 1, 1, [
						{"col": base_col + 2, "lane": 1},
						{"col": base_col + 3, "lane": 1},
					])
					_set_edges(base_col + 2, 0, [
						{"col": base_col + 3, "lane": 0},
						{"col": base_col + 4, "lane": 0},
					])
					_set_edges(base_col + 2, 1, [
						{"col": base_col + 4, "lane": 1},
						{"col": base_col + 3, "lane": 1},
					])
					_set_edges(base_col + 3, 0, [
						{"col": base_col + 5, "lane": 0},
						{"col": base_col + 4, "lane": 0},
					])
					_set_edges(base_col + 3, 1, [
						{"col": base_col + 4, "lane": 1},
						{"col": base_col + 5, "lane": 1},
					])
					_connect_adjacent(base_col + 4, base_col + 5)

		# Toutes les branches du secteur convergent obligatoirement vers le boss en c = 6.
		_connect_all(base_col + 5, base_col + 6)
		_sort_sector_edges(base_col, base_col + SECTOR_COLS)


func _make_branch_row(rng: RandomNumberGenerator, depth: int, count: int, prev_had_prudent: bool, sector_index: int) -> Dictionary:
	var offset := rng.randi_range(0, 5)
	var region := rng.randi_range(0, 6)
	var risks: Array[int] = _pick_risk_profile(rng, count, prev_had_prudent, sector_index)
	# Mélanger l'ordre vertical pour éviter tout schéma prévisible.
	for i in range(risks.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := risks[i]
		risks[i] = risks[j]
		risks[j] = tmp
	var row := []
	var has_prudent := false
	for i in count:
		var r: int = risks[i]
		if r == 0:
			has_prudent = true
		var country := (region + i * 2 + rng.randi_range(0, 1)) % B.COUNTRIES.size()
		# Éviter les doublons de pays sur la même colonne lorsque c'est possible.
		while _row_has_country(row, country) and row.size() < B.COUNTRIES.size():
			country = (country + 1) % B.COUNTRIES.size()
		var kind := (offset + i * 2 + rng.randi_range(0, 1)) % B.KINDS.size()
		row.append(_destination(rng, depth, country, kind, r, false, false, -1))
	return {"row": row, "has_prudent": has_prudent}


func _pick_risk_profile(rng: RandomNumberGenerator, count: int, prev_had_prudent: bool, sector_index: int) -> Array[int]:
	# Empêche de pouvoir enchaîner systématiquement des trajets Prudent tout au long de la campagne.
	var late := sector_index >= LATE_SECTOR_START
	if count == 1:
		var roll := rng.randf()
		if prev_had_prudent or late:
			return [1] if roll < 0.6 else [2]
		return [0] if roll < 0.25 else ([1] if roll < 0.75 else [2])
	if count == 2:
		var pool_2: Array = RISK_POOLS_2_HARD if prev_had_prudent else RISK_POOLS_2_STD
		var pick: Array = pool_2[rng.randi_range(0, pool_2.size() - 1)]
		if prev_had_prudent and not late and int(pick[0]) == 2 and int(pick[1]) == 2:
			return [1, 2]
		return [int(pick[0]), int(pick[1])]
	var pool_3: Array = RISK_POOLS_3_HARD if prev_had_prudent else RISK_POOLS_3_STD
	var mp: Array = pool_3[rng.randi_range(0, pool_3.size() - 1)]
	return [int(mp[0]), int(mp[1]), int(mp[2])]


func _row_has_country(row: Array, country: int) -> bool:
	for node in row:
		if int(node.country) == country:
			return true
	return false


func _set_edges(col: int, lane: int, edge_list: Array) -> void:
	var node: Dictionary = rows[col][lane]
	node["edges"] = edge_list
	var ids := []
	for i in edge_list.size():
		ids.append(i)
	node["links"] = ids


func _add_edge(from_col: int, from_lane: int, to_col: int, to_lane: int) -> void:
	var node: Dictionary = rows[from_col][from_lane]
	var edge_list: Array = node.get("edges", []).duplicate()
	for e in edge_list:
		if int(e.col) == to_col and int(e.lane) == to_lane:
			return
	edge_list.append({"col": to_col, "lane": to_lane})
	_set_edges(from_col, from_lane, edge_list)


func _sort_sector_edges(start_col: int, end_col: int) -> void:
	for col in range(start_col, end_col):
		for lane in rows[col].size():
			var node: Dictionary = rows[col][lane]
			var edge_list: Array = node.get("edges", []).duplicate()
			edge_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a.col) != int(b.col):
					return int(a.col) < int(b.col)
				return int(a.lane) < int(b.lane)
			)
			_set_edges(col, lane, edge_list)


func _connect_all(from_col: int, to_col: int) -> void:
	var to_count: int = rows[to_col].size()
	for lane in rows[from_col].size():
		var edge_list := []
		for j in to_count:
			edge_list.append({"col": to_col, "lane": j})
		_set_edges(from_col, lane, edge_list)


func _connect_adjacent(from_col: int, to_col: int) -> void:
	var from_count: int = rows[from_col].size()
	var to_count: int = rows[to_col].size()
	for lane in from_count:
		var edge_list := []
		for j in to_count:
			if from_count == 1 or to_count == 1:
				edge_list.append({"col": to_col, "lane": j})
			elif to_count == 3 and (j in [lane, lane + 1] if from_count == 2 else absi(lane - j) <= 1):
				edge_list.append({"col": to_col, "lane": j})
			elif to_count == 2 and (from_count == 2 or lane == 1 or j == lane / 2):
				edge_list.append({"col": to_col, "lane": j})
		_set_edges(from_col, lane, edge_list)


func _destination(rng: RandomNumberGenerator, depth: int, country: int, kind: int, risk: int, boss: bool, final_flag := false, boss_idx := -1) -> Dictionary:
	var final := final_flag if mode == B.CAMPAIGN else false
	var node := {
		"country": country, "kind": kind, "risk": risk, "weather": "", "event": "",
		"sale": B.SALE[risk] * B.SERVICES[kind].get("sale", 1.0),
		"threat": B.THREAT[risk], "boss": boss, "final": final, "links": [],
		"depth": depth, "boss_index": boss_idx,
	}
	if mode == B.CAMPAIGN:
		node["edges"] = []
	if not final:
		node["event_ticket"] = Events.draw(rng, depth, _weather_odds(node), B.CLIMATE[country], boss, country)
		_apply_events(node, depth)
		if mode == B.SURVIVAL:
			node.erase("event_ticket")
	else:
		_update_metrics(node)
	return node


func _weather_odds(node: Dictionary) -> float:
	return minf(1.0, B.ODDS[node.risk] * minf(1.35, 1.0 + node.depth * 0.008) * weather_odds_mult)


func _apply_events(node: Dictionary, trip: int) -> void:
	if node.has("event_ticket"):
		var effects := Events.select(trip, node.event_ticket, _weather_odds(node), B.CLIMATE[node.country], node.boss)
		node.weather = effects[0]
		node.event = effects[1]
	elif not node.final:
		# Offres des anciennes sauvegardes : ne jamais relancer le tirage.
		var effects := []
		for key in [node.weather, node.event]:
			if key != "":
				effects.append(key)
		if Events.eligible(trip, effects):
			return
		node.event = ""
		if not node.has("depth"):
			node.depth = trip
		if trip < Events.FIRST_TRIP:
			node.weather = ""
	else:
		return
	_update_metrics(node)


func _update_metrics(node: Dictionary) -> void:
	var depth: int = node.depth
	var country: int = node.country
	var risk: int = node.risk
	var kind: int = node.kind
	var final: bool = node.final
	var weather: String = node.weather
	var event: String = node.event
	var duration := float(B.duration(depth))
	if not final:
		duration += B.EXTRA_TIME[country]
		if event == "breakdown":
			duration *= B.BREAKDOWN
		if weather == "snowstorm":
			duration *= B.SNOW_TIME
	if mode == B.SURVIVAL:
		duration = minf(B.LIMIT, duration)
	var output: float = B.OUTPUT[risk] * B.SERVICES[kind].get("output", 1.0)
	if weather == "snowstorm":
		output *= 1.0 - B.SNOW_LOSS
	node.duration = roundi(duration)
	node.output = output



func here() -> Dictionary:
	return rows[current_col()][int(path.back())]


func current_sector() -> int:
	return CampaignProgress.sector_index_for_col(current_col(), SECTOR_COLS) if mode == B.CAMPAIGN else 0


func bosses_defeated_before_here() -> int:
	return CampaignProgress.bosses_before_col(current_col(), SECTOR_COLS) if mode == B.CAMPAIGN else int((path.size() - 1) / B.BOSS_INTERVAL)


func local_sector_progress() -> float:
	return CampaignProgress.local_progress_for_col(current_col(), SECTOR_COLS) if mode == B.CAMPAIGN else 0.0


func current_progress_depth() -> int:
	return CampaignProgress.current_depth(self)


func current_unlock_rank() -> int:
	return CampaignProgress.unlock_rank(self)


func outgoing(col: int, lane: int) -> Array:
	var node: Dictionary = rows[col][lane]
	var result := []
	if is_flexible_campaign() and node.has("edges") and node.edges is Array:
		for i in node.edges.size():
			var e: Dictionary = node.edges[i]
			result.append({
				"id": i,
				"col": int(e.col),
				"lane": int(e.lane),
			})
		return result
	for target_lane in node.links:
		result.append({
			"id": int(target_lane),
			"col": col + 1,
			"lane": int(target_lane),
		})
	return result


func edge_for_id(col: int, lane: int, edge_id: int) -> Dictionary:
	for e in outgoing(col, lane):
		if int(e.id) == edge_id:
			return e
	return {}


func leg_for_id(edge_id: int) -> Dictionary:
	var edge := edge_for_id(current_col(), int(path.back()), edge_id)
	if edge.is_empty():
		return {}
	var leg := (rows[int(edge.col)][int(edge.lane)] as Dictionary).duplicate(true)
	_apply_events(leg, path.size())
	leg.erase("event_ticket")
	return leg


func choices() -> Array:
	var result := []
	for e in outgoing(current_col(), int(path.back())):
		result.append(leg_for_id(int(e.id)))
	return result


func visit(edge_id: int) -> bool:
	var edge := edge_for_id(current_col(), int(path.back()), edge_id)
	if edge.is_empty():
		return false
	var destination: Dictionary = rows[int(edge.col)][int(edge.lane)]
	_apply_events(destination, path.size())
	destination.erase("event_ticket")
	path.append(int(edge.lane))
	path_cols.append(int(edge.col))
	extend()
	return true


func visited_nodes() -> Array:
	var result := []
	for i in path.size():
		var col := int(path_cols[i]) if i < path_cols.size() else i
		result.append(rows[col][int(path[i])])
	return result


func next_is_final() -> bool:
	var outs := outgoing(current_col(), int(path.back()))
	if outs.is_empty():
		return false
	for e in outs:
		if not bool(rows[int(e.col)][int(e.lane)].final):
			return false
	return true


func next_is_boss() -> bool:
	var outs := outgoing(current_col(), int(path.back()))
	if outs.is_empty():
		return false
	for e in outs:
		if not bool(rows[int(e.col)][int(e.lane)].boss):
			return false
	return true


## Calcule l'ensemble des nœuds atteignables depuis la position courante en 1..max_steps trajets.
## Renvoie un dictionnaire "col:lane" -> nombre minimal de trajets pour l'atteindre.
func visible_reach(max_steps := B.FORECAST) -> Dictionary:
	var dist := {}
	var queue := [{"col": current_col(), "lane": int(path.back()), "d": 0}]
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front()
		var d: int = int(cur.d)
		if d >= max_steps:
			continue
		for e in outgoing(int(cur.col), int(cur.lane)):
			var key := "%d:%d" % [int(e.col), int(e.lane)]
			var nd := d + 1
			if not dist.has(key) or nd < int(dist[key]):
				dist[key] = nd
				queue.append({"col": int(e.col), "lane": int(e.lane), "d": nd})
	return dist


## Indique si un boss se trouve dans l'horizon visible de la carte (1..max_steps trajets).
func visible_boss_horizon(max_steps := B.FORECAST) -> Dictionary:
	var min_d := 999
	var max_d := 0
	var has_final := false
	var boss_idx := -1
	var queue := [{"col": current_col(), "lane": int(path.back()), "d": 0}]
	var seen_states := {}
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front()
		var d: int = int(cur.d)
		if d >= max_steps:
			continue
		for e in outgoing(int(cur.col), int(cur.lane)):
			var tc: int = int(e.col)
			var tl: int = int(e.lane)
			var nd := d + 1
			var node: Dictionary = rows[tc][tl]
			if bool(node.boss):
				min_d = mini(min_d, nd)
				max_d = maxi(max_d, nd)
				if bool(node.final):
					has_final = true
				if boss_idx < 0:
					boss_idx = int(node.get("boss_index", (tc / B.BOSS_INTERVAL) - 1))
			else:
				var state_key := "%d:%d:%d" % [tc, tl, nd]
				if not seen_states.has(state_key):
					seen_states[state_key] = true
					queue.append({"col": tc, "lane": tl, "d": nd})
	if min_d <= max_steps:
		return {"found": true, "min_steps": min_d, "max_steps": max_d, "final": has_final, "boss_index": boss_idx}
	return {"found": false, "min_steps": 0, "max_steps": 0, "final": false, "boss_index": -1}


func snapshot() -> Dictionary:
	return {
		"seed": network_seed,
		"mode": mode,
		"level": level,
		"weather_odds_mult": weather_odds_mult,
		"rows": rows,
		"path": path,
		"path_cols": path_cols,
	}


static func _index(value: Variant, count: int) -> bool:
	return (value is float or value is int) and value == int(value) and value >= 0 and value < count


static func _valid_ticket(node: Dictionary) -> bool:
	if not node.has("event_ticket"):
		return true
	var ticket = node.event_ticket
	return (ticket is Array and ticket.size() == 3
		and (ticket[0] == "" or ticket[0] in B.CLIMATE)
		and (ticket[1] == "" or ticket[1] in B.EVENTS)
		and _index(ticket[2], Events.ROLL_SCALE + 1)
		and node.has("depth") and node.has("risk") and _index(node.risk, B.ODDS.size()))


static func valid(data: Dictionary) -> bool:
	if not data.has_all(["mode", "level", "seed", "rows", "path"]) or data.mode not in [B.CAMPAIGN, B.SURVIVAL]:
		return false
	if not _index(data.level, 3) or not data.rows is Array or not data.path is Array or data.path.is_empty():
		return false
	var flexible: bool = data.mode == B.CAMPAIGN and data.rows.size() > 0 and data.rows[0] is Array and data.rows[0].size() > 0 and data.rows[0][0] is Dictionary and data.rows[0][0].has("edges")
	if flexible:
		return _valid_flexible_campaign(data)
	if data.rows.size() <= data.path.size() or (data.mode == B.CAMPAIGN and data.rows.size() != B.LENGTH + 1):
		return false
	for step in data.rows.size():
		var row = data.rows[step]
		if not row is Array or row.size() not in [1, 2, 3]:
			return false
		for node in row:
			if not node is Dictionary or not _valid_ticket(node) or not node.has_all(["links", "kind", "country", "sale", "boss", "final"]):
				return false
			if not node.links is Array or not _index(node.kind, B.KINDS.size()) or not _index(node.country, B.COUNTRIES.size()):
				return false
			if node.boss != (step > 0 and step % B.BOSS_INTERVAL == 0) or node.final != (step == B.LENGTH and data.mode == B.CAMPAIGN):
				return false
			if step > 0 and not node.has_all(["duration", "weather", "event", "output", "threat", "risk"]):
				return false
			if node.links.is_empty() != (step == data.rows.size() - 1):
				return false
			for lane in node.links:
				if not data.rows[step + 1] is Array or not _index(lane, data.rows[step + 1].size()):
					return false
		if step < data.path.size():
			var at = data.path[step]
			if not _index(at, row.size()) or (step > 0 and at not in data.rows[step - 1][int(data.path[step - 1])].links):
				return false
	return true


static func _valid_flexible_campaign(data: Dictionary) -> bool:
	var expected_rows := CAMPAIGN_BOSSES * SECTOR_COLS + 1
	var rows_arr: Array = data.rows
	var path_arr: Array = data.path
	if rows_arr.size() != expected_rows:
		return false
	var pcols_raw: Variant = data.get("path_cols", [])
	if not (pcols_raw is Array):
		return false
	var pcols: Array = pcols_raw
	if pcols.size() != path_arr.size():
		return false
	for col in range(rows_arr.size()):
		var row = rows_arr[col]
		if not row is Array or row.size() not in [1, 2, 3]:
			return false
		var is_boss_col: bool = col > 0 and col % SECTOR_COLS == 0
		var is_final_col: bool = col == expected_rows - 1
		if is_boss_col and row.size() != 1:
			return false
		var next_boss_col: int = ((col / SECTOR_COLS) + 1) * SECTOR_COLS
		for node in row:
			if not node is Dictionary or not _valid_ticket(node) or not node.has_all(["links", "edges", "kind", "country", "sale", "boss", "final"]):
				return false
			if not node.links is Array or not node.edges is Array or node.links.size() != node.edges.size():
				return false
			if not _index(node.kind, B.KINDS.size()) or not _index(node.country, B.COUNTRIES.size()):
				return false
			if bool(node.boss) != is_boss_col or bool(node.final) != is_final_col:
				return false
			if col > 0 and not node.has_all(["duration", "weather", "event", "output", "threat", "risk"]):
				return false
			if node.edges.is_empty() != is_final_col:
				return false
			for e in node.edges:
				if not e is Dictionary or not e.has_all(["col", "lane"]):
					return false
				if not _index(e.col, expected_rows):
					return false
				var tc := int(e.col)
				# Impossible de reculer ni de sauter par-dessus un boss obligatoire.
				if tc <= col or tc > next_boss_col:
					return false
				if not _index(e.lane, rows_arr[tc].size()):
					return false
	for i in range(path_arr.size()):
		if not _index(pcols[i], expected_rows):
			return false
		var c := int(pcols[i])
		var l: Variant = path_arr[i]
		if not _index(l, rows_arr[c].size()):
			return false
		if i == 0 and (c != 0 or int(l) != 0):
			return false
		if i > 0:
			var prev_c := int(pcols[i - 1])
			var prev_l := int(path_arr[i - 1])
			var matched := false
			for e in rows_arr[prev_c][prev_l].edges:
				if int(e.col) == c and int(e.lane) == int(l):
					matched = true
					break
			if not matched:
				return false
	return true


func restore(data: Dictionary) -> void:
	network_seed = int(data.seed)
	mode = data.mode
	level = int(data.level)
	weather_odds_mult = maxf(0.0, float(data.get("weather_odds_mult", 1.0)))
	rows = data.rows
	path = data.path
	# Les nombres JSON sont relus en flottants ; les anciens champs express/detour sont ignorés proprement.
	for col in rows.size():
		for node in rows[col]:
			if node.has("event_ticket"):
				node.event_ticket[2] = int(node.event_ticket[2])
			node.erase("detour")
			node.erase("express")
			if mode == B.CAMPAIGN and col > 0 and not node.has("depth"):
				var s := col / SECTOR_COLS
				var local_step := col % SECTOR_COLS
				var is_b := bool(node.get("boss", false))
				node["depth"] = CampaignProgress.depth_for_sector_step(s, SECTOR_COLS if is_b else local_step, SECTOR_COLS, is_b)
			for field in ["country", "kind", "risk", "duration", "depth", "boss_index"]:
				if node.has(field):
					node[field] = int(node[field])
			node.links = node.links.map(func(v): return int(v))
			if node.has("edges") and node.edges is Array:
				for e in node.edges:
					e["col"] = int(e["col"])
					e["lane"] = int(e["lane"])
					e.erase("express")
	path = path.map(func(v): return int(v))
	if data.has("path_cols") and data.path_cols is Array and data.path_cols.size() == path.size():
		path_cols = data.path_cols.map(func(v): return int(v))
	else:
		path_cols = []
		for i in path.size():
			path_cols.append(i)


func migrate(history: Dictionary, station: int, region: String) -> void:
	# Les anciennes parties n'avaient pas de fin. Conserver leurs pays.
	setup(hash(JSON.stringify(history) + region + str(station)), B.SURVIVAL, level)
	for i in station:
		if i > 0:
			visit(int(here().links[0]))
		var country: String = history.get(str(i + 1), region)
		here().country = maxi(0, B.COUNTRIES.find(country))
		here().kind = 0
		here().sale = 1.0
