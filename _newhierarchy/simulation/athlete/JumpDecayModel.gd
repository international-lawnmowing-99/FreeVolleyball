class_name JumpDecayModel
extends RefCounted

## Fatigue from jumping, after the process flow's two-phase model (M8).
##
## Load is counted in max-effort jump equivalents. Then:
## 1. The first ~60–85 jumps are close to free. The fitter the athlete
##    (`stamina`, 0–1), the later this phase ends.
## 2. Elastic capacity then falls off sigmoidally (up to ELASTIC_LOSS).
## 3. Underneath, strength is lost slowly and exponentially for every jump
##    beyond the free phase.
## Rest reduces the load exponentially, faster for fitter athletes. The same
## curve covers a timeout, a set break, the bench and the days between matches.
##
## All functions are pure, so the tracker and tests can use them directly. The
## numbers are design choices to be checked against M10b, not research values.

const FREE_JUMPS_MIN := 60.0
const FREE_JUMPS_MAX := 85.0
## Elastic loss reaches half its size this many jumps after the free phase.
const ELASTIC_MID_OFFSET := 25.0
const ELASTIC_SLOPE := 8.0
const ELASTIC_LOSS := 0.12
const STRENGTH_TAU := 1200.0

## Rest time constant in seconds for stamina 0 and 1. Neuromuscular fatigue
## clears over hours, not minutes: a set break gives back a few per cent, a
## night's rest nearly all of it.
const REST_TAU_UNFIT := 7200.0
const REST_TAU_FIT := 3600.0

## How much of the jump capacity loss shows up in each kind of rating.
## Jumping skills lose most; touch skills and speed less.
const JUMP_SKILL_SHARE := 0.6
const TOUCH_SKILL_SHARE := 0.3

## Max-effort jumps an athlete can make before fatigue starts to bite.
static func free_jumps(stamina: float) -> float:
	return lerpf(FREE_JUMPS_MIN, FREE_JUMPS_MAX, clampf(stamina, 0.0, 1.0))

## Fraction (0–1) of fresh jump height left after `load` jump equivalents.
static func jump_capacity(load: float, stamina: float) -> float:
	var free := free_jumps(stamina)
	var elastic := 1.0 - ELASTIC_LOSS / (1.0 + exp(-(load - free - ELASTIC_MID_OFFSET) / ELASTIC_SLOPE))
	var strength := exp(-maxf(0.0, load - free) / STRENGTH_TAU)
	return elastic * strength

## The multiplier for a rating, given the athlete's jump capacity.
static func skill_factor(capacity: float, share: float) -> float:
	return 1.0 - (1.0 - capacity) * share

## Load left after `seconds` of rest.
static func recover(load: float, seconds: float, stamina: float) -> float:
	var tau := lerpf(REST_TAU_UNFIT, REST_TAU_FIT, clampf(stamina, 0.0, 1.0))
	return load * exp(-maxf(0.0, seconds) / tau)
