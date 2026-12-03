extends Control
class_name PlayerStatsRow

@onready var first_name:Label = $AllItems/FirstName
@onready var last_name:Label = $AllItems/LastName
@onready var spike_height:Label = $AllItems/SpikeHeight
@onready var block_height:Label = $AllItems/BlockHeight
@onready var serve:Label = $AllItems/Serve
@onready var spike:Label = $AllItems/Spike
@onready var receive:Label = $AllItems/Receive
@onready var setLabel:Label = $AllItems/Set
@onready var stamina:Label = $AllItems/Stamina

@onready var selected:CheckBox = $AllItems/Selected

var athlete:AthleteStats
var playerStatsTable:PlayerStatsTable
var clubOrInternational:Enums.ClubOrInternational = Enums.ClubOrInternational.NotSelected

func DisplayPlayer(_athlete:AthleteStats):
	athlete = _athlete
	first_name.text = athlete.first_name
	last_name.text = athlete.last_name
	spike_height.text = str(int(athlete.spike_height * 100))
	block_height.text = str(int(athlete.block_height * 100))
	serve.text = str(int(athlete.serve))
	spike.text = str(int(athlete.spike))
	receive.text = str(int(athlete.reception))
	setLabel.text = str(int(athlete.set))
	stamina.text = str(int(athlete.serve))

	selected.button_pressed = athlete.uiSelected



func _on_selected_pressed():
	var maxPlayers = 12
	if clubOrInternational == Enums.ClubOrInternational.International:
		maxPlayers = 14
	if selected.button_pressed && playerStatsTable.selectedPlayers.size() >= maxPlayers:
		selected.button_pressed = false
		if clubOrInternational == Enums.ClubOrInternational.International:
			Console.AddNewLine("14 players selected already!")
		else:
			Console.AddNewLine("12 players selected already!")
		return

	if athlete:
		athlete.uiSelected = selected.button_pressed
		playerStatsTable.SelectUnselectAthlete(athlete)
