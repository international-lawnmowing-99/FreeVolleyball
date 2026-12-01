class_name SimEnums
extends RefCounted

## Enums owned by the simulation (ROADMAP F5), so sim code no longer depends on the
## legacy `Enums` autoload in `res://Scripts/World/SimEnums.gd`.
##
## Keep the integer values identical to the legacy enums: `Role` values are read from and
## written to `AthleteStats.role`, which is still typed as the legacy `SimEnums.Role` until F4
## replaces `AthleteStats`. Only append new members; never reorder.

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

## Player archetype. Mirrors legacy `SimEnums.Role` value for value (UNDEFINED must stay 0).
enum Role {
	UNDEFINED,
	Setter,
	Outside,
	Opposite,
	Middle,
	Libero,
}
