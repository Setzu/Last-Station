class_name ActivePower
extends RefCounted
## Définition centralisée et extensible d'un pouvoir actif.
## Pour équilibrer ou ajouter un pouvoir, modifier la table dans create_catalog().

const Rules = preload("res://core/balance.gd")

enum Targeting { GLOBAL, TARGETED }
enum State { LOCKED, AVAILABLE, SELECTED, ACTIVE, COOLDOWN }

var id := ""
var display_name := ""
var description := ""
var bonus_summary := ""
var icon_path := ""
var accent_color := Color("ffbd57")
var targeting: int = Targeting.GLOBAL
var duration := 0.0
var cooldown := 0.0
var bonus_value := 0.0
var unlock_cost := 0
var unlock_station := 1
var compatible_types: Array[String] = []
var sound_file := "upgrade_purchase.wav"
var current_state: int = State.LOCKED


static func _make(cfg: Dictionary) -> ActivePower:
	var p := ActivePower.new()
	p.id = str(cfg.get("id", ""))
	p.display_name = str(cfg.get("name", ""))
	p.description = str(cfg.get("description", ""))
	p.bonus_summary = str(cfg.get("bonus_summary", ""))
	p.icon_path = str(cfg.get("icon_path", ""))
	p.accent_color = Color(str(cfg.get("accent_color", "ffbd57")))
	p.targeting = int(cfg.get("targeting", Targeting.GLOBAL))
	p.duration = float(cfg.get("duration", 0.0))
	p.cooldown = float(cfg.get("cooldown", 30.0))
	p.bonus_value = float(cfg.get("bonus_value", 0.0))
	p.unlock_cost = int(cfg.get("unlock_cost", 0))
	p.unlock_station = int(cfg.get("unlock_station", 1))
	p.sound_file = str(cfg.get("sound_file", "upgrade_purchase.wav"))
	var types: Array = cfg.get("compatible_types", [])
	for t in types:
		p.compatible_types.append(str(t))
	return p


## Catalogue centralisé des pouvoirs actifs et de leurs paramètres d'équilibrage.
static func create_catalog() -> Array[ActivePower]:
	var definitions: Array[Dictionary] = [
		{
			"id": "overload",
			"name": "Surcharge",
			"description": "Pousse tous les systèmes d'armes du convoi à plein régime.",
			"bonus_summary": "Cadence de tir ×%.2f" % Rules.BOOST,
			"icon_path": "res://assets/ui/powers/overload.png",
			"accent_color": "ff9f43",
			"targeting": Targeting.GLOBAL,
			"duration": Rules.OVERLOAD,
			"cooldown": Rules.COOLDOWN,
			"bonus_value": Rules.BOOST,
			"unlock_cost": 0,
			"unlock_station": 1,
			"compatible_types": ["offensive", "locomotive"],
			"sound_file": "game_effect_variant_2.wav",
		},
		{
			"id": "fortification",
			"name": "Fortification",
			"description": "Déploie un champ défensif autour d'un wagon ou de la locomotive.",
			"bonus_summary": "Dégâts subis −75 %",
			"icon_path": "res://assets/ui/powers/fortification.png",
			"accent_color": "59c7ff",
			"targeting": Targeting.TARGETED,
			"duration": 10.0,
			"cooldown": 45.0,
			"bonus_value": 0.25,
			"unlock_cost": 900,
			"unlock_station": 1,
			"compatible_types": ["locomotive", "production", "stockage", "defense", "reparation", "energie", "raffinage"],
			"sound_file": "game_effect_variant_1.wav",
		},
		{
			"id": "intensive_production",
			"name": "Production intensive",
			"description": "Accélère temporairement la cadence de tous les wagons de production en trajet.",
			"bonus_summary": "Production +50 %",
			"icon_path": "res://assets/ui/powers/intensive_production.png",
			"accent_color": "ffcb57",
			"targeting": Targeting.GLOBAL,
			"duration": 15.0,
			"cooldown": 60.0,
			"bonus_value": 1.5,
			"unlock_cost": 1200,
			"unlock_station": 2,
			"compatible_types": ["production"],
			"sound_file": "upgrade_purchase.wav",
		},
		{
			"id": "emergency_repair",
			"name": "Réparation d'urgence",
			"description": "Restaure immédiatement une partie de la structure d'un wagon endommagé ou de la locomotive.",
			"bonus_summary": "+25 % PV max (instantané)",
			"icon_path": "res://assets/ui/powers/emergency_repair.png",
			"accent_color": "6ee095",
			"targeting": Targeting.TARGETED,
			"duration": 0.0,
			"cooldown": 60.0,
			"bonus_value": 0.25,
			"unlock_cost": 1600,
			"unlock_station": 4,
			"compatible_types": ["locomotive", "production", "stockage", "defense", "reparation", "energie", "raffinage"],
			"sound_file": "game_effect_variant_3.wav",
		},
		{
			"id": "overactivation",
			"name": "Suractivation",
			"description": "Double temporairement la fonction principale du wagon ou de la locomotive ciblé(e).",
			"bonus_summary": "Efficacité principale +100 %",
			"icon_path": "res://assets/ui/powers/overactivation.png",
			"accent_color": "ffd65c",
			"targeting": Targeting.TARGETED,
			"duration": 12.0,
			"cooldown": 40.0,
			"bonus_value": 2.0,
			"unlock_cost": 2100,
			"unlock_station": 6,
			"compatible_types": ["locomotive", "production", "defense", "reparation", "energie", "offensive"],
			"sound_file": "laser_shot.wav",
		},
		{
			"id": "emp_pulse",
			"name": "Impulsion électromagnétique",
			"description": "Émet une onde qui immobilise les ennemis présents et suspend leurs attaques.",
			"bonus_summary": "Immobilise 3 s (sans dégâts)",
			"icon_path": "res://assets/ui/powers/emp_pulse.png",
			"accent_color": "72e1ff",
			"targeting": Targeting.GLOBAL,
			"duration": 3.0,
			"cooldown": 50.0,
			"bonus_value": 3.0,
			"unlock_cost": 2600,
			"unlock_station": 8,
			"compatible_types": ["enemies"],
			"sound_file": "tesla_shot.wav",
		},
	]
	var result: Array[ActivePower] = []
	for cfg in definitions:
		result.append(_make(cfg))
	return result


func is_targeted() -> bool:
	return targeting == Targeting.TARGETED


func is_instant() -> bool:
	return duration <= 0.0


func targeting_label() -> String:
	return "Wagon ciblé" if is_targeted() else "Global"


func duration_label() -> String:
	if is_instant():
		return "Instantané"
	return "%d s" % roundi(duration) if is_equal_approx(duration, roundf(duration)) else "%.1f s" % duration


func cooldown_label() -> String:
	return "%d s" % roundi(cooldown) if is_equal_approx(cooldown, roundf(cooldown)) else "%.1f s" % cooldown


func load_icon() -> Texture2D:
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tex := load(icon_path)
		if tex is Texture2D:
			return tex
	return null


func state_label() -> String:
	match current_state:
		State.LOCKED:
			return "Verrouillé"
		State.SELECTED:
			return "Ciblage"
		State.ACTIVE:
			return "Actif"
		State.COOLDOWN:
			return "Recharge"
	return "Disponible"
