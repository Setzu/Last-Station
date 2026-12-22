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
			"name": "Reinforced enemies",
			"description": "All enemies and bosses have 50% more max HP.",
			"icon_path": "res://assets/ui/handicaps/stronger_enemies.png",
			"accent_color": "ff6e54",
			"score_bonus": 0.20,
			"params": {"hp_mult": 1.50},
		},
		{
			"id": "aggressive_enemies",
			"name": "Aggressive enemies",
			"description": "All enemies and bosses deal 25% more damage.",
			"icon_path": "res://assets/ui/handicaps/aggressive_enemies.png",
			"accent_color": "ff8c42",
			"score_bonus": 0.20,
			"params": {"damage_mult": 1.25},
		},
		{
			"id": "inhibitor",
			"name": "Inhibitor",
			"description": "Disable active powers, including purchase, equipment and use.",
			"icon_path": "res://assets/ui/handicaps/inhibitor.png",
			"accent_color": "c97aff",
			"score_bonus": 0.25,
			"params": {"disable_powers": true},
		},
		{
			"id": "inflation",
			"name": "Inflation",
			"description": "All purchases, upgrades and repairs cost 30% more.",
			"icon_path": "res://assets/ui/handicaps/inflation.png",
			"accent_color": "ffb84d",
			"score_bonus": 0.20,
			"params": {"price_mult": 1.30},
		},
		{
			"id": "recession",
			"name": "Recession",
			"description": "Resource sales earn 25% less.",
			"icon_path": "res://assets/ui/handicaps/recession.png",
			"accent_color": "e69b5c",
			"score_bonus": 0.25,
			"params": {"sale_mult": 0.75},
		},
		{
			"id": "limited_production",
			"name": "Limited production",
			"description": "All cars produce 25% fewer resources.",
			"icon_path": "res://assets/ui/handicaps/limited_production.png",
			"accent_color": "d4a355",
			"score_bonus": 0.25,
			"params": {"production_mult": 0.75},
		},
		{
			"id": "no_armor",
			"name": "Unprotected",
			"description": "Disable armor on the engine and all cars.",
			"icon_path": "res://assets/ui/handicaps/no_armor.png",
			"accent_color": "ff6262",
			"score_bonus": 0.40,
			"params": {"disable_armor": true},
		},
		{
			"id": "reduced_convoy",
			"name": "Short Train",
			"description": "Limit the train to 6 cars instead of 8.",
			"icon_path": "res://assets/ui/handicaps/reduced_convoy.png",
			"accent_color": "f08c55",
			"score_bonus": 0.35,
			"params": {"max_wagons": 6},
		},
		{
			"id": "no_repair",
			"name": "No Support",
			"description": "Station repairs disabled. Max HP upgrades do not heal.",
			"icon_path": "res://assets/ui/handicaps/no_repair.png",
			"accent_color": "ff4f5e",
			"score_bonus": 0.50,
			"params": {"disable_station_repair": true},
		},
		{
			"id": "random_rails",
			"name": "Ride the Rails",
			"description": "Destinations are chosen at random. Manual selection is disabled.",
			"icon_path": "res://assets/ui/handicaps/random_rails.png",
			"accent_color": "75d5ff",
			"score_bonus": 0.15,
			"params": {"disable_manual_route": true},
		},
		{
			"id": "hostile_climate",
			"name": "Hostile climate",
			"description": "Double the frequency of adverse weather.",
			"icon_path": "res://assets/ui/handicaps/hostile_climate.png",
			"accent_color": "59c7ff",
			"score_bonus": 0.20,
			"params": {"weather_odds_mult": 2.0},
		},
		{
			"id": "permanent_threat",
			"name": "Constant threat",
			"description": "Enemies spawn 30% more often during trips.",
			"icon_path": "res://assets/ui/handicaps/permanent_threat.png",
			"accent_color": "ff5777",
			"score_bonus": 0.30,
			"params": {"spawn_rate_mult": 1.30},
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
