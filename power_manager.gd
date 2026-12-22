class_name PowerManager
extends RefCounted
## Gestionnaire centralisé des pouvoirs actifs : catalogue, déblocage,
## équipement (max 4), ciblage, temps de recharge, effets actifs,
## modificateurs temporaires et sérialisation.

signal power_activated(power_id: String, target_id: String)
signal power_ended(power_id: String, target_id: String)
signal power_ready(power_id: String)
signal targeting_changed(power_id: String)
signal loadout_changed()
signal state_changed()

const MAX_EQUIPPED := 4
const DEFAULT_POWER_ID := "overload"
const LOCOMOTIVE_TARGET_ID := "locomotive"

var catalog: Array[ActivePower] = []
var catalog_by_id: Dictionary = {}

var unlocked_ids: Array[String] = []
var equipped_ids: Array[String] = []

## Temps de recharge restant (secondes de simulation) par identifiant.
var cooldowns: Dictionary = {}
## Effets actifs par identifiant : { "remaining": float, "duration": float, "target_id": String }.
var active_effects: Dictionary = {}
## Identifiant du pouvoir actuellement en mode ciblage ("" sinon).
var selected_power_id := ""


func _init() -> void:
	catalog = ActivePower.create_catalog()
	catalog_by_id.clear()
	for p in catalog:
		catalog_by_id[p.id] = p
	reset_to_default()


func reset_to_default() -> void:
	unlocked_ids = [DEFAULT_POWER_ID]
	equipped_ids = [DEFAULT_POWER_ID]
	cooldowns.clear()
	active_effects.clear()
	selected_power_id = ""
	sync_states()


func get_power(power_id: String) -> ActivePower:
	return catalog_by_id.get(power_id) as ActivePower


func get_all_powers() -> Array[ActivePower]:
	return catalog


func is_unlocked(power_id: String) -> bool:
	return unlocked_ids.has(power_id)


func is_equipped(power_id: String) -> bool:
	return equipped_ids.has(power_id)


func is_active(power_id: String) -> bool:
	var entry: Variant = active_effects.get(power_id)
	return entry is Dictionary and float(entry.get("remaining", 0.0)) > 0.0


func is_on_cooldown(power_id: String) -> bool:
	return float(cooldowns.get(power_id, 0.0)) > 0.0


func get_cooldown_remaining(power_id: String) -> float:
	return maxf(0.0, float(cooldowns.get(power_id, 0.0)))


func get_active_remaining(power_id: String) -> float:
	var entry: Variant = active_effects.get(power_id)
	if entry is Dictionary:
		return maxf(0.0, float(entry.get("remaining", 0.0)))
	return 0.0


func get_active_duration(power_id: String) -> float:
	var entry: Variant = active_effects.get(power_id)
	if entry is Dictionary:
		return maxf(0.0, float(entry.get("duration", 0.0)))
	return 0.0


func get_active_target(power_id: String) -> String:
	var entry: Variant = active_effects.get(power_id)
	if entry is Dictionary:
		return str(entry.get("target_id", ""))
	return ""


func get_power_state(power_id: String) -> int:
	if not is_unlocked(power_id):
		return ActivePower.State.LOCKED
	if selected_power_id == power_id:
		return ActivePower.State.SELECTED
	if is_active(power_id):
		return ActivePower.State.ACTIVE
	if is_on_cooldown(power_id):
		return ActivePower.State.COOLDOWN
	return ActivePower.State.AVAILABLE


func sync_states() -> void:
	for p in catalog:
		p.current_state = get_power_state(p.id)


func unlock_power(power_id: String, auto_equip_if_space := true) -> bool:
	if not catalog_by_id.has(power_id) or is_unlocked(power_id):
		return false
	unlocked_ids.append(power_id)
	if auto_equip_if_space and equipped_ids.size() < MAX_EQUIPPED and not equipped_ids.has(power_id):
		equipped_ids.append(power_id)
		loadout_changed.emit()
	sync_states()
	state_changed.emit()
	return true


func equip_power(power_id: String) -> bool:
	if not is_unlocked(power_id) or is_equipped(power_id):
		return false
	if equipped_ids.size() >= MAX_EQUIPPED:
		return false
	equipped_ids.append(power_id)
	sync_states()
	loadout_changed.emit()
	state_changed.emit()
	return true


## Équipe un pouvoir dans un emplacement précis (ajout si libre, remplacement sinon).
## Un pouvoir ne peut jamais être équipé dans plusieurs emplacements simultanément.
func equip_in_slot(power_id: String, slot_index: int) -> bool:
	if not is_unlocked(power_id) or slot_index < 0 or slot_index >= MAX_EQUIPPED:
		return false
	if is_equipped(power_id):
		return false
	if slot_index < equipped_ids.size():
		var old_id := equipped_ids[slot_index]
		if selected_power_id == old_id:
			cancel_targeting()
		equipped_ids[slot_index] = power_id
	elif equipped_ids.size() < MAX_EQUIPPED:
		equipped_ids.append(power_id)
	else:
		return false
	sync_states()
	loadout_changed.emit()
	state_changed.emit()
	return true


