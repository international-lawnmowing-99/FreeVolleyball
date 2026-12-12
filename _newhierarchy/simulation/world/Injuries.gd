class_name Injuries
extends RefCounted

## Injuries in a world, day by day (A3; the model is InjuryModel's, docs/injuries.md).
## Every club trains five sessions a week (A2's plans split their time: Training), Monday to
## Friday, not on its own match days, not in the June–July break, and each session is a roll for each
## athlete in the squad who isn't injured. An injured player is in the squad and paid but
## out of every lineup and match, quick or detailed (TeamData.unavailable, as for P6.1's
## suspensions), and back on `injured_until`, at the start of that day. A major injury
## leaves lasting losses and more brittleness, applied on return.
##
## The injury is the athlete's own (AthleteData.injured_on/injured_until/injury), so it
## goes with him if he changes clubs and is saved with him. Each roll has its own stream,
## seeded by (career seed, athlete, day): no match's or the career's rolls move with it.
## Matches add load (InjuryModel.add_match) and injuries of their own (A3b): a detailed
## match's from its rolls per point (MatchInjuries, read with `from_match`), a quick-model
## match's from one roll per athlete of the six (`quick_match`); `apply_match` starts them.

## Months without training (holidays: June and July).
const BREAK_MONTHS: Array[int] = [6, 7]
## Monday (0) to Friday (4).
const LAST_SESSION_WEEKDAY := 4
## A club keeps this many players available: an injury that would leave fewer is played
## through until there are enough (a first guess; squads are 12 to 14).
const MIN_AVAILABLE := 6

## Whether clubs train on `day`.
static func is_session_day(day: int) -> bool:
	if GameDate.weekday(day) > LAST_SESSION_WEEKDAY:
		return false
	return not BREAK_MONTHS.has(int(GameDate.to_ymd(day)["month"]))

static func is_injured(athlete: AthleteData) -> bool:
	return athlete.injured_until > 0

## The start of `day`, before its matches: injuries that end today end, and every club that
## trains today and doesn't play (`playing`: club id -> true) rolls a session for each fit
## player. Returns {"started": [...], "ended": [...] (start's, start_niggle's, finish's and
## end_niggle's entries), "clubs": {club id: true} whose available players or match ratings
## changed}. A3.1: a niggle whose day has come clears; a niggled player's session roll is
## NIGGLE_BRITTLENESS times likelier, and a roll that would be a niggle's puts him out instead.
static func day_start(world: SimulationWorldState, day: int, world_seed: int, playing: Dictionary = {}) -> Dictionary:
	var report := {"started": [], "ended": [], "clubs": {}}
	var session := is_session_day(day)
	var rng := RandomNumberGenerator.new()
	for club in world.clubs:
		var team := club.team
		if team == null:
			continue
		var trains := session and not playing.has(club.id)
		for athlete in team.match_players.duplicate():
			if athlete.niggle_until > 0 and day >= athlete.niggle_until:
				report["ended"].append(end_niggle(club, athlete))
				report["clubs"][club.id] = true
			if is_injured(athlete):
				if day >= athlete.injured_until:
					report["ended"].append(finish(world, club, athlete))
					report["clubs"][club.id] = true
				elif not team.unavailable.has(athlete) and _available(team) > MIN_AVAILABLE:
					# Joined injured, or played through it until others were back.
					_sit_out(team, athlete)
					report["clubs"][club.id] = true
				continue
			if not trains:
				continue
			# InjuryModel's effective_on, chance, depth and add_load, inlined: this runs for
			# every athlete at a club on every training day.
			var load: float = athlete.recent_load * exp(-float(maxi(day - athlete.load_day, 0)) / InjuryModel.LOAD_FADE_DAYS) \
				if athlete.recent_load > 0.0 else 0.0
			var usual := InjuryModel.USUAL_SESSIONS_LOAD + maxf(athlete.usual_match_share, 0.0)
			var week := clampf(load / usual - 1.0, 0.0, 1.0)
			var chance := InjuryModel.BASE_PER_SESSION * maxf(athlete.brittleness, 0.0) * (1.0 + InjuryModel.WEEK_WEIGHT * week) \
				/ InjuryModel.AVERAGE
			if athlete.niggle_until > 0:
				chance *= InjuryModel.NIGGLE_BRITTLENESS
			athlete.recent_load = load + InjuryModel.SESSION_LOAD
			athlete.load_day = day
			var seed_value := InjuryModel.roll_seed(world_seed, athlete.athlete_id.hash(), day)
			var roll := InjuryModel.roll_from(seed_value)
			if roll < chance:
				rng.seed = seed_value
				report["started"].append(knock(club, athlete, day, InjuryModel.days_out(1.0 - roll / chance), rng))
				report["clubs"][club.id] = true
	# Free agents heal too (nobody's lineup to change).
	for athlete in world.free_agent_players:
		if is_injured(athlete) and day >= athlete.injured_until:
			finish(world, null, athlete)
		if athlete.niggle_until > 0 and day >= athlete.niggle_until:
			end_niggle(null, athlete)
	return report

