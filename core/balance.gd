extends RefCounted

const VERSION := "v1.0"
const CAMPAIGN := "Campagne"
const SURVIVAL := "Survie"
const LENGTH := 40
const BOSS_INTERVAL := 5
const FORECAST := 3
const LEVELS := ["Facile", "Normal", "Difficile"]
const CAPITAL := [1200, 600, 400]
const HEALTH := [0.85, 1.0, 1.10]
const DAMAGE := [0.80, 1.0, 1.10]
const COUNT := [0.90, 1.0, 1.05]
const STORM := [0.85, 1.0, 1.10]
const HARD_RAMP_START := 5
const HARD_RAMP_END := 20
const LIMIT := 180
const DURATIONS := [60, 90, 120, 150, 180]
const EXTRA_TIME := [0, 0, 15, 0, 0, 0, 0]
const BREAKDOWN := 1.2
const SNOW_TIME := 1.25
const SNOW_LOSS := 0.30
const SAND_LOSS := 0.4
const RAIN_LOSS := 0.15
const BASE_SALE := 5
const REPAIR := 2
const REPAIR_DELAY := 3.0
const BOSS_REWARD := 500
const REWARD_STEP := 100
const WAGON_PRICE := 2500.0
const WAGON_GROWTH := 1.4
const ELITE_START := 12
const COUNTRIES := ["Vallée centrale", "Col du Nord", "Plaine du Sud", "Forêt tropicale", "Côte maritime", "Terres volcaniques", "Zone industrielle"]
const CLIMATE := ["sandstorm", "snowstorm", "rain", "thunderstorm", "rain", "snowstorm", "thunderstorm"]
const WEATHER := {"":"Dégagé", "rain":"Pluie", "snowstorm":"Blizzard", "sandstorm":"Sable", "thunderstorm":"Orage"}
const KINDS := ["Standard", "Commerciale", "Industrielle", "Militaire", "Maintenance", "Isolée"]
const ICONS := [1, 2, 7, 6, 4, 3]
const RISK := ["Prudent", "Régulier", "Périlleux"]
const THREAT := [0.88, 1.0, 1.32]
const OUTPUT := [0.84, 1.0, 1.23]
const SALE := [0.90, 1.0, 1.16]
const ODDS := [0.10, 0.29, 0.54]
const SERVICES := [{}, {"sale":1.20}, {"wagon":0.80}, {"defense":0.80}, {"repair":0.5}, {"all":1.25,"output":1.18}]
const ENEMY_LIMIT := 36
const OVERLOAD := 8.0
const COOLDOWN := 32.0
const BOOST := 1.75
const BOSS_LEAD := 42.0
const BOSS_LEAD_RATIO := 0.65
const FINAL_LEAD := 95.0
const BOSS_HP_MULT := 2.2
const FINAL_HP := 2.8
const PHASES := [0.70, 0.35]
const MODULE_SHARE := 0.13
const BOSS_NAMES := ["Le Colosse", "La Ruche", "Le Foudroyeur", "Le Dévastateur", "Le Titan", "La Citadelle", "Le Bastion", "Le Traqueur"]
# Conserver les identifiants historiques des succès, indépendamment de l'ordre des rencontres.
const CITADEL := 5
const BASTION := 6
const TRACKER := 7
const BOSS_ROTATION := [0, 1, 2, 3, 4, BASTION, TRACKER]
const EVENT_ODDS := 0.45
const EVENTS := ["salvage", "tunnel", "ambush", "breakdown", "rich", "peace", "merchant", "static"]

static func boss_for(node: Dictionary, depth: int) -> int:
	if node.final:
		return CITADEL
	var index := int(node.get("boss_index", -1))
	if index < 0: # Anciennes sauvegardes et itinéraires linéaires.
		index = maxi(0, int(node.get("depth", depth)) / BOSS_INTERVAL - 1)
	return BOSS_ROTATION[index % BOSS_ROTATION.size()]

static func duration(n: int) -> int:
	return DURATIONS[4 if n >= LENGTH else mini(3, (n - 1) / 10)]

