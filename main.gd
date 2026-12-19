extends Node2D

const UI := preload("res://rail_ui.gd")
const UPGRADE_SOUND := "upgrade_purchase.wav"
var shop_status: Label
var trade_status: Label
var garage_status: Label
var wagon_preview: TextureRect
var convoy_status: Label
var capacity: ProgressBar

## Largeur de l'écran utilisée pour calibrer les motifs dupliqués (px).
const SCREEN_W := 1280.0

## Vitesses de parallaxe (px/s) : plus une couche est lointaine, plus elle défile lentement.
const MOUNTAIN_SPEED := 30.0
const RAIL_SPEED := 160.0

## Largeurs des motifs répétés de chaque couche mobile (px).
const MOUNTAIN_TILE := 1280.0
const SLEEPER_TILE := 240.0

## Intervalle de production (s) : la production totale du train
## (somme des wagons de production) est appliquée à chaque intervalle.
const PRODUCTION_INTERVAL := 1.0

## Durée du trajet avant la prochaine station (secondes).
const STATION_TIME := 60.0

## Prix de vente d'une ressource en station (pièces).
const RESOURCE_PRICE := 5

## Scène de la représentation graphique d'un wagon.
const WAGON_VIEW_SCENE: PackedScene = preload("res://wagon_view.tscn")
## Scènes des drones ennemis et de l'écran de game over.
const DRONE_SCENE: PackedScene = preload("res://drone.tscn")
const GAME_OVER_SCENE: PackedScene = preload("res://game_over.tscn")
## Scène de la tourelle (mitrailleuse automatique sur le toit de la loco).
const TURRET_SCENE: PackedScene = preload("res://turret.tscn")

## Intervalle d'apparition des drones ennemis pendant le trajet (secondes) :
## la station est une zone sûre, les drones n'y apparaissent ni n'y survivent.
const DRONE_SPAWN_INTERVAL := 15.0
## Dégâts bruts d'un tir de drone : le blindage du wagon ciblé les réduit,
## la locomotive (non blindée) les subit en entier.
const DRONE_DAMAGE := 5

## Position de la tourelle sur le toit de la locomotive
## (coordonnées locales de Player, sur le toit devant la cheminée).
const TURRET_POSITION := Vector2(48.0, -38.0)

## Position de la mitrailleuse sur le toit d'un wagon (coordonnées
## locales de la vue du wagon : milieu du toit, juste au-dessus du corps).
const TURRET_MOUNT_OFFSET := Vector2(55.0, -6.0)

## Largeur de la barre de vie de la locomotive (px), égale à sa largeur.
const LOCO_BAR_WIDTH := 90.0

## Position des wagons derrière la locomotive, au-dessus des rails (px) :
## le premier wagon est juste derrière la loco, les suivants en arrière.
const WAGON_FIRST_X := 545.0
const WAGON_Y := 304.0
const WAGON_SPACING := -120.0

@onready var locomotive: Node2D = $Player
@onready var enemies: Node2D = $Enemies
@onready var loco_health_bar: Node2D = $LocoHealthBar
@onready var loco_bar_fill: ColorRect = $LocoHealthBar/BarFill
@onready var mountains: Node2D = $Mountains
@onready var rails: Node2D = $Rails
@onready var counter: Label = $ResourceCounter
@onready var timer_label: Label = $StationTimer
@onready var restart_button: Button = $RestartButton
@onready var money_counter: Label = $MoneyCounter
@onready var sell_button: Button = $SellButton
@onready var wagon_panel: VBoxContainer = $WagonPanel
@onready var wagon_type_label: Label = $WagonPanel/TypeLabel
@onready var wagon_level_label: Label = $WagonPanel/LevelLabel
@onready var wagon_stats_label: Label = $WagonPanel/StatsLabel
@onready var wagon_upgrade_button: Button = $WagonPanel/UpgradeButton
@onready var wagon_resistance_button: Button = $WagonPanel/ResistanceButton
@onready var wagon_armor_button: Button = $WagonPanel/ArmorButton
@onready var wagon_turret_button: Button = $WagonPanel/TurretButton
@onready var wagon_repair_button: Button = $WagonPanel/RepairButton
@onready var wagon_close_button: Button = $WagonPanel/CloseButton

## Wagons du train : chaque wagon est une entité indépendante
## (type, niveau, statistiques, coût d'amélioration — voir Wagon).
var wagons: Array[Wagon] = []
## Représentations graphiques des wagons, indexées par identifiant.
var wagon_views: Dictionary = {}

## Points de vie de la locomotive : sa destruction entraîne le game over.
var locomotive_max_hp := SaveGame.LOCOMOTIVE_MAX_HP
var locomotive_resistance_cost := Wagon.BASE_RESISTANCE_COST
var locomotive_hp := SaveGame.LOCOMOTIVE_MAX_HP
## Chronomètre d'apparition des drones ennemis (secondes).
var drone_spawn_timer := 0.0
var station_number := 1
var boss: Drone
var boss_spawned := false
var boss_kind := 0
var boss_clock := 0.0
var boss_names := ["Le Colosse", "La Ruche", "Le Foudroyeur", "Le Dévastateur", "Le Titan"]
var boss_panel: ProgressBar
var boss_label: Label

var biome_art

var route_name := "Vallée centrale"
var destination := "Vallée centrale"
var route_factor := 1.0
var difficulty: int = SaveGame.difficulty
const HP_FACTOR := 0.8
const DAMAGE_FACTOR := 0.75
const WAVE_FACTOR := 0.8
var route_choice: OptionButton
var junction_dialog: AcceptDialog
var region_label: Label
var loco_panel_repair: Button
var loco_resistance_button: Button
var chosen_route := ""
var travel_info: Label
var speed_choice: OptionButton
var hud_top: ColorRect
var hud_top_line: ColorRect
var summary_dialog: AcceptDialog
var trip_produced := 0
var trip_damage := 0
var trip_kills := 0
var total_kills := 0
var best_station := 1
var station_sign: Label
var station_facade: Sprite2D
var station_buttons: Array[Button] = []
var move_left_button: Button
var move_right_button: Button
var loco_art
var money: int = SaveGame.STARTING_MONEY[difficulty]
var station_root: Node2D
var arriving_station := false
const STATION_APPROACH := 8.0
const STATION_TRAVEL := RAIL_SPEED * STATION_APPROACH
var panel_shell: PanelContainer
var loco_stats := TurretStats.new()
var loco_dialog: AcceptDialog
var loco_upgrade_buttons: Array[Button] = []
var shop_button: Button
var shop_dialog: ConfirmationDialog
var departure_dialog: ConfirmationDialog
var turret_buttons: Array[Button] = []
var second_turret_buttons: Array[Button] = []
var second_install: Button
var trade_dialog: ConfirmationDialog
var loco_repair_button: Button
var resources := 0
var production_time := 0.0
var time_left := STATION_TIME
var station_reached := true
var displayed_seconds := -1

## Wagon affiché dans le panneau de gestion (null si le panneau est fermé).
var selected_wagon: Wagon

## Menu pause instancié au démarrage (touche Échap).
var pause_menu: CanvasLayer
## Écran de game over instancié au démarrage (masqué tant que la
## locomotive est saine).
var game_over_menu: CanvasLayer
## Tourelle à mitrailleuse automatique (créée dans _ready, sur le toit de la loco).
var turret: Turret


var sound_manager: Node
var combat_fx: Node

var weather := ""
var night: Node2D
var trip_event := ""
var event_pending := false
var event_reward := 0
const ROUTES := ["Vallée centrale", "Col du Nord", "Plaine du Sud", "Forêt tropicale", "Côte maritime", "Terres volcaniques", "Zone industrielle"]
const EVENT_NAMES := {"salvage":"Train abandonné", "tunnel":"Tunnel", "ambush":"Embuscade", "breakdown":"Panne mécanique", "rich":"Zone riche", "peace":"Trajet paisible", "merchant":"Convoi marchand", "static":"Parasites électriques"}
var trip_duration := STATION_TIME
var day_clock := 0.0
var route_history: Dictionary = {}
var map_dialog: AcceptDialog
var map_content: Node2D
var repair_clock := 0.0
var production_fraction := 0.0

func _ready() -> void:
	MusicManager.set_region("")
	sound_manager = preload("res://audio_manager.gd").new()
	sound_manager.add_to_group("game_audio")
	add_child(sound_manager)
	loco_art = preload("res://train_art.gd").new()
	loco_art.kind = "locomotive"
	for part in locomotive.get_children():
		if part is Polygon2D:
			part.hide()
	locomotive.add_child(loco_art)
	# Si le menu principal a demandé de continuer une partie,
	# restaure l'état sauvegardé (le train est à l'arrêt en station).
	if SaveGame.continue_requested:
		SaveGame.continue_requested = false
		var data := SaveGame.load_game()
		if not data.is_empty():
			_apply_save(data)

	# Nouvelle partie : le train démarre avec un wagon de production
	# et un wagon de stockage, tous deux au niveau 1.
	if wagons.is_empty():
		wagons = Wagon.create_initial_wagons()

	# Duplique chaque motif jusqu'à couvrir l'écran + un carreau,
	# pour que le défilement ne laisse jamais de trou.
	$Sky.hide()
	$Mountains.hide()
	$Ground.hide()
	biome_art = preload("res://biome_art.gd").new()
	add_child(biome_art)
	move_child(biome_art, 0)
	biome_art.set_region(route_name, true)
	_tile($Rails/SleeperPattern, SLEEPER_TILE)

	# Crée la représentation cliquable de chaque wagon.
	_build_wagon_views()

	_setup_expansion_ui()
	_setup_travel_ui()
	_setup_tooltips()
	var weather_fx := preload("res://weather_fx.gd").new()
	add_child(weather_fx)
	move_child(weather_fx, counter.get_index())
	_setup_clean_hud()
	_setup_boss_ui()
	_setup_world_map()
	combat_fx = preload("res://combat_fx.gd").new()
	add_child(combat_fx)
	move_child(combat_fx, hud_top.get_index())
	night = preload("res://day_night.gd").new()
	add_child(night)
	move_child(night, hud_top.get_index())
	move_child(weather_fx, night.get_index())
	_refresh_travel_ui()
	_refresh_station_identity()
	_update_counter()
	_update_money()
	# Le train commence à l'arrêt dans une station.
	timer_label.text = "Station %d — zone sûre" % station_number
	restart_button.visible = true
	restart_button.text = "Commencer le périple" if station_number == 1 else "Repartir"
	_update_sell_button()
	restart_button.pressed.connect(_on_restart_pressed)
	departure_dialog = ConfirmationDialog.new()
	departure_dialog.title = "Ressources non vendues"
	departure_dialog.exclusive = true
	departure_dialog.get_ok_button().text = "Repartir quand même"
	departure_dialog.get_cancel_button().text = "Rester en station"
	departure_dialog.confirmed.connect(_choose_departure)
	add_child(departure_dialog)
	UI.window(departure_dialog)
	sell_button.pressed.connect(_on_sell_pressed)
	wagon_upgrade_button.pressed.connect(_on_wagon_upgrade_pressed)
	wagon_resistance_button.pressed.connect(_on_resistance_pressed)
	wagon_armor_button.pressed.connect(_on_armor_pressed)
	wagon_turret_button.pressed.connect(_on_turret_pressed)
	wagon_repair_button.pressed.connect(_on_repair_pressed)
	wagon_close_button.pressed.connect(_on_wagon_close_pressed)

	# Menu pause (touche Échap), créé masqué et activé à la demande.
	pause_menu = (preload("res://pause_menu.tscn").instantiate() as CanvasLayer)
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_resume_game)
	pause_menu.save_requested.connect(_on_pause_save)
	pause_menu.to_menu_requested.connect(_on_pause_to_menu)

	# Écran de game over (destruction de la locomotive), créé masqué.
	game_over_menu = (GAME_OVER_SCENE.instantiate() as CanvasLayer)
	add_child(game_over_menu)
	game_over_menu.menu_requested.connect(_on_game_over_to_menu)

	# Mitrailleuse automatique sur le toit de la locomotive, présente dès
	# le début de la partie. Le train démarre à l'arrêt en station :
	# la tourelle ne tire donc pas avant le premier départ.
	turret = (TURRET_SCENE.instantiate() as Turret)
	turret.enemies_root = enemies
	turret.position = TURRET_POSITION
	turret.set_can_shoot(false)
	locomotive.add_child(turret)
	turret.apply_stats(loco_stats)
	_refresh_locomotive_bar()


