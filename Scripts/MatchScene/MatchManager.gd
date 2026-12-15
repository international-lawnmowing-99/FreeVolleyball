extends Node3D

class_name MatchManager

var gameWorld:GameWorld
var newMatch:NewMatchData = preload("res://Scripts/World/NewMatchData.gd").new()

@export var debugCylinder:PackedScene
@export var debugCube:PackedScene
@export var debugSphere:PackedScene
var cube
var cylinder
var sphere

var preMatch:bool = true
var preSet:bool = true

@onready var teamA:TeamNode = $TeamA
@onready var teamB:TeamNode = $TeamB

var timer:Timer
@onready var ball = $ball

@onready var score:ScoreUI = $UI/ScoreCanvasLayer/Score
@onready var preMatchUI:PreMatchUI = $UI/PreMatchUI
@onready var teamInfoUI:TeamInfoUI = $UI/TeamInfoUI
@onready var TESTteamRepresentation = $UI/TeamTacticsUICanvas/TeamTacticsUI/ServeOptionsUI/Athlete1ServeOptionsUI/CourtRepresentationUI
@onready var serveUI = $UI/ServeUI
@onready var teamTacticsUI = $UI/TeamTacticsUICanvas/TeamTacticsUI
@onready var camera = $Camera3D
@onready var teamSubstitutionUI:TeamSubstitutionUI = $UI/TeamInfoUI/TeamSubstitutionUI
@onready var liberoOptionsPanel:LiberoOptionsPanel = $UI/TeamInfoUI/TeamSubstitutionUI/LiberoOptionsPanel
@onready var postMatchUI:PostMatchUI = $UI/PostMatchUI
@export var statsViewerUI:StatsViewerUI

var isTeamAServing:bool
var isPaused:bool = false
var fifthSetSwapSidesCompleted = false

func _init(_gameWorld:GameWorld = null):
	gameWorld = _gameWorld
	print("Match Manager Constructor")

func _ready():
	UiLayout.stretch_to_legacy_base(get_window())  # U0.1: its UI is laid out for 1920×1080
	ball.mManager = self
	ball.blockResolver.mManager = self

	cube = debugCube.instantiate()
	cylinder = debugCylinder.instantiate()
	sphere = debugSphere.instantiate()
	add_child(cube)
	add_child(sphere)
	add_child(cylinder)

	if !gameWorld:
		gameWorld = GameWorld.new()
		var now = Time.get_ticks_msec()
		gameWorld.GenerateDefaultWorld(false)
		var later = Time.get_ticks_msec()
		print(str(later - now) + "ms generate world")


	preMatchUI.Init(self)

	camera._gui.LockCamera()

	print("Match Manager ready")

func ConfirmTeams():
	print("Confirm Teams Called")
	teamA.Init(self)
	teamB.Init(self)

	teamA.process_mode = Node.PROCESS_MODE_INHERIT
	teamB.process_mode = Node.PROCESS_MODE_INHERIT
	teamA.set_process(true)
	teamB.set_process(true)

	score.teamANameText.text = teamA.data.team_name
	score.teamBNameText.text = teamB.data.team_name

	for athlete:Athlete in teamA.courtPlayerNodes:
		if athlete.stats.rotation_position == 1:
			teamA.originalRotation1Player = athlete
			Console.AddNewLine("Orig rot 1 for teamA is: " + teamA.originalRotation1Player.stats.last_name)
		if athlete.stats.role != Enums.Role.Libero:
			athlete.substitutionInfo.startingRotationPosition = athlete.stats.rotation_position
			#Console.AddNewLine(athlete.stats.last_name + " starting in position " + str(athlete.substitutionInfo.startingRotationPosition))
		else:
			#		?????????????????????????????????????????
			#		?????????????????????????????????????????
			athlete.substitutionInfo.startingRotationPosition = athlete.stats.rotation_position
			#Console.AddNewLine(athlete.stats.last_name + " starting in position " + str(athlete.stats.rotation_position))

	for athlete:Athlete in teamB.courtPlayerNodes:
		if athlete.stats.rotation_position == 1:
			teamB.originalRotation1Player = athlete

		if athlete.stats.role != Enums.Role.Libero:
			athlete.substitutionInfo.startingRotationPosition = athlete.stats.rotation_position
			#Console.AddNewLine(athlete.stats.last_name + " starting in position " + str(athlete.substitutionInfo.startingRotationPosition))
		else:
			athlete.substitutionInfo.startingRotationPosition = athlete.stats.rotation_position
			#Console.AddNewLine(athlete.stats.last_name + " starting in position " + str(athlete.stats.rotation_position))

	if preMatchUI.usingAcceleratedStart:
		teamA.teamCaptain = teamA.matchPlayerNodes[randi_range(0, teamA.matchPlayerNodes.size() - 1)]

	teamB.teamCaptain = teamB.matchPlayerNodes[randi_range(0, teamB.matchPlayerNodes.size() - 1)]


	for athlete:Athlete in teamA.courtPlayerNodes:
		assert(athlete.substitutionInfo.startingRotationPosition != -1)


