class_name Ledger
extends RefCounted

## E3 (a): every change to a club's balance is an entry with a reason, so a season's money
## can be shown by where it came from and went. A club's ledger holds the current season:
## the balance it opened with and its entries ({"reason", "amount", "note"}), so the opening
## balance plus the entries is always the balance. When a new season opens, the last one is
## kept as a summary (totals by reason) in its history, and its entries go, which keeps saves
## small. Decision 89: what is left carries over, without interest.

const INCOME := "income"            # the board's and broadcasters' share of the budget
const PRIZE := "prize"              # league prize money
const SPONSOR := "sponsor"          # the sponsor's deal
const SPONSOR_BONUS := "sponsor_bonus"  # a clause met
const GATE := "gate"                # gate takings of a home match
const WAGES := "wages"
const COACH := "coach"              # the manager's salary
const OVERHEADS := "overheads"      # stadium upkeep
const UPGRADE := "upgrade"          # stadium seats added
const FEE_IN := "fee_in"            # transfer and loan fees received
const FEE_OUT := "fee_out"          # transfer and loan fees paid
const RELEASE := "release"          # paying off released players

## Readable names for the hub.
const NAMES := {INCOME: "board and broadcast", PRIZE: "prize money", SPONSOR: "sponsor", SPONSOR_BONUS: "sponsor bonus",
	GATE: "gate takings", WAGES: "wages", COACH: "coach's salary", OVERHEADS: "stadium overheads", UPGRADE: "stadium upgrade",
	FEE_IN: "fees received", FEE_OUT: "fees paid", RELEASE: "releases"}
## How many past seasons' summaries a club keeps.
const HISTORY_SEASONS := 10

## Changes `club`'s balance by `amount` (negative for a cost) and writes it down.
static func post(club: ClubData, reason: String, amount: float, note: String = "") -> void:
	if amount == 0.0:
		return
	club.balance += amount
	var entry := {"reason": reason, "amount": amount}
	if note != "":
		entry["note"] = note
	club.ledger.append(entry)

## Money moving from one club to another (fees).
static func transfer(from_club: ClubData, to_club: ClubData, amount: float, note: String = "") -> void:
	post(from_club, FEE_OUT, -amount, note)
	post(to_club, FEE_IN, amount, note)

## A new world's club: `amount` in the bank and an empty ledger.
static func open(club: ClubData, amount: float, year: int) -> void:
	club.balance = amount
	club.ledger_opening = amount
	club.ledger.clear()
	club.ledger_year = year

## Opens `year`'s ledger, keeping the season before as a summary (nothing if already open).
static func begin_season(club: ClubData, year: int) -> void:
	if club.ledger_year == year:
		return
	if club.ledger_year > 0:
		club.ledger_history.append({"year": club.ledger_year, "opening": club.ledger_opening, "closing": club.balance,
			"totals": totals(club)})
		while club.ledger_history.size() > HISTORY_SEASONS:
			club.ledger_history.pop_front()
	club.ledger_opening = club.balance
	club.ledger.clear()
	club.ledger_year = year

## reason -> the season's total so far.
static func totals(club: ClubData) -> Dictionary:
	var out := {}
	for entry in club.ledger:
		out[entry["reason"]] = float(out.get(entry["reason"], 0.0)) + float(entry["amount"])
	return out

## The opening balance plus every entry: the balance, unless something bypassed the ledger.
static func reckoned(club: ClubData) -> float:
	var total := club.ledger_opening
	for entry in club.ledger:
		total += float(entry["amount"])
	return total

## One line per side for the hub: "In: gate takings $80k, …" and "Out: wages $500k, …".
static func describe(club: ClubData) -> Array[String]:
	var sums := totals(club)
	var income: Array[String] = []
	var costs: Array[String] = []
	var reasons: Array = sums.keys()
	reasons.sort_custom(func(a: String, b: String) -> bool: return absf(float(sums[a])) > absf(float(sums[b])))
	for reason in reasons:
		var amount := float(sums[reason])
		var text := "%s %s" % [NAMES.get(reason, reason), Economy.money(absf(amount))]
		if amount >= 0.0:
			income.append(text)
		else:
			costs.append(text)
	return ["In: %s" % (", ".join(income) if not income.is_empty() else "nothing yet"),
		"Out: %s" % (", ".join(costs) if not costs.is_empty() else "nothing yet")]

static func to_dict(club: ClubData) -> Dictionary:
	return {"year": club.ledger_year, "opening": club.ledger_opening, "entries": club.ledger.duplicate(true),
		"history": club.ledger_history.duplicate(true)}

## A save from before the ledger opens one at the balance it has.
static func from_dict(club: ClubData, data: Dictionary) -> void:
	if data.is_empty():
		club.ledger_opening = club.balance
		return
	club.ledger_year = int(data.get("year", 0))
	club.ledger_opening = float(data.get("opening", club.balance))
	club.ledger.assign((data.get("entries", []) as Array).duplicate(true))
	club.ledger_history.assign((data.get("history", []) as Array).duplicate(true))
