extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U7 (docs/ui-design.md §7.12): every generated club has colours, a crest recipe and kits; the
## same seed gives the same identities and draws nothing from the sim's streams; they survive
## a save and load; a save from before U7 gets them on load, the same every time; and the
## colour maths behind them is right.

const NATIONS: Array[String] = ["ITA", "VAT", "BRA"]
const PATH := "user://club_identity_test.res"

var _cached: SimulationWorldState

func _world(seed_value: int = 5) -> SimulationWorldState:
	var settings := WorldGenerationSettings.new()
	settings.scale = 0.1
	settings.nation_ids.assign(NATIONS)
	var world := SimulationWorldState.new()
	world.nations = NationCatalogue.load_default()
	world.generation_settings = settings
	WorldGenerator.new().generate(world, settings, seed_value)
	return world

func _shared() -> SimulationWorldState:
	if _cached == null:
		_cached = _world()
	return _cached

func test_every_club_has_colours_a_crest_and_kits() -> void:
	var world := _shared()
	check(world.clubs.size() > 2, "clubs generated")
	for club in world.clubs:
		var identity := club.identity
		if not check(identity != null, "%s has an identity" % club.id):
			continue
		check(ColourMetrics.delta_e(identity.primary, identity.secondary) >= ClubIdentity.MIN_PAIR_DISTANCE,
			"%s's two colours are far apart" % club.id)
		check(ClubIdentity.SHAPES.has(identity.crest.get("shape")), "a crest shape")
		check(ClubIdentity.DIVISIONS.has(identity.crest.get("division")), "a division")
		check(ClubIdentity.EMBLEMS.has(identity.crest.get("emblem")), "an emblem")
		check(ColourMetrics.contrast(identity.crest["edge"], ClubIdentity.INK) >= 3.0, "an edge that holds on dark surfaces")
		for kit_name in ["home", "away", "libero"]:
			var kit: Dictionary = identity.kits.get(kit_name, {})
			check_eq(kit.keys().size(), 4, "%s's %s kit has base, shoulders, trim and number" % [club.id, kit_name])
		var libero: Color = identity.kits["libero"]["base"]
		check(ColourMetrics.delta_e(libero, identity.kits["home"]["base"]) >= 15.0
			and ColourMetrics.delta_e(libero, identity.kits["away"]["base"]) >= 15.0, "%s's libero kit contrasts with both" % club.id)

func test_same_seed_same_identities_and_sim_untouched() -> void:
	var a := _shared()
	var b := _world()
	var c := _world(6)
	var differs := false
	for i in range(a.clubs.size()):
		check_eq(b.clubs[i].identity.to_dict(), a.clubs[i].identity.to_dict(), "%s: the same identity" % a.clubs[i].id)
		differs = differs or c.clubs[i].identity.to_dict() != a.clubs[i].identity.to_dict()
	check(differs, "another seed gives other identities")
	# The fingerprint probes check the matches and careers; here, the athletes drawn.
	var athletes_before := a.players.map(func(athlete: AthleteData) -> String: return "%s %.4f" % [athlete.athlete_id, WorldGenerator.overall(athlete)])
	check_eq(athletes_before, b.players.map(func(athlete: AthleteData) -> String: return "%s %.4f" % [athlete.athlete_id, WorldGenerator.overall(athlete)]),
		"the athletes are the same (identity draws from its own RNG)")

func test_save_and_load_keep_identity() -> void:
	var world := _shared()
	check_eq(WorldSave.save_to(world, PATH), OK, "saved")
	var loaded := WorldSave.load_from(PATH)
	if not check(loaded != null, "loaded"):
		return
	for i in range(world.clubs.size()):
		check_eq(loaded.clubs[i].identity.to_dict(), world.clubs[i].identity.to_dict(), "%s keeps its identity" % world.clubs[i].id)
	check(loaded.clubs[0].identity.primary is Color, "colours come back as colours")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func test_old_save_gets_identities_on_load_deterministically() -> void:
	var save := WorldSave.create(_shared())
	for entry in save.world["clubs"]:
		entry.erase("identity")
	var first := WorldSave.restore(save)
	var second := WorldSave.restore(save)
	for i in range(first.clubs.size()):
		check(first.clubs[i].identity != null, "%s gets an identity" % first.clubs[i].id)
		check_eq(second.clubs[i].identity.to_dict(), first.clubs[i].identity.to_dict(), "the same on every load")

func test_injected_colours_replace_generated_ones() -> void:
	var world := _shared()
	var club: ClubData = world.clubs[0]
	var shape: String = club.identity.crest["shape"]
	club.identity.recolour(Color("#1F4FA8"), Color("#F5C518"))
	check_eq(club.identity.primary, Color("#1F4FA8"), "primary from the data")
	check_eq(club.identity.kits["home"]["base"], Color("#1F4FA8"), "the home kit follows")
	check_eq(club.identity.crest["shape"], shape, "the crest keeps its shape")
	_cached = null

func test_ciede2000_matches_published_pairs() -> void:
	# Sharma, Wu and Dalal (2005), table 1: pairs 1, 7 and 17.
	check(absf(ColourMetrics.ciede2000(Vector3(50, 2.6772, -79.7751), Vector3(50, 0, -82.7485)) - 2.0425) < 0.0001, "pair 1")
	check(absf(ColourMetrics.ciede2000(Vector3(50, 0, 0), Vector3(50, -1, 2)) - 2.3669) < 0.0001, "pair 7")
	check(absf(ColourMetrics.ciede2000(Vector3(50, 2.5, 0), Vector3(73, 25, -18)) - 27.1492) < 0.0001, "pair 17")
	check_eq(snappedf(ColourMetrics.delta_e(Color.RED, Color.RED), 0.001), 0.0, "a colour against itself")

func test_nation_colours_are_stable_and_distinct() -> void:
	for nation_id in ["ITA", "BRA", "JPN", "VAT"]:
		var colours := ClubIdentity.nation_colours(nation_id)
		check_eq(ClubIdentity.nation_colours(nation_id), colours, "%s: the same every time" % nation_id)
		check(ColourMetrics.delta_e(colours[0], colours[1]) >= ClubIdentity.MIN_PAIR_DISTANCE, "%s: two different colours" % nation_id)