func _process(delta: float) -> void:
	if station_reached:
		# Station atteinte : défilement et production complètement arrêtés.
		return

	# Le train reste immobile à l'écran : c'est le monde qui défile
	# automatiquement de droite à gauche.
	_scroll(mountains, MOUNTAIN_TILE, MOUNTAIN_SPEED, delta)
	_scroll(rails, SLEEPER_TILE, RAIL_SPEED, delta)

	# Le bâtiment sortant et le bâtiment suivant partagent le même décor.
	if time_left <= STATION_APPROACH and not is_instance_valid(boss):
		if not arriving_station:
			sound_manager.play_whistle()
			_refresh_station_identity(destination, station_number + 1)
		arriving_station = true
		station_root.visible = true
		station_root.position.x = maxf(0.0, time_left - delta) * RAIL_SPEED
	elif not arriving_station and station_root.visible:
		station_root.position.x -= RAIL_SPEED * delta
		if station_root.position.x <= -SCREEN_W:
			station_root.hide()

	# Les wagons de production produisent `total_production()` ressources
	# par seconde, jusqu'à la capacité totale des wagons de stockage.
	if resources < total_storage():
		production_time += delta
		while production_time >= PRODUCTION_INTERVAL and resources < total_storage():
			production_fraction += total_production() * (0.7 if weather == "snowstorm" else 1.0) * (2.0 if trip_event == "rich" else 1.0)
			var produced := mini(int(production_fraction), total_storage() - resources)
			production_fraction -= int(production_fraction)
			resources += produced
			trip_produced += produced
			production_time -= PRODUCTION_INTERVAL
		if resources >= total_storage():
			# Le dernier pas ne doit pas faire dépasser la capacité :
			# on plafonne exactement au maximum (ex. « 100 / 100 »).
			resources = total_storage()
			production_time = 0.0
		_update_counter()

	repair_clock += delta
	if repair_clock >= 1.0:
		repair_clock -= 1.0
		_repair_in_transit()
	# Les drones ennemis apparaissent périodiquement pendant le trajet
	# et disparaissent tous à l'arrivée en station (zone sûre).
	drone_spawn_timer += delta
	if trip_event != "peace" and drone_spawn_timer >= _spawn_interval():
		drone_spawn_timer -= _spawn_interval()
		_spawn_wave()

	if event_pending and time_left <= _route_duration(destination) * 0.55:
		event_pending = false
		if trip_event == "salvage":
			var recovered := mini(maxi(0, total_storage() - resources), 30 + station_number * 5)
			resources += recovered
			_update_counter()
		elif trip_event == "merchant":
			event_reward = 150 + station_number * 40
			money += event_reward
			_update_money()
		elif trip_event == "ambush":
			_spawn_wave()
			_spawn_wave()
	if (station_number + 1) % 5 == 0 and not boss_spawned and time_left <= 25.0:
		_spawn_boss()
	if is_instance_valid(boss):
		_update_boss(delta)
		if time_left <= STATION_APPROACH + 1.0:
			time_left = STATION_APPROACH + 1.0
			return
	# Compte à rebours de la prochaine station.
	time_left -= delta
	day_clock = _cycle_phase(station_number, time_left, trip_duration)
	if time_left <= 0.0:
		time_left = 0.0
		station_reached = true
		station_number += 1
		route_name = destination
		if map_dialog.visible:
			_update_world_map()
		biome_art.set_region(route_name, true)
		biome_art.moving = false
		best_station = maxi(best_station, station_number)
		Engine.time_scale = 1.0
		speed_choice.select(0)
		_refresh_station_identity()
		_refresh_travel_ui()
		station_root.position.x = 0.0
		_refresh_shop()
		# La station est une zone sûre : les tourelles cessent de tirer.
		turret.set_can_shoot(false)
		_set_wagon_turrets_shooting(false)
		timer_label.text = "Station %d — zone sûre" % station_number
		restart_button.visible = true
		restart_button.text = "Repartir"
		Achievements.finish_trip(route_name, weather, trip_damage, float(locomotive_hp) / locomotive_max_hp, trip_produced)
		_set_train_motion(false)
		_clear_drones()
		drone_spawn_timer = 0.0
		_update_sell_button()
		_save_game()
		summary_dialog.dialog_text = "Ressources produites : %d\nEnnemis éliminés : %d\nDégâts subis : %d\nRecord de station : %d" % [trip_produced, trip_kills, trip_damage, best_station]
		if trip_event != "":
			summary_dialog.dialog_text += "\nÉvénement : " + str(EVENT_NAMES.get(trip_event, ""))
			if event_reward > 0:
				summary_dialog.dialog_text += " (+%d $)" % event_reward
		summary_dialog.popup_centered()
	else:
		_update_timer()


func _tile(pattern: Node2D, tile_width: float) -> void:
	var count := int(ceilf(SCREEN_W / tile_width)) + 2
	for i in range(1, count):
		var copy: Node2D = pattern.duplicate() as Node2D
		copy.position = Vector2(float(i) * tile_width, 0.0)
		pattern.get_parent().add_child(copy)


func _scroll(layer: Node2D, tile_width: float, speed: float, delta: float) -> void:
	layer.position.x -= speed * delta
	if layer.position.x <= -tile_width:
		layer.position.x += tile_width


## Production totale du train : somme des productions de chaque wagon.
func total_production() -> int:
	var total := 0
	for wagon in wagons:
		total += wagon.production_per_second()
	return total


## Capacité totale de stockage du train : somme des capacités de chaque wagon.
func total_storage() -> int:
	var total := 0
	for wagon in wagons:
		total += wagon.storage_capacity()
	return total


func _update_counter() -> void:
	_refresh_convoy_status()
	if capacity != null:
		capacity.max_value = maxi(1, total_storage())
		capacity.value = resources
	if travel_info != null and station_reached:
		_update_travel_info()
	counter.text = "Ressources : %d / %d" % [resources, total_storage()]


func _update_timer() -> void:
	var seconds := int(ceilf(time_left))
	if seconds != displayed_seconds:
		displayed_seconds = seconds
		timer_label.tooltip_text = {"rain":"Pluie : portée des tourelles -15 %", "sandstorm":"Sable : portée -40 %", "snowstorm":"Neige : production -30 %, durée +25 %", "thunderstorm":"Orage : blindage des wagons désactivé"}.get(weather, "Temps restant avant la prochaine station.")
		region_label.text = "Destination : " + _route_display(destination) + (" | " + str(EVENT_NAMES.get(trip_event, "")) if trip_event != "" else "")
		timer_label.text = "Station %d : %d s %s" % [station_number + 1, seconds, {"rain":"| Pluie", "sandstorm":"| Sable", "snowstorm":"| Neige", "thunderstorm":"| Orage"}.get(weather, "")]


func _update_money() -> void:
	money_counter.text = "Argent : %d $" % money
	# Les boutons du wagon sélectionné (améliorer, renforcer, blindage, réparer)
	# dépendent de l'argent disponible.
	_refresh_shop()
	_refresh_loco_upgrades()
	if selected_wagon != null:
		wagon_upgrade_button.disabled = money < selected_wagon.upgrade_cost
		wagon_resistance_button.disabled = money < selected_wagon.resistance_cost
		wagon_armor_button.disabled = not selected_wagon.can_upgrade_armor() or money < selected_wagon.armor_cost
		_refresh_wagon_turret_button()
		_refresh_repair_button()
		_refresh_turret_upgrades()


func _update_sell_button() -> void:
	# Le bouton de vente n'est visible qu'en station ;
	# il est désactivé dès que le stock est vide.
	sell_button.visible = false
	sell_button.disabled = resources <= 0


func _on_sell_pressed() -> void:
	# Vend tout le stock au prix de 5 $ l'unité, en station uniquement,
	# et actualise immédiatement les deux compteurs.
	if not station_reached or resources <= 0 or not _service_available("trade"):
		return
	var bonus := 0
	for wagon in wagons:
		if wagon.type == "raffinage" and not wagon.is_destroyed():
			bonus += _refining_bonus(wagon.level)
	Achievements.record({}, {"sales": resources * (RESOURCE_PRICE + bonus)})
	money += resources * (RESOURCE_PRICE + bonus)
	resources = 0
	sound_manager.play_effect("resource_sale.wav")
	production_time = 0.0
	_update_counter()
	_update_money()
	_update_sell_button()
	_save_game()


## Le joueur a cliqué sur la représentation d'un wagon :
## le panneau de gestion s'ouvre en station uniquement.
func _on_wagon_clicked(wagon: Wagon) -> void:
	if not station_reached:
		return
	selected_wagon = wagon
	_refresh_wagon_panel()
	panel_shell.visible = true
	wagon_panel.visible = true


## Crée la représentation graphique de chaque wagon sur les rails,
## dans l'ordre de la liste `wagons`.
func _build_wagon_views() -> void:
	var root: Node2D = $Wagons
	var x := WAGON_FIRST_X
	var spacing := minf(120.0, 535.0 / maxf(1.0, float(wagons.size())))
	var scale_factor := spacing / 120.0
	for wagon in wagons:
		var view: WagonView = WAGON_VIEW_SCENE.instantiate() as WagonView
		view.wagon = wagon
		view.position = Vector2(x + 110.0 * (1.0 - scale_factor), WAGON_Y + 81.0 * (1.0 - scale_factor))
		view.scale = Vector2.ONE * scale_factor
		root.add_child(view)
		wagon_views[wagon.id] = view
		view.clicked.connect(_on_wagon_clicked)
		# Le wagon a une mitrailleuse installée (restaurée de la sauvegarde) :
		# recréer l'instance graphique sur le toit du wagon.
		if wagon.turret_stats != null:
			_mount_wagon_turret(wagon, view)
		if wagon.second_turret_stats != null:
			_mount_wagon_turret(wagon, view, 2)
		x -= spacing


