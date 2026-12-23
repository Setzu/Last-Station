class_name UpgradeConfig
extends RefCounted
## Configuration centralisée des plafonds d'amélioration (Campagne),
## des paliers de maîtrise (Survie), des rendements décroissants,
## des plafonds absolus de blindage et des libellés de progression.

const MAX_COST_CAP := 50000000

# Capacités natives permanentes de la locomotive (non améliorables, Campagne et Survie).
const LOCOMOTIVE_NATIVE_STORAGE := 50
const LOCOMOTIVE_NATIVE_PRODUCTION := 0.5

# Plafonds standards (nombre d'achats possibles, hors niveau initial 1).
const WAGON_ROLE_CAP := 10
const WAGON_ROLE_CAPS := {"defense": 10} # Défense : 20 % base + 10 × 4 % = 60 % max (plafond absolu).
const WAGON_HP_CAP := 10
const WAGON_ARMOR_CAP := 5
const DEFENSE_WAGON_ARMOR_CAP := 0 # Le wagon de défense utilise exclusivement son blindage intégré.
const LOCO_HP_CAP := 15
const LOCO_ARMOR_CAP := 5
const TURRET_DAMAGE_CAP := 10
const TURRET_RATE_CAP := 5 # Harmonisé sur toutes les armes (Campagne et Survie).
const TURRET_RANGE_CAP := 10

# Plafonds absolus de réduction permanente des dégâts (Campagne & Survie).
const MAX_STANDARD_ARMOR_REDUCTION := 0.50
const MAX_DEFENSE_ARMOR_REDUCTION := 0.60
const MAX_LOCO_ARMOR_REDUCTION := 0.50

# Rendements décroissants des coûts en paliers de maîtrise (Survie).
const STANDARD_COST_MULT := 1.40
const RATE_COST_MULT := 1.96 # 1.40² : 5 niveaux de cadence (480 -> 7 090 $) = coût équivalent aux anciens 10 niveaux (13 973 $ vs 13 984 $).
const MASTERY_COST_MULTS := [STANDARD_COST_MULT, 1.25, 1.18, 1.12]

# Courbes d'équilibrage Campagne (centralisées pour ajustements futurs).
# Production : +1.0 (u=1..2), +0.75 (u=3..5), +0.50 (u=6..8), +0.25 (u=9..10) -> max 7.25 res/s (au lieu de 11.0).
const PROD_CAMPAIGN_STEPS := [1.0, 1.0, 0.75, 0.75, 0.75, 0.50, 0.50, 0.50, 0.25, 0.25]
const PROD_MASTERY_STEPS := [0.45, 0.35, 0.25]

# Stockage : +50 (u=1..3), +40 (u=4..7), +30 (u=8..10) -> max 500 places (au lieu de 600).
const STORAGE_CAMPAIGN_STEPS := [50, 50, 50, 40, 40, 40, 40, 30, 30, 30]
const STORAGE_MASTERY_STEPS := [30, 25, 20]

# Raffinage : départ +0.50 $/res, puis rendements décroissants continus sans palier mort (+0).
# Total sur 1 wagon max (u=10) : +3.60 $/res (+72 % au lieu de +160 %).
const REFINING_BASE_BONUS := 0.50
const REFINING_CAMPAIGN_STEPS := [0.50, 0.50, 0.35, 0.35, 0.35, 0.25, 0.25, 0.25, 0.15, 0.15]
const REFINING_MASTERY_STEPS := [0.15, 0.10, 0.08]
# Rendements décroissants lorsque plusieurs wagons de raffinage sont actifs (triés du plus fort au plus faible).
const REFINING_STACK_WEIGHTS := [1.0, 0.55, 0.30]

# Couleurs de paliers (Standard, Maîtrise I, II, III, puis rotation).
const TIER_COLORS := [
	Color("ffbd57"), # Standard : doré
	Color("4db8ff"), # Maîtrise I : bleu
	Color("c07dff"), # Maîtrise II : violet
	Color("ff6e52"), # Maîtrise III : cuivre / rouge lumineux
	Color("5ef0a8"), # Maîtrise IV : émeraude
	Color("5cf2ff"), # Maîtrise V : cyan
	Color("ff8fb8"), # Maîtrise VI+ : or rose
]

