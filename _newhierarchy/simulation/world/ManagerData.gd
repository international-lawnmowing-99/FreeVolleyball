class_name ManagerData
extends RefCounted

## A manager as a world entity (E4, decision 5): AI or human, with tactical and strategic
## preferences, a reputation and a career history. A team plays the way its manager
## wants: `apply_to(team)` writes the tactical preferences into the team's TeamStrategy,
## which is where the match engine reads them, whenever the manager takes over a team (and
## at world creation). Any number of managers can be human (seam 2); each human manager has
## an owner id (an account or local profile). Standing orders (seam 7) are plain data the
## AI assistant will read (E5, N11).
##
## Strategic preferences: youth vs stars and contract style steer the AI's signings,
## renewals and lineups (E5, Economy and TeamLineupStrategy); rest policy waits for A3.

var id: String = ""
var name: String = ""
var nation_id: String = ""
var is_human: bool = false
var owner_id: String = ""
## 0–1: what the world thinks of them; rises with success (E6).
var reputation: float = 0.5
## Hidden, 0–1, as for athletes (P6): drives a coach's outbursts later.
var temperament: float = 0.5

# --- Tactical preferences (read by the match engine through TeamStrategy) ----------------
## The system the team plays: a built-in id (BUILTIN_SYSTEMS) or the id of one of the
## manager's own `systems` (G4). AI managers use "five_one" or "six_two".
var preferred_system: String = "five_one"
## G4: the manager's playbook, their own systems as plain data (`TeamSystem.to_dict()`),
## which go with them from job to job.
var systems: Array = []
## 0 spreads the sets around, 1 feeds the best hitter (M3b).
var set_distribution: float = 0.55
var front_court_sets: float = 1.15
var back_court_sets: float = 0.9
var middle_sets: float = 1.0
var outside_sets: float = 1.0
var block_commit: float = 1.0
var setter_opposite_double_sub: bool = false
var libero_style: String = LiberoPlan.STYLE_AUTO
var libero_count: int = 1
## How often the team sends an easy serve straight back over on the first contact (the
## dog shot, M3): 0 never, 1 whenever the serve allows it.
var dog_shot: float = 0.0
## How far the setter goes for a bad pass (decision 40(a), TeamStrategy.setter_chase).
var setter_chase: float = 0.6

# --- Strategic preferences (E5) ------------------------------------------------------------
## 0 trusts youth, 1 buys stars.
var youth_vs_stars: float = 0.5
## 0 plays the best six always, 1 rests players often.
var rest_policy: float = 0.5
## "short" or "long" contracts.
var contract_style: String = "short"
## Hidden, 0–1 (seam 5): how much the manager promises the board. One of the criteria a
## club's season goal is set from (SeasonGoals, decision 65); 0.5 is neutral, and a human
## manager counts as neutral.
var ambition: float = 0.5

## Fields a per-manager view leaves out of other managers (seam 5): the hidden ones.
## Standing orders are hidden too (seam 5: other managers' orders and tactics), among them
## the AI's systems kept per opponent (G4.4), which are its tactical intentions.
const HIDDEN_FIELDS := ["temperament", "ambition", "standing_orders"]

## Seam 7: what the AI assistant does for them when they aren't there, as plain data.
var standing_orders: Dictionary = {}
## [{"from_day", "to_day" (-1 while there), "team" (club id or "national:<nation>"), "role"}]
var history: Array = []

