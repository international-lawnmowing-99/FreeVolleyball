class_name OneOffGame
extends RefCounted

## The one-off game (G0, decision 58): any two of a world's teams, chosen or random, with an
## evaluation of each, played as a single match the player can coach from one side or just
## watch. Teams are named by keys, as in the server's lobby: "club:<club id>" or
## "national:<nation id>". Plain data in, a MatchSimulation out; the screens only ask.

const KINDS: Array[String] = ["club", "national"]
## The ratings an evaluation shows, by their names in AthleteData.
const EVALUATED: Array[String] = ["serve", "reception", "set", "spike", "block"]

## The team a key names, or null.
static func team_for(world: SimulationWorldState, key: String) -> TeamData:
	if key.begins_with("national:"):
		return world.national_team_by_nation.get(key.trim_prefix("national:"))
	if key.begins_with("club:"):
		var id := key.trim_prefix("club:")
		for club in world.clubs:
			if club.id == id:
				return club.team
	return null

## The nation a key's team belongs to ("" for none).
static func nation_of(world: SimulationWorldState, key: String) -> String:
	if key.begins_with("national:"):
		return key.trim_prefix("national:")
	var id := key.trim_prefix("club:")
	for club in world.clubs:
		if club.id == id:
			return club.nation_id
	return ""

## The keys of every team of `kind` ("club" or "national") that can field six, optionally in
## one nation, in a stable order (nation, then id).
static func keys(world: SimulationWorldState, kind: String, nation_id: String = "") -> Array[String]:
	var out: Array[String] = []
	if kind == "national":
		for nation in world.national_team_by_nation:
			var team: TeamData = world.national_team_by_nation[nation]
			if (nation_id == "" or nation == nation_id) and team.court_players.size() >= 6:
				out.append("national:" + nation)
	else:
		for club in world.clubs:
			if (nation_id == "" or club.nation_id == nation_id) and club.team.court_players.size() >= 6:
				out.append("club:" + club.id)
	out.sort()
	return out

## The nations with at least one team of `kind`, sorted.
static func nations(world: SimulationWorldState, kind: String) -> Array[String]:
	var found := {}
	for key in keys(world, kind):
		found[nation_of(world, key)] = true
	var out: Array[String] = []
	out.assign(found.keys())
	out.sort()
	return out

## A random team of `kind`, weighted by nation: every nation with such a team is as likely,
## then any of its teams, so a nation with many clubs doesn't crowd out the rest. `other` is
## never picked when there's another choice.
static func random_key(world: SimulationWorldState, kind: String, rng: RandomNumberGenerator, other: String = "") -> String:
	var choices := nations(world, kind)
	if choices.is_empty():
		return ""
	for _try in range(20):
		var nation: String = choices[rng.randi_range(0, choices.size() - 1)]
		var teams := keys(world, kind, nation)
		var key: String = teams[rng.randi_range(0, teams.size() - 1)]
		if key != other:
			return key
	return keys(world, kind)[0]

## A team's evaluation: its starting six's mean overall and mean rating in each skill, its
## mean height and the best player: {"overall", "serve", …, "height", "best", "best_overall"}.
static func evaluate(team: TeamData) -> Dictionary:
	var six: Array = team.court_players if team.court_players.size() >= 6 else team.match_players.slice(0, 6)
	var out := {"overall": 0.0, "height": 0.0, "best": "", "best_overall": 0.0}
	for field in EVALUATED:
		out[field] = 0.0
	if six.is_empty():
		return out
	for athlete: AthleteData in six:
		out["overall"] += athlete.overall() / six.size()
		out["height"] += athlete.height / six.size()
		for field in EVALUATED:
			out[field] += float(athlete[field]) / six.size()
	for athlete: AthleteData in team.match_players:
		if athlete.overall() > float(out["best_overall"]):
			out["best_overall"] = athlete.overall()
			out["best"] = "%s %s" % [athlete.first_name, athlete.last_name]
	return out

## The match between two keys' teams, seeded, under the world's rules (a senior FIVB event's
## for national teams). `human_slot` ("a", "b" or "" to watch) is coached by the player: that
## team is marked human for the match, so the AI leaves its calls alone; release() undoes it.
static func make_match(world: SimulationWorldState, home_key: String, away_key: String, seed_value: int,
		human_slot: String = "") -> MatchSimulation:
	var home := team_for(world, home_key)
	var away := team_for(world, away_key)
	if home == null or away == null or home == away:
		return null
	var rules := RulesProfile.fivb_senior_event(world.gender) if home_key.begins_with("national:") \
		else RulesProfile.for_gender(world.gender)
	for team in [home, away]:
		team.select_starting_lineup()
	home.is_human = human_slot == "a"
	away.is_human = human_slot == "b"
	var sim := MatchSimulation.new(home, away, seed_value, null, rules)
	sim.timeout_effect = world.timeout_effect if world.timeout_effect != null else sim.timeout_effect
	return sim

## Gives the teams back to the AI once the match is over (or abandoned).
static func release(sim: MatchSimulation) -> void:
	if sim == null:
		return
	sim.team_a.is_human = false
	sim.team_b.is_human = false