## `athlete` of `club` is injured on `day` for `days`: out from today, back on day + days.
## Returns {"athlete", "club", "injury", "days", "until"}.
## `injury_name` names it (a match's), or "" to draw one.
static func start(club: ClubData, athlete: AthleteData, day: int, days: int, rng: RandomNumberGenerator,
		injury_name: String = "") -> Dictionary:
	athlete.injured_on = day
	athlete.injured_until = day + days
	# An injury takes over from a niggle (A3.1).
	athlete.niggle_on = 0
	athlete.niggle_until = 0
	athlete.niggle = ""
	athlete.injury = injury_name if not injury_name.is_empty() else InjuryModel.injury_name(days, rng)
	athlete.injury_damage = InjuryModel.lasting_damage(days, rng)
	if club != null and club.team != null and _available(club.team) > MIN_AVAILABLE:
		_sit_out(club.team, athlete)
	return {"athlete": athlete.athlete_id, "club": club.id if club != null else "", "injury": athlete.injury, "days": days,
		"until": athlete.injured_until}

## A3.1: an injury of `days` out to `athlete` on `day`. A minor one (NIGGLE_MAX_DAYS or
## less) to a player without a niggle is a niggle he plays on with (start_niggle); one to a
## player already niggled escalates it: he is out (start) for the knock's days or the rest
## of the niggle, whichever is longer. Anything worse is an injury as before.
static func knock(club: ClubData, athlete: AthleteData, day: int, days: int, rng: RandomNumberGenerator,
		injury_name: String = "") -> Dictionary:
	if days <= InjuryModel.NIGGLE_MAX_DAYS:
		if athlete.niggle_until <= 0:
			return start_niggle(club, athlete, day, days, rng, injury_name)
		days = maxi(days, athlete.niggle_until - day)
		if injury_name.is_empty():
			injury_name = athlete.niggle
	return start(club, athlete, day, days, rng, injury_name)

## A3.1: `athlete` has a niggle from `day`, from an injury of `days` out: he stays available
## and plays on until day + InjuryModel.niggle_days(days). An AI club picks its six again
## (TeamData.select_starting_lineup rests him if a fit replacement is near his level).
## Returns start's shape with "niggle": true ("days" the injury's, for the injury table).
static func start_niggle(club: ClubData, athlete: AthleteData, day: int, days: int, rng: RandomNumberGenerator,
		injury_name: String = "") -> Dictionary:
	athlete.niggle_on = day
	athlete.niggle_until = day + InjuryModel.niggle_days(days)
	athlete.niggle = injury_name if not injury_name.is_empty() else InjuryModel.injury_name(days, rng)
	if club != null and club.team != null and not club.team.is_human and club.team.court_players.has(athlete):
		club.team.select_starting_lineup()
	return {"athlete": athlete.athlete_id, "club": club.id if club != null else "", "injury": athlete.niggle, "days": days,
		"until": athlete.niggle_until, "niggle": true}

## A3.1: the niggle has cleared. An AI club that rested him picks its six again.
static func end_niggle(club: ClubData, athlete: AthleteData) -> Dictionary:
	var entry := {"athlete": athlete.athlete_id, "club": club.id if club != null else "", "injury": athlete.niggle, "niggle": true}
	athlete.niggle_on = 0
	athlete.niggle_until = 0
	athlete.niggle = ""
	if club != null and club.team != null and not club.team.is_human and not club.team.unavailable.has(athlete) \
			and not club.team.court_players.has(athlete):
		club.team.select_starting_lineup()
	return entry

## "sore back, until 14 December" style text for a niggled athlete.
static func describe_niggle(athlete: AthleteData) -> String:
	return "%s, until %s" % [athlete.niggle, GameDate.describe(athlete.niggle_until)]

## `athlete` is back: a major injury's lasting losses and brittleness now (InjuryModel), and
## he is available again unless something else keeps him out. Returns {"athlete", "club",
## "injury", "days", "damage", "brittleness" (added)}.
static func finish(world: SimulationWorldState, club: ClubData, athlete: AthleteData) -> Dictionary:
	var days := athlete.injured_until - athlete.injured_on
	var damage := athlete.injury_damage.duplicate()
	InjuryModel.apply_damage(athlete, damage)
	var added := minf(InjuryModel.brittleness_for(days), InjuryModel.MAX - athlete.brittleness)
	if added > 0.0:
		athlete.brittleness += added
		athlete.brittleness_changes.append({"reason": athlete.injury, "amount": added})
	var entry := {"athlete": athlete.athlete_id, "club": club.id if club != null else "", "injury": athlete.injury,
		"days": days, "damage": damage, "brittleness": added}
	athlete.injured_on = 0
	athlete.injured_until = 0
	athlete.injury = ""
	athlete.injury_damage = {}
	if club != null and club.team != null:
		_release(world, club.team, athlete)
	return entry

