extends Control
class_name PlayerStatsTable

var playerStatsRow = preload("res://Scenes/MatchScene/MatchUI/PlayerStatsRow.tscn")
@onready var rows = $ScrollContainer/Rows
var matchPlayerstatsRows = []
var match_players:Array[AthleteStats] = []
var selectedPlayers:Array[AthleteStats] = []

var firstNamesAscending:bool = false
var lastNamesAscending:bool = false
var spikeHeightAscending:bool = false
var blockHeightAscending:bool = false
var serveAscending:bool = false
var spikeAscending:bool = false
var receiveAscending:bool = false
var setAscending:bool = false
var staminaAscending:bool = false

func clear():
	matchPlayerstatsRows.clear()
	match_players.clear()
	for lad in selectedPlayers:
		lad.uiSelected = false
	selectedPlayers.clear()
	for entry in rows.get_children():
		entry.queue_free()

func PopulateTable(team:TeamData):
	if team is NationalTeam:
		for player in team.nationalPlayers:
			match_players.append(player)
			var newRow:PlayerStatsRow = playerStatsRow.instantiate()
			newRow.playerStatsTable = self
			rows.add_child(newRow)
			newRow.DisplayPlayer(player)
			newRow.clubOrInternational = Enums.ClubOrInternational.International
			matchPlayerstatsRows.append(newRow)

	else:
		for player in team.match_players:
			match_players.append(player)
			var newRow:PlayerStatsRow = playerStatsRow.instantiate()
			newRow.playerStatsTable = self

			rows.add_child(newRow)
			player.uiSelected = true
			newRow.DisplayPlayer(player)

			newRow.clubOrInternational = Enums.ClubOrInternational.Club
			matchPlayerstatsRows.append(newRow)
			newRow._on_selected_pressed()

func _on_selected_pressed():
	match_players.sort_custom(func(a,b): return a.uiSelected > b.uiSelected)

	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func _on_first_name_pressed():
	if firstNamesAscending:
		match_players.sort_custom(func(a,b): return a.first_name > b.first_name)
	else:
		match_players.sort_custom(func(a,b): return a.first_name < b.first_name)

	firstNamesAscending = !firstNamesAscending

	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])


func _on_last_name_pressed():
	if lastNamesAscending:
		match_players.sort_custom(func(a,b): return a.last_name > b.last_name)
	else:
		match_players.sort_custom(func(a,b): return a.last_name < b.last_name)

	lastNamesAscending = !lastNamesAscending

	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])


func _on_spike_height_pressed():
	if spikeHeightAscending:
		match_players.sort_custom(func(a,b): return a.spike_height > b.spike_height)
	else:
		match_players.sort_custom(func(a,b): return a.spike_height < b.spike_height)

	spikeHeightAscending = !spikeHeightAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func _on_block_height_pressed():
	if blockHeightAscending:
		match_players.sort_custom(func(a,b): return a.block_height > b.block_height)
	else:
		match_players.sort_custom(func(a,b): return a.block_height < b.block_height)

	blockHeightAscending = !blockHeightAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func _on_serve_pressed():
	if serveAscending:
		match_players.sort_custom(func(a,b): return a.serve > b.serve)
	else:
		match_players.sort_custom(func(a,b): return a.serve < b.serve)

	serveAscending = !serveAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func _on_spike_pressed():
	if spikeAscending:
		match_players.sort_custom(func(a,b): return a.spike > b.spike)
	else:
		match_players.sort_custom(func(a,b): return a.spike < b.spike)

	spikeAscending = !spikeAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func _on_receive_pressed():
	if receiveAscending:
		match_players.sort_custom(func(a,b): return a.reception > b.reception)
	else:
		match_players.sort_custom(func(a,b): return a.reception < b.reception)

	receiveAscending = !receiveAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])


func _on_set_pressed():
	if setAscending:
		match_players.sort_custom(func(a,b): return a.set > b.set)
	else:
		match_players.sort_custom(func(a,b): return a.set < b.set)

	setAscending = !setAscending
	for i in matchPlayerstatsRows.size():
		matchPlayerstatsRows[i].DisplayPlayer(match_players[i])

func SelectUnselectAthlete(athlete:AthleteStats):
	if athlete in selectedPlayers:
		selectedPlayers.erase(athlete)
	else:
		selectedPlayers.append(athlete)