## Actualise le panneau de gestion du wagon sélectionné
## (niveau, statistiques, coûts d'amélioration, de résistance,
## de blindage, de réparation et l'emplacement mitrailleuse).
func _refresh_wagon_panel() -> void:
	if move_left_button != null and selected_wagon != null:
		move_left_button.disabled = wagons.find(selected_wagon) <= 0
		move_right_button.disabled = wagons.find(selected_wagon) >= wagons.size() - 1
	var wagon: Wagon = selected_wagon
	wagon_preview.texture = UI.wagon(wagon.type)
	wagon_type_label.text = wagon.type_label()
	wagon_type_label.tooltip_text = Wagon.role_description(wagon.type)
	wagon_upgrade_button.tooltip_text = Wagon.role_description(wagon.type)
	wagon_level_label.text = "Niveau %d" % wagon.level
	wagon_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wagon_stats_label.text = wagon.stats_text()
	wagon_upgrade_button.text = "Améliorer — %d $" % wagon.upgrade_cost
	wagon_upgrade_button.disabled = money < wagon.upgrade_cost
	wagon_resistance_button.text = "Renforcer (+%d PV max) — %d $" % [Wagon.RESISTANCE_HP_PER_LEVEL, wagon.resistance_cost]
	wagon_resistance_button.disabled = money < wagon.resistance_cost
	if wagon.can_upgrade_armor():
		wagon_armor_button.text = "Blindage niv. %d — %d %% de protection — %d $" % [wagon.armor_level, roundi(wagon.armor_reduction() * 100.0), wagon.armor_cost]
		wagon_armor_button.disabled = money < wagon.armor_cost
	else:
		wagon_armor_button.text = "Blindage maximum — %d %% de protection" % roundi(wagon.armor_reduction() * 100.0)
		wagon_armor_button.disabled = true
	_refresh_wagon_turret_button()
	_refresh_repair_button()
	_refresh_turret_upgrades()


## Réinitialise le bouton « Réparer » : réparation complète si l'argent
## suffit, sinon partielle (2 $ par PV, au maximum ce que l'argent permet).
func _refresh_repair_button() -> void:
	if not _service_available("garage"):
		wagon_repair_button.text = "Garage indisponible"
		wagon_repair_button.disabled = true
		return
	if selected_wagon == null:
		return
	var wagon: Wagon = selected_wagon
	if wagon.hp >= wagon.max_hp:
		wagon_repair_button.text = "Réparer — PV complets"
		wagon_repair_button.disabled = true
		return
	var missing := wagon.max_hp - wagon.hp
	var affordable := mini(missing, money / Wagon.REPAIR_COST_PER_HP)
	if affordable <= 0:
		wagon_repair_button.text = "Réparer — %d $ minimum" % Wagon.REPAIR_COST_PER_HP
		wagon_repair_button.disabled = true
	elif affordable < missing:
		wagon_repair_button.text = "Réparer %d PV / %d — %d $" % [affordable, missing, affordable * Wagon.REPAIR_COST_PER_HP]
		wagon_repair_button.disabled = false
	else:
		wagon_repair_button.text = "Réparer %d PV — %d $" % [missing, wagon.repair_cost()]
		wagon_repair_button.disabled = false


## Améliore le wagon sélectionné (station uniquement) et applique
## la règle de coût (×1.5, arrondi supérieur).
func _on_wagon_upgrade_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	if money < selected_wagon.upgrade_cost:
		return
	money -= selected_wagon.upgrade_cost
	selected_wagon.upgrade()
	sound_manager.play_effect(UPGRADE_SOUND)
	_update_money()
	_update_counter()
	_refresh_wagon_panel()
	_refresh_selected_wagon_view()
	_save_game()


## Achète un point de résistance au wagon sélectionné (station uniquement) :
## +25 PV maxima, et le coût suivant augmente de 50 %.
func _on_resistance_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	if money < selected_wagon.resistance_cost:
		return
	money -= selected_wagon.resistance_cost
	selected_wagon.buy_resistance()
	sound_manager.play_effect(UPGRADE_SOUND)
	_update_money()
	_refresh_wagon_panel()
	_refresh_selected_wagon_view()
	_save_game()


## Achète un niveau de blindage au wagon sélectionné (station uniquement) :
## +10 % de réduction des dégâts, jusqu'à 50 % au niveau maximum,
## et le coût suivant augmente de 50 %.
func _on_armor_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	if not selected_wagon.can_upgrade_armor():
		return
	if money < selected_wagon.armor_cost:
		return
	money -= selected_wagon.armor_cost
	selected_wagon.buy_armor()
	sound_manager.play_effect(UPGRADE_SOUND)
	_update_money()
	_refresh_wagon_panel()
	_save_game()


## Réinitialise le bouton « Mitrailleuse » : emplacement libre →
## installation au coût de base ; emplacement déjà occupé → bouton verrouillé.
func _refresh_wagon_turret_button() -> void:
	if selected_wagon == null:
		return
	var wagon: Wagon = selected_wagon
	if wagon.turret_stats != null:
		wagon_turret_button.text = "T1 : " + TurretStats.NAMES[wagon.turret_stats.kind] + " — changer"
		wagon_turret_button.disabled = false
		return
	var cost := TurretStats.INSTALL_COST
	wagon_turret_button.text = "Choisir une tourelle — dès %d $" % cost
	wagon_turret_button.disabled = money < cost


## Installe une mitrailleuse automatique sur le wagon sélectionné
## (station uniquement) : l'emplacement doit être libre et l'argent suffisant.
func _on_turret_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	_open_weapon_shop(selected_wagon, 1)


## Monte une nouvelle mitrailleuse sur le wagon : crée ses statistiques
## puis l'instance graphique (sauvegardée par le wagon pour la partie).
func _install_wagon_turret(wagon: Wagon) -> void:
	wagon.turret_stats = TurretStats.new()
	_mount_wagon_turret(wagon, wagon_views.get(wagon.id))


## Crée l'instance graphique de la mitrailleuse du wagon, sur le toit
## de la vue du wagon (coordonnées locales de cette vue) et avec ses
## statistiques ; elle est armée dès que le train est en route.
func _mount_wagon_turret(wagon: Wagon, view: WagonView, slot: int = 1) -> void:
	var stats: TurretStats = wagon.turret_stats if slot == 1 else wagon.second_turret_stats
	if view == null or stats == null:
		return
	var t := TURRET_SCENE.instantiate() as Turret
	t.enemies_root = enemies
	t.apply_stats(stats)
	t.set_meta("slot", slot)
	t.position = Vector2(30 if slot == 1 else 80, -6) if wagon.type == "defense" else TURRET_MOUNT_OFFSET
	t.set_can_shoot(not station_reached and not wagon.is_destroyed())
	view.add_child(t)


## Fait tirer (ou cesse de tirer) toutes les mitrailleuses installées
## sur les wagons (celle de la locomotive est gérée séparément).
func _set_wagon_turrets_shooting(value: bool) -> void:
	for view in wagon_views.values():
		for child in view.get_children():
			if child is Turret:
				(child as Turret).set_can_shoot(value and not (view as WagonView).wagon.is_destroyed())


## Répare le wagon sélectionné (station uniquement), au tarif de
## 2 $ par point de vie restauré : complètement si l'argent suffit,
## sinon partiellement (au maximum ce que l'argent disponible permet).
func _on_repair_pressed() -> void:
	if not _service_available("garage"):
		return
	if not station_reached or selected_wagon == null:
		return
	var wagon: Wagon = selected_wagon
	if wagon.hp >= wagon.max_hp:
		return
	var affordable := mini(wagon.max_hp - wagon.hp, money / Wagon.REPAIR_COST_PER_HP)
	if affordable <= 0:
		return
	money -= affordable * Wagon.REPAIR_COST_PER_HP
	wagon.hp += affordable
	_update_money()
	_refresh_wagon_panel()
	_refresh_selected_wagon_view()
	_save_game()


## Rafraîchit la barre de vie et l'affichage du wagon sélectionné
## (à appeler après toute modification de son état).
func _refresh_selected_wagon_view() -> void:
	if selected_wagon == null:
		return
	var view: WagonView = wagon_views.get(selected_wagon.id)
	if view != null:
		view.refresh()


func _on_wagon_close_pressed() -> void:
	wagon_panel.visible = false
	panel_shell.visible = false
	selected_wagon = null


## Fait apparaître un drone ennemi hors écran (à droite) qui vise
## aléatoirement un élément du train : la locomotive ou un wagon.
## `fly_to` est appelé APRÈS l'ajout à l'arbre : les variables @onready
## du drone (comme `beam`) ne sont résolues qu'au moment du _ready().
func _spawn_wave() -> void:
	var count := mini(6, 1 + int((station_number - 1) / 3.0))
	count = maxi(1, int(roundf(count * WAVE_FACTOR)))
	for i in range(count):
		_spawn_drone(i)

func _spawn_drone(index: int = 0) -> void:
	var drone := DRONE_SCENE.instantiate() as Drone
	var from_left := index % 2 == 1 or (station_number >= 4 and randf() < 0.35)
	drone.position = Vector2(-60.0 - index * 25.0 if from_left else SCREEN_W + 60.0 + index * 25.0, randf_range(60.0, 300.0))
	drone.defeated.connect(_on_drone_defeated)
	drone.hit_dealt.connect(func(t: Node2D) -> void: _on_drone_hit(t, drone))
	enemies.add_child(drone)
	drone.configure_difficulty(maxi(1, int((35 + (station_number - 1) * 7) * route_factor * HP_FACTOR)), maxi(1, int((DRONE_DAMAGE + int((station_number - 1) / 2.0)) * route_factor * DAMAGE_FACTOR)))
	var roll := randf()
	if station_number >= 12 and roll < 0.40:
		var kind := randi_range(3, 7)
		drone.configure_type(kind)
		if kind == 7:
			drone.position.y = 510.0
	elif station_number >= 7 and roll < 0.18:
		drone.configure_type(2)
	elif station_number >= 4 and roll < 0.38:
		drone.configure_type(1)
	drone.fly_to(_random_train_target())


## Élément aléatoire du train à cibler : la locomotive ou un wagon
## (sauf `exclude`, pour forcer un changement de cible).
func _random_train_target(exclude: Node2D = null) -> Node2D:
	var targets: Array[Node2D] = [locomotive]
	for view in wagon_views.values():
		if view != exclude and not (view as WagonView).wagon.is_destroyed():
			targets.append(view)
	return targets[randi() % targets.size()]


## Supprime tous les drones en vol (arrivée en station ou game over).
func _clear_drones() -> void:
	for drone in enemies.get_children():
		drone.queue_free()


