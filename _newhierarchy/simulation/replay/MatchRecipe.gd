class_name MatchRecipe
extends RefCounted

## What it takes to play a match again exactly (R2c.1): its seed, rules and hidden timeout
## effect, both squads as they were at the start, the managers' commands, and the rally from
## which an assistant took over a manager's calls. A kept match carries it in its timeline, so
## the match log can get back the choices and rolls a save doesn't keep (TimelineEvent.trace)
## by playing the match again in detail (record_detail doesn't change the match).
##
## Replaying only gives the same match while the sim is the same. rebuild() checks that every
## event comes out as recorded and gives up if one doesn't, so a match saved before a balance
## change shows its log without the notes rather than notes of another match.

## Bumped when a recipe's layout changes.
const VERSION := 1
## Rallies played before giving up on a recipe, as in CareerLoop.resume_match_day().
const MAX_RALLIES := 1000

## The recipe of `sim`, or {} when it can't be played again: answers to in-rally decisions
## (M7b) come from outside and aren't kept. The squads are read now, so call it before the
## match's result is written to the world.
static func of(sim: MatchSimulation) -> Dictionary:
	if not sim.decision_journal.is_empty() or sim.has_decision_providers():
		return {}
	return {
		"version": VERSION,
		"seed": sim.rng.seed,
		"sanction_scale": sim.sanction_scale,
		"assisted_from": sim.assisted_from.duplicate(),
		"journal": sim.command_journal.duplicate(true),
		"objects": PlainGraph.encode([sim.team_a, sim.team_b, sim.rules, sim.timeout_effect]),
	}

## Plays `timeline`'s recipe again in detail. {"timeline": the new timeline} when every event
## matches, else {"problem": why not}. Slow (a whole match), so run it off the main thread.
static func rebuild(timeline: MatchTimeline) -> Dictionary:
	var recipe := timeline.recipe
	if recipe.is_empty():
		return {"problem": "this match was not kept with a recipe"}
	if int(recipe.get("version", 0)) != VERSION:
		return {"problem": "the recipe is from another version"}
	var roots := PlainGraph.decode(recipe.get("objects", {}))
	if roots.size() != 4 or not roots[0] is TeamData or not roots[1] is TeamData or not roots[2] is RulesProfile:
		return {"problem": "the squads couldn't be read back"}
	var sim := MatchSimulation.new(roots[0], roots[1], int(recipe["seed"]), null, roots[2])
	if roots[3] is TimeoutEffectModel:
		sim.timeout_effect = roots[3]
	sim.sanction_scale = float(recipe.get("sanction_scale", 1.0))
	var assisted: Dictionary = recipe.get("assisted_from", {})
	var journal: Array = recipe.get("journal", [])
	var submitted := -1
	var rallies := 0
	while not sim.match_over and rallies < MAX_RALLIES:
		for slot in assisted:
			if int(assisted[slot]) <= sim.rally_number + 1 and not sim.assisted_slots.has(str(slot)):
				sim.assisted_slots.append(str(slot))
		if submitted != sim.rally_number:
			sim.submit_journal_for_next_rally(journal)
			submitted = sim.rally_number
		sim.play_point()
		if not sim.awaiting_decision.is_empty():
			return {"problem": "the match waits for a decision"}
		rallies += 1
	var problem := differs(timeline, sim.timeline)
	return {"problem": problem} if problem != "" else {"timeline": sim.timeline}

## Why `rebuilt` isn't the match `kept` records, or "" when every event matches.
static func differs(kept: MatchTimeline, rebuilt: MatchTimeline) -> String:
	if kept.events.size() != rebuilt.events.size():
		return "the match came out differently (%d events, not %d): the sim has changed since" % [rebuilt.events.size(), kept.events.size()]
	for i in range(kept.events.size()):
		if _signature(kept.events[i]) != _signature(rebuilt.events[i]):
			return "the match came out differently from event %d: the sim has changed since" % i
	return ""

## What a match records whether or not it was played in detail.
static func _signature(event: TimelineEvent) -> Array:
	return [event.type, event.team, event.actor, event.cause, event.rally, event.set_number, event.score, event.time]

## Puts `rebuilt`'s notes on `kept`'s events (differs() has found them the same).
static func copy_notes(rebuilt: MatchTimeline, kept: MatchTimeline) -> void:
	for i in range(mini(kept.events.size(), rebuilt.events.size())):
		kept.events[i].trace = rebuilt.events[i].trace
		kept.events[i].facts = rebuilt.events[i].facts

## Whether `timeline` lacks the notes and has a recipe to get them back.
static func can_add_notes(timeline: MatchTimeline) -> bool:
	return not timeline.recipe.is_empty() and timeline.events.all(func(event: TimelineEvent) -> bool: return event.trace.is_empty())
