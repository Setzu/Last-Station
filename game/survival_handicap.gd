class_name SurvivalHandicap
extends RefCounted
## Définition centralisée et extensible d'un handicap du mode Survie.
## Toutes les valeurs d'équilibrage et bonus de score sont regroupés ici.

var id := ""
var display_name := ""
var description := ""
var icon_path := ""
var accent_color := Color("ff9763")
var score_bonus := 0.0
var params: Dictionary = {}
var active := false


static func _make(cfg: Dictionary) -> SurvivalHandicap:
	var h := SurvivalHandicap.new()
	h.id = str(cfg.get("id", ""))
	h.display_name = str(cfg.get("name", ""))
	h.description = str(cfg.get("description", ""))
	h.icon_path = str(cfg.get("icon_path", ""))
	h.accent_color = Color(str(cfg.get("accent_color", "ff9763")))
	h.score_bonus = float(cfg.get("score_bonus", 0.0))
	h.params = (cfg.get("params", {}) as Dictionary).duplicate(true)
	return h


static func create_catalog() -> Array[SurvivalHandicap]:
	var definitions: Array[Dictionary] = [
		{
			"id": "stronger_enemies",
			"name": "Ennemis renforcés",
			"description": "+35 % PV max pour les drones (+20 % pour les boss).",
			"icon_path": "res://assets/ui/handicaps/stronger_enemies.png",
			"accent_color": "ff6e54",
			"score_bonus": 0.20,
			"params": {"hp_mult": 1.35, "boss_hp_mult": 1.20},
		},
		{
			"id": "aggressive_enemies",
			"name": "Ennemis agressifs",
			"description": "+20 % dégâts infligés par tous les ennemis et boss.",
			"icon_path": "res://assets/ui/handicaps/aggressive_enemies.png",
			"accent_color": "ff8c42",
			"score_bonus": 0.20,
			"params": {"damage_mult": 1.20},
		},
		{
			"id": "inhibitor",
			"name": "Inhibiteur",
			"description": "Désactive entièrement les pouvoirs actifs (achat, équipement et usage).",
			"icon_path": "res://assets/ui/handicaps/inhibitor.png",
			"accent_color": "c97aff",
			"score_bonus": 0.25,
			"params": {"disable_powers": true},
		},
		{
			"id": "inflation",
			"name": "Inflation",
			"description": "+20 % sur tous les prix (achats, améliorations, réparations).",
			"icon_path": "res://assets/ui/handicaps/inflation.png",
			"accent_color": "ffb84d",
			"score_bonus": 0.20,
			"params": {"price_mult": 1.20},
		},
		{
			"id": "recession",
			"name": "Récession",
			"description": "−20 % sur les revenus de vente des ressources.",
			"icon_path": "res://assets/ui/handicaps/recession.png",
			"accent_color": "e69b5c",
			"score_bonus": 0.25,
			"params": {"sale_mult": 0.80},
		},
		{
			"id": "limited_production",
			"name": "Production limitée",
			"description": "−20 % sur la production de ressources de tous les wagons.",
			"icon_path": "res://assets/ui/handicaps/limited_production.png",
			"accent_color": "d4a355",
			"score_bonus": 0.25,
			"params": {"production_mult": 0.80},
		},
		{
			"id": "no_armor",
			"name": "Sans protection",
			"description": "Désactive entièrement le blindage de la locomotive et des wagons.",
			"icon_path": "res://assets/ui/handicaps/no_armor.png",
			"accent_color": "ff6262",
			"score_bonus": 0.40,
			"params": {"disable_armor": true},
		},
		{
			"id": "reduced_convoy",
			"name": "Convoi réduit",
			"description": "Limite maximale fixée à 6 wagons au lieu de 8.",
			"icon_path": "res://assets/ui/handicaps/reduced_convoy.png",
			"accent_color": "f08c55",
			"score_bonus": 0.35,
			"params": {"max_wagons": 6},
		},
		{
			"id": "no_repair",
			"name": "Sans assistance",
			"description": "Réparations en station désactivées (PV max ne soignent pas).",
			"icon_path": "res://assets/ui/handicaps/no_repair.png",
			"accent_color": "ff4f5e",
			"score_bonus": 0.50,
			"params": {"disable_station_repair": true},
		},
		{
			"id": "random_rails",
			"name": "Au gré des rails",
			"description": "Interdit la sélection manuelle des destinations (tirage aléatoire).",
			"icon_path": "res://assets/ui/handicaps/random_rails.png",
			"accent_color": "75d5ff",
			"score_bonus": 0.15,
			"params": {"disable_manual_route": true},
		},
		{
			"id": "hostile_climate",
			"name": "Climat hostile",
			"description": "+65 % sur la fréquence des conditions climatiques défavorables.",
			"icon_path": "res://assets/ui/handicaps/hostile_climate.png",
			"accent_color": "59c7ff",
			"score_bonus": 0.20,
			"params": {"weather_odds_mult": 1.65},
		},
		{
			"id": "permanent_threat",
			"name": "Menace permanente",
			"description": "+20 % sur la fréquence d'apparition des ennemis en trajet.",
			"icon_path": "res://assets/ui/handicaps/permanent_threat.png",
			"accent_color": "ff5777",
			"score_bonus": 0.30,
			"params": {"spawn_rate_mult": 1.20},
		},
	]
	var list: Array[SurvivalHandicap] = []
	for cfg in definitions:
		list.append(_make(cfg))
	return list


func bonus_label() -> String:
	return "+%d %%" % roundi(score_bonus * 100.0)


func load_icon() -> Texture2D:
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tex := load(icon_path)
		if tex is Texture2D:
			return tex
	return null
