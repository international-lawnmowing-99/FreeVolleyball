extends AthleteData
class_name AthleteStats

## Legacy athlete (the 3D match scene and management UI). Since F4 it extends the
## simulation's `AthleteData`, which owns every field the sim reads; this class keeps
## only what the legacy code alone uses, plus the old position evaluations, which
## decision 21 rebuilds rather than ports.

@export var shirtNumber:int
@export var imageID:int = 0
@export var reactionTime:float
@export var power:float
@export var freshness:float = 100.0

## Legacy Nation. Typed as Resource so the simulation doesn't pull in the legacy
## world/UI scripts (Nation -> PlayerChoiceState -> GameWorld -> Console). Unused for now.
@export var nation: Resource
@export var team:TeamData

@export var dob:Dictionary
@export var floatServe:float

@export var role:Enums.Role
@export var role_definition_id: String = ""
@export var uiSelected:bool = false
@export var salary:int

var matchPassingStats:AthleteMatchPassingStats = AthleteMatchPassingStats.new()

func ensure_athlete_id() -> void:
	if athlete_id.is_empty():
		athlete_id = "athlete-%s" % str(Time.get_ticks_usec())

func SetterEvaluation()->float:
	var eval = set

	if block_height > 2.43:
		eval += block / 5

	eval += serve / 10
	return eval

func LiberoEvaluation()->float:
	var eval = reception
	eval += set / 10

	return eval

func MiddleEvaluation()->float:
	var eval = block_height * 10 + block
	if block_height < 3:
		eval -= (350 - block_height*100)

	eval += serve / 10
	eval += spike / 4
#Debug.Log("MiddleEvaluation " + eval + " " + last_name);

	return eval

func OppositeEvaluation()->float:
	var eval = spike
	if spike_height < 2.9:
		eval -= 100
	eval += serve / 10
	eval += block / 10

	return eval

func OutsideEvaluation()->float:
	var eval = spike
	if spike_height < 2.9:
		eval -= (330 - spike_height * 100)
	eval += serve / 10
	eval += block / 10
	eval += reception / 2

	return eval

func SkillTotal()->float:
	return spike + block + set + reception + serve + spike_height*100


static func SortSet(a,b):
	if a.SetterEvaluation() > b.SetterEvaluation():
		return true
	return false

static func SortLibero(a,b):
	if a.LiberoEvaluation() > b.LiberoEvaluation():
		return true
	return false

static func SortSkill(a,b):
	if a.SkillTotal() > b.SkillTotal():
		return true
	return false

static func SortMiddle(a,b):
	if a.MiddleEvaluation() > b.MiddleEvaluation():
		return true
	return false

static func SortOpposite(a,b):
	if a.OppositeEvaluation() > b.OppositeEvaluation():
		return true
	return false

static func SortOutside(a,b):
	if a.OutsideEvaluation() > b.OutsideEvaluation():
		return true
	return false
