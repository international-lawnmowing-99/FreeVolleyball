extends RefCounted

## Hand-built teams for the strategy module tests, so each test controls exactly who
## plays where. Ratings default to 50 and can be overridden per athlete.

const S := SimEnums.Role.Setter
const OH := SimEnums.Role.Outside
const MB := SimEnums.Role.Middle
const OPP := SimEnums.Role.Opposite
const L := SimEnums.Role.Libero

## A conventional 5-1 in rotation order (positions 1–6): setter serving, opposite
## across from them in 4, outsides in 2 and 5, middles in 3 and 6.
const FIVE_ONE: Array = [S, OH, MB, OPP, OH, MB]

static func athlete(name: String, role: SimEnums.Role, rotation_position: int = 1, overrides: Dictionary = {}) -> AthleteStats:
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
	TeamLineupStrategy.assign_role(stats, role)
	# `AthleteStats.set` is a rating that hides `Object.set()`, so write through an
	# untyped reference by key.
	var untyped: Variant = stats
	untyped["set"] = 50.0
	for key in overrides:
		untyped[key] = overrides[key]
	return stats

## A team whose court players have the given roles, in rotation order. `overrides`
## maps a court index (0 = position 1) to rating overrides for that athlete.
static func team(roles: Array = FIVE_ONE, overrides: Dictionary = {}) -> TeamData:
	var team_data := TeamData.new()
	team_data.teamName = "T"
	var players: Array[AthleteStats] = []
	for i in range(roles.size()):
		var player := athlete("P%d" % (i + 1), roles[i], i + 1, overrides.get(i, {}))
		players.append(player)
	team_data.courtPlayers = players
	team_data.matchPlayers = players.duplicate()
	return team_data

static func match_data(team_data: TeamData) -> TeamMatchData:
	return TeamMatchData.new(team_data)

## The court player at a rotation position.
static func at(team_match_data: TeamMatchData, rotation_position: int) -> AthleteStats:
	for player in team_match_data.court_players:
		if player.rotationPosition == rotation_position:
			return player
	return null
