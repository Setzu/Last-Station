extends Node
## Centralise la gestion des sauvegardes (écriture, lecture, validation,
## migration et suppression) du fichier user://savegame.json.
##
## Format courant : { "money", "resources",
## "locomotive": { "max_hp", "hp" },
## "wagons": [ {id, type, level, upgrade_cost, max_hp, hp,
## resistance_cost, armor_level, armor_cost, [turret]}, ... ] }
## — chaque wagon est conservé individuellement (points de vie et blindage
## compris) ; la locomotive est conservée (points de vie — sa destruction
## entraîne le game over et la suppression de la sauvegarde).
## Les sauvegardes antérieures (boutons globaux, ou wagons sans points de
## vie) sont migrées automatiquement à la lecture, sans perte.
##
## Pour ajouter une donnée sauvegardée : la déclarer dans REQUIRED_KEYS,
## puis l'inclure dans _save_game()/_apply_save() de main.gd.

const SAVE_PATH := "user://savegame.json"

## Points de vie maxima de la locomotive : valeur de référence pour main.gd
## et pour migrer les sauvegardes antérieures, qui ne la conservaient pas.
const LOCOMOTIVE_MAX_HP := 100

## Clés requises d'une sauvegarde valide (format courant).
const REQUIRED_KEYS := [
	"money",
	"resources",
	"wagons",
]

## true si le menu a demandé de restaurer la dernière sauvegarde.
var continue_requested := false
const Rules = preload("res://core/balance.gd")
const STARTING_MONEY := Rules.CAPITAL
var scores = preload("res://core/score_service.gd").new()
var mode := Rules.CAMPAIGN
var difficulty := 1
var pending_handicaps: Array[String] = []
var open_survival_config_requested := false
var open_leaderboard_requested := false
var player_name := "Conducteur"


## Renvoie true si une sauvegarde existe et est valide.
func has_save() -> bool:
	return not load_game().is_empty()


## Écrit la sauvegarde au format JSON. Renvoie true en cas de succès.
func save_game(data: Dictionary) -> bool:
	if not is_valid_save(data):
		push_error("SaveGame: données invalides, sauvegarde annulée.")
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("SaveGame: impossible d'écrire %s (erreur %d)." % [SAVE_PATH, FileAccess.get_open_error()])
		return false
	var payload := JSON.stringify(data, "", true, true)
	file.store_string(payload)
	file.close()
	var stamp := FileAccess.open(SAVE_PATH + ".check", FileAccess.WRITE)
	if stamp:
		stamp.store_string(payload.sha256_text())
		stamp.close()
	return true


## Renvoie le dictionnaire de sauvegarde (toujours au format courant),
## ou {} s'il est absent ou invalide. Les sauvegardes antérieures
## (boutons globaux, ou wagons sans points de vie) sont migrées
## puis réécrites au format courant.
func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = parsed
	if data.has("network"):
		var stamp := SAVE_PATH + ".check"
		data.modified = not FileAccess.file_exists(stamp) or FileAccess.get_file_as_string(stamp) != text.sha256_text()
	elif not FileAccess.file_exists(SAVE_PATH + ".legacy"):
		DirAccess.copy_absolute(SAVE_PATH, SAVE_PATH + ".legacy")
	var migrated := false
	if is_legacy_save(data):
		data = _migrate_legacy(data)
		migrated = true
	migrated = _ensure_wagon_fields(data) or migrated
	migrated = _ensure_locomotive_fields(data) or migrated
	migrated = _ensure_powers_fields(data) or migrated
	if not is_valid_save(data):
		push_warning("SaveGame: sauvegarde invalide ignorée (%s)." % SAVE_PATH)
		return {}
	if migrated:
		save_game(data)
	return data


## Supprime la sauvegarde si elle existe.
func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH + ".check"):
		DirAccess.remove_absolute(SAVE_PATH + ".check")


## Renvoie true si le dictionnaire est une sauvegarde antérieure
## au système de wagons (production/stockage gérés par boutons globaux).
func is_legacy_save(data: Dictionary) -> bool:
	return not data.has("wagons") and data.has("production_level")