func unequip_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= equipped_ids.size():
		return false
	return unequip_power(equipped_ids[slot_index])


func unequip_power(power_id: String) -> bool:
	var idx := equipped_ids.find(power_id)
	if idx < 0:
		return false
	equipped_ids.remove_at(idx)
	if selected_power_id == power_id:
		cancel_targeting()
	sync_states()
	loadout_changed.emit()
	state_changed.emit()
	return true


func move_equipped(power_id: String, direction: int) -> bool:
	var idx := equipped_ids.find(power_id)
	if idx < 0:
		return false
	var target_idx := idx + direction
	if target_idx < 0 or target_idx >= equipped_ids.size():
		return false
	var item := equipped_ids[idx]
	equipped_ids.remove_at(idx)
	equipped_ids.insert(target_idx, item)
	loadout_changed.emit()
	state_changed.emit()
	return true


func can_activate(power_id: String, in_station: bool) -> bool:
	if in_station:
		return false
	if not catalog_by_id.has(power_id):
		return false
	if not is_unlocked(power_id) or not is_equipped(power_id):
		return false
	if is_active(power_id) or is_on_cooldown(power_id):
		return false
	return true


func begin_targeting(power_id: String, in_station: bool) -> bool:
	if not can_activate(power_id, in_station):
		return false
	var p := get_power(power_id)
	if p == null or not p.is_targeted():
		return false
	selected_power_id = power_id
	sync_states()
	targeting_changed.emit(selected_power_id)
	state_changed.emit()
	return true


func cancel_targeting() -> void:
	if selected_power_id == "":
		return
	selected_power_id = ""
	sync_states()
	targeting_changed.emit("")
	state_changed.emit()


## Active un pouvoir. Pour un pouvoir ciblé, `target_id` doit être non vide et valide.
## La recharge ne commence jamais tant qu'une activation valide n'a pas eu lieu.
func activate_power(power_id: String, target_id: String, in_station: bool) -> bool:
	if not can_activate(power_id, in_station):
		return false
	var p := get_power(power_id)
	if p == null:
		return false
	if p.is_targeted() and target_id == "":
		return false
	var applied_target := target_id if p.is_targeted() else ""
	if p.duration > 0.0:
		active_effects[power_id] = {
			"remaining": p.duration,
			"duration": p.duration,
			"target_id": applied_target,
		}
	if p.cooldown > 0.0:
		cooldowns[power_id] = p.cooldown
	if selected_power_id == power_id:
		selected_power_id = ""
		targeting_changed.emit("")
	sync_states()
	power_activated.emit(power_id, applied_target)
	state_changed.emit()
	return true


## Avance les durées et temps de recharge selon le temps de simulation (delta).
## Totalement suspendu en station et lorsque le SceneTree est en pause.
func tick(delta: float, in_station: bool) -> void:
	if in_station or delta <= 0.0:
		return
	var changed := false
	var ended_list: Array[Dictionary] = []
	for power_id in active_effects.keys():
		var entry: Dictionary = active_effects[power_id]
		var prev := float(entry.get("remaining", 0.0))
		var next_val := maxf(0.0, prev - delta)
		entry["remaining"] = next_val
		changed = true
		if next_val <= 0.0:
			ended_list.append({"id": str(power_id), "target_id": str(entry.get("target_id", ""))})
			active_effects.erase(power_id)
	var ready_list: Array[String] = []
	for power_id in cooldowns.keys():
		var prev_cd := float(cooldowns[power_id])
		var next_cd := maxf(0.0, prev_cd - delta)
		if next_cd <= 0.0:
			cooldowns.erase(power_id)
			if prev_cd > 0.0:
				ready_list.append(str(power_id))
		else:
			cooldowns[power_id] = next_cd
		changed = true
	if changed:
		sync_states()
	for info in ended_list:
		power_ended.emit(info["id"], info["target_id"])
	for ready_id in ready_list:
		power_ready.emit(ready_id)
	if changed:
		state_changed.emit()


## À l'arrivée en station : tous les effets temporaires s'arrêtent, le ciblage
## est annulé et les recharges sont réinitialisées pour le trajet suivant.
func on_arrive_station() -> void:
	var was_targeting := selected_power_id != ""
	selected_power_id = ""
	var ended_list: Array[Dictionary] = []
	for power_id in active_effects.keys():
		var entry: Dictionary = active_effects[power_id]
		ended_list.append({"id": str(power_id), "target_id": str(entry.get("target_id", ""))})
	active_effects.clear()
	cooldowns.clear()
	sync_states()
	if was_targeting:
		targeting_changed.emit("")
	for info in ended_list:
		power_ended.emit(info["id"], info["target_id"])
	state_changed.emit()


