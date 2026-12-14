class_name WorldRanking
extends RefCounted

## National team ranking points (C6), modelled on the FIVB World Ranking: an Elo-style
## system where the gap in points sets the expected result and each match moves both
## teams by how far the result beat or fell short of it, scaled by the match's weight.
##
## The six best-of-five results have values (3-0 = +2, 3-1 = +1.5, 3-2 = +1, and the
## same negative for losses). The rating gap Δ, scaled by 8/1000, shifts a standard
## normal distribution cut at CUTPOINTS into the probabilities of those six results, so
## the expected result is Σ P × value. After the match the home team gains
## (actual − expected) × weight / 8 and the away team loses the same: the system is
## zero-sum. A team that wins never loses points: when the formula would take points off
## the winner, the winner gains MIN_CHANGE and the loser loses it. Weights are data
## (MATCH_WEIGHTS), from friendlies up to the Olympics.
##
## Checked against the FIVB's documents (C6.1, 2026-12-05): "FIVB World Ranking: how it
## works" (Δ = 8 × (WRS1 − WRS2) / 1000; WR points = WR value × MWF / 8; the result values)
## and "Volleyball World Ranking Examples" (a winner can't lose points; the minimum 0.01).
## The cut-points ±1.06, ±0.394 and 0 are the FIVB's (Szczecinski and Roatis, "FIVB
## ranking: misstep in the right direction", 2024). The weights are those in force from
## 2026: in 2025 the FIVB raised the World Championship to 50, continental championships to
## 40 and annual continental events to 30, and added zonal events (20 since 2026).

const CUTPOINTS: Array[float] = [-1.06, -0.394, 0.0, 0.394, 1.06]
## Results worst to best, from the home team's side.
const RESULTS: Array[String] = ["0-3", "1-3", "2-3", "3-2", "3-1", "3-0"]
const RESULT_VALUES: Array[float] = [-2.0, -1.5, -1.0, 1.0, 1.5, 2.0]
const GAP_SCALE: float = 8.0 / 1000.0
const WEIGHT_DIVISOR: float = 8.0
## Before 2025: World Championship 45, continental championships 35, annual continental
## events 10, the Challenger Cup 20, Olympic qualifiers and the World Cup 35, continental
## championship qualifiers 17.5. Olympic qualification keeps 35 (the 2025 table has no line
## for it). Multi-sport games (the Asian, Pan American and C5.1's games) and friendlies give
## no points, as for the FIVB (decision 55); a match of weight 0 changes nothing.
const MATCH_WEIGHTS := {
	"olympics": 50.0,
	"world_championship": 50.0,
	"nations_league": 40.0,
	"continental_championship": 40.0,
	"olympic_qualification": 35.0,
	# The last table with a line for continental championship qualifiers (before 2025).
	"continental_qualification": 17.5,
	"continental_event": 30.0,
	"zonal_event": 20.0,
	"multi_sport": 0.0,
	"friendly": 0.0,
}
## The least a winner gains and a loser loses.
const MIN_CHANGE: float = 0.01
const DEFAULT_WEIGHT: float = 10.0

## team id -> ranking points.
var points: Dictionary = {}
## Points a team gets on its first match without an entry.
var starting_points: float = 0.0

func points_of(team: String) -> float:
	return float(points.get(team, starting_points))

## The probabilities of RESULTS for the home team, given home − away points.
static func result_probabilities(gap: float) -> Array[float]:
	var shift := gap * GAP_SCALE
	var cumulative: Array[float] = []
	for cut in CUTPOINTS:
		cumulative.append(_normal_cdf(cut - shift))
	var probabilities: Array[float] = [cumulative[0]]
	for i in range(1, cumulative.size()):
		probabilities.append(cumulative[i] - cumulative[i - 1])
	probabilities.append(1.0 - cumulative[cumulative.size() - 1])
	return probabilities

## The home team's expected result value (−2 … +2).
static func expected_result(gap: float) -> float:
	var probabilities := result_probabilities(gap)
	var total := 0.0
	for i in range(RESULTS.size()):
		total += probabilities[i] * RESULT_VALUES[i]
	return total

## Applies one result ({"home", "away", "sets": [Vector2i]}) at `kind`'s weight. Returns
## the home team's change (the away team's is the negative), or 0 for a result that isn't
## a finished best-of-five or a match that doesn't count (weight 0).
func apply(result: Dictionary, kind: String = "friendly") -> float:
	var totals := Standings.totals_of(result)
	var key := "%d-%d" % [totals["home_sets"], totals["away_sets"]]
	var index := RESULTS.find(key)
	if index < 0:
		return 0.0
	var home := str(result["home"])
	var away := str(result["away"])
	var weight := float(MATCH_WEIGHTS.get(kind, DEFAULT_WEIGHT))
	if weight <= 0.0:
		return 0.0
	var expected := expected_result(points_of(home) - points_of(away))
	var change := (RESULT_VALUES[index] - expected) * weight / WEIGHT_DIVISOR
	if RESULT_VALUES[index] > 0.0:
		change = maxf(change, MIN_CHANGE)
	else:
		change = minf(change, -MIN_CHANGE)
	points[home] = points_of(home) + change
	points[away] = points_of(away) - change
	return change

## Applies a competition's results in order.
func apply_all(results: Array, kind: String) -> void:
	for result in results:
		apply(result, kind)

## Team ids, best first (ties by id, so the order is stable).
func ranked() -> Array:
	var teams := points.keys()
	teams.sort_custom(func(a: String, b: String) -> bool:
		var x := points_of(a)
		var y := points_of(b)
		if not is_equal_approx(x, y):
			return x > y
		return a < b)
	return teams

func to_dict() -> Dictionary:
	return {"points": points.duplicate(), "starting_points": starting_points}

static func from_dict(data: Dictionary) -> WorldRanking:
	var ranking := WorldRanking.new()
	ranking.points = (data.get("points", {}) as Dictionary).duplicate()
	ranking.starting_points = float(data.get("starting_points", 0.0))
	return ranking

## Standard normal cumulative distribution (Abramowitz and Stegun 7.1.26 erf, error
## below 1.5e-7), so the ranking needs no library.
static func _normal_cdf(x: float) -> float:
	var z := absf(x) / sqrt(2.0)
	var t := 1.0 / (1.0 + 0.3275911 * z)
	var erf := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-z * z)
	return 0.5 * (1.0 + (erf if x >= 0.0 else -erf))
