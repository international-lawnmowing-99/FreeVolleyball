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
## zero-sum. Weights are data (MATCH_WEIGHTS), from friendlies up to the Olympics.
##
## The cut-points, values and weights follow the published FIVB method as I understand
## it; they are data here so they can be checked and changed without touching the maths.

const CUTPOINTS: Array[float] = [-1.06, -0.394, 0.0, 0.394, 1.06]
## Results worst to best, from the home team's side.
const RESULTS: Array[String] = ["0-3", "1-3", "2-3", "3-2", "3-1", "3-0"]
const RESULT_VALUES: Array[float] = [-2.0, -1.5, -1.0, 1.0, 1.5, 2.0]
const GAP_SCALE: float = 8.0 / 1000.0
const WEIGHT_DIVISOR: float = 8.0
const MATCH_WEIGHTS := {
	"olympics": 50.0,
	"world_championship": 45.0,
	"world_cup": 40.0,
	"nations_league": 40.0,
	"continental_championship": 35.0,
	"olympic_qualification": 35.0,
	"world_championship_qualification": 30.0,
	"continental_cup": 20.0,
	"friendly": 10.0,
}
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
## a finished best-of-five.
func apply(result: Dictionary, kind: String = "friendly") -> float:
	var totals := Standings.totals_of(result)
	var key := "%d-%d" % [totals["home_sets"], totals["away_sets"]]
	var index := RESULTS.find(key)
	if index < 0:
		return 0.0
	var home := str(result["home"])
	var away := str(result["away"])
	var expected := expected_result(points_of(home) - points_of(away))
	var change := (RESULT_VALUES[index] - expected) * float(MATCH_WEIGHTS.get(kind, DEFAULT_WEIGHT)) / WEIGHT_DIVISOR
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
