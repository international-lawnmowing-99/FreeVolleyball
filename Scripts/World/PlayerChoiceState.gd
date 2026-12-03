extends Resource

class_name PlayerChoiceState

#var clubOrInternational:Enums.ClubOrInternational = Enums.ClubOrInternational.NotSelected
@export var continentIndex:int = -1

# for every continent, which team is selected?
@export var nationIndices:Array[int] = []
# for every [continent][nation on that continent], which club is selected
@export var clubTeamIndices:Array[Array] = []

func _init(gameWorld = GameWorld.new()):
	if !gameWorld.continents:
		gameWorld.GenerateDefaultWorld(false)
	nationIndices.resize(7)
	for i in range(7):
		nationIndices[i] = -1
		var arrayt = []
		arrayt.resize(gameWorld.continents[i].nations.size())
		clubTeamIndices.append(arrayt)

		for j in range(0, gameWorld.continents[i].nations.size()):
			clubTeamIndices[i][j] = -1;

func ChooseRandom(gameWorld, mode):
	var r = RandomNumberGenerator.new()
	r.randomize()

	var state = get_script().new(gameWorld)

	# Every nation is equally likely (decision 14, G0): picking a continent first made each
	# of Antarctica's few nations far likelier than, say, one of Europe's many.
	var totalNations = 0
	for continent in gameWorld.continents:
		totalNations += continent.nations.size()
	var pick = r.randi_range(0, totalNations - 1)
	for i in range(gameWorld.continents.size()):
		var count = gameWorld.continents[i].nations.size()
		if pick < count:
			state.continentIndex = i
			state.nationIndices[i] = pick
			break
		pick -= count
	if mode != Enums.ClubOrInternational.International:
		state.clubTeamIndices[state.continentIndex][state.nationIndices[state.continentIndex]] = \
			r.randi_range(0, gameWorld.continents[state.continentIndex].nations[state.nationIndices[state.continentIndex]].league.size() - 1)
						#(   gameWorld.continents[state.continentIndex].nations[state.nationIndices[state.continentIndex]].league.clubTeams.Count);

	return state
