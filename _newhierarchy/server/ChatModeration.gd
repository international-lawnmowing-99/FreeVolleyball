class_name ChatModeration
extends RefCounted

## Chat and moderation on a server (N14, docs/multiplayer.md §6). Preset phrases everywhere; free
## text only when the server's admin turns it on, capped in length. Every player can mute
## or block another (N3's lists, which delivery respects) and report them to the admin, who
## can kick (close their connections now) and ban (no login until the ban ends).
##
## N14.1 adds the lobby's chat (the same rules as a room's), a word filter for free text
## (WordFilter, from the server's word list), a flood limit on chat lines, and the admin's
## side of reports: each has an id and a status, the chat lines around it kept as context, and
## admins list, read and resolve or dismiss them.
##
## Plain data, saved with `to_dict()` (the word filter is the admin's file and the recent
## lines are kept in memory only). Times are passed in (seconds).

## The phrase catalogue: id -> text. Clients show their own translation of the id.
const PHRASES := {
	"good_game": "Good game!", "well_played": "Well played!", "nice_rally": "What a rally!",
	"good_luck": "Good luck!", "thanks": "Thanks!", "sorry": "Sorry!", "oops": "Oops!",
	"rematch": "Rematch?", "brb": "Back in a moment.", "bye": "Bye!",
}
const MAX_TEXT := 200
## The flood limit (N14.1, first guesses): at most CHAT_LINES lines in any CHAT_WINDOW seconds
## from one speaker, rooms and lobby together. The transport's per-connection limit is far
## higher; this one stops a player filling the lobby, where every line goes to everyone.
const CHAT_LINES := 5
const CHAT_WINDOW := 10.0
## How many recent chat lines are kept in memory, for reports' context.
const RECENT_LINES := 200
## How many lines between reporter and reported a report keeps.
const REPORT_CONTEXT_LINES := 10
## Report statuses. A new report is open; an admin resolves it (acted on) or dismisses it.
const OPEN := "open"
const RESOLVED := "resolved"
const DISMISSED := "dismissed"
const REPORT_PAGE_SIZE := 20
const MAX_REPORT_PAGE_SIZE := 50

var free_text_enabled: bool = false
## Admin account names (lower case).
var admins: Array[String] = []
## account (lower case) -> seconds the ban ends (INF for ever).
var bans: Dictionary = {}
## [{"id", "from", "about", "reason", "context", "at", "status", and once closed "closed_by",
## "closed_at", "note"}], oldest first.
var reports: Array = []
var next_report_id: int = 1
## Free text's filter (N14.1); empty (no filtering) unless the server's data folder has a list.
var word_filter := WordFilter.new()
## Recent lines delivered, oldest first: {"where" (a room code or "lobby"), "from", "text",
## "phrase"?, "raw"? (before the filter, when it masked something), "to" (lower-case account
## or session names), "at"}.
var recent_lines: Array = []
## Speaker (lower case) -> times of their recent lines, for the flood limit.
var _line_times: Dictionary = {}

## The line to deliver for `message` ({"phrase": id} or {"text": …}), or {"error"}.
func compose(sender: String, message: Dictionary) -> Dictionary:
	if message.has("phrase"):
		var phrase := str(message["phrase"])
		if not PHRASES.has(phrase):
			return {"error": "no such phrase"}
		return {"from": sender, "phrase": phrase, "text": PHRASES[phrase]}
	if not free_text_enabled:
		return {"error": "free text is off on this server: use the phrases"}
	var text := str(message.get("text", "")).strip_edges()
	if text.is_empty():
		return {"error": "nothing to say"}
	if text.length() > MAX_TEXT:
		return {"error": "at most %d characters" % MAX_TEXT}
	var shown := word_filter.mask(text)
	if shown != text:
		return {"from": sender, "text": shown, "raw": text}
	return {"from": sender, "text": text}

## Counts a line from `sender` at `now` against the flood limit: "" when it may go, else why not
## (the refused line doesn't count).
func flood_problem(sender: String, now: float) -> String:
	var key := sender.to_lower()
	var times: Array = _line_times.get(key, [])
	times = times.filter(func(at: float) -> bool: return now - at < CHAT_WINDOW and at <= now)
	if times.size() >= CHAT_LINES:
		_line_times[key] = times
		return "slow down: at most %d lines in %d seconds" % [CHAT_LINES, int(CHAT_WINDOW)]
	times.append(now)
	_line_times[key] = times
	return ""

## Remembers a delivered line for reports' context. `line` is compose()'s; `to` the names it
## went to.
func log_line(where: String, line: Dictionary, to: Array, now: float) -> void:
	var entry := {"where": where, "from": str(line["from"]), "text": str(line["text"]), "at": now,
		"to": to.map(func(name: Variant) -> String: return str(name).to_lower())}
	for field in ["phrase", "raw"]:
		if line.has(field):
			entry[field] = line[field]
	recent_lines.append(entry)
	if recent_lines.size() > RECENT_LINES:
		recent_lines = recent_lines.slice(recent_lines.size() - RECENT_LINES)

## The last REPORT_CONTEXT_LINES lines between `reporter` and `about` (either way), oldest first.
func lines_between(reporter: String, about: String) -> Array:
	var one := reporter.to_lower()
	var other := about.to_lower()
	var out: Array = []
	for entry in recent_lines:
		var from := str(entry["from"]).to_lower()
		if (from == other and (entry["to"] as Array).has(one)) or (from == one and (entry["to"] as Array).has(other)):
			out.append((entry as Dictionary).duplicate(true))
	return out.slice(maxi(0, out.size() - REPORT_CONTEXT_LINES))