## Supprime proprement tout effet actif rattaché à un wagon détruit.
func on_target_destroyed(target_id: String) -> void:
	var ended_list: Array[Dictionary] = []
	for power_id in active_effects.keys():
		var entry: Dictionary = active_effects[power_id]
		if str(entry.get("target_id", "")) == target_id:
			ended_list.append({"id": str(power_id), "target_id": target_id})
			active_effects.erase(power_id)
	if not ended_list.is_empty():
		sync_states()
		for info in ended_list:
			power_ended.emit(info["id"], info["target_id"])
		state_changed.emit()


## Retourne true si une cible (locomotive ou wagon) est valide pour ce pouvoir.
func is_target_compatible(
	power_id: String,
	target_id: String,
	wagon: Wagon,
	loco_hp: int,
	loco_max_hp: int,
	loco_has_turret := true
) -> bool:
	var is_loco := target_id == LOCOMOTIVE_TARGET_ID
	if not is_loco and wagon == null:
		return false
	match power_id:
		"fortification":
			return (loco_hp > 0) if is_loco else (not wagon.is_destroyed())
		"emergency_repair":
			if is_loco:
				return loco_hp > 0 and loco_hp < loco_max_hp
			return not wagon.is_destroyed() and wagon.hp < wagon.max_hp
		"overactivation":
			if is_loco:
				return loco_hp > 0 and loco_has_turret
			if wagon.is_destroyed():
				return false
			return get_overactivation_role(wagon, false) != ""
	return false


## Identifie la fonction principale d'un wagon (ou de la locomotive) ciblable par Suractivation.
## Renvoie "" si le wagon n'a aucune fonction active compatible pendant un trajet.
func get_overactivation_role(wagon: Wagon, is_loco: bool) -> String:
	if is_loco:
		return "turret_rate"
	if wagon == null or wagon.is_destroyed():
		return ""
	match wagon.type:
		Wagon.TYPE_PRODUCTION:
			return "production"
		"reparation":
			return "repair"
		"energie":
			return "energy"
		"defense":
			if wagon.turret_stats != null or wagon.second_turret_stats != null:
				return "turret_rate"
			return ""
		Wagon.TYPE_STORAGE, "raffinage":
			if wagon.turret_stats != null or wagon.second_turret_stats != null:
				return "turret_rate"
			return ""
	return ""


func overactivation_role_label(wagon: Wagon, is_loco: bool) -> String:
	match get_overactivation_role(wagon, is_loco):
		"production":
			return "Production ×2"
		"turret_rate":
			return "Cadence de tir ×2"
		"repair":
			return "Réparation en trajet ×2"
		"energy":
			return "Bonus d'énergie adjacent ×2"
	return "Aucune fonction compatible"


func has_any_valid_target(
	power_id: String,
	wagons: Array[Wagon],
	loco_hp: int,
	loco_max_hp: int,
	loco_has_turret := true
) -> bool:
	if is_target_compatible(power_id, LOCOMOTIVE_TARGET_ID, null, loco_hp, loco_max_hp, loco_has_turret):
		return true
	for w in wagons:
		if is_target_compatible(power_id, w.id, w, loco_hp, loco_max_hp, loco_has_turret):
			return true
	return false


# --- Modificateurs temporaires (déterministes, cumulables entre pouvoirs distincts) ---

func get_turret_rate_multiplier(owner_id: String) -> float:
	var mult := 1.0
	var overload := get_power("overload")
	if overload != null and is_active("overload"):
		mult *= overload.bonus_value
	var overact := get_power("overactivation")
	if overact != null and is_active("overactivation") and get_active_target("overactivation") == owner_id:
		mult *= overact.bonus_value
	return mult


func get_production_multiplier(wagon_id: String) -> float:
	var mult := 1.0
	var intensive := get_power("intensive_production")
	if intensive != null and is_active("intensive_production"):
		mult *= intensive.bonus_value
	var overact := get_power("overactivation")
	if overact != null and is_active("overactivation") and get_active_target("overactivation") == wagon_id:
		mult *= overact.bonus_value
	return mult


func get_damage_taken_multiplier(target_id: String) -> float:
	var fort := get_power("fortification")
	if fort != null and is_active("fortification") and get_active_target("fortification") == target_id:
		return fort.bonus_value
	return 1.0


func get_repair_rate_multiplier(wagon_id: String) -> float:
	var overact := get_power("overactivation")
	if overact != null and is_active("overactivation") and get_active_target("overactivation") == wagon_id:
		return overact.bonus_value
	return 1.0


