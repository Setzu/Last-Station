class_name Wagon
## Un wagon du train : entité indépendante possédant son propre
## identifiant, son type, son niveau, ses statistiques et son coût
## d'amélioration. La production totale et la capacité de stockage
## du train sont la somme des contributions de ses wagons.
extends RefCounted

## Temps de simulation à partir duquel la réparation en trajet peut reprendre.
var auto_repair_after := 0.0

## Type : produit des ressources (1 res/s par niveau).
const TYPE_PRODUCTION := "production"
## Type : fournit de la capacité de stockage (base 100, +50 par niveau).
const TYPE_STORAGE := "stockage"

## Production par niveau (ressources/s) d'un wagon de production.
const PRODUCTION_PER_LEVEL := 1
## Capacité de base d'un wagon de stockage (niveau 1).
const BASE_STORAGE_CAPACITY := 100
## Capacité ajoutée par niveau au-delà du premier (stockage).
const STORAGE_INCREMENT_PER_LEVEL := 50

## Coût de la première amélioration (passage au niveau 2), par type.
const BASE_PRODUCTION_UPGRADE_COST := 150
const BASE_STORAGE_UPGRADE_COST := 150
const BASE_REFINING_UPGRADE_COST := 300
## Multiplicateur de coût appliqué après chaque amélioration (×1.4),
## commun aux améliorations de niveau et aux achats de résistance.
const UPGRADE_COST_MULTIPLIER := UpgradeConfig.STANDARD_COST_MULT

## Points de vie maxima d'un wagon à la création.
const BASE_MAX_HP := 100
## Points de vie maxima ajoutés par achat de résistance.
const RESISTANCE_HP_PER_LEVEL := 25
## Coût du premier achat de résistance (pièces).
const BASE_RESISTANCE_COST := 100
## Prix de réparation d'un point de vie manquant (pièces).
const REPAIR_COST_PER_HP := 2

## Blindage : le niveau 1 n'offre aucune réduction de dégâts ;
## chaque niveau supérieur ajoute 10 %, jusqu'à 50 % au niveau maximum.
const ARMOR_REDUCTION_PER_LEVEL := 0.10
const DEFENSE_ARMOR_PER_ROLE_LEVEL := 0.04 # 10 niveaux × 4 % = +40 % (20 % base -> 60 % max).
const MAX_ARMOR_LEVEL := 6
## Coût du premier achat de blindage (pièces).
const BASE_ARMOR_COST := 200

## Types reconnus par le jeu (et par la sauvegarde).
const KNOWN_TYPES := [TYPE_PRODUCTION, TYPE_STORAGE, "defense", "reparation", "energie", "raffinage"]

## Identifiant unique du wagon dans le train.
var id := ""
## Type du wagon (l'un des KNOWN_TYPES).
var type := TYPE_PRODUCTION
## Niveau général (1 = niveau de base).
var level := 1
## Compteurs d'améliorations indépendantes achetées (0 à la création).
var role_upgrades := 0
var hp_upgrades := 0
var armor_upgrades := 0
## Coût du prochain niveau d'amélioration de la fonction principale (pièces).
var upgrade_cost := BASE_PRODUCTION_UPGRADE_COST
## Points de vie maxima du wagon (100 à la création, 200 pour défense).
var max_hp := BASE_MAX_HP
## Points de vie actuels (pleins à la création).
var hp := BASE_MAX_HP
## Coût du prochain achat de résistance (pièces).
var resistance_cost := BASE_RESISTANCE_COST

## Blindage : niveau courant (1 = aucune réduction, 3 = défense à l'achat)
## et coût du prochain niveau de blindage.
var armor_level := 1
var armor_cost := BASE_ARMOR_COST
## Mitrailleuse automatique montée sur l'emplacement libre du wagon
## (null = emplacement libre, aucune mitrailleuse installée).
var turret_stats: TurretStats
var second_turret_stats: TurretStats


