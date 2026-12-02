extends Resource
class_name TeamData

# Anything we might want to save goes in here
@export var teamName:String
@export var teamStrategy:TeamStrategy = TeamStrategy.new(self)
#@export var nation:String
@export var isHuman:bool = false
@export var isLiberoOnCourt:bool
@export var isNextToSpike:bool
@export var markUndoChangesToRoles:bool
@export var matchPlayers:Array[AthleteData] = []
@export var courtPlayers:Array[AthleteData] = []
@export var benchPlayers:Array[AthleteData] = []
@export var rotationsElapsed:int = 0

## Legacy UI selection state (a PlayerChoiceState). Typed as Resource so the
## simulation doesn't depend on the legacy UI/world scripts; old saves still load.
@export var playerChoiceState: Resource

@export var teamLineupWeightProfile: TeamLineupWeightProfile
## The team's playing system. New teams start with the built-in 5-1, which describes
## what the simulation does today (the sim reads it from M5d on).
@export var active_system: TeamSystem = RoleTemplates.five_one_system()


func _init() -> void:
	if teamStrategy == null:
		teamStrategy = TeamStrategy.new(self)
	else:
		teamStrategy.teamData = self

	if teamLineupWeightProfile == null:
		teamLineupWeightProfile = TeamLineupWeightProfile.new()
	if active_system == null:
		active_system = RoleTemplates.five_one_system()
	active_system.initialise_default_roles()
	teamStrategy.configure_system(active_system)

## Legacy entry point, still used by GameWorld, Nation and NewMatchData, which pass
## their own athlete subclass's constructor as `make_athlete`.
## Prefer populate_squad(), which takes an explicit RNG.
func Populate(_playerChoiceState, firstNames:Array[String], lastNames:Array[String], make_athlete: Callable = Callable(),
		rng: RandomNumberGenerator = null):
	playerChoiceState = _playerChoiceState
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	populate_squad(rng, firstNames, lastNames, AthleteGenerator.DEFAULT_SQUAD_SIZE, make_athlete)

## Generates a squad with AthleteGenerator and picks a starting lineup.
## Does nothing (with a warning) if the team already has players.
func populate_squad(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String],
		count: int = AthleteGenerator.DEFAULT_SQUAD_SIZE, make_athlete: Callable = Callable()) -> void:
	if matchPlayers.size() != 0:
		push_warning("Not generating players for %s: squad already has %d." % [teamName, matchPlayers.size()])
		return
	matchPlayers.append_array(AthleteGenerator.generate_squad(rng, first_names, last_names, count, make_athlete))
	select_starting_lineup()

func select_starting_lineup() -> void:
	if teamStrategy == null:
		teamStrategy = TeamStrategy.new(self)
	else:
		teamStrategy.teamData = self
	teamStrategy.configure_system(active_system)

	var selected: Array[AthleteData] = teamStrategy.select_starting_lineup(matchPlayers)
	courtPlayers = selected
	benchPlayers.clear()

	for athlete in matchPlayers:
		if not courtPlayers.has(athlete):
			benchPlayers.append(athlete)

	_sync_rotation_positions()

func _sync_rotation_positions() -> void:
	for i in range(courtPlayers.size()):
		courtPlayers[i].rotationPosition = i + 1

func get_server() -> AthleteData:
	if courtPlayers.is_empty():
		push_error("No court players available for serving.")
		return null

	return courtPlayers[0]