func get_energy_bonus_multiplier(wagon_id: String) -> float:
	var overact := get_power("overactivation")
	if overact != null and is_active("overactivation") and get_active_target("overactivation") == wagon_id:
		return overact.bonus_value
	return 1.0


## Retourne les pouvoirs actuellement actifs affectant cette cible (globaux offensifs/production inclus selon le type).
func get_target_active_power_ids(target_id: String, wagon: Wagon, is_loco: bool) -> Array[String]:
	var result: Array[String] = []
	for power_id in active_effects.keys():
		if not is_active(power_id):
			continue
		var pid := str(power_id)
		var entry: Dictionary = active_effects[pid]
		var t_id := str(entry.get("target_id", ""))
		if t_id == target_id:
			result.append(pid)
		elif pid == "overload":
			if is_loco or (wagon != null and not wagon.is_destroyed() and (wagon.turret_stats != null or wagon.second_turret_stats != null)):
				result.append(pid)
		elif pid == "intensive_production":
			if not is_loco and wagon != null and not wagon.is_destroyed() and wagon.type == Wagon.TYPE_PRODUCTION:
				result.append(pid)
	return result


# --- Sauvegarde et migration compatible avec les anciennes sauvegardes ---

func to_dict() -> Dictionary:
	var saved_active: Dictionary = {}
	for power_id in active_effects.keys():
		var entry: Dictionary = active_effects[power_id]
		var rem := float(entry.get("remaining", 0.0))
		if rem > 0.0:
			saved_active[str(power_id)] = {
				"remaining": rem,
				"duration": float(entry.get("duration", rem)),
				"target_id": str(entry.get("target_id", "")),
			}
	var saved_cooldowns: Dictionary = {}
	for power_id in cooldowns.keys():
		var cd := float(cooldowns[power_id])
		if cd > 0.0:
			saved_cooldowns[str(power_id)] = cd
	return {
		"unlocked": unlocked_ids.duplicate(),
		"equipped": equipped_ids.duplicate(),
		"cooldowns": saved_cooldowns,
		"active_effects": saved_active,
	}


func from_dict(data: Variant, legacy_overdrive := 0.0, legacy_cooldown := 0.0) -> void:
	selected_power_id = ""
	unlocked_ids.clear()
	equipped_ids.clear()
	cooldowns.clear()
	active_effects.clear()
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		unlocked_ids.append(DEFAULT_POWER_ID)
		equipped_ids.append(DEFAULT_POWER_ID)
		var overload_p := get_power(DEFAULT_POWER_ID)
		if overload_p != null:
			if legacy_overdrive > 0.0:
				active_effects[DEFAULT_POWER_ID] = {
					"remaining": minf(legacy_overdrive, overload_p.duration),
					"duration": overload_p.duration,
					"target_id": "",
				}
			if legacy_cooldown > 0.0:
				cooldowns[DEFAULT_POWER_ID] = minf(legacy_cooldown, overload_p.cooldown)
		sync_states()
		return
	var d: Dictionary = data
	var raw_unlocked: Variant = d.get("unlocked", [])
	if raw_unlocked is Array:
		for item in raw_unlocked:
			var pid := str(item)
			if catalog_by_id.has(pid) and not unlocked_ids.has(pid):
				unlocked_ids.append(pid)
	if unlocked_ids.is_empty():
		unlocked_ids.append(DEFAULT_POWER_ID)
	var raw_equipped: Variant = d.get("equipped", [])
	if raw_equipped is Array:
		for item in raw_equipped:
			var pid := str(item)
			if unlocked_ids.has(pid) and not equipped_ids.has(pid) and equipped_ids.size() < MAX_EQUIPPED:
				equipped_ids.append(pid)
	var raw_cd: Variant = d.get("cooldowns", {})
	if raw_cd is Dictionary:
		for key in raw_cd.keys():
			var pid := str(key)
			var p := get_power(pid)
			if p != null and (raw_cd[key] is int or raw_cd[key] is float):
				var val := clampf(float(raw_cd[key]), 0.0, p.cooldown)
				if val > 0.0:
					cooldowns[pid] = val
	var raw_active: Variant = d.get("active_effects", {})
	if raw_active is Dictionary:
		for key in raw_active.keys():
			var pid := str(key)
			var p := get_power(pid)
			var entry: Variant = raw_active[key]
			if p != null and p.duration > 0.0 and entry is Dictionary:
				var rem := clampf(float(entry.get("remaining", 0.0)), 0.0, p.duration)
				if rem > 0.0:
					active_effects[pid] = {
						"remaining": rem,
						"duration": p.duration,
						"target_id": str(entry.get("target_id", "")),
					}
	sync_states()
