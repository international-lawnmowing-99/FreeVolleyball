extends Resource
class_name RoleBehaviourPatch

## Changes to some of a role's behaviours. Used for a role's out-of-system behaviour and,
## through `PlayerRoleException`, for a system's rotation and phase exceptions. It
## patches only the fields it names; everything else comes from the layer below.

## Turns switching off: every positional behaviour the player has (attack and block
## lanes, defence, cover and free-ball slots) is played from the player's current court
## position instead of their specialised spot. Behaviours that are off stay off.
@export var hold_position: bool = false
## Behaviour field (see `PlayerRoleDefinition.BEHAVIOUR_FIELDS`) to new value.
@export var changes: Dictionary = {}

func is_empty() -> bool:
	return not hold_position and changes.is_empty()

## `instructions` with this patch applied. Unknown keys are ignored here and reported
## by `unknown_fields()`, so a misspelt key can't silently add a behaviour.
func apply_to(instructions: Dictionary) -> Dictionary:
	var result := instructions.duplicate(true)
	for field in changes:
		if PlayerRoleDefinition.BEHAVIOUR_FIELDS.has(field):
			var value: Variant = changes[field]
			result[field] = value.duplicate() if value is Array else value
	if hold_position:
		for field in PlayerRoleDefinition.POSITIONAL_FIELDS:
			if int(result.get(field, PlayerRoleDefinition.Lane.NONE)) != PlayerRoleDefinition.Lane.NONE:
				result[field] = PlayerRoleDefinition.Lane.CURRENT
	return result

func unknown_fields() -> Array[String]:
	var unknown: Array[String] = []
	for field in changes:
		if not PlayerRoleDefinition.BEHAVIOUR_FIELDS.has(str(field)):
			unknown.append(str(field))
	return unknown