## Who of `listeners` (account names) gets a line from `sender`: not the sender, nobody who
## muted them, nobody blocked either way.
func recipients(sender: String, listeners: Array, accounts: AccountStore) -> Array:
	var out: Array = []
	for listener in listeners:
		if listener == sender or listener == "":
			continue
		if accounts != null and (accounts.has_muted(listener, sender) or accounts.blocked_between(listener, sender)):
			continue
		out.append(listener)
	return out

func report(from: String, about: String, reason: String, context: Dictionary, now: float) -> String:
	if from.to_lower() == about.to_lower():
		return "not yourself"
	reports.append({"id": next_report_id, "from": from, "about": about, "reason": reason.left(MAX_TEXT),
		"context": context.duplicate(true), "at": now, "status": OPEN})
	next_report_id += 1
	return ""

## A page of reports, newest first: {"reports": [summaries], "page", "pages", "total"}.
## `status` is OPEN, RESOLVED, DISMISSED or "all"; a summary is the report without its context.
## Returns {"error"} for a bad status.
func list_reports(status: String, page: int, page_size: int) -> Dictionary:
	if not status in [OPEN, RESOLVED, DISMISSED, "all"]:
		return {"error": "status is open, resolved, dismissed or all"}
	page_size = clampi(page_size, 1, MAX_REPORT_PAGE_SIZE)
	var matching: Array = []
	for i in range(reports.size() - 1, -1, -1):
		if status == "all" or str(reports[i]["status"]) == status:
			matching.append(reports[i])
	var pages := maxi(1, ceili(matching.size() / float(page_size)))
	page = clampi(page, 0, pages - 1)
	var summaries: Array = []
	for report_entry in matching.slice(page * page_size, (page + 1) * page_size):
		var summary: Dictionary = (report_entry as Dictionary).duplicate(true)
		summary.erase("context")
		summaries.append(summary)
	return {"reports": summaries, "page": page, "pages": pages, "total": matching.size()}

## The report with `id`, or {}.
func report_by_id(id: int) -> Dictionary:
	for report_entry in reports:
		if int(report_entry["id"]) == id:
			return report_entry
	return {}

## The report with `id` for an admin to read: the report (with its context: the room, and the
## chat lines between the two at the time), the other reports about the same player, and
## whether that player is banned now. {} when there is no such report.
func view_report(id: int, now: float) -> Dictionary:
	var found := report_by_id(id)
	if found.is_empty():
		return {}
	var about := str(found["about"]).to_lower()
	var others: Array = []
	for report_entry in reports:
		if int(report_entry["id"]) != id and str(report_entry["about"]).to_lower() == about:
			others.append({"id": report_entry["id"], "status": report_entry["status"], "reason": report_entry["reason"]})
	var banned := is_banned(about, now)
	var until: Variant = bans.get(about, 0.0)
	return {"report": found.duplicate(true), "other_reports": others, "banned": banned,
		"banned_until": -1.0 if banned and is_inf(float(until)) else (float(until) if banned else 0.0)}

## Closes report `id` as RESOLVED or DISMISSED, with an optional note. "" or why not.
func close_report(admin: String, id: int, status: String, note: String, now: float) -> String:
	if not is_admin(admin):
		return "only an admin can read reports"
	if not status in [RESOLVED, DISMISSED]:
		return "a report is resolved or dismissed"
	var found := report_by_id(id)
	if found.is_empty():
		return "no such report"
	if str(found["status"]) != OPEN:
		return "report %d is already %s" % [id, found["status"]]
	found["status"] = status
	found["closed_by"] = admin
	found["closed_at"] = now
	found["note"] = note.strip_edges().left(MAX_TEXT)
	return ""

func is_admin(account: String) -> bool:
	return account != "" and admins.has(account.to_lower())

## Bans `account` for `seconds` (INF for ever). Only an admin may, and not another admin.
func ban(admin: String, account: String, seconds: float, now: float) -> String:
	if not is_admin(admin):
		return "only an admin can ban"
	if is_admin(account):
		return "admins can't ban admins"
	bans[account.to_lower()] = now + seconds if seconds < INF else INF
	return ""

func unban(admin: String, account: String) -> String:
	if not is_admin(admin):
		return "only an admin can unban"
	bans.erase(account.to_lower())
	return ""

func is_banned(account: String, now: float) -> bool:
	var until: Variant = bans.get(account.to_lower())
	if until == null:
		return false
	if now >= float(until):
		bans.erase(account.to_lower())
		return false
	return true

func to_dict() -> Dictionary:
	var saved_bans := {}
	for account in bans:
		saved_bans[account] = -1.0 if is_inf(float(bans[account])) else bans[account]
	return {"free_text_enabled": free_text_enabled, "admins": admins.duplicate(), "bans": saved_bans,
		"reports": reports.duplicate(true), "next_report_id": next_report_id}

static func from_dict(data: Dictionary) -> ChatModeration:
	var chat := ChatModeration.new()
	chat.free_text_enabled = bool(data.get("free_text_enabled", false))
	chat.admins.assign(data.get("admins", []))
	for account in data.get("bans", {}):
		var until := float(data["bans"][account])
		chat.bans[account] = INF if until < 0.0 else until
	chat.reports = (data.get("reports", []) as Array).duplicate(true)
	# Reports saved before N14.1 have no id or status: number them in order, open.
	var highest := 0
	for report_entry in chat.reports:
		if report_entry.has("id"):
			report_entry["id"] = int(report_entry["id"])
			highest = maxi(highest, report_entry["id"])
	for report_entry in chat.reports:
		if not report_entry.has("id"):
			highest += 1
			report_entry["id"] = highest
		if not report_entry.has("status"):
			report_entry["status"] = OPEN
	chat.next_report_id = maxi(int(data.get("next_report_id", 1)), highest + 1)
	return chat
