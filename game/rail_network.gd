extends RefCounted

const Events = preload("res://game/event_rules.gd")
const B = preload("res://core/balance.gd")
const CAMPAIGN_BOSSES := CampaignProgress.CAMPAIGN_SECTORS # Sept rencontres distinctes, puis la Citadelle.
const SECTOR_COLS := 6 # Colonnes internes par secteur (c = 1..5 étapes de lignes + c = 6 boss obligatoire)

const LINE_NAMES := {
	"short": ["Voie Express", "Ligne de Front", "Percée Directe", "Corridor d'Assaut"],
	"medium": ["Route Marchande", "Axe Industriel", "Ligne Impériale", "Voie Centrale"],
	"long": ["Grand Détour", "Boucle Panoramique", "Voie des Ateliers", "Chemin de Crête"],
}

# Profils de risques par archétype de ligne (jamais 100 % Prudent).
const SHORT_RISK_PROFILES := [
	[1, 2, 2],
	[1, 1, 2],
	[2, 1, 2],
	[0, 2, 2],
]
const MEDIUM_RISK_PROFILES := [
	[0, 1, 1, 2],
	[1, 1, 2, 1],
	[0, 1, 2, 1],
	[1, 0, 1, 2],
]
const LONG_RISK_PROFILES := [
	[0, 1, 0, 1, 2],
	[0, 1, 1, 1, 2],
	[1, 0, 1, 2, 1],
	[0, 1, 2, 0, 1],
]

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
		"country": 0, "kind": 0, "sale": 1.0, "links": [], "edges": [],
		"boss": false, "final": false, "depth": 0, "boss_index": -1,
	}
	rows = [[root_node]]
	path = [0]
	path_cols = [0]
	extend()


func is_corridor_network() -> bool:
	return not rows.is_empty() and rows[0] is Array and not rows[0].is_empty() and rows[0][0] is Dictionary and rows[0][0].has("edges")


func is_flexible_campaign() -> bool:
	return mode == B.CAMPAIGN and is_corridor_network()


func current_col() -> int:
	if not path_cols.is_empty():
		return int(path_cols.back())
	return maxi(0, path.size() - 1)


func is_at_junction() -> bool:
	return outgoing(current_col(), int(path.back())).size() > 1


func extend() -> void:
	if mode == B.CAMPAIGN:
		if rows.size() <= 1:
			_build_campaign()
		return
	if not is_corridor_network():
		_extend_legacy_survival()
		return
	# En mode Survie, génère toujours au moins le secteur courant et le suivant.
	var cur_sector := current_col() / SECTOR_COLS
	var target_sectors := cur_sector + 2
	var built_sectors := (rows.size() - 1) / SECTOR_COLS
	while built_sectors < target_sectors:
		_append_sector(built_sectors, false)
		built_sectors += 1


func _extend_legacy_survival() -> void:
	# Compatibilité avec d'éventuelles anciennes sauvegardes Survie sans arêtes `edges`.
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
			var dest := _destination(rng, n, (region + i * 3) % 7, (offset + i * 2) % 6, risk, boss, false, boss_index)
			dest.erase("edges")
			row.append(dest)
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
	# Chaque carrefour propose 2 ou 3 lignes complètes indépendantes (de 3 à 5 trajets chacune)
	# qui convergent toutes vers le boss en bout de secteur.
	for s in range(CAMPAIGN_BOSSES):
		_append_sector(s, true)


