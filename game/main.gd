extends Node2D

const UI := preload("res://ui/rail_ui.gd")
const UPGRADE_SOUND := "upgrade_purchase.wav"
var shop_status: Label
var trade_status: Label
var convoy_status: Label

## Largeur de l'écran utilisée pour calibrer les motifs dupliqués (px).
const SCREEN_W := 1280.0

## Vitesse commune aux rails, à la gare et au calcul de la parallaxe.
const Motion := preload("res://game/train_motion.gd")
const DayNight := preload("res://world/day_night.gd")
const RAIL_SPEED := Motion.RAIL_SPEED

## Largeurs des motifs répétés de chaque couche mobile (px).
const SLEEPER_TILE := 240.0

## Intervalle de production (s) : la production totale du train
## (somme des wagons de production) est appliquée à chaque intervalle.
const PRODUCTION_INTERVAL := 1.0

## Durée du trajet avant la prochaine station (secondes).
const STATION_TIME := 60.0

## Prix de vente d'une ressource en station (pièces).
const RESOURCE_PRICE := preload("res://core/balance.gd").BASE_SALE

## Scène de la représentation graphique d'un wagon.
const WAGON_VIEW_SCENE: PackedScene = preload("res://entities/wagon_view.tscn")
## Scènes des drones ennemis et de l'écran de game over.
const DRONE_SCENE: PackedScene = preload("res://entities/drone.tscn")
const GAME_OVER_SCENE: PackedScene = preload("res://ui/game_over.tscn")
## Scène de la tourelle (mitrailleuse automatique sur le toit de la loco).
const TURRET_SCENE: PackedScene = preload("res://entities/turret.tscn")

## Position de la tourelle sur le toit de la locomotive
## (coordonnées locales de Player, sur le toit devant la cheminée).
const TURRET_POSITION := Vector2(48.0, -38.0)

## Position par défaut d'une tourelle sur le toit d'un wagon (coordonnées locales de WagonView).
const TURRET_MOUNT_OFFSET := Vector2(55.0, 1.0)
## Ancrages exacts calibrés sur la hauteur de toit de chaque sprite de wagon (convoy.png).
const WAGON_TURRET_OFFSETS := {
	"production": Vector2(55.0, 1.0),
	"stockage": Vector2(55.0, 0.0),
	"reparation": Vector2(55.0, 3.0),
	"energie": Vector2(55.0, 7.0),
	"raffinage": Vector2(46.0, 12.0),
}
const DEFENSE_TURRET_OFFSETS := [Vector2(35.0, 0.0), Vector2(75.0, 0.0)]

## Largeur de la barre de vie de la locomotive (px), égale à sa largeur.
const LOCO_BAR_WIDTH := 90.0

## Position des wagons derrière la locomotive, au-dessus des rails (px) :
## le premier wagon est juste derrière la loco, les suivants en arrière.
const CONVOY_MARGIN := 40.0
const WAGON_Y := 304.0
const WAGON_SPACING := 120.0

@onready var locomotive: Node2D = $Player
@onready var starting_loco_x: float = locomotive.position.x
@onready var enemies: Node2D = $Enemies
@onready var loco_health_bar: Node2D = $LocoHealthBar
@onready var loco_bar_fill: ColorRect = $LocoHealthBar/BarFill
@onready var rails: Node2D = $Rails
@onready var counter: Label = $ResourceCounter
@onready var timer_label: Label = $StationTimer
@onready var restart_button: Button = $RestartButton
@onready var money_counter: Label = $MoneyCounter
@onready var sell_button: Button = $SellButton
@onready var wagon_panel: VBoxContainer = $WagonPanel
@onready var wagon_stats_label: Label = $WagonPanel/StatsLabel
@onready var wagon_upgrade_button: Button = $WagonPanel/UpgradeButton
@onready var wagon_resistance_button: Button = $WagonPanel/ResistanceButton
@onready var wagon_armor_button: Button = $WagonPanel/ArmorButton
@onready var wagon_turret_button: Button = $WagonPanel/TurretButton
@onready var wagon_repair_button: Button = $WagonPanel/RepairButton

## Wagons du train : chaque wagon est une entité indépendante
## (type, niveau, statistiques, coût d'amélioration — voir Wagon).
var wagons: Array[Wagon] = []
## Représentations graphiques des wagons, indexées par identifiant.
var wagon_views: Dictionary = {}

## Points de vie de la locomotive : sa destruction entraîne le game over.
var locomotive_max_hp := SaveGame.LOCOMOTIVE_MAX_HP
var locomotive_hp_upgrades := 0
var locomotive_resistance_cost := Wagon.BASE_RESISTANCE_COST
var locomotive_armor_level := 1
var locomotive_armor_upgrades := 0
var locomotive_armor_cost := Wagon.BASE_ARMOR_COST
var locomotive_hp := SaveGame.LOCOMOTIVE_MAX_HP
## Chronomètre d'apparition des drones ennemis (secondes).
var drone_spawn_timer := 0.0
var station_number := 1
var boss: Drone
var boss_spawned := false
var boss_kind := 0
var boss_clock := 0.0
const CITADEL_WEAPONS := ["Barrage", "Décharge", "Canon du noyau"]
const CITADEL_AIM := [1.6, 1.6, 2.0]
var salvo_targets: Array[Node2D] = []
var salvo_phase := -1
var salvo_remaining := 0.0
const boss_names = preload("res://core/balance.gd").BOSS_NAMES
var boss_panel: ProgressBar
var boss_label: Label
var salvo_label: Label

var biome_art
var tunnel := preload("res://world/railway_tunnel.gd").new()
var barrel_layer: Node2D
var bandit_layer: Node2D
var ground_ambush_manager: GroundAmbushManager

var route_name := "Vallée centrale"
var destination := "Vallée centrale"
var route_factor := 1.0
var difficulty: int = SaveGame.difficulty
const Rules = preload("res://core/balance.gd")
var network := preload("res://game/rail_network.gd").new()
var survival_config := SurvivalConfig.new()
var survival_score_label: Label
var _last_hit_cause := "Locomotive détruite"
var stats := preload("res://game/run_stats.gd").new()
var leg := {}
var chosen_lane := -1
var planned_lane := -1
var random_line_chosen := false
var random_campaign_eligible := true
var _departing_guard := false
var destination_hint_button: Button
var boss_defeated := false
var phase := 0
var overdrive := 0.0
var cooldown := 0.0
var power_manager := PowerManager.new()
var power_bar: PowerBar
var power_tooltip: PowerTooltip
var power_fx: PowerFX
var power_drawer: PowerDrawer
var power_notice_label: Label
var _power_notice_tween: Tween
var _power_status_sync_clock := 0.0
var ended := false
var weather_intensity := 1.0
var region_label: Label
var loco_panel_repair: Button
var loco_resistance_button: Button
var chosen_route := ""
var travel_info: Label
var speed_choice: SpeedSelector
var hud_top: ColorRect
var journey_icons := preload("res://ui/journey_icons.gd").new()
var hud_top_line: ColorRect
var trip_progress_bar: TripProgressBar
var summary_dialog := preload("res://ui/trip_summary.gd").new()
var trip_produced := 0
var trip_damage := 0
var trip_kills := 0
var total_kills := 0
var survival_enemy_points := 0
var survival_boss_points := 0
var survival_enemy_kills := 0
var _score_pulse_tween: Tween
var best_station := 1
const PlatformSign = preload("res://world/platform_sign.gd")
const STATION_TERRAIN_SPEED := 0.68
const STATION_SIGN_REST := Vector2(1020.0, 459.5)
const STATION_CREW_REST_X := 710.0
const STATION_HIDE_LEFT_X := -1720.0
var station_sign: PlatformSign
var station_facade: Sprite2D
const StationPlate = preload("res://ui/station_plate.gd")
var station_buttons: Array[StationPlate] = []
var move_left_button: Button
var move_right_button: Button
var loco_art
var money: int = SaveGame.STARTING_MONEY[difficulty]
var station_root: Node2D
var station_crew: BaseButton
var arriving_station := false
const STATION_APPROACH := 9.0
const UpgradeDialog = preload("res://ui/upgrade_dialog.gd")
var panel_shell: UpgradeDialog
var loco_stats := TurretStats.new()
var loco_dialog: UpgradeDialog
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

## Wagon affiché dans le panneau de gestion (null si aucun wagon sélectionné).
var selected_wagon: Wagon
var locomotive_selected := false
var convoy_drawer: ConvoyDrawer
var convoy_drawer_layer: CanvasLayer
var _last_unhandled_touch_msec := -1000

## Menu pause instancié au démarrage (touche Échap).
var pause_menu: CanvasLayer
## Écran de game over instancié au démarrage (masqué tant que la
## locomotive est saine).
var game_over_menu: CanvasLayer
## Tourelle à mitrailleuse automatique (créée dans _ready, sur le toit de la loco).
var turret: Turret


var sound_manager: Node
var combat_fx: Node
var priority_target: Drone = null
var target_reticle: TargetReticle

var weather := ""
var night: Node2D
var trip_event := ""
var event_pending := false
var ambush_first_wave_spawned := false
var ambush_second_wave_spawned := false
var event_reward := 0
var passing_convoy := preload("res://world/passing_convoy.gd").new()
var event_resources := 0
const ROUTES := Rules.COUNTRIES
const EVENT_NAMES := {"salvage":"Train abandonné", "tunnel":"Tunnel", "ambush":"Embuscade", "breakdown":"Panne mécanique", "rich":"Zone riche", "peace":"Trajet paisible", "merchant":"Convoi marchand", "static":"Parasites électriques"}
var trip_duration := STATION_TIME
var breakdown_duration := 0.0
var breakdown_stopped := false
var day_clock := 0.0
var route_history: Dictionary = {}
var map_dialog: AcceptDialog
var map_content := preload("res://ui/route_map.gd").new()
var repair_clock := 0.0
var repair_fraction := 0.0
var production_fraction := 0.0

func _ready() -> void:
	MusicManager.set_region("")
	sound_manager = preload("res://core/audio_manager.gd").new()
	sound_manager.add_to_group("game_audio")
	add_child(sound_manager)
	loco_art = preload("res://entities/train_art.gd").new()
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
	loco_art.armor_level = locomotive_armor_level
	loco_art.queue_redraw()

	if network.rows.is_empty():
		var is_surv := (SaveGame.mode == Rules.SURVIVAL)
		if is_surv:
			difficulty = SurvivalConfig.REFERENCE_DIFFICULTY
			money = SaveGame.STARTING_MONEY[difficulty]
			survival_config.configure_for_new_run(true, SaveGame.pending_handicaps)
		else:
			survival_config.configure_for_new_run(false, [])
		network.setup(randi(), SaveGame.mode, difficulty, survival_config.weather_odds_mult())
		random_campaign_eligible = (network.mode == Rules.CAMPAIGN)
	loco_art.armor_level = 1 if survival_config.armor_disabled() else locomotive_armor_level
	loco_art.queue_redraw()
	stats.eligible = stats.eligible and Rules.is_standard()
	# Nouvelle partie : le train démarre avec un wagon de production
	# et un wagon de stockage, tous deux au niveau 1.
	if wagons.is_empty():
		wagons = Wagon.create_initial_wagons()

	# Duplique chaque motif jusqu'à couvrir l'écran + un carreau,
	# pour que le défilement ne laisse jamais de trou.
	$Sky.hide()
	$Mountains.hide()
	$Ground.hide()
	biome_art = preload("res://world/biome_art.gd").new()
	add_child(biome_art)
	move_child(biome_art, 0)
	add_child(tunnel)
	move_child(tunnel, 1)
	# Couches dédiées aux embuscades terrestres : strictement après le décor (biome_art/tunnel)
	# et strictement avant StationBuildings, Rails et le convoi afin de ne jamais masquer la pancarte ni le PNJ.
	barrel_layer = Node2D.new()
	barrel_layer.name = "GroundAmbushBarrels"
	add_child(barrel_layer)
	move_child(barrel_layer, 2)
	bandit_layer = Node2D.new()
	bandit_layer.name = "GroundAmbushBandits"
	add_child(bandit_layer)
	move_child(bandit_layer, 3)
	ground_ambush_manager = GroundAmbushManager.new()
	ground_ambush_manager.name = "GroundAmbushManager"
	add_child(ground_ambush_manager)
	ground_ambush_manager.setup_layers(barrel_layer, bandit_layer)
	ground_ambush_manager.explosion_triggered.connect(_on_ground_ambush_explosion)
	biome_art.set_region(route_name, true)
	_tile($Rails/SleeperPattern, SLEEPER_TILE)

	# Crée la représentation cliquable de chaque wagon.
	_build_wagon_views()

	_setup_expansion_ui()
	_setup_travel_ui()
	_setup_tooltips()
	var weather_fx := preload("res://world/weather_fx.gd").new()
	add_child(weather_fx)
	move_child(weather_fx, counter.get_index())
	_setup_clean_hud()
	_setup_boss_ui()
	_setup_world_map()
	combat_fx = preload("res://world/combat_fx.gd").new()
	add_child(combat_fx)
	move_child(combat_fx, hud_top.get_index())
	_setup_power_system()
	night = DayNight.new()
	night.set("weather_fx", weather_fx)
	add_child(night)
	move_child(night, hud_top.get_index())
	move_child(weather_fx, night.get_index())
	add_child(passing_convoy)
	move_child(passing_convoy, hud_top.get_index())
	target_reticle = TargetReticle.new()
	add_child(target_reticle)
	move_child(target_reticle, passing_convoy.get_index())
	passing_convoy.collected.connect(_collect_convoy)
	_refresh_travel_ui()
	_refresh_station_identity()
	_update_counter()
	_update_money()
	# Le train commence à l'arrêt dans une station.
	timer_label.text = _progress()
	restart_button.visible = true
	restart_button.text = _departure_name()
	_update_sell_button()
	restart_button.pressed.connect(_on_restart_pressed)
	departure_dialog = ConfirmationDialog.new()
	departure_dialog.title = "Ressources non vendues"
	departure_dialog.exclusive = true
	departure_dialog.get_ok_button().text = "Repartir quand même"
	departure_dialog.get_cancel_button().text = "Rester en station"
	departure_dialog.confirmed.connect(_commit_departure)
	add_child(departure_dialog)
	UI.window(departure_dialog, true, true)
	departure_dialog.min_size = Vector2i(470, 190)
	sell_button.pressed.connect(_on_sell_pressed)
	wagon_upgrade_button.pressed.connect(_on_wagon_upgrade_pressed)
	wagon_resistance_button.pressed.connect(_on_resistance_pressed)
	wagon_armor_button.pressed.connect(_on_armor_pressed)
	wagon_turret_button.pressed.connect(_on_turret_pressed)
	wagon_repair_button.pressed.connect(_on_repair_pressed)

	# Menu pause (touche Échap), créé masqué et activé à la demande.
	pause_menu = (preload("res://ui/pause_menu.tscn").instantiate() as CanvasLayer)
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_resume_game)
	pause_menu.save_requested.connect(_on_pause_save)
	pause_menu.to_menu_requested.connect(_on_pause_to_menu)

	# Écran de game over (destruction de la locomotive), créé masqué.
	game_over_menu = (GAME_OVER_SCENE.instantiate() as CanvasLayer)
	add_child(game_over_menu)
	game_over_menu.menu_requested.connect(_on_game_over_to_menu)
	game_over_menu.retry_survival_requested.connect(_on_survival_retry)
	game_over_menu.configure_survival_requested.connect(_on_survival_configure)
	game_over_menu.leaderboard_requested.connect(_on_survival_leaderboards)

	# Mitrailleuse automatique sur le toit de la locomotive, présente dès
	# le début de la partie. Le train démarre à l'arrêt en station :
	# la tourelle ne tire donc pas avant le premier départ.
	turret = (TURRET_SCENE.instantiate() as Turret)
	turret.enemies_root = enemies
	turret.position = TURRET_POSITION
	turret.set_can_shoot(false)
	locomotive.add_child(turret)
	turret.apply_stats(loco_stats)
	station_crew = preload("res://world/station_crew.gd").new(self)
	station_root.add_child(station_crew)
	_sync_station_terrain_parallax()
	station_crew.arrive(network.here().kind, network.here().country)
	_refresh_locomotive_bar()
	_save_game()


