class_name WorldGenerationSettings
extends RefCounted

## What a new world generates (W2–W5). `scale` and `nation_ids` make smaller worlds for
## tests and quick games.

## The default scale: a tenth of the full talent pools, about 8,600 athletes and 560
## clubs (162 nations sit at the floor of a two-club league), to keep development and
## testing quick. 1.0 is the full world, about 67,000 athletes and 4,400 clubs.
const DEFAULT_SCALE := 0.1

## Multiplies every nation's talent pool size (never below a two-club league).
var scale: float = DEFAULT_SCALE
## Only these nations (ids); empty for all.
var nation_ids: Array[String] = []
var squad_size: int = 14
var max_teams_per_tier: int = 12
var min_teams_per_tier: int = 2
var max_tiers: int = 4
var foreign_player_cap: int = 3
## Share of each nation's best athletes who start abroad (W4).
var abroad_share: float = 0.1
var gender: RulesProfile.Gender = RulesProfile.Gender.MEN
var national_squad_size: int = 14
## The hand-authored athletes, clubs and sponsors placed into the world (W4b); "" for none.
var injections_path: String = WorldInjections.DEFAULT_PATH
