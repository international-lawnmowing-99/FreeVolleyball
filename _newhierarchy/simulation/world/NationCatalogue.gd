class_name NationCatalogue
extends RefCounted

## The world's nations from res://Data/nations.json (W1). Loaded once per world; the world
## keeps the catalogue so nothing re-reads the file.

const PATH := "res://Data/nations.json"
const CONFEDERATIONS: Array[String] = ["CAVB", "AVC", "CEV", "NORCECA", "CSV"]
## W1.3 (decision 68): Great Britain plays the Olympics only, for England, Scotland, Wales and
## Northern Ireland, who play everything else as themselves. It stays in the catalogue (its
## name, flag and data) but a new world gives it no athletes, clubs, league or national team
## of its own, and it has no ranking; its Olympic squad is picked from the home nations'
## players (InternationalCircuit.great_britain_team).
const GREAT_BRITAIN := "GBR"
const HOME_NATIONS: Array[String] = ["ENG", "SCO", "WAL", "NIR"]

## Whether `nation_id` is a team that only plays the Olympics (Great Britain), not a nation
## with its own players.
static func is_olympics_only(nation_id: String) -> bool:
	return nation_id == GREAT_BRITAIN

var nations: Array[NationData] = []
var _by_id: Dictionary = {}

static func load_default() -> NationCatalogue:
	return load_from(PATH)

static func load_from(path: String) -> NationCatalogue:
	var catalogue := NationCatalogue.new()
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("NationCatalogue: can't read %s" % path)
		return catalogue
	for entry in parsed.get("nations", []):
		catalogue.add(NationData.from_dict(entry))
	return catalogue

func add(nation: NationData) -> void:
	nations.append(nation)
	_by_id[nation.id] = nation

func get_nation(nation_id: String) -> NationData:
	return _by_id.get(nation_id)

func in_confederation(confederation: String) -> Array[NationData]:
	var found: Array[NationData] = []
	for nation in nations:
		if nation.confederation == confederation:
			found.append(nation)
	return found

func total_population() -> int:
	var total := 0
	for nation in nations:
		total += nation.population
	return total
