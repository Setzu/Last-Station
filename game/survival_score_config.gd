class_name SurvivalScoreConfig
extends RefCounted
## Configuration centralisée du barème de score du mode Survie.
## Formule :
##   Score brut  = Points trajets + Points ennemis + Points boss
##   Score final = round(Score brut × Multiplicateur de malus)

const SCORE_VERSION := "score-v2"
const POINTS_PER_TRIP := 1000
const BASE_BOSS_POINTS := 5000
const DEFAULT_ENEMY_POINTS := 10

## Points par archétype d'ennemi (correspondant à Drone.enemy_type) :
##   0 : Drone standard         (10 pts)
##   1 : Drone blindé           (25 pts — PV ×1.65, dégâts ×1.25)
##   2 : Drone lourd/artilleur  (30 pts — PV ×1.25, dégâts ×1.70, longue portée)
##   3 : Drone rapide           (15 pts — très rapide, fragile)
##   4 : Drone soigneur         (35 pts — soigne les drones alliés)
##   5 : Drone kamikaze         (20 pts — rapide, explosif à l'impact)
##   6 : Drone protecteur       (40 pts — aura de bouclier -35 % dégâts aux alliés)
##   7 : Drone rase-sol         (25 pts — approche basse et rapide)
const ENEMY_POINTS := {
	0: 10,
	1: 25,
	2: 30,
	3: 15,
	4: 35,
	5: 20,
	6: 40,
	7: 25,
}

## Surcharges optionnelles par identifiant de boss (Rules.BOSS_NAMES).
## Par défaut, chaque boss rapporte BASE_BOSS_POINTS (équivalent à 5 trajets terminés).
const BOSS_POINTS_BY_KIND := {}


static func trip_points(trips_completed: int) -> int:
	return maxi(0, trips_completed) * POINTS_PER_TRIP


static func enemy_points(enemy_type: int) -> int:
	return maxi(0, int(ENEMY_POINTS.get(enemy_type, DEFAULT_ENEMY_POINTS)))


static func boss_points(boss_kind: int) -> int:
	return maxi(0, int(BOSS_POINTS_BY_KIND.get(boss_kind, BASE_BOSS_POINTS)))


static func compute_breakdown(
	trips_completed: int,
	enemy_pts: int,
	boss_pts: int,
	multiplier: float
) -> Dictionary:
	var safe_trips := maxi(0, trips_completed)
	var t_pts := trip_points(safe_trips)
	var e_pts := maxi(0, enemy_pts)
	var b_pts := maxi(0, boss_pts)
	var raw := t_pts + e_pts + b_pts
	var mult := maxf(1.0, multiplier)
	var final_score := roundi(float(raw) * mult)
	return {
		"trips": safe_trips,
		"trip_points": t_pts,
		"enemy_points": e_pts,
		"boss_points": b_pts,
		"raw_score": raw,
		"base_score": raw,
		"multiplier": mult,
		"final_score": final_score,
		"score": final_score,
		"score_version": SCORE_VERSION,
	}