static func _factor(n: int, level: int, factors: Array) -> float:
	if level != 2:
		return factors[level]
	var progress := clampf(inverse_lerp(HARD_RAMP_START, HARD_RAMP_END, n), 0.0, 1.0)
	return lerpf(factors[1], factors[2], progress)

static func severity(n: int, level: int) -> float:
	return _factor(n, level, STORM) * (1.0 + minf(0.35, (n - 1) * 0.009))

static func enemy(n: int, level: int, threat: float, boss: bool, final: bool = false) -> Vector2i:
	# Départ légèrement plus soutenu pour valoriser la défense dès les premiers secteurs,
	# tout en préservant la courbe de fin de campagne.
	var hp := 42.0 + mini(n - 1, 4) * 6.0 + maxi(n - 5, 0) * 5.2
	var damage := 5.0 + (n - 1) * 0.5
	if boss:
		hp = (450.0 + n * 65.0) * BOSS_HP_MULT * (FINAL_HP if final else 1.0)
		# La Citadelle reçoit son propre bonus, sans cumul.
		hp *= 1.5 if final else (1.3 if n >= 25 else 1.0)
		damage = 8.0 + n * 0.7
		threat = maxf(threat, 1.0)
	else:
		hp *= 1.0 + 0.2 * clampf(inverse_lerp(20.0, LENGTH, n), 0.0, 1.0)
	damage *= 1.0 + 0.2 * clampf(inverse_lerp(25.0, LENGTH, n), 0.0, 1.0)
	var overflow := 1.0 + maxf(0, n - LENGTH) * 0.025
	return Vector2i(maxi(1, roundi(hp * _factor(n, level, HEALTH) * threat * overflow)), maxi(1, roundi(damage * _factor(n, level, DAMAGE) * threat * overflow)))

static func interval(n: int, level: int, threat: float) -> float:
	return maxf(3.5, 9.0 / ((1.0 + (n - 1) * 0.068) * threat)) / _factor(n, level, COUNT)

static func wave(n: int) -> int:
	return mini(6, 1 + (n - 1) / 3) + int(n >= 24) + int(n >= 32) + int(n >= 40)

static func archetype(n: int, roll: float) -> int:
	var elite := minf(0.66, 0.20 + maxf(0, n - ELITE_START) * 0.012)
	if n >= ELITE_START and roll < elite:
		return randi_range(3, 7)
	if n >= ELITE_START:
		roll = (roll - elite) / (1.0 - elite)
	if n >= 7 and roll < 0.18:
		return 2
	return 1 if n >= 4 and roll < 0.42 else 0


# Difficulté dédiée au mode Survie (distincte des difficultés Campagne).
# Les premières gares offrent moins d'occasions de préparer les boss, et le mode
# infini monte progressivement en puissance pour rester extrême sous 12 malus sans
# être mathématiquement infranchissable.
const SURVIVAL_VERSION := "survival-v4"
const SURVIVAL_ESCORT_REDUCTION := {5: 1, 10: 2, 15: 1}
const FIRST_HIVE_DEPTH := 10
const SURVIVAL_WAGON_PRICE := 1400.0
const SURVIVAL_BOSS_REWARD := 900
const SURVIVAL_REWARD_STEP := 200
const SURVIVAL_BOSS_HEAL_RATIO := 0.35
const SURVIVAL_LOCO_REPAIR_MULT := 0.85
const SURVIVAL_LOCO_REPAIR_DELAY := 1.5
const SURVIVAL_BASE_HP := 0.92
const SURVIVAL_BASE_DMG := 0.88
const SURVIVAL_BASE_SPACING := 1.18
const SURVIVAL_LATE_RAMP_START := 14
const SURVIVAL_LATE_RAMP_STEP := 0.032

static func _survival_relief(depth: int) -> float:
	return clampf((20.0 - depth) / 15.0, 0.0, 1.0)

static func survival_wave(depth: int) -> int:
	if depth <= 3:
		return 1
	if depth <= 8:
		return 2
	if depth <= 13:
		return 3
	if depth <= 18:
		return 4
	if depth <= 23:
		return 5
	return 6 + int(depth >= 29) + int(depth >= 36) + int(depth >= 44)

static func survival_escort(depth: int) -> int:
	return maxi(1, survival_wave(depth) - int(SURVIVAL_ESCORT_REDUCTION.get(depth, 0)))

