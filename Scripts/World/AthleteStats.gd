extends Resource
class_name AthleteStats

@export var firstName:String
@export var lastName:String

@export var serve:float
@export var reception:float
@warning_ignore("shadowed_variable_base_class")
@export var set:float
@export var dump:float
@export var spike:float
@export var block:float
@export var shirtNumber:int
@export var imageID:int = 0


@export var speed:float
@export var height:float
@export var digHeight:float
@export var verticalJump:float

@export var reactionTime:float
@export var gameRead:float

@export var power:float
@export var spikeHeight:float
@export var stamina:float
@export var freshness:float = 100.0

@export var standingSetHeight:float
@export var jumpSetHeight:float
@export var blockHeight:float

## Legacy Nation. Typed as Resource so the simulation doesn't pull in the legacy
## world/UI scripts (Nation -> PlayerChoiceState -> GameWorld -> Console). Unused for now.
@export var nation: Resource
@export var team:TeamData


@export var dob:Dictionary
@export var floatServe:float

@export var role:Enums.Role
## Roster role above remains an archetype. This ID selects a reusable tactical
## PlayerRoleDefinition owned by the team, without coupling the player to a
## particular TeamStrategy implementation.
@export var athlete_id: String = ""
## Nation id (NationData.id) the athlete plays for (W2). Empty for athletes made outside a world.
@export var nationality_id: String = ""
@export var role_definition_id: String = ""
@export var rotationPosition:int
@export var uiSelected:bool = false
@export var salary:int
#public int age(System.DateTime timeNow)
#return (int)(timeNow - dob).TotalDays/365;

var matchPassingStats:AthleteMatchPassingStats = AthleteMatchPassingStats.new()

func ensure_athlete_id() -> void:
	if athlete_id.is_empty():
		athlete_id = "athlete-%s" % str(Time.get_ticks_usec())

func SetterEvaluation()->float:
	var eval = set

	if blockHeight > 2.43:
		eval += block / 5

	eval += serve / 10
	return eval

func LiberoEvaluation()->float:
	var eval = reception
	eval += set / 10

	return eval

func MiddleEvaluation()->float:
	var eval = blockHeight * 10 + block
	if blockHeight < 3:
		eval -= (350 - blockHeight*100)

	eval += serve / 10
	eval += spike / 4
#Debug.Log("MiddleEvaluation " + eval + " " + lastName);

	return eval

func OppositeEvaluation()->float:
	var eval = spike
	if spikeHeight < 2.9:
		eval -= 100
	eval += serve / 10
	eval += block / 10

	return eval

func OutsideEvaluation()->float:
	var eval = spike
	if spikeHeight < 2.9:
		eval -= (330 - spikeHeight * 100)
	eval += serve / 10
	eval += block / 10
	eval += reception / 2

	return eval

func SkillTotal()->float:
	return spike + block + set + reception + serve + spikeHeight*100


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
