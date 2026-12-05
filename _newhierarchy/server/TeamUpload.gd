class_name TeamUpload
extends RefCounted

## A points-budget squad uploaded to the server (N7), for example from a local save. The
## upload is untrusted: each athlete arrives as plain data (AthleteData's saved fields),
## is rebuilt on the server, range-checked and re-priced with AthletePricing's public
## function, whatever price the client claimed. A squad that fails a check or costs more
## than the budget is refused.
##
## Options from the room: `clear_injuries` and `clear_form` are separate toggles (docs/multiplayer.md §4).
## Injuries and form arrive with A3, so for now they only travel with the squad; fatigue
## always starts fresh because match condition is never part of an athlete's saved data.

const FIELDS: Array[StringName] = [&"athlete_id", &"first_name", &"last_name", &"nationality_id", &"birth_date",
	&"height", &"vertical_jump", &"speed", &"stamina", &"spike_height", &"block_height", &"dig_height",
	&"standing_set_height", &"jump_set_height", &"serve", &"reception", &"set", &"dump", &"spike", &"block",
	&"game_read", &"potential", &"training_age", &"temperament"]

## Plain data for one athlete, as a client would send it.
static func athlete_to_dict(athlete: AthleteData) -> Dictionary:
	var data := {}
	for field in FIELDS:
		data[field] = athlete.get(field)
	return data

## {"team": TeamData, "price": float} when accepted, else {"error": reason}.
static func accept(squad: Array, budget: float, min_size: int = 6, max_size: int = 14,
		options: Dictionary = {}) -> Dictionary:
	if squad.size() < min_size or squad.size() > max_size:
		return {"error": "a squad has %d to %d players" % [min_size, max_size]}
	var athletes: Array[AthleteData] = []
	var ids := {}
	for data in squad:
		if not data is Dictionary:
			return {"error": "not an athlete"}
		var athlete := AthleteData.new()
		for field in FIELDS:
			if not (data as Dictionary).has(field):
				return {"error": "an athlete is missing %s" % field}
			var value: Variant = data[field]
			if field in [&"athlete_id", &"first_name", &"last_name", &"nationality_id"]:
				if not value is String:
					return {"error": "%s must be text" % field}
			elif not (value is float or value is int):
				return {"error": "%s must be a number" % field}
			athlete.set_indexed(NodePath(field), value)
		if ids.has(athlete.athlete_id):
			return {"error": "%s is in the squad twice" % athlete.athlete_id}
		ids[athlete.athlete_id] = true
		var problem := AthletePricing.range_problem(athlete)
		if problem != "":
			return {"error": problem}
		athletes.append(athlete)
	var total := AthletePricing.squad_price(athletes)
	if total > budget:
		return {"error": "the squad costs %.0f, over the budget of %.0f" % [total, budget], "price": total}
	var team := TeamData.new()
	team.team_name = str(options.get("name", "Uploaded"))
	team.match_players.assign(athletes)
	team.select_starting_lineup()
	return {"team": team, "price": total, "clear_injuries": bool(options.get("clear_injuries", true)),
		"clear_form": bool(options.get("clear_form", true))}
