class_name WorldGenerationSettings
extends RefCounted

## What a new world generates (W2–W5). The full world is about 66,000 athletes and 4,700
## clubs; `scale` and `nation_ids` make smaller worlds for tests and quick games.

## Multiplies every nation's talent pool size (never below one small league).
var scale: float = 1.0
## Only these nations (ids); empty for all.
var nation_ids: Array[String] = []
var squad_size: int = 14
var max_teams_per_tier: int = 12
var min_teams_per_tier: int = 6
var max_tiers: int = 4
var foreign_player_cap: int = 3
## Share of each nation's best athletes who start abroad (W4).
var abroad_share: float = 0.1
var gender: RulesProfile.Gender = RulesProfile.Gender.MEN
var national_squad_size: int = 14
