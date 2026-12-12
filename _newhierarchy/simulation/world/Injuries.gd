class_name Injuries
extends RefCounted

## Injuries in a world, day by day (A3; the model is InjuryModel's, docs/injuries.md).
## Until A2 brings training, every club trains five sessions a week (Monday to Friday, not
## on its own match days, not in the June–July break), and each session is a roll for each
## athlete in the squad who isn't injured. An injured player is in the squad and paid but
## out of every lineup and match, quick or detailed (TeamData.unavailable, as for P6.1's
## suspensions), and back on `injured_until`, at the start of that day. A major injury
## leaves lasting losses and more brittleness, applied on return.
##
## The injury is the athlete's own (AthleteData.injured_on/injured_until/injury), so it
## goes with him if he changes clubs and is saved with him. Each roll has its own stream,
## seeded by (career seed, athlete, day): no match's or the career's rolls move with it.
## Match injuries (per point, and the quick model's per match) come with A3b; here matches
## only add load (InjuryModel.add_match).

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
## player. Returns {"started": [...], "ended": [...] (start's and finish's entries),
## "clubs": {club id: true} whose available players changed}.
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
			athlete.recent_load = load + InjuryModel.SESSION_LOAD
			athlete.load_day = day
			var seed_value := InjuryModel.roll_seed(world_seed, athlete.athlete_id.hash(), day)
			var roll := InjuryModel.roll_from(seed_value)
			if roll < chance:
				rng.seed = seed_value
				report["started"].append(start(club, athlete, day, InjuryModel.days_out(1.0 - roll / chance), rng))
				report["clubs"][club.id] = true
	# Free agents heal too (nobody's lineup to change).
	for athlete in world.free_agent_players:
		if is_injured(athlete) and day >= athlete.injured_until:
			finish(world, null, athlete)
	return report

## `athlete` of `club` is injured on `day` for `days`: out from today, back on day + days.
## Returns {"athlete", "club", "injury", "days", "until"}.
static func start(club: ClubData, athlete: AthleteData, day: int, days: int, rng: RandomNumberGenerator) -> Dictionary:
	athlete.injured_on = day
	athlete.injured_until = day + days
	athlete.injury = InjuryModel.injury_name(days, rng)
	athlete.injury_damage = InjuryModel.lasting_damage(days, rng)
	if club != null and club.team != null and _available(club.team) > MIN_AVAILABLE:
		_sit_out(club.team, athlete)
	return {"athlete": athlete.athlete_id, "club": club.id if club != null else "", "injury": athlete.injury, "days": days,
		"until": athlete.injured_until}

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

## A match of `team`'s has been played: its six played it whole (a first guess until per-point
## shares are kept), the rest none; the load counts from `day`.
static func after_match(team: TeamData, day: int) -> void:
	if team == null:
		return
	for athlete in team.match_players:
		InjuryModel.add_match(athlete, day, 1.0 if team.court_players.has(athlete) else 0.0)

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
