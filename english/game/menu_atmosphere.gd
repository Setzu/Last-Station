class_name MenuAtmosphere
extends Control
## Couche d'ambiance cinématographique du menu d'accueil.
## Aligne tous les effets (faisceau de phare, étincelles sur les rails, braises,
## panaches de fumée, balise d'antenne, yeux des drones, silhouettes animées et halo solaire)
## sur les coordonnées exactes de terminal.png, quel que soit le ratio d'écran (PC / Android).

const DRONES_TEX := preload("res://assets/sprites/drones.png")
const DRONE_FRAMES := [
	Rect2(10, 55, 530, 275),
	Rect2(8, 378, 532, 300),
	Rect2(4, 718, 536, 310),
]

# Coordonnées normalisées (0..1) calibrées sur assets/ui/terminal.png.
const UV_SUN := Vector2(0.785, 0.215)
const UV_BIG_DRONE_EYE := Vector2(0.782, 0.143)
const UV_SMALL_DRONE_EYE := Vector2(0.858, 0.214)
const UV_ANTENNA_TIP := Vector2(0.761, 0.253)
const UV_CAB_WINDOW := Vector2(0.742, 0.405)
const UV_HEADLIGHT := Vector2(0.558, 0.514)
const UV_DITCH_LEFT := Vector2(0.491, 0.594)
const UV_DITCH_RIGHT := Vector2(0.635, 0.592)
const UV_SPARK_1 := Vector2(0.684, 0.855)
const UV_SPARK_2 := Vector2(0.800, 0.822)
const UV_SMOKE_ORIGIN := Vector2(0.835, 0.480)
const UV_TURRET_TIP := Vector2(0.630, 0.257)

var _target_rect: TextureRect
var _tex_size := Vector2(1600, 900)
var _time := 0.0
var _glow_tex: Texture2D
var _soft_smoke_tex: Texture2D
var _add_mat := CanvasItemMaterial.new()
var _mouse_offset := Vector2.ZERO

# Conteneur enfant pour les éléments additifs et les drones sprites.
var _fx_add: Node2D
var _smoke_layer: Node2D
var _drone_layer: Node2D

var _sun_halo: Sprite2D
var _headlight_halo: Sprite2D
var _headlight_core: Sprite2D
var _ditch_l: Sprite2D
var _ditch_r: Sprite2D
var _spark_flare_1: Sprite2D
var _spark_flare_2: Sprite2D
var _antenna_glow: Sprite2D
var _eye_big: Sprite2D
var _eye_small: Sprite2D
var _cab_glow: Sprite2D
var _turret_glint: Sprite2D
var _beam_sprite: Sprite2D

var _sparks: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _motes: Array[Dictionary] = []
var _smoke_puffs: Array[Dictionary] = []
var _patrol_drones: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func setup(landscape_rect: TextureRect) -> void:
	_target_rect = landscape_rect
	if _target_rect != null and _target_rect.texture != null:
		_tex_size = _target_rect.texture.get_size()
		_target_rect.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_target_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_target_rect.stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_rng.randomize()

	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_tex = _make_radial_texture(128, 1.0, 2.2)
	_soft_smoke_tex = _make_radial_texture(96, 0.55, 1.35)

	_smoke_layer = Node2D.new()
	add_child(_smoke_layer)

	_drone_layer = Node2D.new()
	add_child(_drone_layer)

	_fx_add = Node2D.new()
	add_child(_fx_add)

	# Faisceau volumétrique additif doux (texture dégradée sans bord dur).
	_beam_sprite = Sprite2D.new()
	_beam_sprite.texture = _make_beam_texture(256, 128)
	_beam_sprite.material = _add_mat
	_beam_sprite.centered = false
	_beam_sprite.offset = Vector2(0.0, -64.0)
	_beam_sprite.modulate = Color(1.0, 0.85, 0.48, 0.50)
	_fx_add.add_child(_beam_sprite)

	_sun_halo = _add_glow(Color(1.0, 0.62, 0.22, 0.28))
	_headlight_halo = _add_glow(Color(1.0, 0.82, 0.40, 0.65))
	_headlight_core = _add_glow(Color(1.0, 0.96, 0.78, 0.90))
	_ditch_l = _add_glow(Color(1.0, 0.82, 0.42, 0.58))
	_ditch_r = _add_glow(Color(1.0, 0.82, 0.42, 0.58))
	_spark_flare_1 = _add_glow(Color(1.0, 0.76, 0.28, 0.85))
	_spark_flare_2 = _add_glow(Color(1.0, 0.70, 0.24, 0.70))
	_antenna_glow = _add_glow(Color(1.0, 0.24, 0.16, 0.95))
	_eye_big = _add_glow(Color(1.0, 0.20, 0.12, 0.92))
	_eye_small = _add_glow(Color(1.0, 0.22, 0.14, 0.85))
	_cab_glow = _add_glow(Color(1.0, 0.62, 0.22, 0.45))
	_turret_glint = _add_glow(Color(1.0, 0.92, 0.70, 0.40))

	_init_patrol_drones()
	_init_smoke()
	_init_embers()
	_init_motes()