## A generated AI manager: preferences spread around today's defaults.
static func generate(manager_id: String, nation: String, seed_value: int) -> ManagerData:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "manager", manager_id])
	var manager := ManagerData.new()
	manager.id = manager_id
	manager.nation_id = nation
	manager.name = "Coach %s" % manager_id
	manager.reputation = rng.randf_range(0.2, 0.8)
	manager.temperament = clampf(rng.randfn(0.5, 0.15), 0.0, 1.0)
	manager.preferred_system = "six_two" if rng.randf() < 0.1 else "five_one"
	manager.set_distribution = clampf(rng.randfn(0.55, 0.12), 0.0, 1.0)
	manager.front_court_sets = clampf(rng.randfn(1.15, 0.15), 0.2, 2.5)
	manager.back_court_sets = clampf(rng.randfn(0.9, 0.15), 0.2, 2.5)
	manager.middle_sets = clampf(rng.randfn(1.0, 0.15), 0.2, 2.5)
	manager.outside_sets = clampf(rng.randfn(1.0, 0.15), 0.2, 2.5)
	manager.block_commit = clampf(rng.randfn(1.0, 0.15), 0.3, 1.7)
	manager.setter_opposite_double_sub = rng.randf() < 0.3
	manager.libero_style = LiberoPlan.STYLES[rng.randi_range(0, LiberoPlan.STYLES.size() - 1)]
	manager.libero_count = 2 if manager.libero_style == LiberoPlan.STYLE_DUAL else 1
	manager.youth_vs_stars = rng.randf()
	manager.rest_policy = rng.randf()
	manager.contract_style = "long" if rng.randf() < 0.5 else "short"
	manager.standing_orders = {"timeout_after_run": rng.randi_range(2, 4), "rest_tired_below": snappedf(rng.randf_range(0.88, 0.95), 0.01)}
	# A few managers like the dog shot; most never call it.
	manager.dog_shot = snappedf(rng.randf_range(0.05, 0.3), 0.05) if rng.randf() < 0.15 else 0.0
	# Drawn last, so every other preference stays as it was before ambition (E5).
	manager.ambition = clampf(rng.randfn(0.5, 0.2), 0.0, 1.0)
	return manager

## How much a manager's preferred system counts when choosing one for a squad (E5): the
## other system must fit the squad this share better to be chosen instead.
const SYSTEM_PREFERENCE := 0.03

## The system this manager plays with `team`'s squad (E5): the one whose best lineup fits
## the squad better (RoleFit), leaning SYSTEM_PREFERENCE towards their preferred one. A
## manager who likes the 6-2 still plays a 5-1 without two setters good enough for it.
## A human manager's choice is final (G4).
func choose_system(team: TeamData, candidates: Dictionary = {}) -> String:
	if is_human or team.match_players.size() < 6 or not ["five_one", "six_two"].has(preferred_system):
		return preferred_system
	if candidates.is_empty():
		candidates = candidate_systems()
	var fits := system_fits(team, candidates)
	var other := "five_one" if preferred_system == "six_two" else "six_two"
	return other if float(fits[other]) > float(fits[preferred_system]) * (1.0 + SYSTEM_PREFERENCE) else preferred_system

## How well `team`'s squad fits each of `candidates` (candidate_systems()'s shape): the
## total fit of its best lineup for that system (RoleFit), by system id.
static func system_fits(team: TeamData, candidates: Dictionary = {}) -> Dictionary:
	if candidates.is_empty():
		candidates = candidate_systems()
	var athlete_scores: Array[Dictionary] = []
	for athlete in team.match_players:
		athlete_scores.append(RoleFit.scores(athlete))
	var fits := {}
	for system_id in candidates:
		fits[system_id] = RoleFit.best_total(athlete_scores, candidates[system_id])
	return fits

## The systems choose_system weighs, by id, as each slot's role demands
## (RoleFit.slot_demands): worked out once, they serve every choice of a year end (P2).
static func candidate_systems() -> Dictionary:
	var systems := {}
	for system_id in ["five_one", "six_two"]:
		var system: TeamSystem = RoleTemplates.six_two_system() if system_id == "six_two" else RoleTemplates.five_one_system()
		system.initialise_default_roles()
		systems[system_id] = RoleFit.slot_demands(system)
	return systems

