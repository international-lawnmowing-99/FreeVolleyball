class_name LiberoPlan
extends Resource

## How a team uses its liberos (M6, rules 19.2–19.3): for the rallies it receives and for
## the rallies it serves, which libero plays and whom they replace. Any back-row player may
## be replaced; with two liberos the team can, for example, use a reception specialist when
## receiving and a defensive one when serving (they swap by a libero exchange).
##
## `*_libero` is an index into the designated liberos (TeamMatchData.liberos), or -1 to
## play without a libero in that situation. `*_replaces` lists, in priority order, who the
## libero goes in for; the first entry that matches a back-row player who may be replaced
## is used:
##   a role id (e.g. RoleTemplates.MIDDLE_ID): a player whose role it is;
##   WEAKEST_PASSER: the back-row player with the lowest reception, setters excepted;
##   ANY: any back-row player (the first in rotation order), setters excepted;
##   "slot:N": whoever plays system slot N.

const WEAKEST_PASSER := "weakest_passer"
const ANY := "any"
const RECEIVING := "receiving"
const SERVING := "serving"

@export var receiving_libero: int = 0
@export var serving_libero: int = 0
@export var receiving_replaces: Array[String] = [RoleTemplates.MIDDLE_ID]
@export var serving_replaces: Array[String] = [RoleTemplates.MIDDLE_ID]

## The common pattern: one libero for the back-row middle all the time.
static func standard(role_id: String = RoleTemplates.MIDDLE_ID) -> LiberoPlan:
	var plan := LiberoPlan.new()
	plan.receiving_replaces = [role_id]
	plan.serving_replaces = [role_id]
	return plan

## Two liberos: the first (the better passer) when receiving, the second (the defender)
## when serving, both in for the back-row middle.
static func dual(role_id: String = RoleTemplates.MIDDLE_ID) -> LiberoPlan:
	var plan := standard(role_id)
	plan.serving_libero = 1
	return plan

## One libero for the weakest passer when receiving and the middle when serving.
static func for_weakest_passer() -> LiberoPlan:
	var plan := standard()
	plan.receiving_replaces = [WEAKEST_PASSER]
	return plan

## Libero styles a manager can prefer (E4 will store them on the manager).
const STYLE_AUTO := "auto"
const STYLE_MIDDLE := "middle"
const STYLE_WEAKEST_PASSER := "weakest_passer"
const STYLE_DUAL := "dual"
const STYLE_SINGLE := "single"
const STYLES: Array[String] = [STYLE_AUTO, STYLE_MIDDLE, STYLE_WEAKEST_PASSER, STYLE_DUAL, STYLE_SINGLE]

## The plan for a preferred style and the number of liberos named:
## auto (two liberos split reception and defence, else one for the middle), middle (one
## libero for the back-row middle), weakest_passer (in for the weakest passer when
## receiving, the middle when serving), dual (split, when there are two) and single (the
## first libero only, even with two named).
static func for_style(style: String, libero_count: int) -> LiberoPlan:
	match style:
		STYLE_MIDDLE, STYLE_SINGLE:
			return standard()
		STYLE_WEAKEST_PASSER:
			var plan := for_weakest_passer()
			if libero_count >= 2:
				plan.serving_libero = 1
			return plan
		_:
			return dual() if libero_count >= 2 else standard()

func libero_index(situation: String) -> int:
	return serving_libero if situation == SERVING else receiving_libero

func replaces(situation: String) -> Array[String]:
	return serving_replaces if situation == SERVING else receiving_replaces

func to_dict() -> Dictionary:
	return {"receiving_libero": receiving_libero, "serving_libero": serving_libero,
		"receiving_replaces": receiving_replaces.duplicate(), "serving_replaces": serving_replaces.duplicate()}