func _add_glow(col: Color) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = _glow_tex
	sp.material = _add_mat
	sp.modulate = col
	_fx_add.add_child(sp)
	return sp


func _make_radial_texture(size: int, peak_alpha: float, falloff: float) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in size:
		for x in size:
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var d := sqrt(dx * dx + dy * dy)
			var a := pow(maxf(0.0, 1.0 - d), falloff) * peak_alpha
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _make_beam_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var half_h := float(h) * 0.5
	for x in w:
		var t := float(x) / float(w - 1) # 0 = près du phare, 1 = loin
		var cone_half := lerpf(0.14, 0.96, t)
		var len_fade := pow(1.0 - t, 1.55)
		for y in h:
			var dy := absf((float(y) + 0.5 - half_h) / half_h)
			var side := maxf(0.0, 1.0 - dy / cone_half)
			var a := pow(side, 2.2) * len_fade
			img.set_pixel(x, y, Color(1.0, 0.92, 0.68, a))
	return ImageTexture.create_from_image(img)


func _init_patrol_drones() -> void:
	for i in 2:
		var sp := Sprite2D.new()
		sp.texture = DRONES_TEX
		sp.region_enabled = true
		sp.region_rect = DRONE_FRAMES[i % DRONE_FRAMES.size()]
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sp.modulate = Color(0.14, 0.08, 0.06, 0.78 if i == 0 else 0.56)
		_drone_layer.add_child(sp)

		var eye := Sprite2D.new()
		eye.texture = _glow_tex
		eye.material = _add_mat
		eye.modulate = Color(1.0, 0.28, 0.14, 0.85)
		eye.scale = Vector2(0.18, 0.18)
		_fx_add.add_child(eye)

		_patrol_drones.append({
			"sprite": sp,
			"eye": eye,
			"u": 0.62 + i * 0.28,
			"v": 0.28 + i * 0.065,
			"speed": 0.022 + i * 0.011,
			"scale": 0.095 if i == 0 else 0.062,
			"phase": i * 2.4,
		})


func _init_smoke() -> void:
	for i in 12:
		var sp := Sprite2D.new()
		sp.texture = _soft_smoke_tex
		_smoke_layer.add_child(sp)
		_smoke_puffs.append({
			"sprite": sp,
			"age": _rng.randf(),
			"life": _rng.randf_range(2.6, 4.4),
			"spread": _rng.randf_range(-0.025, 0.03),
			"size": _rng.randf_range(0.55, 1.15),
		})


func _init_embers() -> void:
	for i in 38:
		_embers.append(_new_ember(true))


func _new_ember(scatter := false) -> Dictionary:
	return {
		"uv": Vector2(
			_rng.randf_range(0.05, 1.05) if scatter else _rng.randf_range(0.35, 1.08),
			_rng.randf_range(0.0, 0.98) if scatter else _rng.randf_range(0.75, 1.02)
		),
		"vel": Vector2(_rng.randf_range(-0.085, -0.022), _rng.randf_range(-0.095, -0.032)),
		"size": _rng.randf_range(1.4, 3.6),
		"phase": _rng.randf() * TAU,
		"warm": _rng.randf(),
	}


func _init_motes() -> void:
	for i in 22:
		_motes.append(_new_mote(true))


