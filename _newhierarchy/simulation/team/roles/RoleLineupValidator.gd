extends RefCounted
class_name RoleLineupValidator

## Checks that every rotation of a system resolves: exactly one primary setter, at most
## one backup, at least one receiver, no two players on the same receive or defence
## spot, and (M6) no overlap in the serving or receiving formation (rule 7.4), which the
## rules would call a positional fault at every serve. Unusual but legal systems pass.

const Preview = preload("res://_newhierarchy/simulation/team/roles/RolePreviewResolver.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

static func validate(system: TeamSystem) -> Array[Dictionary]:
	var findings: Array[Dictionary] = []
	if system == null:
		findings.append(_finding("Error", "Lineup", 0, "All six player slots need a role before the lineup can be resolved."))
		return findings
	system.initialise_default_roles()
	for rotation in range(1, 7):
		var receive := Preview.build_phase(rotation, "receive", system)
		var setting := Preview.build_phase(rotation, "set", system)
		_check_setters(rotation, setting, findings)
		_check_receivers(rotation, receive, findings)
		# Attack and block lanes may deliberately contain more than one player.
		# Only simultaneous receive/defence home positions are hard conflicts.
		for phase in ["receive", "defence"]:
			_check_position_collisions(rotation, phase, Preview.build_phase(rotation, phase, system), findings)
	_check_overlaps(system, findings)
	if findings.is_empty():
		findings.append(_finding("Informational", "Lineup", 0, "All rotations resolve with the supplied responsibilities. Unusual but legal systems are allowed."))
	return findings

static func _check_setters(rotation: int, players: Array[Dictionary], findings: Array[Dictionary]) -> void:
	var primary: Array[String] = []
	var back_row_primary := 0
	var backups: Array[String] = []
	for player in players:
		if Role.has_responsibility(player.instructions, "set"):
			primary.append(player.role_name)
			if not CourtCoordinateSystem.is_front_court(player.physical_position):
				back_row_primary += 1
		if Role.has_responsibility(player.instructions, "backup_setter"): backups.append(player.role_name)
	# Two primary setters resolve when exactly one is in the back row: that one sets (6-2).
	if primary.size() != 1 and not (primary.size() == 2 and back_row_primary == 1):
		findings.append(_finding("Error", "Setting", rotation, "Expected one designated setter for a good pass; found %d (%s)." % [primary.size(), ", ".join(primary)]))
	if backups.size() > 1:
		findings.append(_finding("Error", "Setting", rotation, "Multiple backup setters create an ambiguous priority: %s." % ", ".join(backups)))
	elif backups.is_empty():
		findings.append(_finding("Warning", "Setting", rotation, "No backup setter is designated if the primary setter receives the first ball."))

static func _check_receivers(rotation: int, players: Array[Dictionary], findings: Array[Dictionary]) -> void:
	var names: Array[String] = []
	for player in players:
		if Role.has_responsibility(player.instructions, "receive"): names.append(player.role_name)
	if names.is_empty():
		findings.append(_finding("Error", "Serve reception", rotation, "No designated receiver is available."))
	elif names.size() == 1:
		findings.append(_finding("Warning", "Serve reception", rotation, "Only %s is designated to receive; this is resolvable but leaves no shared receive responsibility." % names[0]))

static func _check_position_collisions(rotation: int, phase: String, players: Array[Dictionary], findings: Array[Dictionary]) -> void:
	for first in range(players.size()):
		for second in range(first + 1, players.size()):
			var a: Vector3 = players[first].target
			var b: Vector3 = players[second].target
			if a.distance_to(b) < 0.20:
				findings.append(_finding("Error", phase.capitalize(), rotation, "%s and %s have the same resolved court position." % [players[first].role_name, players[second].role_name]))

## Lines a stand-in team up in the system for each rotation, serving and receiving, and
## checks the formations it takes for the serve against the overlap rules. The stand-ins
## have identical, average ratings, so only the system decides where they stand.
static func _check_overlaps(system: TeamSystem, findings: Array[Dictionary]) -> void:
	var match_data := stand_in_team(system)
	for rotation in range(1, 7):
		for serving in [true, false]:
			for fault in RotationOverlap.team_faults(match_data, -1.0, serving):
				var pair: Array = fault["positions"]
				findings.append(_finding("Error", "Serve" if serving else "Serve reception", rotation,
					"Positions %d and %d overlap as the serve is hit (rule %s): a positional fault." % [pair[0], pair[1], fault["rule"]]))
		match_data.rotate_on_sideout()

## A team of six identical, average stand-ins lined up in `system` (rotation 1).
static func stand_in_team(system: TeamSystem) -> TeamMatchData:
	var team := TeamData.new()
	team.team_name = "Validator"
	team.active_system = system
	team.team_strategy.configure_system(system)
	var six: Array[AthleteData] = []
	for slot in range(6):
		var athlete := AthleteData.new()
		athlete.first_name = "Slot"
		athlete.last_name = str(slot + 1)
		athlete.athlete_id = "validator-slot-%d" % slot
		# AthleteData has a `set` rating, which hides Object.set(), so assign directly.
		athlete.serve = 50.0
		athlete.reception = 50.0
		athlete.block = 50.0
		athlete.set = 50.0
		athlete.spike = 50.0
		athlete.dump = 50.0
		athlete.height = 1.9
		athlete.vertical_jump = 0.8
		athlete.speed = 6.5
		athlete.game_read = 0.5
		six.append(athlete)
	team.match_players = six
	team.court_players = six.duplicate()
	team.bench_players.clear()
	return TeamMatchData.new(team)

static func _finding(level: String, phase: String, rotation: int, message: String) -> Dictionary:
	return {"level": level, "phase": phase, "rotation": rotation, "message": message}
