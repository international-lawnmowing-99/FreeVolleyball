class_name ClubIdentity
extends RefCounted

## A club's look (U7, docs/ui-design.md §7.12, decision 97): its primary and secondary
## colours, its crest recipe and its home, away and libero kits. Data only: the world
## generator writes it and the save keeps it, and the sim never reads it for play. Drawing is
## the presentation's (ClubCrest, ClubTokens).
##
## Generated where the data gives none, from the club's nation's colours with variation for
## about a third of clubs and a palette of sporting colours for the rest (ui-design §14 Q6's
## proposal). `Data/nations.json` holds no flag colours yet, so a nation's two colours are
## drawn from a flag palette by the nation's id (`nation_colours`). Every draw is from an RNG
## of its own, seeded from the world seed and the nation id, never from the streams the sim
## uses, so adding identity changes no match or career.

const SHAPES: Array[String] = ["heater", "round", "hex", "diamond", "badge"]
const DIVISIONS: Array[String] = ["chevron", "pale", "stripes", "bend", "chief", "ring"]
const EMBLEMS: Array[String] = ["ball", "tower", "star", "wave", "peak", "bolt", "sun", "crown"]

## Colours flags are made of, for nations' colours.
const FLAG_COLOURS: Array[String] = ["#D52B1E", "#FFFFFF", "#0033A0", "#6CACE4", "#009A44", "#FFD100",
	"#111111", "#FF8200", "#8A1538"]
## Sporting colours clubs wear, for primaries not taken from the nation.
const CLUB_PALETTE: Array[String] = ["#C8213A", "#A6192E", "#6D1A36", "#E8742A", "#F5C518", "#7AC143",
	"#1E7A46", "#0F5E3B", "#0F7C7A", "#16B3A3", "#4FA3E0", "#1F6FD1", "#1F4FA8", "#0B2545", "#4B2A86",
	"#7A3FB5", "#C2185B", "#E86FA0", "#1B1B1F", "#F4F4F0", "#7B4A2A", "#7A1F3D", "#2E3A59", "#00A3AD"]
const WHITE := Color("#F4F4F0")
const BLACK := Color("#15161A")
const GOLD := Color("#F5C518")
## Libero kit bases, the one that stands furthest from both other kits is taken.
const LIBERO_COLOURS: Array[String] = ["#FFD100", "#C6F432", "#FF8200", "#00C2D1", "#E8338B", "#F4F4F0",
	"#15161A", "#7A3FB5"]
## The darkest surface crests sit on (ui-design §7.2 `surface.0`): a crest's edge holds at 3:1 on it.
const INK := Color("#0B1220")
## How far apart (CIEDE2000) a club's two colours must be, so a team that switches to its
## secondary colour (§7.2) really changes.
const MIN_PAIR_DISTANCE := 30.0
## Clubs of one nation whose both colours are closer than this to another's are redrawn.
const MIN_CLUB_DISTANCE := 12.0
const NATION_SHARE := 0.35

var primary := Color.GRAY
var secondary := Color.WHITE
## {"shape", "division", "emblem" (names from the lists above), "field", "band",
## "emblem_colour", "edge" (Color), and "emblem_outline" (Color) where the emblem needs one}.
var crest: Dictionary = {}
## {"home", "away", "libero"}: each {"base", "shoulders", "trim", "number"} (Color).
var kits: Dictionary = {}
## Whether the crest's field is the secondary colour (and its band the primary).
var crest_swapped := false

## A nation's two colours, the same for every world.
static func nation_colours(nation_id: String) -> Array[Color]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash("nation-colours|" + nation_id))
	var first := Color(FLAG_COLOURS[rng.randi_range(0, FLAG_COLOURS.size() - 1)])
	if first == Color.WHITE:
		first = Color(FLAG_COLOURS[rng.randi_range(2, FLAG_COLOURS.size() - 1)])
	var second := first
	while ColourMetrics.delta_e(first, second) < MIN_PAIR_DISTANCE:
		second = Color(FLAG_COLOURS[rng.randi_range(0, FLAG_COLOURS.size() - 1)])
	return [first, second]

