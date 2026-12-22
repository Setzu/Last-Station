class_name TurretStats
extends RefCounted
## Statistiques d'une mitrailleuse automatique installée sur un wagon.
## Trois catégories d'amélioration indépendantes : dégâts par balle,
## cadence de tir et portée. Chaque achat augmente le niveau de sa
## catégorie et fait monter son coût suivant de 40 % (COST_GROWTH).
##
## La mitrailleuse de la locomotive utilise directement les valeurs de
## base ci-dessous (voir Turret), sans amélioration.

## Coût d'installation d'une mitrailleuse sur l'emplacement d'un wagon.
const INSTALL_COST := 500

## Dégâts de base par balle, gain par niveau, coût du 1er niveau.
const BASE_DAMAGE := 10
const DAMAGE_STEP := 5
const BASE_DAMAGE_COST := 150

## Cadence de base (secondes entre deux tirs), gain par niveau, coût.
## 5 niveaux harmonisés sur toutes les armes (480 $ × 1,96^n = 13 973 $ au total,
## équivalent aux anciens 10 niveaux à 200 $ × 1,4^n = 13 984 $).
const BASE_FIRE_INTERVAL := 0.9
const RATE_STEP := 0.50
const BASE_RATE_COST := 480

## Portée de base (px), gain par niveau, coût.
const BASE_RANGE := 300
const RANGE_STEP := 50
const BASE_RANGE_COST := 100

## Facteur appliqué au coût après chaque niveau acheté.
const COST_GROWTH := UpgradeConfig.STANDARD_COST_MULT
## Intervalle minimal entre tirs (secondes), bornant la cadence.
const MIN_FIRE_INTERVAL := 0.2


const NAMES := ["Mitrailleuse", "Canon lourd", "Missiles", "Laser", "Tesla", "Antiaérien"]
const PRICES := [500, 1400, 2200, 2800, 3500, 1800]
const UNLOCKS := [1, 5, 10, 15, 20, 8]
const COLORS := ["ffd65c", "ff9a54", "f36b48", "65eaff", "b899ff", "a5e88b"]
var kind := 0
var damage_level := 0
var damage_cost := BASE_DAMAGE_COST
var rate_level := 0
var rate_cost := BASE_RATE_COST
var range_level := 0
var range_cost := BASE_RANGE_COST


## Dégâts par balle courants.
func damage() -> int:
	return damage_at(damage_level)


func damage_at(lvl: int) -> int:
	return int([10, 48, 34, 16, 18, 8][kind]) + UpgradeConfig.effective_damage_bonus(lvl)


## Intervalle entre deux tirs (secondes), borné par MIN_FIRE_INTERVAL.
func fire_interval() -> float:
	return fire_interval_at(rate_level)


func fire_interval_at(lvl: int) -> float:
	return maxf(MIN_FIRE_INTERVAL, float([BASE_FIRE_INTERVAL, 2.2, 2.0, 0.8, 1.4, 0.45][kind]) / (1.0 + UpgradeConfig.effective_rate_bonus(lvl, kind)))


## Tirs par seconde courants (pour l'affichage).
func shots_per_sec() -> float:
	return shots_per_sec_at(rate_level)


func shots_per_sec_at(lvl: int) -> float:
	return 1.0 / fire_interval_at(lvl)


## Portée de tir (px).
func target_range() -> float:
	return target_range_at(range_level)


func target_range_at(lvl: int) -> float:
	return float([300, 380, 420, 350, 220, 400][kind]) + float(UpgradeConfig.effective_range_bonus(lvl))


func level_of(category: String) -> int:
	match category:
		"damage":
			return damage_level
		"rate":
			return rate_level
		"range":
			return range_level
	return 0


func is_rate_hard_capped() -> bool:
	return rate_level >= UpgradeConfig.TURRET_RATE_CAP or fire_interval() <= MIN_FIRE_INTERVAL + 0.0005


func is_hard_capped(category: String) -> bool:
	return category == "rate" and is_rate_hard_capped()


## Niveau minimal de cadence atteignant le plafond pour cette arme (5 pour toutes les armes).
func rate_hard_cap_level() -> int:
	var lvl := 0
	while lvl < UpgradeConfig.TURRET_RATE_CAP and fire_interval_at(lvl) > MIN_FIRE_INTERVAL + 0.0005:
		lvl += 1
	return lvl


