class_name TrainingPlanCommand
extends RefCounted

## The manager sets a training plan (A2, decision 84): the club's, or one player's own.
## Plain data (seam 1): ids and shares, never objects. CareerLoop.submit() takes its
## to_dict(); `check` says why it can't be applied, `apply` applies it to the world.
## An empty plan goes back to the default: the assistant's for a club, the club's for a player.

const TYPE := "training_plan"

var club_id: String = ""
## "" for the whole club.
var athlete_id: String = ""
## Area -> share (TrainingModel.AREAS), adding up to 1; {} for the default.
var plan: Dictionary = {}

static func make(club: String, new_plan: Dictionary, athlete: String = "") -> TrainingPlanCommand:
	var command := TrainingPlanCommand.new()
	command.club_id = club
	command.plan = new_plan.duplicate()
	command.athlete_id = athlete
	return command

func to_dict() -> Dictionary:
	return {"type": TYPE, "club": club_id, "athlete": athlete_id, "plan": plan.duplicate()}

static func from_dict(data: Dictionary) -> TrainingPlanCommand:
	var plan_data: Variant = data.get("plan", {})
	return make(str(data.get("club", "")), plan_data if plan_data is Dictionary else {}, str(data.get("athlete", "")))

## "" if it can be applied to `world`, otherwise why not.
func check(world: SimulationWorldState) -> String:
	var club := _club(world)
	if club == null:
		return "there is no club %s" % club_id
	if athlete_id != "" and _athlete(club) == null:
		return "%s is not in the squad" % athlete_id
	if plan.is_empty():
		return ""
	return TrainingModel.validate(plan)

## Applies it to `world`. Returns "" or why not.
func apply(world: SimulationWorldState) -> String:
	var problem := check(world)
	if problem != "":
		return problem
	var club := _club(world)
	var stored := {}
	for area in plan:
		stored[str(area)] = float(plan[area])
	if athlete_id == "":
		club.training_plan = stored
	elif stored.is_empty():
		club.training_overrides.erase(athlete_id)
	else:
		club.training_overrides[athlete_id] = stored
	return ""

func _club(world: SimulationWorldState) -> ClubData:
	for club in world.clubs:
		if club.id == club_id:
			return club
	return null

func _athlete(club: ClubData) -> AthleteData:
	if club.team == null:
		return null
	for athlete in club.team.match_players:
		if athlete.athlete_id == athlete_id:
			return athlete
	return null
