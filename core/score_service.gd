extends RefCounted
## Service de classements locaux du mode Survie.
## Deux catégories distinctes :
##   - "distance" : parties sans aucun handicap (triées par trajets terminés)
##   - "challenge" : parties avec >= 1 handicap (triées par score final, puis trajets)
## Conçu pour accueillir ultérieurement une synchronisation distante côté serveur
## sans jamais simuler de faux joueurs ni mélanger les anciennes parties.

const B = preload("res://core/balance.gd")
const PATH := "user://survival_" + B.VERSION + ".json"
const COMPETITIVE_PATH := "user://survival_boards_v3.json"
const LEGACY_V2_PATH := "user://survival_boards_v2.json"
const SCORE_VERSION := SurvivalScoreConfig.SCORE_VERSION
const CATEGORY_DISTANCE := "distance"
const CATEGORY_CHALLENGE := "challenge"
const MAX_ENTRIES := 25

var error := ""


# --- Format hérité conservé pour la compatibilité de v1_checks.gd ---

func _load_legacy() -> Variant:
	if not FileAccess.file_exists(PATH):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		return null
	return data


func list(level: int) -> Array:
	var results = _load_legacy()
	error = "Classement illisible. Le fichier a été conservé." if results == null else ""
	return [] if results == null else results.get(str(level), [])


func rank(results: Dictionary, entry: Dictionary) -> String:
	if entry.level not in [0, 1, 2] or entry.trips < 0 or entry.id == "":
		return ""
	var key := str(entry.level)
	var board: Array = results.get(key, []).duplicate()
	for item in board:
		if item.id == entry.id:
			return ""
	var record: bool = board.is_empty() or entry.trips > board[0].trips
	board.append(entry)
	board.sort_custom(func(a, b): return a.trips > b.trips)
	if board.find(entry) >= 20:
		return ""
	results[key] = board.slice(0, 20)
	return "Nouveau record personnel" if record else "Résultat enregistré"


# --- Nouveaux classements compétitifs Distance / Challenge ---

func _load_boards_at(file_path: String) -> Variant:
	if not FileAccess.file_exists(file_path):
		return {CATEGORY_DISTANCE: [], CATEGORY_CHALLENGE: []}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not (parsed is Dictionary):
		return null
	var d: Dictionary = parsed
	for cat in [CATEGORY_DISTANCE, CATEGORY_CHALLENGE]:
		if not d.has(cat):
			d[cat] = []
		elif not (d[cat] is Array):
			return null
	return d


func _load_boards() -> Variant:
	return _load_boards_at(COMPETITIVE_PATH)


func has_legacy_v2() -> bool:
	if not FileAccess.file_exists(LEGACY_V2_PATH):
		return false
	var boards = _load_boards_at(LEGACY_V2_PATH)
	if boards == null:
		return false
	return not (boards.get(CATEGORY_DISTANCE, []) as Array).is_empty() or not (boards.get(CATEGORY_CHALLENGE, []) as Array).is_empty()


func list_legacy_v2() -> Array:
	var boards = _load_boards_at(LEGACY_V2_PATH)
	if boards == null:
		return []
	return _merge_and_sort(boards)


static func _entry_beats(a: Dictionary, b: Dictionary) -> bool:
	var sa := int(a.get("score", 0))
	var sb := int(b.get("score", 0))
	if sa != sb:
		return sa > sb
	var ba := int(a.get("bosses", 0))
	var bb := int(b.get("bosses", 0))
	if ba != bb:
		return ba > bb
	var ka := int(a.get("enemy_kills", a.get("kills", 0)))
	var kb := int(b.get("enemy_kills", b.get("kills", 0)))
	if ka != kb:
		return ka > kb
	var ta := int(a.get("trips", 0))
	var tb := int(b.get("trips", 0))
	if ta != tb:
		return ta > tb
	var ma := float(a.get("multiplier", 1.0))
	var mb := float(b.get("multiplier", 1.0))
	if not is_equal_approx(ma, mb):
		return ma > mb
	return str(a.get("date", "")) > str(b.get("date", ""))