## Convertit une sauvegarde antérieure au format courant :
## le niveau de production devient un wagon de production de ce niveau
## (avec son coût de prochaine amélioration), et le niveau de stockage
## devient un wagon de stockage de ce niveau. Aucune progression perdue.
func _migrate_legacy(data: Dictionary) -> Dictionary:
	return {
		"money": maxi(int(data.get("money", 0)), 0),
		"resources": maxi(int(data.get("resources", 0)), 0),
		"wagons": [
			{
				"id": "production_1",
				"type": Wagon.TYPE_PRODUCTION,
				"level": maxi(int(data.get("production_level", 1)), 1),
				"upgrade_cost": maxi(int(data.get("upgrade_cost", Wagon.BASE_PRODUCTION_UPGRADE_COST)), 1),
			},
			{
				"id": "stockage_1",
				"type": Wagon.TYPE_STORAGE,
				"level": maxi(int(data.get("storage_level", 1)), 1),
				"upgrade_cost": maxi(int(data.get("storage_cost", Wagon.BASE_STORAGE_UPGRADE_COST)), 1),
			},
		],
	}


## Ajoute les champs de points de vie et de blindage manquants aux wagons
## d'une sauvegarde antérieure : PV maxima 100, PV pleins, coût de
## résistance initial, blindage niveau 1 et coût de blindage initial —
## sans toucher au reste.
## Renvoie true si au moins un champ a été ajouté.
func _ensure_wagon_fields(data: Dictionary) -> bool:
	var modified := false
	if data.has("wagons") and (data["wagons"] is Array):
		for wagon_data in data["wagons"]:
			if typeof(wagon_data) != TYPE_DICTIONARY:
				continue
			var wagon_dict: Dictionary = wagon_data
			if not wagon_dict.has("max_hp"):
				wagon_dict["max_hp"] = Wagon.BASE_MAX_HP
				modified = true
			if not wagon_dict.has("hp"):
				wagon_dict["hp"] = int(wagon_dict.get("max_hp", Wagon.BASE_MAX_HP))
				modified = true
			if not wagon_dict.has("resistance_cost"):
				wagon_dict["resistance_cost"] = Wagon.BASE_RESISTANCE_COST
				modified = true
			if not wagon_dict.has("armor_level"):
				wagon_dict["armor_level"] = 1
				modified = true
			if not wagon_dict.has("armor_cost"):
				wagon_dict["armor_cost"] = Wagon.BASE_ARMOR_COST
				modified = true
			var w_type := str(wagon_dict.get("type", Wagon.TYPE_PRODUCTION))
			if not wagon_dict.has("role_upgrades"):
				wagon_dict["role_upgrades"] = maxi(0, int(wagon_dict.get("level", 1)) - 1)
				modified = true
			if not wagon_dict.has("hp_upgrades"):
				var base_hp := UpgradeConfig.wagon_base_hp(w_type)
				wagon_dict["hp_upgrades"] = maxi(0, int(roundi(float(maxi(0, int(wagon_dict.get("max_hp", base_hp)) - base_hp)) / float(Wagon.RESISTANCE_HP_PER_LEVEL))))
				modified = true
			if not wagon_dict.has("armor_upgrades"):
				var base_arm := UpgradeConfig.wagon_base_armor_level(w_type)
				wagon_dict["armor_upgrades"] = clampi(int(wagon_dict.get("armor_level", base_arm)) - base_arm, 0, UpgradeConfig.wagon_armor_cap(w_type))
				modified = true
	return modified


