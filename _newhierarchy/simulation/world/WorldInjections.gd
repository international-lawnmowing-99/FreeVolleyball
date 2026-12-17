class_name WorldInjections
extends RefCounted

## Hand-authored athletes, clubs and sponsors placed into a new world (W4b): the backers of
## the funding gimmick, who become players, and the easter eggs. Read from a JSON file
## (`Data/injections.json` by default, `WorldGenerationSettings.injections_path`) after
## rosters are assigned and before national teams are picked, so an injected athlete can be
## picked for their country. Entries for nations not in the world are skipped.
##
## The file:
##   {"athletes": [{"id", "first_name", "last_name", "nation", "age", "skill",
##                  "ratings": {field: value}, "tags": [...], "club": club name or "",
##                  "free_agent": bool}],
##    "clubs": [{"nation", "tier", "index", "name", "colours": ["#rrggbb", "#rrggbb"] (optional)}],
##    "sponsors": [{"name", "default": bool, …}]}
##
## An athlete is generated like any other from an RNG seeded by their id (so the same file
## gives the same athlete), then their `ratings` override what was drawn. They join the
## named club of their nation (else its top club), pushing the club's weakest player out
## to the free agents when the squad is full, unless `free_agent` is set. A club entry
## renames a generated club: the `index`-th (0 first) of the nation's `tier`; its `colours`
## (primary, secondary; U7) replace the generated ones, and its crest and kits follow them.

const DEFAULT_PATH := "res://Data/injections.json"
const DEFAULT_SKILL := 50.0
const DEFAULT_AGE := 25
## Ratings an entry may set (through set_indexed: the athlete has a field named `set`); reach heights are worked out again when height or jump change.
const RATING_FIELDS: Array[String] = ["height", "vertical_jump", "speed", "stamina", "serve", "reception", "set",
	"dump", "spike", "block", "game_read", "temperament"]

static func load_file(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("WorldInjections: %s is not a JSON object" % path)
		return {}
	return parsed

## Applies `data` to `world`. `athletes_by_nation` (nation id -> athletes, best first) gains
## the injected athletes so national-team selection sees them. Returns what was placed.
static func apply(world: SimulationWorldState, data: Dictionary, athletes_by_nation: Dictionary = {},
		squad_size: int = 14) -> Dictionary:
	var report := {"athletes": [], "clubs": [], "sponsors": 0, "skipped": []}
	for spec in data.get("clubs", []):
		var club := _club_for(world, str(spec.get("nation", "")), int(spec.get("tier", 0)), int(spec.get("index", 0)))
		if club == null:
			report["skipped"].append("club %s" % str(spec.get("name", "")))
			continue
		club.name = str(spec.get("name", club.name))
		club.team.team_name = club.name
		var colours: Array = spec.get("colours", [])
		if club.identity != null and colours.size() == 2:
			club.identity.recolour(Color(str(colours[0])), Color(str(colours[1])))
		report["clubs"].append(club.id)
	for spec in data.get("athletes", []):
		var nation_id := str(spec.get("nation", ""))
		if not world.leagues_by_nation.has(nation_id):
			report["skipped"].append("athlete %s" % str(spec.get("id", "")))
			continue
		var athlete := make_athlete(spec)
		world.players.append(athlete)
		if athletes_by_nation.has(nation_id):
			var pool: Array = athletes_by_nation[nation_id]
			pool.append(athlete)
			pool.sort_custom(func(x: AthleteData, y: AthleteData) -> bool: return x.overall() > y.overall())
		if bool(spec.get("free_agent", false)):
			world.free_agent_players.append(athlete)
		else:
			_join_club(world, athlete, str(spec.get("club", "")), squad_size)
		report["athletes"].append(athlete.athlete_id)
	for spec in data.get("sponsors", []):
		world.sponsors.append((spec as Dictionary).duplicate(true))
		report["sponsors"] = int(report["sponsors"]) + 1
	return report

## One injected athlete from its entry.
static func make_athlete(spec: Dictionary) -> AthleteData:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("injection|" + str(spec.get("id", "")))
	var first: Array[String] = [str(spec.get("first_name", "Player"))]
	var last: Array[String] = [str(spec.get("last_name", "Unknown"))]
	var age := int(spec.get("age", DEFAULT_AGE))
	var athlete := AthleteGenerator.generate_athlete(rng, first, last, float(spec.get("skill", DEFAULT_SKILL)), age)
	athlete.athlete_id = "INJ-%s" % str(spec.get("id", ""))
	athlete.nationality_id = str(spec.get("nation", ""))
	var ratings: Dictionary = spec.get("ratings", {})
	for field in RATING_FIELDS:
		if ratings.has(field):
			athlete.set_indexed(NodePath(field), float(ratings[field]))
	if ratings.has("height") or ratings.has("vertical_jump"):
		athlete.spike_height = athlete.height * AthleteGenerator.ARM_FACTOR_SPIKE + athlete.vertical_jump
		athlete.block_height = athlete.height * AthleteGenerator.ARM_FACTOR_BLOCK + athlete.vertical_jump
		athlete.dig_height = athlete.height / 1.6
		athlete.standing_set_height = athlete.height * 1.15
		athlete.jump_set_height = athlete.standing_set_height + athlete.vertical_jump
	# Birth date, potential and training age from the final ratings and the injected id
	# (F4's ID-seeded traits); that also redraws temperament, so an override goes on after.
	AthleteGenerator._add_f4_traits(athlete, age, AthleteGenerator.REFERENCE_YEAR)
	if ratings.has("temperament"):
		athlete.temperament = float(ratings["temperament"])
	athlete.presentation_tags.assign(spec.get("tags", []))
	return athlete

static func _club_for(world: SimulationWorldState, nation_id: String, tier: int, index: int) -> ClubData:
	var clubs: Array = world.clubs.filter(func(club: ClubData) -> bool:
		return club.nation_id == nation_id and club.tier == tier)
	clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool: return a.id < b.id)
	return clubs[index] if index >= 0 and index < clubs.size() else null

static func _join_club(world: SimulationWorldState, athlete: AthleteData, club_name: String, squad_size: int) -> void:
	var club: ClubData = null
	for candidate in world.clubs:
		if candidate.nation_id == athlete.nationality_id and (club_name.is_empty() or candidate.name == club_name):
			if club == null or candidate.tier < club.tier or (candidate.tier == club.tier and candidate.id < club.id):
				club = candidate
	if club == null:
		world.free_agent_players.append(athlete)
		return
	var squad: Array = club.team.match_players
	if squad.size() >= squad_size:
		var weakest: AthleteData = squad[0]
		for member in squad:
			if member.overall() < weakest.overall():
				weakest = member
		squad.erase(weakest)
		world.free_agent_players.append(weakest)
	squad.append(athlete)
	if squad.size() >= 6:
		club.team.select_starting_lineup()
