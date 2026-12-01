extends Attempt
class_name AttackAttempt

## A spike is either an error (net, antenna, out) or in play (M2b). Whether a ball in play
## scores is decided by the block and the dig.
##
## The error chance replaces the old in-bounds roll, which put about half of all attacks
## out and made attack errors end most rallies. It is a placeholder, not calibration:
## M2c makes errors come out of the ball flight, and M10b tunes rates.
const BASE_ERROR_CHANCE: float = 0.06
const SET_DIFFICULTY_ERROR: float = 0.15
const LOW_SKILL_ERROR: float = 0.15
const MIN_ERROR_CHANCE: float = 0.03
const MAX_ERROR_CHANCE: float = 0.5
const ERROR_KIND_WEIGHTS := {"out": 0.5, "net": 0.35, "antenna": 0.15}

func resolve() -> AttackOutcome:
	var outcome := AttackOutcome.new()
	var chosen_option: Dictionary = ctx.chosen_set_option
	var set_difficulty: float = float(chosen_option.get("set_difficulty", 0.45))
	var spike_skill: float = float(actor.spike) if actor != null else 0.0
	var error_chance: float = error_chance_for(spike_skill, set_difficulty)
	var roll := rng.randf()

	outcome.actor = actor
	outcome.success = roll >= error_chance
	outcome.metadata["roll"] = roll
	outcome.metadata["action"] = "spike"
	outcome.metadata["set_difficulty"] = set_difficulty
	outcome.metadata["error_chance"] = error_chance
	outcome.metadata["attack_lane"] = str(chosen_option.get("attack_lane", ""))

	if outcome.success:
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.SPIKE_IN_PLAY
	else:
		outcome.terminal = true
		# An attack error gives the point to the other side.
		outcome.point_winner = ctx.team_without_ball
		outcome.metadata["result"] = AttemptResults.SPIKE_ERROR
		outcome.metadata["error_kind"] = _error_kind()

	return outcome

static func error_chance_for(spike_skill: float, set_difficulty: float) -> float:
	var low_skill: float = clampf(1.0 - spike_skill / 100.0, 0.0, 1.0)
	return clampf(
		BASE_ERROR_CHANCE + set_difficulty * SET_DIFFICULTY_ERROR + low_skill * LOW_SKILL_ERROR,
		MIN_ERROR_CHANCE,
		MAX_ERROR_CHANCE
	)

func _error_kind() -> String:
	var roll: float = rng.randf()
	for kind in ERROR_KIND_WEIGHTS:
		roll -= float(ERROR_KIND_WEIGHTS[kind])
		if roll < 0.0:
			return kind
	return "out"