func _new_mote(scatter := false) -> Dictionary:
	var t := _rng.randf() if scatter else 0.0
	return {
		"t": t,
		"y_off": _rng.randf_range(-1.0, 1.0),
		"speed": _rng.randf_range(0.28, 0.65),
		"size": _rng.randf_range(1.2, 2.8),
		"phase": _rng.randf() * TAU,
	}


func _spawn_spark(origin_uv: Vector2, power: float) -> void:
	if _sparks.size() >= 64:
		return
	# Les étincelles filent vers l'arrière-droite le long du rail (la locomotive fonce vers l'avant-gauche).
	var angle := _rng.randf_range(-0.46, -0.06)
	var spd := _rng.randf_range(0.18, 0.46) * power
	_sparks.append({
		"uv": origin_uv + Vector2(_rng.randf_range(-0.008, 0.008), _rng.randf_range(-0.005, 0.005)),
		"vel": Vector2(cos(angle) * spd * 0.72, sin(angle) * spd * 0.56),
		"life": _rng.randf_range(0.22, 0.56),
		"max_life": 0.56,
		"width": _rng.randf_range(1.5, 2.9),
	})


func _get_cover_rect() -> Rect2:
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		return Rect2(Vector2.ZERO, Vector2(1280, 720))
	var img_aspect := _tex_size.x / maxf(1.0, _tex_size.y)
	var view_aspect := view.x / view.y
	var draw_sz := view
	if view_aspect > img_aspect:
		draw_sz.y = view.x / img_aspect
	else:
		draw_sz.x = view.y * img_aspect
	# Image fixe et nette (aucun zoom ni décalage qui ferait trembler le dessin).
	var pos := (view - draw_sz) * 0.5
	return Rect2(pos, draw_sz)


func _uv_to_px(r: Rect2, uv: Vector2) -> Vector2:
	return r.position + uv * r.size