func _append_sector(s: int, is_campaign: bool) -> void:
	var base_col := s * SECTOR_COLS
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d/corridor/%s/%d" % [network_seed, mode, s])

	# 2 ou 3 directions au carrefour (toujours 3 au tout premier carrefour).
	var line_count := 3 if (s == 0 or rng.randf() < 0.72) else 2
	var lengths: Array = [3, 4, 5] if line_count == 3 else ([3, 5] if rng.randf() < 0.5 else [4, 5])
	# Mélange l'ordre vertical des lignes pour éviter tout schéma figé.
	for i in range(lengths.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = int(lengths[i])
		lengths[i] = int(lengths[j])
		lengths[j] = tmp

	# Prépare les 5 colonnes d'étapes du secteur (toutes non vides car max(lengths) == 5).
	for _step in range(1, SECTOR_COLS):
		rows.append([])

	# Colonne c = 6 : Boss hors des lignes (La Citadelle sur s == 7 en Campagne).
	var is_final := is_campaign and (s == CAMPAIGN_BOSSES - 1)
	var boss_depth := CampaignProgress.depth_for_sector_step(s, SECTOR_COLS, SECTOR_COLS, true) if is_campaign else ((s + 1) * B.BOSS_INTERVAL)
	var boss_country := rng.randi_range(0, B.COUNTRIES.size() - 1)
	var boss_kind := rng.randi_range(0, B.KINDS.size() - 1)
	var boss_node := _destination(rng, boss_depth, boss_country, boss_kind, 1, true, is_final, s)
	rows.append([boss_node])
	var boss_col := base_col + SECTOR_COLS

	var junction_edges := []
	var base_region := rng.randi_range(0, B.COUNTRIES.size() - 1)
	var base_service := rng.randi_range(0, B.KINDS.size() - 1)

	for i in range(line_count):
		var line_len: int = int(lengths[i])
		var arch := _archetype_for_length(line_len)
		var name_pool: Array = LINE_NAMES[arch]
		var line_name: String = str(name_pool[(s + i + rng.randi_range(0, name_pool.size() - 1)) % name_pool.size()])
		var risks := _risks_for_line(rng, arch, s)
		var services := _services_for_line(rng, arch, line_len, (base_service + i * 2) % B.KINDS.size())
		var prev_col := base_col
		var prev_lane := 0
		var prev_country := -1

		for step in range(1, line_len + 1):
			var target_col := base_col + step
			var depth := CampaignProgress.depth_for_sector_step(s, step, line_len + 1, false) if is_campaign else (s * B.BOSS_INTERVAL + step)
			var country := (base_region + i * 2 + step + rng.randi_range(0, 1)) % B.COUNTRIES.size()
			if country == prev_country:
				country = (country + 1) % B.COUNTRIES.size()
			if step == 1:
				var guard := 0
				while _row_has_country(rows[target_col], country) and guard < B.COUNTRIES.size():
					country = (country + 1) % B.COUNTRIES.size()
					guard += 1
			prev_country = country
			var kind := services[step - 1]
			var risk := risks[step - 1]
			var stop := _destination(rng, depth, country, kind, risk, false, false, -1)
			stop["line_id"] = i
			stop["line_name"] = line_name
			stop["line_archetype"] = arch
			stop["line_len"] = line_len
			stop["line_step"] = step

			var lane_idx: int = rows[target_col].size()
			rows[target_col].append(stop)
			if step == 1:
				junction_edges.append({"col": target_col, "lane": lane_idx})
			else:
				_set_edges(prev_col, prev_lane, [{"col": target_col, "lane": lane_idx}])
			prev_col = target_col
			prev_lane = lane_idx

		# Dernière étape de la ligne : convergence unique vers le Boss.
		_set_edges(prev_col, prev_lane, [{"col": boss_col, "lane": 0}])

	_set_edges(base_col, 0, junction_edges)


func _archetype_for_length(line_len: int) -> String:
	if line_len <= 3:
		return "short"
	if line_len == 4:
		return "medium"
	return "long"


func _risks_for_line(rng: RandomNumberGenerator, arch: String, sector_index: int) -> Array[int]:
	var pool: Array = SHORT_RISK_PROFILES if arch == "short" else (MEDIUM_RISK_PROFILES if arch == "medium" else LONG_RISK_PROFILES)
	var raw: Array = pool[rng.randi_range(0, pool.size() - 1)]
	var out: Array[int] = []
	for r in raw:
		var val := int(r)
		# Légère montée de tension sur les secteurs avancés (jamais de ligne entièrement Prudent).
		if sector_index >= 3 and val == 0 and rng.randf() < 0.35:
			val = 1
		out.append(val)
	return out


func _services_for_line(rng: RandomNumberGenerator, arch: String, line_len: int, offset: int) -> Array[int]:
	var out: Array[int] = []
	for step in range(line_len):
		out.append((offset + step * 2 + rng.randi_range(0, 1)) % B.KINDS.size())
	# Identité de services par archétype tout en préservant une grande variété de combinaisons.
	if arch == "short":
		# Voie courte : favorise Militaire (3) ou Commerciale (1) / Isolée (5).
		var fav := 3 if rng.randf() < 0.6 else (1 if rng.randf() < 0.5 else 5)
		out[rng.randi_range(0, line_len - 1)] = fav
	elif arch == "medium":
		# Voie équilibrée : favorise Commerciale (1) ou Industrielle (2).
		var fav := 1 if rng.randf() < 0.5 else 2
		out[rng.randi_range(0, line_len - 1)] = fav
	else:
		# Voie longue : favorise Maintenance (4) et Commerciale (1) / Industrielle (2).
		var m_idx := rng.randi_range(0, line_len - 1)
		out[m_idx] = 4
		var e_idx := (m_idx + rng.randi_range(1, line_len - 1)) % line_len
		out[e_idx] = 1 if rng.randf() < 0.5 else 2
	return out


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


func _destination(rng: RandomNumberGenerator, depth: int, country: int, kind: int, risk: int, boss: bool, final_flag := false, boss_idx := -1) -> Dictionary:
	var final := final_flag if mode == B.CAMPAIGN else false
	var node := {
		"country": country, "kind": kind, "risk": risk, "weather": "", "event": "",
		"sale": B.SALE[risk] * B.SERVICES[kind].get("sale", 1.0),
		"threat": B.THREAT[risk], "boss": boss, "final": final, "links": [], "edges": [],
		"depth": depth, "boss_index": boss_idx,
	}
	if not final:
		node["event_ticket"] = Events.draw(rng, depth, _weather_odds(node), B.CLIMATE[country], boss, country)
		_apply_events(node, depth)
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
		# Règle Évènement/boss : supprimer les évènements incompatibles
		# (Embuscade, Trajet paisible) et conserver la météo éventuelle.
		if node.boss and not Events.boss_event_allowed(node.boss, node.event):
			node.event = ""
			_update_metrics(node)
			return
		var effects := []
		for key in [node.weather, node.event]:
			if key != "":
				effects.append(key)
		if not Events.eligible(trip, effects):
			# Couple complet interdit : on supprime l'événement (météo conservée).
			# Événement seul interdit : on le supprime aussi.
			# Sur les trois premiers trajets : on vide tout.
			if effects.size() > 1:
				node.event = ""
			else:
				node.weather = ""
				node.event = ""
			_update_metrics(node)
			return
		if trip < Events.FIRST_TRIP:
			node.weather = ""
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
	if is_corridor_network():
		return current_col() / SECTOR_COLS
	return 0


func bosses_defeated_before_here() -> int:
	if is_corridor_network():
		return current_col() / SECTOR_COLS
	return int((path.size() - 1) / B.BOSS_INTERVAL)


func local_sector_progress() -> float:
	return CampaignProgress.local_progress_for_col(current_col(), SECTOR_COLS) if mode == B.CAMPAIGN else 0.0


func current_progress_depth() -> int:
	return CampaignProgress.current_depth(self)


func current_unlock_rank() -> int:
	return CampaignProgress.unlock_rank(self)


func outgoing(col: int, lane: int) -> Array:
	var node: Dictionary = rows[col][lane]
	var result := []
	if is_corridor_network() and node.has("edges") and node.edges is Array:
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


func preview_node_at(col: int, lane: int, trip_number: int) -> Dictionary:
	var copy := (rows[col][lane] as Dictionary).duplicate(true)
	if mode == B.SURVIVAL:
		copy["depth"] = maxi(1, trip_number)
	_apply_events(copy, maxi(1, trip_number))
	copy.erase("event_ticket")
	return copy


func leg_for_id(edge_id: int) -> Dictionary:
	var edge := edge_for_id(current_col(), int(path.back()), edge_id)
	if edge.is_empty():
		return {}
	return preview_node_at(int(edge.col), int(edge.lane), path.size())


func choices() -> Array:
	var result := []
	for e in outgoing(current_col(), int(path.back())):
		result.append(leg_for_id(int(e.id)))
	return result


## Renvoie la description complète de chaque ligne accessible depuis la position courante
## (étapes détaillées dans l'ordre + boss au bout du secteur).
func line_options() -> Array:
	var result := []
	var start_col := current_col()
	var start_lane := int(path.back())
	var base_trip := path.size()
	for e in outgoing(start_col, start_lane):
		var tc := int(e.col)
		var tl := int(e.lane)
		var first_node: Dictionary = rows[tc][tl]
		var stops := []
		var boss_node := {}
		var step_offset := 0
		var c := tc
		var l := tl
		var guard := 0
		while guard < 12:
			guard += 1
			var evaluated := preview_node_at(c, l, base_trip + step_offset)
			evaluated["_col"] = c
			evaluated["_lane"] = l
			if bool(evaluated.boss):
				boss_node = evaluated
				break
			stops.append(evaluated)
			step_offset += 1
			var next_outs := outgoing(c, l)
			if next_outs.is_empty():
				break
			c = int(next_outs[0].col)
			l = int(next_outs[0].lane)
		var line_name := str(first_node.get("line_name", ""))
		if line_name == "":
			line_name = "Vers le boss" if not boss_node.is_empty() and stops.is_empty() else ("Voie %d" % (int(e.id) + 1))
		result.append({
			"edge_id": int(e.id),
			"name": line_name,
			"archetype": str(first_node.get("line_archetype", "medium")),
			"length": int(first_node.get("line_len", stops.size())),
			"stops": stops,
			"boss": boss_node,
		})
	return result


## État de navigation courant : carrefour, en cours de ligne, ou prêt pour le boss.
func active_line_info() -> Dictionary:
	var cur := here()
	var outs := outgoing(current_col(), int(path.back()))
	var at_junc := outs.size() > 1
	var before_b := next_is_boss()
	var opts := line_options()
	var rem_stops: Array = opts[0].stops if opts.size() == 1 else []
	var boss_n: Dictionary = opts[0].boss if not opts.is_empty() else {}
	var line_name := str(cur.get("line_name", ""))
	if line_name == "" and opts.size() == 1:
		line_name = str(opts[0].name)
	var line_len := int(cur.get("line_len", 0))
	var line_step := int(cur.get("line_step", 0))
	return {
		"at_junction": at_junc,
		"before_boss": before_b,
		"on_line": (not at_junc) and (not outs.is_empty()) and (not before_b),
		"name": line_name,
		"step": line_step,
		"length": line_len,
		"remaining_stops": rem_stops,
		"boss": boss_n,
	}


## Retourne les bornes de colonnes [start_col, boss_col] du secteur courant (pour affichage propre).
func current_sector_bounds() -> Vector2i:
	if not is_corridor_network():
		return Vector2i(maxi(0, current_col() - 1), mini(rows.size() - 1, current_col() + B.FORECAST))
	var cur_c := current_col()
	var s := cur_c / SECTOR_COLS
	if cur_c == rows.size() - 1 and cur_c > 0:
		s = maxi(0, s - 1)
	var start_c := s * SECTOR_COLS
	var end_c := mini(rows.size() - 1, start_c + SECTOR_COLS)
	return Vector2i(start_c, end_c)


func visit(edge_id: int) -> bool:
	var edge := edge_for_id(current_col(), int(path.back()), edge_id)
	if edge.is_empty():
		return false
	var destination: Dictionary = rows[int(edge.col)][int(edge.lane)]
	if mode == B.SURVIVAL:
		destination["depth"] = path.size()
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
func visible_reach(max_steps := SECTOR_COLS) -> Dictionary:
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
func visible_boss_horizon(max_steps := SECTOR_COLS) -> Dictionary:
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
					boss_idx = int(node.get("boss_index", (tc / SECTOR_COLS) - 1))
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
	var corridor: bool = data.rows.size() > 0 and data.rows[0] is Array and data.rows[0].size() > 0 and data.rows[0][0] is Dictionary and data.rows[0][0].has("edges")
	if corridor:
		return _valid_corridor(data)
	# Anciennes sauvegardes sans `edges`.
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


static func _valid_corridor(data: Dictionary) -> bool:
	var rows_arr: Array = data.rows
	var path_arr: Array = data.path
	var is_camp: bool = (data.mode == B.CAMPAIGN)
	var expected_rows := CAMPAIGN_BOSSES * SECTOR_COLS + 1
	if is_camp:
		if rows_arr.size() != expected_rows:
			return false
	else:
		if rows_arr.size() < SECTOR_COLS + 1 or (rows_arr.size() - 1) % SECTOR_COLS != 0:
			return false
	var row_count := rows_arr.size()
	var pcols_raw: Variant = data.get("path_cols", [])
	if not (pcols_raw is Array):
		return false
	var pcols: Array = pcols_raw
	if pcols.size() != path_arr.size():
		return false
	for col in range(row_count):
		var row = rows_arr[col]
		if not row is Array or row.size() not in [1, 2, 3]:
			return false
		var is_boss_col: bool = col > 0 and col % SECTOR_COLS == 0
		var is_last_col: bool = col == row_count - 1
		var is_final_col: bool = is_camp and is_last_col
		if is_boss_col and row.size() != 1:
			return false
		var next_boss_col: int = ((col / SECTOR_COLS) + 1) * SECTOR_COLS
		for node in row:
			if not node is Dictionary or not _valid_ticket(node) or not node.has_all(["links", "edges", "kind", "country", "sale", "boss", "final"]):
				return false
			if not node.links is Array or not node.edges is Array or node.links.size() != node.edges.size():
				return false
			for k in range(node.links.size()):
				if not _index(node.links[k], node.edges.size()) or int(node.links[k]) != k:
					return false
			if not _index(node.kind, B.KINDS.size()) or not _index(node.country, B.COUNTRIES.size()):
				return false
			if bool(node.boss) != is_boss_col or bool(node.final) != is_final_col:
				return false
			if col > 0 and not node.has_all(["duration", "weather", "event", "output", "threat", "risk"]):
				return false
			if node.edges.is_empty() != is_last_col:
				return false
			for e in node.edges:
				if not e is Dictionary or not e.has_all(["col", "lane"]):
					return false
				if not _index(e.col, row_count):
					return false
				var tc := int(e.col)
				if tc <= col or tc > next_boss_col:
					return false
				if not _index(e.lane, rows_arr[tc].size()):
					return false
	for i in range(path_arr.size()):
		if not _index(pcols[i], row_count):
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
			for field in ["country", "kind", "risk", "duration", "depth", "boss_index", "line_id", "line_len", "line_step"]:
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
