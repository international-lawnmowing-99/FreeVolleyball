class_name ClubTokens
extends RefCounted

## The club tokens (U7, docs/ui-design.md §7.2): the colours a club lends the UI, set at
## runtime from its data (ClubIdentity), never from the theme. The one place that derives them:
##
## - `for_club(club)`, `for_nation(nation_id)`, `for_team(world, team)` and
##   `for_colours(primary, secondary)` each return a Dictionary with the keys
##   `primary`, `secondary` (Color, the club's own), `deep` (the primary at about 15 % HSL
##   lightness: the dark end of every club gradient) and `glow` (the primary lightened to at
##   least 3:1 against `surface.0`: rim light, glows, edges, the *You* tag). No club, or one
##   without an identity yet, gets `neutral()`: slate tokens, never blank.
## - `match_colours(home, away)` gives the two sides' colours on match day from two such
##   Dictionaries: each its primary, unless the two are too close (CIEDE2000 under 20, as
##   seen in the colour-vision mode in use), when the away side takes its secondary.
## - `vision_mode`: "" (typical), "protan", "deutan" or "tritan". The colour-vision setting
##   (U8) sets it; `match_colours` judges closeness as that eye sees it, so close colours swap.

## The guide's threshold for two teams' colours (§7.2).
const MIN_TEAM_DISTANCE := 20.0
## HSL lightness of `deep`.
const DEEP_LIGHTNESS := 0.15
## Contrast of `glow` against `surface.0`.
const GLOW_CONTRAST := 3.0
const NEUTRAL_PRIMARY := Color("#5A6B85")
const NEUTRAL_SECONDARY := Color("#A9B4C4")

## The colour-vision mode match colours are judged in (U8's setting sets it).
static var vision_mode := ""

static func for_club(club: ClubData) -> Dictionary:
	if club == null or club.identity == null:
		return neutral()
	return for_colours(club.identity.primary, club.identity.secondary)

## A national team's tokens, from its nation's colours (ClubIdentity.nation_colours).
static func for_nation(nation_id: String) -> Dictionary:
	if nation_id.is_empty():
		return neutral()
	var colours := ClubIdentity.nation_colours(nation_id)
	return for_colours(colours[0], colours[1])

## The tokens of whoever `team` plays for in `world`: its club, or its nation if it is a
## national team; neutral when neither is found (or `world` is null).
static func for_team(world: SimulationWorldState, team: TeamData) -> Dictionary:
	var club := club_of(world, team)
	if club != null:
		return for_club(club)
	if world != null and team != null:
		for nation_id in world.national_team_by_nation:
			if world.national_team_by_nation[nation_id] == team:
				return for_nation(str(nation_id))
	return neutral()

## The club whose team `team` is, or null. A match may play a copy of the club's team (an AI
## manager's system for this opponent, ManagerData.team_for_match), so a team that is no
## club's own is matched by its name.
static func club_of(world: SimulationWorldState, team: TeamData) -> ClubData:
	if world == null or team == null:
		return null
	for club in world.clubs:
		if club.team == team:
			return club
	for club in world.clubs:
		if club.name == team.team_name:
			return club
	return null

static func for_colours(primary: Color, secondary: Color) -> Dictionary:
	return {"primary": primary, "secondary": secondary, "deep": deep(primary), "glow": glow(primary)}

static func neutral() -> Dictionary:
	return for_colours(NEUTRAL_PRIMARY, NEUTRAL_SECONDARY)

static func deep(primary: Color) -> Color:
	return ColourMetrics.with_lightness(primary, DEEP_LIGHTNESS)

## `primary` lightened until it holds 3:1 on `surface.0`, and always a little lighter than the
## primary, so it reads as light.
static func glow(primary: Color) -> Color:
	var lifted := ColourMetrics.with_lightness(primary, minf(ColourMetrics.to_hsl(primary).z + 0.08, 0.9))
	return ColourMetrics.lightened_to_contrast(lifted, ThemeTokens.color(&"surface.0"), GLOW_CONTRAST)

## The two sides' colours on match day, [home, away], from their tokens.
static func match_colours(home: Dictionary, away: Dictionary, mode: String = vision_mode) -> Array[Color]:
	var a: Color = home.get("primary", NEUTRAL_PRIMARY)
	var b: Color = away.get("primary", NEUTRAL_SECONDARY)
	if distinguishable(a, b, mode):
		return [a, b]
	var second: Color = away.get("secondary", NEUTRAL_SECONDARY)
	if distinguishable(a, second, mode):
		return [a, second]
	# Both of the away side's colours are close to the home side's: the away side plays in
	# whichever of white and near-black stands further from it.
	var white_gap := ColourMetrics.delta_e_seen(a, ClubIdentity.WHITE, mode)
	var black_gap := ColourMetrics.delta_e_seen(a, ClubIdentity.BLACK, mode)
	return [a, ClubIdentity.WHITE if white_gap >= black_gap else ClubIdentity.BLACK]

## Whether `a` and `b` are far enough apart (CIEDE2000 at least 20) as seen in `mode`.
static func distinguishable(a: Color, b: Color, mode: String = vision_mode) -> bool:
	return ColourMetrics.delta_e_seen(a, b, mode) >= MIN_TEAM_DISTANCE
