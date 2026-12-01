class_name DigAttempt
extends PassAttempt

## First contact on an attacked ball (M2): a dig by the defending team, or a cover by the
## attacking team when the block sends the ball back.
##
## Two steps. First, does the digger get a playable touch on the ball at all? That depends
## on how hard the attack was, what the block did to it and how far the digger has to
## move. A miss isn't a fault: the ball comes down and the engine records where it lands
## (in court: the other side's point; out: lost by whoever touched it last). Then a touched
## ball is graded and sent to the setter exactly like a serve reception, with the dig's own
## difficulty in place of the serve's.
##
## Dig skill is `reception` for now: AthleteStats has no separate dig rating (F4).

## How much each block result changes the attack the digger faces. "no_touch" is scaled
## up again when nobody was up to block at all.
const BLOCK_RESULT_THREAT := {
	"no_touch": 1.0,
	"deflection": 0.55,
	"reflection": 0.9,
}
const UNBLOCKED_THREAT_SCALE: float = 1.1
## Incoming balls that weren't attacked: an overpass or a set that went over the net.
## Easy to dig whoever sent them.
const FREE_BALL := "free_ball"
const FREE_BALL_THREAT: float = 0.2
const DEFAULT_SPIKE_SKILL: float = 60.0
## Distance a digger covers without penalty, and the cost per metre beyond it.
const FREE_REACH: float = 1.5
const REACH_PENALTY_PER_METRE: float = 0.12
const MIN_TOUCH_CHANCE: float = 0.08
const MAX_TOUCH_CHANCE: float = 0.92

## Metres the digger must move to the ball. The engine fills it in from tracking.
var reach_distance: float = 0.0
## Set by the engine when the rally has hit its length cap: the ball goes down.
var forced_miss: bool = false

var _dig_difficulty: float = 0.5

func resolve() -> AttemptOutcome:
	var threat: float = attack_threat()
	var reach_penalty: float = maxf(reach_distance - FREE_REACH, 0.0) * REACH_PENALTY_PER_METRE
	var skill: float = float(actor.reception) / 100.0 if actor != null else 0.0
	var touch_chance: float = touch_chance_for(skill, threat, reach_penalty)
	_dig_difficulty = clampf(threat * 0.7 + reach_penalty, 0.05, 1.0)
	var touch_roll: float = rng.randf()
	var touched: bool = actor != null and not forced_miss and touch_roll < touch_chance

	var outcome: AttemptOutcome
	if touched:
		outcome = super.resolve()
	else:
		outcome = AttemptOutcome.new()
		outcome.actor = actor
		outcome.success = false
		# Not a fault: the ball comes down and the engine records where it lands, which
		# decides the point (in court, or out off the other team).
		outcome.terminal = false
		outcome.metadata["incoming_ball"] = _serialise_ball_state(ctx.ball_position, ctx.ball_velocity, ctx.ball_topspin)

	outcome.metadata["action"] = "dig"
	outcome.metadata["cover"] = ctx.dig_is_cover
	outcome.metadata["block_result"] = str(ctx.incoming_attack.get("block_result", AttemptResults.BLOCK_NO_TOUCH))
	outcome.metadata["attack_threat"] = threat
	outcome.metadata["reach_distance"] = reach_distance
	outcome.metadata["touch_chance"] = touch_chance
	outcome.metadata["touch_roll"] = touch_roll
	outcome.metadata["dig_difficulty"] = _dig_difficulty
	if forced_miss:
		outcome.metadata["rally_cap"] = true
	if not touched:
		outcome.metadata["result"] = AttemptResults.DIG_NOT_REACHED
	return outcome

## How dangerous the incoming ball is, around 0.2 (a soft deflection) to 1.2 (a clean
## hit from a strong attacker with no block).
func attack_threat() -> float:
	var attack: Dictionary = ctx.incoming_attack
	var block_result: String = str(attack.get("block_result", AttemptResults.BLOCK_NO_TOUCH))
	if block_result == FREE_BALL:
		return FREE_BALL_THREAT
	var spike_skill: float = float(attack.get("spike_skill", DEFAULT_SPIKE_SKILL))
	var set_difficulty: float = float(attack.get("set_difficulty", 0.45))
	var base: float = clampf(spike_skill / 100.0 - set_difficulty * 0.2, 0.2, 1.1)
	var threat: float = base * float(BLOCK_RESULT_THREAT.get(block_result, 1.0))
	if block_result == AttemptResults.BLOCK_NO_TOUCH and bool(attack.get("unblocked", false)):
		threat *= UNBLOCKED_THREAT_SCALE
	return threat

static func touch_chance_for(skill: float, threat: float, reach_penalty: float) -> float:
	return clampf(0.55 + (skill - threat) * 0.8 - reach_penalty, MIN_TOUCH_CHANCE, MAX_TOUCH_CHANCE)

func _receive_difficulty_rating() -> float:
	return _dig_difficulty * 100.0
