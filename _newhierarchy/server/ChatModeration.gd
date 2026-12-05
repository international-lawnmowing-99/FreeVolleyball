class_name ChatModeration
extends RefCounted

## Chat and moderation on a server (N14, docs/multiplayer.md §6). Preset phrases everywhere; free
## text only when the server's admin turns it on, capped in length. Every player can mute
## or block another (N3's lists, which delivery respects) and report them to the admin, who
## can kick (close their connections now) and ban (no login until the ban ends).
##
## Plain data, saved with `to_dict()`. Times are passed in (seconds).

## The phrase catalogue: id -> text. Clients show their own translation of the id.
const PHRASES := {
	"good_game": "Good game!", "well_played": "Well played!", "nice_rally": "What a rally!",
	"good_luck": "Good luck!", "thanks": "Thanks!", "sorry": "Sorry!", "oops": "Oops!",
	"rematch": "Rematch?", "brb": "Back in a moment.", "bye": "Bye!",
}
const MAX_TEXT := 200

var free_text_enabled: bool = false
## Admin account names (lower case).
var admins: Array[String] = []
## account (lower case) -> seconds the ban ends (INF for ever).
var bans: Dictionary = {}
## [{"from", "about", "reason", "context", "at"}]
var reports: Array = []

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
	return {"from": sender, "text": text}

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
	reports.append({"from": from, "about": about, "reason": reason.left(MAX_TEXT), "context": context.duplicate(true), "at": now})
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
		"reports": reports.duplicate(true)}

static func from_dict(data: Dictionary) -> ChatModeration:
	var chat := ChatModeration.new()
	chat.free_text_enabled = bool(data.get("free_text_enabled", false))
	chat.admins.assign(data.get("admins", []))
	for account in data.get("bans", {}):
		var until := float(data["bans"][account])
		chat.bans[account] = INF if until < 0.0 else until
	chat.reports = (data.get("reports", []) as Array).duplicate(true)
	return chat
