class_name AttemptResults
extends RefCounted

## The outcome set of every rally attempt (M2b), as listed in the process flow. Each
## attempt writes exactly one of these into `metadata["result"]`, and the rally engine
## routes the rally on it. Tests check that no other value ever appears.
##
## A fault is recorded only at the moment a rule is broken: a ball-handling error at the
## contact, a ball into the net or outside the antennae as it reaches the net, a net touch
## while blocking, a fourth touch or double contact. A ball heading out, a shank or an
## overpass going out stays in play until it lands ("landing"); until then the other team
## may judge it out and leave it, or play it.

# Serve
const SERVE_IN_PLAY := "in_play"
const SERVE_FAULT := "fault"

# Pass (serve reception and dig)
const PASS_PERFECT := "perfect"
const PASS_PLAYABLE := "playable"
const PASS_SHANK := "shank"
const PASS_FAULT := "fault"
const PASS_ATTACKABLE_OVERPASS := "attackable_overpass"
const PASS_FREE_BALL_OVERPASS := "free_ball_overpass"
const PASS_OVERPASS_OUT := "overpass_out"
## A first contact the player never reached: no contact, so the ball comes down. Not a
## pass outcome, but it is the attempt's record.
const DIG_NOT_REACHED := "not_reached"

# Set
const SET_PERFECT := "perfect"
const SET_IMPERFECT_OWN_SIDE := "imperfect_own_side"
const SET_IMPERFECT_OVER_NET := "imperfect_over_net"
const SET_FAULT := "fault"
## Nobody could set the second ball, so it was played over high and soft (decision 40(b)).
const SET_FREE_BALL_OVER := "free_ball_over"

# Spike
const SPIKE_ERROR := "error"
const SPIKE_IN_PLAY := "in_play"
## M6b (rule 10.3): driven into the net with team touches left and played out of it.
const SPIKE_INTO_NET := "into_net"

# Block
const BLOCK_NO_TOUCH := "no_touch"
const BLOCK_DEFLECTION := "deflection"
const BLOCK_REFLECTION := "reflection"
const BLOCK_KILL := "kill_block"
const BLOCK_ERROR := "blocking_error"
## A touch so light it leaves the attack's flight as it was (decision 19, M3), but the
## blockers touched it last: a ball that then lands out is the attackers' point, and the
## defence, which can't see it, may leave such a ball.
const BLOCK_SNICK := "snick"

# A ball that nobody played comes down (engine record). The team on whose side it lands
# in court loses the point; a ball landing out loses it for whoever touched it last.
const LANDING_IN := "in"
const LANDING_OUT := "out"

const NET_CORD_OVER := "over"

# Touch-rule faults recorded by the engine (M2)
const FAULT_FOUR_TOUCHES := "four_touches"
const FAULT_DOUBLE_CONTACT := "double_contact"
## Rule faults (M6): a player out of rotation order at the serve (7.5), a back-row player
## attacking above the net from the front zone (13.3.3), and an attack above the net off
## a libero's overhand set from the front zone (19.3.1.4, 13.3.6; M6d).
const FAULT_POSITIONAL := "positional"
const FAULT_BACK_ROW_ATTACK := "back_row_attack"
const FAULT_LIBERO_SET_ATTACK := "libero_front_zone_set_attack"
## The server took longer than the serve clock allows (12.4.4, M7b; only when turned on).
const FAULT_SERVE_DELAY := "serve_delay"
## Net faults from the action (M6b): touching the net (11.4.4), a foot across the centre
## line (11.4.3), and a back-row player or libero completing a block (14.6.2, 14.6.3).
const FAULT_NET_TOUCH := "net_touch"
const FAULT_CENTRE_LINE := "centre_line"
const FAULT_ILLEGAL_BLOCK := "illegal_block"
## M6b: attacking a ball before it has crossed into your own space (13.3.1, 11.4.1).
const FAULT_ATTACK_BEYOND_NET := "attack_beyond_net"
## M6b: blocking in the opponents' space before their attack hit (14.6.1, 14.3).
const FAULT_BLOCK_BEYOND_NET := "block_beyond_net"

const PASS_RESULTS: Array[String] = [
	PASS_PERFECT, PASS_PLAYABLE, PASS_SHANK, PASS_FAULT,
	PASS_ATTACKABLE_OVERPASS, PASS_FREE_BALL_OVERPASS, PASS_OVERPASS_OUT,
]

const FIRST_CONTACT_RESULTS: Array[String] = [
	PASS_PERFECT, PASS_PLAYABLE, PASS_SHANK, PASS_FAULT,
	PASS_ATTACKABLE_OVERPASS, PASS_FREE_BALL_OVERPASS, PASS_OVERPASS_OUT, DIG_NOT_REACHED,
]

## Allowed results per `metadata["action"]`.
const BY_ACTION := {
	"serve": [SERVE_IN_PLAY, SERVE_FAULT],
	# One first-contact action (M2d): a reception and a dig share the outcome set, so a
	# serve the receiver can't get to is "not_reached" like a dig.
	"receive": FIRST_CONTACT_RESULTS,
	"dig": FIRST_CONTACT_RESULTS,
	"set": [SET_PERFECT, SET_IMPERFECT_OWN_SIDE, SET_IMPERFECT_OVER_NET, SET_FAULT, SET_FREE_BALL_OVER],
	"spike": [SPIKE_ERROR, SPIKE_IN_PLAY, SPIKE_INTO_NET],
	"block": [BLOCK_NO_TOUCH, BLOCK_SNICK, BLOCK_DEFLECTION, BLOCK_REFLECTION, BLOCK_KILL, BLOCK_ERROR],
	"fault": [FAULT_FOUR_TOUCHES, FAULT_DOUBLE_CONTACT, FAULT_POSITIONAL, FAULT_BACK_ROW_ATTACK, FAULT_LIBERO_SET_ATTACK, FAULT_SERVE_DELAY,
		FAULT_NET_TOUCH, FAULT_CENTRE_LINE, FAULT_ILLEGAL_BLOCK, FAULT_ATTACK_BEYOND_NET, FAULT_BLOCK_BEYOND_NET],
	"landing": [LANDING_IN, LANDING_OUT],
	# A serve clipping the tape and rolling over (engine record; the serve itself is in play).
	"net_cord": [NET_CORD_OVER],
}

## Pass results that send the ball over the net for the other team to play.
const OVERPASS_IN_PLAY: Array[String] = [PASS_ATTACKABLE_OVERPASS, PASS_FREE_BALL_OVERPASS]

static func is_allowed(action: String, result: String) -> bool:
	return BY_ACTION.has(action) and (BY_ACTION[action] as Array).has(result)