## Identities for every club in `clubs` that has none, nation by nation in id order, each
## nation from its own RNG (from `seed_value` and the nation id), so adding a nation changes
## no other nation's clubs.
static func assign(clubs: Array, seed_value: int) -> void:
	var by_nation := {}
	for club in clubs:
		if not by_nation.has(club.nation_id):
			by_nation[club.nation_id] = []
		by_nation[club.nation_id].append(club)
	var nation_ids := by_nation.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		var list: Array = by_nation[nation_id]
		list.sort_custom(func(a: ClubData, b: ClubData) -> bool: return a.id < b.id)
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(hash("club-identity|%d|%s" % [seed_value, nation_id]))
		var taken: Array[ClubIdentity] = []
		for club in list:
			if club.identity != null:
				taken.append(club.identity)
				continue
			club.identity = generate(rng, nation_id, taken)
			taken.append(club.identity)

## One identity from `rng`, kept apart from the identities `taken` by the nation's other clubs.
static func generate(rng: RandomNumberGenerator, nation_id: String, taken: Array = []) -> ClubIdentity:
	var nation := nation_colours(nation_id)
	var identity := ClubIdentity.new()
	for attempt in range(8):
		var from_nation := rng.randf() < NATION_SHARE
		var base: Color = nation[rng.randi_range(0, 1)] if from_nation else Color(CLUB_PALETTE[rng.randi_range(0, CLUB_PALETTE.size() - 1)])
		var first := _varied(rng, base)
		var second := _secondary_for(rng, first, nation if from_nation else [])
		identity.primary = first
		identity.secondary = second
		if attempt == 7 or not _too_close(identity, taken):
			break
	identity.crest = {"shape": SHAPES[rng.randi_range(0, SHAPES.size() - 1)],
		"division": DIVISIONS[rng.randi_range(0, DIVISIONS.size() - 1)],
		"emblem": EMBLEMS[rng.randi_range(0, EMBLEMS.size() - 1)]}
	identity.crest_swapped = rng.randf() < 0.3
	identity.recolour(identity.primary, identity.secondary)
	return identity

## Gives the club `first` and `second` as its colours and derives the crest's colours and the
## kits from them (no draws: shape, division and emblem stay). For colours from data.
func recolour(first: Color, second: Color) -> void:
	primary = first
	secondary = second
	var field := secondary if crest_swapped else primary
	var band := primary if crest_swapped else secondary
	crest["field"] = field
	crest["band"] = band
	# The emblem sits on the band in a ring and across field and band otherwise: its colour is
	# the one that stands out from what lies behind it, and where nothing stands out from both
	# (gold and black), it gets an outline in the colour furthest from its own.
	var behind: Array = [band] if str(crest.get("division", "")) == "ring" else [field, band]
	var emblem := WHITE
	var best_gap := -1.0
	for candidate in [field, band, WHITE, BLACK]:
		var gap := 21.0
		for colour in behind:
			gap = minf(gap, ColourMetrics.contrast(candidate, colour))
		if gap > best_gap:
			best_gap = gap
			emblem = candidate
	crest["emblem_colour"] = emblem
	if best_gap < 2.5:
		crest["emblem_outline"] = ColourMetrics.best_contrast(emblem, [WHITE, BLACK])
	else:
		crest.erase("emblem_outline")
	var lighter := primary if ColourMetrics.luminance(primary) > ColourMetrics.luminance(secondary) else secondary
	crest["edge"] = ColourMetrics.lightened_to_contrast(lighter, INK, 3.0)
	var home := _kit(primary, secondary, secondary)
	var away := _kit(secondary, primary, primary)
	var libero_base := Color(LIBERO_COLOURS[0])
	var best := -1.0
	for hex in LIBERO_COLOURS:
		var candidate := Color(hex)
		var distance := minf(ColourMetrics.delta_e(candidate, primary), ColourMetrics.delta_e(candidate, secondary))
		if distance > best:
			best = distance
			libero_base = candidate
	kits = {"home": home, "away": away, "libero": _kit(libero_base, primary, primary)}

