class_name Series
extends RefCounted

## A play-off series between two teams (C2): best of 1, 3 or 5 matches. The better seed
## is at home in games 1, 3 and 5.

var high_seed: String
var low_seed: String
var best_of: int = 3
var results: Array = []

func _init(_high_seed: String = "", _low_seed: String = "", _best_of: int = 3) -> void:
	high_seed = _high_seed
	low_seed = _low_seed
	best_of = _best_of

func wins_needed() -> int:
	return best_of / 2 + 1

func wins_for(team: String) -> int:
	var count := 0
	for result in results:
		if Standings.winner_of(result) == team:
			count += 1
	return count

func winner() -> String:
	if wins_for(high_seed) >= wins_needed():
		return high_seed
	if wins_for(low_seed) >= wins_needed():
		return low_seed
	return ""

func loser() -> String:
	var won := winner()
	if won.is_empty():
		return ""
	return low_seed if won == high_seed else high_seed

func is_over() -> bool:
	return not winner().is_empty()

## [home, away] for the next game, or [] once the series is decided.
func next_game() -> Array:
	if is_over():
		return []
	return [high_seed, low_seed] if results.size() % 2 == 0 else [low_seed, high_seed]

func add_result(result: Dictionary) -> void:
	results.append(result)