## Un drone a touché sa cible : dégâts réduits par le blindage si la
## cible est un wagon ; la locomotive (non blindée) les subit en entier.
## Si la locomotive est détruite, c'est le game over ; si le wagon ciblé
## est détruit, le drone repart vers un autre élément du train.
func _on_drone_hit(target: Node2D, drone: Drone) -> void:
	if target == locomotive:
		trip_damage += mini(locomotive_hp, drone.attack_damage)
		locomotive_hp = maxi(locomotive_hp - drone.attack_damage, 0)
		_refresh_locomotive_bar()
		_flash(locomotive)
		combat_fx.call("impact", locomotive.global_position + Vector2(44, -8), drone.enemy_type, true)
		if locomotive_hp <= 0:
			combat_fx.call("explosion", locomotive.global_position + Vector2(44, 0), 2.0)
			_game_over()
		return
	var view: WagonView = target as WagonView
	if view == null or view.wagon == null:
		return
	var wagon: Wagon = view.wagon
	var damage := maxi(1, int(roundf(float(drone.attack_damage) * (1.0 - (0.0 if weather == "thunderstorm" else wagon.armor_reduction())))))
	trip_damage += mini(wagon.hp, damage)
	wagon.hp = maxi(wagon.hp - damage, 0)
	view.refresh()
	_flash(view)
	combat_fx.call("impact", view.to_global(Vector2(55, 26)), drone.enemy_type, true)
	if wagon.is_destroyed():
		combat_fx.call("explosion", view.to_global(Vector2(55, 26)), 1.5)
	_set_wagon_turrets_shooting(not station_reached)
	resources = mini(resources, total_storage())
	if selected_wagon == wagon:
		_refresh_wagon_panel()
	_update_counter()
	if wagon.is_destroyed():
		drone.fly_to(_random_train_target(view))


## La locomotive est détruite : la partie est perdue. La sauvegarde est
## supprimée, le jeu est mis en pause et l'écran de game over s'affiche.
func _game_over() -> void:
	sound_manager.stop_all()
	Engine.time_scale = 1.0
	_clear_drones()
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	SaveGame.delete_save()
	wagon_panel.visible = false
	panel_shell.visible = false
	selected_wagon = null
	get_tree().paused = true
	game_over_menu.visible = true


## Bouton « Menu principal » de l'écran de game over : retour au menu
## (la sauvegarde ayant été supprimée, « Continuer » sera désactivé).
func _on_game_over_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


## La barre de vie de la locomotive est masquée tant qu'elle n'est pas
## endommagée (comme celle des wagons) ; sinon sa longueur et sa couleur
## reflètent les PV restants.
func _refresh_locomotive_bar() -> void:
	_refresh_convoy_status()
	if locomotive_hp >= locomotive_max_hp:
		loco_health_bar.visible = false
		return
	loco_health_bar.visible = true
	var ratio := float(locomotive_hp) / float(locomotive_max_hp)
	# La largeur du remplissage est pilotée uniquement par le code :
	# aucun minimum ne doit la retenir (elle resterait « pleine »).
	loco_bar_fill.custom_minimum_size = Vector2(0, 0)
	loco_bar_fill.set_deferred("size", Vector2(LOCO_BAR_WIDTH * ratio, 8.0))
	loco_bar_fill.color = _loco_bar_color(ratio)


## Vert au-delà de 50 % de vie, orange au-delà de 25 %, sinon rouge.
func _loco_bar_color(ratio: float) -> Color:
	if ratio > 0.5:
		return Color(0.3, 0.85, 0.3)
	if ratio > 0.25:
		return Color(0.95, 0.65, 0.2)
	return Color(0.9, 0.25, 0.2)


## Sauvegarde automatique de la progression dans user://savegame.json
## (format et validation centralisés dans l'autoload SaveGame) :
## chaque wagon est conservé individuellement.
func _save_game() -> void:
	var types := {}
	var armed := 1
	for w in wagons:
		types[w.type] = true
		if w.turret_stats != null:
			armed += 1
		if w.second_turret_stats != null:
			armed += 1
	Achievements.record({"wagons": wagons.size(), "types": types.size(), "turrets": armed, "station": station_number, "hard": station_number if difficulty == 2 else 0})
	var wagon_data: Array = []
	for wagon in wagons:
		wagon_data.append(wagon.to_dict())
	SaveGame.save_game({
		"station_number": station_number,
		"route_history": route_history,
		"difficulty": difficulty,
		"route_name": route_name,
		"total_kills": total_kills,
		"best_station": best_station,
		"loco_turret": loco_stats.to_dict(),
		"money": money,
		"resources": resources,
		"locomotive": {"max_hp": locomotive_max_hp, "hp": locomotive_hp, "resistance_cost": locomotive_resistance_cost},
		"wagons": wagon_data,
	})


## Restaure l'état sauvegardé, avec une sécurité sur les bornes.
## (Les sauvegardes antérieures au système de wagons sont déjà
## migrées au format courant par SaveGame.load_game().)
func _apply_save(data: Dictionary) -> void:
	difficulty = clampi(int(data.get("difficulty", 2)), 0, 2)
	station_number = maxi(1, int(data.get("station_number", 1)))
	day_clock = _cycle_phase(station_number, 0.0, 0.0)
	if data.get("route_history") is Dictionary:
		route_history = data["route_history"]
	route_name = str(data.get("route_name", "Vallée centrale"))
	total_kills = int(data.get("total_kills", 0))
	best_station = maxi(station_number, int(data.get("best_station", 1)))
	var saved_stats: Variant = data.get("loco_turret", {})
	if saved_stats is Dictionary:
		loco_stats = TurretStats.from_dict(saved_stats)
	money = maxi(int(data["money"]), 0)
	var restored: Array[Wagon] = []
	for wagon_data in data["wagons"]:
		var wagon := Wagon.from_dict(wagon_data)
		if wagon != null:
			restored.append(wagon)
	if restored.is_empty():
		restored = Wagon.create_initial_wagons()
	wagons = restored
	# Points de vie de la locomotive : absents des sauvegardes antérieures
	# (elle est alors considérée saine) ; un PV nul est impossible car le
	# game over supprime la sauvegarde.
	var loco_data: Variant = data.get("locomotive")
	var saved_loco_hp := SaveGame.LOCOMOTIVE_MAX_HP
	if loco_data is Dictionary:
		locomotive_max_hp = maxi(SaveGame.LOCOMOTIVE_MAX_HP, int(loco_data.get("max_hp", SaveGame.LOCOMOTIVE_MAX_HP)))
		locomotive_resistance_cost = maxi(Wagon.BASE_RESISTANCE_COST, int(loco_data.get("resistance_cost", Wagon.BASE_RESISTANCE_COST)))
		var hp_value: Variant = (loco_data as Dictionary).get("hp")
		if hp_value is int or hp_value is float:
			saved_loco_hp = int(hp_value)
	locomotive_hp = clampi(saved_loco_hp, 1, locomotive_max_hp)
	_refresh_locomotive_bar()
	# Ressources bornées à la capacité au chargement : une valeur excédante
	# présente dans la sauvegarde ne peut pas être restaurée au-delà du
	# stockage total (ex. « 102 » devient « 100 » pour une capacité de 100).
	resources = clampi(int(data["resources"]), 0, total_storage())
	# Le train est restauré à l'arrêt en station.
	station_reached = true
	time_left = STATION_TIME
	production_time = 0.0


func _unhandled_input(event: InputEvent) -> void:
	# L'écran de game over absorbe toute l'entrée : le menu pause
	# ne doit pas pouvoir s'ouvrir par-dessus.
	if game_over_menu != null and game_over_menu.visible:
		get_viewport().set_input_as_handled()
		return
	if station_reached and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Rect2(0, -45, 90, 70).has_point(locomotive.get_local_mouse_position()):
			_open_loco_dialog()
			get_viewport().set_input_as_handled()
			return
	# Échap ouvre le menu pause s'il est fermé,
	# et le ferme (reprend la partie) s'il est ouvert.
	if event.is_action_pressed("ui_cancel"):
		if pause_menu.visible:
			_resume_game()
		else:
			_open_pause_menu()
		get_viewport().set_input_as_handled()


func _open_pause_menu() -> void:
	# Le SceneTree est mis en pause : production, chronomètre et défilement
	# sont complètement suspendus ; seul le menu pause
	# (PROCESS_MODE_WHEN_PAUSED) reste interactif.
	pause_menu.set_save_enabled(station_reached)
	pause_menu.visible = true
	get_tree().paused = true


func _resume_game() -> void:
	pause_menu.visible = false
	get_tree().paused = false


func _on_pause_save() -> void:
	# Réutilise le système de sauvegarde existant, en station uniquement.
	if not station_reached:
		return
	_save_game()
	pause_menu.flash_saved()


func _on_pause_to_menu() -> void:
	Engine.time_scale = 1.0
	# Reprend le SceneTree avant de changer de scène,
	# sinon le menu principal resterait en pause.
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


func _on_restart_pressed() -> void:
	if not station_reached:
		return
	var warnings: Array[String] = []
	if resources > 0:
		warnings.append("%d ressources non vendues (%d $)." % [resources, resources * RESOURCE_PRICE])
	for wagon in wagons:
		if wagon.is_destroyed():
			warnings.append("Un wagon est hors service.")
	if float(locomotive_hp) / float(locomotive_max_hp) < 0.3:
		warnings.append("Locomotive fortement endommagée.")
	if not warnings.is_empty():
		departure_dialog.title = "Avant le départ"
		departure_dialog.dialog_text = "\n".join(warnings) + "\nRepartir quand même ?"
		departure_dialog.popup_centered()
		return
	_choose_departure()

func _choose_departure() -> void:
	if station_number % 3 == 0:
		for child in junction_dialog.get_children():
			if child is ScrollContainer:
				for option in child.get_child(0).get_children():
					option.visible = int(option.get_meta("route_index", 0)) < mini(7, 3 + int(station_number / 6.0))
		junction_dialog.popup_centered(Vector2i(680, 620))
	else:
		chosen_route = _automatic_route()
		_depart_station()

func _automatic_route() -> String:
	var routes := ROUTES.slice(0, mini(7, 3 + int(station_number / 6.0)))
	if station_number % 5 == 0:
		return routes[(routes.find(route_name) + 1) % routes.size()]
	return route_name

func _select_destination(name: String) -> void:
	chosen_route = name
	junction_dialog.hide()
	_depart_station()

