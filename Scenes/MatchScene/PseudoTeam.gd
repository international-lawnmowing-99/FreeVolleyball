extends RefCounted
class_name  PseudoTeam

# a team that copies the information of another team so it can rotate without
# actually changing the game situation - in order to display potential future
# rotations

var setter:Athlete
var middleBack:Athlete
var outsideBack:Athlete
var oppositeHitter:Athlete
var middleFront:Athlete
var outsideFront:Athlete
var libero:Athlete
var originalRotation1Player:Athlete

var pseudoLeftBlocker:Athlete
var pseudoRightBlocker:Athlete
var pseudoMiddleBlocker:Athlete

var server:int = 0

var is_libero_on_court:bool
var is_next_to_spike:bool

var court_players = []
var bench_players = []

func CopyTeam(team:TeamNode):
	court_players = team.courtPlayerNodes.duplicate(false)
	bench_players = team.benchPlayerNodes.duplicate(false)

	libero = team.libero

	server = team.server
	originalRotation1Player = team.originalRotation1Player
	is_libero_on_court = team.data.is_libero_on_court

	for athlete in court_players:
		athlete.pseudoRotationPosition = athlete.stats.rotation_position

	for athlete in bench_players:
		athlete.pseudoRotationPosition = athlete.stats.rotation_position

func PseudoRotate():
	server += 1
	if server >= 6:
		server = 0

	for athlete in court_players:
		if athlete.pseudoRotationPosition == 1:
			athlete.pseudoRotationPosition = 6
		else:
			athlete.pseudoRotationPosition -= 1

	#CheckForScheduledSubs()

	#CachePlayers()
	#CheckForLiberoChange()
	CachePlayers()



func CachePlayers():
	for player in court_players:
		#Console.AddNewLine("Athlete: " + player.stats.last_name + ": " + str(player.pseudoRotationPosition))
		if player.stats.role == Enums.Role.Setter:
			setter = player
		elif player.stats.role == Enums.Role.Middle && AthleteWouldBeFrontCourt(player):
			middleFront = player
		elif player.stats.role == Enums.Role.Middle && !AthleteWouldBeFrontCourt(player):
			middleBack = player
		elif player.stats.role == Enums.Role.Outside && AthleteWouldBeFrontCourt(player):
			outsideFront = player
		elif player.stats.role == Enums.Role.Outside && !AthleteWouldBeFrontCourt(player):
			outsideBack = player
		elif player.stats.role == Enums.Role.Opposite:
			oppositeHitter = player

func PseudoSub(outgoing:Athlete, incoming:Athlete):
	if outgoing == originalRotation1Player:
		originalRotation1Player = incoming

	var outgoingIndex = court_players.find(outgoing)
	if outgoingIndex == -1:
		print("Not found outgoing player: " + outgoing.name)
		for lad in court_players:
			print ("court: " + lad.name + " " + str(lad.stats.rotation_position))
		for lad in bench_players:
			print ("bench: " + lad.name)
	court_players.erase(outgoing)

	var incomingIndex = bench_players.find(incoming)
	if incomingIndex == -1:
		print("Not found outgoing player: " + incoming.name)
		for lad in court_players:
			print ("court: " + lad.name)
		for lad in bench_players:
			print ("bench: " + lad.name)
	bench_players.erase(incoming)


	incoming.pseudoRotationPosition = outgoing.pseudoRotationPosition
	outgoing.pseudoRotationPosition = -1

	court_players.insert(outgoingIndex, incoming)
	bench_players.insert(incomingIndex, outgoing)

func CheckForLiberoChange():
	if is_libero_on_court && libero.FrontCourt():
		PseudoSub(libero, bench_players[0])
		is_libero_on_court = false

	if !is_libero_on_court && middleBack:
			PseudoSub(middleBack, libero)
			is_libero_on_court = true

func PseudoCacheBlockers(teamServing:bool):
	if teamServing:
		pseudoLeftBlocker = outsideFront
		pseudoMiddleBlocker = middleFront
		if AthleteWouldBeFrontCourt(setter):
			pseudoRightBlocker = setter
		else:
			pseudoRightBlocker = oppositeHitter

func AthleteWouldBeFrontCourt(athlete:Athlete):
	if (athlete.pseudoRotationPosition == 1 || athlete.pseudoRotationPosition>4):
		return false
	else:
		return true