func _process(delta: float) -> void:
	if ended:
		return
	stats.data.real += delta / Engine.time_scale
	if station_reached:
		# Station atteinte : défilement et production complètement arrêtés.
		return
	if priority_target != null:
		get_priority_target()
	if is_instance_valid(ground_ambush_manager):
		var m_screen := get_viewport().get_mouse_position()
		var m_world: Vector2 = get_canvas_transform().affine_inverse() * m_screen
		var hover_ok := (power_manager.selected_power_id == "") and (pause_menu == null or not pause_menu.visible) and (map_dialog == null or not map_dialog.visible) and m_world.y >= 84.0 and m_world.y <= 650.0
		ground_ambush_manager.update_hover(m_world, hover_ok)

	if not (leg.boss and not boss_defeated):
		delta = minf(delta, time_left)
	stats.data.sim += delta
	power_manager.tick(delta, station_reached)
	_sync_legacy_overload_vars()
	_advance_train(delta)
	if trip_event == "breakdown":
		_update_breakdown(time_left - delta)

	# Production continue en trajet uniquement (locomotive + wagons fonctionnels),
	# suspendue lorsque le train est immobilisé (panne) ou que le stockage est plein.
	# Ne supprime jamais les ressources si elles dépassent la capacité actuelle.
	if resources >= total_storage():
		production_time = 0.0
		production_fraction = 0.0
	elif not breakdown_stopped:
		production_time += delta
		while production_time + 0.000001 >= PRODUCTION_INTERVAL and resources < total_storage():
			var output_factor := float(leg.output)
			if weather == "snowstorm" and is_in_tunnel():
				output_factor /= (1.0 - Rules.SNOW_LOSS)
			production_fraction += _effective_production() * output_factor * (2.0 if trip_event == "rich" else 1.0)
			var whole := int(production_fraction + 0.000001)
			if whole > 0:
				var produced := mini(whole, total_storage() - resources)
				production_fraction = maxf(0.0, production_fraction - float(whole))
				resources += produced
				trip_produced += produced
				stats.data.produced += produced
			production_time -= PRODUCTION_INTERVAL
		if resources >= total_storage():
			production_time = 0.0
			production_fraction = 0.0
		_update_counter()

	repair_clock += delta
	if repair_clock >= 1.0:
		repair_clock -= 1.0
		_repair_in_transit()
	# Les drones ennemis apparaissent périodiquement pendant tout le trajet,
	# y compris en présence d'un boss (dans la limite d'ENEMY_LIMIT),
	# et disparaissent tous à l'arrivée en station (zone sûre).
	if trip_event == "ambush":
		_update_ambush(time_left - delta)

	if trip_event != "peace":
		drone_spawn_timer += delta
		if drone_spawn_timer >= _spawn_interval():
			drone_spawn_timer -= _spawn_interval()
			var boss_hold := bool(leg.get("boss", false)) and not boss_defeated and time_left <= STATION_APPROACH + 0.05
			_spawn_wave(boss_hold)

	if event_pending and trip_event not in ["breakdown", "ambush"] and time_left <= trip_duration * 0.55:
		event_pending = false
		if trip_event in ["salvage", "merchant"]:
			passing_convoy.start(trip_event == "merchant")
	if passing_convoy.visible:
		passing_convoy.advance(delta, night.darkness, _convoy_reward())
	if leg.boss and not boss_defeated:
		var boss_trigger := _boss_trigger_remaining()
		if not boss_spawned and time_left - delta <= boss_trigger:
			_spawn_boss()
		if is_instance_valid(boss):
			_update_boss(delta)
			if ended:
				return
		if not boss_defeated and time_left - delta <= STATION_APPROACH:
			time_left = STATION_APPROACH
			_update_timer()
			return
	# Compte à rebours de la prochaine station.
	time_left -= delta
	day_clock = DayNight.cycle_phase(station_number, time_left, trip_duration)
	if time_left <= 0.000001:
		time_left = 0.0
		station_reached = true
		passing_convoy.hide()
		planned_lane = -1
		random_line_chosen = false
		_departing_guard = false
		power_manager.on_arrive_station()
		_sync_legacy_overload_vars()
		if is_instance_valid(power_fx):
			power_fx.clear_transient()
		network.visit(chosen_lane)
		station_number = network.path.size()
		route_name = destination
		if map_dialog.visible:
			_update_world_map()
		biome_art.set_region(route_name, true)
		best_station = maxi(best_station, station_number)
		Engine.time_scale = 1.0
		speed_choice.select(0)
		_refresh_station_identity()
		_refresh_travel_ui()
		station_root.position.x = 0.0
		_sync_station_terrain_parallax()
		_refresh_shop()
		# La station est une zone sûre : les tourelles cessent de tirer.
		turret.set_can_shoot(false)
		_set_wagon_turrets_shooting(false)
		timer_label.text = _progress()
		restart_button.visible = true
		restart_button.text = _departure_name()
		Achievements.finish_trip(route_name, weather, trip_damage, float(locomotive_hp) / locomotive_max_hp, trip_produced)
		_check_survival_achievements()
		_update_survival_score_hud()
		_set_train_motion(false)
		_clear_drones()
		if is_instance_valid(ground_ambush_manager):
			ground_ambush_manager.clear_all()
		drone_spawn_timer = 0.0
		_update_sell_button()
		if leg.final and boss_defeated:
			_finish_run(true)
			return
		_save_game()
		summary_dialog.present(self)
		if network.mode == Rules.CAMPAIGN and network.next_is_final():
			sound_manager.play_effect("departure_crossing_bell.wav")
	else:
		_update_timer()


func _tile(pattern: Node2D, tile_width: float) -> void:
	var count := int(ceilf(SCREEN_W / tile_width)) + 2
	for i in range(1, count):
		var copy: Node2D = pattern.duplicate() as Node2D
		copy.position = Vector2(float(i) * tile_width, 0.0)
		pattern.get_parent().add_child(copy)


func _convoy_reward() -> int:
	if trip_event == "merchant":
		return 150 + _leg_depth() * 40
	return mini(maxi(0, total_storage() - resources), 30 + _leg_depth() * 5)

func _collect_convoy() -> void:
	if ended or station_reached or not passing_convoy.visible or passing_convoy.claimed:
		return
	var value := _convoy_reward()
	if value <= 0:
		return
	passing_convoy.confirm()
	if trip_event == "merchant":
		event_reward = value
		money += value
		stats.data.earned += value
		_update_money()
		sound_manager.play_effect("resource_sale.wav")
	else:
		event_resources = value
		resources += value
		_update_counter()

func breakdown_remaining() -> float:
	return maxf(0.0, time_left - (trip_duration - breakdown_duration) * 0.5) if breakdown_stopped else 0.0

func _update_breakdown(remaining: float) -> void:
	var restart := (trip_duration - breakdown_duration) * 0.5
	if event_pending and remaining <= restart + breakdown_duration:
		event_pending = false
		breakdown_stopped = true
		_set_rolling(false)
		# La vague d'assaut relance le délai normal pour éviter deux vagues simultanées.
		drone_spawn_timer = 0.0
		_spawn_wave()
	if breakdown_stopped and remaining <= restart:
		breakdown_stopped = false
		displayed_seconds = -1
		_set_rolling(true)
		sound_manager.play_effect("departure_locomotive.wav")

func _advance_train(delta: float) -> void:
	var elapsed := trip_duration - time_left
	var remaining := maxf(0.0, time_left - delta)
	var pixels := RAIL_SPEED * delta
	if elapsed < Motion.ACCELERATION_TIME:
		pixels = Motion.departure_distance(elapsed, delta)
	elif remaining <= STATION_APPROACH and (not leg.boss or boss_defeated):
		# La gare entre dans le champ avant le début du freinage.
		var approach := Motion.ramp_distance(time_left, Motion.BRAKING_TIME)
		pixels = approach - Motion.ramp_distance(remaining, Motion.BRAKING_TIME)
		if not arriving_station:
			sound_manager.play_whistle()
			_refresh_station_identity(destination, station_number + 1)
			station_crew.arrive(leg.kind, leg.country)
			arriving_station = true
			station_root.position.x = approach
			_sync_station_terrain_parallax()
			station_root.show()
	elif trip_event == "breakdown":
		pixels = Motion.breakdown_distance(elapsed, delta, trip_duration, breakdown_duration)

	stats.data.pixels += pixels
	biome_art.advance(pixels)
	rails.position.x = -fposmod(biome_art.distance, SLEEPER_TILE)
	loco_art.advance(pixels)
	for view in wagon_views.values():
		if is_instance_valid(view) and view.art != null:
			view.art.advance(pixels)
	if station_root.visible:
		station_root.position.x -= pixels
		_sync_station_terrain_parallax()
		if not arriving_station and station_root.position.x <= STATION_HIDE_LEFT_X:
			station_root.hide()
	if is_instance_valid(ground_ambush_manager):
		var loco_cx := locomotive.position.x + 45.0
		var tail_cx := _convoy_tail_center_x()
		var allow_ground_spawns := not arriving_station and not breakdown_stopped and not station_reached
		ground_ambush_manager.advance(pixels, delta, time_left, loco_cx, tail_cx, allow_ground_spawns)


## Production totale de base du train (locomotive native + wagons fonctionnels).
func total_production() -> float:
	var total := UpgradeConfig.LOCOMOTIVE_NATIVE_PRODUCTION
	for wagon in wagons:
		total += wagon.production_per_second_exact()
	return total


## Production effective en trajet (incluant Production intensive, Suractivation et handicap).
func _effective_production() -> float:
	var total := UpgradeConfig.LOCOMOTIVE_NATIVE_PRODUCTION
	for wagon in wagons:
		var base := wagon.production_per_second_exact()
		if base > 0.0:
			total += base * power_manager.get_production_multiplier(wagon.id)
	return total * survival_config.production_mult()


## Capacité totale de stockage du train (locomotive native + wagons fonctionnels).
func total_storage() -> int:
	var total := UpgradeConfig.LOCOMOTIVE_NATIVE_STORAGE
	for wagon in wagons:
		total += wagon.storage_capacity()
	return total


## Estimation de production pour une étape donnée (distingue théorique et stockable).
func estimate_trip_production(node: Dictionary) -> Dictionary:
	var rate: float = float(node.get("output", 1.0)) * (2.0 if str(node.get("event", "")) == "rich" else 1.0)
	var base_rate := total_production() * survival_config.production_mult()
	var effective_duration := float(node.get("duration", 60.0))
	if str(node.get("event", "")) == "breakdown":
		effective_duration /= Rules.BREAKDOWN
	var theoretical := floori(base_rate * rate * effective_duration)
	var available := maxi(0, total_storage() - resources)
	return {
		"rate": rate,
		"theoretical": theoretical,
		"available": available,
		"storable": mini(theoretical, available),
	}


func _update_counter() -> void:
	_refresh_convoy_status()
	var overflow := resources > total_storage()
	if travel_info != null and station_reached:
		_update_travel_info()
	counter.text = "%d / %d" % [resources, total_storage()]
	if overflow:
		counter.add_theme_color_override("font_color", Color("ffab6b"))
		counter.tooltip_text = "Capacité de stockage dépassée. Les ressources déjà accumulées sont conservées, mais aucune nouvelle ressource ne peut être stockée. Réparez vos wagons ou vendez vos ressources pour reprendre la production."
	else:
		counter.add_theme_color_override("font_color", UI.PAPER)
		counter.tooltip_text = "Ressources stockées / capacité totale (locomotive + wagons fonctionnels). Production uniquement en trajet."


func _progress_ratio_at_remaining(remaining: float) -> float:
	if trip_duration <= 0.001:
		return 1.0
	var elapsed := clampf(trip_duration - remaining, 0.0, trip_duration)
	if breakdown_duration > 0.0:
		var moving_total := maxf(0.001, trip_duration - breakdown_duration)
		var stop_at := moving_total * 0.5
		var moving_elapsed := elapsed
		if elapsed > stop_at:
			moving_elapsed = stop_at + maxf(0.0, elapsed - stop_at - breakdown_duration)
		return clampf(moving_elapsed / moving_total, 0.0, 1.0)
	return clampf(elapsed / trip_duration, 0.0, 1.0)


func _trip_progress_ratio() -> float:
	return _progress_ratio_at_remaining(time_left)


func _boss_trigger_remaining() -> float:
	return Rules.FINAL_LEAD if bool(leg.get("final", false)) else maxf(Rules.BOSS_LEAD, trip_duration * Rules.BOSS_LEAD_RATIO)


func _boss_marker_ratio() -> float:
	return clampf(_progress_ratio_at_remaining(_boss_trigger_remaining()), 0.1, 0.94)


func _layout_center_hud() -> void:
	if station_reached:
		timer_label.position = Vector2(384, 8)
		timer_label.size = Vector2(512, 33)
		timer_label.add_theme_font_size_override("font_size", 20)
		timer_label.add_theme_color_override("font_color", UI.PAPER)
		if is_instance_valid(trip_progress_bar):
			trip_progress_bar.visible = false
		return
	var band_x := 404.0
	var band_w := 472.0
	if is_instance_valid(journey_icons) and journey_icons.visible:
		if journey_icons.position.x >= 830.0:
			band_x = 390.0
			band_w = 434.0
		else:
			band_x = 386.0
			band_w = 380.0
	timer_label.position = Vector2(band_x, 4)
	timer_label.size = Vector2(band_w, 22)
	timer_label.add_theme_font_size_override("font_size", 16)
	if is_instance_valid(trip_progress_bar):
		trip_progress_bar.visible = true
		trip_progress_bar.position = Vector2(band_x, 26)
		trip_progress_bar.size = Vector2(band_w, 54)


func _update_timer() -> void:
	var ratio := _trip_progress_ratio()
	var has_boss := bool(leg.get("boss", false))
	var boss_holding := has_boss and not boss_defeated and boss_spawned
	if is_instance_valid(trip_progress_bar):
		trip_progress_bar.set_state(ratio, breakdown_stopped, has_boss, _boss_marker_ratio(), boss_holding, boss_defeated)
	if breakdown_stopped:
		timer_label.text = "PANNE · %s" % _route_display(destination)
		timer_label.add_theme_color_override("font_color", Color("ff9e52"))
		var bd_tip := "Attaque de drones en cours. Redémarrage automatique après réparation."
		timer_label.tooltip_text = bd_tip
		if is_instance_valid(trip_progress_bar):
			trip_progress_bar.tooltip_text = bd_tip
		return
	var seconds := int(ceilf(time_left))
	if seconds != displayed_seconds:
		displayed_seconds = seconds
		var tip := "Vainquez le boss pour entrer en gare." if boss_holding else "Progression du trajet vers la prochaine gare."
		timer_label.tooltip_text = tip
		if is_instance_valid(trip_progress_bar):
			trip_progress_bar.tooltip_text = tip
		region_label.text = " · ".join(_status_parts())
		timer_label.text = "%s · %s" % [_progress(), " · ".join(_status_parts())]
		timer_label.add_theme_color_override("font_color", Color("ffbe94") if boss_holding else UI.PAPER)

func _status_parts() -> PackedStringArray:
	var parts := PackedStringArray([_route_display(destination)])
	if leg.boss and not boss_defeated:
		parts.append("BOSS" if not leg.final else "BOSS FINAL")
	return parts

func _is_campaign_run() -> bool:
	return network != null and network.mode == Rules.CAMPAIGN

func _unlock_rank() -> int:
	return CampaignProgress.unlock_rank(network)

func _leg_depth() -> int:
	if _is_campaign_run():
		return int(leg.get("depth", CampaignProgress.current_depth(network))) if not leg.is_empty() else CampaignProgress.current_depth(network)
	return int(leg.get("depth", station_number)) if not leg.is_empty() else station_number


func _progress() -> String:
	return "TRAJET %d" % station_number if network.mode == Rules.CAMPAIGN else "SURVIE   •   TRAJET %d" % station_number


func _needs_junction_choice() -> bool:
	return station_reached and not ended and network.is_at_junction() and not survival_config.manual_route_disabled() and not random_line_chosen and (planned_lane < 0 or not network.here().links.has(planned_lane))


func _departure_name() -> String:
	if _needs_junction_choice():
		return "Choisir une ligne"
	if network.mode == Rules.CAMPAIGN and network.next_is_final():
		return "Affronter La Citadelle"
	if network.next_is_boss():
		return "Affronter le boss"
	return "Commencer le périple" if station_number == 1 else "Repartir"


func _warning() -> String:
	if network.mode == Rules.CAMPAIGN and network.next_is_final():
		return "DERNIER TRAJET  •  La Citadelle vous attend"
	if network.next_is_boss():
		return "Boss sur le prochain trajet"
	var horizon := network.visible_boss_horizon(network.SECTOR_COLS)
	if bool(horizon.get("found", false)):
		var min_s := int(horizon.get("min_steps", 0))
		var max_s := int(horizon.get("max_steps", 0))
		var label := "La Citadelle" if bool(horizon.get("final", false)) else "Boss"
		if min_s == max_s:
			return "%s à l’horizon (%d %s)" % [label, min_s, "trajet" if min_s <= 1 else "trajets"]
		return "%s à l’horizon (%d–%d trajets)" % [label, min_s, max_s]
	return "Voie dégagée à l’horizon"

func _update_money() -> void:
	money_counter.text = "Argent : %d $" % money
	# Les boutons du wagon sélectionné (améliorer, renforcer, blindage, réparer)
	# dépendent de l'argent disponible.
	_refresh_shop()
	_refresh_loco_upgrades()
	if selected_wagon != null:
		_refresh_wagon_panel()
	elif locomotive_selected and convoy_drawer != null and convoy_drawer.is_open:
		_refresh_convoy_drawer_loco()
	if power_drawer != null and power_drawer.is_open:
		power_drawer.refresh(money, _unlock_rank(), _is_campaign_run())


func _update_sell_button() -> void:
	# Le bouton de vente n'est visible qu'en station ;
	# il est désactivé dès que le stock est vide.
	sell_button.visible = false
	sell_button.disabled = resources <= 0
	if station_buttons.size() == 3:
		station_buttons[2].available = _service_available("trade") and resources > 0


func _on_sell_pressed() -> void:
	# Vend tout le stock au prix de 5 $ l'unité, en station uniquement,
	# et actualise immédiatement les deux compteurs.
	if not station_reached or resources <= 0 or not _service_available("trade"):
		return
	var revenue := roundi(resources * _unit_price())
	Achievements.record({}, {"sales": revenue})
	stats.data.sold += resources
	stats.data.earned += revenue
	money += revenue
	resources = 0
	sound_manager.play_effect("resource_sale.wav")
	production_time = 0.0
	production_fraction = 0.0
	_update_counter()
	_update_money()
	_update_sell_button()
	_save_game()


## Le joueur a cliqué sur la représentation d'un wagon :
## en trajet et en mode ciblage, tente d'appliquer le pouvoir sélectionné ;
## en station, ouvre/bascule le panneau contextuel sous les rails.
func _on_wagon_clicked(wagon: Wagon) -> void:
	if not station_reached:
		if power_manager.selected_power_id != "":
			_try_apply_targeted_power(wagon.id, wagon)
		return
	if selected_wagon == wagon and not locomotive_selected and convoy_drawer != null and convoy_drawer.is_open:
		_close_convoy_drawer()
		return
	_close_power_drawer(true)
	selected_wagon = wagon
	locomotive_selected = false
	_refresh_selection_highlights()
	_refresh_wagon_panel()
	if convoy_drawer != null:
		_refresh_convoy_drawer_wagon()
	else:
		wagon_panel.show()
		panel_shell.present()


## Crée la représentation graphique de chaque wagon sur les rails,
## dans l'ordre de la liste `wagons`.
func _build_wagon_views() -> void:
	var root: Node2D = $Wagons
	# Les anciennes sauvegardes à 9 ou 10 wagons gardent tout leur matériel.
	# Seul l'espace entre les attelages diminue pour les faire tenir.
	var legacy := wagons.size() > SurvivalConfig.DEFAULT_MAX_WAGONS
	var spacing := 115.0 if legacy else WAGON_SPACING
	var margin := 20.0 if legacy else CONVOY_MARGIN
	locomotive.position.x = maxf(starting_loco_x, margin + spacing * wagons.size())
	loco_health_bar.position.x = locomotive.position.x
	var x := locomotive.position.x - spacing
	for wagon in wagons:
		var view: WagonView = WAGON_VIEW_SCENE.instantiate() as WagonView
		view.wagon = wagon
		view.armor_hidden = survival_config.armor_disabled()
		view.is_selected = (selected_wagon == wagon and not locomotive_selected)
		view.position = Vector2(x, WAGON_Y)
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
	panel_shell.preview.texture = UI.wagon(wagon.type)
	panel_shell.heading.text = wagon.type_label()
	panel_shell.heading.tooltip_text = Wagon.role_description(wagon.type)
	panel_shell.detail.text = "Niveau %d   •   %d / %d PV" % [wagon.level, wagon.hp, wagon.max_hp]
	panel_shell.balance.text = "%d $" % money
	wagon_upgrade_button.tooltip_text = Wagon.role_description(wagon.type)
	wagon_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wagon_stats_label.text = wagon.stats_text(false)
	wagon_upgrade_button.text = "Améliorer — %d $" % _price(wagon.upgrade_cost, "wagon")
	wagon_upgrade_button.disabled = money < _price(wagon.upgrade_cost, "wagon")
	wagon_resistance_button.text = "Renforcer (+%d PV max) — %d $" % [Wagon.RESISTANCE_HP_PER_LEVEL, _price(wagon.resistance_cost)]
	wagon_resistance_button.disabled = money < _price(wagon.resistance_cost)
	wagon_armor_button.visible = UpgradeConfig.wagon_armor_cap(wagon.type) > 0
	if wagon.can_upgrade_armor():
		wagon_armor_button.text = "Blindage niv. %d — %d %% de protection — %d $" % [wagon.armor_level, roundi(wagon.armor_reduction() * 100.0), _price(wagon.armor_cost)]
		wagon_armor_button.disabled = money < _price(wagon.armor_cost)
	else:
		wagon_armor_button.text = "Blindage maximum — %d %% de protection" % roundi(wagon.armor_reduction() * 100.0)
		wagon_armor_button.disabled = true
	_refresh_wagon_turret_button()
	_refresh_repair_button()
	_refresh_turret_upgrades()
	if selected_wagon != null and not locomotive_selected and convoy_drawer != null and convoy_drawer.is_open:
		_refresh_convoy_drawer_wagon()


