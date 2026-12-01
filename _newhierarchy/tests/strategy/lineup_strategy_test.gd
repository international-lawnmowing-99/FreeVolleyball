extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamLineupStrategy picks six players, labels their positions to fit the
## setter system, and picks a starting rotation.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

func _squad(rng_seed: int) -> TeamData:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var team_data := TeamData.new()
	team_data.matchPlayers.append_array(AthleteGenerator.generate_squad(rng, ["A"], ["B"]))
	return team_data

func _count_roles(lineup: Array[AthleteStats]) -> Dictionary:
	var counts := {}
	for player in lineup:
		counts[player.role] = int(counts.get(player.role, 0)) + 1
	return counts

func test_one_setter_lineup_fills_the_five_one_positions() -> void:
	var team_data := _squad(3)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check_eq(lineup.size(), 6)
	var counts := _count_roles(lineup)
	check_eq(counts.get(F.S, 0), 1, "setters")
	check_eq(counts.get(F.MB, 0), 2, "middles")
	check_eq(counts.get(F.OH, 0), 2, "outsides")
	check_eq(counts.get(F.OPP, 0), 1, "opposites")

func test_two_setter_lineup_has_two_setters_and_no_opposite() -> void:
	var team_data := _squad(3)
	team_data.teamStrategy.preferred_setter_system = TeamStrategy.SetterSystem.TWO_SETTER
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	var counts := _count_roles(lineup)
	check_eq(counts.get(F.S, 0), 2, "setters")
	check_eq(counts.get(F.OPP, 0), 0, "opposites")

func test_lineup_has_six_different_players_from_the_squad() -> void:
	var team_data := _squad(8)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	var seen := {}
	for player in lineup:
		check(team_data.matchPlayers.has(player), "lineup player not in the squad")
		seen[player] = true
	check_eq(seen.size(), 6, "players are distinct")

func test_fewer_than_six_players_are_returned_unchanged() -> void:
	var team_data := _squad(1)
	var few: Array[AthleteStats] = team_data.matchPlayers.slice(0, 4)
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(few)
	check_eq(lineup, few)

func test_starting_rotation_puts_the_setter_in_the_back_row() -> void:
	var team_data := F.team()
	var lineup := team_data.teamStrategy.lineup_strategy
	# Offset 1 moves the setter (index 0) to position 6, offset 3 to position 4.
	check(lineup.score_rotation(1) > lineup.score_rotation(3), "back-row setter scores higher")
	var chosen := lineup.choose_starting_rotation()
	check(chosen in [0, 1, 2], "setter ends in position 1, 6 or 5, got offset %d" % chosen)

func test_role_weights_follow_the_setter_system() -> void:
	var team_data := F.team()
	var lineup := team_data.teamStrategy.lineup_strategy
	var one_setter: float = lineup.weights_for_role("setter")["set"]
	team_data.teamStrategy.preferred_setter_system = TeamStrategy.SetterSystem.TWO_SETTER
	check(lineup.weights_for_role("setter")["set"] > one_setter, "6-2 weighs setting more")

func test_fixed_position_setter_goes_into_the_chosen_slot() -> void:
	var team_data := _squad(5)
	team_data.teamStrategy.preferred_setter_system = TeamStrategy.SetterSystem.FIXED_POSITION_SETTER
	team_data.teamStrategy.fixed_setter_position = 4
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check_eq(lineup[3].role, F.S, "slot 4 holds the setter")

func test_the_best_setter_by_attributes_is_chosen() -> void:
	var team_data := _squad(5)
	var star: AthleteStats = team_data.matchPlayers[7]
	var untyped: Variant = star
	untyped["set"] = 200.0
	var lineup := team_data.teamStrategy.lineup_strategy.select_starting_lineup(team_data.matchPlayers)
	check(lineup.has(star), "the outstanding setter starts")
	check_eq(star.role, F.S)
