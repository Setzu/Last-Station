extends Node2D

const MAPS := [preload("res://assets/biomes/landscapes.png"), preload("res://assets/biomes/horizons.png")]
const REGIONS := ["Texas", "Sibérie", "Japon", "Forêt tropicale", "Côte maritime", "Terres volcaniques", "Zone industrielle"]
const SLUGS := ["texas", "siberia", "japan", "tropical", "coast", "volcanic", "industrial"]
const PROFILES = preload("res://world/biome_profiles.gd").BIOMES
const SPEEDS := [0.037, 0.105, 0.245, 0.68, 1.0]
const TERRAIN_SPEED := 0.68
const FOREGROUND_SPEED := 1.0

const TERRAIN_OBJECT_Y := 450.0
const FOREGROUND_OBJECT_Y := 610.0
const WIDTHS := [1500, 1330, 1300, 1720, 1480]
# Subdivisions sans monument intercalées entre deux vues complètes (repli hérité).
const CUTS := [
	[[301,472], [292,631], [208,752]],
	[[331,698], [331,715], [252,697]],
	[[238,507], [334,808], [348,850]],
	[[233,457], [232,527], [309,686]],
	[[107,533], [212,683], [4,883]],
	[[102,470], [70,550], [206,795]],
	[[304,408], [98,449], [144,669]]
]
const NAMES := ["Horizon", "Landmarks", "Foothills", "Terrain", "Foreground"]
var current := -1
var target := -1
var blend := 1.0
var distance := 0.0
var layers: Array[Parallax2D] = []
var sky_root := Node2D.new()
var terrain_objects := Node2D.new()
var foreground_objects := Node2D.new()
var backdrop := ShaderMaterial.new()
var _layer_cache: Dictionary = {}

func _ready() -> void:
	var sky := ColorRect.new()
	sky.position.y = 82
	sky.size = Vector2(1280, 575)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.shader = preload("res://shaders/biome_sky.gdshader")
	sky.material = backdrop
	add_child(sky)
	add_child(sky_root)
	terrain_objects.name = "TerrainObjects"
	foreground_objects.name = "ForegroundObjects"

	terrain_objects.z_index = 1
	foreground_objects.z_index = 3

	add_child(terrain_objects)
	add_child(foreground_objects)

func _load_independent(index: int, layer_name: String) -> Texture2D:
	var key := "%s/%s" % [SLUGS[index], layer_name]
	if _layer_cache.has(key):
		return _layer_cache[key] as Texture2D
	var path := "res://assets/biomes/%s.png" % key
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_layer_cache[key] = tex
	return tex

func set_region(region: String, immediate: bool = false) -> void:
	var key: String = {"Col du Nord":"Sibérie", "Plaine du Sud":"Japon", "Vallée centrale":"Texas"}.get(region, region)
	var index := maxi(0, REGIONS.find(key))
	if index != target:
		if current != target:
			_finish_transition()
		target = index
		blend = 0.0
		_build(index)
	if immediate or current < 0:
		_finish_transition()
	_update_layers()
	_update_sky()

func _finish_transition() -> void:
	while layers.size() > SPEEDS.size():
		var old: Parallax2D = layers.pop_front()
		old.hide()
		old.queue_free()
	current = target
	blend = 1.0

# Même déplacement que les traverses, y compris à vitesse accélérée.
func advance(pixels: float) -> void:
	distance += pixels
	if blend < 1.0:
		blend = minf(1.0, blend + pixels / 1920.0)
		if blend >= 1.0:
			_finish_transition()
		_update_sky()
	_update_layers()

func _update_layers() -> void:
	var mix_value := smoothstep(0.0, 1.0, blend)
	for i in layers.size():
		var layer := layers[i]
		var rep := maxf(1.0, layer.repeat_size.x)
		var phase := fposmod(distance * SPEEDS[i % SPEEDS.size()], rep)
		layer.scroll_offset = Vector2(-phase, 0)
		if current != target:
			layer.modulate.a = mix_value if i >= SPEEDS.size() else (1.0 if i == 3 else 1.0 - mix_value)
		else:
			layer.modulate.a = 1.0

