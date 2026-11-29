class_name SimulationWorldState
extends RefCounted

var athletes: Array[AthleteData] = []
var professional_teams: Array[TeamData] = []
var national_teams: Array[TeamData] = []
var leagues: Array = []
var free_agents: Array[AthleteData] = []

var firstNames:Array[String] = []
var lastNames:Array[String] = []
var nationsText:Array[String] = []



func _init() -> void:
	LoadText()

func LoadText():
	var f = FileAccess.open("res://Data/firstNames.txt", FileAccess.READ_WRITE)
	var g = FileAccess.open("res://Data/lastNames.txt", FileAccess.READ_WRITE)
	var n = FileAccess.open("res://Data/nationsAndPop.txt", FileAccess.READ)

	while not f.eof_reached():
		var line = f.get_line()
		if line != "\n":
			firstNames.append(line)
	while not g.eof_reached():
		lastNames.append(g.get_line())
	while not n.eof_reached():
		nationsText.append(n.get_line())

	f.close()
	g.close()
	n.close()