## Wagons initiaux d'une nouvelle partie : un wagon de production
## et un wagon de stockage, tous deux au niveau 1 et aux coûts de base.
static func create_initial_wagons() -> Array[Wagon]:
	var wagons: Array[Wagon] = []
	var production := Wagon.new()
	production.id = "production_1"
	production.type = TYPE_PRODUCTION
	production.upgrade_cost = BASE_PRODUCTION_UPGRADE_COST
	wagons.append(production)
	var storage := Wagon.new()
	storage.id = "stockage_1"
	storage.type = TYPE_STORAGE
	storage.upgrade_cost = BASE_STORAGE_UPGRADE_COST
	wagons.append(storage)
	return wagons


## Le wagon est-il détruit (plus aucun point de vie) ? Il perd alors sa
## fonction (production ou stockage) jusqu'à sa réparation en station.
func is_destroyed() -> bool:
	return hp <= 0


func effective_role_upgrades() -> int:
	return maxi(role_upgrades, maxi(0, level - 1))


## Production exacte (ressources/s) avec rendements décroissants en Survie.
func production_per_second_exact() -> float:
	if type != TYPE_PRODUCTION or is_destroyed():
		return 0.0
	return UpgradeConfig.effective_production_bonus(effective_role_upgrades())


func production_at(upgrades: int) -> float:
	if type != TYPE_PRODUCTION:
		return 0.0
	return UpgradeConfig.effective_production_bonus(upgrades)


## Production (ressources/s) apportée par ce wagon (0 s'il est détruit).
func production_per_second() -> int:
	return roundi(production_per_second_exact())


## Capacité de stockage apportée par ce wagon (0 s'il est détruit).
func storage_capacity() -> int:
	if type != TYPE_STORAGE or is_destroyed():
		return 0
	return storage_at(role_upgrades)


func storage_at(upgrades: int) -> int:
	if type != TYPE_STORAGE:
		return 0
	return UpgradeConfig.effective_storage_total(upgrades)


func repair_rate_at(upgrades: int) -> float:
	if type != "reparation":
		return 0.0
	return UpgradeConfig.effective_repair_rate(upgrades)


func energy_bonus_pct_at(upgrades: int) -> float:
	if type != "energie":
		return 0.0
	return UpgradeConfig.effective_energy_bonus_pct(upgrades)


func refining_bonus_at(upgrades: int) -> float:
	if type != "raffinage":
		return 0.0
	return UpgradeConfig.effective_refining_bonus(upgrades)


func max_hp_at(upgrades: int) -> int:
	return UpgradeConfig.wagon_base_hp(type) + UpgradeConfig.effective_hp_bonus(upgrades, UpgradeConfig.WAGON_HP_CAP)


func armor_reduction_at(p_armor_level: int, p_role_upgrades: int) -> float:
	var cap := UpgradeConfig.wagon_max_armor_reduction(type)
	var base := float(maxi(0, p_armor_level - 1)) * ARMOR_REDUCTION_PER_LEVEL
	var defense_bonus := (DEFENSE_ARMOR_PER_ROLE_LEVEL * float(maxi(0, p_role_upgrades))) if type == "defense" else 0.0
	return minf(base + defense_bonus, cap)


func can_upgrade_role(is_survival: bool) -> bool:
	if type == "defense":
		var cap_red := UpgradeConfig.wagon_max_armor_reduction(type)
		return role_upgrades < UpgradeConfig.wagon_role_cap(type) and armor_reduction() < cap_red - 0.0005
	return is_survival or role_upgrades < UpgradeConfig.wagon_role_cap(type)


func can_upgrade_hp(is_survival: bool) -> bool:
	return is_survival or hp_upgrades < UpgradeConfig.WAGON_HP_CAP