func _merge_and_sort(boards: Dictionary) -> Array:
	var merged: Array = []
	var seen: Dictionary = {}
	for cat in [CATEGORY_CHALLENGE, CATEGORY_DISTANCE]:
		var arr: Array = boards.get(cat, [])
		for raw_item in arr:
			if not (raw_item is Dictionary):
				continue
			var item: Dictionary = raw_item
			var run_id := str(item.get("id", ""))
			if run_id != "" and seen.has(run_id):
				continue
			if run_id != "":
				seen[run_id] = true
			merged.append(item)
	merged.sort_custom(_entry_beats)
	return merged


func list_category(category: String) -> Array:
	var boards = _load_boards()
	if boards == null:
		error = "Classement illisible. Le fichier a été conservé."
		return []
	error = ""
	return boards.get(category, [])


func list_unified() -> Array:
	var boards = _load_boards()
	if boards == null:
		error = "Classement illisible. Le fichier a été conservé."
		return []
	error = ""
	return _merge_and_sort(boards)


func best_entry(category: String) -> Dictionary:
	var rows := list_category(category)
	return rows[0] if not rows.is_empty() else {}


func category_for(handicaps: Array) -> String:
	return CATEGORY_DISTANCE if handicaps.is_empty() else CATEGORY_CHALLENGE


func build_entry(
	run_id: String,
	player_name: String,
	trips: int,
	score: int,
	base_score: int,
	multiplier: float,
	handicaps: Array,
	network_seed: int,
	bosses: int,
	kills: int,
	cause: String,
	sim_time: float,
	trip_points: int = -1,
	enemy_points: int = 0,
	boss_points: int = 0,
	enemy_kills: int = -1
) -> Dictionary:
	var safe_trips := maxi(0, trips)
	var t_pts := SurvivalScoreConfig.trip_points(safe_trips) if trip_points < 0 else maxi(0, trip_points)
	var e_kills := maxi(0, kills - maxi(0, bosses)) if enemy_kills < 0 else maxi(0, enemy_kills)
	return {
		"id": run_id,
		"player": player_name if player_name.strip_edges() != "" else "Conducteur",
		"category": category_for(handicaps),
		"trips": safe_trips,
		"trip_points": t_pts,
		"enemy_points": maxi(0, enemy_points),
		"boss_points": maxi(0, boss_points),
		"enemy_kills": e_kills,
		"score": maxi(0, score),
		"base_score": maxi(0, base_score),
		"multiplier": multiplier,
		"handicaps": handicaps.duplicate(),
		"seed": network_seed,
		"bosses": maxi(0, bosses),
		"kills": maxi(0, kills),
		"cause": cause,
		"time": sim_time,
		"date": Time.get_date_string_from_system(),
		"version": B.VERSION,
		"balance_version": B.SURVIVAL_VERSION,
		"score_version": SCORE_VERSION,
	}


func rank_competitive(boards: Dictionary, entry: Dictionary) -> Dictionary:
	var cat := str(entry.get("category", CATEGORY_DISTANCE))
	if cat not in [CATEGORY_DISTANCE, CATEGORY_CHALLENGE]:
		return {"message": "", "is_record": false, "previous_best": {}}
	var run_id := str(entry.get("id", ""))
	if run_id == "" or int(entry.get("trips", -1)) < 0 or int(entry.get("score", -1)) < 0:
		return {"message": "", "is_record": false, "previous_best": {}}
	var list_arr: Array = (boards.get(cat, []) as Array).duplicate()
	for existing in list_arr:
		if str(existing.get("id", "")) == run_id:
			return {"message": "", "is_record": false, "previous_best": list_arr[0] if not list_arr.is_empty() else {}}
	var prev_best: Dictionary = list_arr[0] if not list_arr.is_empty() else {}
	var is_record := prev_best.is_empty() or _entry_beats(entry, prev_best)
	list_arr.append(entry)
	list_arr.sort_custom(_entry_beats)
	boards[cat] = list_arr.slice(0, MAX_ENTRIES)
	var kept := false
	for item in boards[cat]:
		if str(item.get("id", "")) == run_id:
			kept = true
			break
	if not kept:
		return {"message": "Hors top %d" % MAX_ENTRIES, "is_record": false, "previous_best": prev_best}
	return {
		"message": "Nouveau record personnel" if is_record else "Résultat enregistré",
		"is_record": is_record,
		"previous_best": prev_best,
	}


func _completed_boss_nodes(net) -> int:
	var visited: Array = net.visited_nodes() if net.has_method("visited_nodes") else []
	var count := 0
	for i in range(1, visited.size()):
		if bool((visited[i] as Dictionary).get("boss", false)):
			count += 1
	return count


