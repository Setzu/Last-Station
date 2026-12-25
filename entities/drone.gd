class_name Drone
extends Node2D
## Drone hostile : apparaît pendant les trajets et vise aléatoirement un
## élément du train (locomotive ou wagon). Il se pose à proximité de sa
## cible et l'attaque à intervalle régulier.
##
## Il ne signale que ses impacts : le calcul des dégâts réels (dégâts de
## base, blindage de la cible) est fait et appliqué par main.gd.
## Il peut être détruit par la mitrailleuse de la locomotive :
## 30 points de vie, il disparaît quand ils atteignent zéro.

## Émis à chaque attaque, avec la cible frappée (locomotive ou vue de wagon).
signal hit_dealt(target: Node2D)
signal defeated
signal damaged(kind: int, amount: int, killed: bool)
var flight_time := 0.0
var emp_remaining := 0.0

## Intervalle entre deux attaques (secondes).
const ATTACK_INTERVAL := 1.8
## Distance (px) à laquelle le drone cesse d'approcher et se pose.
const ATTACK_RANGE := 70.0
## Vitesse d'approche (px/s).
const SPEED := 155.0
## Points de vie du drone : les projectiles de la tourelle les réduisent,
## il disparaît quand ils atteignent zéro.
const MAX_HP := 30

enum State { FLYING, ATTACKING, ENTERING }
const ENTRANCE_DURATION := 2.4
var _entry_start := Vector2.ZERO
var _entry_elapsed := 0.0

## Élément du train visé (locomotive ou vue de wagon).
var target: Node2D
var state: int = State.FLYING
## Points de vie restants.
var hp := MAX_HP
var max_hp := MAX_HP
var attack_damage := 5
var enemy_type := 0
var is_boss := false
var score_exempt := false
var _defeated_emitted := false
var visual_size := Vector2(43.0, 23.0)
var shielded := false:
	set(value):
		if shielded != value:
			shielded = value
			queue_redraw()

func _draw() -> void:
	if shielded:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.49))
		draw_circle(Vector2.ZERO, 114, Color(0.1, 0.9, 1.0, 0.15))
		draw_arc(Vector2.ZERO, 114, 0, TAU, 72, Color("7cefff"), 3.0, true)
		draw_arc(Vector2.ZERO, 108, 0, TAU, 72, Color("3598af"), 1.5, true)
var module: Sprite2D
var module_hp := 0

func aim_point() -> Vector2:
	return module.global_position if module_hp > 0 else global_position

func expose_module(index: int) -> void:
	module = get_node("Module%d" % index)
	module_hp = ceili(max_hp * preload("res://core/balance.gd").MODULE_SHARE)
	module.self_modulate = Color("ffac60")

func _break_module() -> void:
	module.hide()
	var fx := get_tree().get_first_node_in_group("combat_fx")
	if fx:
		fx.call("explosion", module.global_position, 1.8)
	var audio := get_tree().get_first_node_in_group("game_audio")
	if audio:
		audio.call("play_effect","boss_explosion.mp3")
var move_speed := SPEED
var attack_range := ATTACK_RANGE
var attack_interval := ATTACK_INTERVAL
var shots: Array[Dictionary] = []
var health_bar: Node2D
var health_fill: ColorRect

var _attack_timer := 0.0
var _hover_anchor := Vector2.ZERO
var _beam_tween: Tween
var _flash_tween: Tween

@onready var body: Sprite2D = $Body
@onready var beam: Line2D = $Beam


const DRONES := preload("res://assets/sprites/drones.png")
const FRAMES := [
	Rect2(10, 55, 530, 275), Rect2(545, 45, 541, 300),
	Rect2(8, 378, 532, 300), Rect2(542, 390, 544, 295),
	Rect2(4, 718, 536, 310), Rect2(543, 704, 543, 325),
	Rect2(9, 1045, 530, 350), Rect2(511, 1105, 575, 265),
]

