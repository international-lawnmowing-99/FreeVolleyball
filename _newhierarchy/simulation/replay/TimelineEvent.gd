class_name TimelineEvent
extends RefCounted

## One moment of a match timeline (R1): a touch, a point, a substitution, a coin toss,
## a lineup, a side switch… Plain data only (keys, numbers, strings), so a timeline can be
## saved, hashed, streamed to a client (multiplayer seam 6) and replayed by any
## presentation layer without the sim.
##
## The ball is described by trajectory parameters, not sampled positions: it leaves
## `origin` at the event's time with `velocity`, under gravity × `gravity_scale`, for
## `duration` seconds. A presentation layer samples it wherever it likes
## (BallFlight.position_at gives the same maths).

## Match clock, seconds since the first serve's set began.
var time: float = 0.0
## What happened: see MatchTimeline.EVENT_TYPES.
var type: String = ""
## Why, or how it came out: a touch's result ("perfect", "kill"…), a command's reason,
## "match_start", "deciding_set"…
var cause: String = ""
var set_number: int = 1
## The rally this belongs to (0 before the first rally).
var rally: int = 0
## Score in the current set when the event happened, team a first.
var score: Array = [0, 0]
## "a", "b" or "" when it concerns both or neither.
var team: String = ""
## The athlete key of whoever made it happen, if anyone.
var actor: String = ""
## {"origin": Vector3, "velocity": Vector3, "gravity_scale": float, "duration": float},
## or {} when the ball isn't in flight.
var ball: Dictionary = {}
## Every player on court at this moment: {"team", "athlete", "name", "position":
## Vector3, "facing": float (yaw, radians, 0 = +X), "action", "intent"}.
var players: Array = []
## Type-specific facts (lineups, players in and out, rule numbers…).
var details: Dictionary = {}
## R2c, for the match log: the sim's notes on this moment (RallyTrace), in order, and for a
## touch everything its attempt worked out. Kept in memory only, for matches recorded in
## detail: not in to_dict(), so saves, streams and hashes stay as small as they were.
var trace: Array = []
var facts: Dictionary = {}

func to_dict() -> Dictionary:
	return {
		"time": time, "type": type, "cause": cause, "set": set_number, "rally": rally,
		"score": score.duplicate(), "team": team, "actor": actor,
		"ball": ball.duplicate(true), "players": players.duplicate(true), "details": details.duplicate(true),
	}

static func from_dict(data: Dictionary) -> TimelineEvent:
	var event := TimelineEvent.new()
	event.time = float(data.get("time", 0.0))
	event.type = str(data.get("type", ""))
	event.cause = str(data.get("cause", ""))
	event.set_number = int(data.get("set", 1))
	event.rally = int(data.get("rally", 0))
	event.score = (data.get("score", [0, 0]) as Array).duplicate()
	event.team = str(data.get("team", ""))
	event.actor = str(data.get("actor", ""))
	event.ball = (data.get("ball", {}) as Dictionary).duplicate(true)
	event.players = (data.get("players", []) as Array).duplicate(true)
	event.details = (data.get("details", {}) as Dictionary).duplicate(true)
	return event

## Where the ball is `seconds` after this event, if it is in flight.
func ball_position_after(seconds: float) -> Vector3:
	if ball.is_empty():
		return Vector3.ZERO
	return BallFlight.position_at(ball["origin"], ball["velocity"], seconds, float(ball.get("gravity_scale", 1.0)))
