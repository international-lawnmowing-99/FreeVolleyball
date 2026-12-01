extends RefCounted
class_name RolePreviewResolver

const CourtCoordinates = preload("res://_newhierarchy/simulation/team/roles/CourtCoordinateSystem.gd")
const DefaultSystem = preload("res://_newhierarchy/simulation/team/roles/RoleTacticalSystem.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

## The bridge between declarative roles and a court preview: where each slot goes in a
## preview phase ("receive", "set", "attack", "block" or "defence"), from the system's
## resolved instructions and tactical targets. It reuses the legal rotation anchors but
## deliberately doesn't call the runtime phase-target API (which still holds the old
## hard-coded behaviour until M5d–M5g).
static func build_phase(rotation: int, phase: String, system: TeamSystem, in_system: bool = true) -> Array[Dictionary]:
	var tactical: RoleTacticalSystem = system.tactical_positions if system != null and system.tactical_positions != null else DefaultSystem.new()
	var output: Array[Dictionary] = []
	for slot in range(6):
		var physical_position := TeamSystem.physical_position(slot, rotation)
		var instructions := system.instructions_for(slot, rotation, role_phase(phase), in_system) if system != null else {}
		var start: Vector3 = CourtCoordinates.ROTATION_ANCHORS.get(physical_position, Vector3(7.0, 0.0, 0.0))
		output.append({
			"slot": slot + 1,
			"physical_position": physical_position,
			"role_name": instructions.get("role_name", "Unassigned"),
			"instructions": instructions,
			"start": start,
			"target": _target_for(phase, start, physical_position, instructions, tactical)
		})
	return output

## The exception phase a preview phase belongs to.
static func role_phase(phase: String) -> int:
	if phase in ["block", "defence"]:
		return PlayerRoleException.Phase.DEFENCE
	return PlayerRoleException.Phase.RECEIVE

static func _target_for(phase: String, start: Vector3, physical: int, i: Dictionary, system: RoleTacticalSystem) -> Vector3:
	var front := CourtCoordinates.is_front_court(physical)
	var attack_lane := int(i.get("front_attack_lane", Role.Lane.NONE)) if front else int(i.get("back_attack_lane", Role.Lane.NONE))
	match phase:
		"receive":
			if Role.has_responsibility(i, "receive"):
				return Vector3(max(start.x, 5.4), 0.0, start.z * 0.82)
			match int(i.get("receive_preparation", Role.Preparation.NONE)):
				Role.Preparation.SET_SECOND_BALL:
					return system.second_ball_preparation_target
				Role.Preparation.ATTACK:
					return _attack_target(start, attack_lane, front, system)
			return start
		"set":
			# A backup sets only when the primary can't; it must not be drawn in the
			# setter window at the same time as the primary.
			if Role.has_responsibility(i, "set"):
				return system.setter_target
			return _attack_target(start, attack_lane, front, system)
		"attack":
			return _attack_target(start, attack_lane, front, system)
		"block":
			if front and Role.has_responsibility(i, "block"):
				return system.block_targets.get(int(i.get("block_lane", Role.Lane.NONE)), start)
			return start
		"defence":
			if not front and Role.has_responsibility(i, "defend"):
				return system.defence_targets.get(int(i.get("defensive_slot", Role.DefensiveSlot.NONE)), start)
	return start

static func _attack_target(start: Vector3, lane: int, front: bool, system: RoleTacticalSystem) -> Vector3:
	if lane == Role.Lane.NONE:
		return start
	var targets: Dictionary = system.attack_front_targets if front else system.attack_back_targets
	return targets.get(lane, start)
