extends Control

signal collected

const MERCHANT := preload("res://assets/sprites/merchant_convoy.png")
const WRECK := preload("res://assets/sprites/abandoned_convoy.png")
const MIST := preload("res://assets/environment/soft_mist.tres")
const CROSSING := 20.0
const ENTRY := 2.0
const WIDTH := 456.0
var merchant := false
var age := 0.0
var amount := 0
var claimed := false
var _exit_time := 0.0
var _night := 0.0
var _sprite: Texture2D
var _mask := BitMap.new()
var _art_rect: Rect2
var _accent: Color
var _treasure: Vector2
var _pulse := 0.0

func _ready() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func start(is_merchant: bool) -> void:
	merchant = is_merchant
	age = 0.0
	claimed = false
	_exit_time = 0
	_pulse = 0
	_sprite = MERCHANT if merchant else WRECK
	_mask.create_from_image_alpha(_sprite.get_image(), 0.18)
	_accent = Color("ffc443") if merchant else Color("58ffea")
	# Les originaux conservent leurs marges transparentes. Le clic suit la silhouette.
	var scale_factor := WIDTH / _sprite.get_width()
	var baseline := 599 if merchant else 557
	size = Vector2(WIDTH, (baseline - (96 if merchant else 146)) * scale_factor)
	_art_rect = Rect2(Vector2(0, size.y - baseline * scale_factor), _sprite.get_size() * scale_factor)
	_treasure = _art_rect.position + (Vector2(956, 358) if merchant else Vector2(1080, 284)) * scale_factor
	show()

func advance(delta: float, darkness: float, reward: int) -> void:
	if claimed:
		_exit_time += delta
		if _exit_time >= 4:
			hide()
			return
	else:
		age += delta
	if age >= CROSSING + ENTRY * 2:
		hide()
		return
	_pulse += delta / Engine.time_scale
	_night = darkness
	var progress := clampf((age - ENTRY) / CROSSING, 0, 1)
	var x := lerpf(130.0, 694.0, progress)
	if age < ENTRY:
		x -= 610 * pow(1 - age / ENTRY, 2)
	elif age > CROSSING + ENTRY:
		x += 610 * pow((age - CROSSING - ENTRY) / ENTRY, 2)
	if claimed:
		x += 28.2 * _exit_time + 40 * pow(maxf(0, _exit_time - 1.5), 2)
	position = Vector2(x if merchant else 1280 - WIDTH - x, 574 - size.y)
	modulate.a = smoothstep(0, 0.7, minf(age, CROSSING + 2 * ENTRY - age))
	if claimed:
		modulate.a = 1.0 - smoothstep(2.5, 4, _exit_time)
	amount = reward
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if not claimed and amount > 0 else CURSOR_ARROW
	queue_redraw()

func confirm() -> void:
	claimed = true
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()

func _has_point(point: Vector2) -> bool:
	if claimed or amount <= 0 or not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	var pixel := (point - _art_rect.position) * _sprite.get_size() / _art_rect.size
	return _mask.get_bit(int(pixel.x), int(pixel.y))

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch:
		accept_event()
		if event.pressed and not claimed and amount > 0:
			collected.emit()

func _draw() -> void:
	var active := not claimed and amount > 0
	var hover := active and _has_point(get_local_mouse_position())
	var pulse := 0.5 + 0.5 * sin(_pulse * 4.0)
	var light := Color.WHITE.lerp(Color("919dbb"), _night)
	draw_texture_rect(MIST, Rect2(-20, size.y - 17, WIDTH + 40, 35), false, Color("090e1dd9"))
	if active:
		var rim := Color(_accent, 0.86 if hover else 0.18 + pulse * 0.19)
		rim *= Color(4, 4, 4, 1)
		for i in 8:
			var offset := Vector2.from_angle(i * TAU / 8) * (2.6 if hover else 1.4)
			draw_texture_rect(_sprite, Rect2(_art_rect.position + offset, _art_rect.size), false, rim)
	else:
		light = light.darkened(0.35)
	draw_texture_rect(_sprite, _art_rect, false, light * (1.25 if hover else 1.0))
	if not active and not claimed:
		return
	var burst := minf(1, _exit_time * 0.9)
	var intensity := 1.0 - burst
	if intensity <= 0:
		return
	var radius := 36 + pulse * 9 + (16 if hover else 0) + burst * 50
	draw_texture_rect(MIST, Rect2(_treasure - Vector2.ONE * radius, Vector2.ONE * radius * 2), false, Color(_accent, intensity * 0.48))
	for i in 15:
		var phase := fposmod(_pulse * 0.62 + i * 0.37, 1)
		var p := _treasure + Vector2(sin(i * 19.3) * 39, 12 - phase * 72)
		if claimed:
			p += Vector2.from_angle(i * 2.4) * burst * 78
		var r := (2.5 + i % 4) * sin(phase * PI) * intensity
		if r < 0.3:
			continue
		var star := PackedVector2Array()
		for j in 8:
			star.append(p + Vector2.from_angle(j * PI / 4) * r * (0.25 if j % 2 else 1.0))
		draw_colored_polygon(star, _accent.lerp(Color.WHITE, 0.56))