## Passe le wagon au niveau suivant et applique la règle de coût.
## À appeler uniquement si le joueur peut payer `upgrade_cost`.
func upgrade(is_survival := false) -> Dictionary:
	if not can_upgrade_role(is_survival):
		return {"ok": false, "new_count": role_upgrades, "tier_up": false, "new_tier": 0, "hit_max": true}
	var cap := UpgradeConfig.wagon_role_cap(type)
	var endless := is_survival and type != "defense"
	var prev_tier := UpgradeConfig.tier_index(role_upgrades, cap, endless)
	role_upgrades += 1
	level = 1 + role_upgrades
	upgrade_cost = UpgradeConfig.next_cost(upgrade_cost, role_upgrades, cap, endless)
	var new_tier := UpgradeConfig.tier_index(role_upgrades, cap, endless)
	return {
		"ok": true,
		"new_count": role_upgrades,
		"tier_up": endless and new_tier > prev_tier,
		"new_tier": new_tier,
		"hit_max": not can_upgrade_role(is_survival),
	}


## Achète un point de résistance : +25 PV maxima en Standard (puis rendements
## décroissants en Survie). À appeler uniquement si le joueur peut payer `resistance_cost`.
func buy_resistance(heal_current := true, is_survival := false) -> Dictionary:
	if not can_upgrade_hp(is_survival):
		return {"ok": false, "new_count": hp_upgrades, "tier_up": false, "new_tier": 0, "hit_max": true}
	var cap := UpgradeConfig.WAGON_HP_CAP
	var prev_tier := UpgradeConfig.tier_index(hp_upgrades, cap, is_survival)
	var gain := UpgradeConfig.hp_step(prev_tier if is_survival else 0)
	hp_upgrades += 1
	max_hp += gain
	if heal_current and hp > 0:
		hp += gain
	resistance_cost = UpgradeConfig.next_cost(resistance_cost, hp_upgrades, cap, is_survival)
	var new_tier := UpgradeConfig.tier_index(hp_upgrades, cap, is_survival)
	return {
		"ok": true,
		"new_count": hp_upgrades,
		"gain": gain,
		"tier_up": is_survival and new_tier > prev_tier,
		"new_tier": new_tier,
		"hit_max": not can_upgrade_hp(is_survival),
	}


## Coût de la réparation complète (2 $ par point de vie manquant).
func repair_cost() -> int:
	return (max_hp - hp) * REPAIR_COST_PER_HP


## Réduction des dégâts du blindage courant, plafonnée de façon absolue
## à 50 % (wagons standards) ou 60 % (wagon de défense).
func armor_reduction() -> float:
	return armor_reduction_at(armor_level, role_upgrades)


## Le blindage peut encore être amélioré ? (Plafond absolu dans les deux modes.)
func can_upgrade_armor() -> bool:
	var cap_purchases := UpgradeConfig.wagon_armor_cap(type)
	var cap_reduction := UpgradeConfig.wagon_max_armor_reduction(type)
	return armor_upgrades < cap_purchases and armor_level < MAX_ARMOR_LEVEL and armor_reduction() < cap_reduction - 0.0005


## Indique si toutes les améliorations permanentes applicables au wagon
## ont atteint leur plafond de Campagne (armement inclus).
func is_maxed_campaign() -> bool:
	if can_upgrade_role(false) or can_upgrade_hp(false) or can_upgrade_armor():
		return false
	if turret_stats == null or not turret_stats.is_maxed_campaign():
		return false
	if type == "defense":
		if second_turret_stats == null or not second_turret_stats.is_maxed_campaign():
			return false
	return true


## Achète un niveau de blindage (plafond absolu dans les deux modes).
func buy_armor() -> Dictionary:
	if not can_upgrade_armor():
		return {"ok": false, "new_count": armor_upgrades, "hit_max": true}
	armor_upgrades += 1
	armor_level = mini(MAX_ARMOR_LEVEL, armor_level + 1)
	armor_cost = clampi(ceili(float(armor_cost) * UPGRADE_COST_MULTIPLIER), 1, UpgradeConfig.MAX_COST_CAP)
	return {
		"ok": true,
		"new_count": armor_upgrades,
		"hit_max": not can_upgrade_armor(),
	}


