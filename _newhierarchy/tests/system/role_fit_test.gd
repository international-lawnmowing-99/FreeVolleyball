extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5h: role fit from stats and the behaviours' declared demands (ROADMAP decision 21).

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

func test_attribute_scores_are_clamped_to_zero_to_a_hundred() -> void:
	var athlete := F.athlete("A", 1, {"speed": 9.0, "spike_height": 2.0, "reception": 60.0})
	check_eq(RoleFit.attribute_score(athlete, "speed"), 100.0)
	check_eq(RoleFit.attribute_score(athlete, "spike_height"), 0.0)
	check_eq(RoleFit.attribute_score(athlete, "reception"), 60.0)
	check_eq(RoleFit.attribute_score(athlete, "set"), 50.0, "the set rating reads despite Object.set()")

func test_demands_come_from_behaviours() -> void:
	var setter := RoleTemplates.setter().attribute_demands()
	var middle := RoleTemplates.middle().attribute_demands()
	var libero := RoleTemplates.libero().attribute_demands()
	check(setter["set"] > setter.get("spike", 0.0), "a setter is asked to set more than to hit")
	check(middle["block"] > middle.get("reception", 0.0), "a middle blocks, doesn't pass")
	check(not libero.has("spike") and not libero.has("block"), "a libero neither hits nor blocks")
	# A custom setter who also blocks in the middle demands more blocking.
	var blocking_setter := RoleTemplates.setter()
	blocking_setter.block_lane = Role.Lane.MIDDLE
	blocking_setter.block_can_shift_to = [Role.Lane.LEFT, Role.Lane.RIGHT]
	check(blocking_setter.attribute_demands()["block"] > setter["block"])
	check(Role.new().attribute_demands().has("serve"), "everyone serves")

func test_fit_rewards_the_attributes_a_role_demands() -> void:
	var tall_blocker := F.athlete("T", 1, {"block": 90.0, "block_height": 3.45, "spike_height": 3.5, "set": 20.0})
	var playmaker := F.athlete("P", 1, {"set": 95.0, "game_read": 0.7, "block": 20.0, "block_height": 2.8})
	var middle := RoleTemplates.middle()
	var setter := RoleTemplates.setter()
	check(RoleFit.fit(tall_blocker, middle) > RoleFit.fit(playmaker, middle))
	check(RoleFit.fit(playmaker, setter) > RoleFit.fit(tall_blocker, setter))
	for fit in [RoleFit.fit(tall_blocker, middle), RoleFit.fit(playmaker, setter)]:
		check(fit >= 0.0 and fit <= 100.0, "fit %f" % fit)

func test_fits_for_lists_every_slot() -> void:
	var fits := RoleFit.fits_for(F.athlete("A"), RoleTemplates.five_one_system())
	check_eq(fits.size(), 6)
	check_eq(fits[1], fits[4], "both outside slots ask the same")

func test_assignment_is_optimal_and_deterministic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for _case in range(25):
		var rows := rng.randi_range(1, 4)
		var columns := rng.randi_range(rows, 6)
		var cost: Array = []
		for _r in range(rows):
			var row: Array[float] = []
			for _c in range(columns):
				row.append(float(rng.randi_range(0, 9)))
			cost.append(row)
		var chosen := RoleFit.assign(cost)
		var used := {}
		var total := 0.0
		for r in range(rows):
			check(not used.has(chosen[r]), "columns are distinct")
			used[chosen[r]] = true
			total += float(cost[r][chosen[r]])
		check_eq(total, _brute_force_min(cost, 0, {}), "optimal for %s" % str(cost))
		check_eq(RoleFit.assign(cost), chosen, "same answer twice")

func _brute_force_min(cost: Array, row: int, used: Dictionary) -> float:
	if row == cost.size():
		return 0.0
	var best := INF
	for column in range((cost[row] as Array).size()):
		if used.has(column):
			continue
		used[column] = true
		best = minf(best, float(cost[row][column]) + _brute_force_min(cost, row + 1, used))
		used.erase(column)
	return best
