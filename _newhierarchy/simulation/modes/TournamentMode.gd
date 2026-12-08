class_name TournamentMode
extends RefCounted

## The tournament mode (G0, decision 58): a competition outside any career, in a preset
## format (the Olympics, the VNL, the Champions League) or a custom one, with a world's
## teams and, if the player wants, their own team brought in from a career save. It is
## played round by round (CompetitionProgress): every match of the player's team waits to be
## played (watched live, or played at once), the others are played with the quick model.
## Teams are keys as in OneOffGame ("club:<id>", "national:<nation>"); a team from a save is
## SAVE_KEY.

const PRESETS: Array[String] = ["olympics", "nations_league", "champions_league", "custom"]
const PRESET_NAMES := {"olympics": "Olympic Games", "nations_league": "Nations League",
	"champions_league": "Champions League", "custom": "Custom tournament"}
## The key of a team brought in from a career save.
const SAVE_KEY := "save:team"
## Custom formats: the bounds the screen offers.
const CUSTOM_MIN_TEAMS := 4
const CUSTOM_MAX_TEAMS := 32

var world: SimulationWorldState
var preset: String = ""
var format: CompetitionFormat
var progress: CompetitionProgress
var entrants: Array[String] = []
## The player's team ("" to only watch).
var human_key: String = ""
var tournament_seed: int = 0
## A team brought in from a save (SAVE_KEY), or null.
var save_team: TeamData = null

## A new tournament. `options`: for "custom", {"kind" ("club" or "national"), "teams",
## "pools", "advance" (per pool), "best_of" (the knockout's series)}; for any preset,
## optionally "save_team" (a TeamData from a career save). The entrants are the strongest
## teams of the format's kind (OneOffGame.evaluate), the player's team and the save's team
## taking the last places if they aren't among them. Returns null with no format or too
## few teams; `problem()` says why.
static func create(source: SimulationWorldState, preset_id: String, options: Dictionary = {}, human: String = "",
		seed_value: int = 1) -> TournamentMode:
	var tournament := TournamentMode.new()
	tournament.world = source
	tournament.preset = preset_id
	tournament.human_key = human
	tournament.tournament_seed = seed_value
	tournament.save_team = options.get("save_team")
	var gender := source.gender
	var kind := "national"
	var size := 0
	match preset_id:
		"olympics":
			tournament.format = CompetitionFormat.olympics(gender)
			size = 12
		"nations_league":
			tournament.format = CompetitionFormat.nations_league(gender)
			size = 18
		"champions_league":
			kind = "club"
			size = 20
			tournament.format = ClubCircuit._format_for({"id": "club_CEV", "kind": "continental_club",
				"confederation": "CEV"}, size, gender)
		"custom":
			kind = str(options.get("kind", "national"))
			size = clampi(int(options.get("teams", 8)), CUSTOM_MIN_TEAMS, CUSTOM_MAX_TEAMS)
			var pools := clampi(int(options.get("pools", 2)), 1, size / 2)
			var advance := clampi(int(options.get("advance", 2)), 1, size / pools)
			tournament.format = CompetitionFormat.club_competition("custom", "Custom tournament", size, pools, advance,
				0, int(options.get("best_of", 1)), gender)
		_:
			return null
	var pool := OneOffGame.keys(source, kind)
	pool.sort_custom(func(a: String, b: String) -> bool:
		var x: float = OneOffGame.evaluate(OneOffGame.team_for(source, a))["overall"]
		var y: float = OneOffGame.evaluate(OneOffGame.team_for(source, b))["overall"]
		return x > y if not is_equal_approx(x, y) else a < b)
	var chosen: Array[String] = []
	chosen.assign(pool.slice(0, size))
	var guests: Array[String] = []
	if human != "" and not chosen.has(human) and not human.begins_with("save:"):
		guests.append(human)
	if tournament.save_team != null:
		guests.append(SAVE_KEY)
	for guest in guests:
		if chosen.size() >= size:
			chosen.pop_back()
		chosen.append(guest)
	if chosen.size() < CUSTOM_MIN_TEAMS:
		return null
	# Seeded by strength, the guests where their strength puts them.
	chosen.sort_custom(func(a: String, b: String) -> bool:
		var x: float = OneOffGame.evaluate(tournament.team_for(a))["overall"]
		var y: float = OneOffGame.evaluate(tournament.team_for(b))["overall"]
		return x > y if not is_equal_approx(x, y) else a < b)
	tournament.entrants = chosen
	tournament.progress = CompetitionProgress.new(tournament.format, chosen)
	return tournament

func team_for(key: String) -> TeamData:
	return save_team if key == SAVE_KEY else OneOffGame.team_for(world, key)

func team_name(key: String) -> String:
	var team := team_for(key)
	return team.team_name if team != null else key

func name() -> String:
	return str(PRESET_NAMES.get(preset, preset))

## Plays every match it can with the quick model until the player's team has one to play
## (returned: {"home", "away", "key", …}) or the tournament is over ({}).
func play_until_human() -> Dictionary:
	while not progress.is_finished():
		var waiting: Dictionary = {}
		for fixture in progress.next_fixtures():
			if human_key != "" and (fixture["home"] == human_key or fixture["away"] == human_key):
				waiting = fixture
				continue
			progress.record(fixture["key"], _quick(fixture))
		if not waiting.is_empty():
			return waiting
	return {}

## The player's match as a MatchSimulation to watch and coach, from the human's side.
func make_match(fixture: Dictionary) -> MatchSimulation:
	var home := team_for(fixture["home"])
	var away := team_for(fixture["away"])
	for team in [home, away]:
		team.select_starting_lineup()
	home.is_human = fixture["home"] == human_key
	away.is_human = fixture["away"] == human_key
	var sim := MatchSimulation.new(home, away, _seed(fixture), null, format.rules_profile)
	if world.timeout_effect != null:
		sim.timeout_effect = world.timeout_effect
	return sim

## Records the player's finished match (the sets from the simulation) and gives the teams back
## to the AI.
func record_match(fixture: Dictionary, sim: MatchSimulation) -> void:
	if not sim.match_over:
		var slot := "a" if sim.team_a.is_human else "b"
		if not sim.assisted_slots.has(slot):
			sim.assisted_slots.append(slot)
		sim.play_match()
	var sets: Array = []
	for set_score in sim.score.previous_set_scores:
		sets.append(Vector2i(int(set_score[sim.team_a]), int(set_score[sim.team_b])))
	progress.record(fixture["key"], sets)
	OneOffGame.release(sim)

## Plays the player's match at once with the quick model, like everyone else's.
func play_quick(fixture: Dictionary) -> void:
	progress.record(fixture["key"], _quick(fixture))

func is_finished() -> bool:
	return progress.is_finished()

## The finished tournament ({"ranking", "champion", …}), or {} before the end.
func outcome() -> Dictionary:
	return progress.outcome()

## Its tables and bracket (CompetitionSummary) once it is over; [] before.
func summary() -> Array:
	var finished := progress.outcome()
	return CompetitionSummary.compact(finished) if not finished.is_empty() else []

## The results so far, in playing order ({"home", "away", "sets", "stage", "round"}).
func results_so_far() -> Array:
	return progress.played()

func _quick(fixture: Dictionary) -> Array:
	return QuickMatchModel.play(team_for(fixture["home"]), team_for(fixture["away"]), format.rules_profile, _seed(fixture))

func _seed(fixture: Dictionary) -> int:
	return absi(hash([tournament_seed, preset, str(fixture["key"])]))
