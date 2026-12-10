class_name Scouting
extends RefCounted

## G3: what a human manager knows about players outside their own squad (user, 2026-12-04).
## By default a manager sees other players' public data only (age, nationality, club,
## position, height, spike and block reach, contract) plus the statistics counted in the
## matches their staff have watched: every match their own club plays, and every match of
## the clubs their scouts are assigned to. Scouts count touches, so what they report is
## exact; nobody reports a rating. With `ratings_visible` (the "all visible" option) every
## player's ratings show as for the manager's own squad.
##
## Detailed matches count their touches; quick-model matches (decision 39) count the box
## score QuickMatchStats draws for them (M11b), so a scouted club's matches no longer need
## detail and the club competitions count too. National-team matches count when a watched
## club's player is in either squad (M11b.1, decision 71).
## Plain data, saved with the career.

## How many clubs the scouts can follow at once (a placeholder until scouts are staff, E3).
const SCOUTS := 2
## The counts kept per player, as PlayerMatchStats names them.
const COUNTED: Array[String] = ["serve_attempts", "aces", "service_errors",
	"reception_attempts", "reception_perfect", "reception_good", "reception_poor", "reception_errors",
	"attack_attempts", "kills", "attack_errors", "attacks_blocked", "set_assists", "setting_errors",
	"block_solos", "block_assists", "blocking_errors", "digs"]

var ratings_visible: bool = false
## Club ids the scouts follow.
var assignments: Array = []
## athlete id -> {"matches", "last_day", and each COUNTED field}.
var reports: Dictionary = {}

## The counts of each player who took part in `result`, by athlete id (plain data, so
## it can be made on a worker thread and recorded later).
static func lines_from(result: MatchResult) -> Dictionary:
	var lines := {}
	for slot in ["a", "b"]:
		for line in result.team(slot).players:
			var counts := {}
			var touched := 0
			for field in COUNTED:
				counts[field] = int(line.get(field))
				touched += counts[field]
			if touched > 0 and line.athlete_id != "":
				lines[line.athlete_id] = counts
	return lines

## Adds a watched match's counts (lines_from's) on `day`.
func record(lines: Dictionary, day: int) -> void:
	for athlete_id in lines:
		var report: Dictionary = reports.get(athlete_id, {"matches": 0, "last_day": day})
		report["matches"] = int(report["matches"]) + 1
		report["last_day"] = day
		for field in COUNTED:
			report[field] = int(report.get(field, 0)) + int(lines[athlete_id].get(field, 0))
		reports[athlete_id] = report

func report_for(athlete_id: String) -> Dictionary:
	return reports.get(athlete_id, {})

## A one-line summary of a report: per-match figures and rates a manager reads.
static func summary(report: Dictionary) -> String:
	if report.is_empty():
		return "Not scouted yet."
	var matches := maxi(int(report["matches"]), 1)
	var parts: Array[String] = ["%d match%s watched" % [report["matches"], "" if matches == 1 else "es"]]
	var attacks := int(report["attack_attempts"])
	if attacks > 0:
		parts.append("attack: %d kills from %d (%d %%), %d errors, %d blocked" % [report["kills"], attacks,
			roundi(100.0 * int(report["kills"]) / attacks), report["attack_errors"], report["attacks_blocked"]])
	var receptions := int(report["reception_attempts"])
	if receptions > 0:
		parts.append("reception: %d, %d %% perfect or good, %d errors" % [receptions,
			roundi(100.0 * (int(report["reception_perfect"]) + int(report["reception_good"])) / receptions), report["reception_errors"]])
	if int(report["serve_attempts"]) > 0:
		parts.append("serve: %d aces, %d errors from %d" % [report["aces"], report["service_errors"], report["serve_attempts"]])
	var blocks := int(report["block_solos"]) + int(report["block_assists"])
	if blocks > 0:
		parts.append("blocks: %.1f a match" % (float(int(report["block_solos"]) + 0.5 * int(report["block_assists"])) / matches))
	if int(report["digs"]) > 0:
		parts.append("digs: %.1f a match" % (float(report["digs"]) / matches))
	if int(report["set_assists"]) > 0:
		parts.append("assists: %.1f a match" % (float(report["set_assists"]) / matches))
	return "; ".join(parts) + "."

func to_dict() -> Dictionary:
	return {"ratings_visible": ratings_visible, "assignments": assignments.duplicate(), "reports": reports.duplicate(true)}

static func from_dict(data: Dictionary) -> Scouting:
	var scouting := Scouting.new()
	scouting.ratings_visible = bool(data.get("ratings_visible", false))
	scouting.assignments = (data.get("assignments", []) as Array).duplicate()
	scouting.reports = (data.get("reports", {}) as Dictionary).duplicate(true)
	return scouting