## Réinitialise le bouton « Réparer » : réparation complète si l'argent
## suffit, sinon partielle (2 $ par PV, au maximum ce que l'argent permet).
func _refresh_repair_button() -> void:
	if not _station_repair_available():
		wagon_repair_button.text = "Réparation désactivée"
		wagon_repair_button.disabled = true
		return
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
	var rep_unit := _price(Wagon.REPAIR_COST_PER_HP, "repair")
	var full_cost := missing * rep_unit
	if wagon.is_destroyed():
		wagon_repair_button.text = "Réparer %d PV — %d $" % [missing, full_cost]
		wagon_repair_button.disabled = money < full_cost
		return
	var affordable := mini(missing, money / rep_unit)
	if affordable <= 0:
		wagon_repair_button.text = "Réparer — %d $ minimum" % rep_unit
		wagon_repair_button.disabled = true
	elif affordable < missing:
		wagon_repair_button.text = "Réparer %d PV / %d — %d $" % [affordable, missing, affordable * rep_unit]
		wagon_repair_button.disabled = false
	else:
		wagon_repair_button.text = "Réparer %d PV — %d $" % [missing, full_cost]
		wagon_repair_button.disabled = false


func _is_survival_run() -> bool:
	return network != null and network.mode == Rules.SURVIVAL

func _play_upgrade_feedback(flash_key: String, new_count: int, tier_size: int, res: Dictionary, label: String) -> void:
	var is_surv := _is_survival_run()
	var tier_up := bool(res.get("tier_up", false))
	var hit_max := bool(res.get("hit_max", false))
	var new_tier := int(res.get("new_tier", 0))
	if tier_up:
		sound_manager.play_mastery_up()
		if convoy_drawer != null:
			convoy_drawer.queue_upgrade_flash(flash_key, -1, true)
			convoy_drawer.show_notice("Nouveau palier : %s — %s !" % [UpgradeConfig.tier_name(new_tier), label])
		_check_upgrade_achievements(true)
	elif hit_max:
		sound_manager.play_upgrade_max()
		if convoy_drawer != null:
			convoy_drawer.queue_upgrade_flash(flash_key, -1, true)
			convoy_drawer.show_notice("%s au MAXIMUM !" % label)
		_check_upgrade_achievements(false)
	else:
		sound_manager.play_effect(UPGRADE_SOUND)
		var filled := (maxi(0, new_count - 1) % maxi(1, tier_size)) if is_surv else clampi(new_count - 1, 0, maxi(0, tier_size - 1))
		if convoy_drawer != null:
			convoy_drawer.queue_upgrade_flash(flash_key, filled, false)
		_check_upgrade_achievements(false)

func _is_loco_fully_maxed_campaign() -> bool:
	return locomotive_hp_upgrades >= UpgradeConfig.LOCO_HP_CAP and not can_upgrade_loco_armor() and loco_stats != null and loco_stats.is_maxed_campaign()

func _check_upgrade_achievements(tier_up_occurred := false) -> void:
	if _is_survival_run():
		if tier_up_occurred:
			Achievements.record({"beyond_limits": 1})
		if locomotive_hp_upgrades >= UpgradeConfig.LOCO_HP_CAP and not can_upgrade_loco_armor():
			Achievements.record({"loco_fortress": 1})
		return
	var vals := {}
	if locomotive_hp_upgrades >= UpgradeConfig.LOCO_HP_CAP and not can_upgrade_loco_armor():
		vals["loco_fortress"] = 1
	var maxed_count := 0
	for w in wagons:
		if w.is_maxed_campaign():
			maxed_count += 1
	if maxed_count >= 1:
		vals["full_potential"] = 1
	if wagons.size() >= SurvivalConfig.DEFAULT_MAX_WAGONS and maxed_count >= wagons.size():
		vals["elite_convoy"] = 1
	if not vals.is_empty():
		Achievements.record(vals)

## Améliore la fonction principale du wagon sélectionné (station uniquement).
func _on_wagon_upgrade_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	if selected_wagon.type == "defense" and survival_config.armor_disabled():
		return
	var is_surv := _is_survival_run()
	if not selected_wagon.can_upgrade_role(is_surv):
		return
	if money < _price(selected_wagon.upgrade_cost, "wagon"):
		return
	_spend(_price(selected_wagon.upgrade_cost, "wagon"), true)
	var res := selected_wagon.upgrade(is_surv)
	_play_upgrade_feedback("wagon_role", selected_wagon.role_upgrades, UpgradeConfig.wagon_role_cap(selected_wagon.type), res, UpgradeConfig.role_upgrade_title(selected_wagon.type))
	_update_money()
	_update_counter()
	_refresh_wagon_panel()
	_refresh_selected_wagon_view()
	_save_game()


## Achète un point de résistance au wagon sélectionné (station uniquement).
func _on_resistance_pressed() -> void:
	if not station_reached or selected_wagon == null:
		return
	var is_surv := _is_survival_run()
	if not selected_wagon.can_upgrade_hp(is_surv):
		return
	if money < _price(selected_wagon.resistance_cost):
		return
	_spend(_price(selected_wagon.resistance_cost), true)
	var res := selected_wagon.buy_resistance(not survival_config.station_repair_disabled(), is_surv)
	_play_upgrade_feedback("wagon_hp", selected_wagon.hp_upgrades, UpgradeConfig.WAGON_HP_CAP, res, "Points de vie")
	_update_money()
	_refresh_wagon_panel()
	_refresh_selected_wagon_view()
	_save_game()


## Achète un niveau de blindage au wagon sélectionné (plafond absolu dans les deux modes).
func _on_armor_pressed() -> void:
	if not station_reached or selected_wagon == null or survival_config.armor_disabled():
		return
	if not selected_wagon.can_upgrade_armor():
		return
	if money < _price(selected_wagon.armor_cost):
		return
	_spend(_price(selected_wagon.armor_cost), true)
	var res := selected_wagon.buy_armor()
	_play_upgrade_feedback("wagon_armor", selected_wagon.armor_upgrades, UpgradeConfig.wagon_armor_cap(selected_wagon.type), res, "Blindage")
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
	var cost := _price(TurretStats.INSTALL_COST)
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
func _turret_mount_offset(wagon_type: String, slot: int = 1) -> Vector2:
	if wagon_type == "defense":
		return DEFENSE_TURRET_OFFSETS[0 if slot == 1 else 1]
	return WAGON_TURRET_OFFSETS.get(wagon_type, TURRET_MOUNT_OFFSET)


func _mount_wagon_turret(wagon: Wagon, view: WagonView, slot: int = 1) -> void:
	var stats: TurretStats = wagon.turret_stats if slot == 1 else wagon.second_turret_stats
	if view == null or stats == null:
		return
	var t := TURRET_SCENE.instantiate() as Turret
	t.enemies_root = enemies
	t.apply_stats(stats)
	t.set_meta("slot", slot)
	t.position = _turret_mount_offset(wagon.type, slot)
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
## 2 $ par point de vie restauré : si le wagon est détruit (0 PV),
## le paiement intégral de la réparation est obligatoire ; sinon la
## réparation partielle reste possible selon l'argent disponible.
func _on_repair_pressed() -> void:
	if not _service_available("garage") or not _station_repair_available():
		return
	if not station_reached or selected_wagon == null:
		return
	var wagon: Wagon = selected_wagon
	if wagon.hp >= wagon.max_hp:
		return
	var missing := wagon.max_hp - wagon.hp
	var rep_unit := _price(Wagon.REPAIR_COST_PER_HP, "repair")
	if wagon.is_destroyed():
		var full_cost := missing * rep_unit
		if money < full_cost:
			return
		_spend(full_cost)
		wagon.hp = wagon.max_hp
	else:
		var affordable := mini(missing, money / rep_unit)
		if affordable <= 0:
			return
		_spend(affordable * rep_unit)
		wagon.hp += affordable
	_update_money()
	_update_counter()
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
	_close_convoy_drawer()


func _close_convoy_drawer(immediate := false) -> void:
	wagon_panel.visible = false
	panel_shell.visible = false
	selected_wagon = null
	locomotive_selected = false
	if convoy_drawer != null:
		convoy_drawer.close_drawer(immediate)
	_refresh_selection_highlights()


func _refresh_selection_highlights() -> void:
	if loco_art != null:
		loco_art.selected = locomotive_selected and station_reached
		loco_art.queue_redraw()
	for w_id in wagon_views.keys():
		var view: WagonView = wagon_views[w_id] as WagonView
		if is_instance_valid(view):
			view.set_selected(selected_wagon != null and not locomotive_selected and station_reached and view.wagon == selected_wagon)


## Fait apparaître un drone ennemi hors écran (à droite) qui vise
## aléatoirement un élément du train : la locomotive ou un wagon.
## `fly_to` est appelé APRÈS l'ajout à l'arbre : les variables @onready
## du drone (comme `beam`) ne sont résolues qu'au moment du _ready().
func _spawn_wave(score_exempt: bool = false) -> void:
	var depth := _leg_depth()
	var count := (Rules.survival_escort(depth) if leg.boss else Rules.survival_wave(depth)) if _is_survival_run() else Rules.wave(depth)
	for i in count:
		_spawn_drone(i, score_exempt)

func _spawn_drone(index: int = 0, score_exempt: bool = false) -> void:
	if enemies.get_child_count() >= Rules.ENEMY_LIMIT - 1:
		return
	var depth := _leg_depth()
	var drone := DRONE_SCENE.instantiate() as Drone
	drone.score_exempt = score_exempt
	var from_left := index % 2 == 1 or (depth >= 4 and randf() < 0.35)
	drone.position = Vector2(-60.0 - index * 25.0 if from_left else SCREEN_W + 60.0 + index * 25.0, randf_range(60.0, 300.0))
	drone.defeated.connect(_on_drone_defeated.bind(drone))
	drone.hit_dealt.connect(func(t: Node2D) -> void: _on_drone_hit(t, drone))
	enemies.add_child(drone)
	var scaled := Rules.survival_enemy(depth, route_factor, false) if _is_survival_run() else Rules.enemy(depth, difficulty, route_factor, false)
	var hp_scaled := maxi(1, roundi(float(scaled.x) * survival_config.enemy_hp_mult()))
	var dmg_scaled := maxi(1, roundi(float(scaled.y) * survival_config.enemy_damage_mult()))
	drone.configure_difficulty(hp_scaled, dmg_scaled)
	drone.damaged.connect(stats.hit)
	var kind := Rules.survival_archetype(depth, randf()) if _is_survival_run() else Rules.archetype(depth, randf())
	if kind > 0:
		drone.configure_type(kind)
		if kind == 7:
			drone.position.y = 510.0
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
	clear_priority_target(false)
	_clear_salvo()
	for drone in enemies.get_children():
		drone.queue_free()


## Renvoie la cible prioritaire active si elle est toujours vivante et ciblable,
## sinon réinitialise automatiquement le ciblage et renvoie null.
func get_priority_target() -> Drone:
	if station_reached or ended:
		if priority_target != null:
			clear_priority_target(false)
		return null
	if priority_target != null and is_instance_valid(priority_target) and not priority_target.is_queued_for_deletion() and priority_target.can_be_targeted():
		return priority_target
	if priority_target != null:
		clear_priority_target(false)
	return null


## Désigne un ennemi comme cible prioritaire, ou annule le ciblage si le même
## ennemi est cliqué une seconde fois.
func set_priority_target(enemy: Drone, play_audio := true) -> void:
	if station_reached or ended or enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.can_be_targeted():
		return
	if priority_target == enemy:
		clear_priority_target(play_audio)
		return
	priority_target = enemy
	var on_gone := _on_priority_target_gone.bind(enemy)
	if not enemy.tree_exiting.is_connected(on_gone):
		enemy.tree_exiting.connect(on_gone, CONNECT_ONE_SHOT)
	if is_instance_valid(target_reticle):
		target_reticle.lock_on(enemy)
	if play_audio and is_instance_valid(sound_manager):
		sound_manager.play_target_lock(false)


## Annule immédiatement le ciblage prioritaire et masque le réticule.
func clear_priority_target(play_audio := false) -> void:
	var had_target := priority_target != null
	priority_target = null
	if is_instance_valid(target_reticle):
		target_reticle.clear()
	if play_audio and had_target and is_instance_valid(sound_manager):
		sound_manager.play_target_lock(true)


func _on_priority_target_gone(enemy: Drone) -> void:
	if priority_target == enemy:
		clear_priority_target(false)


func _find_enemy_at_screen_pos(screen_pos: Vector2) -> Drone:
	if station_reached or ended or enemies == null:
		return null
	# Ignore les clics situés dans les bandes opaques du HUD supérieur/inférieur.
	if screen_pos.y < 84.0 or screen_pos.y > 650.0:
		return null
	var world_pos: Vector2 = get_canvas_transform().affine_inverse() * screen_pos
	var best: Drone = null
	var best_rank := 999.0
	for child in enemies.get_children():
		if not (child is Drone):
			continue
		var d := child as Drone
		var score := d.hit_test_score(world_pos)
		if score < 0.0:
			continue
		# Légère préférence pour les petits drones devant un boss lorsqu'un clic chevauche les deux.
		var rank := score - (0.08 if not d.is_boss else 0.0)
		if rank < best_rank:
			best_rank = rank
			best = d
	return best


## Un drone a touché sa cible : dégâts réduits par le blindage si la
## cible est un wagon ; la locomotive (non blindée) les subit en entier.
## Si la locomotive est détruite, c'est le game over ; si le wagon ciblé
## est détruit, le drone repart vers un autre élément du train.
func _on_drone_hit(target: Node2D, drone: Drone, strength := 1.0) -> void:
	if target == locomotive:
		var loco_armor_factor := 1.0 - (0.0 if (_weather_active(locomotive.global_position.x + 45.0) == "thunderstorm" or survival_config.armor_disabled()) else locomotive_armor_reduction())
		var loco_mult := power_manager.get_damage_taken_multiplier(PowerManager.LOCOMOTIVE_TARGET_ID)
		var loco_damage := maxi(1, int(roundf(drone.attack_damage * strength * loco_armor_factor * loco_mult)))
		stats.data.received += mini(locomotive_hp, loco_damage)
		trip_damage += mini(locomotive_hp, loco_damage)
		locomotive_hp = maxi(locomotive_hp - loco_damage, 0)
		_refresh_locomotive_bar()
		_flash(locomotive)
		combat_fx.call("impact", locomotive.global_position + Vector2(44, -8), drone.enemy_type, true)
		if locomotive_hp <= 0:
			_last_hit_cause = ("Détruit par " + boss_names[boss_kind]) if drone.is_boss else "Détruit par un drone ennemi"
			combat_fx.call("explosion", locomotive.global_position + Vector2(44, 0), 2.0)
			_game_over()
		return
	var view: WagonView = target as WagonView
	if view == null or view.wagon == null:
		return
	var wagon: Wagon = view.wagon
	var armor_factor := 1.0 - (0.0 if (_weather_active(view.global_position.x + 55.0) == "thunderstorm" or survival_config.armor_disabled()) else wagon.armor_reduction())
	var fort_factor := power_manager.get_damage_taken_multiplier(wagon.id)
	var damage := maxi(1, int(roundf(drone.attack_damage * strength * armor_factor * fort_factor)))
	stats.data.received += mini(wagon.hp, damage)
	stats.data.lost += int(wagon.hp > 0 and damage >= wagon.hp)
	trip_damage += mini(wagon.hp, damage)
	wagon.hp = maxi(wagon.hp - damage, 0)
	wagon.auto_repair_after = stats.data.sim + Rules.REPAIR_DELAY
	view.refresh()
	_flash(view)
	combat_fx.call("impact", view.to_global(Vector2(55, 26)), drone.enemy_type, true)
	if wagon.is_destroyed():
		combat_fx.call("explosion", view.to_global(Vector2(55, 26)), 1.5)
		power_manager.on_target_destroyed(wagon.id)
		_validate_active_targeting()
		if selected_wagon == wagon:
			_close_convoy_drawer(true)
	_set_wagon_turrets_shooting(not station_reached)
	if selected_wagon == wagon:
		_refresh_wagon_panel()
	_update_counter()
	if wagon.is_destroyed() and drone.target == view:
		drone.fly_to(_random_train_target(view))


## La locomotive est détruite : la partie est perdue. La sauvegarde est
## supprimée, le jeu est mis en pause et l'écran de game over s'affiche.
func _game_over() -> void:
	_finish_run(false)

func _finish_run(victory: bool) -> void:
	if ended:
		return
	journey_icons.clear()
	passing_convoy.hide()
	ended = true
	power_manager.cancel_targeting()
	_close_convoy_drawer(true)
	_close_power_drawer(true)
	if is_instance_valid(power_tooltip):
		power_tooltip.hide()
	if is_instance_valid(power_fx):
		power_fx.clear_transient()
	map_dialog.hide()
	sound_manager.stop_all()
	sound_manager.process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.time_scale = 1.0
	_clear_drones()
	if is_instance_valid(ground_ambush_manager):
		ground_ambush_manager.clear_all()
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	SaveGame.delete_save()
	wagon_panel.visible = false
	panel_shell.visible = false
	selected_wagon = null
	get_tree().paused = true
	var result := ""
	var survival_report: Dictionary = {}
	if not victory and network.mode == Rules.SURVIVAL:
		survival_report = SaveGame.scores.submit_survival(
			network, stats, total_kills, survival_config, network.path.size() - 1,
			_last_hit_cause, SaveGame.player_name, false,
			survival_enemy_points, survival_boss_points, survival_enemy_kills
		)
		survival_report["handicap_names"] = survival_config.active_names()
		survival_report["cause"] = _last_hit_cause
		result = str(survival_report.get("message", ""))
	if victory and network.mode == Rules.CAMPAIGN and random_campaign_eligible:
		Achievements.record({"random_rails": 1})
	if victory and network.mode == Rules.CAMPAIGN:
		var all_max := wagons.size() >= SurvivalConfig.DEFAULT_MAX_WAGONS and _is_loco_fully_maxed_campaign()
		if all_max:
			for w in wagons:
				if not w.is_maxed_campaign():
					all_max = false
					break
		if all_max:
			Achievements.record({"perfectionist": 1})
	MusicManager.set_region("" if victory else "menu")
	sound_manager.play_effect("achievement_unlock.wav" if victory or bool(survival_report.get("is_record", false)) or result.begins_with("Nouveau") else "boss_explosion.mp3")
	game_over_menu.present(network, stats, total_kills, victory, result, best_station, survival_report)

