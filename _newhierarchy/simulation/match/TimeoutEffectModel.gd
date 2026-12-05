class_name TimeoutEffectModel
extends Resource

## The hidden, per-save effect of a timeout (M7c, docs/timeouts.md and decision 15).
##
## Research finds that at elite level a timeout does next to nothing for the
## next rally; it only *looks* effective because coaches call it after an
## unusual run, and play regresses to the mean anyway. The match reproduces that
## illusion with no help. On top, each new game draws a small true effect, kept
## hidden from the player: usually negligible, sometimes slightly negative.
##
## The draw is stored in the save (WorldSaveData) and reused for every match;
## nothing redraws it. A model built with new() has no effect at all, which is
## what tools and tests get unless they pass one in.

## Drawn effect, in percentage points of the calling team's chance to win the
## next rally (its side-out, as it's nearly always receiving).
const DRAW_MEAN_PP := 0.5
const DRAW_SD_PP := 1.5
const DRAW_MIN_PP := -3.0
const DRAW_MAX_PP := 5.0

## Full strength while the run being stopped is this short and the score this
## close; fading linearly to zero by the fade limits.
const FULL_RUN := 3
const FADE_RUN := 7
const FULL_MARGIN := 3
const FADE_MARGIN := 8

@export var effect_pp: float = 0.0
## About 1 at elite level, rising to 2–3 in amateur or youth competitions.
## Set per competition once competitions carry a level (F8 / W-chunks).
@export var level_factor: float = 1.0

## A new game's hidden draw. The only randomness is the injected RNG.
static func draw(rng: RandomNumberGenerator) -> TimeoutEffectModel:
	var model := TimeoutEffectModel.new()
	model.effect_pp = clampf(rng.randfn(DRAW_MEAN_PP, DRAW_SD_PP), DRAW_MIN_PP, DRAW_MAX_PP)
	return model

static func with_effect(pp: float, level: float = 1.0) -> TimeoutEffectModel:
	var model := TimeoutEffectModel.new()
	model.effect_pp = pp
	model.level_factor = level
	return model

## The change in the calling team's chance to win the next rally, as a
## probability (0.01 = 1 pp). `run` is the opponent run the timeout stopped and
## `margin` the score difference, either way.
func rally_effect(run: int, margin: int) -> float:
	return effect_pp / 100.0 * level_factor * _fade(run, FULL_RUN, FADE_RUN) * _fade(absi(margin), FULL_MARGIN, FADE_MARGIN)

static func _fade(value: int, full: int, zero: int) -> float:
	if value <= full:
		return 1.0
	if value >= zero:
		return 0.0
	return 1.0 - float(value - full) / float(zero - full)
