class_name CompetitionProgress
extends RefCounted

## A competition played one round at a time (C3, day by day). The results so far are kept;
## `next_fixtures()` says which matches can be played next: every match of the earliest
## round slot (a stage's round, a series' game, the final with the bronze match) whose
## teams are already known. Record their results and ask again. Once nothing is left,
## `outcome()` is exactly what CompetitionRunner.run() gives with the same results.
##
## It works by running the competition again over the results so far, answering each match
## it doesn't know with a placeholder and noting it; only the matches of the first slot that
## needed a placeholder are certain, since later ones may depend on those results. Cheap:
## a competition has at most a few hundred matches and a run only looks results up.

var format: CompetitionFormat
var teams: Array = []
## game key -> sets (Array of Vector2i)
var results: Dictionary = {}

func _init(competition_format: CompetitionFormat, entrants: Array) -> void:
	format = competition_format
	teams = entrants.duplicate()

## The matches that can be played now: [{"home", "away", "key", "stage", "round"}], all
## in one round slot; empty when the competition is over.
func next_fixtures() -> Array:
	return _probe()["next"]

func record(key: String, sets: Array) -> void:
	results[key] = sets.duplicate()

func is_finished() -> bool:
	return _probe()["next"].is_empty()

## The finished competition, as CompetitionRunner.run() returns it; {} before it is over.
func outcome() -> Dictionary:
	var probe := _probe()
	return probe["outcome"] if probe["next"].is_empty() else {}

## The results recorded so far, in the order the competition plays them (for tables).
func played() -> Array:
	var out: Array = []
	for result in _probe()["outcome"]["results"]:
		if results.has(CompetitionRunner._key(int(result["stage"]), str(result["round"]), result["home"], result["away"])):
			out.append(result)
	return out

## P2 (decision 63): the matches of the next `slots` round slots whose teams are certain
## whatever the results still to come, for pre-simulation: those the competition would play
## next both if every unknown match went to the home side and if it went to the away side.
## [{"home", "away", "key", "stage", "round"}], in the order they are played.
func upcoming(slots: int) -> Array:
	var home_side := _lookahead(slots, [Vector2i(25, 0), Vector2i(25, 0), Vector2i(25, 0)])
	var away_side := {}
	for fixture in _lookahead(slots, [Vector2i(0, 25), Vector2i(0, 25), Vector2i(0, 25)]):
		away_side[fixture["key"]] = true
	return home_side.filter(func(fixture: Dictionary) -> bool: return away_side.has(fixture["key"]))

## Runs the competition with `placeholder` for every unknown result and lists the unknown
## matches of the first `slots` slots met.
func _lookahead(slots: int, placeholder: Array) -> Array:
	var found: Array = []
	var seen: Array = []
	var play := func(home: String, away: String, key: String) -> Array:
		if results.has(key):
			return results[key]
		var parts := key.split("|")
		var fixture := {"home": home, "away": away, "key": key, "stage": int(parts[0].trim_prefix("s")), "round": parts[1]}
		var slot := SeasonSchedule.slot_key(fixture)
		if not seen.has(slot):
			seen.append(slot)
		if seen.find(slot) < slots:
			found.append(fixture)
		return placeholder
	CompetitionRunner.run(format, teams, play)
	return found

func _probe() -> Dictionary:
	var next: Array = []
	# Lambdas capture locals by value, so the first unknown slot is kept in a dictionary.
	var state := {"first_slot": ""}
	var play := func(home: String, away: String, key: String) -> Array:
		if results.has(key):
			return results[key]
		var parts := key.split("|")
		var fixture := {"home": home, "away": away, "key": key, "stage": int(parts[0].trim_prefix("s")), "round": parts[1]}
		var slot := SeasonSchedule.slot_key(fixture)
		if state["first_slot"] == "":
			state["first_slot"] = slot
		if slot == state["first_slot"]:
			next.append(fixture)
		# A placeholder so the run can go on; nothing after the first unknown slot is used.
		return [Vector2i(25, 0), Vector2i(25, 0), Vector2i(25, 0)]
	var outcome := CompetitionRunner.run(format, teams, play)
	return {"next": next, "outcome": outcome}