static func _kit(base: Color, shoulders: Color, trim: Color) -> Dictionary:
	var number := shoulders if ColourMetrics.contrast(shoulders, base) >= 3.0 else ColourMetrics.best_contrast(base, [WHITE, BLACK])
	return {"base": base, "shoulders": shoulders, "trim": trim, "number": number}

## `base` with a little variation of hue, saturation and value, so clubs of one colour differ.
static func _varied(rng: RandomNumberGenerator, base: Color) -> Color:
	var h := fposmod(base.h + rng.randf_range(-0.02, 0.02), 1.0)
	var s := clampf(base.s * rng.randf_range(0.85, 1.08), 0.0, 1.0)
	var v := clampf(base.v * rng.randf_range(0.86, 1.06), 0.05, 1.0)
	return Color.from_hsv(h, s, v)

## A second colour at least MIN_PAIR_DISTANCE from `first`: often white, black or gold, or
## the nation's other colour, else another of the palette.
static func _secondary_for(rng: RandomNumberGenerator, first: Color, nation: Array) -> Color:
	var options: Array[Color] = []
	var roll := rng.randf()
	if not nation.is_empty() and roll < 0.5:
		options.append_array([nation[0], nation[1]])
	elif roll < 0.4:
		options.append(WHITE)
	elif roll < 0.55:
		options.append(BLACK)
	elif roll < 0.65:
		options.append(GOLD)
	for i in range(4):
		options.append(Color(CLUB_PALETTE[rng.randi_range(0, CLUB_PALETTE.size() - 1)]))
	options.append_array([WHITE, BLACK])
	for option in options:
		if ColourMetrics.delta_e(option, first) >= MIN_PAIR_DISTANCE:
			return option
	return WHITE

static func _too_close(identity: ClubIdentity, taken: Array) -> bool:
	for other in taken:
		if ColourMetrics.delta_e(identity.primary, other.primary) < MIN_CLUB_DISTANCE \
				and ColourMetrics.delta_e(identity.secondary, other.secondary) < MIN_CLUB_DISTANCE:
			return true
	return false

## For the world save: colours as "#rrggbb".
func to_dict() -> Dictionary:
	var kit_data := {}
	for key in kits:
		kit_data[key] = _hex_values(kits[key])
	return {"primary": primary.to_html(false), "secondary": secondary.to_html(false), "crest": _hex_values(crest),
		"kits": kit_data, "crest_swapped": crest_swapped}

static func from_dict(data: Dictionary) -> ClubIdentity:
	var identity := ClubIdentity.new()
	identity.primary = Color(str(data.get("primary", "808080")))
	identity.secondary = Color(str(data.get("secondary", "ffffff")))
	identity.crest_swapped = bool(data.get("crest_swapped", false))
	identity.crest = _colour_values(data.get("crest", {}), ["field", "band", "emblem_colour", "edge", "emblem_outline"])
	var kit_data: Dictionary = data.get("kits", {})
	for key in kit_data:
		identity.kits[key] = _colour_values(kit_data[key], ["base", "shoulders", "trim", "number"])
	return identity

static func _hex_values(values: Dictionary) -> Dictionary:
	var out := {}
	for key in values:
		out[key] = (values[key] as Color).to_html(false) if values[key] is Color else values[key]
	return out

static func _colour_values(values: Dictionary, colour_keys: Array) -> Dictionary:
	var out := values.duplicate()
	for key in colour_keys:
		if out.has(key):
			out[key] = Color(str(out[key]))
	return out
