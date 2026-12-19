class_name Wagon
## Un wagon du train : entité indépendante possédant son propre
## identifiant, son type, son niveau, ses statistiques et son coût
## d'amélioration. La production totale et la capacité de stockage
## du train sont la somme des contributions de ses wagons.
extends RefCounted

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
const BASE_PRODUCTION_UPGRADE_COST := 100
const BASE_STORAGE_UPGRADE_COST := 150
## Multiplicateur de coût appliqué après chaque amélioration (×1.5),
## commun aux améliorations de niveau et aux achats de résistance.
const UPGRADE_COST_MULTIPLIER := 1.5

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
const MAX_ARMOR_LEVEL := 6
## Coût du premier achat de blindage (pièces).
const BASE_ARMOR_COST := 200

## Types reconnus par le jeu (et par la sauvegarde).
const KNOWN_TYPES := [TYPE_PRODUCTION, TYPE_STORAGE, "defense", "reparation", "energie", "raffinage"]

## Identifiant unique du wagon dans le train.
var id := ""
## Type du wagon (l'un des KNOWN_TYPES).
var type := TYPE_PRODUCTION
## Niveau d'amélioration (1 = niveau de base).
var level := 1
## Coût du prochain niveau d'amélioration (pièces).
var upgrade_cost := BASE_PRODUCTION_UPGRADE_COST
## Points de vie maxima du wagon (100 à la création, +25 par résistance).
var max_hp := BASE_MAX_HP
## Points de vie actuels (pleins à la création).
var hp := BASE_MAX_HP
## Coût du prochain achat de résistance (pièces).
var resistance_cost := BASE_RESISTANCE_COST

## Blindage : niveau courant (1 = aucune réduction) et coût du
## prochain niveau de blindage.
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


## Production (ressources/s) apportée par ce wagon (0 s'il est détruit).
func production_per_second() -> int:
	if type != TYPE_PRODUCTION or is_destroyed():
		return 0
	return level * PRODUCTION_PER_LEVEL


## Capacité de stockage apportée par ce wagon (0 s'il est détruit).
func storage_capacity() -> int:
	if type != TYPE_STORAGE or is_destroyed():
		return 0
	return BASE_STORAGE_CAPACITY + (level - 1) * STORAGE_INCREMENT_PER_LEVEL


## Passe le wagon au niveau suivant et applique la règle de coût
## (×1.5, arrondi supérieur). À appeler uniquement si le joueur
## peut payer `upgrade_cost`.
func upgrade() -> void:
	level += 1
	upgrade_cost = ceili(upgrade_cost * UPGRADE_COST_MULTIPLIER)


## Achète un point de résistance : +25 PV maxima, et le coût suivant
## augmente de 50 % (×1.5, arrondi supérieur). À appeler uniquement
## si le joueur peut payer `resistance_cost`.
func buy_resistance() -> void:
	max_hp += RESISTANCE_HP_PER_LEVEL
	if hp > 0:
		hp += RESISTANCE_HP_PER_LEVEL
	resistance_cost = ceili(resistance_cost * UPGRADE_COST_MULTIPLIER)


## Coût de la réparation complète (2 $ par point de vie manquant).
func repair_cost() -> int:
	return (max_hp - hp) * REPAIR_COST_PER_HP


## Réduction des dégâts du blindage courant : 0.0 au niveau 1,
## +10 % par niveau supérieur, plafonnée à 50 % (niveau maximum).
func armor_reduction() -> float:
	return minf(float(armor_level - 1) * ARMOR_REDUCTION_PER_LEVEL + (0.05 * (level - 1) if type == "defense" else 0.0), 0.8 if type == "defense" else 0.5)


## Le blindage peut encore être amélioré ?
func can_upgrade_armor() -> bool:
	return armor_level < MAX_ARMOR_LEVEL and armor_reduction() < (0.8 if type == "defense" else 0.5)


## Achète un niveau de blindage (appelé par main.gd après contrôle de
## l'argent) : +10 % de réduction des dégâts, coût suivant majoré de 50 %.
func buy_armor() -> void:
	armor_level += 1
	armor_cost = ceili(armor_cost * UPGRADE_COST_MULTIPLIER)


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
func stats_text() -> String:
	var state := ""
	if is_destroyed():
		state = "DÉTRUIT — inactif jusqu'à la réparation en station\n"
	var base := ""
	match type:
		TYPE_PRODUCTION:
			base = "Production : %d ressource(s)/s" % production_per_second()
		TYPE_STORAGE:
			base = "Capacité : %d ressources" % storage_capacity()
	if type == "defense":
		base = "Blindage renforcé (+5 points/niveau)"
	elif type == "reparation":
		base = "Réparation : %d PV/s" % level
	elif type == "energie":
		base = "Cadence adjacente : +%d %%" % (level * 10)
	elif type == "raffinage":
		base = "Valeur de vente : +%d $/ressource" % level
	var armor := "Blindage : niveau %d — %d %% de protection" % [armor_level, roundi(armor_reduction() * 100.0)]
	var turret := "Mitrailleuse : emplacement libre"
	if turret_stats != null:
		turret = turret_stats.stats_text()
	if type == "defense":
		turret = "T1 : " + turret + "\nT2 : " + (second_turret_stats.stats_text() if second_turret_stats != null else "emplacement libre")
	if base == "":
		return state + "PV : %d / %d\n%s\n%s" % [hp, max_hp, armor, turret]
	return state + base + "\nPV : %d / %d\n%s\n%s" % [hp, max_hp, armor, turret]


## Sérialise le wagon pour la sauvegarde.
func to_dict() -> Dictionary:
	var d := {
		"id": id,
		"type": type,
		"level": level,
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
	wagon.upgrade_cost = int(data["upgrade_cost"])
	wagon.max_hp = maxi(int(data["max_hp"]), BASE_MAX_HP)
	wagon.hp = clampi(int(data["hp"]), 0, wagon.max_hp)
	wagon.resistance_cost = maxi(int(data["resistance_cost"]), BASE_RESISTANCE_COST)
	wagon.armor_level = clampi(int(data["armor_level"]), 1, MAX_ARMOR_LEVEL)
	wagon.armor_cost = maxi(int(data["armor_cost"]), BASE_ARMOR_COST)
	if data.has("turret") and (data["turret"] is Dictionary) and not (data["turret"] as Dictionary).is_empty():
		wagon.turret_stats = TurretStats.from_dict(data["turret"])
	if wagon.type == "defense" and data.get("turret2") is Dictionary:
		wagon.second_turret_stats = TurretStats.from_dict(data["turret2"])
	return wagon

static func role_description(kind: String) -> String:
	match kind:
		"production": return "Produit des ressources uniquement pendant les trajets. Chaque niveau ajoute 1 ressource/s."
		"stockage": return "Augmente la capacité de stockage du train. Chaque niveau supplémentaire ajoute 50 places."
		"defense": return "Wagon renforcé : 200 PV et 20 % de blindage à l'achat, deux tourelles et +5 points de blindage par niveau (max. 80 %)."
		"reparation": return "Répare les wagons endommagés pendant les trajets : 1 PV/s par niveau."
		"energie": return "Augmente la cadence des tourelles adjacentes de 10 % par niveau."
		"raffinage": return "Augmente le prix de vente des ressources de 1 $ par niveau."
	return "Wagon du convoi."

