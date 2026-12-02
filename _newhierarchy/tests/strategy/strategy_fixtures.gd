extends RefCounted

## Hand-built teams for the strategy and role tests, so each test controls exactly who
## plays where. Ratings default to 50 and can be overridden per athlete.
##
## Since M5h athletes have no position label: a team is built from built-in template ids
## in slot order, with a matching system, and the match maps each starter to their slot.

const S := RoleTemplates.SETTER_ID
const OH := RoleTemplates.OUTSIDE_ID
const MB := RoleTemplates.MIDDLE_ID
const OPP := RoleTemplates.OPPOSITE_ID
const L := RoleTemplates.LIBERO_ID

## A conventional 5-1 in rotation order (positions 1–6): setter serving, opposite
## across from them in 4, outsides in 2 and 5, middles in 3 and 6.
const FIVE_ONE: Array[String] = [S, OH, MB, OPP, OH, MB]

static func athlete(name: String, rotation_position: int = 1, overrides: Dictionary = {}) -> AthleteStats:
	var stats := AthleteStats.new()
	stats.firstName = name
	stats.lastName = "Test"
	stats.serve = 50.0
	stats.reception = 50.0
	stats.dump = 50.0
	stats.spike = 50.0
	stats.block = 50.0
	stats.speed = 6.5
	stats.height = 1.9
	stats.verticalJump = 0.8
	stats.spikeHeight = 3.2
	stats.blockHeight = 3.1
	stats.gameRead = 0.6
	stats.stamina = 0.5
	stats.rotationPosition = rotation_position
	# `AthleteStats.set` is a rating that hides `Object.set()`, so write through an
	# untyped reference by key.
	var untyped: Variant = stats
	untyped["set"] = 50.0
	for key in overrides:
		untyped[key] = overrides[key]
	return stats

## A team whose system has the given built-in templates in slot order, with one athlete
## per slot in that order (slot i starts in position i + 1). `overrides` maps a slot to
## rating overrides for that athlete.
static func team(kinds: Array = FIVE_ONE, overrides: Dictionary = {}) -> TeamData:
	var ids: Array[String] = []
	ids.assign(kinds)
	var team_data := TeamData.new()
	team_data.teamName = "T"
	team_data.active_system = RoleTemplates.system_from(ids, "test-system", "Test")
	team_data.teamStrategy.configure_system(team_data.active_system)
	var players: Array[AthleteStats] = []
	for i in range(kinds.size()):
		players.append(athlete("P%d" % (i + 1), i + 1, overrides.get(i, {})))
	team_data.courtPlayers = players
	team_data.matchPlayers = players.duplicate()
	return team_data

## The team's match data. Players in a libero slot are designated liberos.
static func match_data(team_data: TeamData) -> TeamMatchData:
	var tmd := TeamMatchData.new(team_data)
	for player in tmd.court_players:
		if kind(tmd, player) == L:
			tmd.liberos.append(player)
	return tmd

## The built-in template id of the athlete's role in this match ("" for none).
static func kind(tmd: TeamMatchData, player: AthleteStats) -> String:
	return RoleResolver.role_of(tmd, player).id if RoleResolver.slot_for(tmd, player) >= 0 else ""

## The court player at a rotation position.
static func at(tmd: TeamMatchData, rotation_position: int) -> AthleteStats:
	for player in tmd.court_players:
		if player.rotationPosition == rotation_position:
			return player
	return null

## A 5-1 match turned until a player of `kind_id` stands in `rotation_position`:
## {"athlete": …, "match_data": …}. Replaces the labelled stand-alone athletes the tests
## used before M5h. `overrides` apply to every athlete.
static func place(kind_id: String, rotation_position: int, overrides: Dictionary = {}) -> Dictionary:
	var by_slot := {}
	for slot in range(6):
		by_slot[slot] = overrides
	var tmd := match_data(team(FIVE_ONE, by_slot))
	for _rotation in range(6):
		var player := at(tmd, rotation_position)
		if kind(tmd, player) == kind_id:
			return {"athlete": player, "match_data": tmd}
		tmd.rotate_on_sideout()
	return {}