func StartMatch():
	preMatch = false
	preSet = false

	if newMatch.isTeamAServing:
		isTeamAServing = true
		teamA.data.is_next_to_spike = true
		teamB.data.is_next_to_spike = false
		teamA.stateMachine.SetCurrentState(teamA.preserviceState)
		teamB.stateMachine.SetCurrentState(teamB.prereceiveState)
	else:
		teamA.data.is_next_to_spike = false
		teamB.data.is_next_to_spike = true
		teamA.stateMachine.SetCurrentState(teamA.prereceiveState)
		teamB.stateMachine.SetCurrentState(teamB.preserviceState)

	teamTacticsUI.Init(teamA, teamB)
	liberoOptionsPanel.Init(teamA)

	$UI/TeamInfoUI.InitialiseOnCourtPlayerUI()
	statsViewerUI.Init()
	camera._gui.UnlockCamera()

func StartSet():
	preSet = false
	if isTeamAServing:
		teamA.stateMachine.SetCurrentState(teamA.preserviceState)
		teamB.stateMachine.SetCurrentState(teamB.prereceiveState)
	else:
		teamB.stateMachine.SetCurrentState(teamB.preserviceState)
		teamA.stateMachine.SetCurrentState(teamA.prereceiveState)

func BallOverNet(hitByTeamA:bool):
	teamA.data.is_next_to_spike = !teamA.data.is_next_to_spike
	teamB.data.is_next_to_spike = !teamB.data.is_next_to_spike

	if hitByTeamA:
		ball.wasLastTouchedByA = true
		teamA.stateMachine.SetCurrentState(teamA.defendState)
		teamB.stateMachine.SetCurrentState(teamB.receiveState)
	else:
		ball.wasLastTouchedByA = false
		teamB.stateMachine.SetCurrentState(teamB.defendState)
		teamA.stateMachine.SetCurrentState(teamA.receiveState)

func BallReceived(receivedByTeamA:bool):
	if receivedByTeamA:
		teamA.stateMachine.SetCurrentState(teamA.setState)
		teamB.defendState.EvaluateOppositionPass(teamA)
	else:
		teamB.stateMachine.SetCurrentState(teamB.setState)
		teamA.defendState.EvaluateOppositionPass(teamA)

func BallSet(setByTeamA:bool):
	if setByTeamA:
		teamA.stateMachine.SetCurrentState(teamA.spikeState)
		teamB.defendState.ReactToSet(teamB)
	else:
		teamB.stateMachine.SetCurrentState(teamB.spikeState)
		teamA.defendState.ReactToSet(teamA)

func BallSpiked(spikedByTeamA:bool):
	if spikedByTeamA:
		teamB.AttemptBlock(teamA.chosenSpiker)
	else:
		teamA.AttemptBlock(teamB.chosenSpiker)

