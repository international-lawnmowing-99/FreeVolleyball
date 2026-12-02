extends RefCounted
class_name RoleLineupValidator

## Checks that every rotation of a system resolves: exactly one primary setter, at most
## one backup, at least one receiver, and no two players on the same receive or defence
## spot. Unusual but legal systems pass.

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

static func _finding(level: String, phase: String, rotation: int, message: String) -> Dictionary:
	return {"level": level, "phase": phase, "rotation": rotation, "message": message}