func _on_survival_retry() -> void:
	SaveGame.mode = Rules.SURVIVAL
	SaveGame.difficulty = SurvivalConfig.REFERENCE_DIFFICULTY
	SaveGame.pending_handicaps = survival_config.active_ids.duplicate()
	SaveGame.continue_requested = false
	SaveGame.delete_save()
	Achievements.stats["current_clean"] = 0
	Achievements.record({})
	get_tree().paused = false
	get_tree().change_scene_to_file("res://game/main.tscn")

func _on_survival_configure() -> void:
	SaveGame.mode = Rules.SURVIVAL
	SaveGame.pending_handicaps = survival_config.active_ids.duplicate()
	SaveGame.open_survival_config_requested = true
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/menu.tscn")

func _on_survival_leaderboards() -> void:
	SaveGame.pending_handicaps = survival_config.active_ids.duplicate()
	SaveGame.open_leaderboard_requested = true
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/menu.tscn")


## Bouton « Menu principal » de l'écran de game over : retour au menu
## (la sauvegarde ayant été supprimée, « Continuer » sera désactivé).
func _on_game_over_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/menu.tscn")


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
		"network": network.snapshot(), "stats": stats.data, "run_id": stats.id,
		"eligible": stats.eligible, "rules": Rules.VERSION, "balance_version": Rules.SURVIVAL_VERSION,
		"survival": survival_config.snapshot(),
		"survival_trips": maxi(0, network.path.size() - 1),
		"survival_enemy_points": survival_enemy_points,
		"survival_boss_points": survival_boss_points,
		"survival_enemy_kills": survival_enemy_kills,
		"survival_score_version": SurvivalScoreConfig.SCORE_VERSION,
		"survival_score": survival_config.compute_score(maxi(0, network.path.size() - 1), survival_enemy_points, survival_boss_points),
		"cooldown": cooldown,
		"overdrive": overdrive, "powers": power_manager.to_dict(),
		"repair_clock": repair_clock, "production_time": production_time,
		"station_number": station_number,
		"campaign_progress": CampaignProgress.snapshot(network, int(stats.data.bosses), maxi(0, network.path.size() - 1)),
		"route_history": route_history,
		"difficulty": difficulty,
		"route_name": route_name,
		"total_kills": total_kills,
		"best_station": best_station,
		"loco_turret": loco_stats.to_dict(),
		"money": money,
		"resources": resources,
		"planned_lane": planned_lane,
		"chosen_lane": chosen_lane,
		"random_campaign_eligible": random_campaign_eligible,
		"locomotive": {"max_hp": locomotive_max_hp, "hp": locomotive_hp, "hp_upgrades": locomotive_hp_upgrades, "resistance_cost": locomotive_resistance_cost, "armor_level": locomotive_armor_level, "armor_upgrades": locomotive_armor_upgrades, "armor_cost": locomotive_armor_cost},
		"wagons": wagon_data,
	})


## Restaure l'état sauvegardé, avec une sécurité sur les bornes.
## (Les sauvegardes antérieures au système de wagons sont déjà
## migrées au format courant par SaveGame.load_game().)
func _apply_save(data: Dictionary) -> void:
	difficulty = clampi(int(data.get("difficulty", 2)), 0, 2)
	station_number = maxi(1, int(data.get("station_number", 1)))
	day_clock = DayNight.cycle_phase(station_number, 0.0, 0.0)
	if data.get("route_history") is Dictionary:
		route_history = data["route_history"]
	route_name = str(data.get("route_name", "Vallée centrale"))
	network.level = difficulty
	if data.has("network"):
		network.restore(data.network)
		difficulty = network.level
		station_number = network.path.size()
		route_name = ROUTES[network.here().country]
	else:
		network.migrate(route_history, station_number, route_name)
	stats.restore(data)
	stats.eligible = stats.eligible and data.get("rules","") == Rules.VERSION
	var is_surv_restored := (network.mode == Rules.SURVIVAL)
	if is_surv_restored:
		if data.has("survival"):
			survival_config.restore(data["survival"], true)
			difficulty = SurvivalConfig.REFERENCE_DIFFICULTY
		else:
			# Ancienne sauvegarde Survie sans bloc handicaps : hors classement compétitif v2.
			survival_config.configure_for_new_run(true, [])
			stats.eligible = false
	else:
		survival_config.configure_for_new_run(false, [])
	overdrive = float(data.get("overdrive",0))
	cooldown = float(data.get("cooldown",0))
	power_manager.from_dict(data.get("powers"), overdrive, cooldown)
	_sync_legacy_overload_vars()
	repair_clock = float(data.get("repair_clock",0))
	total_kills = int(data.get("total_kills", 0))
	survival_enemy_points = maxi(0, int(data.get("survival_enemy_points", 0)))
	survival_boss_points = maxi(0, int(data.get("survival_boss_points", 0)))
	survival_enemy_kills = maxi(0, int(data.get("survival_enemy_kills", 0)))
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
		if loco_data.has("hp_upgrades"):
			locomotive_hp_upgrades = maxi(0, int(loco_data["hp_upgrades"]))
		else:
			locomotive_hp_upgrades = maxi(0, int(roundi(float(maxi(0, locomotive_max_hp - SaveGame.LOCOMOTIVE_MAX_HP)) / float(Wagon.RESISTANCE_HP_PER_LEVEL))))
		locomotive_resistance_cost = clampi(maxi(Wagon.BASE_RESISTANCE_COST, int(loco_data.get("resistance_cost", Wagon.BASE_RESISTANCE_COST))), 1, UpgradeConfig.MAX_COST_CAP)
		locomotive_armor_level = clampi(int(loco_data.get("armor_level", 1)), 1, Wagon.MAX_ARMOR_LEVEL)
		if loco_data.has("armor_upgrades"):
			locomotive_armor_upgrades = clampi(int(loco_data["armor_upgrades"]), 0, UpgradeConfig.LOCO_ARMOR_CAP)
		else:
			locomotive_armor_upgrades = clampi(locomotive_armor_level - 1, 0, UpgradeConfig.LOCO_ARMOR_CAP)
		locomotive_armor_cost = clampi(maxi(Wagon.BASE_ARMOR_COST, int(loco_data.get("armor_cost", Wagon.BASE_ARMOR_COST))), 1, UpgradeConfig.MAX_COST_CAP)
		var hp_value: Variant = (loco_data as Dictionary).get("hp")
		if hp_value is int or hp_value is float:
			saved_loco_hp = int(hp_value)
	locomotive_hp = clampi(saved_loco_hp, 1, locomotive_max_hp)
	_refresh_locomotive_bar()
	# Les ressources accumulées sont toujours intégralement conservées,
	# même si elles dépassent la capacité maximale actuelle.
	resources = maxi(0, int(data["resources"]))
	# Le train est restauré à l'arrêt en station.
	clear_priority_target(false)
	if is_instance_valid(ground_ambush_manager):
		ground_ambush_manager.clear_all()
	station_reached = true
	_departing_guard = false
	# Anciennes sauvegardes sans cet indicateur : historique inconnu => non éligible.
	random_campaign_eligible = bool(data.get("random_campaign_eligible", false)) and network.mode == Rules.CAMPAIGN
	chosen_lane = int(data.get("chosen_lane", -1))
	planned_lane = int(data.get("planned_lane", -1))
	if not network.here().links.has(planned_lane):
		planned_lane = -1
	time_left = STATION_TIME
	production_time = float(data.get("production_time",0))


func _unhandled_input(event: InputEvent) -> void:
	if summary_dialog.visible:
		if event.is_action_pressed("ui_cancel"):
			summary_dialog.hide()
		get_viewport().set_input_as_handled()
		return
	# L'écran de game over absorbe toute l'entrée : le menu pause
	# ne doit pas pouvoir s'ouvrir par-dessus.
	if game_over_menu != null and game_over_menu.visible:
		get_viewport().set_input_as_handled()
		return
	var is_primary_press := false
	var press_pos := Vector2.ZERO
	var now_ms := Time.get_ticks_msec()
	if event is InputEventScreenTouch and event.pressed:
		_last_unhandled_touch_msec = now_ms
		is_primary_press = true
		press_pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if now_ms - _last_unhandled_touch_msec >= 220:
			is_primary_press = true
			press_pos = event.position
	if is_primary_press:
		if not station_reached and not ended and (pause_menu == null or not pause_menu.visible) and (map_dialog == null or not map_dialog.visible):
			if power_manager.selected_power_id != "":
				var loco_power_local: Vector2 = locomotive.get_global_transform_with_canvas().affine_inverse() * press_pos
				if Rect2(0, -45, 90, 70).has_point(loco_power_local):
					_try_apply_targeted_power(PowerManager.LOCOMOTIVE_TARGET_ID, null)
					get_viewport().set_input_as_handled()
					return
			else:
				if is_instance_valid(ground_ambush_manager):
					var world_press: Vector2 = get_canvas_transform().affine_inverse() * press_pos
					if world_press.y >= 84.0 and world_press.y <= 650.0 and ground_ambush_manager.try_interact(world_press):
						get_viewport().set_input_as_handled()
						return
				var hit_enemy := _find_enemy_at_screen_pos(press_pos)
				if hit_enemy != null:
					set_priority_target(hit_enemy)
					get_viewport().set_input_as_handled()
					return
		var loco_local: Vector2 = locomotive.get_global_transform_with_canvas().affine_inverse() * press_pos
		var hit_loco := Rect2(0, -45, 90, 70).has_point(loco_local)
		if hit_loco:
			if station_reached:
				if locomotive_selected and convoy_drawer != null and convoy_drawer.is_open:
					_close_convoy_drawer()
				else:
					_open_loco_dialog()
				get_viewport().set_input_as_handled()
				return
		elif station_reached and ((convoy_drawer != null and convoy_drawer.is_open) or (power_drawer != null and power_drawer.is_open)):
			var hit_wagon := false
			for view in wagon_views.values():
				if is_instance_valid(view):
					var w_local: Vector2 = view.get_global_transform_with_canvas().affine_inverse() * press_pos
					if Rect2(0, 0, 110, 76).has_point(w_local):
						hit_wagon = true
						break
			var inside_convoy := convoy_drawer != null and convoy_drawer.is_open and convoy_drawer.get_global_rect().has_point(press_pos)
			var inside_power := power_drawer != null and power_drawer.is_open and power_drawer.get_global_rect().has_point(press_pos)
			var inside_power_bar := power_bar != null and power_bar.get_global_rect().has_point(press_pos)
			if not hit_wagon and not inside_convoy and not inside_power and not inside_power_bar:
				_close_convoy_drawer()
				_close_power_drawer()
	# Raccourcis clavier 1, 2, 3, 4 pour les pouvoirs équipés (hors station et menus).
	if not station_reached and not pause_menu.visible and event is InputEventKey and event.pressed and not event.echo:
		var slot_index := -1
		match event.keycode:
			KEY_1:
				slot_index = 0
			KEY_2:
				slot_index = 1
			KEY_3:
				slot_index = 2
			KEY_4:
				slot_index = 3
		if slot_index >= 0 and slot_index < power_manager.equipped_ids.size():
			_on_power_button_pressed(power_manager.equipped_ids[slot_index])
			get_viewport().set_input_as_handled()
			return
	# Échap annule d'abord un ciblage actif, puis ferme le panneau contextuel ouvert, sinon pause.
	if event.is_action_pressed("ui_cancel"):
		if power_manager.selected_power_id != "":
			power_manager.cancel_targeting()
		elif power_drawer != null and power_drawer.is_open:
			_close_power_drawer()
		elif convoy_drawer != null and convoy_drawer.is_open:
			_close_convoy_drawer()
		elif pause_menu.visible:
			_resume_game()
		else:
			_open_pause_menu()
		get_viewport().set_input_as_handled()


func _open_pause_menu() -> void:
	# Le SceneTree est mis en pause : production, chronomètre et défilement
	# sont complètement suspendus ; seul le menu pause
	# (PROCESS_MODE_WHEN_PAUSED) reste interactif.
	pause_menu.set_save_enabled(station_reached)
	pause_menu.set_survival_info(network.mode == Rules.SURVIVAL, survival_config.active_names(), survival_config.score_multiplier())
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
	if is_instance_valid(ground_ambush_manager):
		ground_ambush_manager.clear_all()
	Engine.time_scale = 1.0
	# Reprend le SceneTree avant de changer de scène,
	# sinon le menu principal resterait en pause.
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/menu.tscn")


func _on_restart_pressed() -> void:
	if not station_reached or ended or _departing_guard:
		return
	if _needs_junction_choice():
		_open_world_map()
		return
	_close_convoy_drawer(true)
	_close_power_drawer(true)
	var warnings: Array[String] = []
	if resources > 0:
		warnings.append("%d ressources non vendues (%d $)." % [resources, roundi(resources * _unit_price())])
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
	_commit_departure()

func _resolve_departure_lane() -> int:
	var links: Array = network.here().links
	if links.is_empty():
		return -1
	if not survival_config.manual_route_disabled() and planned_lane >= 0 and links.has(planned_lane):
		return planned_lane
	if links.size() == 1:
		return int(links[0])
	return int(links[randi() % links.size()])

func _commit_departure() -> void:
	if not station_reached or ended or _departing_guard:
		return
	var lane := _resolve_departure_lane()
	if lane < 0:
		return
	_departing_guard = true
	_select_destination(lane)

func _on_destination_selected(lane: int) -> void:
	if not station_reached or ended or survival_config.manual_route_disabled():
		return
	var links: Array = network.here().links
	if lane < 0:
		planned_lane = -1
		random_line_chosen = true
	elif links.has(lane):
		# Toute sélection manuelle lorsqu'un choix existe invalide définitivement le succès.
		if links.size() > 1:
			random_campaign_eligible = false
		planned_lane = lane
		random_line_chosen = false
	_update_destination_hint()
	if is_instance_valid(restart_button):
		restart_button.text = _departure_name()
	_save_game()


func _on_random_line_selected() -> void:
	if not station_reached or ended or survival_config.manual_route_disabled():
		return
	# Sélectionne le mode « Ligne aléatoire » sans lancer la locomotive (préserve « Au gré des rails »).
	planned_lane = -1
	random_line_chosen = true
	_update_destination_hint()
	if is_instance_valid(restart_button):
		restart_button.text = _departure_name()
	_save_game()

func _request_departure(lane: int) -> void:
	if not station_reached or ended or _departing_guard:
		return
	if network.here().links.has(lane):
		planned_lane = lane
		if network.here().links.size() > 1:
			random_campaign_eligible = false
	_on_restart_pressed()

func _select_destination(lane: int) -> void:
	if not station_reached or ended or not network.here().links.has(lane):
		_departing_guard = false
		return
	chosen_lane = lane
	planned_lane = -1
	random_line_chosen = false
	var next_leg: Dictionary = network.leg_for_id(lane)
	if bool(next_leg.get("boss", false)):
		sound_manager.play_effect("game_effect_variant_3.wav")
	map_dialog.hide()
	_depart_station()

func _depart_station() -> void:
	if not station_reached or not network.here().links.has(chosen_lane):
		return
	leg = network.leg_for_id(chosen_lane)
	if leg.is_empty():
		return
	chosen_route = ROUTES[leg.country]
	boss_defeated = false
	phase = 0
	weather_intensity = Rules.severity(_leg_depth(), difficulty)
	# Le train repart : le chronomètre et les animations repartent de zéro,
	# mais les ressources déjà accumulées sont conservées.
	restart_button.visible = false
	sell_button.visible = false
	_close_convoy_drawer(true)
	_close_power_drawer(true)
	clear_priority_target(false)
	station_crew.silence()
	station_reached = false
	repair_fraction = 0.0
	for wagon in wagons:
		wagon.auto_repair_after = 0.0
	power_manager.cancel_targeting()
	_sync_legacy_overload_vars()
	if is_instance_valid(power_bar):
		power_bar.set_context(false, _unlock_rank(), _is_campaign_run())
	destination = chosen_route
	route_history[str(station_number)] = route_name
	route_history[str(station_number + 1)] = destination
	route_factor = leg.threat
	biome_art.set_region(destination)
	trip_produced = 0
	trip_damage = 0
	trip_kills = 0
	boss_spawned = false
	boss_clock = 0.0
	_refresh_travel_ui()
	_set_train_motion(true)
	arriving_station = false
	station_root.position.x = 0.0
	_sync_station_terrain_parallax()
	_refresh_shop()
	# Les tourelles reprennent le tir pour la durée du trajet
	# (celle de la locomotive et celles montées sur les wagons).
	turret.set_can_shoot(true)
	_set_wagon_turrets_shooting(true)
	weather = leg.weather
	sound_manager.set_weather(weather)
	MusicManager.set_region(destination)
	production_fraction = 0.0
	time_left = leg.duration
	trip_event = leg.event
	event_reward = 0
	event_resources = 0
	passing_convoy.hide()
	event_pending = trip_event != ""
	ambush_first_wave_spawned = false
	ambush_second_wave_spawned = false
	journey_icons.show_effects(weather, trip_event)
	_layout_center_hud()
	trip_duration = time_left
	# Le réseau a déjà appliqué le multiplicateur, la météo et le plafond de survie.
	breakdown_duration = trip_duration - trip_duration / Rules.BREAKDOWN if trip_event == "breakdown" else 0.0
	breakdown_stopped = false
	drone_spawn_timer = 0.0
	displayed_seconds = -1
	if is_instance_valid(ground_ambush_manager):
		var boss_rem := _boss_trigger_remaining() if bool(leg.get("boss", false)) else -1.0
		ground_ambush_manager.start_trip(_leg_depth(), trip_duration, difficulty, _is_survival_run(), bool(leg.get("boss", false)), trip_event, boss_rem)
	_update_timer()


func _convoy_tail_center_x() -> float:
	var min_x := locomotive.position.x + 45.0
	for view in wagon_views.values():
		if is_instance_valid(view):
			min_x = minf(min_x, view.position.x + 55.0)
	return min_x


