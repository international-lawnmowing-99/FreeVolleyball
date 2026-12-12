class_name Difficulty
extends RefCounted

## G1 (e): a career's difficulty, chosen when it starts. It changes only career-level numbers
## for the human manager: the human club's starting money and how low the board lets its
## confidence fall before sacking them (E6's patience). It never touches a match: no rating,
## roll or seed reads it. Normal is the game as it was before difficulty existed. Every
## number is a first guess (decision 64).

enum Level { EASY, NORMAL, HARD }

const NAMES := {Level.EASY: "Easy", Level.NORMAL: "Normal", Level.HARD: "Hard"}
## The human club's starting balance, as a multiple of what Economy gives every club.
const START_MONEY := {Level.EASY: 2.0, Level.NORMAL: 1.0, Level.HARD: 0.5}
## The board sacks the human manager when its confidence ends a season below this
## (Normal is Board.SACK_BELOW, as for every AI manager).
const SACK_BELOW := {Level.EASY: 0.15, Level.NORMAL: Board.SACK_BELOW, Level.HARD: 0.4}

static func name_of(level: int) -> String:
	return str(NAMES.get(level, NAMES[Level.NORMAL]))

static func start_money(level: int) -> float:
	return float(START_MONEY.get(level, 1.0))

static func sack_below(level: int) -> float:
	return float(SACK_BELOW.get(level, Board.SACK_BELOW))

## A level from a save or a command (anything unknown is Normal).
static func from_value(value: Variant) -> int:
	var level := int(value)
	return level if NAMES.has(level) else Level.NORMAL