func _input(_event):
#	if Input.is_action_just_pressed("ui_accept"):
#		teamA.stateMachine.SetCurrentState(teamA.prereceiveState)
#		teamB.stateMachine.SetCurrentState(teamB.preserviceState)
	if Input.is_key_pressed(KEY_Z) && !preSet:
		PointToTeamA()
	elif Input.is_key_pressed(KEY_C) && !preSet:
		PointToTeamB()

	if Input.is_key_pressed(KEY_F2):
		if isPaused:
			UnPause()
		else:
			Pause()


func PointToTeamA():
	ball.inPlay = false
	# We're already waiting to watch a ball go out of bounds, stop that and start waiting again
	if timer != null:
		CheckForFifthSetSideSwap()
		timer.free()

	if !isTeamAServing:
		teamA.Rotate()

	isTeamAServing = true

	score.PointToTeamA()

	Console.AddNewLine("=============================================================")
	Console.AddNewLine("Point: Score is " + score.teamAScoreText.text + ":" + score.teamBScoreText.text)
	Console.AddNewLine("=============================================================")

	teamA.data.is_next_to_spike = false
	teamB.data.is_next_to_spike = true

	#teamA celebrate, watch the ball bounce
	teamA.Chill()
	teamB.Chill()

	timer = Timer.new()
	add_child(timer)
	timer.start(1.0)
	await timer.timeout
	if !preSet:
		#Console.AddNewLine("timeout ", Color.RED)
		teamA.stateMachine.SetCurrentState(teamA.preserviceState)
		teamB.stateMachine.SetCurrentState(teamB.prereceiveState)
		ball.inPlay = false

		CheckForFifthSetSideSwap()
	timer.queue_free()


func PointToTeamB():
	ball.inPlay = false
	# We're already waiting to watch a ball go out of bounds, stop that and start waiting again
	if timer != null:
		CheckForFifthSetSideSwap()
		timer.free()

	if isTeamAServing:
		teamB.Rotate()

	isTeamAServing = false

	score.PointToTeamB()

	Console.AddNewLine("=============================================================")
	Console.AddNewLine("Point: Score is " + score.teamAScoreText.text + ":" + score.teamBScoreText.text)
	Console.AddNewLine("=============================================================")

	teamB.data.is_next_to_spike = false
	teamA.data.is_next_to_spike = true

	#teamB celebrate, watch the ball bounce
	teamA.Chill()
	teamB.Chill()

	timer = Timer.new()
	add_child(timer)
	timer.start(1.0)
	await timer.timeout

	if !preSet:
		teamA.stateMachine.SetCurrentState(teamA.prereceiveState)
		teamB.stateMachine.SetCurrentState(teamB.preserviceState)
		ball.inPlay = false

		CheckForFifthSetSideSwap()

	timer.queue_free()

func NewSet():
	teamA.Chill()
	teamB.Chill()

	if score.teamASetScore == 2 && score.teamBSetScore == 2:
		preMatchUI.toss.Init(true, self)
		preMatchUI.show()
		preMatchUI.toss.show()


	# If an even number of sets have been completed, the original team serves first
	#Console.AddNewLine(str(score.teamASetScore + score.teamBSetScore) + " score.teamASetScore + score.teamBSetScore")
	#Console.AddNewLine(str((score.teamASetScore + score.teamBSetScore) % 2) + " (score.teamASetScore + score.teamBSetScore) % 2")
	if (score.teamASetScore + score.teamBSetScore) % 2 == 0:
		isTeamAServing = newMatch.isTeamAServing
	else:
		isTeamAServing = !newMatch.isTeamAServing

	Console.AddNewLine(str(isTeamAServing) + " isTeamAServing", Color.RED)
	camera._gui.LockCamera()
	preSet = true
	teamA.numberOfSubsUsed = 0
	teamB.numberOfSubsUsed = 0

	teamInfoUI.show()
	teamInfoUI.onCourPlayers.hide()
	teamSubstitutionUI.show()
	teamSubstitutionUI.EnableRotate()
	teamSubstitutionUI.Refresh()
	RotateTheBoard()
	#reset everyone and allow lineup changes
	pass

