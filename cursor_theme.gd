extends RefCounted

const DEFAULT_TEX := preload("res://assets/ui/cursor_default.png")
const POINTER_TEX := preload("res://assets/ui/cursor_pointer.png")
const DEFAULT_HOTSPOT := Vector2(5, 4)
const POINTER_HOTSPOT := Vector2(35, 6)
const BASE_SIZE := 128.0

static func apply(window: Window = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("android") or OS.has_feature("ios"):
		return
	var screen_idx := window.current_screen if window != null else 0
	var screen_h := float(DisplayServer.screen_get_size(screen_idx).y)
	var target := clampi(int(round(screen_h / 2160.0 * 52.0)), 32, 64)
	_set_cursor(DEFAULT_TEX, DEFAULT_HOTSPOT, Input.CURSOR_ARROW, target)
	_set_cursor(POINTER_TEX, POINTER_HOTSPOT, Input.CURSOR_POINTING_HAND, target)

static func clear() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)

static func _set_cursor(tex: Texture2D, hotspot: Vector2, shape: Input.CursorShape, target: int) -> void:
	var img := tex.get_image()
	if img == null or img.is_empty():
		Input.set_custom_mouse_cursor(tex, shape, hotspot)
		return
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_width() != target or img.get_height() != target:
		img.resize(target, target, Image.INTERPOLATE_LANCZOS)
	var scale := float(target) / BASE_SIZE
	var scaled_hotspot := Vector2(round(hotspot.x * scale), round(hotspot.y * scale))
	var cursor_tex := ImageTexture.create_from_image(img)
	Input.set_custom_mouse_cursor(cursor_tex, shape, scaled_hotspot)