func _update_sky() -> void:
	for i in 3:
		var a := Color(PROFILES[current].sky[i])
		var b := Color(PROFILES[target].sky[i])
		backdrop.set_shader_parameter(["zenith", "horizon", "earth"][i], a.lerp(b, smoothstep(0.0, 1.0, blend)))

func _add_tiled_sprite(layer: Parallax2D, tex: Texture2D, target_w: float, target_h: float, bottom_y: float, tint_mod: Color = Color.WHITE) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.modulate = tint_mod
	var tex_sz := tex.get_size()
	var sx := (target_w + 1.0) / maxf(1.0, tex_sz.x)
	var sy := target_h / maxf(1.0, tex_sz.y) if target_h > 0.0 else sx
	sprite.scale = Vector2(sx, sy)
	sprite.position = Vector2(0.0, bottom_y - tex_sz.y * sy)
	layer.add_child(sprite)
	layer.repeat_size = Vector2(target_w, 0)

func _ground(layer: Parallax2D, index: int) -> void:
	var indep_terrain := _load_independent(index, "terrain")
	if indep_terrain != null:
		var tile_w := 1024.0
		var ground := Sprite2D.new()
		ground.texture = indep_terrain
		ground.centered = false
		ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ground.position.y = 400.0
		ground.scale = Vector2(tile_w, 256.0) / indep_terrain.get_size()
		# Léger ombrage sous les rails et au bas du décor (fidèle à l'esthétique existante).
		var shade := ColorRect.new()
		shade.position = Vector2(0.0, 400.0)
		shade.size = Vector2(tile_w, 256.0)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.0, 0.0, 0.0, 0.28), Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.20)])
		grad.offsets = PackedFloat32Array([0.0, 0.26, 1.0])
		var gtex := GradientTexture2D.new()
		gtex.gradient = grad
		gtex.fill_from = Vector2(0.0, 0.0)
		gtex.fill_to = Vector2(0.0, 1.0)
		var shade_sp := Sprite2D.new()
		shade_sp.texture = gtex
		shade_sp.centered = false
		shade_sp.position = Vector2(0.0, 400.0)
		shade_sp.scale = Vector2(tile_w, 256.0) / Vector2(gtex.width, gtex.height)
		layer.add_child(ground)
		layer.add_child(shade_sp)
		layer.repeat_size = Vector2(tile_w, 0)
		return
	var legacy_ground := Sprite2D.new()
	legacy_ground.texture = preload("res://assets/biomes/trackside_terrain.png")
	legacy_ground.centered = false
	legacy_ground.position.y = 400
	legacy_ground.scale = Vector2(WIDTHS[3] * 3, 256) / legacy_ground.texture.get_size()
	legacy_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("row", float(index))
	mat.set_shader_parameter("tint", Color(PROFILES[index].sky[2]))
	legacy_ground.material = mat
	layer.add_child(legacy_ground)
	layer.repeat_size = Vector2(WIDTHS[3] * 3, 0)

