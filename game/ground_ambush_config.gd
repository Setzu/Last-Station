class_name GroundAmbushConfig
extends RefCounted
## Paramètres centralisés d'équilibrage, de placement parallax et de réactivité
## pour les embuscades terrestres (tonneaux explosifs + bandits).

# --- Progression & fréquence ---
const MIN_TRIP := 4
const BASE_SPAWN_CHANCE := 0.42
const CHANCE_PER_TRIP := 0.038
const MAX_SPAWN_CHANCE := 0.90
const SURVIVAL_CHANCE_BONUS := 0.08

const MAX_PER_TRIP_EARLY := 1   # Trajets 4–7
const MAX_PER_TRIP_MID := 2     # Trajets 8–15
const MAX_PER_TRIP_LATE := 3    # Trajets 16+
const BOSS_MAX_PER_TRIP := 1
const BOSS_CHANCE_MULT := 0.45
const HEAVY_EVENT_MAX_PER_TRIP := 1
const HEAVY_EVENT_CHANCE_MULT := 0.55

const FORBIDDEN_EVENTS := ["peace", "tunnel"]
const HEAVY_EVENTS := ["ambush", "breakdown"]

const START_SAFE_MARGIN_SEC := 7.5
const END_SAFE_MARGIN_SEC := 13.5
const MIN_SPACING_SEC := 14.0
const BOSS_ENTRY_BUFFER_SEC := 4.5

# --- Parallax & placement vertical (fidèle à world/biome_art.gd) ---
const TERRAIN_SPEED := 0.68
const FOREGROUND_SPEED := 1.00
const BARREL_GROUND_Y := 476.0   # Plan 2 (Terrain) : sous les rails (430), au-dessus des crêtes du 1er plan (483+)
const BANDIT_GROUND_Y := 634.0   # Plan 1 (Foreground) : ancré au sol, au-dessus du pied de page HUD (650)
const BARREL_DRAW_SIZE := Vector2(70.0, 70.0)
const BANDIT_DRAW_SIZE := Vector2(96.0, 96.0)
const SPAWN_EDGE_X := 1332.0
const DESPAWN_LEFT_X := -160.0
const BANDIT_ENCOUNTER_OFFSET_X := -18.0
const MIN_ENCOUNTER_X := 460.0
const MAX_ENCOUNTER_X := 580.0

# --- Combat & explosion (référentiel gameplay unifié) ---
const BASE_DAMAGE := 32.0
const DAMAGE_PER_DEPTH := 2.4
const SURVIVAL_DAMAGE_MULT := 1.12
const DIFFICULTY_DAMAGE_MULT := [0.85, 1.0, 1.15]
const MAX_LOCO_HP_FRACTION := 0.42
const BLAST_RADIUS := 148.0
const EDGE_DAMAGE_FALLOFF := 0.68

# --- Timing, animation & équité ×1 / ×2 / ×4 ---
const RAIL_SPEED_REF := 160.0
const PREPARE_SIM_DURATION := 1.45
const MIN_PREPARE_REAL_SEC := 0.80
const MIN_REACTION_REAL_SEC := 1.05
const DETONATE_HOLD_SIM := 0.28
const EXPLOSION_VFX_DURATION := 0.56

# --- Confort d'interaction (souris + tactile mobile) ---
const BARREL_HIT_SIZE := Vector2(88.0, 82.0)
const BANDIT_HIT_SIZE := Vector2(98.0, 108.0)


static func max_threats_for_trip(depth: int, is_boss: bool, trip_event: String) -> int:
	if depth < MIN_TRIP:
		return 0
	if trip_event in FORBIDDEN_EVENTS:
		return 0
	var cap := MAX_PER_TRIP_EARLY
	if depth >= 16:
		cap = MAX_PER_TRIP_LATE
	elif depth >= 8:
		cap = MAX_PER_TRIP_MID
	if is_boss:
		cap = mini(cap, BOSS_MAX_PER_TRIP)
	if trip_event in HEAVY_EVENTS:
		cap = mini(cap, HEAVY_EVENT_MAX_PER_TRIP)
	return cap


static func spawn_chance_for_trip(depth: int, is_boss: bool, trip_event: String, is_survival: bool) -> float:
	if depth < MIN_TRIP or trip_event in FORBIDDEN_EVENTS:
		return 0.0
	var chance := clampf(BASE_SPAWN_CHANCE + float(depth - MIN_TRIP) * CHANCE_PER_TRIP, 0.0, MAX_SPAWN_CHANCE)
	if is_survival:
		chance = minf(MAX_SPAWN_CHANCE, chance + SURVIVAL_CHANCE_BONUS)
	if is_boss:
		chance *= BOSS_CHANCE_MULT
	if trip_event in HEAVY_EVENTS:
		chance *= HEAVY_EVENT_CHANCE_MULT
	return chance


static func explosion_damage(depth: int, difficulty: int, is_survival: bool) -> int:
	var diff_idx := clampi(difficulty, 0, DIFFICULTY_DAMAGE_MULT.size() - 1)
	var mult := SURVIVAL_DAMAGE_MULT if is_survival else float(DIFFICULTY_DAMAGE_MULT[diff_idx])
	var raw := (BASE_DAMAGE + float(maxi(0, depth - MIN_TRIP)) * DAMAGE_PER_DEPTH) * mult
	return maxi(1, roundi(raw))


static func compute_encounter_x(loco_center_x: float, tail_center_x: float) -> float:
	var preferred := loco_center_x - 120.0
	var low := maxf(MIN_ENCOUNTER_X, tail_center_x)
	if low > MAX_ENCOUNTER_X:
		low = MAX_ENCOUNTER_X
	return clampf(preferred, low, MAX_ENCOUNTER_X)


static func prepare_distance_pixels(time_scale: float) -> float:
	var scale := maxf(0.25, time_scale)
	var sim_window := maxf(PREPARE_SIM_DURATION, MIN_PREPARE_REAL_SEC * scale)
	return sim_window * RAIL_SPEED_REF