func _set_sprite(frame: Rect2, dimensions: Vector2) -> void:
	visual_size = dimensions
	body.region_rect = frame
	body.scale = dimensions / frame.size

func _ready() -> void:
	body.texture = DRONES
	_set_sprite(FRAMES[0], Vector2(43, 23))
	health_bar = Node2D.new()
	add_child(health_bar)
	health_bar.top_level = true
	health_bar.z_index = 5
	var background := ColorRect.new()
	background.size = Vector2(32, 5)
	background.color = Color("263039")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.add_child(background)
	health_fill = ColorRect.new()
	health_fill.size = Vector2(32, 5)
	health_fill.color = Color("e85c51")
	health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.add_child(health_fill)
	_update_health_bar()

func configure_difficulty(new_hp: int, new_damage: int) -> void:
	max_hp = new_hp
	hp = max_hp
	attack_damage = new_damage
	_update_health_bar()

func configure_type(kind: int) -> void:
	enemy_type = kind
	var sizes := [Vector2(43, 23), Vector2(58, 34), Vector2(66, 36), Vector2(40, 21), Vector2(46, 27), Vector2(41, 25), Vector2(46, 30), Vector2(56, 22)]
	_set_sprite(FRAMES[kind], sizes[kind])
	if kind == 1:
		max_hp = int(max_hp * 1.65)
		attack_damage = maxi(1, int(attack_damage * 1.25))
		move_speed = 105.0
		attack_range = 115.0
		attack_interval = 2.4
	elif kind == 2:
		max_hp = int(max_hp * 1.25)
		attack_damage = maxi(1, int(attack_damage * 1.7))
		move_speed = 125.0
		attack_range = 175.0
		attack_interval = 3.6
	else:
		move_speed = float([260, 100, 290, 115, 180][kind - 3])
		attack_range = 12.0 if kind == 5 else 110.0
		attack_interval = 2.0
		max_hp = maxi(1, int(max_hp * (0.55 if kind in [3, 5] else 1.1)))
	hp = max_hp
	_update_health_bar()

func _update_health_bar() -> void:
	if health_bar == null:
		return
	health_bar.global_position = global_position + Vector2(-16, -40 if is_boss else (-24 if enemy_type == 0 else -30))
	health_fill.size.x = 32.0 * clampf(float(hp) / float(max_hp), 0.0, 1.0)

## Définit la cible et lance la phase d'approche.
func fly_to(t: Node2D) -> void:
	target = t
	if is_boss:
		return # Un changement de cible ne déplace pas le boss.
	state = State.FLYING
	beam.visible = false


func enter_arena(center: Vector2) -> void:
	_entry_start = global_position
	_hover_anchor = center
	_entry_elapsed = 0.0
	state = State.ENTERING
	health_bar.hide()


func advance_entrance(delta: float) -> void:
	_entry_elapsed = minf(ENTRANCE_DURATION, _entry_elapsed + delta)
	var progress := _entry_elapsed / ENTRANCE_DURATION
	global_position = _entry_start.lerp(_hover_anchor, progress * (2.0 - progress))
	if progress >= 1.0:
		global_position = _hover_anchor
		state = State.ATTACKING
		_attack_timer = attack_interval * 0.65
		flight_time = 0.0


func can_be_targeted() -> bool:
	return hp > 0 and state != State.ENTERING


## Renvoie un score normalisé [0..1] si `world_point` touche la zone de sélection
## confortable (souris et tactile) de cet ennemi, sinon -1.0.
func hit_test_score(world_point: Vector2) -> float:
	if not can_be_targeted() or is_queued_for_deletion():
		return -1.0
	var rx := maxf(32.0, visual_size.x * 0.5 + 14.0)
	var ry := maxf(32.0, visual_size.y * 0.5 + 14.0)
	var d := world_point - global_position
	var nx := d.x / rx
	var ny := d.y / ry
	var norm_sq := nx * nx + ny * ny
	var best := sqrt(norm_sq) if norm_sq <= 1.0 else -1.0
	if is_boss and module_hp > 0:
		var m_dist := world_point.distance_to(aim_point())
		if m_dist <= 30.0:
			var m_score := m_dist / 30.0
			best = m_score if best < 0.0 else minf(best, m_score)
	return best


