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
## Facile, Normal, Difficile. Seul le capital initial varie.
const STARTING_MONEY := [1200, 600, 200]
var difficulty := 1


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
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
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
	var migrated := false
	if is_legacy_save(data):
		data = _migrate_legacy(data)
		migrated = true
	migrated = _ensure_wagon_fields(data) or migrated
	migrated = _ensure_locomotive_fields(data) or migrated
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
	return modified


## Vérifie le format courant : clés requises présentes, argent et
## ressources numériques, locomotive valide si présente,
## liste de wagons non vide et valide.
func is_valid_save(data: Dictionary) -> bool:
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

