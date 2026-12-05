class_name ServerMessages
extends RefCounted

## The message layer between clients and the server (N1; N2 adds the real transport).
## A message is a plain Dictionary {"v": PROTOCOL_VERSION, "type": …, …} encoded with
## var_to_bytes and decoded with bytes_to_var, never with objects allowed (docs/multiplayer.md §2),
## so Vector3s and floats cross exactly and nothing executable can. Messages over
## MAX_BYTES are refused.
##
## Every message type, its fields and replies are in docs/protocol.md (N2.1): sessions,
## accounts, the lobby's invites, rooms, commands and decisions, chat and moderation.

const PROTOCOL_VERSION := 1
const MAX_BYTES := 256 * 1024

static func make(type: String, fields: Dictionary = {}) -> Dictionary:
	var message := fields.duplicate(true)
	message["v"] = PROTOCOL_VERSION
	message["type"] = type
	return message

static func encode(message: Dictionary) -> PackedByteArray:
	return var_to_bytes(message)

## The message in `bytes`, or {} (with "error" set) when it is too big, not a message or
## from another protocol version.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_BYTES:
		return {"error": "message too large"}
	# Smaller than any encoded Dictionary: refuse it before the decoder complains.
	if bytes.size() < 8:
		return {"error": "not a message"}
	var value: Variant = bytes_to_var(bytes)
	if not value is Dictionary or not (value as Dictionary).has("type"):
		return {"error": "not a message"}
	if int(value.get("v", -1)) != PROTOCOL_VERSION:
		return {"error": "protocol version %s, expected %d" % [str(value.get("v")), PROTOCOL_VERSION]}
	return value
