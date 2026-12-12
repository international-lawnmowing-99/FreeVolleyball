extends Resource
class_name AthleteData

## An athlete as the world knows them (F4): identity, physicals, skills, development and
## hidden traits. Everything exported here is what a save keeps.
##
## The legacy athlete class (`Scripts/World/`) extends this one, so the legacy match
## scene reads these same fields. Every field is snake_case, including those first copied
## from the legacy class as camelCase (renamed 2026-12-03, legacy callers with them).
##
## A match never writes to the world's athlete: `TeamMatchData` plays with its own copies,
## and the per-match runtime state (rotation spot, fatigue, statistics) lives on those
## copies, in `MatchConditionTracker` and in `MatchStatsRecorder` (AGENTS.md sim rule 6).

# --- Identity ---------------------------------------------------------------

## Stable ID that stats, commands and saves use. Generated from the world's RNG.
@export var athlete_id: String = ""
@export var first_name: String
@export var last_name: String
## Nation id (NationData.id) the athlete plays for (W2). Empty for athletes made outside a world.
@export var nationality_id: String = ""
## Date of birth as a `GameDate` day number (days since 1 January 2000; negative before).
@export var birth_date: int = 0

# --- Physicals (metres, metres per second) ----------------------------------

@export var height: float
@export var vertical_jump: float
## Top running speed.
@export var speed: float
## 0–1: how slowly jump capacity drains during a match (JumpDecayModel).
@export var stamina: float
## Reach heights, derived from height, arm length and jump at generation.
@export var spike_height: float
@export var block_height: float
@export var dig_height: float
@export var standing_set_height: float
@export var jump_set_height: float

# --- Skills (roughly 0–100) -------------------------------------------------

@export var serve: float
@export var reception: float
@warning_ignore("shadowed_variable_base_class")
@export var set: float
@export var dump: float
@export var spike: float
@export var block: float
## How well the athlete reads play, 0–1 (perception, composure). Grows with training
## age and never declines (AgeingModel); 1 is a perfect reader nobody reaches.
@export var game_read: float

# --- Development (A1) -------------------------------------------------------

## The `overall()` rating this athlete could reach at their best; AgeingModel's growth
## closes the gap until 27 and never passes it.
@export var potential: float = 0.0
## The height (metres) this athlete reaches when fully grown, fixed at birth (A1.1).
## Teenagers grow towards it year by year (AgeingModel); from about 19 `height` equals it.
## 0 means unknown, as in saves from before A1.1: the athlete is then taken as already
## grown, so his current height becomes his adult height at his next year end.
@export var adult_height: float = 0.0
## Training age: whole years of serious training and play so far, as distinct from the
## athlete's chronological age. Game read grows with it (AgeingModel).
@export var training_age: int = 0
## G3: the athlete's ratings at each year end, oldest first, for the profile's history:
## {"year", "age", "overall", and HISTORY_FIELDS}.
@export var history: Array[Dictionary] = []
## E1: the athlete's contract with their club: a yearly wage (US dollars) and the last
## season it covers (the season starting in that year); 0 for none (a free agent).
@export var wage: float = 0.0
@export var contract_until: int = 0

## The ratings a year end records (G3).
const HISTORY_FIELDS: Array[String] = ["serve", "reception", "set", "spike", "block", "game_read", "vertical_jump", "speed"]

## Records this year end's ratings (`age` is the age just reached) for the history.
func record_year(year: int, age: int) -> void:
	var entry := {"year": year, "age": age, "overall": snappedf(overall(), 0.1)}
	for field in HISTORY_FIELDS:
		entry[field] = snappedf(float(get(field)), 0.01)
	history.append(entry)

# --- Hidden traits ----------------------------------------------------------

## 0–1, 0.5 average. How hot-headed the athlete is: drives misconduct and sanctions (P6).
## Never shown to managers directly (G3 fog of war).
@export var temperament: float = 0.5

## A3 (decisions 72, 74; docs/injuries.md): how injury-prone the athlete is, 0–100, 50
## average, the injury chance proportional to it. Visible to managers. -1 means not drawn
## yet (a save from before A3): InjuryModel.ensure draws it from the athlete's id.
@export var brittleness: float = -1.0
## How fast brittleness rises with age: the athlete's own, log-normal around 1, fixed for
## life. Hidden: no view shows it, only what it did to brittleness.
@export var brittleness_ageing_rate: float = 1.0
## This year's permanent brittleness changes, [{"reason", "amount"}], for the year-end
## summary; cleared once it has been given.
@export var brittleness_changes: Array[Dictionary] = []
## The injury the athlete has now: out from `injured_on` (a GameDate day) and back on
## `injured_until` (0: fit). `injury` names it ("sprained ankle"); `injury_damage` is the
## lasting loss a major one does, applied on return ({"vertical_jump": share, …}).
@export var injured_on: int = 0
@export var injured_until: int = 0
@export var injury: String = ""
@export var injury_damage: Dictionary = {}
## A3.1 (decision 81): a niggle he plays on with, from `niggle_on` until the start of
## `niggle_until` (0: none), named `niggle`. In matches he jumps and moves less and is likelier
## to be hurt (InjuryModel's NIGGLE_ constants); his stored ratings are never changed by it.
@export var niggle_on: int = 0
@export var niggle_until: int = 0
@export var niggle: String = ""
## Recent load (InjuryModel): a match adds the share of its points played, a session 0.2,
## fading by e^(−days/7) from `load_day`. `usual_match_share`: the share of his club's
## matches he usually plays (-1: none yet).
@export var recent_load: float = 0.0
@export var load_day: int = 0
@export var usual_match_share: float = -1.0

## A2 (decision 84; TrainingModel): the age (years, about 24) until which athletic training
## still raises his physical attributes, his own noise around AgeingModel's 24. 0 means not
## drawn yet (a save from before A2): TrainingModel.ensure draws it from the athlete's id.
@export var physical_peak_age: float = 0.0
## What training grows each attribute towards (field -> level), set from `potential` when he
## first trains, and "potential": the potential they were set at (a late bloomer's rise is
## shared out when it moves). Empty: not set yet.
@export var growth_ceilings: Dictionary = {}
## Training area -> the GameDate day its neglect began (absent: trained), and area -> the
## share of the area's attributes atrophy has taken (0 to TrainingModel.ATROPHY_MAX_LOSS).
@export var neglected_since: Dictionary = {}
@export var atrophy: Dictionary = {}
## Matches he has played since the last training week (game time counts as training).
@export var games_this_week: int = 0

## Hand-authored flourishes for the presentation (W4b), such as "block_crucifix". Empty
## for generated athletes; the sim never reads them.
@export var presentation_tags: Array[String] = []

# --- Per-match runtime (not saved) ------------------------------------------

## Position 1–6 in the rotation (1 is the server). Set on the starting six by
## `TeamData.select_starting_lineup()`, and in a match on `TeamMatchData`'s copies only.
var rotation_position: int

## One number for how good an athlete is now: the mean of the five skills, a little more
## for reach. Ranks players for rosters and measures potential; not a sim rating.
func overall() -> float:
	return (serve + reception + set + spike + block) / 5.0 + 10.0 * (spike_height - 3.0)

## Whole years old on the given `GameDate` day.
func age_on(day_number: int) -> int:
	var born := GameDate.to_ymd(birth_date)
	var today := GameDate.to_ymd(day_number)
	var age: int = int(today["year"]) - int(born["year"])
	if int(today["month"]) < int(born["month"]) \
			or (int(today["month"]) == int(born["month"]) and int(today["day"]) < int(born["day"])):
		age -= 1
	return age
