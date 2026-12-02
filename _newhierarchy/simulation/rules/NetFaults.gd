class_name NetFaults
extends RefCounted

## Net faults that come from the action (M6b, rules 11.2–11.4): touching the net between
## the antennae while playing the ball (11.4.4) and a whole foot across the centre line
## (11.4.3, 11.2.2). Their chance isn't a flat roll: it grows with what makes the action
## hard to control near the net.
##
## - A hitter on a tight set (contact closer to the net than they'd like) drifts into it:
##   both faults rise with how tight the set is, more on a set that was off target.
## - A blocker who had to travel far along the net jumps broad (drifting sideways and
##   forward): both rise with the distance moved to the block.
##
## The numbers are first guesses for M10b to tune: at elite level a team commits a net
## fault every few sets, not every rally.

const HITTER_BASE_NET: float = 0.002
const HITTER_TIGHT_NET: float = 0.05
const HITTER_BASE_LINE: float = 0.0005
const HITTER_TIGHT_LINE: float = 0.02
## An imperfect set adds this much tightness (the hitter adjusts late).
const IMPERFECT_SET_TIGHTNESS: float = 0.15
const BLOCKER_BASE_NET: float = 0.003
const BLOCKER_MOVE_NET: float = 0.02
const BLOCKER_BASE_LINE: float = 0.0005
const BLOCKER_MOVE_LINE: float = 0.008
## A move along the net this long (metres) counts as fully broad.
const BROAD_MOVE: float = 3.0

## {"net": chance, "centre_line": chance} for a hitter meeting the ball `contact_distance`
## metres from the net.
static func hitter_chances(athlete: AthleteStats, contact_distance: float, imperfect_set: bool) -> Dictionary:
	var ideal := SpikeJump.ideal_contact_distance(athlete, false)
	var tightness := clampf((ideal - contact_distance) / maxf(ideal, 0.1), 0.0, 1.0)
	if imperfect_set:
		tightness = clampf(tightness + IMPERFECT_SET_TIGHTNESS, 0.0, 1.0)
	return {
		"net": HITTER_BASE_NET + HITTER_TIGHT_NET * tightness * tightness,
		"centre_line": HITTER_BASE_LINE + HITTER_TIGHT_LINE * tightness * tightness,
		"tightness": tightness,
	}

## {"net": chance, "centre_line": chance} for a blocker who moved `move_along_net` metres.
static func blocker_chances(move_along_net: float) -> Dictionary:
	var broad := clampf(move_along_net / BROAD_MOVE, 0.0, 1.0)
	return {
		"net": BLOCKER_BASE_NET + BLOCKER_MOVE_NET * broad,
		"centre_line": BLOCKER_BASE_LINE + BLOCKER_MOVE_LINE * broad,
		"broad": broad,
	}
