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

## The hidden per-save timeout effect (M7c). Drawn once at new game; matches
## take it from here. Null until drawn or loaded.
var timeout_effect: TimeoutEffectModel



func _init() -> void:
	LoadText()

## Draws the hidden per-save values if this world doesn't have them yet. A
## loaded save keeps its own; nothing is ever redrawn.
func ensure_hidden_traits(rng: RandomNumberGenerator) -> void:
	if timeout_effect == null:
		timeout_effect = TimeoutEffectModel.draw(rng)

func create_save_data() -> WorldSaveData:
	var save := WorldSaveData.new()
	save.timeout_effect = timeout_effect
	return save

func apply_save_data(save: WorldSaveData) -> void:
	timeout_effect = save.timeout_effect

func LoadText():
	var f = FileAccess.open("res://Data/firstNames.txt", FileAccess.READ)
	var g = FileAccess.open("res://Data/lastNames.txt", FileAccess.READ)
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
