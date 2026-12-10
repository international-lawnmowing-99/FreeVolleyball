class_name SimulationWorldState
extends RefCounted

var professional_teams: Array[TeamData] = []
var national_teams: Array[TeamData] = []
var leagues: Array = []

var first_names:Array[String] = []
var last_names:Array[String] = []
var nations_text:Array[String] = []

## The world's nations (W1) and what generation made of them (W2–W5). Generation only runs
## when `generation_settings` is set (WorldBootstrapStage), so tools and tests that make a
## bare world stay quick. `players` is every athlete in the world (F4: `AthleteData`), and
## `free_agent_players` those without a club.
var nations: NationCatalogue
var generation_settings: WorldGenerationSettings
var players: Array[AthleteData] = []
var free_agent_players: Array[AthleteData] = []
## Athletes who have retired (A4), oldest retirements first. Kept for history.
var retired_players: Array[AthleteData] = []
var clubs: Array[ClubData] = []
## nation id -> Array[LeagueData], top tier first.
var leagues_by_nation: Dictionary = {}
## nation id -> TeamData.
var national_team_by_nation: Dictionary = {}
## The national teams' competitions, ranking and history (C5); null until the first
## international year is played.
var international_circuit: InternationalCircuit = null
## Continental club competitions and the Club World Championship (C4).
var club_circuit: ClubCircuit = null
## Managers (E4): every club's and national team's, plus any without a job.
var managers: Array[ManagerData] = []
## club id or "national:<nation>" -> manager id.
var manager_of: Dictionary = {}
## Hand-authored sponsors from the injections file (W4b), as plain data, for E3; the one
## marked "default" sponsors clubs that have no other.
var sponsors: Array[Dictionary] = []
## Loans in force (E2, decision 61): plain data, one per athlete (Loans.gd).
var loans: Array[Dictionary] = []
## Late registrations waiting for their round (E2, Registrations.gd).
var late_registrations: Array[Dictionary] = []
## Suspensions still to serve after a disqualification (P6.1, Suspensions.gd).
var suspensions: Array[Dictionary] = []
## Players away on national duty during the club season (C5.4.1, NationalDuty.gd).
var national_duty: Array[Dictionary] = []
## Signings per club in windows that limit them (club|window|opening day -> count; E2).
var window_signings: Dictionary = {}

## The hidden per-save timeout effect (M7c). Drawn once at new game; matches
## take it from here. Null until drawn or loaded.
var timeout_effect: TimeoutEffectModel

## Men's or women's volleyball (F8). Chosen once at new game (G1) and never changed;
## it picks the base RulesProfile for every match in this world.
var gender: RulesProfile.Gender = RulesProfile.Gender.MEN



func _init() -> void:
	load_text()

## Draws the hidden per-save values if this world doesn't have them yet. A
## loaded save keeps its own; nothing is ever redrawn.
func ensure_hidden_traits(rng: RandomNumberGenerator) -> void:
	if timeout_effect == null:
		timeout_effect = TimeoutEffectModel.draw(rng)

## The rules a match in `competition` is played under (F8). Competitions (C2) will
## carry their own overrides; until then the kinds are "" (an ordinary match on the
## world's base profile) and "fivb_senior_event" (14-player squads, two liberos).
func rules_for_competition(competition: String = "") -> RulesProfile:
	match competition:
		"fivb_senior_event":
			return RulesProfile.fivb_senior_event(gender)
		_:
			return RulesProfile.for_gender(gender)

## The whole world as a save (P1, WorldSave).
func create_save_data() -> WorldSaveData:
	return WorldSave.create(self)

## Takes the hidden per-save values and the gender from a save. To load the whole world,
## use WorldSave.restore() or WorldSave.load_from(), which build a new world.
func apply_save_data(save: WorldSaveData) -> void:
	timeout_effect = save.timeout_effect
	gender = save.gender

func load_text():
	var f = FileAccess.open("res://Data/firstNames.txt", FileAccess.READ)
	var g = FileAccess.open("res://Data/lastNames.txt", FileAccess.READ)
	var n = FileAccess.open("res://Data/nationsAndPop.txt", FileAccess.READ)

	while not f.eof_reached():
		var line = f.get_line()
		if line != "\n":
			first_names.append(line)
	while not g.eof_reached():
		last_names.append(g.get_line())
	while not n.eof_reached():
		nations_text.append(n.get_line())

	f.close()
	g.close()
	n.close()
