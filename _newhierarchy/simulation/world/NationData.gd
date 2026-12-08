class_name NationData
extends RefCounted

## One nation of the world (W1), loaded from res://Data/nations.json by NationCatalogue.
## Every nation gets a league and a national team, however small (decision 1: the Vatican
## stays, and so does Antarctica with its 3,000 people).

## Values used where the data file has none (null): Antarctica's and the Penguins' GDP.
const DEFAULT_GDP_PER_CAPITA: float = 10000.0
const DEFAULT_VOLLEYBALL_CULTURE: float = 0.5

## Stable id: the IOC code, or the FIFA code when there is no IOC one.
var id: String = ""
var name: String = ""
var continent: String = ""
## CAVB, AVC, CEV, NORCECA or CSV.
var confederation: String = ""
var population: int = 0
var ioc: String = ""
var fifa: String = ""
## ISO 3166-1 alpha-2; the UK's home nations have their 3166-2 codes (GB-ENG).
var iso: String = ""
## Per person at purchasing power parity, in international dollars (docs/nation-data.md); for gate takings and naturalisation (E2, E3).
var gdp_per_capita: float = DEFAULT_GDP_PER_CAPITA
## 0..1: how big the sport is there; drives the talent pool (W2).
var volleyball_culture: float = DEFAULT_VOLLEYBALL_CULTURE
## Which name pool athletes born here draw from (one global pool until regional lists exist).
var name_region: String = ""
## True when a value above is a default rather than data.
var has_defaults: bool = false

static func from_dict(data: Dictionary) -> NationData:
	var nation := NationData.new()
	nation.id = str(data.get("id", ""))
	nation.name = str(data.get("name", ""))
	nation.continent = str(data.get("continent", ""))
	nation.confederation = str(data.get("confederation", ""))
	nation.population = int(data.get("population", 0))
	nation.ioc = _text(data.get("ioc"))
	nation.fifa = _text(data.get("fifa"))
	nation.iso = _text(data.get("iso"))
	nation.name_region = str(data.get("name_region", ""))
	if data.get("gdp_per_capita") != null:
		nation.gdp_per_capita = float(data["gdp_per_capita"])
	else:
		nation.has_defaults = true
	if data.get("volleyball_culture") != null:
		nation.volleyball_culture = clampf(float(data["volleyball_culture"]), 0.0, 1.0)
	else:
		nation.has_defaults = true
	return nation

static func _text(value: Variant) -> String:
	return "" if value == null else str(value)
