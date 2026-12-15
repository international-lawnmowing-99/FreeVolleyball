class_name Icons
extends RefCounted

## The game's icons (U1, docs/ui-design.md §7.5, §7.7): Lucide outline SVGs (ISC licence,
## `res://ui/icons/LICENSE-lucide.txt`), white so a control's colour or `modulate` tints
## them. `Icons.icon("injured")` gives the texture (§11.2 names it `Icons.get`, which GDScript
## does not allow beside Object.get). Kept small: add an icon here when a screen uses it.

const DIR := "res://ui/icons/"

## Icon name -> SVG file name (without .svg).
const FILES := {
	# Navigation destinations (§5.1).
	&"home": "house", &"inbox": "inbox", &"squad": "users", &"tactics": "clipboard-list",
	&"training": "dumbbell", &"transfers": "arrow-left-right", &"competitions": "trophy",
	&"club": "shield", &"match": "volleyball", &"settings": "settings", &"save": "save", &"menu": "log-out",
	# Status badges (§7.7).
	&"injured": "cross", &"niggle": "contrast", &"suspended": "ban", &"national_duty": "plane",
	&"on_loan": "arrow-left-right", &"transfer_listed": "dollar-sign", &"new_signing": "star",
	# Match actions (§6.11).
	&"timeout": "timer", &"substitution": "repeat", &"match_tactics": "sliders-horizontal",
	&"play": "play", &"pause": "pause", &"fast_forward": "fast-forward",
	# Legality on player cards (§8.11).
	&"can": "check", &"cannot": "x",
}

## Each status badge's colour token (§7.7).
const STATUS_TONES := {
	&"injured": &"negative", &"niggle": &"caution", &"suspended": &"negative",
	&"national_duty": &"info", &"on_loan": &"info", &"transfer_listed": &"text.secondary",
	&"new_signing": &"accent",
}

## The icon called `name`, or null (with an error) for one not in FILES.
static func icon(name: StringName) -> Texture2D:
	if not FILES.has(name):
		push_error("no icon called %s" % name)
		return null
	return load(path(name)) as Texture2D

static func path(name: StringName) -> String:
	return "%s%s.svg" % [DIR, FILES.get(name, "")]
