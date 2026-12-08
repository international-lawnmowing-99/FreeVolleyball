class_name VectorData
extends RefCounted

## Vector3 as plain {"x", "y", "z"} data and back, for records that must stay serialisable
## (touch metadata, snapshots, replays).

static func to_dict(value: Vector3) -> Dictionary:
	return {"x": value.x, "y": value.y, "z": value.z}

## The vector in a record's dictionary; `fallback` if it isn't one, or for a missing axis.
static func from_dict(value: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(value) != TYPE_DICTIONARY:
		return fallback
	return Vector3(
		float(value.get("x", fallback.x)),
		float(value.get("y", fallback.y)),
		float(value.get("z", fallback.z))
	)

## As from_dict, for values that may still be a Vector3.
static func from_variant(value: Variant) -> Vector3:
	return value if value is Vector3 else from_dict(value)