func _depart_station() -> void:
	if not station_reached:
		return
	# Le train repart : le chronomètre et les animations repartent de zéro,
	# mais les ressources déjà accumulées sont conservées.
	restart_button.visible = false
	sell_button.visible = false
	wagon_panel.visible = false
	panel_shell.visible = false
	selected_wagon = null
	station_reached = false
	destination = chosen_route
	route_history[str(station_number)] = route_name
	route_history[str(station_number + 1)] = destination
	route_factor = _route_danger(destination)
	biome_art.set_region(destination)
	biome_art.moving = true
	trip_produced = 0
	trip_damage = 0
	trip_kills = 0
	boss_spawned = false
	boss_clock = 0.0
	_refresh_travel_ui()
	_set_train_motion(true)
	arriving_station = false
	station_root.position.x = 0.0
	_refresh_shop()
	# Les tourelles reprennent le tir pour la durée du trajet
	# (celle de la locomotive et celles montées sur les wagons).
	turret.set_can_shoot(true)
	_set_wagon_turrets_shooting(true)
	weather = ""
	if randf() < 0.4:
		weather = "snowstorm" if destination == "Col du Nord" else ("sandstorm" if destination == "Vallée centrale" else "rain")
		if randf() < 0.25:
			weather = "thunderstorm"
	sound_manager.set_weather(weather)
	MusicManager.set_region(destination)
	production_fraction = 0.0
	time_left = _route_duration(destination) * (1.25 if weather == "snowstorm" else 1.0)
	trip_event = ""
	event_reward = 0
	event_pending = false
	if randf() < 0.45:
		var options := ["salvage", "tunnel", "ambush", "breakdown", "rich", "peace", "merchant", "static"]
		if (station_number + 1) % 5 == 0:
			options.erase("peace")
		trip_event = str(options.pick_random())
		event_pending = true
		if trip_event == "breakdown":
			time_left *= 1.2
	trip_duration = time_left
	drone_spawn_timer = 0.0
	displayed_seconds = -1
	_update_timer()


func _cycle_phase(station: int, remaining: float, duration: float) -> float:
	# La gare suffit à retrouver la phase des anciennes sauvegardes.
	var progress := 1.0 - clampf(remaining / duration, 0.0, 1.0) if duration > 0 else 0.0
	return fposmod(float((station - 1) % 5) + progress, 5.0)

func _spawn_interval() -> float:
	return maxf(4.0, 12.0 / ((1.0 + (station_number - 1) * 0.10) * route_factor)) / WAVE_FACTOR

func _flash(node: CanvasItem) -> void:
	node.modulate = Color(1.0, 0.35, 0.35)
	create_tween().tween_property(node, "modulate", Color.WHITE, 0.22)

func _setup_expansion_ui() -> void:
	_setup_station_visuals()
	_setup_panel_shell()
	shop_button = Button.new()
	shop_button.position = Vector2(32, 500)
	shop_button.size = Vector2(220, 30)
	add_child(shop_button)
	shop_button.pressed.connect(_open_shop)
	loco_repair_button = Button.new()
	loco_repair_button.position = Vector2(265, 500)
	loco_repair_button.size = Vector2(220, 30)
	add_child(loco_repair_button)
	loco_repair_button.pressed.connect(_repair_loco)
	shop_dialog = ConfirmationDialog.new()
	shop_dialog.title = "Atelier ferroviaire"
	add_child(shop_dialog)
	UI.window(shop_dialog)
	shop_dialog.get_ok_button().hide()
	shop_dialog.get_cancel_button().text = "Fermer"
	var catalog := VBoxContainer.new()
	catalog.add_theme_constant_override("separation", 14)
	shop_dialog.add_child(catalog)
	shop_status = UI.heading(catalog, "", UI.icon(8))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	catalog.add_child(grid)
	var titles := ["Production", "Stockage", "Défense", "Réparation", "Énergie", "Raffinage"]
	var roles := ["Produit en trajet", "Augmente la capacité", "Deux tourelles", "Répare en trajet", "Accélère les tirs voisins", "Augmente le prix de vente"]
	for i in Wagon.KNOWN_TYPES.size():
		var kind: String = Wagon.KNOWN_TYPES[i]
		var item := Button.new()
		item.custom_minimum_size = Vector2(358, 90)
		item.text = titles[i] + "\n" + roles[i]
		item.tooltip_text = Wagon.role_description(kind)
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.add_theme_font_size_override("font_size", 15)
		UI.button(item, UI.wagon(kind), 112)
		grid.add_child(item)
		item.pressed.connect(func():
			shop_dialog.hide()
			_buy_wagon(kind))
	var weapon_button := Button.new()
	weapon_button.text = "Armurerie de la locomotive"
	wagon_panel.add_child(weapon_button)
	weapon_button.pressed.connect(func(): _open_weapon_shop(null, 1))
	for category in ["damage", "rate", "range"]:
		var button := Button.new()
		button.custom_minimum_size.y = 30
		wagon_panel.add_child(button)
		wagon_panel.move_child(button, wagon_close_button.get_index())
		button.pressed.connect(_buy_turret_upgrade.bind(category))
		turret_buttons.append(button)
	_setup_second_turret_ui()
	_setup_trade()
	_setup_loco_dialog()
	wagon_panel.add_theme_constant_override("separation", 3)
	for child in wagon_panel.get_children():
		if child is Button:
			child.custom_minimum_size.y = 30
	_refresh_shop()

func _wagon_price() -> int:
	return ceili(2500.0 * pow(1.4, wagons.size() - 2))

func _wagon_unlock() -> int:
	return 3 + (wagons.size() - 2) * 3

func _refresh_shop() -> void:
	if shop_button == null:
		return
	if station_reached:
		station_root.show()
	for child in station_root.get_children():
		if child is Button:
			child.disabled = not station_reached
	if station_reached:
		_refresh_station_identity()
	shop_button.visible = false
	shop_button.text = "Nouveau wagon — %d $" % _wagon_price()
	if station_number < _wagon_unlock():
		shop_button.text = "Wagon : station %d requise" % _wagon_unlock()
	shop_button.disabled = station_number < _wagon_unlock() or money < _wagon_price() or wagons.size() >= 10
	loco_repair_button.visible = false
	loco_repair_button.text = "Réparer locomotive (%d/%d PV)" % [locomotive_hp, locomotive_max_hp]
	loco_repair_button.disabled = locomotive_hp >= locomotive_max_hp or money < 2

func _open_shop() -> void:
	if not station_reached or not _service_available("shop"):
		return
	var reason := ""
	if wagons.size() >= 10:
		reason = "Convoi complet"
	elif station_number < _wagon_unlock():
		reason = "Achat à partir de la station %d" % _wagon_unlock()
	elif money < _wagon_price():
		reason = "Il manque %d $" % (_wagon_price() - money)
	shop_status.text = "WAGONS   %d / 10      •      %d $ par wagon\n%s" % [wagons.size(), _wagon_price(), reason if reason != "" else "Choisissez un wagon pour l’acheter"]
	for item in shop_dialog.find_children("*", "Button", true, false):
		if item.get_parent() is GridContainer:
			item.disabled = not reason.is_empty()
	shop_dialog.popup_centered()

func _buy_wagon(kind: String) -> void:
	if not station_reached or money < _wagon_price() or station_number < _wagon_unlock() or wagons.size() >= 10:
		return
	money -= _wagon_price()
	var wagon := Wagon.new()
	wagon.id = "wagon_%d" % (wagons.size() + 1)
	wagon.type = kind
	wagon.upgrade_cost = Wagon.BASE_STORAGE_UPGRADE_COST if kind == Wagon.TYPE_STORAGE else Wagon.BASE_PRODUCTION_UPGRADE_COST
	if kind == "defense":
		wagon.max_hp = 200
		wagon.hp = 200
		wagon.armor_level = 3
	wagons.append(wagon)
	for view in wagon_views.values():
		view.queue_free()
	wagon_views.clear()
	_build_wagon_views()
	_update_money()
	_update_counter()
	_save_game()

func _repair_loco() -> void:
	if not station_reached or not _service_available("garage"):
		return
	var amount := mini(locomotive_max_hp - locomotive_hp, int(money / 2))
	money -= amount * 2
	locomotive_hp += amount
	_refresh_locomotive_bar()
	_update_money()
	_save_game()

func _refresh_turret_upgrades() -> void:
	_refresh_second_turret()
	var categories := ["damage", "rate", "range"]
	var labels := ["T1 — Dégâts", "T1 — Cadence", "T1 — Portée"]
	for i in range(turret_buttons.size()):
		var button := turret_buttons[i]
		button.visible = selected_wagon != null and selected_wagon.turret_stats != null
		if button.visible:
			var cost := selected_wagon.turret_stats.cost_of(categories[i])
			button.text = "%s — %d $" % [labels[i], cost]
			button.disabled = money < cost

func _buy_turret_upgrade(category: String) -> void:
	if not station_reached or selected_wagon == null or selected_wagon.turret_stats == null:
		return
	var stats := selected_wagon.turret_stats
	var cost := stats.cost_of(category)
	if cost <= 0 or money < cost:
		return
	money -= cost
	stats.buy(category)
	sound_manager.play_effect(UPGRADE_SOUND)
	var view: WagonView = wagon_views.get(selected_wagon.id)
	for child in view.get_children():
		if child is Turret and int(child.get_meta("slot", 1)) == 1:
			child.apply_stats(stats)
	_update_money()
	_refresh_wagon_panel()
	_save_game()


func _setup_panel_shell() -> void:
	panel_shell = PanelContainer.new()
	panel_shell.position = Vector2(885, 145)
	panel_shell.size = Vector2(380, 485)
	var style := StyleBoxFlat.new()
	style.bg_color = UI.STEEL
	style.border_color = UI.GOLD
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_content_margin_all(12)
	panel_shell.add_theme_stylebox_override("panel", style)
	add_child(panel_shell)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_shell.add_child(scroll)
	wagon_panel.reparent(scroll, false)
	wagon_panel.get_node("PanelTitle").hide()
	wagon_preview = TextureRect.new()
	wagon_preview.custom_minimum_size.y = 74
	wagon_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wagon_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wagon_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wagon_panel.add_child(wagon_preview)
	wagon_panel.move_child(wagon_preview, 0)
	wagon_type_label.add_theme_color_override("font_color", UI.GOLD)
	wagon_stats_label.add_theme_color_override("font_color", UI.PAPER)
	wagon_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_shell.set_deferred("size", Vector2(380, 485))
	wagon_panel.show()
	panel_shell.hide()

func _setup_station_visuals() -> void:
	station_root = Node2D.new()
	station_root.name = "StationBuildings"
	station_root.position.y = -62
	station_root.modulate = Color(0.78, 0.81, 0.83)
	add_child(station_root)
	move_child(station_root, rails.get_index())
	station_facade = Sprite2D.new()
	station_facade.texture = preload("res://assets/environment/stations.png")
	station_facade.region_enabled = true
	station_facade.centered = false
	station_facade.position = Vector2(130, 195)
	station_root.add_child(station_facade)
	_station_rect(Rect2(428, 216, 424, 32), Color("10252bf5"))
	_station_rect(Rect2(428, 247, 424, 2), Color("e6ad58"))
	var sign_label := Label.new()
	station_sign = sign_label
	sign_label.position = Vector2(275, 216)
	sign_label.size = Vector2(730, 30)
	sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_label.text = "LAST STATION — GARE FERROVIAIRE"
	sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	station_root.add_child(sign_label)
	_make_building(Vector2(337, 298), "ATELIER", Color("526c80"), _open_shop)
	_make_building(Vector2(542, 298), "GARAGE", Color("77634d"), _open_loco_dialog)
	_make_building(Vector2(747, 298), "COMPTOIR", Color("476b5d"), _open_trade)