## A match of `team`'s has been played: its six (`six`, or its six now) played it whole (a
## first guess until per-point shares are kept), the rest none; the load counts from `day`.
## A3.1: a niggle from before the match lasts NIGGLE_DAYS_PER_MATCH days longer for each
## match he plays on with it.
static func after_match(team: TeamData, day: int, six: Array = []) -> void:
	if team == null:
		return
	var played: Array = six if not six.is_empty() else team.court_players
	for athlete in team.match_players:
		InjuryModel.add_match(athlete, day, 1.0 if played.has(athlete) else 0.0)
		# A2: game time counts as training in the week's step (Training).
		if played.has(athlete):
			athlete.games_this_week += 1
		if athlete.niggle_until > 0 and athlete.niggle_on < day and played.has(athlete):
			athlete.niggle_until += InjuryModel.NIGGLE_DAYS_PER_MATCH

## Mixed into the career seed for a match's rolls and draws, so they are a stream apart
## from the training sessions' (which a club playing that day doesn't roll anyway).
const MATCH_STREAM := 0x5A3B1E

## A detailed match's injuries (MatchSimulation.injuries) as [{"club", "athlete", "days",
## "injury"}], with the clubs that played as `home` (slot a) and `away` (slot b), the worst
## one each. Reads the match only, so it may run on the worker thread that played it.
static func from_match(sim: MatchSimulation, home: String, away: String) -> Array[Dictionary]:
	var worst := {}
	for injury in sim.injuries:
		var key := str(injury["athlete"])
		if not worst.has(key) or int(injury["days"]) > int(worst[key]["days"]):
			worst[key] = {"club": home if str(injury["team"]) == "a" else away, "athlete": key,
				"days": int(injury["days"]), "injury": str(injury["injury"])}
	var found: Array[Dictionary] = []
	for key in worst:
		found.append(worst[key])
	return found

