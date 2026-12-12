class_name SystemPositionEdit
extends RefCounted

## G4.2: one edit to a system's positions, as a serialisable command (seam 1): move a
## player's spot in a rotation's serving formation, put it back to the default, or move
## the setter target. The system editor builds one for each change, asks `problem_with()`
## (the sim's rules, so a refusal reads the same wherever the edit comes from) and applies
## it with `apply_to()` only when that is "". The career checks the whole system again
## when it is saved (`TeamSystem.problem_with()`).
##
## Spots are team-relative metres: x from the net into the team's own half, z towards the
## team's left (CourtGeometry).

const SERVING_SPOT := "serving_spot"
const RESET_SERVING_SPOT := "reset_serving_spot"
const SETTER_TARGET := "setter_target"
const KINDS: Array[String] = [SERVING_SPOT, RESET_SERVING_SPOT, SETTER_TARGET]

var kind: String = SERVING_SPOT
## 1..6, for the serving formation's edits.
var rotation: int = 1
## The court position moved, 2..6 (the server, in 1, is placed by the serve strategy).
var position: int = 2
## The new spot (team-relative; y is ignored).
var spot: Vector3 = Vector3.ZERO

static func serving_spot(at_rotation: int, at_position: int, to: Vector3) -> SystemPositionEdit:
	var edit := SystemPositionEdit.new()
	edit.kind = SERVING_SPOT
	edit.rotation = at_rotation
	edit.position = at_position
	edit.spot = Vector3(to.x, 0.0, to.z)
	return edit

static func reset_serving_spot(at_rotation: int, at_position: int) -> SystemPositionEdit:
	var edit := SystemPositionEdit.new()
	edit.kind = RESET_SERVING_SPOT
	edit.rotation = at_rotation
	edit.position = at_position
	return edit

static func setter_target(to: Vector3) -> SystemPositionEdit:
	var edit := SystemPositionEdit.new()
	edit.kind = SETTER_TARGET
	edit.spot = Vector3(to.x, 0.0, to.z)
	return edit

func to_dict() -> Dictionary:
	var data := {"type": "system_position", "kind": kind}
	if kind != SETTER_TARGET:
		data["rotation"] = rotation
		data["position"] = position
	if kind != RESET_SERVING_SPOT:
		data["spot"] = [spot.x, spot.z]
	return data

## The edit `to_dict()` gave, back from plain data (a save, JSON, another client); null
## when it isn't one. Only the shape is checked here; `problem_with()` checks the rest.
static func from_dict(data: Variant) -> SystemPositionEdit:
	if not data is Dictionary or str(data.get("type", "")) != "system_position":
		return null
	var edit_kind := str(data.get("kind", ""))
	if not KINDS.has(edit_kind):
		return null
	var edit := SystemPositionEdit.new()
	edit.kind = edit_kind
	if edit_kind != SETTER_TARGET:
		if not TeamSystem.is_whole_number(data.get("rotation")) or not TeamSystem.is_whole_number(data.get("position")):
			return null
		edit.rotation = int(data["rotation"])
		edit.position = int(data["position"])
	if edit_kind != RESET_SERVING_SPOT:
		if not TeamSystem.is_spot_data(data.get("spot")):
			return null
		edit.spot = TeamSystem.spot_from_data(data["spot"])
	return edit

## Why this edit can't be made to `system`, or "": a real rotation and position, and the
## formation it leaves legal at the serve (on court, rotation order: rules 7.4, 7.5) or
## the setter target in range.
func problem_with(system: TeamSystem) -> String:
	if system == null:
		return "no system to edit"
	if kind == SETTER_TARGET:
		return TeamSystem.setter_target_problem(spot)
	if rotation < 1 or rotation > 6:
		return "the rotation is 1 to 6"
	if not TeamSystem.SERVING_POSITIONS.has(position):
		return "the serving formation places court positions 2 to 6 (the server stands behind the end line)"
	var spots := system.serving_spots(rotation)
	spots[position] = spot if kind == SERVING_SPOT else TeamSystem.default_serving_spot(position)
	return TeamSystem.serving_spots_problem(rotation, spots)

## Makes the edit (check `problem_with()` first). Returns `problem_with()`'s answer, and
## changes nothing unless it is "".
func apply_to(system: TeamSystem) -> String:
	var problem := problem_with(system)
	if problem != "":
		return problem
	match kind:
		SERVING_SPOT:
			system.set_serving_spot(rotation, position, spot)
		RESET_SERVING_SPOT:
			system.set_serving_spot(rotation, position, TeamSystem.default_serving_spot(position))
		SETTER_TARGET:
			system.set_setter_target(spot)
	return ""