func _on_ground_ambush_explosion(barrel_world_pos: Vector2, raw_damage: int, blast_radius: float, _caused_by_player: bool) -> void:
	if ended or station_reached:
		return
	if is_instance_valid(combat_fx):
		# Effet purement visuel (la partie audio est exclue pour cette mécanique).
		combat_fx.call("explosion", barrel_world_pos + Vector2(0.0, -24.0), 1.35, "")

	var any_wagon_hit := false
	var loco_destroyed := false

	# 1. Wagons dans le rayon d'explosion (référentiel gameplay unifié en X).
	for wagon in wagons:
		if wagon.is_destroyed():
			continue
		var view: WagonView = wagon_views.get(wagon.id)
		if not is_instance_valid(view):
			continue
		var wx := view.global_position.x + 55.0
		var dist := absf(wx - barrel_world_pos.x)
		if dist > blast_radius:
			continue
		any_wagon_hit = true
		var falloff := lerpf(1.0, GroundAmbushConfig.EDGE_DAMAGE_FALLOFF, clampf(dist / maxf(1.0, blast_radius), 0.0, 1.0))
		var armor_factor := 1.0 - (0.0 if (_weather_active(wx) == "thunderstorm" or survival_config.armor_disabled()) else wagon.armor_reduction())
		var fort_factor := power_manager.get_damage_taken_multiplier(wagon.id)
		var dmg := maxi(1, int(roundf(float(raw_damage) * falloff * armor_factor * fort_factor)))
		stats.data.received += mini(wagon.hp, dmg)
		stats.data.lost += int(wagon.hp > 0 and dmg >= wagon.hp)
		trip_damage += mini(wagon.hp, dmg)
		wagon.hp = maxi(0, wagon.hp - dmg)
		wagon.auto_repair_after = stats.data.sim + Rules.REPAIR_DELAY
		view.refresh()
		_flash(view)
		if is_instance_valid(combat_fx):
			combat_fx.call("impact", view.to_global(Vector2(55, 26)), 1, true, false)
		if wagon.is_destroyed():
			if is_instance_valid(combat_fx):
				combat_fx.call("explosion", view.to_global(Vector2(55, 26)), 1.4, "")
			power_manager.on_target_destroyed(wagon.id)
			_validate_active_targeting()
			if selected_wagon == wagon:
				_close_convoy_drawer(true)

	# 2. Locomotive dans le rayon d'explosion.
	var loco_x := locomotive.global_position.x + 45.0
	var loco_dist := absf(loco_x - barrel_world_pos.x)
	if loco_dist <= blast_radius:
		var falloff := lerpf(1.0, GroundAmbushConfig.EDGE_DAMAGE_FALLOFF, clampf(loco_dist / maxf(1.0, blast_radius), 0.0, 1.0))
		var loco_armor := 1.0 - (0.0 if (_weather_active(loco_x) == "thunderstorm" or survival_config.armor_disabled()) else locomotive_armor_reduction())
		var loco_fort := power_manager.get_damage_taken_multiplier(PowerManager.LOCOMOTIVE_TARGET_ID)
		var max_single := maxi(1, roundi(float(locomotive_max_hp) * GroundAmbushConfig.MAX_LOCO_HP_FRACTION))
		var loco_dmg := mini(max_single, maxi(1, int(roundf(float(raw_damage) * falloff * loco_armor * loco_fort))))
		stats.data.received += mini(locomotive_hp, loco_dmg)
		trip_damage += mini(locomotive_hp, loco_dmg)
		locomotive_hp = maxi(0, locomotive_hp - loco_dmg)
		_refresh_locomotive_bar()
		_flash(locomotive)
		if is_instance_valid(combat_fx):
			combat_fx.call("impact", locomotive.global_position + Vector2(44, -8), 1, true, false)
		if locomotive_hp <= 0:
			loco_destroyed = true

	if any_wagon_hit:
		_set_wagon_turrets_shooting(not station_reached)
		_update_counter()
	if loco_destroyed:
		_last_hit_cause = "Détruit par une embuscade explosive"
		if is_instance_valid(combat_fx):
			combat_fx.call("explosion", locomotive.global_position + Vector2(44, 0), 2.0, "")
		_game_over()

func _update_ambush(remaining: float) -> void:
	if not ambush_first_wave_spawned and remaining <= trip_duration * 0.65:
		ambush_first_wave_spawned = true
		drone_spawn_timer = 0.0
		_spawn_wave()

	if not ambush_second_wave_spawned and remaining <= trip_duration * 0.30:
		ambush_second_wave_spawned = true
		drone_spawn_timer = 0.0
		event_pending = false
		_spawn_wave()

func _spawn_interval() -> float:
	var depth := _leg_depth()
	var interval := Rules.interval(depth, difficulty, route_factor) * survival_config.spawn_interval_mult()
	if _is_survival_run():
		interval *= Rules.survival_spacing(depth, leg.boss)
	return interval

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
		button.pressed.connect(_buy_turret_upgrade.bind(category))
		turret_buttons.append(button)
	_setup_second_turret_ui()
	_setup_trade()
	_setup_loco_dialog()
	wagon_panel.add_theme_constant_override("separation", 7)
	wagon_panel.move_child(wagon_repair_button, 1)
	wagon_panel.move_child(weapon_button, -1)
	UI.button(weapon_button, UI.icon(8), 24)
	for child in wagon_panel.get_children():
		if child is Button:
			child.custom_minimum_size.y = 30
	_refresh_shop()

func _wagon_price() -> int:
	var base := Rules.SURVIVAL_WAGON_PRICE if _is_survival_run() else Rules.WAGON_PRICE
	return _price(ceili(base * pow(Rules.WAGON_GROWTH, wagons.size() - 2)), "purchase")

func _wagon_unlock() -> int:
	return 3 + (wagons.size() - 2) * 3

func _max_wagons() -> int:
	return maxi(wagons.size(), survival_config.max_wagons())

func _station_repair_available() -> bool:
	return station_reached and not survival_config.station_repair_disabled()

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
	var u_rank := _unlock_rank()
	if u_rank < _wagon_unlock():
		shop_button.text = "Wagon : %s" % CampaignProgress.unlock_requirement_label(_wagon_unlock(), _is_campaign_run(), u_rank)
	shop_button.disabled = u_rank < _wagon_unlock() or money < _wagon_price() or wagons.size() >= _max_wagons()
	loco_repair_button.visible = false
	loco_repair_button.text = "Réparer locomotive (%d/%d PV)" % [locomotive_hp, locomotive_max_hp]
	loco_repair_button.disabled = (not _station_repair_available()) or locomotive_hp >= locomotive_max_hp or money < _price(Rules.REPAIR, "repair")
	station_buttons[0].available = _service_available("shop") and not shop_button.disabled
	station_buttons[1].available = _service_available("garage") and _garage_has_action()
	station_buttons[2].available = _service_available("trade") and resources > 0

func _garage_has_action() -> bool:
	if not loco_repair_button.disabled:
		return true
	var survival := _is_survival_run()
	if (survival or locomotive_hp_upgrades < UpgradeConfig.LOCO_HP_CAP) and money >= _price(locomotive_resistance_cost):
		return true
	if can_upgrade_loco_armor() and money >= _price(locomotive_armor_cost):
		return true
	for category in ["damage", "rate", "range"]:
		if loco_stats.can_upgrade(category, survival):
			var cost := _price(loco_stats.cost_of(category))
			if cost > 0 and money >= cost:
				return true
	for k in TurretStats.PRICES.size():
		if k != loco_stats.kind and _unlock_rank() >= TurretStats.UNLOCKS[k] and money >= _price(TurretStats.PRICES[k]):
			return true
	return false

func _open_shop() -> void:
	if not station_reached or not _service_available("shop"):
		return
	_close_power_drawer(true)
	var reason := ""
	var u_rank := _unlock_rank()
	if wagons.size() >= _max_wagons():
		reason = "Convoi complet (%d/%d)" % [wagons.size(), _max_wagons()]
	elif u_rank < _wagon_unlock():
		reason = CampaignProgress.unlock_requirement_label(_wagon_unlock(), _is_campaign_run(), u_rank)
	elif money < _wagon_price():
		reason = "Il manque %d $" % (_wagon_price() - money)
	shop_status.text = "WAGONS   %d / %d      •      %d $ par wagon\n%s" % [wagons.size(), _max_wagons(), _wagon_price(), reason if reason != "" else "Choisissez un wagon pour l’acheter"]
	for item in shop_dialog.find_children("*", "Button", true, false):
		if item.get_parent() is GridContainer:
			item.disabled = not reason.is_empty()
	shop_dialog.popup_centered()

func _buy_wagon(kind: String) -> void:
	if not station_reached or money < _wagon_price() or _unlock_rank() < _wagon_unlock() or wagons.size() >= _max_wagons():
		return
	_spend(_wagon_price())
	var wagon := Wagon.new()
	wagon.id = "wagon_%d" % (wagons.size() + 1)
	wagon.type = kind
	if kind == Wagon.TYPE_STORAGE:
		wagon.upgrade_cost = Wagon.BASE_STORAGE_UPGRADE_COST
	elif kind == "raffinage":
		wagon.upgrade_cost = Wagon.BASE_REFINING_UPGRADE_COST
	else:
		wagon.upgrade_cost = Wagon.BASE_PRODUCTION_UPGRADE_COST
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
	if not station_reached or not _service_available("garage") or not _station_repair_available():
		return
	var amount := mini(locomotive_max_hp - locomotive_hp, int(money / _price(Rules.REPAIR, "repair")))
	_spend(amount * _price(Rules.REPAIR, "repair"))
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
			var cost := _price(selected_wagon.turret_stats.cost_of(categories[i]))
			button.text = "%s — %d $" % [labels[i], cost]
			button.disabled = money < cost

func _buy_turret_upgrade(category: String) -> void:
	if not station_reached or selected_wagon == null or selected_wagon.turret_stats == null:
		return
	var stats := selected_wagon.turret_stats
	var is_surv := _is_survival_run()
	if not stats.can_upgrade(category, is_surv):
		return
	var cost := _price(stats.cost_of(category))
	if cost <= 0 or money < cost:
		return
	_spend(cost, true)
	var res := stats.buy(category, is_surv)
	var label := str({"damage": "Dégâts T1", "rate": "Cadence T1", "range": "Portée T1"}.get(category, category))
	_play_upgrade_feedback("wagon_t1_" + category, int(res.get("new_level", 0)), UpgradeConfig.turret_cap(category), res, label)
	var view: WagonView = wagon_views.get(selected_wagon.id)
	for child in view.get_children():
		if child is Turret and int(child.get_meta("slot", 1)) == 1:
			child.apply_stats(stats)
	_update_money()
	_refresh_wagon_panel()
	_save_game()


func _setup_panel_shell() -> void:
	panel_shell = UpgradeDialog.new()
	add_child(panel_shell)
	panel_shell.confirmed.connect(_on_wagon_close_pressed)
	panel_shell.canceled.connect(_on_wagon_close_pressed)
	wagon_panel.reparent(panel_shell.actions, false)
	wagon_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wagon_stats_label.add_theme_color_override("font_color", UI.PAPER)
	wagon_stats_label.add_theme_font_size_override("font_size", 15)
	wagon_stats_label.add_theme_stylebox_override("normal", UI.plate(Color("183538"), Color("385458"), 8))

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
	station_root.add_child(preload("res://world/station_atmosphere.gd").new(station_facade))
	station_sign = PlatformSign.new()
	station_sign.position = STATION_SIGN_REST - station_root.position
	station_root.add_child(station_sign)
	_make_building("ATELIER", _open_shop)
	_make_building("GARAGE", _open_loco_dialog)
	_make_building("COMPTOIR", _open_trade)


func _sync_station_terrain_parallax() -> void:
	# Compense la vitesse du conteneur gare (1.00) pour solidariser pancarte et PNJ
	# avec le deuxième plan du décor (Terrain, vitesse 0.68) lors des départs/arrivées.
	var offset_x := (STATION_TERRAIN_SPEED - 1.0) * station_root.position.x
	if is_instance_valid(station_sign):
		station_sign.position.x = STATION_SIGN_REST.x + offset_x
	if is_instance_valid(station_crew):
		station_crew.position.x = STATION_CREW_REST_X + offset_x

func _make_building(title: String, action: Callable) -> void:
	var building := StationPlate.new(station_buttons.size(), title)
	station_root.add_child(building)
	station_buttons.append(building)
	building.pressed.connect(action)

func _setup_loco_dialog() -> void:
	loco_dialog = UpgradeDialog.new()
	add_child(loco_dialog)
	loco_dialog.heading.text = "Locomotive"
	loco_dialog.preview.texture = UI.wagon("locomotive")
	var box := loco_dialog.actions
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
	for action in box.get_children():
		action.custom_minimum_size.y = 42
	armory.pressed.connect(func():
		loco_dialog.hide()
		_open_weapon_shop(null, 1))

func _open_loco_dialog() -> void:
	if not station_reached or not _service_available("garage"):
		return
	_close_power_drawer(true)
	selected_wagon = null
	locomotive_selected = true
	_refresh_selection_highlights()
	_refresh_loco_upgrades()
	if convoy_drawer != null:
		_refresh_convoy_drawer_loco()
	else:
		loco_dialog.present()

func _refresh_loco_upgrades() -> void:
	if loco_dialog != null:
		loco_dialog.balance.text = "%d $" % money
		loco_dialog.detail.text = TurretStats.NAMES[loco_stats.kind]
	if loco_resistance_button != null:
		loco_resistance_button.text = "Renforcer (+%d PV) — %d $" % [Wagon.RESISTANCE_HP_PER_LEVEL, _price(locomotive_resistance_cost)]
		loco_resistance_button.disabled = not station_reached or not _service_available("garage") or money < _price(locomotive_resistance_cost)
	if loco_panel_repair != null:
		var missing := locomotive_max_hp - locomotive_hp
		var amount := mini(missing, int(money / _price(Rules.REPAIR, "repair")))
		loco_panel_repair.text = "PV %d/%d — Réparer %d PV : %d $" % [locomotive_hp, locomotive_max_hp, amount, amount * _price(Rules.REPAIR, "repair")]
		if missing == 0:
			loco_panel_repair.text = "Locomotive intacte — %d PV" % locomotive_max_hp
		loco_panel_repair.disabled = amount <= 0 or not _service_available("garage")
	var categories := ["damage", "rate", "range"]
	var labels := ["Dégâts : %d" % loco_stats.damage(), "Cadence : %.2f/s" % loco_stats.shots_per_sec(), "Portée : %.0f px" % loco_stats.target_range()]
	for i in range(loco_upgrade_buttons.size()):
		var cost := _price(loco_stats.cost_of(categories[i]))
		loco_upgrade_buttons[i].text = "%s — améliorer : %d $" % [labels[i], cost]
		loco_upgrade_buttons[i].disabled = money < cost
	if locomotive_selected and convoy_drawer != null and convoy_drawer.is_open:
		_refresh_convoy_drawer_loco()

func locomotive_armor_reduction() -> float:
	if survival_config.armor_disabled():
		return 0.0
	return minf(float(locomotive_armor_level - 1) * Wagon.ARMOR_REDUCTION_PER_LEVEL, UpgradeConfig.MAX_LOCO_ARMOR_REDUCTION)

func can_upgrade_loco_armor() -> bool:
	if survival_config.armor_disabled():
		return false
	return locomotive_armor_upgrades < UpgradeConfig.LOCO_ARMOR_CAP and locomotive_armor_level < Wagon.MAX_ARMOR_LEVEL and locomotive_armor_reduction() < UpgradeConfig.MAX_LOCO_ARMOR_REDUCTION - 0.0005

func _buy_loco_armor() -> void:
	if not station_reached or not _service_available("garage") or survival_config.armor_disabled() or not can_upgrade_loco_armor():
		return
	var cost := _price(locomotive_armor_cost)
	if money < cost:
		return
	_spend(cost, true)
	locomotive_armor_upgrades += 1
	locomotive_armor_level = mini(Wagon.MAX_ARMOR_LEVEL, locomotive_armor_level + 1)
	locomotive_armor_cost = clampi(ceili(float(locomotive_armor_cost) * Wagon.UPGRADE_COST_MULTIPLIER), 1, UpgradeConfig.MAX_COST_CAP)
	if loco_art != null:
		loco_art.armor_level = locomotive_armor_level
		loco_art.queue_redraw()
	_play_upgrade_feedback("loco_armor", locomotive_armor_upgrades, UpgradeConfig.LOCO_ARMOR_CAP, {"hit_max": not can_upgrade_loco_armor(), "tier_up": false, "new_tier": 0}, "Blindage locomotive")
	_update_money()
	_save_game()

func _buy_loco_resistance() -> void:
	var is_surv := _is_survival_run()
	if not station_reached or not _service_available("garage"):
		return
	if not is_surv and locomotive_hp_upgrades >= UpgradeConfig.LOCO_HP_CAP:
		return
	if money < _price(locomotive_resistance_cost):
		return
	_spend(_price(locomotive_resistance_cost), true)
	var prev_tier := UpgradeConfig.tier_index(locomotive_hp_upgrades, UpgradeConfig.LOCO_HP_CAP, is_surv)
	var gain := UpgradeConfig.hp_step(prev_tier if is_surv else 0)
	locomotive_hp_upgrades += 1
	locomotive_max_hp += gain
	if not survival_config.station_repair_disabled():
		locomotive_hp += gain
	locomotive_resistance_cost = UpgradeConfig.next_cost(locomotive_resistance_cost, locomotive_hp_upgrades, UpgradeConfig.LOCO_HP_CAP, is_surv)
	var new_tier := UpgradeConfig.tier_index(locomotive_hp_upgrades, UpgradeConfig.LOCO_HP_CAP, is_surv)
	_play_upgrade_feedback("loco_hp", locomotive_hp_upgrades, UpgradeConfig.LOCO_HP_CAP, {"hit_max": (not is_surv) and locomotive_hp_upgrades >= UpgradeConfig.LOCO_HP_CAP, "tier_up": is_surv and new_tier > prev_tier, "new_tier": new_tier}, "PV locomotive")
	_refresh_locomotive_bar()
	_update_money()
	_save_game()

func _buy_loco_upgrade(category: String) -> void:
	var is_surv := _is_survival_run()
	if not station_reached or not loco_stats.can_upgrade(category, is_surv):
		return
	var cost := _price(loco_stats.cost_of(category))
	if cost <= 0 or money < cost:
		return
	_spend(cost, true)
	var res := loco_stats.buy(category, is_surv)
	var label := str({"damage": "Dégâts locomotive", "rate": "Cadence locomotive", "range": "Portée locomotive"}.get(category, category))
	_play_upgrade_feedback("loco_turret_" + category, int(res.get("new_level", 0)), UpgradeConfig.turret_cap(category), res, label)
	turret.apply_stats(loco_stats)
	_update_money()
	_save_game()


