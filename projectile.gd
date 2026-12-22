class_name Projectile
extends Node2D
## Projectile de la mitrailleuse : poursuit le drone visé et lui inflige
## des dégâts au contact. Si le drone est détruit en vol, il poursuit en
## ligne droite et disparaît en quittant la zone de jeu.

## Dégâts infligés au drone à l'impact (réglés par la tourelle qui tire).
var damage := 10
var kind := 0
## Vitesse du projectile (px/s).
const SPEED := 700.0
## Distance (px) sous laquelle le projectile est considéré comme touché.
const HIT_RADIUS := 16.0
## Zone de jeu (fenêtre 1280x720) avec marge : un projectile qui la
## quitte disparaît.
const BOUNDS := Rect2(-60.0, -60.0, 1400.0, 840.0)

## Drone visé au moment du tir (peut être détruit pendant le vol).
var target: Node2D

## Direction de vol (conservée si la cible est détruite).
var direction := Vector2.RIGHT
var trail_clock := 0.0


## Définit le drone ciblé.
func set_target(t: Node2D) -> void:
	target = t


func _ready() -> void:
	rotation = direction.angle()


func _process(delta: float) -> void:
	# Tant que la cible est vivante, on la poursuit ; sinon, on garde
	# la dernière direction de vol.
	if is_instance_valid(target):
		direction = ((target as Drone).aim_point() - global_position).normalized()
	var prev := global_position
	global_position = prev + direction * (1400.0 if kind == 3 else SPEED) * delta
	rotation = direction.angle()
	var fx := get_tree().get_first_node_in_group("combat_fx")
	trail_clock += delta
	if fx != null and (kind != 2 or trail_clock >= 0.035):
		fx.call("projectile_trail", prev, global_position, kind)
		trail_clock = 0.0
	if _hit_this_frame(prev):
		# Impact : dégâts au drone, le projectile disparaît.
		var victim := target as Drone
		var factor := 1.0
		if victim.enemy_type == 1 and kind == 0:
			factor = 0.80
		if kind == 3 and victim.enemy_type == 1:
			factor = 1.5
		if kind == 5:
			factor = 2.0 if victim.enemy_type in [3, 5] else (0.55 if victim.is_boss else 1.0)
		if kind == 1 and victim.is_boss:
			factor = 1.5
		if fx != null:
			fx.call("impact", victim.aim_point(), kind)
		victim.take_damage(maxi(1, roundi(damage * factor)), kind)
		if kind in [2, 4]:
			var remaining := 3 if kind == 4 else 20
			for other in victim.get_parent().get_children():
				if other is Drone and other != victim and other.can_be_targeted() and other.global_position.distance_to(victim.global_position) < (150.0 if kind == 4 else 95.0) and remaining > 0:
					if fx != null and kind == 4:
						fx.call("arc", victim.global_position, other.global_position)
					other.take_damage(maxi(1, int(damage * 0.6)), kind)
					remaining -= 1
		queue_free()
	elif not BOUNDS.has_point(global_position):
		queue_free()


## Renvoie true si le trajet parcouru cette frame est passé à moins de
## HIT_RADIUS de la cible (vérification balayée : aucun passage entre
## deux frames, même à faible FPS).
func _hit_this_frame(prev: Vector2) -> bool:
	if not is_instance_valid(target):
		return false
	var point := (target as Drone).aim_point()
	var along := (point - prev).dot(direction)
	along = clampf(along, 0.0, prev.distance_to(global_position))
	var closest := prev + direction * along
	return (point - closest).length() <= HIT_RADIUS