const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]


static func wagon_role_cap(wagon_type: String) -> int:
	return int(WAGON_ROLE_CAPS.get(wagon_type, WAGON_ROLE_CAP))


static func wagon_base_hp(wagon_type: String) -> int:
	return 200 if wagon_type == "defense" else Wagon.BASE_MAX_HP


static func wagon_base_armor_level(wagon_type: String) -> int:
	return 3 if wagon_type == "defense" else 1


static func wagon_armor_cap(wagon_type: String) -> int:
	return DEFENSE_WAGON_ARMOR_CAP if wagon_type == "defense" else WAGON_ARMOR_CAP


static func wagon_max_armor_reduction(wagon_type: String) -> float:
	return MAX_DEFENSE_ARMOR_REDUCTION if wagon_type == "defense" else MAX_STANDARD_ARMOR_REDUCTION


static func turret_cap(category: String) -> int:
	match category:
		"damage":
			return TURRET_DAMAGE_CAP
		"rate":
			return TURRET_RATE_CAP
		"range":
			return TURRET_RANGE_CAP
	return 10


static func roman(n: int) -> String:
	if n >= 1 and n < ROMAN.size():
		return ROMAN[n]
	return str(n)


static func tier_index(upgrades: int, tier_size: int, is_survival: bool) -> int:
	var sz := maxi(1, tier_size)
	if not is_survival:
		return 0
	return maxi(0, upgrades) / sz


static func tier_name(tier: int) -> String:
	if tier <= 0:
		return "Standard"
	return "Maîtrise " + roman(tier)


static func tier_color(tier: int) -> Color:
	if tier <= 0:
		return TIER_COLORS[0]
	var extra_count := TIER_COLORS.size() - 1
	return TIER_COLORS[1 + ((tier - 1) % extra_count)]


## Calcule l'état d'affichage des cases pour un compteur d'améliorations donné.
## Si max_upgrades > 0, borne l'affichage à ce plafond absolu (ex. cadence d'une arme).
static func progress_info(upgrades: int, tier_size: int, is_survival: bool, hard_capped := false, max_upgrades := -1) -> Dictionary:
	var sz := maxi(1, tier_size)
	var raw_count := maxi(0, upgrades)
	if max_upgrades > 0:
		var cap_total := max_upgrades
		var count := mini(raw_count, cap_total)
		var has_mastery := is_survival and cap_total > sz
		var is_max := hard_capped or count >= cap_total
		if not has_mastery:
			var eff_sz := mini(sz, cap_total)
			var filled := eff_sz if is_max else clampi(count, 0, eff_sz)
			return {
				"count": count,
				"raw_count": raw_count,
				"max_count": cap_total,
				"tier": 0,
				"tier_name": tier_name(0),
				"tier_color": tier_color(0),
				"tier_size": eff_sz,
				"filled": filled,
				"is_max": is_max,
				"mastery_allowed": false,
				"next_index": -1 if is_max else filled,
			}
		var t := ((cap_total - 1) / sz) if is_max else (count / sz)
		var tier_start := t * sz
		var tier_end := mini(tier_start + sz, cap_total)
		var eff_sz := maxi(1, tier_end - tier_start)
		var filled := eff_sz if is_max else clampi(count - tier_start, 0, eff_sz)
		return {
			"count": cap_total if is_max else count,
			"raw_count": raw_count,
			"max_count": cap_total,
			"tier": t,
			"tier_name": tier_name(t),
			"tier_color": tier_color(t),
			"tier_size": eff_sz,
			"filled": filled,
			"is_max": is_max,
			"mastery_allowed": true,
			"next_index": -1 if is_max else filled,
		}
	var mastery_allowed := is_survival and not hard_capped
	var t := (raw_count / sz) if mastery_allowed else 0
	var is_max := (not mastery_allowed) and raw_count >= sz
	var filled := sz if is_max else (raw_count % sz if mastery_allowed else clampi(raw_count, 0, sz))
	return {
		"count": raw_count,
		"raw_count": raw_count,
		"max_count": sz,
		"tier": t,
		"tier_name": tier_name(t),
		"tier_color": tier_color(t),
		"tier_size": sz,
		"filled": filled,
		"is_max": is_max,
		"mastery_allowed": mastery_allowed,
		"next_index": -1 if is_max else filled,
	}