func _station_rect(rect: Rect2, tint: Color) -> void:
	var shape := Polygon2D.new()
	shape.polygon = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	shape.color = tint
	station_root.add_child(shape)

func _make_building(pos: Vector2, title: String, tint: Color, action: Callable) -> void:
	var building := Button.new()
	building.position = pos
	building.size = Vector2(196, 32)
	building.text = title
	const SIGNS := [preload("res://assets/ui/workshop.svg"), preload("res://assets/ui/garage.svg"), preload("res://assets/ui/trade.svg")]
	building.icon = SIGNS[station_buttons.size()]
	building.add_theme_font_size_override("font_size", 14)
	building.add_theme_constant_override("h_separation", 9)
	building.add_theme_color_override("icon_normal_color", Color("ffbc50"))
	building.add_theme_color_override("icon_hover_color", Color("ffbc50"))
	building.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style := StyleBoxFlat.new()
	style.bg_color = tint.darkened(0.52)
	style.set_corner_radius_all(2)
	style.set_border_width_all(1)
	style.border_color = Color("dfa451")
	building.add_theme_stylebox_override("normal", style)
	var hover_style := style.duplicate() as StyleBoxFlat
	hover_style.bg_color = tint.darkened(0.23)
	building.add_theme_stylebox_override("hover", hover_style)
	station_root.add_child(building)
	station_buttons.append(building)
	building.pressed.connect(action)

func _setup_loco_dialog() -> void:
	loco_dialog = AcceptDialog.new()
	loco_dialog.title = "Locomotive — entretien et armement"
	add_child(loco_dialog)
	UI.window(loco_dialog)
	loco_dialog.get_ok_button().text = "Fermer"
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(400, 150)
	loco_dialog.add_child(box)
	box.add_theme_constant_override("separation", 8)
	garage_status = UI.heading(box, "", UI.wagon("locomotive"), 92)
	loco_panel_repair = Button.new()
	loco_panel_repair.custom_minimum_size.y = 30
	box.add_child(loco_panel_repair)
	loco_panel_repair.pressed.connect(_repair_loco)
	loco_resistance_button = Button.new()
	loco_resistance_button.custom_minimum_size.y = 30
	box.add_child(loco_resistance_button)
	loco_resistance_button.pressed.connect(_buy_loco_resistance)
	for category in ["damage", "rate", "range"]:
		var button := Button.new()
		button.custom_minimum_size.y = 30
		box.add_child(button)
		button.pressed.connect(_buy_loco_upgrade.bind(category))
		loco_upgrade_buttons.append(button)
	UI.button(loco_panel_repair, UI.icon(4))
	UI.button(loco_resistance_button, UI.icon(6))
	for upgrade in loco_upgrade_buttons:
		UI.button(upgrade, UI.icon(7), 24)
	var armory := Button.new()
	armory.text = "Ouvrir l’armurerie"
	UI.button(armory, UI.icon(8), 26, true)
	box.add_child(armory)
	armory.pressed.connect(func():
		loco_dialog.hide()
		_open_weapon_shop(null, 1))

func _open_loco_dialog() -> void:
	if not station_reached or not _service_available("garage"):
		return
	_refresh_loco_upgrades()
	loco_dialog.popup_centered(Vector2i(460, 350))

func _refresh_loco_upgrades() -> void:
	if garage_status != null:
		garage_status.text = "LOCOMOTIVE     •     %d $\n%s" % [money, TurretStats.NAMES[loco_stats.kind]]
	if loco_resistance_button != null:
		loco_resistance_button.text = "Renforcer (+%d PV) — %d $" % [Wagon.RESISTANCE_HP_PER_LEVEL, locomotive_resistance_cost]
		loco_resistance_button.disabled = not station_reached or not _service_available("garage") or money < locomotive_resistance_cost
	if loco_panel_repair != null:
		var missing := locomotive_max_hp - locomotive_hp
		var amount := mini(missing, int(money / 2))
		loco_panel_repair.text = "PV %d/%d — Réparer %d PV : %d $" % [locomotive_hp, locomotive_max_hp, amount, amount * 2]
		if missing == 0:
			loco_panel_repair.text = "Locomotive intacte — %d PV" % locomotive_max_hp
		loco_panel_repair.disabled = amount <= 0 or not _service_available("garage")
	var categories := ["damage", "rate", "range"]
	var labels := ["Dégâts : %d" % loco_stats.damage(), "Cadence : %.2f/s" % loco_stats.shots_per_sec(), "Portée : %.0f px" % loco_stats.target_range()]
	for i in range(loco_upgrade_buttons.size()):
		var cost := loco_stats.cost_of(categories[i])
		loco_upgrade_buttons[i].text = "%s — améliorer : %d $" % [labels[i], cost]
		loco_upgrade_buttons[i].disabled = money < cost

func _buy_loco_resistance() -> void:
	if not station_reached or not _service_available("garage") or money < locomotive_resistance_cost:
		return
	money -= locomotive_resistance_cost
	locomotive_max_hp += Wagon.RESISTANCE_HP_PER_LEVEL
	locomotive_hp += Wagon.RESISTANCE_HP_PER_LEVEL
	locomotive_resistance_cost = ceili(locomotive_resistance_cost * Wagon.UPGRADE_COST_MULTIPLIER)
	sound_manager.play_effect(UPGRADE_SOUND)
	_refresh_locomotive_bar()
	_update_money()
	_save_game()

func _buy_loco_upgrade(category: String) -> void:
	var cost := loco_stats.cost_of(category)
	if not station_reached or cost <= 0 or money < cost:
		return
	money -= cost
	loco_stats.buy(category)
	sound_manager.play_effect(UPGRADE_SOUND)
	turret.apply_stats(loco_stats)
	_update_money()
	_save_game()


func _set_train_motion(value: bool) -> void:
	sound_manager.set_moving(value)
	if not value:
		weather = ""
		sound_manager.set_weather("")
		MusicManager.set_region("")
	if value:
		sound_manager.play_effect("departure_crossing_bell.wav")
		sound_manager.play_effect("departure_locomotive.wav")
	loco_art.moving = value
	loco_art.queue_redraw()
	for view in wagon_views.values():
		if is_instance_valid(view) and view.art != null:
			view.art.moving = value
			view.art.queue_redraw()


func _route_danger(name: String) -> float:
	return 1.0 + float(station_number % 4) * 0.1

func _route_duration(name: String) -> float:
	return STATION_TIME + minf(60.0, (station_number - 1) * 3.0) + (15.0 if name == "Plaine du Sud" else 0.0)

func _service_available(service: String) -> bool:
	if station_number <= 2:
		return true
	if service == "shop":
		return route_name != "Plaine du Sud" or station_number % 3 == 0
	if service == "garage":
		return route_name != "Col du Nord" or station_number % 3 == 0
	return true

func _refresh_station_identity(name: String = "", number: int = -1) -> void:
	if name.is_empty():
		name = route_name
	if number < 0:
		number = station_number
	var frame := Rect2(0, 0, 1536, 369)
	if name == "Col du Nord":
		frame = Rect2(0, 372, 1536, 347)
	elif name in ["Plaine du Sud", "Forêt tropicale"]:
		frame = Rect2(0, 722, 1536, 302)
	station_facade.region_rect = frame
	station_facade.scale = Vector2(1020, 251) / frame.size
	station_facade.modulate = Color({"Forêt tropicale":"baffce", "Côte maritime":"b6e4ff", "Terres volcaniques":"ffad8b", "Zone industrielle":"bec6cc"}.get(name, "ffffff"))
	station_sign.text = "GARE %d — %s" % [number, _route_display(name).to_upper()]
	for i in range(station_buttons.size()):
		var available := true
		if i == 0:
			available = name != "Plaine du Sud" or number <= 2 or number % 3 == 0
		elif i == 1:
			available = name != "Col du Nord" or number <= 2 or number % 3 == 0
		station_buttons[i].disabled = not station_reached or not available
		station_buttons[i].modulate = Color.WHITE if available else Color(0.55, 0.55, 0.55)

func _setup_travel_ui() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(24, 55)
	panel.size = Vector2(390, 120)
	add_child(panel)
	route_choice = OptionButton.new()
	panel.add_child(route_choice)
	route_choice.hide()
	region_label = Label.new()
	panel.add_child(region_label)
	junction_dialog = AcceptDialog.new()
	junction_dialog.title = "Aiguillage — choisir votre destination"
	junction_dialog.get_ok_button().text = "Rester en station"
	add_child(junction_dialog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 510)
	junction_dialog.add_child(scroll)
	var choices := VBoxContainer.new()
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.custom_minimum_size = Vector2(620, 0)
	choices.add_theme_constant_override("separation", 8)
	scroll.add_child(choices)
	for name in ROUTES:
		var button := Button.new()
		button.custom_minimum_size = Vector2(610, 124)
		button.text = ""
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("1d393d") if state == "normal" else Color("32585c")
			style.set_border_width_all(2)
			style.border_color = Color("53646e") if state == "normal" else Color("e5c38c")
			style.set_corner_radius_all(5)
			button.add_theme_stylebox_override(state, style)
		choices.add_child(button)
		var index := ROUTES.find(name)
		var banner := TextureRect.new()
		var maps := preload("res://biome_art.gd").MAPS
		banner.texture = UI.crop(maps[index >> 2], Rect2(3 + 887 * (index % 2), 80 + 443 * ((index >> 1) % 2), 881, 210))
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.z_index = 1
		button.add_child(banner)
		banner.position = Vector2(4, 4)
		banner.size = Vector2(632, 80)
		button.resized.connect(func(): banner.size = Vector2(maxf(1.0, button.size.x - 8.0), 80.0))
		var title_label := Label.new()
		title_label.text = _route_display(name) + "  —  " + {"Vallée centrale": "Canyons et cactus", "Col du Nord": "Neige et sapins", "Plaine du Sud": "Cerisiers et montagnes", "Forêt tropicale": "Jungle et cascades", "Côte maritime": "Océan et falaises", "Terres volcaniques": "Lave et cendres", "Zone industrielle": "Usines et pylônes"}.get(name, "")
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_label.add_theme_font_size_override("font_size", 16)
		button.add_child(title_label)
		title_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		title_label.z_index = 1
		title_label.offset_top = -38
		title_label.offset_bottom = -3
		button.tooltip_text = "Durée : %d s | Menace ×%.2f" % [_route_duration(name), _route_danger(name)]
		button.pressed.connect(_select_destination.bind(name))
		button.set_meta("route_index", ROUTES.find(name))
	travel_info = Label.new()
	panel.add_child(travel_info)
	speed_choice = OptionButton.new()
	speed_choice.position = Vector2(1120, 75)
	for speed in [1, 2, 4]:
		speed_choice.add_item("×%d" % speed, speed)
	add_child(speed_choice)
	speed_choice.item_selected.connect(func(index: int): Engine.time_scale = float(speed_choice.get_item_id(index)))
	summary_dialog = AcceptDialog.new()
	summary_dialog.title = "Bilan du trajet"
	add_child(summary_dialog)
	move_left_button = Button.new()
	move_left_button.text = "Déplacer vers la locomotive"
	wagon_panel.add_child(move_left_button)
	move_left_button.pressed.connect(_move_wagon.bind(-1))
	move_right_button = Button.new()
	move_right_button.text = "Déplacer vers la queue"
	wagon_panel.add_child(move_right_button)
	move_right_button.pressed.connect(_move_wagon.bind(1))

