class_name SimEnums
extends RefCounted

## Enums owned by the simulation (ROADMAP F5), so sim code no longer depends on the
## legacy `Enums` autoload in `res://Scripts/World/SimEnums.gd`.
##
## Keep the integer values identical to the legacy enums where they mirror one. Only
## append new members; never reorder. (There is no position enum: roles are the team's
## own, M5h. The legacy `AthleteStats.role` field is no longer read or written by the sim.)

## Rally phase the engine resolves next. Mirrors legacy `SimEnums.Phase`.
enum Phase {
	PreMatch,
	PreSet,
	PreServe,
	Serve,
	Receive,
	Set,
	Attack,
	Block,
	CelebrateOrCommiserate,
	## First contact off an attack or a block (M2). Sim-only: appended after the legacy values.
	Dig,
}
