class_name TurretStats
extends RefCounted
## Statistiques d'une mitrailleuse automatique installée sur un wagon.
## Trois catégories d'amélioration indépendantes : dégâts par balle,
## cadence de tir et portée. Chaque achat augmente le niveau de sa
## catégorie et fait monter son coût suivant de 50 % (COST_GROWTH).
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
const BASE_FIRE_INTERVAL := 1.0
const RATE_STEP := 0.25
const BASE_RATE_COST := 200

## Portée de base (px), gain par niveau, coût.
const BASE_RANGE := 300
const RANGE_STEP := 50
const BASE_RANGE_COST := 100

## Facteur appliqué au coût après chaque niveau acheté.
const COST_GROWTH := 1.5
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
	return [10, 42, 30, 16, 18, 8][kind] + damage_level * DAMAGE_STEP


## Intervalle entre deux tirs (secondes), borné par MIN_FIRE_INTERVAL.
func fire_interval() -> float:
	return maxf(MIN_FIRE_INTERVAL, float([1.0, 2.5, 2.2, 0.8, 1.4, 0.45][kind]) / (1.0 + rate_level * RATE_STEP))


## Tirs par seconde courants (pour l'affichage).
func shots_per_sec() -> float:
	return 1.0 / fire_interval()


## Portée de tir (px).
func target_range() -> float:
	return float([300, 380, 420, 350, 220, 400][kind]) + range_level * RANGE_STEP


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
func buy(category: String) -> void:
	match category:
		"damage":
			damage_level += 1
			damage_cost = roundi(damage_cost * COST_GROWTH)
		"rate":
			rate_level += 1
			rate_cost = roundi(rate_cost * COST_GROWTH)
		"range":
			range_level += 1
			range_cost = roundi(range_cost * COST_GROWTH)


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
		"range_level": range_level,
		"range_cost": range_cost,
	}


## Reconstruit les statistiques depuis une sauvegarde.
static func from_dict(data: Dictionary) -> TurretStats:
	var s := TurretStats.new()
	s.kind = clampi(int(data.get("kind", 0)), 0, 5)
	s.damage_level = int(data.get("damage_level", 0))
	s.damage_cost = int(data.get("damage_cost", BASE_DAMAGE_COST))
	s.rate_level = int(data.get("rate_level", 0))
	s.rate_cost = int(data.get("rate_cost", BASE_RATE_COST))
	s.range_level = int(data.get("range_level", 0))
	s.range_cost = int(data.get("range_cost", BASE_RANGE_COST))
	return s