func _refresh_travel_ui() -> void:
	region_label.text = "Pays : " + _route_display(route_name) if station_reached else "Destination : " + _route_display(destination)
	travel_info.visible = station_reached
	speed_choice.visible = not station_reached
	if is_instance_valid(hud_top):
		var top_height := 132.0 if station_reached else 84.0
		hud_top.size.y = top_height
		hud_top_line.position.y = top_height - 2.0
	if station_reached:
		_update_travel_info()

func _update_travel_info() -> void:
	var name := _automatic_route()
	var duration := _route_duration(name)
	travel_info.text = ["Facile", "Normal", "Difficile"][difficulty] + "     •     Trajet   %d s     •     Menace   ×%.2f     •     Production   %d     •     Places libres   %d\n%s" % [duration, _route_danger(name), int(duration * total_production()), maxi(0, total_storage() - resources), "Aiguillage : choix au départ" if station_number % 3 == 0 else "Destination : " + _route_display(name)]

	if (station_number + 1) % 5 == 0:
		travel_info.text += " | BOSS : " + boss_names[int((station_number + 1) / 5 - 1) % 5]

func _on_drone_defeated() -> void:
	trip_kills += 1
	total_kills += 1
	Achievements.record({}, {"kills": 1})

func _move_wagon(direction: int) -> void:
	if not station_reached or selected_wagon == null:
		return
	var index := wagons.find(selected_wagon)
	var next_index := index + direction
	if next_index < 0 or next_index >= wagons.size():
		return
	var moved := wagons[index]
	wagons.remove_at(index)
	wagons.insert(next_index, moved)
	for view in wagon_views.values():
		view.queue_free()
	wagon_views.clear()
	_build_wagon_views()
	_refresh_wagon_panel()
	_save_game()

func _route_display(name: String) -> String:
	return UI.COUNTRIES.get(name, name)

func _repair_in_transit() -> void:
	var amount := 0
	for wagon in wagons:
		if wagon.type == "reparation" and not wagon.is_destroyed():
			amount += wagon.level
	if amount <= 0:
		return
	for wagon in wagons:
		if wagon.hp > 0 and wagon.hp < wagon.max_hp:
			wagon.hp = mini(wagon.max_hp, wagon.hp + amount)
			if wagon_views.has(wagon.id):
				wagon_views[wagon.id].refresh()
			break

func turret_range_factor() -> float:
	return 0.6 if weather == "sandstorm" else (0.85 if weather == "rain" else 1.0)

func turret_rate_factor(t: Turret) -> float:
	if trip_event == "static" and not station_reached:
		return 1.0
	var index := -1
	for i in range(wagons.size()):
		if wagon_views.get(wagons[i].id) == t.get_parent():
			index = i
	var bonus := 0.0
	for i in range(wagons.size()):
		if absi(i - index) == 1 and wagons[i].type == "energie" and not wagons[i].is_destroyed():
			bonus += 0.1 * wagons[i].level
	return 1.0 + bonus


func _setup_tooltips() -> void:
	var hints := {
		counter: "Ressources stockées / capacité totale. Production uniquement en trajet.",
		money_counter: "Argent disponible pour les achats et réparations en station.",
		timer_label: "Station actuelle ou temps restant avant l'arrivée.",
		restart_button: "Quitter la zone sûre et commencer le prochain trajet.",
		sell_button: "Vendre les ressources stockées au comptoir.",
		shop_button: "Acheter un nouveau wagon lorsque le convoi peut être agrandi.",
		loco_repair_button: "Réparer la locomotive : 2 $ par PV.",
		wagon_resistance_button: "Augmente les PV maximum de 25.",
		wagon_armor_button: "Réduit les dégâts reçus de 10 points de pourcentage par niveau, jusqu'à 50 %.",
		wagon_turret_button: "Installer une mitrailleuse automatique sur ce wagon.",
		wagon_repair_button: "Réparer le wagon : 2 $ par PV, même partiellement.",
		loco_panel_repair: "Réparer la locomotive : 2 $ par PV.",
		loco_resistance_button: "Augmente les PV maximum de la locomotive de 25.",
		speed_choice: "Accélère la simulation du trajet, y compris les combats.",
		move_left_button: "Rapprocher le wagon de la locomotive.",
		move_right_button: "Rapprocher le wagon de la queue du train.",
		travel_info: "Estimation du prochain trajet, avant les éventuelles intempéries.",
		region_label: "Pays actuel ou destination du train."
	}
	for control in hints:
		control.tooltip_text = hints[control]
		if control is Label:
			control.mouse_filter = Control.MOUSE_FILTER_PASS
	var upgrades := ["Augmente les dégâts par tir.", "Augmente le nombre de tirs par seconde.", "Augmente la distance maximale de ciblage."]
	for i in range(3):
		turret_buttons[i].tooltip_text = upgrades[i]
		loco_upgrade_buttons[i].tooltip_text = upgrades[i]
	for i in range(station_buttons.size()):
		station_buttons[i].tooltip_text = ["Atelier : acheter des wagons.", "Garage : réparer et améliorer la locomotive.", "Comptoir : vendre les ressources."][i]
	for button in [restart_button, sell_button, shop_button, loco_repair_button, speed_choice]:
		button.add_theme_font_size_override("font_size", 13)
	for child in wagon_panel.get_children():
		if child is Button:
			child.add_theme_font_size_override("font_size", 13)
			child.custom_minimum_size.y = 25


func _hud_backdrop(rect: Rect2, tint: Color) -> ColorRect:
	var background := ColorRect.new()
	background.position = rect.position
	background.size = rect.size
	background.color = tint
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background, counter.get_index())
	return background

func _hud_icon(parent: Control, index: int, x: int, y: int, side: int) -> void:
	var image := TextureRect.new()
	image.texture = UI.icon(index)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.position = Vector2(x, y)
	image.size = Vector2(side, side)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)

func _setup_clean_hud() -> void:
	hud_top = _hud_backdrop(Rect2(0, 0, 1280, 132), UI.STEEL)
	hud_top_line = _hud_backdrop(Rect2(0, 130, 1280, 2), UI.GOLD)
	var footer := _hud_backdrop(Rect2(0, 650, 1280, 70), UI.STEEL)
	_hud_backdrop(Rect2(0, 650, 1280, 2), Color("c28d50"))
	_hud_icon(hud_top, 0, 26, 15, 50)
	_hud_icon(hud_top, 1, 421, 12, 56)
	_hud_icon(hud_top, 2, 1196, 12, 56)
	_hud_icon(footer, 6, 472, 15, 42)
	for x in [370, 908]:
		_hud_backdrop(Rect2(x, 15, 1, 52), Color("537073"))
	for label in [counter, timer_label, money_counter]:
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", UI.PAPER)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	counter.position = Vector2(92, 12)
	counter.size = Vector2(270, 34)
	timer_label.position = Vector2(458, 8)
	timer_label.size = Vector2(364, 33)
	money_counter.position = Vector2(922, 14)
	money_counter.size = Vector2(256, 50)
	money_counter.add_theme_color_override("font_color", UI.GOLD)
	capacity = ProgressBar.new()
	capacity.position = Vector2(92, 52)
	
	capacity.show_percentage = false
	capacity.add_theme_stylebox_override("background", UI.plate(Color("071519"), Color("48626a"), 0))
	capacity.add_theme_stylebox_override("fill", UI.plate(UI.GOLD, UI.GOLD, 0))
	hud_top.add_child(capacity)
	capacity.size = Vector2(240, 8)
	var panel := region_label.get_parent() as VBoxContainer
	panel.position = Vector2(0, 41)
	panel.size = Vector2(1280, 80)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_constant_override("separation", 10)
	region_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	region_label.add_theme_color_override("font_color", UI.GOLD)
	travel_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	travel_info.add_theme_font_size_override("font_size", 15)
	travel_info.add_theme_color_override("font_color", Color("dbe4df"))
	travel_info.add_theme_stylebox_override("normal", UI.plate(Color("1d383d"), Color("315054"), 3))
	convoy_status = Label.new()
	convoy_status.position = Vector2(526, 0)
	convoy_status.size = Vector2(415, 70)
	convoy_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	convoy_status.add_theme_color_override("font_color", UI.PAPER)
	footer.add_child(convoy_status)
	_refresh_convoy_status()
	for control in [restart_button, speed_choice]:
		control.position = Vector2(954, 662)
		control.size = Vector2(300, 46)
		control.add_theme_font_size_override("font_size", 17)
		move_child(control, -1)
	UI.button(restart_button, UI.icon(5), 36, true)
	UI.button(speed_choice, UI.icon(7), 32)
	move_child(panel, -1)
	move_child(panel_shell, -1)
	for b in wagon_panel.get_children():
		if b is Button:
			b.custom_minimum_size.y = 34
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.button(b)
	UI.button(wagon_upgrade_button, UI.icon(7), 24, true)
	UI.button(wagon_repair_button, UI.icon(4), 24)
	UI.button(wagon_armor_button, UI.icon(6), 24)
	UI.button(wagon_resistance_button, UI.icon(8), 24)
	for d in [junction_dialog, summary_dialog]:
		UI.window(d)

func _refresh_convoy_status() -> void:
	if convoy_status != null:
		convoy_status.text = "Locomotive   %d / %d PV      •      %d / 10 wagons" % [locomotive_hp, locomotive_max_hp, wagons.size()]

func _setup_trade() -> void:
	trade_dialog = ConfirmationDialog.new()
	trade_dialog.title = "Comptoir commercial"
	trade_dialog.get_ok_button().text = "Vendre toutes les ressources"
	trade_dialog.get_cancel_button().text = "Fermer"
	trade_dialog.confirmed.connect(_on_sell_pressed)
	add_child(trade_dialog)
	UI.window(trade_dialog)
	UI.button(trade_dialog.get_ok_button(), UI.icon(2), 26, true)
	var ledger := VBoxContainer.new()
	ledger.custom_minimum_size.x = 462
	ledger.add_theme_constant_override("separation", 12)
	trade_dialog.add_child(ledger)
	UI.heading(ledger, "COMPTOIR   /   Vente de marchandises", UI.icon(0))
	trade_status = Label.new()
	trade_status.add_theme_color_override("font_color", UI.PAPER)
	trade_status.add_theme_constant_override("line_spacing", 6)
	ledger.add_child(trade_status)