func submit_survival(
	net,
	stats,
	kills: int,
	config: SurvivalConfig,
	trips_completed: int,
	cause := "Locomotive détruite",
	player_name := "Conducteur",
	allow_debug_for_test := false,
	enemy_points: int = 0,
	boss_points: int = 0,
	enemy_kills: int = -1
) -> Dictionary:
	var breakdown := config.compute_score_breakdown(trips_completed, enemy_points, boss_points)
	var base_score := int(breakdown["raw_score"])
	var final_score := int(breakdown["final_score"])
	var mult := float(breakdown["multiplier"])
	var bosses_count := int(stats.data.bosses)
	var eff_enemy_kills := maxi(0, kills - bosses_count) if enemy_kills < 0 else maxi(0, enemy_kills)
	var cat := category_for(config.active_ids)
	var prev := best_entry(cat)
	var output := {
		"message": "Hors classement • développement ou règles modifiées",
		"is_record": false,
		"previous_best": prev,
		"category": cat,
		"trips": trips_completed,
		"trip_points": int(breakdown["trip_points"]),
		"enemy_points": int(breakdown["enemy_points"]),
		"boss_points": int(breakdown["boss_points"]),
		"enemy_kills": eff_enemy_kills,
		"boss_kills": bosses_count,
		"raw_score": base_score,
		"base_score": base_score,
		"score": final_score,
		"multiplier": mult,
		"score_version": SCORE_VERSION,
		"handicaps": config.active_ids.duplicate(),
	}
	if net.mode != B.SURVIVAL or (not stats.eligible and not allow_debug_for_test) or not B.is_standard():
		return output
	var min_bosses := _completed_boss_nodes(net)
	if net.path.is_empty() or kills < bosses_count or bosses_count < min_bosses:
		output["message"] = "Résultat invalide"
		return output
	var boards = _load_boards()
	if boards == null:
		output["message"] = "Lecture du classement impossible"
		return output
	var entry := build_entry(
		stats.id,
		player_name,
		trips_completed,
		final_score,
		base_score,
		mult,
		config.active_ids,
		net.network_seed,
		bosses_count,
		kills,
		cause,
		float(stats.data.sim),
		int(breakdown["trip_points"]),
		int(breakdown["enemy_points"]),
		int(breakdown["boss_points"]),
		eff_enemy_kills
	)
	var res := rank_competitive(boards, entry)
	output["message"] = res["message"]
	output["is_record"] = res["is_record"]
	output["previous_best"] = res["previous_best"]
	if res["message"] == "" or res["message"].begins_with("Hors"):
		return output
	var f := FileAccess.open(COMPETITIVE_PATH, FileAccess.WRITE)
	if f == null:
		output["message"] = "Impossible d’enregistrer le score"
		return output
	f.store_string(JSON.stringify(boards))
	f.close()
	# Point d'extension pour synchronisation distante future.
	_queue_remote_sync(entry)
	return output


func _queue_remote_sync(_entry: Dictionary) -> void:
	# Aucun service distant configuré : stockage strictement local pour le moment.
	# Un futur classement distant devra filtrer OS.is_debug_build() avant envoi.
	pass


# Conservé pour compatibilité avec l'ancien appel de main.gd / v1_checks.gd.
func submit(net, stats, kills: int) -> String:
	if net.mode != B.SURVIVAL or not stats.eligible or OS.is_debug_build() or not B.is_standard():
		return "Hors classement • développement ou règles modifiées"
	if net.level not in [0, 1, 2] or net.path.is_empty() or kills < stats.data.bosses or stats.data.bosses < (net.path.size() - 1) / B.BOSS_INTERVAL:
		return "Résultat invalide"
	var result = _load_legacy()
	if result == null:
		return "Lecture du classement impossible"
	var entry := {
		"id": stats.id, "level": net.level, "seed": net.network_seed,
		"trips": net.path.size() - 1, "kills": kills, "bosses": stats.data.bosses,
		"earned": stats.data.earned, "time": stats.data.sim,
		"date": Time.get_date_string_from_system(), "version": B.VERSION,
	}
	var message := rank(result, entry)
	if message == "":
		return ""
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if not f:
		return "Impossible d’enregistrer le score"
	f.store_string(JSON.stringify(result))
	f.close()
	return message