## Multiplicateur de coût appliqué après l'achat d'index `next_count` (1-based).
static func cost_multiplier_for_tier(tier: int, is_survival: bool) -> float:
	if not is_survival or tier <= 0:
		return STANDARD_COST_MULT
	return float(MASTERY_COST_MULTS[mini(tier, MASTERY_COST_MULTS.size() - 1)])


static func next_cost(current_cost: int, upgrades_after: int, tier_size: int, is_survival: bool) -> int:
	var t := tier_index(upgrades_after, tier_size, is_survival)
	var mult := cost_multiplier_for_tier(t, is_survival)
	var computed := float(maxi(1, current_cost)) * mult
	return clampi(ceili(computed), 1, MAX_COST_CAP)


# --- Gains unitaires avec rendements décroissants en Survie ---

static func _step_by_tier(tier: int, table: Array) -> float:
	if tier <= 0:
		return float(table[0])
	return float(table[mini(tier, table.size() - 1)])


static func production_step(tier: int) -> float:
	return _step_by_tier(tier, [1.0, 0.7, 0.5, 0.35])


static func storage_step(tier: int) -> int:
	return int(_step_by_tier(tier, [50, 35, 25, 20]))


static func hp_step(tier: int) -> int:
	return int(_step_by_tier(tier, [25, 20, 15, 12]))


static func damage_step(tier: int) -> int:
	return int(_step_by_tier(tier, [5, 4, 3, 2]))


static func range_step(tier: int) -> int:
	return int(_step_by_tier(tier, [50, 30, 20, 15]))


static func rate_step(_tier: int) -> float:
	return 0.50


static func rate_cost_at(level: int) -> int:
	var cost := TurretStats.BASE_RATE_COST
	for _i in range(maxi(0, level)):
		cost = clampi(ceili(float(cost) * RATE_COST_MULT), 1, MAX_COST_CAP)
	return cost


static func repair_step(tier: int) -> float:
	return _step_by_tier(tier, [1.0, 0.7, 0.5, 0.35])


static func energy_step(tier: int) -> float:
	return _step_by_tier(tier, [10.0, 7.0, 5.0, 3.0])


static func refining_step(tier: int) -> float:
	return _step_by_tier(tier, [1.0, 0.5, 0.35, 0.25])


# --- Sommes cumulées déterministes (évite toute dérive et tout dépassement) ---

static func sum_float_steps(upgrades: int, tier_size: int, table: Array) -> float:
	var n := maxi(0, upgrades)
	var sz := maxi(1, tier_size)
	var total := 0.0
	var remaining := n
	var t := 0
	while remaining > 0:
		var chunk := mini(remaining, sz) if t < table.size() - 1 else remaining
		total += float(chunk) * float(table[mini(t, table.size() - 1)])
		remaining -= chunk
		t += 1
	return total


static func sum_int_steps(upgrades: int, tier_size: int, table: Array) -> int:
	var n := maxi(0, upgrades)
	var sz := maxi(1, tier_size)
	var total := 0
	var remaining := n
	var t := 0
	while remaining > 0:
		var chunk := mini(remaining, sz) if t < table.size() - 1 else remaining
		total += chunk * int(table[mini(t, table.size() - 1)])
		remaining -= chunk
		t += 1
	return total


static func refining_stack_weight(rank_index: int) -> float:
	if rank_index < 0:
		return 0.0
	return float(REFINING_STACK_WEIGHTS[mini(rank_index, REFINING_STACK_WEIGHTS.size() - 1)])


