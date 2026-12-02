class_name MatchSaveData
extends Resource

@export var team_a: TeamData
@export var team_b: TeamData
@export var score_data: Dictionary
@export var rally_number: int
@export var serving_team_name: String
@export var team_a_rotation_index: int
@export var team_b_rotation_index: int
@export var rally_replays: Array[Dictionary] = []
## Between-rally commands applied or rejected so far (M7, MatchCommandQueue.events).
@export var match_events: Array[Dictionary] = []
## The save's hidden timeout effect the match is using (M7c), so a resumed
## match keeps it.
@export var timeout_effect: TimeoutEffectModel
## Commands submitted so far with their logical positions (N0): seed + journal rebuild
## the match.
@export var command_journal: Array[Dictionary] = []
## The rules the match is played under (F8).
@export var rules: RulesProfile
