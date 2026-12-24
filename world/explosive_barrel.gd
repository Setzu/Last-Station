extends Node2D
class_name ExplosiveBarrel

signal destroyed(barrel: Node2D)
signal detonated(barrel: Node2D)

const DEFAULT_HP := 60.0
const BARREL_SIZE := Vector2(26.0, 34.0)

var max_hp := DEFAULT_HP
var hp := DEFAULT_HP
var resolved := false
var targeted := false


func setup(health: float = DEFAULT_HP) -> void:
	max_hp = maxf(1.0, health)
	hp = max_hp
	resolved = false
	targeted = false
	queue_redraw()


func advance(pixels: float) -> void:
	if resolved:
		return

	position.x -= pixels


func take_damage(amount: float) -> void:
	if resolved or amount <= 0.0:
		return

	hp = maxf(0.0, hp - amount)
	queue_redraw()

	if hp <= 0.0:
		resolved = true
		destroyed.emit(self)
		queue_free()


func detonate() -> void:
	if resolved:
		return

	resolved = true
	detonated.emit(self)
	queue_free()


func set_targeted(value: bool) -> void:
	targeted = value
	queue_redraw()


func is_targetable() -> bool:
	return not resolved and hp > 0.0


func contains_point(point: Vector2) -> bool:
	if not is_targetable():
		return false

	var local_point := to_local(point)
	var hitbox := Rect2(
		-BARREL_SIZE * 0.5 - Vector2(8, 8),
		BARREL_SIZE + Vector2(16, 16)
	)

	return hitbox.has_point(local_point)


func _draw() -> void:
	var rect := Rect2(-BARREL_SIZE * 0.5, BARREL_SIZE)

	# Corps du tonneau.
	draw_rect(rect, Color("#a52c32"))
	draw_rect(rect, Color("#441b20"), false, 2.0)

	# Cerclages métalliques.
	for offset in [-10.0, 10.0]:
		draw_rect(
			Rect2(-13.0, offset - 2.0, 26.0, 4.0),
			Color("#343a40")
		)

	# Marquage de danger.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(0, -7),
			Vector2(-7, 6),
			Vector2(7, 6)
		]),
		Color("#ffd447")
	)

	draw_line(
		Vector2(0, -3),
		Vector2(0, 2),
		Color.BLACK,
		2.0
	)

	draw_circle(Vector2(0, 4), 1.0, Color.BLACK)

	# Barre de vie.
	var bar := Rect2(-16, -26, 32, 4)
	draw_rect(bar, Color("#222222"))
	draw_rect(
		Rect2(bar.position, Vector2(32 * hp / max_hp, 4)),
		Color("#df5353")
	)

	# Indicateur de ciblage manuel.
	if targeted:
		draw_rect(
			rect.grow(5),
			Color("#ffd447"),
			false,
			2.0
		)
