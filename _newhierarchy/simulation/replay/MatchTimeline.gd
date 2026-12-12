class_name MatchTimeline
extends RefCounted

## A match as an ordered list of TimelineEvents (R1). The sim appends to it as the match
## plays (MatchTimelineRecorder), so a viewer can follow a growing timeline (multiplayer
## seam 6); presentation code reads it and never decides anything (AGENTS.md rule 4).
##
## Versioned: SCHEMA_VERSION goes up whenever an event's fields change meaning, and
## from_dict() refuses a newer version than it knows.

const SCHEMA_VERSION := 1

## Every event type the sim writes.
const EVENT_TYPES: Array[String] = [
	# Match and set structure.
	"coin_toss", "lineup", "side_switch", "set_end", "match_end",
	# Between rallies.
	"timeout", "substitution", "tactic_change", "libero_change", "libero_replacement", "set_lineup",
	"forced_removal", "injury", "incomplete_set", "incomplete_match", "default", "sanction", "technical_timeout",
	# A rally: the teams line up, the touches, the end.
	"rally_start", "serve", "receive", "dig", "set", "spike", "block", "fault", "landing", "net_cord", "point",
]

var schema_version: int = SCHEMA_VERSION
var team_names: Dictionary = {"a": "", "b": ""}
## The court the match was played on (F8.1): {"half_length", "half_width",
## "attack_line"}, or empty for the standard court (so standard timelines are unchanged).
var court: Dictionary = {}
var events: Array[TimelineEvent] = []
## How to play the match again for the notes a save leaves out (MatchRecipe, R2c.1); {} for
## a match not kept. Only kept matches carry one, so other timelines' hashes don't change.
var recipe: Dictionary = {}

func append(event: TimelineEvent) -> void:
	events.append(event)

func size() -> int:
	return events.size()

func of_type(type: String) -> Array[TimelineEvent]:
	var found: Array[TimelineEvent] = []
	for event in events:
		if event.type == type:
			found.append(event)
	return found

func to_dict() -> Dictionary:
	var plain: Array = []
	for event in events:
		plain.append(event.to_dict())
	var data := {"schema_version": schema_version, "team_names": team_names.duplicate(), "events": plain}
	if not court.is_empty():
		data["court"] = court.duplicate()
	if not recipe.is_empty():
		data["recipe"] = recipe.duplicate(true)
	return data

## The timeline from to_dict(), or null for an unknown (newer) schema.
static func from_dict(data: Dictionary) -> MatchTimeline:
	var version := int(data.get("schema_version", 0))
	if version < 1 or version > SCHEMA_VERSION:
		return null
	var timeline := MatchTimeline.new()
	timeline.schema_version = version
	timeline.team_names = (data.get("team_names", {}) as Dictionary).duplicate()
	timeline.court = (data.get("court", {}) as Dictionary).duplicate()
	timeline.recipe = (data.get("recipe", {}) as Dictionary).duplicate(true)
	for event_data in data.get("events", []):
		timeline.events.append(TimelineEvent.from_dict(event_data))
	return timeline

## The court as a CourtGeometry (the standard one when none is recorded).
func court_geometry() -> CourtGeometry:
	if court.is_empty():
		return CourtGeometry.standard()
	return CourtGeometry.new(float(court.get("half_length", CourtGeometry.HALF_LENGTH)),
		float(court.get("half_width", CourtGeometry.HALF_WIDTH)), float(court.get("attack_line", CourtGeometry.ATTACK_LINE)))

## A SHA-256 of the whole timeline, for determinism and replay tests.
func content_hash() -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes(to_dict()))
	return hashing.finish().hex_encode()
