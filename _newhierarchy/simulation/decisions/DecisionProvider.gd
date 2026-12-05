class_name DecisionProvider
extends RefCounted

## Who makes a team's in-rally choices (M7b): the serve plan, who takes the serve, the
## set, where the attack goes and who blocks. The engine works out the AI's choice first,
## exactly as before, then asks the team's provider. This base class is the AI: it keeps
## the AI's choice, so a match with AI providers is the same match as before M7b.
##
## A provider may also answer `pending()` (multiplayer seam 3 in ROADMAP.md): the rally
## stops at that decision, the match waits, and once the answer arrives
## (MatchSimulation.answer_decision) the rally is played again from its start with the
## same random numbers, so it reaches the same decision and continues from there.
##
## Requests and answers are plain data:
##   request: {"kind", "team" ("a"/"b"), "actor" (athlete key), "options", "ai_choice",
##             "rally", "index" (the rally's n-th decision)}
##   answer:  {"choice": …} or {"pending": true}; a serve plan answer may also carry
##            "elapsed_seconds" for the optional serve clock. The AI's answers carry
##            "ai": true; every other answer goes in MatchSimulation.decision_journal.
## Choices by kind:
##   serve_plan: {"target": Vector3 in the receivers' frame, "serve_type", "aggression"}
##               (any subset; missing keys keep the AI's)
##   receiver:   an athlete key from the options, or "" to leave the ball
##   set_option: an index into the options ({"index", "attacker", "lane", "bucket"})
##   dump:        true or false: whether a front-row setter dumps a tight pass (M3; asked
##                only when the setter could, so rarely)
##   attack_type: one of AttackAttempt.TYPES (M3)
##   attack:      a landing spot, Vector3 in the defenders' frame
##   block:       an athlete key from the options (the blocker who reacts)

const KINDS: Array[String] = ["serve_plan", "receiver", "set_option", "dump", "attack_type", "attack", "block"]
## Kinds asked only in some situations, so not in every stretch of play.
const SITUATIONAL_KINDS: Array[String] = ["dump"]

## Called by the engine before each attempt at a rally (a resumed rally is a new attempt).
func begin_rally() -> void:
	pass

## Called once the rally has been committed.
func rally_committed() -> void:
	pass

## The AI's answer: its own choice, marked so the match doesn't journal it.
func decide(request: Dictionary) -> Dictionary:
	return {"choice": request.get("ai_choice"), "ai": true}

## Whether this provider ever overrides the AI (the match journals its answers).
func is_human() -> bool:
	return false

static func pending() -> Dictionary:
	return {"pending": true}
