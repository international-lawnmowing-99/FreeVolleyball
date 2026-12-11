class_name Fixtures
extends RefCounted

## Schedules and draws (C2): round robins, serpentine pools and knockout brackets. Pure
## functions of their inputs, so a competition's fixtures are the same every time.

## Round-robin rounds by the circle method: every team meets every other once (twice when
## `double`, with home and away swapped in the second half). Each round is an Array of
## [home, away]; with an odd number of teams one team rests each round.
static func round_robin(teams: Array, double: bool = false) -> Array:
	var slots: Array = teams.duplicate()
	if slots.size() % 2 == 1:
		slots.append("")  # the bye
	var n := slots.size()
	var rounds: Array = []
	if n < 2:
		return rounds
	for round_index in range(n - 1):
		var pairs: Array = []
		for i in range(n / 2):
			var home: String = slots[i]
			var away: String = slots[n - 1 - i]
			if home.is_empty() or away.is_empty():
				continue
			# Alternate home and away so no team is always at home.
			if (round_index + i) % 2 == 1:
				pairs.append([away, home])
			else:
				pairs.append([home, away])
		rounds.append(pairs)
		# Keep the first slot fixed and rotate the rest one place.
		var last: Variant = slots.pop_back()
		slots.insert(1, last)
	if double:
		var second: Array = []
		for pairs in rounds:
			var swapped: Array = []
			for pair in pairs:
				swapped.append([pair[1], pair[0]])
			second.append(swapped)
		rounds.append_array(second)
	return rounds

## The VNL's preliminary round as the real one plays it (C5.3): eighteen teams in three
## weeks, each week in three pools of six (a host city each), every team playing four of its
## pool's five others, so twelve matches each against twelve different opponents.
## Returns [week][pool] -> six team ids in pool order (see pool_of_six_rounds), or [] unless
## there are exactly eighteen teams.
##
## The construction: the seeds are dealt into three rows in a serpentine, as week 1's pools,
## so each row is a balanced pool. Team b of a row skips team b + 3 in week 1. In weeks 2
## and 3 each pool takes one of those unplayed pairs from every row, so team-mates from one
## row are the pair that doesn't meet; in week w row r gives pair (k + a·r) mod 3 to pool k,
## with a = 1 in week 2 and 2 in week 3. Two rows' pairs then meet in week 2 when their
## pair indices differ by (s − r) and in week 3 when they differ by 2(s − r), never both, so
## nobody meets twice; and every pool's seeds add up to the same total, as in week 1.
static func weekly_pools(seeded: Array) -> Array:
	if seeded.size() != WEEKLY_POOL_COUNT * WEEKLY_POOL_SIZE:
		return []
	var rows := serpentine(seeded, WEEKLY_POOL_COUNT)
	var weeks: Array = [rows.duplicate(true)]
	for a: int in [1, 2]:
		var pools: Array = []
		for k in range(WEEKLY_POOL_COUNT):
			var pool: Array = []
			pool.resize(WEEKLY_POOL_SIZE)
			for r in range(WEEKLY_POOL_COUNT):
				var j := (k + a * r) % 3
				pool[r] = rows[r][j]
				pool[r + 3] = rows[r][j + 3]
			pools.append(pool)
		weeks.append(pools)
	return weeks

const WEEKLY_POOL_COUNT := 3
const WEEKLY_POOL_SIZE := 6
## A week's four rounds in a pool of six (positions), each a perfect matching; positions
## 0 and 3, 1 and 4, 2 and 5 never meet.
const POOL_OF_SIX_ROUNDS := [[[0, 1], [2, 4], [3, 5]], [[0, 2], [1, 3], [4, 5]],
	[[0, 4], [1, 5], [2, 3]], [[0, 5], [1, 2], [3, 4]]]