func _process(delta: float) -> void:
	_time += delta
	var r := _get_cover_rect()

	# Verrouille Landscape sur le même rectangle fixe que les effets.
	if _target_rect != null and (_target_rect.position != r.position or _target_rect.size != r.size):
		_target_rect.position = r.position
		_target_rect.size = r.size

	var s := r.size.x / 1280.0

	# Halo solaire chaud pulsant doucement.
	var sun_p := _uv_to_px(r, UV_SUN)
	var sun_pulse := 1.0 + 0.06 * sin(_time * 0.85)
	_sun_halo.position = sun_p
	_sun_halo.scale = Vector2.ONE * (4.1 * s * sun_pulse)
	_sun_halo.modulate.a = 0.24 + 0.06 * sin(_time * 1.1)

	# Phare principal + léger scintillement électrique.
	var hl := _uv_to_px(r, UV_HEADLIGHT)
	var flicker := 0.94 + 0.06 * sin(_time * 17.3) * sin(_time * 5.1)
	_headlight_halo.position = hl
	_headlight_halo.scale = Vector2.ONE * (1.85 * s * (0.96 + 0.05 * flicker))
	_headlight_halo.modulate.a = 0.56 * flicker
	_headlight_core.position = hl
	_headlight_core.scale = Vector2.ONE * (0.62 * s * flicker)

	# Faisceau volumétrique doux du phare vers la gauche.
	var beam_dir := Vector2(-0.99, -0.07).normalized()
	_beam_sprite.position = hl
	_beam_sprite.rotation = beam_dir.angle()
	_beam_sprite.scale = Vector2(r.size.x * 0.34 / 256.0, (1.42 + 0.08 * sin(_time * 1.7)) * s)
	_beam_sprite.modulate.a = 0.52 * flicker

	# Feux auxiliaires de la locomotive.
	_ditch_l.position = _uv_to_px(r, UV_DITCH_LEFT)
	_ditch_l.scale = Vector2.ONE * (0.58 * s * flicker)
	_ditch_r.position = _uv_to_px(r, UV_DITCH_RIGHT)
	_ditch_r.scale = Vector2.ONE * (0.58 * s * flicker)

	# Balise radio sur l'antenne du toit.
	var strobe := pow(maxf(0.0, sin(_time * 3.8)), 6.0)
	_antenna_glow.position = _uv_to_px(r, UV_ANTENNA_TIP)
	_antenna_glow.scale = Vector2.ONE * (0.34 * s * (0.35 + strobe * 1.1))
	_antenna_glow.modulate.a = 0.12 + strobe * 0.88

	# Yeux rouges menaçants des deux drones peints dans le ciel.
	var eye_pulse_1 := 0.72 + 0.28 * sin(_time * 2.9)
	var eye_pulse_2 := 0.70 + 0.30 * sin(_time * 3.7 + 1.2)
	_eye_big.position = _uv_to_px(r, UV_BIG_DRONE_EYE)
	_eye_big.scale = Vector2.ONE * (0.28 * s * eye_pulse_1)
	_eye_big.modulate.a = 0.65 * eye_pulse_1
	_eye_small.position = _uv_to_px(r, UV_SMALL_DRONE_EYE)
	_eye_small.scale = Vector2.ONE * (0.19 * s * eye_pulse_2)
	_eye_small.modulate.a = 0.60 * eye_pulse_2

	# Lueur chaude de la cabine et reflet discret au bout du canon.
	_cab_glow.position = _uv_to_px(r, UV_CAB_WINDOW)
	_cab_glow.scale = Vector2.ONE * (0.62 * s)
	_cab_glow.modulate.a = 0.18 + 0.08 * sin(_time * 4.3)
	var glint := pow(maxf(0.0, sin(_time * 1.35)), 12.0)
	_turret_glint.position = _uv_to_px(r, UV_TURRET_TIP)
	_turret_glint.scale = Vector2.ONE * (0.42 * s * (0.4 + glint))
	_turret_glint.modulate.a = glint * 0.65

	# Flammes/étincelles de contact roues-rails.
	var sf1 := 0.65 + 0.55 * absf(sin(_time * 23.0) * cos(_time * 9.7))
	var sf2 := 0.55 + 0.60 * absf(sin(_time * 19.3 + 1.4))
	_spark_flare_1.position = _uv_to_px(r, UV_SPARK_1)
	_spark_flare_1.scale = Vector2.ONE * (0.85 * s * sf1)
	_spark_flare_2.position = _uv_to_px(r, UV_SPARK_2)
	_spark_flare_2.scale = Vector2.ONE * (0.68 * s * sf2)

	# Génération des étincelles projetées vers l'arrière-gauche/haut le long du rail.
	if _rng.randf() < delta * 46.0:
		_spawn_spark(UV_SPARK_1, 1.0)
	if _rng.randf() < delta * 30.0:
		_spawn_spark(UV_SPARK_2, 0.85)
	for i in range(_sparks.size() - 1, -1, -1):
		var sp_d: Dictionary = _sparks[i]
		sp_d["life"] = float(sp_d["life"]) - delta
		if float(sp_d["life"]) <= 0.0:
			_sparks.remove_at(i)
			continue
		var v: Vector2 = sp_d["vel"]
		v.y += 0.48 * delta # gravité légère
		sp_d["vel"] = v
		sp_d["uv"] = (sp_d["uv"] as Vector2) + v * delta

	# Braises chaudes dérivant dans le ciel et devant la fumée.
	for i in _embers.size():
		var e: Dictionary = _embers[i]
		var uv: Vector2 = e["uv"] + (e["vel"] as Vector2) * delta
		uv.x += sin(_time * 1.8 + float(e["phase"])) * 0.008 * delta
		if uv.x < -0.04 or uv.y < -0.04:
			_embers[i] = _new_ember(false)
		else:
			e["uv"] = uv

	# Poussières illuminées dans le cône du phare.
	for i in _motes.size():
		var m: Dictionary = _motes[i]
		var t := float(m["t"]) + float(m["speed"]) * delta
		if t >= 1.0:
			_motes[i] = _new_mote(false)
		else:
			m["t"] = t

	# Volutes de fumée derrière la locomotive.
	for puff in _smoke_puffs:
		var age := float(puff["age"]) + delta / float(puff["life"])
		if age >= 1.0:
			age -= 1.0
			puff["spread"] = _rng.randf_range(-0.025, 0.03)
		puff["age"] = age
		var p_uv := UV_SMOKE_ORIGIN + Vector2(age * 0.24, age * (0.14 + float(puff["spread"])))
		var p_sp: Sprite2D = puff["sprite"]
		p_sp.position = _uv_to_px(r, p_uv)
		var sc := float(puff["size"]) * (0.45 + age * 1.65) * s
		p_sp.scale = Vector2(sc, sc * 0.78)
		var alpha := sin(age * PI) * 0.22
		p_sp.modulate = Color(0.18, 0.22, 0.23, alpha).lerp(Color(0.82, 0.48, 0.26, alpha), age * 0.45)

	# Drones silhouettes patrouillant lentement devant le soleil.
	for d in _patrol_drones:
		var u := float(d["u"]) - float(d["speed"]) * delta
		if u < 0.34:
			u = 1.08
		d["u"] = u
		var bob := sin(_time * 2.2 + float(d["phase"])) * 0.012
		var p_px := _uv_to_px(r, Vector2(u, float(d["v"]) + bob))
		var dsp: Sprite2D = d["sprite"]
		dsp.position = p_px
		var dsc := float(d["scale"]) * s
		dsp.scale = Vector2(-dsc, dsc)
		dsp.rotation = sin(_time * 1.7 + float(d["phase"])) * 0.05
		var deye: Sprite2D = d["eye"]
		deye.position = p_px + Vector2(-4.0 * dsc * 10.0, 0.0)
		deye.scale = Vector2.ONE * (0.14 * s * (0.75 + 0.25 * sin(_time * 5.0 + float(d["phase"]))))

	queue_redraw()