func _set_train_motion(value: bool) -> void:
	_set_rolling(value)
	if not value:
		weather = ""
		sound_manager.set_weather("")
		MusicManager.set_region("")
	if value:
		sound_manager.play_effect("departure_crossing_bell.wav")
		sound_manager.play_effect("departure_locomotive.wav")

func _set_rolling(value: bool) -> void:
	sound_manager.set_moving(value)
	loco_art.moving = value
	loco_art.queue_redraw()
	for view in wagon_views.values():
		if is_instance_valid(view) and view.art != null:
			view.art.moving = value
			view.art.queue_redraw()


func _service_available(_service: String) -> bool:
	return station_reached

func _price(base: int, category := "defense") -> int:
	var rates: Dictionary = Rules.SERVICES[network.here().kind]
	return roundi(base * float(rates.get(category, rates.get("all", 1.0))) * survival_config.price_mult())

func total_refining_bonus() -> float:
	var bonuses: Array[float] = []
	for wagon in wagons:
		if wagon.type == "raffinage" and not wagon.is_destroyed():
			bonuses.append(wagon.refining_bonus_at(wagon.effective_role_upgrades()))
	bonuses.sort()
	bonuses.reverse()
	var total := 0.0
	for i in bonuses.size():
		total += bonuses[i] * UpgradeConfig.refining_stack_weight(i)
	return total

func _unit_price() -> float:
	var unit := float(RESOURCE_PRICE) + total_refining_bonus()
	return unit * float(network.here().sale) * survival_config.sale_mult()

func _spend(cost: int, upgrade := false) -> void:
	money -= cost
	stats.data.spent += cost
	stats.data.upgrades += int(upgrade)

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
	station_sign.set_destination(number, _route_display(name), name)
	for button in station_buttons:
		button.disabled = not station_reached

func _setup_travel_ui() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(24, 55)
	panel.size = Vector2(390, 120)
	add_child(panel)
	region_label = Label.new()
	panel.add_child(region_label)
	travel_info = Label.new()
	panel.add_child(travel_info)
	speed_choice = SpeedSelector.new()
	speed_choice.position = Vector2(954, 658)
	speed_choice.size = Vector2(300, 54)
	add_child(speed_choice)
	speed_choice.speed_selected.connect(func(speed: int):
		if is_equal_approx(Engine.time_scale, float(speed)):
			return
		Engine.time_scale = float(speed)
		if is_instance_valid(sound_manager):
			sound_manager.play_speed_click(speed))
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
	if station_reached:
		journey_icons.clear()
	region_label.visible = station_reached
	region_label.text = "Pays : " + _route_display(route_name) if station_reached else "Destination : " + _route_display(destination)
	travel_info.visible = station_reached
	if is_instance_valid(power_bar):
		power_bar.set_context(station_reached, _unlock_rank(), _is_campaign_run())
	speed_choice.visible = not station_reached
	if is_instance_valid(hud_top):
		var top_height := 132.0 if station_reached else 84.0
		hud_top.size.y = top_height
		hud_top_line.position.y = top_height - 2.0
	_layout_center_hud()
	if is_instance_valid(destination_hint_button):
		destination_hint_button.visible = station_reached
		_update_destination_hint()
	if station_reached:
		timer_label.tooltip_text = _warning()
		_update_travel_info()

func _update_travel_info() -> void:
	var kind: int = network.here().kind
	region_label.text = "%s   •   Gare %s" % [_route_display(route_name), Rules.KINDS[kind].to_lower()]
	if _is_survival_run():
		travel_info.text = "%s   •   %s\n%s" % [network.mode, _warning(), map_content.service_text(kind)]
	else:
		travel_info.text = "%s   •   %s   •   %s\n%s" % [network.mode, Rules.LEVELS[difficulty], _warning(), map_content.service_text(kind)]

func _update_destination_hint() -> void:
	if not is_instance_valid(destination_hint_button):
		return
	var links: Array = network.here().links
	if survival_config.manual_route_disabled():
		if network.is_at_junction():
			destination_hint_button.text = "Ligne aléatoire (handicap)"
			destination_hint_button.add_theme_color_override("font_color", UI.GOLD)
		elif network.next_is_boss() and not links.is_empty():
			var bn: Dictionary = network.leg_for_id(int(links[0]))
			var bname: String = Rules.BOSS_NAMES[Rules.boss_for(bn, station_number)]
			destination_hint_button.text = "Boss · %s · %s" % [bname, _route_display(Rules.COUNTRIES[int(bn.country)])]
			destination_hint_button.add_theme_color_override("font_color", Color("ffb38e"))
		elif not links.is_empty():
			var nn: Dictionary = network.leg_for_id(int(links[0]))
			destination_hint_button.text = "%s (%d/%d) · %s" % [str(nn.get("line_name", "Ligne")), int(nn.get("line_step", 1)), int(nn.get("line_len", 3)), _route_display(Rules.COUNTRIES[int(nn.country)])]
			destination_hint_button.add_theme_color_override("font_color", Color("dce7e4"))
		else:
			destination_hint_button.text = "Ligne aléatoire (handicap)"
			destination_hint_button.add_theme_color_override("font_color", UI.GOLD)
	elif _needs_junction_choice():
		destination_hint_button.text = "Carrefour · %d lignes disponibles" % links.size()
		destination_hint_button.add_theme_color_override("font_color", UI.GOLD)
	elif network.is_at_junction() and random_line_chosen:
		destination_hint_button.text = "Ligne aléatoire (%d choix)" % links.size()
		destination_hint_button.add_theme_color_override("font_color", UI.GOLD)
	elif network.is_at_junction() and planned_lane >= 0 and links.has(planned_lane):
		var next_node: Dictionary = network.leg_for_id(planned_lane)
		destination_hint_button.text = "%s (1/%d) · %s" % [str(next_node.get("line_name", "Ligne")), int(next_node.get("line_len", 3)), _route_display(Rules.COUNTRIES[int(next_node.country)])]
		destination_hint_button.add_theme_color_override("font_color", UI.GOLD)
	elif network.next_is_boss() and not links.is_empty():
		var b_node: Dictionary = network.leg_for_id(int(links[0]))
		var b_name: String = Rules.BOSS_NAMES[Rules.boss_for(b_node, station_number)]
		destination_hint_button.text = "Boss · %s · %s" % [b_name, _route_display(Rules.COUNTRIES[int(b_node.country)])]
		destination_hint_button.add_theme_color_override("font_color", Color("ffb38e"))
	elif not links.is_empty():
		var step_node: Dictionary = network.leg_for_id(int(links[0]))
		destination_hint_button.text = "%s (%d/%d) · %s" % [str(step_node.get("line_name", "Ligne")), int(step_node.get("line_step", 1)), int(step_node.get("line_len", 3)), _route_display(Rules.COUNTRIES[int(step_node.country)])]
		destination_hint_button.add_theme_color_override("font_color", Color("dce7e4"))
	else:
		destination_hint_button.text = "Destination"
		destination_hint_button.add_theme_color_override("font_color", Color("dce7e4"))

func _on_drone_defeated(drone: Drone = null) -> void:
	trip_kills += 1
	total_kills += 1
	Achievements.record({}, {"kills": 1})
	if drone != null and not drone.is_boss and not drone.score_exempt and _is_survival_run() and not ended and not station_reached:
		survival_enemy_kills += 1
		survival_enemy_points += SurvivalScoreConfig.enemy_points(drone.enemy_type)
		_update_survival_score_hud()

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
	var amount := 0.0
	for wagon in wagons:
		if wagon.type == "reparation" and not wagon.is_destroyed():
			amount += wagon.repair_rate_at(wagon.effective_role_upgrades()) * power_manager.get_repair_rate_multiplier(wagon.id)
	# Conserver les fractions de PV, sans mettre de soins entiers en réserve.
	repair_fraction = snappedf(repair_fraction + amount, 0.000001)
	var heal := floori(repair_fraction)
	repair_fraction -= heal
	if heal <= 0:
		return
	# Le wagon de réparation ne soigne jamais la locomotive ni un wagon détruit (0 PV).
	for wagon in wagons:
		if wagon.hp > 0 and wagon.hp < wagon.max_hp and stats.data.sim >= wagon.auto_repair_after:
			wagon.hp = mini(wagon.max_hp, wagon.hp + heal)
			if wagon_views.has(wagon.id):
				wagon_views[wagon.id].refresh()
			break

func is_in_tunnel(world_x: float = NAN) -> bool:
	if station_reached or trip_event != "tunnel" or tunnel == null or not tunnel.visible:
		return false
	var x := (locomotive.global_position.x + 45.0) if is_nan(world_x) else world_x
	return tunnel.is_point_inside(x)

func _weather_active(world_x: float = NAN) -> String:
	return "" if is_in_tunnel(world_x) else weather

func turret_range_factor(world_x: float = NAN) -> float:
	var active_weather := _weather_active(world_x)
	return 1.0 - weather_intensity * (Rules.SAND_LOSS if active_weather == "sandstorm" else (Rules.RAIN_LOSS if active_weather == "rain" else 0.0))

func turret_rate_factor(t: Turret) -> float:
	var owner_id := PowerManager.LOCOMOTIVE_TARGET_ID if t.get_parent() == locomotive else ""
	var index := -1
	for i in range(wagons.size()):
		if wagon_views.get(wagons[i].id) == t.get_parent():
			index = i
			owner_id = wagons[i].id
			break
	var power_mult := power_manager.get_turret_rate_multiplier(owner_id)
	if trip_event == "static" and not station_reached:
		return power_mult
	var bonus := 0.0
	if index >= 0:
		for i in range(wagons.size()):
			if absi(i - index) == 1 and wagons[i].type == "energie" and not wagons[i].is_destroyed():
				bonus += (wagons[i].energy_bonus_pct_at(wagons[i].effective_role_upgrades()) / 100.0) * power_manager.get_energy_bonus_multiplier(wagons[i].id)
	return (1.0 + bonus) * power_mult