## The four rounds of [home, away] pairs of a weekly pool of six (weekly_pools), home and
## away alternating.
static func pool_of_six_rounds(pool: Array) -> Array:
	var rounds: Array = []
	for round_index in range(POOL_OF_SIX_ROUNDS.size()):
		var pairs: Array = []
		var matching: Array = POOL_OF_SIX_ROUNDS[round_index]
		for i in range(matching.size()):
			var pair: Array = matching[i]
			if (round_index + i) % 2 == 1:
				pairs.append([pool[pair[1]], pool[pair[0]]])
			else:
				pairs.append([pool[pair[0]], pool[pair[1]]])
		rounds.append(pairs)
	return rounds

## Teams in seeding order dealt into `pool_count` pools in a serpentine (snake): seeds 1..P
## go left to right, the next P right to left, and so on.
static func serpentine(seeded: Array, pool_count: int) -> Array:
	var pools: Array = []
	for _i in range(pool_count):
		pools.append([])
	for i in range(seeded.size()):
		var row := i / pool_count
		var column := i % pool_count
		if row % 2 == 1:
			column = pool_count - 1 - column
		pools[column].append(seeded[i])
	return pools

## The seed order of a knockout bracket of `size` (a power of two) so that the top seeds
## meet as late as possible: for 8, [1, 8, 4, 5, 2, 7, 3, 6] (pairs 1-8, 4-5, 2-7, 3-6).
static func bracket_seed_order(size: int) -> Array:
	var order: Array = [1]
	while order.size() < size:
		var total := order.size() * 2 + 1
		var next: Array = []
		for seed in order:
			next.append(seed)
			next.append(total - seed)
		order = next
	return order

## First-round pairs for seeded teams. With fewer teams than the bracket holds, the top
## seeds get byes: their pair is [team, ""].
static func knockout_first_round(seeded: Array) -> Array:
	var size := 1
	while size < seeded.size():
		size *= 2
	var pairs: Array = []
	var order := bracket_seed_order(size)
	for i in range(0, size, 2):
		var a: String = seeded[order[i] - 1] if order[i] <= seeded.size() else ""
		var b: String = seeded[order[i + 1] - 1] if order[i + 1] <= seeded.size() else ""
		pairs.append([a, b])
	return pairs

## First-round pairs for seeded teams that came out of pools, kept apart from their own
## pool where the bracket allows (C2.1): `pool_of` maps a team to its pool. Starting from
## knockout_first_round(), a pair of two teams from one pool swaps its lower seed with
## another pair's lower seed, the nearest in seeding first, when that leaves both pairs
## with teams from different pools. Byes are never moved. The swap is a fixed rule rather
## than a random draw, so a competition still plays the same from the same seed; it does
## what the real draws' constraint does (no first-round rematch from a pool).
static func knockout_first_round_apart(seeded: Array, pool_of: Dictionary) -> Array:
	var pairs := knockout_first_round(seeded)
	var same_pool := func(a: String, b: String) -> bool:
		return pool_of.has(a) and pool_of.has(b) and pool_of[a] == pool_of[b]
	for i in range(pairs.size()):
		var pair: Array = pairs[i]
		if str(pair[0]).is_empty() or str(pair[1]).is_empty() or not same_pool.call(pair[0], pair[1]):
			continue
		var seed_i := seeded.find(pair[1])
		var candidates: Array = []
		for j in range(pairs.size()):
			var other: Array = pairs[j]
			if j != i and not str(other[0]).is_empty() and not str(other[1]).is_empty():
				candidates.append(j)
		candidates.sort_custom(func(x: int, y: int) -> bool:
			var dx: int = absi(seeded.find(pairs[x][1]) - seed_i)
			var dy: int = absi(seeded.find(pairs[y][1]) - seed_i)
			return dx < dy or (dx == dy and x < y))
		for j in candidates:
			var other: Array = pairs[j]
			if not same_pool.call(pair[0], other[1]) and not same_pool.call(other[0], pair[1]):
				var moved: String = pair[1]
				pair[1] = other[1]
				other[1] = moved
				break
	return pairs

## The next round from the winners of the last, in bracket order.
static func next_round(winners: Array) -> Array:
	var pairs: Array = []
	for i in range(0, winners.size() - 1, 2):
		pairs.append([winners[i], winners[i + 1]])
	return pairs