## Applique des dégâts (projectile de la tourelle) ;
## détruit le drone quand ses points de vie atteignent zéro.
func take_damage(amount: int, weapon: int = -1) -> void:
	if not can_be_targeted():
		return
	if shielded:
		amount = maxi(1, roundi(amount * 0.5))
	if weapon != 3:
		for ally in get_parent().get_children():
			if ally is Drone and ally != self and ally.enemy_type == 6 and ally.hp > 0 and ally.global_position.distance_to(global_position) < 160:
				amount = maxi(1, int(amount * 0.65))
				break
	var dealt := mini(hp, amount)
	if module_hp > 0:
		module_hp = maxi(0, module_hp - dealt)
		if module_hp == 0:
			_break_module()
	hp -= dealt
	damaged.emit(weapon, dealt, hp == 0)
	_update_health_bar()
	if hp <= 0 and not _defeated_emitted:
		_defeated_emitted = true
		var fx := get_tree().get_first_node_in_group("combat_fx")
		if fx != null:
			if is_boss:
				fx.call("explosion", global_position, 2.6)
			elif enemy_type in [1, 2]:
				fx.call("explosion", global_position, 1.4, "drone_heavy_destroyed.wav")
			else:
				fx.call("explosion", global_position, 0.9, "drone_light_destroyed.wav")
		defeated.emit()
		queue_free()
	elif hp > 0:
		_flash_body()


## Immobilise le drone et suspend ses attaques sans infliger de dégâts.
func apply_emp(duration: float) -> void:
	if not can_be_targeted() or duration <= 0.0:
		return
	emp_remaining = maxf(emp_remaining, duration)
	shielded = false
	if is_instance_valid(beam):
		beam.visible = false


func is_stunned() -> bool:
	return emp_remaining > 0.0


func _process(delta: float) -> void:
	if state == State.ENTERING:
		return
	flight_time += delta
	_update_shots(delta)
	if hp <= 0 or target == null or not is_instance_valid(target):
		return
	if emp_remaining > 0.0:
		emp_remaining = maxf(0.0, emp_remaining - delta)
		if emp_remaining > 0.0:
			body.modulate = Color(0.55, 0.92, 1.38)
			body.position.x = sin(flight_time * 55.0) * 1.8
		else:
			body.modulate = Color.WHITE
			body.position.x = 0.0
		_update_health_bar()
		return
	var offset := target.global_position - global_position
	if state == State.FLYING:
		body.rotation = offset.normalized().x * 0.12
		if offset.length() <= attack_range:
			state = State.ATTACKING
			_hover_anchor = global_position
			_attack_timer = attack_interval * 0.65
		else:
			global_position += offset.normalized() * move_speed * delta
	else:
		# Posé : léger balancement vertical, toujours face à la cible.
		body.rotation = 0.0 if is_boss else offset.normalized().x * 0.12
		global_position = _hover_anchor + Vector2(0.0, sin(flight_time * 4.0) * 4.0)
		_attack_timer += delta
		if _attack_timer >= attack_interval:
			_attack_timer -= attack_interval
			_strike()
	_update_health_bar()