## Writes the tactical preferences into `team`'s strategy. `system_id` is choose_system's
## answer when the caller has it already (worked out on a thread, P2).
func apply_to(team: TeamData, system_id: String = "") -> void:
	var strategy := team.team_strategy
	if system_id == "":
		system_id = choose_system(team)
	play_system(team, system_id)
	strategy.set_distribution_preference = set_distribution
	strategy.prefer_front_court_sets = front_court_sets
	strategy.prefer_back_court_sets = back_court_sets
	strategy.prefer_middle_sets = middle_sets
	strategy.prefer_outside_sets = outside_sets
	strategy.block_commit_tendency = block_commit
	strategy.plan_setter_opposite_double_sub = setter_opposite_double_sub
	strategy.libero_style = libero_style
	strategy.libero_count_preference = libero_count
	strategy.dog_shot_rate = dog_shot
	strategy.setter_chase = setter_chase
	strategy.timeout_after_run = int(standing_orders.get("timeout_after_run", strategy.timeout_after_run))
	strategy.rest_tired_below = float(standing_orders.get("rest_tired_below", strategy.rest_tired_below))
	strategy.coach_temperament = temperament
	strategy.youth_lean = clampf(1.0 - 2.0 * youth_vs_stars, 0.0, 1.0)

## The built-in systems a manager can play, by id, as RoleTemplates builds them.
const BUILTIN_SYSTEMS := {"five_one": "5-1", "six_two": "6-2", "four_two": "4-2"}

## Whether `system_id` is a built-in system or one in this manager's playbook.
func has_system(system_id: String) -> bool:
	return BUILTIN_SYSTEMS.has(system_id) or playbook_entry(system_id) != null

## The playbook's entry (plain data) for `system_id`, or null.
func playbook_entry(system_id: String) -> Variant:
	for entry in systems:
		if str(entry.get("id", "")) == system_id:
			return entry
	return null

## Every system this manager can choose, as [id, name] pairs: the built-ins, then the
## playbook.
func system_choices() -> Array:
	var choices: Array = []
	for system_id in BUILTIN_SYSTEMS:
		choices.append([system_id, BUILTIN_SYSTEMS[system_id]])
	for entry in systems:
		choices.append([str(entry["id"]), str(entry["name"])])
	return choices

## The system `system_id` names, built fresh, or null.
func build_system(system_id: String) -> TeamSystem:
	match system_id:
		"five_one":
			return RoleTemplates.five_one_system()
		"six_two":
			return RoleTemplates.six_two_system()
		"four_two":
			return RoleTemplates.four_two_system()
	var entry: Variant = playbook_entry(system_id)
	return TeamSystem.from_dict(entry) if entry != null else null

## Gives `team` the system `system_id` (G4). The 5-1 and the 6-2 work as they always have
## (the built-in 5-1, turned into the 6-2 by the two-setter flag, TeamStrategy.playing_system),
## so AI teams are unchanged; any other system becomes the team's active system, with the
## two-setter flag on when it has two main setters. An unknown id plays the 5-1.
func play_system(team: TeamData, system_id: String) -> void:
	var strategy := team.team_strategy
	var system: TeamSystem = null
	if system_id != "five_one" and system_id != "six_two":
		system = build_system(system_id)
	if system == null:
		if team.active_system == null or team.active_system.id != RoleTemplates.FIVE_ONE_ID:
			team.active_system = RoleTemplates.five_one_system()
		strategy.preferred_setter_system = TeamStrategy.SetterSystem.TWO_SETTER if system_id == "six_two" \
			else TeamStrategy.SetterSystem.ONE_SETTER
	else:
		team.active_system = system
		var setters := 0
		for slot in range(6):
			if system.role_for_slot(slot).set_priority == PlayerRoleDefinition.SetPriority.PRIMARY:
				setters += 1
		strategy.preferred_setter_system = TeamStrategy.SetterSystem.TWO_SETTER if setters >= 2 \
			else TeamStrategy.SetterSystem.ONE_SETTER
	team.active_system.initialise_default_roles()
	strategy.configure_system(team.active_system)

## G4.3: the standing order holding a system per opponent, under this key in
## `standing_orders`: {opponent club id: system id}. Plain data on the manager (seam 7), so it
## saves with the world and an old save without it simply has none.
const OPPONENT_SYSTEMS := "opponent_systems"

