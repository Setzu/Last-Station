extends RefCounted
## Distances en pixels. Les effets et les changements de gare restent dans Main.

const RAIL_SPEED := 160.0
const ACCELERATION_TIME := 6.0
const BRAKING_TIME := 5.0
const BREAKDOWN_RAMP := 2.5

## Intégrale de la vitesse 2u − u², prolongée à vitesse constante.
## En lisant la courbe à rebours, on obtient la distance avant l'arrêt.
static func ramp_distance(seconds: float, duration: float) -> float:
	var u := clampf(seconds / duration, 0.0, 1.0)
	return RAIL_SPEED * (duration * u * u * (1.0 - u / 3.0) + maxf(0.0, seconds - duration))


static func breakdown_position(elapsed: float, trip_duration: float, breakdown_duration: float) -> float:
	# Distance signée par rapport au point de panne, y compris les fractions
	# d'image qui chevauchent le freinage ou le redémarrage.
	var stop := (trip_duration - breakdown_duration) * 0.5
	if elapsed < stop:
		return -ramp_distance(stop - elapsed, BREAKDOWN_RAMP)
	return ramp_distance(elapsed - stop - breakdown_duration, BREAKDOWN_RAMP)


static func departure_distance(elapsed: float, delta: float) -> float:
	return ramp_distance(elapsed + delta, ACCELERATION_TIME) - ramp_distance(elapsed, ACCELERATION_TIME)


static func breakdown_distance(elapsed: float, delta: float, trip_duration: float, breakdown_duration: float) -> float:
	return breakdown_position(elapsed + delta, trip_duration, breakdown_duration) - breakdown_position(elapsed, trip_duration, breakdown_duration)