func _open_trade() -> void:
	if not station_reached or not _service_available("trade"):
		return
	var bonus := 0
	for w in wagons:
		if w.type == "raffinage" and not w.is_destroyed():
			bonus += _refining_bonus(w.level)
	var production := total_production()
	var fill_time := "Impossible (production nulle)"
	if production > 0:
		fill_time = "%d s" % ceili(float(maxi(0, total_storage() - resources)) / production)
	trade_status.text = "Production totale : %d res/s\nStock : %d / %d\nPrix de base : %d $\nBonus raffinage : +%d $\nValeur unitaire : %d $\nTemps pour remplir : %s\n\nValeur totale : %d $" % [production, resources, total_storage(), RESOURCE_PRICE, bonus, RESOURCE_PRICE + bonus, fill_time, resources * (RESOURCE_PRICE + bonus)]
	trade_dialog.get_ok_button().disabled = resources <= 0
	trade_dialog.popup_centered(Vector2i(510, 400))

func _setup_second_turret_ui() -> void:
	second_install = Button.new()
	wagon_panel.add_child(second_install)
	wagon_panel.move_child(second_install, wagon_close_button.get_index())
	second_install.pressed.connect(_install_second_turret)
	for category in ["damage", "rate", "range"]:
		var button := Button.new()
		wagon_panel.add_child(button)
		wagon_panel.move_child(button, wagon_close_button.get_index())
		button.pressed.connect(_buy_second_upgrade.bind(category))
		second_turret_buttons.append(button)

func _refresh_second_turret() -> void:
	if second_install == null:
		return
	var available := selected_wagon != null and selected_wagon.type == "defense"
	second_install.visible = available
	var stats: TurretStats = selected_wagon.second_turret_stats if available else null
	second_install.text = "T2 : " + TurretStats.NAMES[stats.kind] + " — changer" if stats != null else "Choisir tourelle 2"
	second_install.disabled = false
	var categories := ["damage", "rate", "range"]
	var labels := ["Dégâts", "Cadence", "Portée"]
	for i in range(second_turret_buttons.size()):
		var button := second_turret_buttons[i]
		button.visible = available and stats != null
		if button.visible:
			var cost := stats.cost_of(categories[i])
			button.text = "T2 — %s : %d $" % [labels[i], cost]
			button.disabled = money < cost

func _install_second_turret() -> void:
	if station_reached and selected_wagon != null and selected_wagon.type == "defense":
		_open_weapon_shop(selected_wagon, 2)

func _buy_second_upgrade(category: String) -> void:
	if not station_reached or selected_wagon == null or selected_wagon.second_turret_stats == null:
		return
	var stats := selected_wagon.second_turret_stats
	var cost := stats.cost_of(category)
	if cost <= 0 or money < cost:
		return
	money -= cost
	stats.buy(category)
	sound_manager.play_effect(UPGRADE_SOUND)
	var view: WagonView = wagon_views.get(selected_wagon.id)
	for child in view.get_children():
		if child is Turret and int(child.get_meta("slot", 1)) == 2:
			child.apply_stats(stats)
	_update_money()
	_refresh_wagon_panel()
	_save_game()

func _refining_bonus(level: int) -> int:
	return mini(level, 4) + int(ceil(maxi(0, level - 4) * 0.5))

func _setup_boss_ui() -> void:
	boss_label = Label.new()
	boss_label.position = Vector2(390, 140)
	boss_label.size = Vector2(500, 24)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.add_theme_color_override("font_color", Color("ffcfb0"))
	boss_label.add_theme_color_override("font_outline_color", Color("20282e"))
	boss_label.add_theme_constant_override("outline_size", 6)
	add_child(boss_label)
	boss_panel = ProgressBar.new()
	boss_panel.position = Vector2(390, 165)
	boss_panel.size = Vector2(500, 20)
	boss_panel.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("b34f45")
	boss_panel.add_theme_stylebox_override("fill", fill)
	add_child(boss_panel)
	boss_label.hide()
	boss_panel.hide()

func _spawn_boss() -> void:
	boss_spawned = true
	boss_kind = int((station_number + 1) / 5 - 1) % 5
	boss_clock = 0.0
	boss = DRONE_SCENE.instantiate() as Drone
	boss.position = Vector2(SCREEN_W - 80, 240)
	enemies.add_child(boss)
	var hp := int((450 + station_number * 65) * HP_FACTOR)
	var damage := maxi(2, int((8 + station_number * 0.7) * DAMAGE_FACTOR))
	boss.configure_difficulty(hp, damage)
	boss.configure_boss(boss_kind)
	boss.hit_dealt.connect(_boss_hit)
	boss.defeated.connect(_boss_defeated)
	boss.fly_to(_random_train_target())
	boss_panel.max_value = boss.max_hp
	boss_panel.value = boss.hp
	boss_panel.show()
	boss_label.show()
	sound_manager.play_effect("boss_warning.wav")
	MusicManager.set_region("boss")

func _update_boss(delta: float) -> void:
	boss_panel.value = boss.hp
	boss_label.text = "%s — %d / %d PV" % [boss_names[boss_kind], boss.hp, boss.max_hp]
	boss_clock += delta
	if boss_kind == 1 and boss_clock >= 9.0:
		boss_clock = 0.0
		_spawn_drone(0)
		_spawn_drone(1)
	if boss_kind == 4 and boss.hp * 2 < boss.max_hp:
		boss.attack_interval = 1.4
		boss_label.text += " — Phase 2"

func _boss_hit(target: Node2D) -> void:
	if not is_instance_valid(boss):
		return
	_on_drone_hit(target, boss)
	if boss_kind == 2 and is_instance_valid(target):
		for child in target.get_children():
			if child is Turret:
				child.jam_remaining = 3.0
	if boss_kind == 3 and target is WagonView:
		var index := wagons.find(target.wagon)
		for adjacent in [index - 1, index + 1]:
			if adjacent >= 0 and adjacent < wagons.size():
				var w: Wagon = wagons[adjacent]
				if not w.is_destroyed():
					var splash := maxi(1, int(boss.attack_damage * 0.5 * (1.0 - (0.0 if weather == "thunderstorm" else w.armor_reduction()))))
					trip_damage += mini(w.hp, splash)
					w.hp = maxi(0, w.hp - splash)
					wagon_views[w.id].refresh()
					combat_fx.call("impact", wagon_views[w.id].to_global(Vector2(55, 26)), boss.enemy_type, true)
					if w.is_destroyed():
						combat_fx.call("explosion", wagon_views[w.id].to_global(Vector2(55, 26)), 1.5)
		_set_wagon_turrets_shooting(true)
		resources = mini(resources, total_storage())
		_update_counter()

func _boss_defeated() -> void:
	boss = null
	boss_panel.hide()
	boss_label.hide()
	money += 500 + station_number * 100
	_update_money()
	_on_drone_defeated()
	Achievements.record({"boss_" + str(boss_kind): 1}, {"bosses": 1})
	sound_manager.play_effect("boss_explosion.wav")
	MusicManager.set_region(destination)

func _open_weapon_shop(wagon: Wagon, slot: int) -> void:
	if not station_reached:
		return
	var dialog := AcceptDialog.new()
	dialog.title = "Armurerie — choisir une tourelle"
	UI.window(dialog)
	dialog.get_ok_button().text = "Fermer"
	add_child(dialog)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 580
	list.add_theme_constant_override("separation", 6)
	UI.heading(list, "%s    •    %d $" % ["LOCOMOTIVE" if wagon == null else wagon.type_label().to_upper(), money], UI.wagon("locomotive" if wagon == null else wagon.type), 96)
	dialog.add_child(list)
	var info := Label.new()
	info.text = "Les améliorations de cet emplacement sont conservées."
	list.add_child(info)
	var descriptions := ["Polyvalente", "Bonus contre les boss", "Dégâts de zone", "Rapide, efficace contre les blindés", "Jusqu'à 3 cibles proches", "Bonus contre les drones rapides"]
	var current: TurretStats = loco_stats if wagon == null else (wagon.turret_stats if slot == 1 else wagon.second_turret_stats)
	for k in range(6):
		var b := Button.new()
		b.text = "%s — %d $ | Station %d\n%s" % [TurretStats.NAMES[k], TurretStats.PRICES[k], TurretStats.UNLOCKS[k], descriptions[k]]
		b.custom_minimum_size.y = 62
		UI.button(b, UI.weapon(k), 106)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if current != null and current.kind == k:
			b.text = TurretStats.NAMES[k] + "    •    Équipée\n" + descriptions[k]
		elif station_number >= TurretStats.UNLOCKS[k]:
			b.text = "%s    •    %d $\n%s" % [TurretStats.NAMES[k], TurretStats.PRICES[k], descriptions[k]]
		b.disabled = station_number < TurretStats.UNLOCKS[k] or money < TurretStats.PRICES[k] or (current != null and current.kind == k)
		list.add_child(b)
		b.pressed.connect(_purchase_weapon.bind(wagon, slot, k, dialog))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _purchase_weapon(wagon: Wagon, slot: int, kind: int, dialog: AcceptDialog) -> void:
	if not station_reached or money < TurretStats.PRICES[kind] or station_number < TurretStats.UNLOCKS[kind]:
		return
	var stats: TurretStats = loco_stats if wagon == null else (wagon.turret_stats if slot == 1 else wagon.second_turret_stats)
	var fresh := stats == null
	if not fresh and stats.kind == kind:
		return
	if fresh:
		stats = TurretStats.new()
	stats.kind = kind
	money -= TurretStats.PRICES[kind]
	if wagon == null:
		turret.apply_stats(stats)
		_refresh_loco_upgrades()
	else:
		if slot == 1:
			wagon.turret_stats = stats
		else:
			wagon.second_turret_stats = stats
		var view: WagonView = wagon_views.get(wagon.id)
		if fresh:
			_mount_wagon_turret(wagon, view, slot)
		else:
			for child in view.get_children():
				if child is Turret and int(child.get_meta("slot", 1)) == slot:
					child.apply_stats(stats)
		_refresh_wagon_panel()
	sound_manager.play_effect("turret_purchase.wav")
	_update_money()
	_save_game()
	dialog.queue_free()

func _setup_world_map() -> void:
	var button := Button.new()
	button.text = "Carte ferroviaire"
	button.position = Vector2(26, 662)
	button.size = Vector2(278, 46)
	UI.button(button, UI.icon(3), 36)
	add_child(button)
	button.pressed.connect(_open_world_map)
	map_dialog = AcceptDialog.new()
	map_dialog.title = "Carte ferroviaire — itinéraire"
	add_child(map_dialog)
	UI.window(map_dialog)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(780, 330)
	map_dialog.add_child(holder)
	map_content = preload("res://route_map.gd").new()
	holder.add_child(map_content)

func _update_world_map() -> void:
	map_content.set("current", station_number)
	map_content.set("history", route_history.duplicate())
	map_content.set("region", route_name)
	map_content.set("destination", "" if station_reached else destination)
	map_content.queue_redraw()

func _open_world_map() -> void:
	_update_world_map()
	map_dialog.popup_centered()