func _build(index: int) -> void:
	var data: Dictionary = PROFILES[index]
	var profiles := [data.ridge, data.land, data.near, [], [440, 656, 1.67, data.front]]
	var far_tex := _load_independent(index, "far_horizon")
	var mid_tex := _load_independent(index, "midground")
	var front_tex := _load_independent(index, "foreground")

	for depth in SPEEDS.size():
		var layer := Parallax2D.new()
		layer.name = NAMES[depth] + str(index)
		if depth == 4:
			layer.z_index = 2
		layer.follow_viewport = false
		layer.repeat_times = 3
		add_child(layer)
		layers.append(layer)

		if depth == 3:
			_ground(layer, index)
			continue

		if depth == 0 and far_tex != null:
			var sky_haze := Color.WHITE.lerp(Color(data.sky[1]), 0.16)
			# Reliefs lointains légèrement désaturés/voilés, ancrés juste derrière l'horizon des rails.
			var target_w := 1420.0
			var target_h := clampf(target_w * (far_tex.get_size().y / maxf(1.0, far_tex.get_size().x)), 200.0, 290.0)
			_add_tiled_sprite(layer, far_tex, target_w, target_h, 412.0, sky_haze)
			continue

		if depth == 1 and mid_tex != null:
			# Plan intermédiaire indépendant (collines, végétation, bâtiments).
			var target_w := 1360.0
			var max_h := 250.0
			var natural_h := target_w * (mid_tex.get_size().y / maxf(1.0, mid_tex.get_size().x))
			var target_h := minf(max_h, natural_h)
			_add_tiled_sprite(layer, mid_tex, target_w, target_h, 416.0, Color.WHITE)
			continue

		if depth == 2 and mid_tex != null:
			# Évite de superposer l'ancienne bande découpée sous un plan intermédiaire neuf.
			layer.repeat_size = Vector2(WIDTHS[2], 0)
			continue

		if depth == 4 and front_tex != null:
			# Premier plan net, contrasté, sous le niveau des rails pour ne jamais masquer le train.
			var target_w := 1320.0
			var target_h := clampf(target_w * (front_tex.get_size().y / maxf(1.0, front_tex.get_size().x)), 118.0, 178.0)
			_add_tiled_sprite(layer, front_tex, target_w, target_h, 656.0, Color.WHITE)
			continue

		# Repli propre sur les planches existantes pour les couches pas encore régénérées.
		layer.repeat_times = 2
		var x := 0
		for tile in 4:
			var width := roundi(WIDTHS[depth] * [1.0, 0.68, 1.16, 0.81][tile])
			_strip(layer, index, profiles[depth], x, width, tile, depth)
			x += width - 152
		layer.repeat_size = Vector2(x, 0)

func _strip(layer: Parallax2D, index: int, profile: Array, x: int, width: int, tile: int, depth: int) -> void:
	var edge: Array = profile[3]
	if tile % 2 == 1:
		var cut: Array = CUTS[index][depth] if depth < 3 else [180, 758]
		var section := []
		for i in range(0, edge.size(), 2):
			if edge[i] >= cut[0] and edge[i] <= cut[1]:
				section.append_array([edge[i], edge[i+1]])
		edge = section
	var start: float = edge[0]
	var end: float = edge[-2]
	var bottom: float = profile[0]
	var origin := Vector2(887 * (index % 2), 443 * ((index >> 1) % 2))
	var vertices := PackedVector2Array()
	var coords := PackedVector2Array()
	var points := edge + [end, bottom, start, bottom]
	for j in range(0, points.size(), 2):
		var u: float = points[j]
		var v: float = minf(points[j+1], bottom - 0.5) if j < edge.size() else bottom
		var t := inverse_lerp(start, end, u)
		var y: float = profile[1] + (v - bottom) * profile[2]
		vertices.append(Vector2(width * (1.0 - t if tile >= 2 else t), y))
		coords.append(origin + Vector2(u, v))
	var shape := Polygon2D.new()
	shape.position.x = x
	shape.texture = MAPS[index >> 2]
	shape.polygon = vertices
	shape.uv = coords
	shape.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/panorama.gdshader")
	mat.set_shader_parameter("width", float(width))
	mat.set_shader_parameter("depth", depth)
	mat.set_shader_parameter("biome", index)
	mat.set_shader_parameter("bottom", float(profile[1]))
	mat.set_shader_parameter("fade", [32.0, 18.0, 0.0, 0.0, 0.0][depth])
	mat.set_shader_parameter("haze", [0.23, 0.06, 0.0, 0.0, 0.0][depth])
	mat.set_shader_parameter("tint", Color(PROFILES[index].sky[1]))
	shape.material = mat
	layer.add_child(shape)
