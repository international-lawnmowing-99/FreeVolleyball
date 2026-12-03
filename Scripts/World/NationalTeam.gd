extends "res://_newhierarchy/simulation/team/TeamData.gd"

class_name NationalTeam
@export var nationalPlayers = []
@export var rankingPoints:int

func _init():
	pass
func SelectNationalTeam():
	if match_players.size() >= 6:
		Console.AddNewLine("Already have a selected national team, skipping autoselect")
		return

	var orderedPlayers = nationalPlayers.duplicate(false)
	orderedPlayers.sort_custom(Callable(AthleteStats,"SortSkill"))
	for i in range(randi_range(10, 14)):
		match_players.append(orderedPlayers[i])