## The system this manager has chosen to play against `opponent_id` (a club id), or "" for
## their usual one.
func system_against(opponent_id: String) -> String:
	var orders: Dictionary = standing_orders.get(OPPONENT_SYSTEMS, {})
	return str(orders.get(opponent_id, ""))

## Keeps `system_id` as the system against `opponent_id`; "" removes the order. The career
## checks the ids first (CareerCommands).
func set_system_against(opponent_id: String, system_id: String) -> void:
	var orders: Dictionary = standing_orders.get(OPPONENT_SYSTEMS, {})
	if system_id == "":
		orders.erase(opponent_id)
	else:
		orders[opponent_id] = system_id
	if orders.is_empty():
		standing_orders.erase(OPPONENT_SYSTEMS)
	else:
		standing_orders[OPPONENT_SYSTEMS] = orders

# --- G4.4: an AI manager's system per opponent ------------------------------------------
## How much better (in rating points) one side's measure must be for an AI manager to keep
## the other system against an opponent: the mean block of the opponent's three best
## blockers against the mean spike of the manager's own three best attackers. First guesses
## (decision 64).
const OPPONENT_BLOCK_EDGE := 5.0
## The other system must fit the manager's squad at least this share as well as their usual
## one (system_fits) before they keep it for anyone: the squad has to be able to play it.
const OPPONENT_FIT_TOLERANCE := 0.02

## The mean of `team`'s three best `field` ratings ("block", "spike") in the squad.
static func top_three(team: TeamData, field: String) -> float:
	var values: Array[float] = []
	for athlete in team.match_players:
		values.append(float(athlete.get(field)))
	if values.is_empty():
		return 0.0
	values.sort()
	values.reverse()
	var count := mini(3, values.size())
	var total := 0.0
	for i in range(count):
		total += values[i]
	return total / float(count)

## The system an AI manager who usually plays `usual` keeps against a block of `their_block`
## with an attack of `own_attack` (both top_three). Against a block clearly better than the
## attack, a 5-1 manager keeps the 6-2, which always has three hitters in the front row;
## against a block clearly weaker, a 6-2 manager keeps the 5-1, with their best setter on
## court all match. Anything closer, the usual system.
static func opponent_system_choice(usual: String, own_attack: float, their_block: float) -> String:
	if usual == "five_one" and their_block - own_attack >= OPPONENT_BLOCK_EDGE:
		return "six_two"
	if usual == "six_two" and own_attack - their_block >= OPPONENT_BLOCK_EDGE:
		return "five_one"
	return usual

## G4.4: an AI manager plans the system they keep against each of `opponent_blocks` (club id
## -> the opponent's top_three block), for `team` playing `usual` (choose_system's answer),
## and keeps it in the same standing order as a human manager's (OPPONENT_SYSTEMS). The
## orders are planned afresh each time (the squads have changed), so earlier ones go. A
## human manager's orders are their own and are never touched. Deterministic: it reads only
## the squads, so no dice.
func plan_opponent_systems(team: TeamData, usual: String, opponent_blocks: Dictionary, candidates: Dictionary = {}) -> void:
	if is_human:
		return
	standing_orders.erase(OPPONENT_SYSTEMS)
	if not ["five_one", "six_two"].has(usual) or team.match_players.size() < 6:
		return
	var other := "five_one" if usual == "six_two" else "six_two"
	var fits := system_fits(team, candidates)
	if float(fits[other]) < float(fits[usual]) * (1.0 - OPPONENT_FIT_TOLERANCE):
		return
	var attack := top_three(team, "spike")
	var ids: Array = opponent_blocks.keys()
	ids.sort()
	for opponent_id in ids:
		var choice := opponent_system_choice(usual, attack, float(opponent_blocks[opponent_id]))
		if choice != usual:
			set_system_against(str(opponent_id), choice)

