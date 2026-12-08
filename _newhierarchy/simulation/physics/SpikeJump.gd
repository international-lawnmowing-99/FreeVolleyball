class_name SpikeJump
extends RefCounted

## Where a hitter can meet the ball, from the physics of the spike jump (M2c follow-up).
## The derivation, ranges and assumptions are in docs/spike-contact.md; keep the two in
## step. Pure static functions: no autoloads, no RNG.
##
## In short: the hitter contacts at the top of the jump (maximum height). Whatever
## horizontal speed is left at takeoff carries the body forward by `drift` metres to the
## apex and the same again on the way down, and the body must land without touching the
## net. So the closest safe contact is the drift plus the body's forward reach at landing,
## less how far the hitting hand is ahead of the body at contact. Back-row hitters must
## also take off behind the attack line.

const GRAVITY: float = BallFlight.GRAVITY
## Share of the takeoff kinetic energy kept as horizontal speed, by default and at most.
## Front-row hitters brake hard to jump high; back-row hitters keep more momentum.
const FRONT_HORIZONTAL_SHARE: float = 0.15
const BACK_HORIZONTAL_SHARE: float = 0.2
const MAX_HORIZONTAL_SHARE: float = 0.35
## At landing the knees and chest are this far ahead of the centre of mass, as a fraction
## of standing height (about 0.25 m for a 1.9 m player).
const LANDING_BODY_FRONT_PER_HEIGHT: float = 0.13
## At contact the hitting hand is this far ahead of the centre of mass, as a fraction of
## standing height (the arm reaches up and slightly forward: about 0.23 m at 1.9 m).
const HAND_FORWARD_PER_HEIGHT: float = 0.12
## Gap kept from the net at landing.
const NET_MARGIN: float = 0.05
## How far behind the attack line a back-row hitter takes off.
const BACK_ROW_TAKEOFF_MARGIN: float = 0.3
## Share of the takeoff horizontal speed that ends up in the ball (a secondary effect).
const MOMENTUM_TRANSFER: float = 0.5
const DEFAULT_HEIGHT: float = 1.9
const DEFAULT_JUMP: float = 0.8

static func vertical_takeoff_speed(vertical_jump: float) -> float:
	return sqrt(2.0 * GRAVITY * maxf(vertical_jump, 0.0))

static func time_to_apex(vertical_jump: float) -> float:
	return vertical_takeoff_speed(vertical_jump) / GRAVITY

## Horizontal takeoff speed when `share` of the takeoff kinetic energy is horizontal.
static func horizontal_takeoff_speed(vertical_jump: float, share: float) -> float:
	var s: float = clampf(share, 0.0, 0.95)
	return vertical_takeoff_speed(vertical_jump) * sqrt(s / (1.0 - s))

## Forward travel of the centre of mass from takeoff to the apex: vx · vz / g, which is
## 2 · jump · sqrt(share / (1 − share)).
static func drift_to_apex(vertical_jump: float, share: float) -> float:
	var s: float = clampf(share, 0.0, 0.95)
	return 2.0 * maxf(vertical_jump, 0.0) * sqrt(s / (1.0 - s))

## The share that gives a drift (inverse of drift_to_apex).
static func share_for_drift(vertical_jump: float, drift: float) -> float:
	var two_jump: float = 2.0 * maxf(vertical_jump, 0.01)
	var d: float = maxf(drift, 0.0)
	return d * d / (d * d + two_jump * two_jump)

static func hand_forward(athlete: AthleteData) -> float:
	return _height(athlete) * HAND_FORWARD_PER_HEIGHT

static func landing_body_front(athlete: AthleteData) -> float:
	return _height(athlete) * LANDING_BODY_FRONT_PER_HEIGHT

## Closest front-row contact (hand) to the net for a given horizontal share: the body
## drifts `drift` further after contact and must still land clear of the net.
static func front_row_contact_distance(athlete: AthleteData, share: float) -> float:
	return drift_to_apex(_jump(athlete), share) + landing_body_front(athlete) + NET_MARGIN - hand_forward(athlete)

## Contact for a back-row attack that takes off just behind the attack line.
static func back_row_contact_distance(athlete: AthleteData, share: float) -> float:
	return CourtGeometry.ATTACK_LINE + BACK_ROW_TAKEOFF_MARGIN - drift_to_apex(_jump(athlete), share) - hand_forward(athlete)

## Where the hitter took off, metres from the net, for a contact at `contact_distance`
## with `share` of the take-off energy horizontal: the centre of mass drifts forward to
## the apex and the hand is ahead of it (inverse of back_row_contact_distance).
static func takeoff_distance(athlete: AthleteData, contact_distance: float, share: float) -> float:
	return contact_distance + drift_to_apex(_jump(athlete), share) + hand_forward(athlete)

## Where the hitter wants to meet a good set, metres from the net.
static func ideal_contact_distance(athlete: AthleteData, back_row: bool) -> float:
	if back_row:
		return back_row_contact_distance(athlete, BACK_HORIZONTAL_SHARE)
	return front_row_contact_distance(athlete, FRONT_HORIZONTAL_SHARE)

## The closest legal, safe contact. A front-row hitter can jump straight up (no drift) for
## a tight set; a back-row hitter must take off behind the line and can broad-jump forward
## at most MAX_HORIZONTAL_SHARE.
static func min_contact_distance(athlete: AthleteData, back_row: bool) -> float:
	if back_row:
		return CourtGeometry.ATTACK_LINE - drift_to_apex(_jump(athlete), MAX_HORIZONTAL_SHARE) - hand_forward(athlete)
	return front_row_contact_distance(athlete, 0.0)

## The horizontal share a hitter can use when contacting at `distance` from the net
## (front row: as much drift as the gap allows, up to the maximum).
static func usable_share(athlete: AthleteData, distance: float, back_row: bool) -> float:
	if back_row:
		return BACK_HORIZONTAL_SHARE
	var drift: float = distance + hand_forward(athlete) - landing_body_front(athlete) - NET_MARGIN
	return minf(share_for_drift(_jump(athlete), drift), MAX_HORIZONTAL_SHARE)

## Extra ball speed from the hitter's forward momentum.
static func momentum_speed_bonus(athlete: AthleteData, share: float) -> float:
	return MOMENTUM_TRANSFER * horizontal_takeoff_speed(_jump(athlete), share)

static func _height(athlete: AthleteData) -> float:
	return float(athlete.height) if athlete != null and athlete.height > 0.0 else DEFAULT_HEIGHT

static func _jump(athlete: AthleteData) -> float:
	return float(athlete.vertical_jump) if athlete != null and athlete.vertical_jump > 0.0 else DEFAULT_JUMP
