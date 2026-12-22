extends RefCounted

const SHEETS := [
	preload("res://assets/ui/achievements/journeys.png"),
	preload("res://assets/ui/achievements/industry.png"),
	preload("res://assets/ui/achievements/challenges.png")
]
# Les cases sont liées aux identifiants, indépendamment du tri du carnet.
const IDS := [
	"trip1", "trip5", "trip10", "trip25", "trip50", "trip100", "kill10", "kill100",
	"kill500", "kill1000", "kill5000", "texas1", "texas10", "japan1", "japan10", "siberia1",
	"siberia10", "rain", "sandstorm", "snowstorm", "thunderstorm", "weatherall", "prod100", "prod1000",
	"prod10000", "cash1000", "cash10000", "cash1000000", "wag3", "wag6", "wag10", "tur3",
	"tur5", "tur10", "clean1", "clean5", "edge", "hard", "station50", "types",
	"boss_0", "boss_1", "boss_2", "boss_3", "boss_4", "lock", "trophy", "book"
]

const CUSTOM_BADGES := {
	"random_rails": "res://assets/ui/achievements/random_rails.png",
	"surv_old_school": "res://assets/ui/achievements/surv_old_school.png",
	"surv_exposed": "res://assets/ui/achievements/surv_exposed.png",
	"surv_small_convoy": "res://assets/ui/achievements/surv_small_convoy.png",
	"surv_hell_rails": "res://assets/ui/achievements/surv_hell_rails.png",
	"surv_against_odds": "res://assets/ui/achievements/surv_against_odds.png",
	"surv_far_horizon": "res://assets/ui/achievements/surv_far_horizon.png",
	"full_potential": "res://assets/ui/achievements/full_potential.png",
	"loco_fortress": "res://assets/ui/achievements/loco_fortress.png",
	"elite_convoy": "res://assets/ui/achievements/elite_convoy.png",
	"beyond_limits": "res://assets/ui/achievements/beyond_limits.png",
	"perfectionist": "res://assets/ui/achievements/perfectionist.png",
}

static func make(id: String, side: int, unlocked := true) -> TextureRect:
	var tex: Texture2D
	if CUSTOM_BADGES.has(id) and ResourceLoader.exists(CUSTOM_BADGES[id]):
		tex = load(CUSTOM_BADGES[id]) as Texture2D
	if tex != null:
		var custom_icon := TextureRect.new()
		custom_icon.texture = tex
		custom_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		custom_icon.custom_minimum_size = Vector2(side, side)
		custom_icon.size = custom_icon.custom_minimum_size
		custom_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var custom_mask := ShaderMaterial.new()
		custom_mask.shader = preload("res://shaders/badge.gdshader")
		custom_mask.set_shader_parameter("side", float(side))
		custom_mask.set_shader_parameter("unlocked", unlocked)
		custom_icon.material = custom_mask
		return custom_icon
	var idx := IDS.find(id)
	if idx < 0:
		idx = IDS.find("trophy")
	var sheet := idx >> 4
	var col := idx % 4
	var row := (idx >> 2) % 4
	var x := 158 + col * 310
	var y := 162 + row * 303
	if sheet == 1:
		y = 163 + row * 306
	elif sheet == 2:
		x = 155 + col * 313
		y = 156 + row * 313
	var radius := 151 if sheet == 2 else 145
	var art := AtlasTexture.new()
	art.atlas = SHEETS[sheet]
	art.region = Rect2(x-radius, y-radius, radius*2, radius*2)
	art.filter_clip = true
	var icon := TextureRect.new()
	icon.texture = art
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(side, side)
	icon.size = icon.custom_minimum_size
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask := ShaderMaterial.new()
	mask.shader = preload("res://shaders/badge.gdshader")
	mask.set_shader_parameter("side", float(side))
	mask.set_shader_parameter("unlocked", unlocked)
	icon.material = mask
	return icon
