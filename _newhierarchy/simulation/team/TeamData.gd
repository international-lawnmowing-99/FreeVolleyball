extends Resource
class_name TeamData

# Anything we might want to save goes in here
@export var team_name:String
@export var team_strategy:TeamStrategy = TeamStrategy.new(self)
#@export var nation:String
@export var is_human:bool = false
@export var is_libero_on_court:bool
@export var is_next_to_spike:bool
@export var mark_undo_changes_to_roles:bool
@export var match_players:Array[AthleteData] = []
@export var court_players:Array[AthleteData] = []
@export var bench_players:Array[AthleteData] = []
## E2: players in the squad who can't play yet (Italy's late registrations: Registrations.gd).
## Not saved here: the world's registrations rebuild it on load.
var unavailable: Dictionary = {}
@export var rotations_elapsed:int = 0

## Legacy UI selection state (a PlayerChoiceState). Typed as Resource so the
## simulation doesn't depend on the legacy UI/world scripts; old saves still load.
@export var player_choice_state: Resource

@export var team_lineup_weight_profile: TeamLineupWeightProfile
## The team's playing system. New teams start with the built-in 5-1, which describes
## what the simulation does today (the sim reads it from M5d on).
@export var active_system: TeamSystem = RoleTemplates.five_one_system()


func _init() -> void:
	if team_strategy == null:
		team_strategy = TeamStrategy.new(self)
	else:
		team_strategy.team_data = self

	if team_lineup_weight_profile == null:
		team_lineup_weight_profile = TeamLineupWeightProfile.new()
	if active_system == null:
		active_system = RoleTemplates.five_one_system()
	active_system.initialise_default_roles()
	team_strategy.configure_system(active_system)

## Legacy entry point, still used by GameWorld, Nation and NewMatchData, which pass
## their own athlete subclass's constructor as `make_athlete`.
## Prefer populate_squad(), which takes an explicit RNG.
func populate(_playerChoiceState, first_names:Array[String], last_names:Array[String], make_athlete: Callable = Callable(),
		rng: RandomNumberGenerator = null):
	player_choice_state = _playerChoiceState
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	populate_squad(rng, first_names, last_names, AthleteGenerator.DEFAULT_SQUAD_SIZE, make_athlete)

## Generates a squad with AthleteGenerator and picks a starting lineup.
## Does nothing (with a warning) if the team already has players.
func populate_squad(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String],
		count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE, make_athlete: Callable = Callable()) -> void:
	if match_players.size() != 0:
		push_warning("Not generating players for %s: squad already has %d." % [team_name, match_players.size()])
		return
	match_players.append_array(AthleteGenerator.generate_squad(rng, first_names, last_names, count, make_athlete))
	select_starting_lineup()

func select_starting_lineup() -> void:
	if team_strategy == null:
		team_strategy = TeamStrategy.new(self)
	else:
		team_strategy.team_data = self
	team_strategy.configure_system(active_system)

	var available: Array[AthleteData] = match_players
	if not unavailable.is_empty():
		available = match_players.filter(func(a: AthleteData) -> bool: return not unavailable.has(a))
	var selected: Array[AthleteData] = team_strategy.select_starting_lineup(available)
	if not is_human:
		selected = _rest_niggled(available, selected)
	court_players = selected
	bench_players.clear()

	for athlete in available:
		if not court_players.has(athlete):
			bench_players.append(athlete)

	_sync_rotation_positions()

## A3.1: an AI club rests its niggled starters when the best six without them is weaker by
## at most InjuryModel.NIGGLE_REST_MARGIN of their overall (a fit replacement near their
## level). Otherwise they play on. Changes nothing for a six with no niggle.
func _rest_niggled(available: Array[AthleteData], selected: Array[AthleteData]) -> Array[AthleteData]:
	var niggled: Array[AthleteData] = []
	for athlete in selected:
		if athlete.niggle_until > 0:
			niggled.append(athlete)
	if niggled.is_empty():
		return selected
	var fit: Array[AthleteData] = available.filter(func(a: AthleteData) -> bool: return not niggled.has(a))
	if fit.size() < 6:
		return selected
	var rested: Array[AthleteData] = team_strategy.select_starting_lineup(fit)
	var margin := 0.0
	for athlete in niggled:
		margin += athlete.overall() * InjuryModel.NIGGLE_REST_MARGIN
	return rested if _sum_overall(selected) - _sum_overall(rested) <= margin else selected

static func _sum_overall(six: Array[AthleteData]) -> float:
	var total := 0.0
	for athlete in six:
		total += athlete.overall()
	return total

func _sync_rotation_positions() -> void:
	for i in range(court_players.size()):
		court_players[i].rotation_position = i + 1

func get_server() -> AthleteData:
	if court_players.is_empty():
		push_error("No court players available for serving.")
		return null

	return court_players[0]
