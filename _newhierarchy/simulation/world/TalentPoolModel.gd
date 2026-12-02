class_name TalentPoolModel
extends RefCounted

## How many athletes a nation has at a playing level the world tracks, and how good they
## are (W2), from the nation's inputs behind one interface: population and volleyball
## culture now, long-term societal factors later (A5) by overriding pool_for().
##
## Size grows with the square root of the population (a big country doesn't field
## proportionally more top players) and with culture; every nation gets at least enough
## for one small league. Strength grows with the log of the population and with culture.
## First guesses for P3's balance passes.

## Enough for one league of six fourteen-player squads, with a few to spare.
const MIN_SIZE := 90
const MAX_SIZE := 1400
const SIZE_PER_ROOT_POPULATION := 0.06
## Base skill on AthleteGenerator's scale (its own draw averages 25).
const BASE_SKILL := 14.0
const SKILL_PER_DECADE := 3.2
const SKILL_SPREAD := 6.0

## {"size": athletes to generate, "mean_skill", "skill_spread"} for a nation, at a world
## scale (1 = the full world; smaller for tests and quick worlds).
func pool_for(nation: NationData, scale: float = 1.0) -> Dictionary:
	var culture := nation.volleyball_culture
	var raw := MIN_SIZE + SIZE_PER_ROOT_POPULATION * sqrt(float(nation.population)) * (0.5 + culture)
	# Every nation keeps at least one small league, whatever the scale.
	var size := clampi(roundi(raw * scale), MIN_SIZE, MAX_SIZE)
	var decades := log(maxf(float(nation.population), 1000.0) / 1000.0) / log(10.0)
	var mean := BASE_SKILL + SKILL_PER_DECADE * decades * (0.5 + culture)
	return {"size": size, "mean_skill": mean, "skill_spread": SKILL_SPREAD}