## Ajoute le bloc « locomotive » (points de vie) aux sauvegardes
## antérieures : PV maxima et PV pleins, sans toucher au reste.
## Renvoie true si au moins un champ a été ajouté.
func _ensure_locomotive_fields(data: Dictionary) -> bool:
	var loco: Variant = data.get("locomotive")
	if typeof(loco) != TYPE_DICTIONARY:
		data["locomotive"] = {"max_hp": LOCOMOTIVE_MAX_HP, "hp": LOCOMOTIVE_MAX_HP}
		return true
	var loco_dict: Dictionary = loco
	var modified := false
	if not loco_dict.has("max_hp") or not (loco_dict["max_hp"] is int or loco_dict["max_hp"] is float):
		loco_dict["max_hp"] = LOCOMOTIVE_MAX_HP
		modified = true
	if not loco_dict.has("hp") or not (loco_dict["hp"] is int or loco_dict["hp"] is float):
		loco_dict["hp"] = int(loco_dict.get("max_hp", LOCOMOTIVE_MAX_HP))
		modified = true
	if not loco_dict.has("armor_level") or not (loco_dict["armor_level"] is int or loco_dict["armor_level"] is float):
		loco_dict["armor_level"] = 1
		modified = true
	if not loco_dict.has("armor_cost") or not (loco_dict["armor_cost"] is int or loco_dict["armor_cost"] is float):
		loco_dict["armor_cost"] = Wagon.BASE_ARMOR_COST
		modified = true
	if not loco_dict.has("hp_upgrades") or not (loco_dict["hp_upgrades"] is int or loco_dict["hp_upgrades"] is float):
		loco_dict["hp_upgrades"] = maxi(0, int(roundi(float(maxi(0, int(loco_dict.get("max_hp", LOCOMOTIVE_MAX_HP)) - LOCOMOTIVE_MAX_HP)) / float(Wagon.RESISTANCE_HP_PER_LEVEL))))
		modified = true
	if not loco_dict.has("armor_upgrades") or not (loco_dict["armor_upgrades"] is int or loco_dict["armor_upgrades"] is float):
		loco_dict["armor_upgrades"] = clampi(int(loco_dict.get("armor_level", 1)) - 1, 0, UpgradeConfig.LOCO_ARMOR_CAP)
		modified = true
	return modified


## Ajoute le bloc « powers » aux anciennes sauvegardes : la Surcharge est
## débloquée et équipée par défaut pour conserver le comportement antérieur.
func _ensure_powers_fields(data: Dictionary) -> bool:
	var raw: Variant = data.get("powers")
	if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).has("unlocked") and (raw as Dictionary).has("equipped"):
		return false
	var legacy_cd := maxf(0.0, float(data.get("cooldown", 0.0)))
	var legacy_od := maxf(0.0, float(data.get("overdrive", 0.0)))
	var cd_dict: Dictionary = {}
	var act_dict: Dictionary = {}
	if legacy_cd > 0.0:
		cd_dict["overload"] = legacy_cd
	if legacy_od > 0.0:
		act_dict["overload"] = {"remaining": legacy_od, "duration": Rules.OVERLOAD, "target_id": ""}
	data["powers"] = {
		"unlocked": ["overload"],
		"equipped": ["overload"],
		"cooldowns": cd_dict,
		"active_effects": act_dict,
	}
	return true


## Vérifie le format courant : clés requises présentes, argent et
## ressources numériques, locomotive valide si présente,
## liste de wagons non vide et valide.
func is_valid_save(data: Dictionary) -> bool:
	if data.has("network"):
		if not data.network is Dictionary or not preload("res://game/rail_network.gd").valid(data.network):
			return false
		if data.get("difficulty") != data.network.level or data.get("station_number") != data.network.path.size():
			return false
	for key in REQUIRED_KEYS:
		if not data.has(key):
			return false
	for key in ["money", "resources"]:
		var value: Variant = data[key]
		if not (value is int or value is float):
			return false
	if data.has("locomotive"):
		var loco: Variant = data["locomotive"]
		if not (loco is Dictionary):
			return false
		var loco_dict: Dictionary = loco
		if not (loco_dict.get("max_hp") is int or loco_dict.get("max_hp") is float):
			return false
		if int(loco_dict.get("max_hp", 0)) < 1:
			return false
		if not (loco_dict.get("hp") is int or loco_dict.get("hp") is float):
			return false
		if int(loco_dict.get("hp", 0)) < 0:
			return false
	var wagons: Variant = data["wagons"]
	if not (wagons is Array) or (wagons as Array).is_empty():
		return false
	for wagon in wagons:
		if typeof(wagon) != TYPE_DICTIONARY or not Wagon.is_valid_dict(wagon):
			return false
	return true