## The team `club_id` sends out against `opponent_id` (G4.4): `team` itself, unless its AI
## manager keeps another system for that opponent, when a match-only copy set up for it
## (that system and the best six for it). The copy shares the athletes, which the match
## copies again, and writes nothing on the club's team or on them, so matches played
## together on worker threads (P2) stay apart. A human club's team is set up by the career
## itself (CareerLoop._apply_manager, G4.3), so it is always given back as it is.
static func team_for_match(world: SimulationWorldState, club_id: String, opponent_id: String, team: TeamData) -> TeamData:
	if team == null or team.is_human or world == null:
		return team
	var manager_id := str(world.manager_of.get(club_id, ""))
	if manager_id == "":
		return team
	for manager in world.managers:
		if manager.id == manager_id:
			return manager.team_against(team, opponent_id)
	return team

## `team` as this (AI) manager plays it against `opponent_id`; see team_for_match.
func team_against(team: TeamData, opponent_id: String) -> TeamData:
	var system_id := system_against(opponent_id)
	if is_human or system_id == "" or not has_system(system_id):
		return team
	var view := TeamData.new()
	view.team_name = team.team_name
	view.is_human = team.is_human
	view.match_players = team.match_players
	view.unavailable = team.unavailable
	view.rotations_elapsed = team.rotations_elapsed
	view.team_lineup_weight_profile = team.team_lineup_weight_profile
	view.team_strategy = TeamMatchData.copy_strategy(team.team_strategy, view)
	play_system(view, system_id)
	var available: Array[AthleteData] = team.match_players
	if not team.unavailable.is_empty():
		available = team.match_players.filter(func(a: AthleteData) -> bool: return not team.unavailable.has(a))
	# E5/A3.2: whom the manager rests for this match sits out in this system too.
	if not team.rested.is_empty():
		var fit: Array[AthleteData] = available.filter(func(a: AthleteData) -> bool: return not team.rested.has(a.athlete_id))
		if fit.size() >= 6:
			available = fit
	# Not TeamData.select_starting_lineup(): that numbers the shared athletes' rotation spots.
	view.court_players = view.team_strategy.select_starting_lineup(available)
	for athlete in available:
		if not view.court_players.has(athlete):
			view.bench_players.append(athlete)
	return view

## Starts a job on `day`; `team_key` is a club id or "national:<nation>". An AI manager's
## systems kept per opponent were planned for their old squad, so they go (G4.4).
func take_job(team_key: String, role: String, day: int) -> void:
	if not is_human:
		standing_orders.erase(OPPONENT_SYSTEMS)
	for job in history:
		if int(job["to_day"]) < 0 and str(job["role"]) == role:
			job["to_day"] = day
	history.append({"from_day": day, "to_day": -1, "team": team_key, "role": role})

## Ends the job held in `role` on `day` (sacked, or moved on).
func leave_job(role: String, day: int) -> void:
	for job in history:
		if int(job["to_day"]) < 0 and str(job["role"]) == role:
			job["to_day"] = day

## The team this manager holds in `role` now, or "".
func current_team(role: String = "club") -> String:
	for job in history:
		if int(job["to_day"]) < 0 and str(job["role"]) == role:
			return str(job["team"])
	return ""

const FIELDS: Array[String] = ["id", "name", "nation_id", "is_human", "owner_id", "reputation", "temperament",
	"preferred_system", "set_distribution", "front_court_sets", "back_court_sets", "middle_sets", "outside_sets",
	"block_commit", "setter_opposite_double_sub", "libero_style", "libero_count", "dog_shot", "setter_chase", "youth_vs_stars", "rest_policy",
	"contract_style", "standing_orders", "history", "systems", "ambition"]

func to_dict() -> Dictionary:
	var data := {}
	for field in FIELDS:
		var value: Variant = get(field)
		data[field] = value.duplicate(true) if value is Dictionary or value is Array else value
	return data

static func from_dict(data: Dictionary) -> ManagerData:
	var manager := ManagerData.new()
	for field in FIELDS:
		if data.has(field):
			var value: Variant = data[field]
			manager.set(field, value.duplicate(true) if value is Dictionary or value is Array else value)
	return manager