static func _sum_campaign_and_mastery_float(upgrades: int, campaign_steps: Array, mastery_steps: Array, tier_size: int) -> float:
	var n := maxi(0, upgrades)
	var camp_len := campaign_steps.size()
	var total := 0.0
	var camp_take := mini(n, camp_len)
	for i in camp_take:
		total += float(campaign_steps[i])
	if n > camp_len:
		total += sum_float_steps(n - camp_len, tier_size, mastery_steps)
	return total


static func _sum_campaign_and_mastery_int(upgrades: int, campaign_steps: Array, mastery_steps: Array, tier_size: int) -> int:
	var n := maxi(0, upgrades)
	var camp_len := campaign_steps.size()
	var total := 0
	var camp_take := mini(n, camp_len)
	for i in camp_take:
		total += int(campaign_steps[i])
	if n > camp_len:
		total += sum_int_steps(n - camp_len, tier_size, mastery_steps)
	return total


static func effective_production_bonus(upgrades: int) -> float:
	return 1.0 + _sum_campaign_and_mastery_float(upgrades, PROD_CAMPAIGN_STEPS, PROD_MASTERY_STEPS, WAGON_ROLE_CAP)


static func effective_storage_total(upgrades: int) -> int:
	return Wagon.BASE_STORAGE_CAPACITY + _sum_campaign_and_mastery_int(upgrades, STORAGE_CAMPAIGN_STEPS, STORAGE_MASTERY_STEPS, WAGON_ROLE_CAP)


static func effective_repair_rate(upgrades: int) -> float:
	return 1.0 + sum_float_steps(upgrades, WAGON_ROLE_CAP, [0.4, 0.28, 0.2, 0.14])


static func effective_energy_bonus_pct(upgrades: int) -> float:
	return 10.0 + sum_float_steps(upgrades, WAGON_ROLE_CAP, [5.0, 3.5, 2.5, 1.5])


static func effective_refining_raw(upgrades: int) -> float:
	return REFINING_BASE_BONUS + _sum_campaign_and_mastery_float(upgrades, REFINING_CAMPAIGN_STEPS, REFINING_MASTERY_STEPS, WAGON_ROLE_CAP)


static func effective_refining_bonus(upgrades: int) -> float:
	return effective_refining_raw(upgrades)


static func effective_hp_bonus(upgrades: int, tier_size: int) -> int:
	return sum_int_steps(upgrades, tier_size, [25, 20, 15, 12])


static func effective_damage_bonus(upgrades: int) -> int:
	return sum_int_steps(upgrades, TURRET_DAMAGE_CAP, [5, 4, 3, 2])


static func effective_range_bonus(upgrades: int) -> int:
	return sum_int_steps(upgrades, TURRET_RANGE_CAP, [50, 30, 20, 15])


static func effective_rate_bonus(upgrades: int, weapon_kind: int = 0) -> float:
	# L'Antiaérien (base 0,45 s) gagne +0,25 par niveau afin d'atteindre 0,20 s (5,00 tirs/s)
	# exactement au niveau 5/5, comme toutes les autres armes (+0,50 par niveau -> +2,50 au niveau 5/5).
	var step := 0.25 if weapon_kind == 5 else 0.50
	return float(clampi(upgrades, 0, TURRET_RATE_CAP)) * step


static func role_upgrade_title(wagon_type: String) -> String:
	match wagon_type:
		Wagon.TYPE_PRODUCTION:
			return "Production"
		Wagon.TYPE_STORAGE:
			return "Capacité de stockage"
		"defense":
			return "Blindage intégré"
		"reparation":
			return "Cadence de réparation"
		"energie":
			return "Amplification d'énergie"
		"raffinage":
			return "Raffinage commercial"
	return "Fonction principale"


static func role_stat_name(wagon_type: String) -> String:
	match wagon_type:
		Wagon.TYPE_PRODUCTION:
			return "Production"
		Wagon.TYPE_STORAGE:
			return "Capacité"
		"defense":
			return "Bonus de blindage"
		"reparation":
			return "Réparation"
		"energie":
			return "Bonus de cadence"
		"raffinage":
			return "Bonus de vente"
	return "Efficacité"
