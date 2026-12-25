class_name SurvivalConfig
extends RefCounted
## Configuration centralisée des handicaps, du score et des règles du mode Survie.
## Utilise une difficulté dédiée au mode Survie (indépendante des difficultés de Campagne).

const REFERENCE_DIFFICULTY := 1
const BASE_POINTS_PER_TRIP := SurvivalScoreConfig.POINTS_PER_TRIP
const DEFAULT_MAX_WAGONS := 8
const SYNERGY_START_COUNT := 6
const SYNERGY_STEP_BONUS := 0.10
const FULL_CHALLENGE_EXTRA_BONUS := 0.15

var catalog: Array[SurvivalHandicap] = []
var catalog_by_id: Dictionary = {}
var active_ids: Array[String] = []
var effective_params: Dictionary = {}
var enabled := false # true uniquement en mode Survie
var locked := false # verrouillé dès le début de la partie


func _init() -> void:
	catalog = SurvivalHandicap.create_catalog()
	catalog_by_id.clear()
	for h in catalog:
		catalog_by_id[h.id] = h


func reset() -> void:
	locked = false
	active_ids.clear()
	effective_params.clear()
	_sync_flags()


func _sync_flags() -> void:
	for h in catalog:
		h.active = active_ids.has(h.id)


func configure_for_new_run(is_survival: bool, selected_ids: Array = []) -> void:
	enabled = is_survival
	locked = false
	active_ids.clear()
	effective_params.clear()
	if is_survival:
		for raw_id in selected_ids:
			var hid := str(raw_id)
			if catalog_by_id.has(hid) and not active_ids.has(hid):
				active_ids.append(hid)
				var h: SurvivalHandicap = catalog_by_id[hid]
				effective_params[hid] = h.params.duplicate(true)
	_sync_flags()
	locked = is_survival


func get_handicap(hid: String) -> SurvivalHandicap:
	return catalog_by_id.get(hid) as SurvivalHandicap


func has(hid: String) -> bool:
	return enabled and active_ids.has(hid)


func count() -> int:
	return active_ids.size() if enabled else 0


func has_all_initial() -> bool:
	if not enabled:
		return false
	for h in catalog:
		if not active_ids.has(h.id):
			return false
	return catalog.size() > 0


func toggle(hid: String) -> bool:
	if locked or not catalog_by_id.has(hid):
		return false
	var idx := active_ids.find(hid)
	if idx >= 0:
		active_ids.remove_at(idx)
		effective_params.erase(hid)
	else:
		active_ids.append(hid)
		effective_params[hid] = (catalog_by_id[hid] as SurvivalHandicap).params.duplicate(true)
	_sync_flags()
	return true


func set_all(value: bool) -> void:
	if locked:
		return
	active_ids.clear()
	effective_params.clear()
	if value:
		for h in catalog:
			active_ids.append(h.id)
			effective_params[h.id] = h.params.duplicate(true)
	_sync_flags()


func _param(hid: String, key: String, fallback: Variant) -> Variant:
	if not has(hid):
		return fallback
	var p_dict: Variant = effective_params.get(hid)
	if p_dict is Dictionary and (p_dict as Dictionary).has(key):
		return (p_dict as Dictionary)[key]
	var h := get_handicap(hid)
	if h != null and h.params.has(key):
		return h.params[key]
	return fallback


# --- Calcul du score (bonus additifs + synergie progressive au-delà de 6 handicaps) ---

func synergy_bonus() -> float:
	if not enabled:
		return 0.0
	var extra := maxi(0, active_ids.size() - SYNERGY_START_COUNT)
	if extra <= 0:
		return 0.0
	var bonus := float(extra) * SYNERGY_STEP_BONUS
	if has_all_initial():
		bonus += FULL_CHALLENGE_EXTRA_BONUS
	return bonus


func score_bonus_sum() -> float:
	if not enabled:
		return 0.0
	var total := 0.0
	for hid in active_ids:
		var h := get_handicap(hid)
		if h != null:
			total += h.score_bonus
	return total + synergy_bonus()


