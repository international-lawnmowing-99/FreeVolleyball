extends RefCounted
class_name SystemValidator

## Advice for the system editor: per rotation, front-court players without an attack
## or block, back-court players without a defensive slot, and rotations with no setter
## or receiver. Unusual systems are allowed; these are suggestions.
##
## Reads resolved instructions (role, then exceptions): receive, set and attack in the
## receive phase, block and defence in the defence phase.

const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")
const Phase = RoleException.Phase

static func validate(system: TeamSystem) -> Array[Dictionary]:
	var findings: Array[Dictionary] = []
	if system == null:
		return findings
	system.initialise_default_roles()
	for rotation in range(1, 7):
		var missing_attack: Array[String] = []
		var missing_defence: Array[String] = []
		var missing_block: Array[String] = []
		var receivers: Array[String] = []
		var setters: Array[String] = []
		for slot in range(6):
			var receive := system.instructions_for(slot, rotation, Phase.RECEIVE)
			var defence := system.instructions_for(slot, rotation, Phase.DEFENCE)
			var player_name: String = receive.role_name
			if CourtCoordinateSystem.is_front_court(receive.physical_position):
				if not PlayerRoleDefinition.has_responsibility(receive, "attack"):
					missing_attack.append(player_name)
				if not PlayerRoleDefinition.has_responsibility(defence, "block"):
					missing_block.append(player_name)
			elif not PlayerRoleDefinition.has_responsibility(defence, "defend"):
				missing_defence.append(player_name)
			if PlayerRoleDefinition.has_responsibility(receive, "receive"):
				receivers.append(player_name)
			if PlayerRoleDefinition.has_responsibility(receive, "set"):
				setters.append(player_name)
		if not missing_attack.is_empty():
			findings.append(_finding(rotation, "Attack", "%s are front-court players without Attack designated. Consider selecting Attack for the players who should take attacking responsibility." % ", ".join(missing_attack)))
		if setters.is_empty():
			findings.append(_finding(rotation, "Set", "No setter is designated in this rotation. Consider selecting Set for the player expected to take the second touch."))
		if not missing_defence.is_empty():
			findings.append(_finding(rotation, "Defend", "%s are back-court players without Defend designated. Consider selecting Defend for the players who should cover the back court." % ", ".join(missing_defence)))
		if not missing_block.is_empty():
			findings.append(_finding(rotation, "Block", "%s are front-court players without Block designated. Consider selecting Block for the players who should block." % ", ".join(missing_block)))
		if receivers.is_empty():
			findings.append(_finding(rotation, "Receive", "No receiver is designated in this rotation. Consider selecting Receive for one or more players who should handle the first touch."))
	_check_screening(system, findings)
	for exception in system.exceptions:
		if exception == null:
			continue
		var unknown := exception.unknown_fields()
		if not unknown.is_empty():
			findings.append(_finding(0, "Exception", "An exception for %s changes unknown behaviours (%s); they are ignored." % [TeamSystem.slot_name(exception.slot), ", ".join(unknown)]))
	return findings

## Warns when the system's serving formation would screen the server from a standard
## 5-1 reception in any rotation (M6c, rule 12.5): stand-ins of average height serve at
## the middle of the court, from where each rotation puts the server, a standing float
## and (G4.2) an underarm serve. Struck low, the underarm is the serve a standing group
## can hide, so it is the one an edited serving formation gets warned about.
const SCREENING_SERVES := [["float", 18.0], ["underarm", 10.5]]

static func _check_screening(system: TeamSystem, findings: Array[Dictionary]) -> void:
	var servers := RoleLineupValidator.stand_in_team(system)
	var receivers := RoleLineupValidator.stand_in_team(RoleTemplates.five_one_system())
	var serving_side := -1.0
	for rotation in range(1, 7):
		var server := servers.get_server()
		var screened := false
		for serve in SCREENING_SERVES:
			var origin := CourtGeometry.to_world(servers.strategy.serve_strategy.server_local(server), serving_side)
			origin.y = ServeAttempt.contact_height_for(server, serve[0])
			var target := CourtGeometry.to_world(Vector3(5.0, 0.0, 0.0), -serving_side)
			var velocity := ServeAttempt.intended_velocity(origin, target, serve[1], 0.5, 1.0)
			for _receive_rotation in range(6):
				var players := Screening.line_up(servers, serving_side, receivers, -serving_side)
				if bool(Screening.check(origin, velocity, 1.0, players["screeners"], players["receivers"])["screened"]):
					screened = true
				receivers.rotate_on_sideout()
		if screened:
			findings.append(_finding(rotation, "Serve", "The serving formation stands grouped across the receivers' view of the serve: the referee would call screening (rule 12.5)."))
		servers.rotate_on_sideout()

static func _finding(rotation: int, area: String, message: String) -> Dictionary:
	return {"rotation": rotation, "area": area, "message": message}
