class_name SeasonGoals
extends RefCounted

## E5 (decisions 65, 75 and 76): every club's league goal for the season, set from several
## criteria that each club weighs differently: where its squad's strength ranks it in the
## league, where it finished last season, where its reputation ranks it, and its manager's
## ambition. A club that weighs last season most states the goal as a conditional ("finish
## 6th or better, or improve on last season's 9th"); judged in one league, an "or" of two
## finishing places is met by the looser one, so `target` is that place. The goal judges the
## manager (Board.judge) and drives nothing else for now (decision 76).
##
## Pure functions over plain data; CareerBoard keeps the goals on the CareerLoop. A club's
## weights come from (career seed, club id), so they need no save and are the same in a
## reloaded career. The numbers are first guesses (decision 64).

## Each criterion's weight is drawn in this range for every club; the weights are then used
## as shares of their sum, over the criteria the club has this season.
const SQUAD_WEIGHT := Vector2(0.4, 1.0)
const LAST_SEASON_WEIGHT := Vector2(0.0, 0.8)
const REPUTATION_WEIGHT := Vector2(0.0, 0.6)
## How much the manager's ambition moves the goal, 0..1 for each club: a fully ambitious
## manager (ambition 1) at a club that listens fully is asked for AMBITION_PLACES more.
const AMBITION_WEIGHT := Vector2(0.0, 1.0)
const AMBITION_PLACES := 2.0
## A human manager's ambition counts as neutral: the board can't read their mind.
const NEUTRAL_AMBITION := 0.5

## A club's weights: {"squad", "last_season", "reputation", "ambition"}.
static func weights_for(club_id: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "season_goals", club_id])
	return {"squad": rng.randf_range(SQUAD_WEIGHT.x, SQUAD_WEIGHT.y),
		"last_season": rng.randf_range(LAST_SEASON_WEIGHT.x, LAST_SEASON_WEIGHT.y),
		"reputation": rng.randf_range(REPUTATION_WEIGHT.x, REPUTATION_WEIGHT.y),
		"ambition": rng.randf_range(AMBITION_WEIGHT.x, AMBITION_WEIGHT.y)}

## The goal for every club in `league`: club id -> {"league", "tier", "size", "target" (the
## worst finish that meets the goal), "expected" (the blended place, before slack),
## "criteria" (the place each criterion gives), "alternatives" ([{"kind": "finish" or
## "improve", "rank", "last" for improve}]), "text"}.
## `relegation_places` is how many go down (0 in the bottom tier) and `promotion_places` how
## many came up from the tier below. `last_finishes` is club id -> [tier, rank, size] from last
## season (empty in a career's first season); `ambitions` is club id -> the manager's ambition
## (0..1; missing counts as neutral).
static func goals_for(league: LeagueData, relegation_places: int, last_finishes: Dictionary, ambitions: Dictionary,
		seed_value: int, promotion_places: int = 0) -> Dictionary:
	var size := league.clubs.size()
	var squad_ranks := _ranks(league.clubs, func(club: ClubData) -> float: return Board.strength(club.team))
	var reputation_ranks := _ranks(league.clubs, func(club: ClubData) -> float: return club.reputation)
	var safe := size - relegation_places
	var result := {}
	for club in league.clubs:
		var weights := weights_for(club.id, seed_value)
		var criteria := {"squad": int(squad_ranks[club.id]), "reputation": int(reputation_ranks[club.id])}
		var last_rank := -1
		var finish: Array = last_finishes.get(club.id, [])
		if not finish.is_empty():
			if int(finish[0]) == league.tier:
				last_rank = int(finish[1])
				criteria["last_season"] = mini(last_rank, size)
			elif int(finish[0]) > league.tier:
				# Promoted: last season's form says stay up.
				criteria["last_season"] = safe if relegation_places > 0 else size
			else:
				# Relegated: last season's form says go straight back up.
				criteria["last_season"] = maxi(promotion_places, 1)
		var total := 0.0
		var weighted := 0.0
		for criterion in criteria:
			weighted += float(weights[criterion]) * float(criteria[criterion])
			total += float(weights[criterion])
		var ambition := float(ambitions.get(club.id, NEUTRAL_AMBITION))
		var expected := weighted / total - (ambition - 0.5) * 2.0 * AMBITION_PLACES * float(weights["ambition"])
		var place := clampi(roundi(expected), 1, size)
		# As E6 had it: the top two are asked to finish where they rank, the rest get slack,
		# and nobody is asked for more than staying up.
		var target := place if place <= 2 else mini(place + Board.SLACK, size)
		if relegation_places > 0 and target > safe:
			target = safe
		var alternatives: Array = [{"kind": "finish", "rank": target}]
		var text := Board.target_text(target, size, relegation_places)
		var weighs_last_most := float(weights["last_season"]) > float(weights["squad"]) \
			and float(weights["last_season"]) > float(weights["reputation"])
		if weighs_last_most and last_rank > 1 and last_rank - 1 > target:
			alternatives.append({"kind": "improve", "rank": last_rank - 1, "last": last_rank})
			text = "%s, or improve on last season's %s" % [text, Board.ordinal(last_rank)]
			target = last_rank - 1
		result[club.id] = {"league": league.id, "tier": league.tier, "size": size, "target": target,
			"expected": snappedf(expected, 0.01), "criteria": criteria, "alternatives": alternatives, "text": text}
	return result

## club id -> rank in `clubs` by `value` (1 = highest), ties by id.
static func _ranks(clubs: Array, value: Callable) -> Dictionary:
	var ranked: Array = clubs.duplicate()
	var values := {}
	for club in clubs:
		values[club.id] = float(value.call(club))
	ranked.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return values[a.id] > values[b.id] if values[a.id] != values[b.id] else a.id < b.id)
	var ranks := {}
	for index in range(ranked.size()):
		ranks[(ranked[index] as ClubData).id] = index + 1
	return ranks

## Whether a finish of `rank` meets `goal` (any of its alternatives).
static func met(goal: Dictionary, rank: int) -> bool:
	for alternative in goal.get("alternatives", [{"rank": goal.get("target", 0)}]):
		if rank <= int(alternative["rank"]):
			return true
	return false
