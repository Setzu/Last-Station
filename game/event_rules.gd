extends RefCounted
## Règles des aléas. Le numéro de trajet commence à 1, quelle que soit la profondeur.
const B = preload("res://core/balance.gd")
# Encodage entier stable après un aller-retour JSON. La zone utile de
# randf() [0,45 ; 1] est représentable exactement avec ce dénominateur.
const ROLL_SCALE := 1 << 25
const FIRST_TRIP := 4
const STACK_FROM := 10
# Un groupe interdit reste interdit dans tout surensemble, quel que soit l'ordre.
const COMBINATIONS := [
	{"ids": ["ambush", "rain"], "from": 20},
	{"ids": ["ambush", "sandstorm"], "from": 20},
	{"ids": ["ambush", "snowstorm"], "from": 20},
	{"ids": ["ambush", "thunderstorm"], "from": 20},
	{"ids": ["breakdown", "rain"], "from": 20},
	{"ids": ["breakdown", "sandstorm"], "from": 20},
	{"ids": ["breakdown", "snowstorm"], "from": 20},
	{"ids": ["breakdown", "thunderstorm"], "from": 20},
	{"ids": ["static", "sandstorm"], "from": 20},
	{"ids": ["static", "thunderstorm"], "from": 20},
]

## Règle centralisée de compatibilité Évènement/boss.
## L'Embuscade et le Trajet paisible sont interdits sur tous les boss,
## en Campagne comme en Survie, quelle que soit la difficulté ou la progression.
## Les autres évènements restent disponibles sur les boss.
static func boss_event_allowed(boss: bool, event: String) -> bool:
	return not (boss and event in ["peace", "ambush"])


static func eligible(trip: int, effects: Array) -> bool:
	if effects.is_empty():
		return true
	if trip < FIRST_TRIP or (effects.size() > 1 and trip < STACK_FROM):
		return false
	for rule in COMBINATIONS:
		if trip >= rule.from:
			continue
		var matches := true
		for effect in rule.ids:
			if not effects.has(effect):
				matches = false
				break
		if matches:
			return false
	return true


# Les tirages sont conservés pour une bifurcation qui peut être atteinte
# après des nombres de trajets différents. Aucune relance lors de la consultation.
static func draw(rng: RandomNumberGenerator, depth: int, odds: float, climate: String, boss: bool, country: int) -> Array:
	# Les quatre premières profondeurs ne consommaient pas le RNG de la carte.
	# Conserver sa séquence pour les autres pays, voies et risques.
	if depth <= 4:
		var local := RandomNumberGenerator.new()
		local.seed = hash("%d/events/%d" % [rng.state, country])
		rng = local
	var weather := climate if rng.randf() < odds else ""
	var roll := rng.randf()
	var event := ""
	if roll < B.EVENT_ODDS:
		event = B.EVENTS[rng.randi_range(0, B.EVENTS.size() - 1)]
		if not boss_event_allowed(boss, event):
			event = ""
	return [weather, event, int(roll * ROLL_SCALE)]


static func select(trip: int, ticket: Array, odds: float, climate: String, boss: bool) -> Array:
	if trip < FIRST_TRIP:
		return ["", ""]
	var weather: String = ticket[0]
	var event: String = ticket[1]
	if not boss_event_allowed(boss, event):
		return [weather, ""]
	if weather != "":
		if event != "" and not eligible(trip, [weather, event]):
			event = ""
		return [weather, event]
	# Sur les trajets secs sans événement, réaffecter la masse des couples
	# interdits aux événements seuls. Ne jamais renforcer un couple autorisé.
	# Quand il manque des cases libres, conserver la fréquence météo (malus inclus).
	var roll := float(ticket[2]) / ROLL_SCALE
	if event == "" and roll >= B.EVENT_ODDS and odds > 0.0 and odds < 1.0:
		var blocked := []
		for key in B.EVENTS:
			if not boss_event_allowed(boss, key):
				continue
			if not eligible(trip, [climate, key]):
				blocked.append(key)
		var mass := odds * B.EVENT_ODDS * blocked.size() / B.EVENTS.size()
		var available := (1.0 - odds) * (1.0 - B.EVENT_ODDS)
		var fraction := minf(1.0, mass / available)
		var offset := (roll - B.EVENT_ODDS) / (1.0 - B.EVENT_ODDS)
		if offset < fraction:
			event = blocked[mini(blocked.size()-1, int(offset / fraction * blocked.size()))]
	return ["", event]