## Libellé du type, pour l'affichage.
func type_label() -> String:
	match type:
		TYPE_PRODUCTION:
			return "Wagon de production"
		TYPE_STORAGE:
			return "Wagon de stockage"
	return "Wagon " + str({"defense": "de défense", "energie": "d'énergie", "reparation": "de réparation", "raffinage": "de raffinage"}.get(type, type.capitalize()))


## Statistiques lisibles, pour le panneau de gestion (état, production ou
## capacité, points de vie, blindage et mitrailleuse).
func stats_text(include_hp := true) -> String:
	var state := ""
	if is_destroyed():
		state = "DÉTRUIT — inactif jusqu'à la réparation en station\n"
	var base := ""
	match type:
		TYPE_PRODUCTION:
			base = "Production : %d / s" % production_per_second()
		TYPE_STORAGE:
			base = "Capacité : %d ressources" % storage_capacity()
	if type == "defense":
		base = "Blindage renforcé (+4 points/niveau, max. 60 %)"
	elif type == "reparation":
		base = "Réparation : %s PV/s" % str(repair_rate_at(effective_role_upgrades()))
	elif type == "energie":
		base = "Cadence adjacente : +%s %%" % str(energy_bonus_pct_at(effective_role_upgrades()))
	elif type == "raffinage":
		base = "Valeur de vente : +%.2f $/ressource" % refining_bonus_at(effective_role_upgrades())
	var armor := "Blindage : niveau %d — %d %% de protection" % [armor_level, roundi(armor_reduction() * 100.0)]
	var turret := "Mitrailleuse : emplacement libre"
	if turret_stats != null:
		turret = turret_stats.stats_text()
	if type == "defense":
		turret = "T1 : " + turret + "\nT2 : " + (second_turret_stats.stats_text() if second_turret_stats != null else "emplacement libre")
	var health := "PV : %d / %d\n" % [hp, max_hp] if include_hp else ""
	return state + (base + "\n" if base != "" else "") + health + armor + "\n" + turret


## Sérialise le wagon pour la sauvegarde.
func to_dict() -> Dictionary:
	var d := {
		"id": id,
		"type": type,
		"level": level,
		"role_upgrades": role_upgrades,
		"hp_upgrades": hp_upgrades,
		"armor_upgrades": armor_upgrades,
		"upgrade_cost": upgrade_cost,
		"max_hp": max_hp,
		"hp": hp,
		"resistance_cost": resistance_cost,
		"armor_level": armor_level,
		"armor_cost": armor_cost,
	}
	if turret_stats != null:
		d["turret"] = turret_stats.to_dict()
	if second_turret_stats != null:
		d["turret2"] = second_turret_stats.to_dict()
	return d


## Vérifie qu'un dictionnaire représente un wagon valide.
static func is_valid_dict(data: Dictionary) -> bool:
	if not data.has("id") or not data.has("type") or not data.has("level") or not data.has("upgrade_cost"):
		return false
	if not (data["id"] is String) or String(data["id"]) == "":
		return false
	if not (data["type"] is String) or not (data["type"] as String) in KNOWN_TYPES:
		return false
	if not (data["level"] is int or data["level"] is float) or int(data["level"]) < 1:
		return false
	if not (data["upgrade_cost"] is int or data["upgrade_cost"] is float) or int(data["upgrade_cost"]) < 1:
		return false
	if not (data["max_hp"] is int or data["max_hp"] is float) or int(data["max_hp"]) < 1:
		return false
	if not (data["hp"] is int or data["hp"] is float) or int(data["hp"]) < 0:
		return false
	if not (data["resistance_cost"] is int or data["resistance_cost"] is float) or int(data["resistance_cost"]) < 1:
		return false
	if not (data["armor_level"] is int or data["armor_level"] is float) or int(data["armor_level"]) < 1:
		return false
	if not (data["armor_cost"] is int or data["armor_cost"] is float) or int(data["armor_cost"]) < 1:
		return false
	return true


