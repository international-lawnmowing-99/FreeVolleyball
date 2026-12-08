#!/usr/bin/env python3
"""Fill iso, gdp_per_capita and volleyball_culture in Data/nations.json from nation_inputs.csv (W1.1).

The formula and the sources are explained in docs/nation-data.md. Run from anywhere:
    python3 tools/nation_data/build_nations.py
"""
import csv
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
NATIONS = HERE.parent.parent / "Data" / "nations.json"

# Share of each part. Engagement is known for a few nations only; the others' results count in full.
RANKING, OLYMPICS, WORLDS, ENGAGEMENT = 0.55, 0.20, 0.10, 0.15
# Every nation plays a little, so no culture is zero.
FLOOR = 0.1
# Summer Olympics 2000-2024 and World Championships 2002-2025: seven of each.
EDITIONS = 7
HOME_NATIONS = ("ENG", "SCO", "WAL", "NIR")
# No real economy: NationData's neutral default applies.
NO_GDP = ("ANT", "PEN")


def olympic_points(place):
    """Qualifying is worth something by itself."""
    if place > 8:
        return 0.3
    return {1: 1.0, 2: 0.85, 3: 0.75, 4: 0.65}.get(place, 0.5)


def worlds_points(place):
    """Only the top four finishes are in the data."""
    return {1: 1.0, 2: 0.8, 3: 0.65, 4: 0.5}[place]


def both_genders(men, women):
    """A nation good at only one of the two still has a strong culture."""
    return 0.6 * max(men, women) + 0.4 * min(men, women)


def number(text):
    return float(text or 0.0)


def honours(text, points):
    return sum(points(int(place)) for place in text.split()) / EDITIONS


def engagement(row, population):
    """Mean of the measures known for the nation, each 0..1; None when there are none."""
    known = []
    if row["players"]:
        known.append(number(row["players"]) / population * 1000.0 / 8.0)
    if row["fan_share"]:
        known.append(number(row["fan_share"]) / 0.75)
    if row["attendance"]:
        known.append(number(row["attendance"]) / 3000.0)
    if row["sport_rank"]:
        known.append(1.0 - 0.15 * (number(row["sport_rank"]) - 1.0))
    return sum(min(value, 1.0) for value in known) / len(known) if known else None


def culture(row, population, top_men, top_women):
    ranking = both_genders(number(row["rank_men"]) / top_men, number(row["rank_women"]) / top_women)
    olympics = both_genders(honours(row["olympics_men"], olympic_points), honours(row["olympics_women"], olympic_points))
    worlds = both_genders(honours(row["worlds_men"], worlds_points), honours(row["worlds_women"], worlds_points))
    score = (RANKING * ranking + OLYMPICS * olympics + WORLDS * worlds) / (RANKING + OLYMPICS + WORLDS)
    fans = engagement(row, population)
    if fans is not None:
        score = (1.0 - ENGAGEMENT) * score + ENGAGEMENT * fans
    return min(FLOOR + score, 1.0)


def main():
    with open(HERE / "nation_inputs.csv", newline="", encoding="utf-8") as file:
        rows = {row["id"]: row for row in csv.DictReader(file)}
    data = json.loads(NATIONS.read_text(encoding="utf-8"))
    top_men = max(number(row["rank_men"]) for row in rows.values())
    top_women = max(number(row["rank_women"]) for row in rows.values())
    cultures = {}
    for nation in data["nations"]:
        row = rows[nation["id"]]
        cultures[nation["id"]] = culture(row, nation["population"], top_men, top_women)
        nation["iso"] = row["iso"] or None
        nation["gdp_per_capita"] = None if nation["id"] in NO_GDP else int(row["gdp_ppp"])
    # Great Britain has no ranking of its own: the mean of its home nations by population.
    people = {nation["id"]: nation["population"] for nation in data["nations"] if nation["id"] in HOME_NATIONS}
    cultures["GBR"] = sum(cultures[key] * people[key] for key in people) / sum(people.values())
    for nation in data["nations"]:
        nation["volleyball_culture"] = round(cultures[nation["id"]], 3)
    data["notes"] = data["notes"].split(" iso, gdp_per_capita")[0] + (
        " iso, gdp_per_capita (PPP, international dollars) and volleyball_culture are written by"
        " tools/nation_data/build_nations.py: see docs/nation-data.md.")
    NATIONS.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