## Attaque la cible : retours visuels, puis notification de main.gd.
func _strike() -> void:
	if not can_be_targeted():
		return
	_flash_body()
	if enemy_type == 4:
		for ally in get_parent().get_children():
			if ally is Drone and ally != self and ally.hp > 0 and ally.global_position.distance_to(global_position) < 200:
				ally.hp = mini(ally.max_hp, ally.hp + maxi(1, int(ally.max_hp * 0.08)))
		return
	if enemy_type == 5:
		var fx := get_tree().get_first_node_in_group("combat_fx")
		if fx != null:
			fx.call("explosion", global_position, 1.1, "drone_light_destroyed.wav")
		hit_dealt.emit(target)
		hp = 0
		queue_free()
		return
	var combat := get_tree().get_first_node_in_group("combat_fx")
	if combat != null:
		combat.call("enemy_shot", global_position, target.global_position, enemy_type)
	if enemy_type == 0:
		_show_beam()
		hit_dealt.emit(target)
	else:
		var shot := Polygon2D.new()
		shot.polygon = PackedVector2Array([Vector2(-7,-3), Vector2(7,-3), Vector2(10,0), Vector2(7,3), Vector2(-7,3)])
		shot.color = Color("f5b54b") if enemy_type == 2 else Color("72e1ff")
		add_child(shot)
		shot.top_level = true
		shot.global_position = global_position
		shots.append({"node": shot, "target": target})

func _update_shots(delta: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var shot: Polygon2D = shots[i]["node"]
		var victim: Node2D = shots[i]["target"]
		if not is_instance_valid(victim):
			shot.queue_free()
			shots.remove_at(i)
			continue
		var offset := victim.global_position - shot.global_position
		var step := (240.0 if enemy_type == 2 else 420.0) * delta
		if offset.length() <= step:
			shot.queue_free()
			shots.remove_at(i)
			hit_dealt.emit(victim)
		else:
			shot.rotation = offset.angle()
			var prev := shot.global_position
			shot.global_position += offset.normalized() * step
			var fx := get_tree().get_first_node_in_group("combat_fx")
			if fx != null:
				fx.call("enemy_trail", prev, shot.global_position, enemy_type)


## Petite flash blanche sur le corps.
func _flash_body() -> void:
	body.modulate = Color(2.0, 2.0, 2.0)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(body, "modulate", Color.WHITE, 0.15)


## Trait d'énergie du drone vers la cible, puis fondu.
func _show_beam() -> void:
	beam.points = PackedVector2Array([Vector2.ZERO, to_local(target.global_position)])
	beam.visible = true
	beam.modulate.a = 1.0
	if _beam_tween != null and _beam_tween.is_valid():
		_beam_tween.kill()
	_beam_tween = create_tween()
	_beam_tween.tween_property(beam, "modulate:a", 0.0, 0.25)

func configure_boss(kind: int) -> void:
	is_boss = true
	enemy_type = 2
	const Rules = preload("res://core/balance.gd")
	if kind in [Rules.BASTION, Rules.TRACKER]:
		body.texture = preload("res://assets/sprites/bastion_tracker.png")
		if kind == Rules.BASTION:
			_set_sprite(Rect2(0, 36, 1254, 570), Vector2(198, 90))
		else:
			_set_sprite(Rect2(0, 710, 1254, 448), Vector2(220, 79))
		attack_interval = 2.8
		return
	if kind == Rules.CITADEL:
		visual_size = Vector2(308.0, 121.0)
		body.texture = preload("res://assets/sprites/iron_citadel.png")
		body.region_enabled = false
		body.scale = Vector2(308, 121) / body.texture.get_size()
		health_bar.hide()
		for i in 2:
			var part := Sprite2D.new()
			part.name = "Module%d" % i
			part.texture = preload("res://ui/rail_ui.gd").weapon(2 if i == 0 else 4)
			part.position = Vector2(-85 + i * 140, -23)
			part.scale = Vector2(-60, 33) / part.texture.get_size()
			add_child(part)
		expose_module(0)
		move_speed = 88.0
		attack_range = 178.0
		attack_interval = 3.6
		return
	body.texture = preload("res://assets/sprites/convoy.png")
	_set_sprite(Rect2(546, 1128, 540, 262), Vector2(112 + kind * 8, 56))
	var tint: Color = [Color("ff825c"), Color("86ffab"), Color("85bcff"), Color("ffcb63"), Color("de95ff")][kind]
	body.self_modulate = Color(tint.r * 1.4, tint.g * 1.4, tint.b * 1.4)
	move_speed = 105.0
	attack_range = 125.0
	attack_interval = 2.8 if kind != 0 else 3.5
