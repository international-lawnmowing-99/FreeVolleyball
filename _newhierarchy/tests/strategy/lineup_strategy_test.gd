extends "res://_newhierarchy/tests/framework/TestCase.gd"

## TeamLineupStrategy (M5h): picks the six who fit the team's system best, in slot order,
## and the starting rotation. Nothing is written onto the athletes.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

func _squad(rng_seed: int, count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE) -> TeamData:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var team_data := TeamData.new()
	team_data.matchPlayers.append_array(AthleteGenerator.generate_squad(rng, ["A"], ["B"], count))
	return team_data

func _total_fit(lineup: Array, system: TeamSystem) -> float:
	var total := 0.0
	for slot in range(6):
		total += RoleFit.fit(lineup[slot], system.role_for_slot(slot))
	return total

func test_lineup_is_six_different_squad_players() -> void:
	var team_data := _squad(8)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check_eq(lineup.size(), 6)
	var seen := {}
	for player in lineup:
		check(team_data.matchPlayers.has(player), "lineup player not in the squad")
		seen[player] = true
	check_eq(seen.size(), 6, "players are distinct")

func test_lineup_maximises_total_fit() -> void:
	# Seven players: compare with every possible assignment.
	var team_data := _squad(4, 7)
	var system := team_data.teamStrategy.playing_system()
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	var best := -INF
	for permutation in _permutations(team_data.matchPlayers, 6):
		best = maxf(best, _total_fit(permutation, system))
	check(is_equal_approx(_total_fit(lineup, system), best), "%.3f vs best %.3f" % [_total_fit(lineup, system), best])

func test_the_best_setter_by_attributes_takes_the_setter_slot() -> void:
	var team_data := _squad(5)
	var star: AthleteStats = team_data.matchPlayers[7]
	var untyped: Variant = star
	untyped["set"] = 100.0
	star.gameRead = 1.5
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check_eq(lineup.find(star), 0, "slot 0 is the 5-1's setter")
	check_eq(int(star.role), 0, "nothing is written onto the athlete")

func test_two_setter_choice_plays_the_six_two() -> void:
	var team_data := _squad(3)
	team_data.teamStrategy.preferred_setter_system = TeamStrategy.SetterSystem.TWO_SETTER
	var system := team_data.teamStrategy.playing_system()
	check_eq(system.id, RoleTemplates.SIX_TWO_ID)
	check_eq(system.role_for_slot(3).set_priority, PlayerRoleDefinition.SetPriority.PRIMARY)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check_eq(lineup.size(), 6)

func test_fewer_than_six_players_are_returned_unchanged() -> void:
	var team_data := _squad(1)
	var few: Array[AthleteStats] = team_data.matchPlayers.slice(0, 4)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(few)
	check_eq(lineup, few)

func test_starting_rotation_puts_the_setter_in_the_back_row() -> void:
	var team_data := F.team()
	var lineup := team_data.teamStrategy.lineup_strategy
	# Offset 1 moves the setter (slot 0) to position 6, offset 3 to position 4.
	check(lineup.score_rotation(1) > lineup.score_rotation(3), "back-row setter scores higher")
	var chosen := lineup.choose_starting_rotation()
	check(chosen in [0, 1, 2], "setter ends in position 1, 6 or 5, got offset %d" % chosen)
	# The match's own slots give the same answer.
	var tmd := F.match_data(team_data)
	check_eq(lineup.choose_rotation_for(tmd.court_players, tmd), chosen)

func test_fixed_position_setter_is_turned_to_their_spot() -> void:
	var team_data := F.team()
	team_data.teamStrategy.preferred_setter_system = TeamStrategy.SetterSystem.FIXED_POSITION_SETTER
	team_data.teamStrategy.fixed_setter_position = 4
	var tmd := F.match_data(team_data)
	var offset := team_data.teamStrategy.lineup_strategy.choose_rotation_for(tmd.court_players, tmd)
	var turned := TeamMatchData.rotated(tmd.court_players, offset)
	check_eq(turned.find(tmd.court_players[0]), 3, "the setter starts in position 4")

## Every ordered choice of `size` items from `items`.
func _permutations(items: Array, size: int) -> Array:
	if size == 0:
		return [[]]
	var result: Array = []
	for i in range(items.size()):
		var rest := items.duplicate()
		rest.remove_at(i)
		for tail in _permutations(rest, size - 1):
			result.append([items[i]] + tail)
	return result