## Crée un wagon à partir de sa sauvegarde (null si les données sont invalides).
static func from_dict(data: Dictionary) -> Wagon:
	if not is_valid_dict(data):
		return null
	var wagon := Wagon.new()
	wagon.id = data["id"]
	wagon.type = data["type"]
	wagon.level = int(data["level"])
	# Reconstitue les compteurs indépendants avec prudence depuis les anciennes sauvegardes.
	var base_hp := UpgradeConfig.wagon_base_hp(wagon.type)
	var base_armor_lvl := UpgradeConfig.wagon_base_armor_level(wagon.type)
	if data.has("role_upgrades"):
		wagon.role_upgrades = maxi(0, int(data["role_upgrades"]))
	else:
		wagon.role_upgrades = maxi(0, wagon.level - 1)
	wagon.level = maxi(wagon.level, 1 + wagon.role_upgrades)
	wagon.upgrade_cost = clampi(int(data["upgrade_cost"]), 1, UpgradeConfig.MAX_COST_CAP)
	wagon.max_hp = maxi(int(data["max_hp"]), BASE_MAX_HP)
	if data.has("hp_upgrades"):
		wagon.hp_upgrades = maxi(0, int(data["hp_upgrades"]))
	else:
		wagon.hp_upgrades = maxi(0, int(roundi(float(maxi(0, wagon.max_hp - base_hp)) / float(RESISTANCE_HP_PER_LEVEL))))
	wagon.hp = clampi(int(data["hp"]), 0, wagon.max_hp)
	wagon.resistance_cost = clampi(maxi(int(data["resistance_cost"]), BASE_RESISTANCE_COST), 1, UpgradeConfig.MAX_COST_CAP)
	wagon.armor_level = clampi(int(data["armor_level"]), 1, MAX_ARMOR_LEVEL)
	if data.has("armor_upgrades"):
		wagon.armor_upgrades = clampi(int(data["armor_upgrades"]), 0, UpgradeConfig.wagon_armor_cap(wagon.type))
	else:
		wagon.armor_upgrades = clampi(wagon.armor_level - base_armor_lvl, 0, UpgradeConfig.wagon_armor_cap(wagon.type))
	wagon.armor_cost = clampi(maxi(int(data["armor_cost"]), BASE_ARMOR_COST), 1, UpgradeConfig.MAX_COST_CAP)
	if data.has("turret") and (data["turret"] is Dictionary) and not (data["turret"] as Dictionary).is_empty():
		wagon.turret_stats = TurretStats.from_dict(data["turret"])
	if wagon.type == "defense" and data.get("turret2") is Dictionary:
		wagon.second_turret_stats = TurretStats.from_dict(data["turret2"])
	return wagon

static func role_description(kind: String) -> String:
	match kind:
		"production": return "Produit des ressources uniquement pendant les trajets (rendements décroissants jusqu'à 7,25 res/s en Campagne)."
		"stockage": return "Augmente la capacité de stockage du train (de 100 à 500 places en Campagne)."
		"defense": return "Wagon renforcé : 200 PV et 20 % de blindage à l'achat, deux tourelles et +4 points de blindage par niveau (10 niveaux, max. 60 %)."
		"reparation": return "Répare un wagon à la fois après 3 s sans impact sur ce wagon. De 1 à 5 PV/s en Campagne."
		"energie": return "Accélère les tourelles adjacentes de 10 % au départ, puis de 5 points par amélioration standard."
		"raffinage": return "Augmente le prix de vente (+0,50 $/res au départ, jusqu'à +3,60 $/res en Campagne ; cumul dégressif sur plusieurs wagons)."
	return "Wagon du convoi."

