class_name WorldSaveData
extends Resource

## What a save keeps about the world as a whole, beyond clubs and players.
## For now only the hidden per-save values drawn at new game (M7c); the full
## world save arrives with the world chunks.

## The hidden timeout effect (TimeoutEffectModel). Drawn once at new game and
## reused for every match of this save. Save as binary (.res): text .tres rounds
## floats slightly, and a resumed game should replay exactly.
@export var timeout_effect: TimeoutEffectModel

## Men's or women's volleyball for the whole world (F8), chosen at new game.
@export var gender: RulesProfile.Gender = RulesProfile.Gender.MEN
