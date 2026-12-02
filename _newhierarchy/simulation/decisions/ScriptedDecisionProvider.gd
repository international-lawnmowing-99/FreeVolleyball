class_name ScriptedDecisionProvider
extends DecisionProvider

## A provider that answers from a queue (M7b): the stand-in for a human manager until a
## UI or a network client feeds it. It answers only the kinds in `kinds`; the AI answers
## the rest. With no answer queued for a decision it answers pending, and the match waits
## for MatchSimulation.answer_decision() to add one.
##
## Answers are used in order. A rally that is replayed after a pending answer reuses the
## answers it already consumed, so they are only dropped once the rally is committed.

var kinds: Array[String] = []
var answers: Array[Dictionary] = []
var _used: int = 0

func _init(answered_kinds: Array[String] = []) -> void:
	kinds = answered_kinds.duplicate()

func begin_rally() -> void:
	_used = 0

func rally_committed() -> void:
	answers = answers.slice(_used)
	_used = 0

func decide(request: Dictionary) -> Dictionary:
	if not kinds.has(str(request.get("kind", ""))):
		return super(request)
	if _used < answers.size():
		var answer: Dictionary = answers[_used]
		_used += 1
		return answer
	return DecisionProvider.pending()

func add_answer(answer: Dictionary) -> void:
	answers.append(answer)

func is_human() -> bool:
	return true
