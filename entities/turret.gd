class_name Turret
extends Node2D
## Mitrailleuse automatique : détecte le drone ennemi le plus proche dans
## son rayon, oriente son canon vers lui et tire un projectile à intervalle
## régulier. Entièrement automatique, sans aucune intervention du joueur.
##
## Elle est montée par défaut sur la locomotive (valeurs de base) ; la même
## scène peut être installée sur l'emplacement libre d'un wagon, dont les
## statistiques (dégâts, cadence, portée) sont alors améliorables via
## apply_stats() avec un TurretStats.
##
## Elle ne tire jamais en station (main.gd appelle set_can_shoot(false)) et
## s'arrête d'elle-même quand la partie est en pause (son _process est
## suspendu avec le reste du jeu).

## Rayon de détection de base autour du centre de la tourelle (px).
const DETECTION_RANGE := 300.0
## Intervalle de tir de base (secondes) : un projectile par seconde.
const FIRE_INTERVAL := TurretStats.BASE_FIRE_INTERVAL
## Dégâts de base par balle.
const BASE_DAMAGE := 10
## Décalage de la bouche du canon depuis le centre, le long de l'axe du canon.
const MUZZLE_OFFSET := Vector2(26.0, 0.0)
## Scène des projectiles.
const PROJECTILE_SCENE: PackedScene = preload("res://entities/projectile.tscn")

## Canon, à orienter vers la cible courante (dessiné dans le sens +X).
@onready var barrel: Sprite2D = $Barrel

## Nœud contenant les drones ennemis (rempli par main.gd).
var enemies_root: Node2D
## true si la tourelle peut tirer (false en station).
var can_shoot := true

## Statistiques de tir de cette instance : la mitrailleuse de la locomotive
## garde les valeurs de base, celle d'un wagon les reçoit via apply_stats().
var kind := 0
var damage := BASE_DAMAGE
var fire_interval := FIRE_INTERVAL
var range_px := DETECTION_RANGE

## Cible courante : le drone le plus proche dans le rayon, ou null.
var target: Node2D

var _fire_timer := 0.0
var recoil := 0.0


## Applique les statistiques d'une mitrailleuse installée (TurretStats)
## à cette instance : dégâts par balle, cadence et portée.
func apply_stats(stats: TurretStats) -> void:
	kind = stats.kind
	if is_instance_valid(barrel):
		_update_weapon()
	damage = stats.damage()
	fire_interval = stats.fire_interval()
	range_px = stats.target_range()


## Appelé par main.gd : stoppe la tourelle à l'arrivée en station,
## la relance quand le train repart (ou quand un wagon change d'état).
func set_can_shoot(value: bool) -> void:
	can_shoot = value
	if not can_shoot:
		target = null
		_fire_timer = 0.0


## Renvoie le drone vivant le plus proche, dans range_px (ou null).
func _ready() -> void:
	_update_weapon()

const FRAMES := [
	Rect2(15, 44, 704, 281), 	Rect2(769, 46, 756, 266),
	Rect2(19, 372, 661, 282), 	Rect2(769, 375, 744, 263),
	Rect2(20, 702, 693, 269), 	Rect2(769, 697, 733, 270),
]

func _update_weapon() -> void:

	var frame: Rect2 = FRAMES[kind]
	barrel.region_rect = frame
	barrel.scale = Vector2(35, 18) / frame.size
	barrel.offset = -Vector2(9, 9) / barrel.scale

func can_attack_enemy(enemy: Drone, effective_range: float) -> bool:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		return false
	if not enemy.can_be_targeted():
		return false
	return global_position.distance_to(enemy.global_position) < effective_range


func _closest_enemy() -> Node2D:
	var effective_range := range_px
	var game := get_tree().current_scene
	if game != null and game.has_method("turret_range_factor"):
		effective_range *= float(game.call("turret_range_factor", global_position.x))
	if game != null and game.has_method("get_priority_target"):
		var priority: Drone = game.call("get_priority_target") as Drone
		if can_attack_enemy(priority, effective_range):
			return priority
	var best: Node2D
	var best_dist := effective_range
	for enemy in enemies_root.get_children():
		if not (enemy is Drone) or not enemy.can_be_targeted():
			continue
		var dist := global_position.distance_to(enemy.global_position)
		if dist < best_dist:
			best = enemy
			best_dist = dist
	return best


var jam_remaining := 0.0

func _process(delta: float) -> void:
	recoil = move_toward(recoil, 0.0, delta * 62.0)
	barrel.position = -Vector2.from_angle(barrel.rotation) * recoil
	if jam_remaining > 0.0:
		jam_remaining -= delta
		return
	if not can_shoot or enemies_root == null:
		return
	target = _closest_enemy()
	if target == null:
		return
	# Le canon vise toujours la cible courante.
	barrel.rotation = ((target as Drone).aim_point() - global_position).angle()
	var game := get_tree().current_scene
	var rate := 1.0
	if game.has_method("turret_rate_factor"):
		rate = float(game.call("turret_rate_factor", self))
	_fire_timer += delta * rate
	while _fire_timer >= fire_interval:
		_fire_timer -= fire_interval
		_shoot()


## Tire un projectile vers la cible courante depuis la bouche du canon.
func _shoot() -> void:
	var audio := get_tree().get_first_node_in_group("game_audio")
	if audio != null:
		audio.call("play_shot", kind)
	var projectile: Projectile = PROJECTILE_SCENE.instantiate() as Projectile
	# La tourelle est enfant d'un nœud statique (locomotive ou wagon) :
	# les projectiles sont ajoutés à côté d'elle.
	get_parent().add_child(projectile)
	projectile.global_position = global_position + MUZZLE_OFFSET.rotated(barrel.rotation)
	var fx := get_tree().get_first_node_in_group("combat_fx")
	if fx != null:
		fx.call("muzzle", projectile.global_position, Vector2.from_angle(barrel.rotation), kind)
	recoil = 9.0 if kind == 1 else (4.5 if kind == 2 else 2.5)
	projectile.set_target(target)
	projectile.damage = damage
	projectile.kind = kind
	projectile.get_node("Bullet").color = Color(TurretStats.COLORS[kind])
	projectile.scale = Vector2(1.7, 1.7) if kind in [1, 2] else Vector2.ONE
