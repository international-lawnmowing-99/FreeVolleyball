class_name WorldSaveData
extends Resource

## A whole world, saved (P1). Athletes and teams are Resources, saved once each and shared
## wherever they are used (a club squad, a national team, the free agents); everything
## else is plain data that names them by id (athletes) or index (teams), so the save holds
## no other object references and loads headless with no UI state (multiplayer seam 8 in ROADMAP.md).
## Save as binary (.res): text .tres rounds floats slightly, and a loaded game must play
## on exactly as one that never saved. `WorldSave` builds and applies it.

## Bumped whenever the layout changes; `WorldSave.migrate()` brings older saves up to date.
const VERSION := 1

@export var version: int = VERSION

## The hidden timeout effect (TimeoutEffectModel). Drawn once at new game and
## reused for every match of this save.
@export var timeout_effect: TimeoutEffectModel

## Men's or women's volleyball for the whole world (F8), chosen at new game.
@export var gender: RulesProfile.Gender = RulesProfile.Gender.MEN

## Every athlete in the world (active, free agents, retired and anyone in a squad).
@export var athletes: Array[AthleteData] = []
## Every team: clubs' teams first, then national teams.
@export var teams: Array[TeamData] = []
## The rest, as plain data (see WorldSave.create).
@export var world: Dictionary = {}