## The quick model's injuries (no points to roll for): one roll a match for each of the six
## of `club`, at MatchInjuries.match_chance for the match's `points`, on its own stream from
## (career seed, athlete, day). Before the match's load is added. Same shape as from_match.
static func quick_match(club: ClubData, day: int, points: int, world_seed: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if club == null or club.team == null:
		return found
	for athlete in club.team.court_players:
		if is_injured(athlete):
			continue
		var chance := MatchInjuries.match_chance(athlete, day, points)
		var roll := InjuryModel.roll_from(InjuryModel.roll_seed(world_seed ^ MATCH_STREAM, athlete.athlete_id.hash(), day))
		var depth := InjuryModel.depth(roll, chance)
		if depth >= 0.0:
			found.append({"club": club.id, "athlete": athlete.athlete_id, "days": InjuryModel.days_out(depth), "injury": ""})
	return found

## A match's injuries (from_match's or quick_match's entries) start for `club`'s players on
## `day`, the match day: out from today, as a session's. One already injured (playing
## through it) keeps whichever ends later. A3.1: a minor one is a niggle, or escalates one
## (knock). Returns start's (or start_niggle's) entries, with "in_match".
static func apply_match(club: ClubData, entries: Array, day: int, world_seed: int) -> Array[Dictionary]:
	var started: Array[Dictionary] = []
	if club == null or club.team == null:
		return started
	for entry in entries:
		if str(entry["club"]) != club.id:
			continue
		var athlete: AthleteData = null
		for player in club.team.match_players:
			if player.athlete_id == str(entry["athlete"]):
				athlete = player
		if athlete == null or (is_injured(athlete) and athlete.injured_until >= day + int(entry["days"])):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = InjuryModel.roll_seed(world_seed ^ MATCH_STREAM, athlete.athlete_id.hash(), day + 1)
		var report := knock(club, athlete, day, int(entry["days"]), rng, str(entry.get("injury", ""))) \
			if not is_injured(athlete) else start(club, athlete, day, int(entry["days"]), rng, str(entry.get("injury", "")))
		report["in_match"] = true
		started.append(report)
	return started

## After loading a world: each injured player is unavailable to his club again (unless he
## was playing through it: then he is in the saved six or on the bench).
static func restore(world: SimulationWorldState) -> void:
	for club in world.clubs:
		if club.team == null:
			continue
		for athlete in club.team.match_players:
			if is_injured(athlete) and not club.team.court_players.has(athlete) and not club.team.bench_players.has(athlete):
				club.team.unavailable[athlete] = true

## Draws brittleness for every athlete without it (a save from before A3), aged as on `day`.
static func ensure(world: SimulationWorldState, day: int) -> void:
	for list in [world.players, world.free_agent_players]:
		for athlete in list:
			if athlete.brittleness < 0.0:
				InjuryModel.draw(athlete, athlete.age_on(day))

## "back on 14 December" style text for an injured athlete.
static func describe(athlete: AthleteData) -> String:
	return "%s, back on %s" % [athlete.injury, GameDate.describe(athlete.injured_until)]

## The year-end summary's line for `athlete` (A3, decision 74): his physical and brittleness
## changes with their reasons, from `before` ({"vertical_jump", "speed"} before the year end)
## and this year's brittleness changes. "" when nothing changed.
## "Rossi, 33: jump −1 cm, speed −0.1, brittleness 58 → 65 (age +1, knee injury +6)".
static func summary_line(athlete: AthleteData, age: int, before: Dictionary) -> String:
	var parts: Array[String] = []
	var jump_cm := (athlete.vertical_jump - float(before.get("vertical_jump", athlete.vertical_jump))) * 100.0
	if absf(jump_cm) >= 0.5:
		parts.append("jump %s cm" % _signed(jump_cm, 0))
	var speed := athlete.speed - float(before.get("speed", athlete.speed))
	if absf(speed) >= 0.05:
		parts.append("speed %s" % _signed(speed, 1))
	var reasons: Array[String] = []
	var by_reason := {}
	var order: Array[String] = []
	var total := 0.0
	for change in athlete.brittleness_changes:
		var reason := str(change["reason"])
		if not by_reason.has(reason):
			by_reason[reason] = 0.0
			order.append(reason)
		by_reason[reason] = float(by_reason[reason]) + float(change["amount"])
		total += float(change["amount"])
	for reason in order:
		if roundi(float(by_reason[reason])) != 0:
			reasons.append("%s %s" % [reason, _signed(float(by_reason[reason]), 0)])
	var start := athlete.brittleness - total
	if roundi(athlete.brittleness) != roundi(start):
		parts.append("brittleness %d → %d%s" % [roundi(start), roundi(athlete.brittleness),
			" (%s)" % ", ".join(reasons) if not reasons.is_empty() else ""])
	if parts.is_empty():
		return ""
	return "%s, %d: %s" % [athlete.last_name, age, ", ".join(parts)]

## What a returning player lost to a major injury, "jump −2 cm, speed −0.1, stamina −3 %,
## brittleness +6", or "".
static func losses_text(entry: Dictionary, athlete: AthleteData) -> String:
	var parts: Array[String] = []
	var damage: Dictionary = entry.get("damage", {})
	if damage.has("vertical_jump"):
		# The share was of the jump before; the jump now is (1 − share) of it.
		var share := float(damage["vertical_jump"])
		parts.append("jump %s cm" % _signed(-athlete.vertical_jump * share / maxf(1.0 - share, 0.01) * 100.0, 0))
	if damage.has("speed"):
		var share := float(damage["speed"])
		parts.append("speed %s" % _signed(-athlete.speed * share / maxf(1.0 - share, 0.01), 1))
	if damage.has("stamina"):
		parts.append("stamina %s %%" % _signed(-float(damage["stamina"]) * 100.0, 0))
	if float(entry.get("brittleness", 0.0)) > 0.0:
		parts.append("brittleness %s" % _signed(float(entry["brittleness"]), 0))
	return ", ".join(parts)

static func _signed(value: float, decimals: int) -> String:
	var text := ("%." + str(decimals) + "f") % absf(value)
	if text.to_float() == 0.0:
		return "0"
	return ("+" if value > 0.0 else "−") + text

static func _available(team: TeamData) -> int:
	var count := 0
	for athlete in team.match_players:
		if not team.unavailable.has(athlete):
			count += 1
	return count

## Out of the lineup and off the bench. A starter means a new six (as a suspension does);
## anyone else just leaves the bench, so a human manager's six stands.
static func _sit_out(team: TeamData, athlete: AthleteData) -> void:
	team.unavailable[athlete] = true
	if team.court_players.has(athlete):
		team.select_starting_lineup()
	else:
		team.bench_players.erase(athlete)

## Back in the squad, unless he is also suspended, away on national duty or waits for a late
## registration. An AI club picks its six again; a human manager's six stands, with him on
## the bench.
static func _release(world: SimulationWorldState, team: TeamData, athlete: AthleteData) -> void:
	if not team.unavailable.has(athlete):
		return
	if Registrations.waiting(world, athlete) or Suspensions.is_suspended(world, athlete) or NationalDuty.is_away(world, athlete):
		return
	team.unavailable.erase(athlete)
	if team.is_human:
		if not team.court_players.has(athlete) and not team.bench_players.has(athlete):
			team.bench_players.append(athlete)
	else:
		team.select_starting_lineup()