func _draw() -> void:
	var r := _get_cover_rect()
	var s := r.size.x / 1280.0

	# Rayons de soleil très subtils en rotation lente derrière le convoi.
	var sun_px := _uv_to_px(r, UV_SUN)
	var ray_len := r.size.x * 0.48
	for i in 6:
		var a := _time * 0.045 + float(i) * (TAU / 6.0)
		var spread := 0.095
		var pts := PackedVector2Array([
			sun_px,
			sun_px + Vector2(cos(a - spread), sin(a - spread)) * ray_len,
			sun_px + Vector2(cos(a + spread), sin(a + spread)) * ray_len,
		])
		draw_colored_polygon(pts, Color(1.0, 0.68, 0.28, 0.028))

	# Poussières éclairées traversant le faisceau du phare.
	var hl := _uv_to_px(r, UV_HEADLIGHT)
	var beam_len := r.size.x * 0.30
	var beam_dir := Vector2(-0.99, -0.07).normalized()
	var beam_perp := Vector2(-beam_dir.y, beam_dir.x)
	for m in _motes:
		var t := float(m["t"])
		var half_w := lerpf(11.0, 82.0, t) * s
		var drift := sin(_time * 1.9 + float(m["phase"])) * 4.0 * s
		var pos := hl + beam_dir * (t * beam_len) + beam_perp * (float(m["y_off"]) * half_w + drift)
		var alpha := sin(t * PI) * 0.58
		draw_circle(pos, float(m["size"]) * s, Color(1.0, 0.90, 0.62, alpha))

	# Traînées d'étincelles vives projetées depuis les roues.
	for sp_d in _sparks:
		var life_r := clampf(float(sp_d["life"]) / float(sp_d["max_life"]), 0.0, 1.0)
		var p1 := _uv_to_px(r, sp_d["uv"] as Vector2)
		var vel: Vector2 = sp_d["vel"]
		var p0 := p1 - vel * r.size * 0.048
		var col := Color(1.0, 0.52, 0.14, life_r).lerp(Color(1.0, 0.95, 0.68, life_r), life_r)
		draw_line(p0, p1, col, float(sp_d["width"]) * s * life_r, true)

	# Braises incandescentes en suspension.
	for e in _embers:
		var p := _uv_to_px(r, e["uv"] as Vector2)
		var tw := 0.58 + 0.42 * sin(_time * 5.2 + float(e["phase"]))
		var col := Color(1.0, 0.46, 0.14, 0.88 * tw).lerp(Color(1.0, 0.88, 0.40, 0.96 * tw), float(e["warm"]))
		var rad := float(e["size"]) * s * (0.78 + 0.32 * tw)
		draw_circle(p, rad * 2.1, Color(col.r, col.g, col.b, col.a * 0.30))
		draw_circle(p, rad, col)