func score_multiplier() -> float:
	return 1.0 + score_bonus_sum()


func compute_base_score(trips_completed: int, enemy_points: int = 0, boss_points: int = 0) -> int:
	return SurvivalScoreConfig.trip_points(trips_completed) + maxi(0, enemy_points) + maxi(0, boss_points)


func compute_score(trips_completed: int, enemy_points: int = 0, boss_points: int = 0) -> int:
	return roundi(float(compute_base_score(trips_completed, enemy_points, boss_points)) * score_multiplier())


func compute_score_breakdown(trips_completed: int, enemy_points: int = 0, boss_points: int = 0) -> Dictionary:
	return SurvivalScoreConfig.compute_breakdown(trips_completed, enemy_points, boss_points, score_multiplier())


# --- Modificateurs effectifs (retournent la valeur neutre hors Survie) ---

func enemy_hp_mult() -> float:
	return float(_param("stronger_enemies", "hp_mult", 1.0))


func enemy_boss_hp_mult() -> float:
	return float(_param("stronger_enemies", "boss_hp_mult", enemy_hp_mult()))


func enemy_damage_mult() -> float:
	return float(_param("aggressive_enemies", "damage_mult", 1.0))


func price_mult() -> float:
	return float(_param("inflation", "price_mult", 1.0))


func sale_mult() -> float:
	return float(_param("recession", "sale_mult", 1.0))


func production_mult() -> float:
	return float(_param("limited_production", "production_mult", 1.0))


func weather_odds_mult() -> float:
	return float(_param("hostile_climate", "weather_odds_mult", 1.0))


func spawn_interval_mult() -> float:
	var rate := float(_param("permanent_threat", "spawn_rate_mult", 1.0))
	return 1.0 / maxf(0.1, rate)


func max_wagons() -> int:
	return int(_param("reduced_convoy", "max_wagons", DEFAULT_MAX_WAGONS))


func powers_disabled() -> bool:
	return bool(_param("inhibitor", "disable_powers", false))


func armor_disabled() -> bool:
	return bool(_param("no_armor", "disable_armor", false))


func station_repair_disabled() -> bool:
	return bool(_param("no_repair", "disable_station_repair", false))


func manual_route_disabled() -> bool:
	return bool(_param("random_rails", "disable_manual_route", false))


func active_names() -> Array[String]:
	var names: Array[String] = []
	for hid in active_ids:
		var h := get_handicap(hid)
		if h != null:
			names.append(h.display_name)
	return names


func snapshot() -> Dictionary:
	return {
		"enabled": enabled,
		"locked": locked,
		"active_ids": active_ids.duplicate(),
		"effective_params": effective_params.duplicate(true),
		"score_multiplier": score_multiplier(),
	}


func restore(data: Variant, is_survival: bool) -> void:
	enabled = is_survival
	active_ids.clear()
	effective_params.clear()
	locked = is_survival
	if not is_survival or not (data is Dictionary):
		_sync_flags()
		return
	var d: Dictionary = data
	var raw_ids: Variant = d.get("active_ids", [])
	if raw_ids is Array:
		for item in raw_ids:
			var hid := str(item)
			if catalog_by_id.has(hid) and not active_ids.has(hid):
				active_ids.append(hid)
	var raw_params: Variant = d.get("effective_params", {})
	if raw_params is Dictionary:
		for hid in active_ids:
			if (raw_params as Dictionary).has(hid) and typeof(raw_params[hid]) == TYPE_DICTIONARY:
				effective_params[hid] = (raw_params[hid] as Dictionary).duplicate(true)
			else:
				effective_params[hid] = (catalog_by_id[hid] as SurvivalHandicap).params.duplicate(true)
	else:
		for hid in active_ids:
			effective_params[hid] = (catalog_by_id[hid] as SurvivalHandicap).params.duplicate(true)
	_sync_flags()