## Plafond d'améliorations effectif de la catégorie pour l'arme équipée.
func effective_cap(category: String, _is_survival := false) -> int:
	var base_cap := UpgradeConfig.turret_cap(category)
	if category != "rate":
		return base_cap
	return mini(base_cap, rate_hard_cap_level())


func can_upgrade(category: String, is_survival: bool) -> bool:
	var lvl := level_of(category)
	var cap := UpgradeConfig.turret_cap(category)
	if category == "rate":
		return lvl < cap and not is_rate_hard_capped()
	return is_survival or lvl < cap


func is_maxed_campaign() -> bool:
	return not can_upgrade("damage", false) and not can_upgrade("rate", false) and not can_upgrade("range", false)


## Renvoie le coût du prochain niveau de la catégorie ("damage",
## "rate" ou "range").
func cost_of(category: String) -> int:
	match category:
		"damage":
			return damage_cost
		"rate":
			return rate_cost
		"range":
			return range_cost
	return 0


## Avance d'un niveau la catégorie indiquée et fait monter son coût.
## L'appelant vérifie et applique le paiement.
func buy(category: String, is_survival := false) -> Dictionary:
	if not can_upgrade(category, is_survival):
		return {"ok": false, "new_level": level_of(category), "tier_up": false, "new_tier": 0, "hit_max": true}
	var cap := UpgradeConfig.turret_cap(category)
	var endless := is_survival and category != "rate"
	var prev_lvl := level_of(category)
	var prev_tier := UpgradeConfig.tier_index(prev_lvl, cap, endless)
	var new_lvl := prev_lvl + 1
	match category:
		"damage":
			damage_level = new_lvl
			damage_cost = UpgradeConfig.next_cost(damage_cost, new_lvl, cap, endless)
		"rate":
			rate_level = new_lvl
			rate_cost = UpgradeConfig.rate_cost_at(new_lvl)
		"range":
			range_level = new_lvl
			range_cost = UpgradeConfig.next_cost(range_cost, new_lvl, cap, endless)
	var new_tier := UpgradeConfig.tier_index(new_lvl, cap, endless)
	return {
		"ok": true,
		"new_level": new_lvl,
		"tier_up": endless and new_tier > prev_tier,
		"new_tier": new_tier,
		"hit_max": not can_upgrade(category, is_survival),
	}


## Résumé court pour le panneau d'informations du wagon.
func stats_text() -> String:
	return "%s : dégâts %d — %.2f tirs/s — portée %d px" % [NAMES[kind],
		damage(), shots_per_sec(), roundi(target_range()),
	]


## Sérialise les statistiques pour la sauvegarde.
func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"damage_level": damage_level,
		"damage_cost": damage_cost,
		"rate_level": rate_level,
		"rate_cost": rate_cost,
		"rate_schema": 2,
		"range_level": range_level,
		"range_cost": range_cost,
	}


## Reconstruit les statistiques depuis une sauvegarde (migre les anciens 10 niveaux de cadence).
static func from_dict(data: Dictionary) -> TurretStats:
	var s := TurretStats.new()
	s.kind = clampi(int(data.get("kind", 0)), 0, 5)
	s.damage_level = maxi(0, int(data.get("damage_level", 0)))
	s.damage_cost = clampi(int(data.get("damage_cost", BASE_DAMAGE_COST)), 1, UpgradeConfig.MAX_COST_CAP)
	var raw_rate_lvl := maxi(0, int(data.get("rate_level", 0)))
	if int(data.get("rate_schema", 1)) < 2:
		if raw_rate_lvl == 0:
			s.rate_level = 0
		elif s.kind == 5:
			s.rate_level = clampi(raw_rate_lvl, 0, UpgradeConfig.TURRET_RATE_CAP)
		else:
			s.rate_level = clampi(ceili(float(raw_rate_lvl) * 0.5), 1, UpgradeConfig.TURRET_RATE_CAP)
		s.rate_cost = UpgradeConfig.rate_cost_at(s.rate_level)
	else:
		s.rate_level = clampi(raw_rate_lvl, 0, UpgradeConfig.TURRET_RATE_CAP)
		s.rate_cost = clampi(int(data.get("rate_cost", UpgradeConfig.rate_cost_at(s.rate_level))), 1, UpgradeConfig.MAX_COST_CAP)
	s.range_level = maxi(0, int(data.get("range_level", 0)))
	s.range_cost = clampi(int(data.get("range_cost", BASE_RANGE_COST)), 1, UpgradeConfig.MAX_COST_CAP)
	return s