func GameOver(teamAWon:bool):
	postMatchUI.Show(score)
	preSet = true
	if teamAWon:
		#celebrate
		teamA.stateMachine.SetCurrentState(teamA.celebrateState)
		teamB.stateMachine.SetCurrentState(teamB.commiserateState)
		pass
	else:
		teamB.stateMachine.SetCurrentState(teamB.celebrateState)
		teamA.stateMachine.SetCurrentState(teamA.commiserateState)
		pass

func RotateTheBoard():
	RotateAroundOrigin($Lights, PI)
	RotateAroundOrigin($ZoneOut, PI)
	RotateAroundOrigin($Building, PI)
	RotateAroundOrigin($ZoneOut, PI)

func RotateAroundOrigin(node3D, angle):
	#https://godotengine.org/qa/34248/rotate-around-a-fixed-point-in-3d-space
	var pivot_point = Vector3.ZERO
	# pivot_radius is the vector from the pivot
	# to the starting position of the object being rotated.
	# this is where the object is relative to the pivot before
	# rotation has been applied.
	var pivot_radius = node3D.position - pivot_point
	# create a transform centred at the pivot
	var pivot_transform = Transform3D(transform.basis, pivot_point) #Is this constructor right?? Or just lucky because this object is at (0,0,0)?
	# first we rotate our transform.
	# Because the axes are rotated,
	# translations will happen along those rotated axes.
	# so we can translate it using pivot_radius.
	# the position moves the object away from the
	# centre of the pivot_transform.
	node3D.transform = pivot_transform.rotated(Vector3.UP, node3D.transform.basis.get_euler().y + angle).translated(pivot_radius)
	print(str(node3D.transform.basis.get_euler()) + "  rotating around origin")

func Pause():
	Engine.time_scale = 0
	isPaused = true
	Console.AddNewLine("Game Paused - F2 to unpause")

func UnPause():
	Engine.time_scale = 1
	isPaused = false
	Console.AddNewLine("Game unpaused")

func BallBlocked(spikedByA:bool):
	await get_tree().create_timer(.25).timeout

	if spikedByA:
		teamA.stateMachine.SetCurrentState(teamA.receiveState)
		teamB.stateMachine.SetCurrentState(teamB.defendState)
	else:
		teamB.stateMachine.SetCurrentState(teamB.receiveState)
		teamA.stateMachine.SetCurrentState(teamA.defendState)

func PrepareLocalTeamObjects(newMatchData:NewMatchData):
	newMatch = newMatchData
	teamA.data = gameWorld.GetTeam(newMatch.aChoiceState, newMatch.clubOrInternational)
	teamB.data = gameWorld.GetTeam(newMatch.bChoiceState, newMatch.clubOrInternational)

	if teamA.data == teamB.data:
		teamB.data = teamB.data.duplicate(false)

	gameWorld.PopulateTeam(newMatch.aChoiceState, teamA.data)
	gameWorld.PopulateTeam(newMatch.bChoiceState, teamB.data)

	teamA.data.is_human = true
	teamB.data.is_human = false
	teamB.flip = -1

	teamA.defendState.otherTeam = teamB
	teamB.defendState.otherTeam = teamA


func CheckForFifthSetSideSwap():
	if fifthSetSwapSidesCompleted:
		return
	if score.teamASetScore == 2 && score.teamBSetScore == 2:
		if score.teamAScore == 8 || score.teamBScore == 8:
			Console.AddNewLine("\n\n\nIt's the 5th set, swapping sides at 8 points\n\n\n")
			RotateTheBoard()
			fifthSetSwapSidesCompleted = true