func _setup_tooltips() -> void:
	var hints := {
		counter: "Ressources stockées / capacité totale. Production uniquement en trajet.",
		money_counter: "Argent disponible pour les achats et réparations en station.",
		timer_label: "Station actuelle ou progression du trajet.",
		restart_button: "Quitter la zone sûre et commencer le prochain trajet.",
		sell_button: "Vendre les ressources stockées au comptoir.",
		shop_button: "Acheter un nouveau wagon lorsque le convoi peut être agrandi.",
		loco_repair_button: "Réparer la locomotive au tarif de la gare.",
		wagon_resistance_button: "Augmente les PV maximum de 25.",
		wagon_armor_button: "Réduit les dégâts reçus de 10 points de pourcentage par niveau, jusqu'à 50 %.",
		wagon_turret_button: "Installer une mitrailleuse automatique sur ce wagon.",
		wagon_repair_button: "Réparer le wagon au tarif de la gare, même partiellement.",
		loco_panel_repair: "Réparer la locomotive au tarif de la gare.",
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
	for button in [restart_button, sell_button, shop_button, loco_repair_button]:
		button.add_theme_font_size_override("font_size", 13)
	for child in wagon_panel.get_children():
		if child is Button:
			child.add_theme_font_size_override("font_size", 16)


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
	_hud_icon(hud_top, 2, 1196, 12, 56)
	_hud_icon(footer, 6, 484, 15, 40)
	for x in [370, 908]:
		_hud_backdrop(Rect2(x, 15, 1, 52), Color("537073"))
	for label in [counter, timer_label, money_counter]:
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", UI.PAPER)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	counter.position = Vector2(92, 15)
	counter.size = Vector2(270, 50)
	timer_label.position = Vector2(384, 8)
	timer_label.size = Vector2(512, 33)
	trip_progress_bar = TripProgressBar.new()
	hud_top.add_child(trip_progress_bar)
	money_counter.position = Vector2(922, 14)
	money_counter.size = Vector2(256, 50)
	money_counter.add_theme_color_override("font_color", UI.GOLD)
	
	survival_score_label = Label.new()
	survival_score_label.position = Vector2(922, 54)
	survival_score_label.size = Vector2(262, 22)
	survival_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	survival_score_label.add_theme_font_size_override("font_size", 12)
	survival_score_label.add_theme_color_override("font_color", Color("d8ebe7"))
	hud_top.add_child(survival_score_label)
	_update_survival_score_hud()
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
	convoy_status.position = Vector2(532, 0)
	convoy_status.size = Vector2(412, 70)
	convoy_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	convoy_status.add_theme_color_override("font_color", UI.PAPER)
	footer.add_child(convoy_status)
	_refresh_convoy_status()
	restart_button.position = Vector2(954, 662)
	restart_button.size = Vector2(300, 46)
	restart_button.add_theme_font_size_override("font_size", 17)
	move_child(restart_button, -1)
	speed_choice.position = Vector2(954, 658)
	speed_choice.size = Vector2(300, 54)
	move_child(speed_choice, -1)
	UI.button(restart_button, UI.icon(5), 36, true)
	move_child(panel, -1)
	add_child(journey_icons)
	for b in wagon_panel.get_children():
		if b is Button:
			b.custom_minimum_size.y = 34
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			UI.button(b)
	UI.button(wagon_upgrade_button, UI.icon(7), 24, true)
	UI.button(wagon_repair_button, UI.icon(4), 24)
	UI.button(wagon_armor_button, UI.icon(6), 24)
	UI.button(wagon_resistance_button, UI.icon(6), 24)
	for b in turret_buttons + second_turret_buttons:
		UI.button(b, UI.icon(7), 24)
	for b in [wagon_turret_button, second_install]:
		UI.button(b, UI.icon(8), 24, true)


func _refresh_convoy_status() -> void:
	if convoy_status != null:
		convoy_status.text = "Locomotive   %d / %d PV      •      %d / %d wagons" % [locomotive_hp, locomotive_max_hp, wagons.size(), _max_wagons()]

var trade_ledger: Control

func _setup_trade() -> void:
	trade_dialog = ConfirmationDialog.new()
	trade_dialog.title = "Comptoir commercial"
	trade_dialog.get_ok_button().text = "Vendre toutes les ressources"
	trade_dialog.get_cancel_button().text = "Fermer"
	trade_dialog.confirmed.connect(_on_sell_pressed)
	add_child(trade_dialog)
	UI.window(trade_dialog)
	trade_dialog.get_ok_button().custom_minimum_size = Vector2(236, 42)
	trade_dialog.get_cancel_button().custom_minimum_size = Vector2(142, 42)
	UI.button(trade_dialog.get_ok_button(), UI.icon(2), 24, true)
	trade_ledger = preload("res://game/trade_ledger.gd").new()
	trade_dialog.add_child(trade_ledger)

func _open_trade() -> void:
	if not station_reached or not _service_available("trade"):
		return
	_close_power_drawer(true)
	var bonus := total_refining_bonus()
	var production := total_production() * survival_config.production_mult()
	var cap := total_storage()
	trade_ledger.call("update_data", resources, cap, production, RESOURCE_PRICE, bonus, float(network.here().sale), _unit_price())
	trade_dialog.get_ok_button().disabled = resources <= 0
	trade_dialog.reset_size()
	trade_dialog.popup_centered()

func _setup_second_turret_ui() -> void:
	second_install = Button.new()
	wagon_panel.add_child(second_install)
	second_install.pressed.connect(_install_second_turret)
	for category in ["damage", "rate", "range"]:
		var button := Button.new()
		wagon_panel.add_child(button)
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
			var cost := _price(stats.cost_of(categories[i]))
			button.text = "T2 — %s : %d $" % [labels[i], cost]
			button.disabled = money < cost

func _install_second_turret() -> void:
	if station_reached and selected_wagon != null and selected_wagon.type == "defense":
		_open_weapon_shop(selected_wagon, 2)

func _buy_second_upgrade(category: String) -> void:
	if not station_reached or selected_wagon == null or selected_wagon.second_turret_stats == null:
		return
	var stats := selected_wagon.second_turret_stats
	var is_surv := _is_survival_run()
	if not stats.can_upgrade(category, is_surv):
		return
	var cost := _price(stats.cost_of(category))
	if cost <= 0 or money < cost:
		return
	_spend(cost, true)
	var res := stats.buy(category, is_surv)
	var label := str({"damage": "Dégâts T2", "rate": "Cadence T2", "range": "Portée T2"}.get(category, category))
	_play_upgrade_feedback("wagon_t2_" + category, int(res.get("new_level", 0)), UpgradeConfig.turret_cap(category), res, label)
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
	boss_label.position = Vector2(390, 90)
	boss_label.size = Vector2(500, 24)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.add_theme_color_override("font_color", Color("ffcfb0"))
	boss_label.add_theme_color_override("font_outline_color", Color("20282e"))
	boss_label.add_theme_constant_override("outline_size", 6)
	add_child(boss_label)
	boss_panel = ProgressBar.new()
	boss_panel.position = Vector2(390, 115)
	boss_panel.size = Vector2(500, 20)
	boss_panel.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("b34f45")
	boss_panel.add_theme_stylebox_override("fill", fill)
	add_child(boss_panel)
	salvo_label = Label.new()
	salvo_label.position = Vector2(0, 25)
	salvo_label.size = Vector2(500, 28)
	salvo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	salvo_label.add_theme_font_size_override("font_size", 20)
	salvo_label.add_theme_color_override("font_outline_color", Color("121c23"))
	salvo_label.add_theme_constant_override("outline_size", 8)
	boss_panel.add_child(salvo_label)
	boss_label.hide()
	boss_panel.hide()

func _spawn_boss() -> void:
	boss_spawned = true
	var depth := _leg_depth()
	boss_kind = Rules.boss_for(leg, depth)
	boss_clock = 0.0
	boss = DRONE_SCENE.instantiate() as Drone
	var center := Vector2(SCREEN_W * 0.5, 235.0)
	boss.position = Vector2(SCREEN_W + (160.0 if leg.final else (115.0 if boss_kind in [Rules.BASTION, Rules.TRACKER] else 80.0)), center.y)
	enemies.add_child(boss)
	var power := Rules.survival_enemy(depth, route_factor, true) if _is_survival_run() else Rules.enemy(depth, difficulty, route_factor, true, leg.final)
	var b_hp := maxi(1, roundi(float(power.x) * (survival_config.enemy_boss_hp_mult() if _is_survival_run() else 1.0)))
	var b_dmg := maxi(1, roundi(float(power.y) * survival_config.enemy_damage_mult()))
	boss.configure_difficulty(b_hp, b_dmg)
	boss.configure_boss(boss_kind)
	boss.enter_arena(enemies.to_global(center))
	boss.damaged.connect(stats.hit)
	boss.hit_dealt.connect(_boss_hit)
	boss.defeated.connect(_boss_defeated)
	boss.fly_to(_random_train_target())
	boss_panel.max_value = boss.max_hp
	boss_panel.value = boss.hp
	boss_panel.show()
	boss_label.show()
	sound_manager.play_effect("departure_crossing_bell.wav")
	MusicManager.set_region("boss")

func _update_boss(delta: float) -> void:
	if boss.state == Drone.State.ENTERING:
		boss.advance_entrance(delta)
		if boss.state == Drone.State.ENTERING:
			boss_label.text = "%s — Approche" % boss_names[boss_kind]
			return
		delta = 0.0
	if boss.target is WagonView and boss.target.wagon.is_destroyed():
		boss.fly_to(_random_train_target(boss.target))
	boss_panel.value = boss.hp
	boss_label.text = "%s — %d / %d PV" % [boss_names[boss_kind], boss.hp, boss.max_hp]
	if boss.is_stunned():
		boss_label.text += "   •   IEM %.1f s" % boss.emp_remaining
		return
	boss_clock += delta
	if leg.final:
		_update_citadel(delta)
		return
	if boss_kind == 1 and boss_clock >= 9.0:
		boss_clock = 0.0
		_spawn_drone(0, true)
		if not _is_survival_run() or _leg_depth() > Rules.FIRST_HIVE_DEPTH:
			_spawn_drone(1, true)
	if boss_kind == 4 and boss.hp * 2 < boss.max_hp:
		boss.attack_interval = 1.4
		boss_label.text += " — Phase 2"
	if boss_kind == Rules.BASTION:
		var cycle := fmod(boss_clock, 7.0)
		boss.shielded = cycle < 2.5
		if boss.shielded:
			boss_label.text += "   •   Bouclier −50 %%  %.1f s" % (2.5 - cycle)
		else:
			boss_label.text += "   •   Recharge  %.1f s" % (7.0 - cycle)
	elif boss_kind == Rules.TRACKER:
		_update_tracker(delta)


func _update_tracker(delta: float) -> void:
	# Verrouillage sur le wagon le plus endommagé, sans redirection du tir.
	const AIM := 2.0
	salvo_remaining -= delta
	if salvo_targets.is_empty():
		if salvo_remaining > 0.0:
			return
		var target: Node2D = locomotive
		var weakest := 2.0
		for wagon in wagons:
			var ratio := float(wagon.hp) / wagon.max_hp
			if not wagon.is_destroyed() and ratio < weakest:
				weakest = ratio
				target = wagon_views[wagon.id]
		salvo_targets.append(target)
		salvo_remaining = AIM
	var victim := salvo_targets[0]
	if victim != locomotive and victim.wagon.is_destroyed():
		_clear_salvo()
		salvo_remaining = 4.0
		return
	var point := victim.to_global(Vector2(45, -8) if victim == locomotive else Vector2(55, 37))
	if salvo_remaining > 0.0:
		salvo_label.text = "Tir de précision  •  %.1f s" % salvo_remaining
		combat_fx.call("show_salvo", PackedVector2Array([point]), salvo_remaining / AIM, 2)
		salvo_label.add_theme_color_override("font_color", combat_fx.get("salvo_color"))
		return
	combat_fx.call("enemy_shot", boss.global_position, point, 0)
	sound_manager.play_effect("cannon_shot.wav")
	_clear_salvo()
	salvo_remaining = 4.0
	_on_drone_hit(victim, boss, 2.0)

func _clear_salvo() -> void:
	salvo_targets.clear()
	salvo_phase = -1
	salvo_remaining = 0.0
	salvo_label.text = ""
	combat_fx.call("show_salvo", PackedVector2Array(), 0.0, 0)


func _update_salvo(delta: float) -> void:
	# Une attaque déjà annoncée garde ses cibles, même au changement de phase.
	salvo_remaining -= delta
	if salvo_targets.is_empty():
		if salvo_phase == phase and salvo_remaining > 0.0:
			return
		salvo_phase = phase
		salvo_remaining = CITADEL_AIM[phase]
		if phase < 2:
			var candidates: Array[Node2D] = []
			for view in wagon_views.values():
				if not view.wagon.is_destroyed():
					candidates.append(view)
			candidates.shuffle()
			for i in mini(3 - phase, candidates.size()):
				salvo_targets.append(candidates[i])
		if salvo_targets.is_empty():
			salvo_targets.append(locomotive)
	var points := PackedVector2Array()
	for victim in salvo_targets:
		if victim != locomotive and victim.wagon.is_destroyed():
			continue
		var point := victim.to_global(Vector2(45, -8) if victim == locomotive else Vector2(55, 37))
		points.append(point)
		if salvo_remaining > 0.0:
			continue
		if salvo_phase == 1:
			combat_fx.call("arc", boss.global_position, point)
			for gun in victim.get_children():
				if gun is Turret:
					gun.jam_remaining = maxf(gun.jam_remaining, 2.0)
		else:
			combat_fx.call("enemy_shot", boss.global_position, point, 0)
			combat_fx.call("explosion", point, 0.6 if salvo_phase == 0 else 1.2)
		_on_drone_hit(victim, boss, [1.5, 1.0, 3.0][salvo_phase])
		if ended:
			return
	if salvo_remaining > 0.0 and not points.is_empty():
		salvo_label.text = "%s  •  %.1f s" % [CITADEL_WEAPONS[salvo_phase], salvo_remaining]
		combat_fx.call("show_salvo", points, salvo_remaining / CITADEL_AIM[salvo_phase], salvo_phase)
		salvo_label.add_theme_color_override("font_color", combat_fx.get("salvo_color"))
		return
	if not points.is_empty():
		sound_manager.play_effect("tesla_shot.wav" if salvo_phase == 1 else "cannon_shot.wav")
	var fired := salvo_phase
	_clear_salvo()
	salvo_phase = fired
	salvo_remaining = 4.0


func _update_citadel(delta: float) -> void:
	var ratio := float(boss.hp) / boss.max_hp
	while phase < Rules.PHASES.size() and ratio <= Rules.PHASES[phase]:
		phase += 1
		if phase == 1:
			boss.expose_module(1)
		boss.attack_interval = 3.6 - phase * 0.85
		sound_manager.play_effect("departure_crossing_bell.wav")
		boss_clock = 0.0
	_update_salvo(delta)
	if ended:
		return
	boss_label.text += "   •   " + ["I  Hangar", "II  Bobine", "III  Noyau"][phase]
	if phase < 2:
		boss_label.text += " %d PV" % boss.module_hp if boss.module_hp > 0 else " HS"
		if boss.module_hp == 0:
			return
	if phase == 0 and boss_clock >= 10.0:
		_spawn_drone(0, true)
		_spawn_drone(1, true)
		boss_clock -= 10.0
	elif phase == 1 and boss_clock >= 6.0:
		var victim := _random_train_target()
		combat_fx.call("arc", boss.global_position, victim.global_position)
		sound_manager.play_effect("tesla_shot.wav")
		for child in victim.get_children():
			if child is Turret:
				child.jam_remaining = 1.6
		boss_clock -= 6.0
	elif phase == 2 and boss_clock >= 4.0:
		boss_clock -= 4.0
		combat_fx.call("muzzle", boss.global_position, Vector2.LEFT, 1)
		sound_manager.play_effect("cannon_shot.wav")
		boss.call("_strike")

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
					var splash_armor := 1.0 - (0.0 if (_weather_active(wagon_views[w.id].global_position.x + 55.0) == "thunderstorm" or survival_config.armor_disabled()) else w.armor_reduction())
					var splash_fort := power_manager.get_damage_taken_multiplier(w.id)
					var splash := maxi(1, int(roundf(boss.attack_damage * 0.5 * splash_armor * splash_fort)))
					stats.data.received += mini(w.hp, splash)
					stats.data.lost += int(splash >= w.hp)
					trip_damage += mini(w.hp, splash)
					w.hp = maxi(0, w.hp - splash)
					w.auto_repair_after = stats.data.sim + Rules.REPAIR_DELAY
					wagon_views[w.id].refresh()
					combat_fx.call("impact", wagon_views[w.id].to_global(Vector2(55, 26)), boss.enemy_type, true)
					if w.is_destroyed():
						combat_fx.call("explosion", wagon_views[w.id].to_global(Vector2(55, 26)), 1.5)
						power_manager.on_target_destroyed(w.id)
						_validate_active_targeting()
		_set_wagon_turrets_shooting(true)
		_update_counter()

func _boss_defeated() -> void:
	if boss_defeated or not is_instance_valid(boss) or boss.hp > 0:
		return
	boss_defeated = true
	_clear_salvo()
	stats.data.bosses += 1
	var center := boss.global_position
	boss = null
	boss_panel.hide()
	boss_label.hide()
	var reward := (Rules.SURVIVAL_BOSS_REWARD + _leg_depth() * Rules.SURVIVAL_REWARD_STEP) if _is_survival_run() else (Rules.BOSS_REWARD + _leg_depth() * Rules.REWARD_STEP)
	stats.data.earned += reward
	money += reward
	_update_money()
	_on_drone_defeated(null)
	if _is_survival_run():
		var boss_pts := SurvivalScoreConfig.boss_points(boss_kind)
		survival_boss_points += boss_pts
		_update_survival_score_hud(true)
		_show_boss_score_popup(center, boss_pts)
	Achievements.record({"boss_" + str(boss_kind): 1}, {"bosses": 1})
	sound_manager.play_effect("boss_explosion.mp3")
	if leg.final:
		time_left = minf(time_left, 12.0)
		MusicManager.set_region("")
		for drone in enemies.get_children():
			if drone.hp > 0:
				drone.set_process(false)
				drone.hp = 0
				var fade := drone.create_tween()
				fade.tween_property(drone, "modulate:a", 0.0, 1.8)
				fade.tween_callback(drone.queue_free)
		var sequence := create_tween()
		for i in 9:
			sequence.tween_interval(0.18)
			sequence.tween_callback(combat_fx.explosion.bind(center + Vector2(randf_range(-120,120),randf_range(-40,40)), 1.6))
		sequence.tween_callback(sound_manager.play_effect.bind("departure_crossing_bell.wav"))
	else:
		MusicManager.set_region(destination)

func _open_weapon_shop(wagon: Wagon, slot: int) -> void:
	if not station_reached:
		return
	var dialog := UpgradeDialog.new()
	var host: Node = panel_shell if panel_shell.visible else self
	host.add_child(dialog)
	dialog.heading.text = "Armurerie"
	dialog.balance.text = "%d $" % money
	dialog.detail.text = "Locomotive" if wagon == null else "%s • T%d" % [wagon.type_label(), slot]
	dialog.preview.texture = UI.wagon("locomotive" if wagon == null else wagon.type)
	var list := dialog.actions
	var info := Label.new()
	info.text = "Les améliorations de cet emplacement sont conservées."
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", UI.PAPER)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(info)
	var descriptions := ["Polyvalente", "Bonus contre les boss", "Dégâts de zone", "Rapide, perce-blindage (+50 % vs blindés)", "Jusqu'à 3 cibles proches", "Bonus contre les drones rapides"]
	var current: TurretStats = loco_stats if wagon == null else (wagon.turret_stats if slot == 1 else wagon.second_turret_stats)
	var u_rank := _unlock_rank()
	var is_camp := _is_campaign_run()
	for k in range(6):
		var b := Button.new()
		var req_lbl := CampaignProgress.unlock_requirement_label(TurretStats.UNLOCKS[k], is_camp, u_rank, true)
		b.text = "%s — %d $ | %s\n%s" % [TurretStats.NAMES[k], _price(TurretStats.PRICES[k]), req_lbl, descriptions[k]]
		b.custom_minimum_size.y = 62
		UI.button(b, UI.weapon(k), 78)
		b.add_theme_font_size_override("font_size", 15)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if current != null and current.kind == k:
			b.text = TurretStats.NAMES[k] + "    •    Équipée\n" + descriptions[k]
		elif u_rank >= TurretStats.UNLOCKS[k]:
			b.text = "%s    •    %d $\n%s" % [TurretStats.NAMES[k], _price(TurretStats.PRICES[k]), descriptions[k]]
		b.disabled = u_rank < TurretStats.UNLOCKS[k] or money < _price(TurretStats.PRICES[k]) or (current != null and current.kind == k)
		list.add_child(b)
		b.pressed.connect(_purchase_weapon.bind(wagon, slot, k, dialog))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.present()

func _purchase_weapon(wagon: Wagon, slot: int, kind: int, dialog: AcceptDialog) -> void:
	if not station_reached or money < _price(TurretStats.PRICES[kind]) or _unlock_rank() < TurretStats.UNLOCKS[kind]:
		return
	var stats: TurretStats = loco_stats if wagon == null else (wagon.turret_stats if slot == 1 else wagon.second_turret_stats)
	var fresh := stats == null
	if not fresh and stats.kind == kind:
		return
	if fresh:
		stats = TurretStats.new()
	stats.kind = kind
	_spend(_price(TurretStats.PRICES[kind]))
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
	button.text = "Itinéraire"
	button.position = Vector2(16, 662)
	button.size = Vector2(194, 46)
	UI.button(button, UI.icon(3), 26)
	button.add_theme_font_size_override("font_size", 15)
	button.tooltip_text = "Consulter le réseau et planifier la prochaine destination."
	add_child(button)
	button.pressed.connect(_open_world_map)

	destination_hint_button = Button.new()
	destination_hint_button.position = Vector2(954, 622)
	destination_hint_button.size = Vector2(300, 26)
	destination_hint_button.z_index = 25
	destination_hint_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	destination_hint_button.add_theme_font_size_override("font_size", 12)
	destination_hint_button.tooltip_text = "Ouvrir l'itinéraire pour choisir ou annuler la destination."
	for st in ["normal", "hover", "pressed"]:
		var hs := StyleBoxFlat.new()
		hs.bg_color = Color("0e2329e8") if st == "normal" else Color("1c3f47f5")
		hs.border_color = UI.GOLD if st != "normal" else Color("6f6950")
		hs.set_border_width_all(1)
		hs.set_corner_radius_all(3)
		hs.content_margin_left = 8
		hs.content_margin_right = 8
		destination_hint_button.add_theme_stylebox_override(st, hs)
	destination_hint_button.add_theme_color_override("font_hover_color", UI.GOLD)
	destination_hint_button.pressed.connect(_open_world_map)
	add_child(destination_hint_button)
	_update_destination_hint()

	map_dialog = AcceptDialog.new()
	map_dialog.title = "Itinéraire"
	map_dialog.borderless = true
	map_dialog.exclusive = true
	add_child(map_dialog)
	UI.window(map_dialog)
	map_dialog.get_ok_button().text = "Fermer"
	map_dialog.add_child(map_content)
	map_content.destination_selected.connect(_on_destination_selected)
	map_content.random_line_selected.connect(_on_random_line_selected)
	power_bar = PowerBar.new()
	power_bar.position = Vector2(218, 660)
	add_child(power_bar)
	power_bar.power_pressed.connect(_on_power_button_pressed)
	power_bar.slot_manage_requested.connect(_on_power_slot_manage_requested)
	power_bar.manage_requested.connect(_on_power_manage_requested)
	power_bar.targeting_cancel_requested.connect(func(): power_manager.cancel_targeting())

func _setup_power_system() -> void:
	power_fx = PowerFX.new()
	add_child(power_fx)
	move_child(power_fx, hud_top.get_index())
	power_fx.setup(power_manager, self)

	power_tooltip = PowerTooltip.new()
	add_child(power_tooltip)
	if is_instance_valid(power_bar):
		power_bar.setup(power_manager, power_tooltip, func(cost: int) -> int: return _price(cost, "power"))
		power_bar.set_context(station_reached, _unlock_rank(), _is_campaign_run())
		power_bar.visible = not survival_config.powers_disabled()

	power_notice_label = Label.new()
	power_notice_label.visible = false
	power_notice_label.top_level = true
	power_notice_label.z_index = 120
	power_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	power_notice_label.add_theme_font_size_override("font_size", 15)
	power_notice_label.add_theme_color_override("font_color", UI.PAPER)
	power_notice_label.add_theme_stylebox_override("normal", UI.plate(Color("0e2329f0"), UI.GOLD, 8))
	add_child(power_notice_label)

	power_manager.power_activated.connect(_on_power_activated)
	power_manager.power_ended.connect(_on_power_ended)
	power_manager.power_ready.connect(_on_power_ready)
	power_manager.targeting_changed.connect(_on_targeting_changed)

	convoy_drawer_layer = CanvasLayer.new()
	convoy_drawer_layer.layer = 10
	add_child(convoy_drawer_layer)
	convoy_drawer = ConvoyDrawer.new()
	convoy_drawer_layer.add_child(convoy_drawer)
	convoy_drawer.close_requested.connect(_close_convoy_drawer)
	convoy_drawer.action_pressed.connect(_on_drawer_action)

	power_drawer = PowerDrawer.new()
	convoy_drawer_layer.add_child(power_drawer)
	power_drawer.setup(power_manager, power_tooltip, func(cost: int) -> int: return _price(cost, "power"))
	power_drawer.close_requested.connect(_close_power_drawer)
	power_drawer.slot_picked.connect(func(slot_idx: int): _open_power_drawer_for_slot(slot_idx, false))
	power_drawer.buy_requested.connect(_buy_power)
	power_drawer.equip_requested.connect(_equip_power)
	power_drawer.unequip_requested.connect(_unequip_power)

func _on_drawer_action(action_id: String, payload: Variant) -> void:
	if not station_reached:
		return
	match action_id:
		"move":
			_move_wagon(int(payload))
		"wagon_upgrade":
			_on_wagon_upgrade_pressed()
		"wagon_repair":
			_on_repair_pressed()
		"wagon_resistance":
			_on_resistance_pressed()
		"wagon_armor":
			_on_armor_pressed()
		"wagon_turret_shop":
			if selected_wagon != null:
				_open_weapon_shop(selected_wagon, int(payload))
		"turret_upgrade":
			var info: Dictionary = payload
			if int(info.get("slot", 1)) == 1:
				_buy_turret_upgrade(str(info.get("category", "damage")))
			else:
				_buy_second_upgrade(str(info.get("category", "damage")))
		"loco_armory":
			_open_weapon_shop(null, 1)
		"loco_repair":
			_repair_loco()
		"loco_resistance":
			_buy_loco_resistance()
		"loco_armor":
			_buy_loco_armor()
		"loco_upgrade":
			_buy_loco_upgrade(str(payload))

func _refresh_convoy_drawer_wagon() -> void:
	if convoy_drawer == null or selected_wagon == null or not station_reached:
		return
	var w: Wagon = selected_wagon
	var missing := w.max_hp - w.hp
	var rep_unit := _price(Wagon.REPAIR_COST_PER_HP, "repair")
	var affordable := mini(missing, money / rep_unit)
	var rep_text := "PV complets"
	var rep_enabled := false
	if survival_config.station_repair_disabled():
		rep_text = "Désactivée (handicap)"
	elif not _service_available("garage"):
		rep_text = "Garage indisponible"
	elif missing > 0:
		var full_cost := missing * rep_unit
		if w.is_destroyed():
			rep_text = "Réparer %d PV — %d $" % [missing, full_cost]
			rep_enabled = money >= full_cost
		elif affordable <= 0:
			rep_text = "Réparer — %d $ min." % rep_unit
		elif affordable < missing:
			rep_text = "Réparer %d/%d — %d $" % [affordable, missing, affordable * rep_unit]
			rep_enabled = true
		else:
			rep_text = "Réparer %d PV — %d $" % [missing, full_cost]
			rep_enabled = true
	var t1_costs := {"damage": 0, "rate": 0, "range": 0}
	if w.turret_stats != null:
		for cat in ["damage", "rate", "range"]:
			t1_costs[cat] = _price(w.turret_stats.cost_of(cat))
	var t2_costs := {"damage": 0, "rate": 0, "range": 0}
	if w.second_turret_stats != null:
		for cat in ["damage", "rate", "range"]:
			t2_costs[cat] = _price(w.second_turret_stats.cost_of(cat))
	convoy_drawer.show_wagon({
		"id": w.id,
		"wagon": w,
		"money": money,
		"is_survival": _is_survival_run(),
		"production_mult": survival_config.production_mult(),
		"armor_disabled": survival_config.armor_disabled(),
		"repair_disabled": survival_config.station_repair_disabled(),
		"garage_ok": _service_available("garage"),
		"can_move_left": wagons.find(w) > 0,
		"can_move_right": wagons.find(w) < wagons.size() - 1,
		"upgrade_cost": _price(w.upgrade_cost, "wagon"),
		"resistance_cost": _price(w.resistance_cost),
		"armor_cost": _price(w.armor_cost),
		"repair_text": rep_text,
		"repair_enabled": rep_enabled,
		"t1_install_cost": _price(TurretStats.INSTALL_COST),
		"t1_costs": t1_costs,
		"t2_install_cost": _price(TurretStats.INSTALL_COST),
		"t2_costs": t2_costs,
	})

func _refresh_convoy_drawer_loco() -> void:
	if convoy_drawer == null or not station_reached:
		return
	var missing := locomotive_max_hp - locomotive_hp
	var rep_unit := _price(Rules.REPAIR, "repair")
	var affordable := mini(missing, int(money / rep_unit))
	var rep_text := "PV complets"
	var rep_enabled := false
	if survival_config.station_repair_disabled():
		rep_text = "Désactivée (handicap)"
	elif not _service_available("garage"):
		rep_text = "Garage indisponible"
	elif missing > 0:
		if affordable <= 0:
			rep_text = "Réparer — %d $ min." % rep_unit
		elif affordable < missing:
			rep_text = "Réparer %d/%d — %d $" % [affordable, missing, affordable * rep_unit]
			rep_enabled = true
		else:
			rep_text = "Réparer %d PV — %d $" % [missing, missing * rep_unit]
			rep_enabled = true
	var w_costs := {}
	for cat in ["damage", "rate", "range"]:
		w_costs[cat] = _price(loco_stats.cost_of(cat))
	convoy_drawer.show_locomotive({
		"hp": locomotive_hp,
		"max_hp": locomotive_max_hp,
		"hp_upgrades": locomotive_hp_upgrades,
		"armor_level": locomotive_armor_level,
		"armor_upgrades": locomotive_armor_upgrades,
		"armor_reduction": locomotive_armor_reduction(),
		"can_upgrade_armor": can_upgrade_loco_armor(),
		"is_survival": _is_survival_run(),
		"armor_disabled": survival_config.armor_disabled(),
		"repair_disabled": survival_config.station_repair_disabled(),
		"armor_cost": _price(locomotive_armor_cost),
		"resistance_cost": _price(locomotive_resistance_cost),
		"repair_text": rep_text,
		"repair_enabled": rep_enabled,
		"garage_ok": _service_available("garage"),
		"money": money,
		"production_mult": survival_config.production_mult(),
		"stats": loco_stats,
		"weapon_costs": w_costs,
	})

func _sync_legacy_overload_vars() -> void:
	overdrive = power_manager.get_active_remaining("overload")
	cooldown = power_manager.get_cooldown_remaining("overload")

func _on_power_button_pressed(power_id: String) -> void:
	if station_reached or ended or survival_config.powers_disabled():
		return
	var p := power_manager.get_power(power_id)
	if p == null or not power_manager.is_unlocked(power_id) or not power_manager.is_equipped(power_id):
		return
	if power_manager.selected_power_id == power_id:
		power_manager.cancel_targeting()
		return
	if not power_manager.can_activate(power_id, station_reached):
		return
	if p.is_targeted():
		if not power_manager.has_any_valid_target(power_id, wagons, locomotive_hp, locomotive_max_hp, true):
			_show_power_notice("%s : aucune cible compatible disponible" % p.display_name)
			return
		power_manager.begin_targeting(power_id, station_reached)
	else:
		_activate_power(power_id, "")

func _try_apply_targeted_power(target_id: String, wagon: Wagon) -> void:
	var sel := power_manager.selected_power_id
	if sel == "" or station_reached:
		return
	if not power_manager.is_target_compatible(sel, target_id, wagon, locomotive_hp, locomotive_max_hp, true):
		var p := power_manager.get_power(sel)
		if p != null:
			_show_power_notice("Cible incompatible pour %s" % p.display_name)
		return
	_activate_power(sel, target_id)

func _activate_power(power_id: String, target_id: String) -> bool:
	if survival_config.powers_disabled():
		return false
	var ok := power_manager.activate_power(power_id, target_id, station_reached)
	if ok:
		_sync_legacy_overload_vars()
	return ok

func _on_power_activated(power_id: String, target_id: String) -> void:
	var p := power_manager.get_power(power_id)
	if p != null and is_instance_valid(sound_manager):
		sound_manager.play_effect(p.sound_file, -9.0)
	match power_id:
		"overload":
			stats.data.overloads += 1
			if is_instance_valid(power_fx):
				var loco_pos := turret.global_position if is_instance_valid(turret) else (locomotive.global_position + Vector2(46, -24))
				power_fx.spawn_overload_surge(loco_pos, 0.0, 152.0)
				var cascade := 1
				for w in wagons:
					if not w.is_destroyed() and (w.turret_stats != null or w.second_turret_stats != null):
						var v: WagonView = wagon_views.get(w.id)
						if is_instance_valid(v):
							var fired_on_turret := false
							for child in v.get_children():
								if child is Turret:
									power_fx.spawn_overload_surge((child as Turret).global_position, float(cascade) * 0.055, 128.0)
									fired_on_turret = true
							if not fired_on_turret:
								power_fx.spawn_overload_surge(v.to_global(_turret_mount_offset(w.type, 1)), float(cascade) * 0.055, 128.0)
							cascade += 1
		"intensive_production":
			if is_instance_valid(power_fx):
				for w in wagons:
					if not w.is_destroyed() and w.type == Wagon.TYPE_PRODUCTION:
						var v: WagonView = wagon_views.get(w.id)
						if is_instance_valid(v):
							power_fx.spawn_activation_flash(v.to_global(Vector2(55, 36)), p.accent_color)
		"emp_pulse":
			var emp_duration := p.bonus_value if p != null else 3.0
			for enemy in enemies.get_children():
				if enemy is Drone and enemy.hp > 0:
					(enemy as Drone).apply_emp(emp_duration)
			if is_instance_valid(power_fx):
				power_fx.spawn_emp_wave(locomotive.global_position + Vector2(-80, -10))
		"emergency_repair":
			if target_id == PowerManager.LOCOMOTIVE_TARGET_ID:
				if locomotive_hp > 0 and locomotive_hp < locomotive_max_hp:
					var heal_loco := maxi(1, int(roundf(float(locomotive_max_hp) * p.bonus_value)))
					var actual_loco := mini(locomotive_max_hp - locomotive_hp, heal_loco)
					locomotive_hp += actual_loco
					_refresh_locomotive_bar()
					if is_instance_valid(power_fx):
						power_fx.spawn_repair_burst(locomotive.global_position + Vector2(45, -10), actual_loco)
			else:
				for w in wagons:
					if w.id == target_id and not w.is_destroyed() and w.hp < w.max_hp:
						var heal_w := maxi(1, int(roundf(float(w.max_hp) * p.bonus_value)))
						var actual_w := mini(w.max_hp - w.hp, heal_w)
						w.hp += actual_w
						var v: WagonView = wagon_views.get(w.id)
						if is_instance_valid(v):
							v.refresh()
							if is_instance_valid(power_fx):
								power_fx.spawn_repair_burst(v.to_global(Vector2(55, 28)), actual_w)
						break
		"fortification", "overactivation":
			if is_instance_valid(power_fx):
				var flash_pos := _power_target_center(target_id)
				power_fx.spawn_activation_flash(flash_pos, p.accent_color)

func _power_target_center(target_id: String) -> Vector2:
	if target_id == PowerManager.LOCOMOTIVE_TARGET_ID:
		return locomotive.global_position + Vector2(45, -8)
	var v: WagonView = wagon_views.get(target_id)
	if is_instance_valid(v):
		return v.to_global(Vector2(55, 36))
	return locomotive.global_position

func _on_power_ended(_power_id: String, _target_id: String) -> void:
	_sync_legacy_overload_vars()

func _on_power_ready(_power_id: String) -> void:
	if not station_reached and is_instance_valid(sound_manager):
		sound_manager.play_power_ready()

func _on_targeting_changed(power_id: String) -> void:
	var active := power_id != "" and not station_reached
	for w in wagons:
		var v: WagonView = wagon_views.get(w.id)
		if is_instance_valid(v):
			var ok := power_manager.is_target_compatible(power_id, w.id, w, locomotive_hp, locomotive_max_hp, true) if active else true
			v.set_targeting_state(active, ok)
	if is_instance_valid(locomotive):
		var loco_ok := power_manager.is_target_compatible(power_id, PowerManager.LOCOMOTIVE_TARGET_ID, null, locomotive_hp, locomotive_max_hp, true) if active else true
		locomotive.modulate = Color.WHITE if (not active or loco_ok) else Color(0.55, 0.60, 0.62, 0.92)

func _validate_active_targeting() -> void:
	var sel := power_manager.selected_power_id
	if sel == "":
		return
	if not power_manager.has_any_valid_target(sel, wagons, locomotive_hp, locomotive_max_hp, true):
		power_manager.cancel_targeting()
		_show_power_notice("Ciblage annulé : plus de cible valide")
	else:
		_on_targeting_changed(sel)

func _on_power_slot_manage_requested(slot_index: int) -> void:
	if not station_reached or ended or survival_config.powers_disabled():
		return
	if power_drawer != null and power_drawer.is_open and power_drawer.selected_slot == slot_index:
		_close_power_drawer()
		return
	_open_power_drawer_for_slot(slot_index)

func _on_power_manage_requested() -> void:
	if not station_reached or ended or survival_config.powers_disabled():
		return
	if power_drawer != null and power_drawer.is_open and power_drawer.selected_slot == -1:
		_close_power_drawer()
		return
	_open_power_drawer_for_slot(-1)

func _open_power_drawer_for_slot(slot_index: int, toggle_off := false) -> void:
	if not station_reached or power_drawer == null or survival_config.powers_disabled():
		return
	if toggle_off and power_drawer.is_open and power_drawer.selected_slot == slot_index:
		_close_power_drawer()
		return
	_close_convoy_drawer(true)
	power_drawer.open_for_slot(slot_index, money, _unlock_rank(), _is_campaign_run())
	if is_instance_valid(power_bar):
		power_bar.set_highlighted_slot(slot_index)

func _close_power_drawer(immediate := false) -> void:
	if power_drawer != null:
		power_drawer.close_drawer(immediate)
	if is_instance_valid(power_bar):
		power_bar.set_highlighted_slot(-2)

func _open_powers_dialog() -> void:
	_open_power_drawer_for_slot(-1)

func _buy_power(power_id: String, target_slot := -1) -> void:
	if not station_reached or survival_config.powers_disabled():
		return
	var p := power_manager.get_power(power_id)
	if p == null or power_manager.is_unlocked(power_id):
		return
	if _unlock_rank() < p.unlock_station:
		return
	var price := _price(p.unlock_cost, "power")
	if money < price:
		return
	_spend(price, true)
	var auto_equip := (target_slot < 0)
	power_manager.unlock_power(power_id, auto_equip)
	if target_slot >= 0:
		power_manager.equip_in_slot(power_id, target_slot)
	sound_manager.play_effect(UPGRADE_SOUND)
	_update_money()
	if power_drawer != null and power_drawer.is_open:
		power_drawer.refresh(money, _unlock_rank(), _is_campaign_run())
	_save_game()

func _equip_power(power_id: String, target_slot := -1) -> void:
	if not station_reached or survival_config.powers_disabled():
		return
	var ok := power_manager.equip_in_slot(power_id, target_slot) if target_slot >= 0 else power_manager.equip_power(power_id)
	if ok:
		if power_drawer != null and power_drawer.is_open:
			power_drawer.refresh(money, _unlock_rank(), _is_campaign_run())
		_save_game()

func _unequip_power(power_id: String) -> void:
	if not station_reached or survival_config.powers_disabled():
		return
	if power_manager.unequip_power(power_id):
		if power_drawer != null and power_drawer.is_open:
			power_drawer.refresh(money, _unlock_rank(), _is_campaign_run())
		_save_game()

func _move_equipped_power(power_id: String, direction: int) -> void:
	if not station_reached:
		return
	if power_manager.move_equipped(power_id, direction):
		if power_drawer != null and power_drawer.is_open:
			power_drawer.refresh(money, _unlock_rank(), _is_campaign_run())
		_save_game()

func _show_power_notice(text: String) -> void:
	if not is_instance_valid(power_notice_label):
		return
	power_notice_label.text = text
	power_notice_label.reset_size()
	var nsize := power_notice_label.get_combined_minimum_size()
	power_notice_label.global_position = Vector2((SCREEN_W - nsize.x) * 0.5, 582.0)
	power_notice_label.modulate = Color.WHITE
	power_notice_label.show()
	if _power_notice_tween != null and _power_notice_tween.is_valid():
		_power_notice_tween.kill()
	_power_notice_tween = create_tween()
	_power_notice_tween.tween_interval(1.6)
	_power_notice_tween.tween_property(power_notice_label, "modulate:a", 0.0, 0.35)
	_power_notice_tween.tween_callback(power_notice_label.hide)

func _boost() -> void:
	_activate_power("overload", "")

func _refresh_boost() -> void:
	_sync_legacy_overload_vars()
	if is_instance_valid(power_bar):
		power_bar.visible = not survival_config.powers_disabled()
		power_bar.refresh()

func _fmt_score_int(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = " " + out
		out = s[i] + out
		count += 1
	return ("-" + out) if value < 0 else out


func _show_boss_score_popup(world_pos: Vector2, base_boss_pts: int) -> void:
	if not _is_survival_run() or base_boss_pts <= 0:
		return
	var mult := survival_config.score_multiplier()
	var gained := roundi(float(base_boss_pts) * mult)
	var holder := Node2D.new()
	holder.z_index = 26
	holder.position = Vector2(clampf(world_pos.x, 190.0, SCREEN_W - 190.0), clampf(world_pos.y - 26.0, 125.0, 340.0))
	add_child(holder)

	var title := Label.new()
	title.text = "+%s pts" % _fmt_score_int(gained)
	title.position = Vector2(-180.0, -34.0)
	title.size = Vector2(360.0, 40.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("ffe082"))
	title.add_theme_color_override("font_outline_color", Color("121d22"))
	title.add_theme_constant_override("outline_size", 8)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(title)

	var sub := Label.new()
	if mult > 1.005:
		sub.text = "BOSS VAINCU  •  +%s × %.2f" % [_fmt_score_int(base_boss_pts), mult]
	else:
		sub.text = "BOSS VAINCU"
	sub.position = Vector2(-180.0, 4.0)
	sub.size = Vector2(360.0, 24.0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color("ffcfb0"))
	sub.add_theme_color_override("font_outline_color", Color("121d22"))
	sub.add_theme_constant_override("outline_size", 6)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sub)

	holder.scale = Vector2(0.55, 0.55)
	holder.modulate.a = 0.0
	var tw := holder.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2(1.08, 1.08), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 1.0, 0.16)
	tw.tween_property(holder, "position:y", holder.position.y - 54.0, 2.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(holder, "scale", Vector2.ONE, 0.14)
	var fade := holder.create_tween()
	fade.set_ignore_time_scale(true)
	fade.tween_interval(1.45)
	fade.tween_property(holder, "modulate:a", 0.0, 0.70)
	fade.tween_callback(holder.queue_free)


func _update_survival_score_hud(pulse := false) -> void:
	if not is_instance_valid(survival_score_label):
		return
	if network.mode != Rules.SURVIVAL:
		survival_score_label.visible = false
		return
	survival_score_label.visible = true
	var trips_done := maxi(0, network.path.size() - 1)
	var score := survival_config.compute_score(trips_done, survival_enemy_points, survival_boss_points)
	var mult := survival_config.score_multiplier()
	if survival_config.count() > 0:
		survival_score_label.text = "Score : %s pts  •  ×%.2f (%d h.)" % [_fmt_score_int(score), mult, survival_config.count()]
		survival_score_label.add_theme_color_override("font_color", UI.GOLD)
	else:
		survival_score_label.text = "Score : %s pts  •  ×%.2f" % [_fmt_score_int(score), mult]
		survival_score_label.add_theme_color_override("font_color", Color("d8ebe7"))
	if pulse:
		if _score_pulse_tween != null and _score_pulse_tween.is_valid():
			_score_pulse_tween.kill()
		survival_score_label.modulate = Color(1.45, 1.35, 0.85, 1.0)
		_score_pulse_tween = create_tween()
		_score_pulse_tween.set_ignore_time_scale(true)
		_score_pulse_tween.tween_property(survival_score_label, "modulate", Color.WHITE, 0.65)

func _check_survival_achievements() -> void:
	if network.mode != Rules.SURVIVAL:
		return
	var trips_done := maxi(0, network.path.size() - 1)
	var vals := {"surv_any_trips": trips_done}
	if survival_config.has("inhibitor"):
		vals["surv_inhibitor_trips"] = trips_done
	if survival_config.has("no_armor"):
		vals["surv_no_armor_trips"] = trips_done
	if survival_config.has("reduced_convoy"):
		vals["surv_reduced_trips"] = trips_done
	if survival_config.count() >= 5:
		vals["surv_five_trips"] = trips_done
	if survival_config.has_all_initial():
		vals["surv_all_trips"] = trips_done
	Achievements.record(vals)

func _update_world_map() -> void:
	map_content.present(self)

func _open_world_map() -> void:
	_close_convoy_drawer(true)
	_close_power_drawer(true)
	_update_world_map()
	map_dialog.popup_centered(Vector2i(1170, 675))