static func survival_spacing(depth: int, boss_trip: bool) -> float:
	if depth < 4:
		return SURVIVAL_BASE_SPACING
	return SURVIVAL_BASE_SPACING * (1.0 + _survival_relief(depth) * (0.85 if boss_trip else 0.52))

static func survival_boss_health(depth: int) -> float:
	return 1.0 - 0.36 * _survival_relief(depth)

static func survival_enemy(n: int, threat: float, boss: bool) -> Vector2i:
	var late := 1.0 + maxf(0.0, float(n - SURVIVAL_LATE_RAMP_START)) * SURVIVAL_LATE_RAMP_STEP
	var hp := 42.0 + mini(n - 1, 4) * 5.2 + maxi(n - 5, 0) * 3.4
	var damage := 5.0 + mini(n - 1, 4) * 0.38 + maxi(n - 5, 0) * 0.30
	if boss:
		hp = (450.0 + n * 65.0) * BOSS_HP_MULT * (1.3 if n >= 25 else 1.0) * survival_boss_health(n)
		damage = 8.0 + n * 0.65
		threat = maxf(threat, 1.0)
	else:
		hp *= 1.0 + 0.2 * clampf(inverse_lerp(20.0, LENGTH, n), 0.0, 1.0)
	damage *= 1.0 + 0.2 * clampf(inverse_lerp(25.0, LENGTH, n), 0.0, 1.0)
	return Vector2i(
		maxi(1, roundi(hp * SURVIVAL_BASE_HP * threat * late)),
		maxi(1, roundi(damage * SURVIVAL_BASE_DMG * threat * late))
	)

static func survival_archetype(n: int, roll: float) -> int:
	var elite := minf(0.66, 0.20 + maxf(0, n - ELITE_START) * 0.012)
	if n >= ELITE_START and roll < elite:
		return randi_range(3, 7)
	if n >= ELITE_START:
		roll = (roll - elite) / (1.0 - elite)
	var heavy_odds := 0.12 if n == 7 else 0.18
	if n >= 7 and roll < heavy_odds:
		return 2
	var armored_odds := 0.16 if n == 4 else (0.26 if n == 5 else (0.32 if n <= 7 else 0.42))
	return 1 if n >= 4 and roll < armored_odds else 0

static func signature() -> int:
	var values := [LENGTH,BOSS_INTERVAL,CAPITAL,HEALTH,DAMAGE,COUNT,STORM,HARD_RAMP_START,HARD_RAMP_END,LIMIT,DURATIONS,
		EXTRA_TIME,BREAKDOWN,SNOW_TIME,SNOW_LOSS,SAND_LOSS,RAIN_LOSS,BASE_SALE,REPAIR,
		BOSS_REWARD,REWARD_STEP,WAGON_PRICE,WAGON_GROWTH,ELITE_START,CLIMATE,THREAT,OUTPUT,
		SALE,ODDS,SERVICES,ENEMY_LIMIT,OVERLOAD,COOLDOWN,BOOST,BOSS_LEAD,BOSS_LEAD_RATIO,FINAL_LEAD,BOSS_HP_MULT,FINAL_HP,
		PHASES,MODULE_SHARE,EVENT_ODDS,EVENTS,REPAIR_DELAY,enemy(LENGTH,1,1.0,true,true)]
	for n in [1,10,20,40,80]:
		values.append([enemy(n,1,1.0,false),enemy(n,1,1.0,true),wave(n),interval(n,1,1.0),severity(n,1)])
	values.append([SURVIVAL_VERSION, FIRST_HIVE_DEPTH, SURVIVAL_WAGON_PRICE, SURVIVAL_BOSS_REWARD, SURVIVAL_REWARD_STEP, SURVIVAL_BOSS_HEAL_RATIO])
	for n in [3,4,5,10,15,20]:
		values.append([survival_wave(n),survival_escort(n),survival_spacing(n,false),survival_spacing(n,true),survival_boss_health(n),survival_enemy(n,1.0,false),survival_enemy(n,1.0,true)])
	return hash(JSON.stringify(values))

static func is_standard() -> bool:
	return signature() == 1767743668

