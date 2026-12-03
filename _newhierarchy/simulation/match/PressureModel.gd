class_name PressureModel
extends RefCounted

## Score pressure, nerves and momentum (M8). Pure functions of the score, so
## they are the same whichever end a team plays from and draw no random numbers.
##
## - **Pressure** (0–1) rises late in a close set, jumps at set and match point,
##   and is higher in a deciding set.
## - **Nerves:** how much of that pressure an athlete feels, from their game
##   reading as a stand-in for composure until F4 gives athletes one.
## - **Momentum:** a small lift for a team on a run. The evidence for a "hot
##   hand" in volleyball is modest, so it is capped low. Timeouts deliberately
##   don't reset it: M7c's hidden effect is the only thing a timeout changes.

## The last this-many points before the set target count as "late".
const LATE_WINDOW := 8
const LATE_WINDOW_FIFTH_SET := 5
## A margin of this many points or more takes the closeness term to zero.
const CLOSE_MARGIN := 4
const SET_POINT_PRESSURE := 0.3
const DECIDING_SET_FACTOR := 1.2
## Largest loss of a rating at full pressure for an athlete with no composure.
const MAX_PRESSURE_LOSS := 0.08
## Serving under pressure is the classic choke; it takes this much more.
const SERVE_PRESSURE_FACTOR := 1.5
## Game reading at or above this counts as fully composed.
const FULL_COMPOSURE_GAME_READ := 0.6

const MOMENTUM_FREE_RUN := 2
const MOMENTUM_PER_POINT := 0.005
const MOMENTUM_MAX := 0.02

## How tense the next rally is, 0 (none) to 1.
static func pressure(own_points: int, opponent_points: int, set_target: int, deciding_set: bool) -> float:
	var window := LATE_WINDOW_FIFTH_SET if set_target < 25 else LATE_WINDOW
	var lead_points := maxi(own_points, opponent_points)
	var late := clampf(float(lead_points - (set_target - window)) / float(window), 0.0, 1.0)
	var close := clampf(1.0 - float(absi(own_points - opponent_points)) / float(CLOSE_MARGIN), 0.0, 1.0)
	var value := late * close
	if lead_points >= set_target - 1 and absi(own_points - opponent_points) >= 1:
		value += SET_POINT_PRESSURE
	if deciding_set:
		value *= DECIDING_SET_FACTOR
	return clampf(value, 0.0, 1.0)

## 0 (feels every bit of pressure) to 1 (unaffected).
static func composure(athlete: AthleteData) -> float:
	return clampf(float(athlete.game_read) / FULL_COMPOSURE_GAME_READ, 0.0, 1.0)

## Multiplier for a rating under pressure. `extra` scales the loss (serves).
static func pressure_factor(pressure_value: float, athlete_composure: float, extra: float = 1.0) -> float:
	return 1.0 - MAX_PRESSURE_LOSS * extra * pressure_value * (1.0 - athlete_composure)

## Multiplier for a team on a run of `run` points.
static func momentum_factor(run: int) -> float:
	return 1.0 + minf(MOMENTUM_MAX, MOMENTUM_PER_POINT * float(maxi(0, run - MOMENTUM_FREE_RUN)))
