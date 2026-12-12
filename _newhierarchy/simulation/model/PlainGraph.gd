class_name PlainGraph
extends RefCounted

## Objects as plain data and back: a graph of Resources (or other non-Node objects) written
## as dictionaries, arrays and plain values that a save can hold, with no object references
## (multiplayer seam 8 in ROADMAP.md). An object reached twice is written once and comes back
## as one object, so a squad's players are the same players on court and on the bench.
##
## It copies every script variable and stored property, exported or not, so it needs no list
## kept in step with the classes. Values it can't write (Nodes, Callables, Signals) are left
## out, and the object keeps its default for them when read back.
##
## encode([a, b]) -> {"roots": [...], "objects": [{"script" or "class", "values": {...}}]}
## decode(data) -> [a', b'], or [] if an object's class can't be made.

const _SKIP_USAGE := PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP
const _SKIPPED_NAMES := ["script", "resource_path", "resource_local_to_scene", "resource_scene_unique_id"]

var _ids: Dictionary = {}
var _objects: Array = []

static func encode(roots: Array) -> Dictionary:
	var graph := PlainGraph.new()
	var encoded: Array = []
	for root in roots:
		encoded.append(graph._value(root))
	return {"roots": encoded, "objects": graph._objects}

static func decode(data: Dictionary) -> Array:
	var made: Array = []
	for entry in data.get("objects", []):
		var object: Object = _make(entry)
		if object == null:
			return []
		made.append(object)
	var stored: Array = data.get("objects", [])
	for i in range(made.size()):
		var values: Dictionary = stored[i]["values"]
		for property in values:
			_assign(made[i], str(property), _read(values[property], made))
	var roots: Array = []
	for root in data.get("roots", []):
		roots.append(_read(root, made))
	return roots

## The id of `object`, writing it the first time it is met.
func _id(object: Object) -> int:
	var key := object.get_instance_id()
	if _ids.has(key):
		return int(_ids[key])
	var id := _objects.size()
	_ids[key] = id
	var script: Script = object.get_script()
	var entry := {"values": {}}
	if script != null and script.resource_path != "":
		entry["script"] = script.resource_path
	else:
		entry["class"] = object.get_class()
	_objects.append(entry)
	var values := {}
	for property in object.get_property_list():
		var usage := int(property["usage"])
		var name := str(property["name"])
		if usage & _SKIP_USAGE or name in _SKIPPED_NAMES or name.begins_with("metadata/"):
			continue
		if not (usage & PROPERTY_USAGE_STORAGE or usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var value: Variant = _value(object.get(name))
		if not (value is Dictionary and value.has("$skip")):
			values[name] = value
	entry["values"] = values
	return id

func _value(value: Variant) -> Variant:
	match typeof(value):
		TYPE_OBJECT:
			if value == null:
				return null
			if not is_instance_valid(value) or value is Node or value is Script:
				return {"$skip": true}
			return {"$ref": _id(value)}
		TYPE_ARRAY:
			var items: Array = []
			for item in value:
				items.append(_value(item))
			return items
		TYPE_DICTIONARY:
			var pairs: Array = []
			for key in value:
				pairs.append([_value(key), _value(value[key])])
			return {"$dict": pairs}
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return {"$skip": true}
	return value

static func _make(entry: Dictionary) -> Object:
	if entry.has("script"):
		var script: Script = load(str(entry["script"]))
		return script.new() if script != null and script.can_instantiate() else null
	var type := str(entry.get("class", ""))
	return ClassDB.instantiate(type) if ClassDB.can_instantiate(type) else null

static func _read(value: Variant, made: Array) -> Variant:
	if value is Array:
		return value.map(func(item: Variant) -> Variant: return _read(item, made))
	if value is Dictionary:
		if value.has("$ref"):
			return made[int(value["$ref"])]
		var result := {}
		for pair in value.get("$dict", []):
			result[_read(pair[0], made)] = _read(pair[1], made)
		return result
	return value

## Sets a property, keeping the type of a typed array or dictionary it replaces.
static func _assign(object: Object, property: String, value: Variant) -> void:
	var current: Variant = object.get(property)
	if current is Array and value is Array and current.is_typed():
		value = Array(value, current.get_typed_builtin(), current.get_typed_class_name(), current.get_typed_script())
	elif current is Dictionary and value is Dictionary and current.is_typed():
		value = Dictionary(value, current.get_typed_key_builtin(), current.get_typed_key_class_name(), current.get_typed_key_script(),
			current.get_typed_value_builtin(), current.get_typed_value_class_name(), current.get_typed_value_script())
	object.set(property, value)
