# Changelog: Phase 3: World model

Changelog entries for this phase, moved from `CHANGELOG.md` (which is now the index: one summary row per chunk, linking here). Entries are history: see "How to read this file" there.

<a id="w1"></a>
### W1 · Data-driven nations
*done · 2026-12-02*

**Summary.** `Data/nations.json` (222 nations) read by `NationCatalogue`. Open: W1.2.

**Landed.** Done except the data only you can supply. `Data/nations.json` (222 nations, generated from `nationsAndPop.txt`, which legacy code still reads): id (IOC, else FIFA), name, continent, confederation (by continent; Israel in CEV, Kazakhstan in AVC, Oceania and Antarctica in AVC), population, IOC and FIFA codes, and `iso`, `gdp_per_capita` and `volleyball_culture` left null: `NationData` then uses neutral defaults (GDP 10,000, culture 0.5) and flags them. `name_region` is the continent; there are no regional name lists yet. `NationCatalogue` loads it. **Needs you:** GDP, culture values and ISO codes; whether England, Scotland, Wales and Northern Ireland should stay alongside Great Britain. *Since:* W1.1 (2026-12-08) filled the data in, and decision 68 keeps all five.

**Plan as written.** Convert `nationsAndPop.txt` to structured data (JSON or `.tres`) with an ISO/IOC code, continent/confederation (CAVB, AVC, CEV, NORCECA, CSV), population, GDP (for gate takings and naturalisation) and a **volleyball-culture factor**. Keep Antarctica (pop. 3,000). The GDD groups it with Oceania and Asia as one of "five continents". Add a name-pool region per nation; currently first and last names are one global list.

<a id="w1-1"></a>
### W1.1 · Nation data
*done · 2026-12-08*

**Summary.** GDP per capita (PPP), ISO codes and a results-based volleyball culture for every nation. Open: W1.3 (since done).

**Landed.** 2026-12-08 (decisions 67, 68). `tools/nation_data/nation_inputs.csv` holds the raw figures and `build_nations.py` turns them into `Data/nations.json`; docs/nation-data.md has the formula, the sources, their weak spots and which competitions Great Britain plays. Antarctica and the Penguins keep the default GDP. Chile's population was 170,499 and is now 18,729,160 (also in `nationsAndPop.txt`). The strongest national squads in a default world (seed 91) were India, Pakistan, China, Indonesia and the USA, and are now Brazil, the USA, Italy, China and Poland; the world is 8,098 athletes and 535 clubs (8,627 and 559 before). `WorldGenerator.BUDGET_PER_GDP` went from 60 to 20, because with real GDP the median club spent only 26 % of its budget on wages; it is 63 % again. Two things the new data brought up: the hub said "No match scheduled" for a club resting in a league with an odd number of clubs, and now says it rests; and `lifecycle_test`'s age-band tolerance was inside the sampling noise of its 300 athletes (the old data broke it on 4 of 8 seeds), so it is 0.08, not 0.05. Tests: `tests/world/world_generation_test.gd`, `tests/presentation/career_hub_test.gd`.

**Plan as written.** Nation data from the user: GDP per capita, volleyball culture and ISO codes for each nation, and whether England, Scotland, Wales and Northern Ireland stay alongside Great Britain.

<a id="w1-3"></a>
### W1.3 · Great Britain at the Olympics only
*done · 2026-12-10*

**Summary.** Great Britain has no clubs, league, players or ranking; a qualified home nation puts it in the Olympics, with a squad from all four; the home nations play everything else, the European Games included (decision 68).

**Landed.** `NationCatalogue.GREAT_BRITAIN`, `HOME_NATIONS` and `is_olympics_only()`. `WorldGenerator` skips Great Britain, so a new world gives it no athletes, clubs, league, national team or manager (the UK's people are no longer counted twice); it stays in the nation data for its name. `InternationalCircuit`: `_ranked_nations()`, `seed_ranking()` and `_eligible()` leave it out, so it enters nothing by ranking, membership or confederation; the Olympic entrants (`_with_great_britain()`) replace every qualified home nation by one Great Britain place where the first of them stood and fill the places left from the ranking without home nations; a home nation drawn to host the Olympics hosts as Great Britain; Great Britain is seeded as its best home nation. Its squad, `great_britain_team()`, is picked like a national team from the home nations' players (and Great Britain's own, in an older world), less those who declined: `NationalCallUps.call_up_combined()` asks the best 30 of them, with the Olympics' decline chances. Like a second team it is built when it plays, not kept. Its Olympic results give nobody ranking points. `CalendarClashes.squad_clubs()` counts its players' clubs, and the call-up news names the human clubs' British players called up for Great Britain. **The European Games now take the home nations** (decision 68: "Great Britain plays the Olympics and the home nations everything else"); C5.1 had them play as Great Britain, from docs/nation-data.md's inference about real entries. **Older saves** load as they are: Great Britain's clubs, league and players stay (docs/done-when.md Q3), but its ranking points are dropped when the circuit loads, it gives up a VNL place to the best-ranked nation outside on the next competition, and it plays only the Olympics, for its home nations. `tools/world/run_international.gd -- --years=4` plays 2025–2028 in under 3 s a year (no home nation qualified for 2028, so Great Britain didn't play; Northern Ireland reached the VNL). Tests: `tests/competition/great_britain_test.gd` (no clubs, players, league or ranking in a new world; two qualifiers take one place and the next nation fills the spare; none qualified, no Great Britain; a home nation hosting; the squad from more than one home nation; an Olympics played with Great Britain unranked; over 2025–2028 only the Olympics has Great Britain (slow); an older world and circuit follow the rule), `tests/competition/international_circuit_test.gd` (the European Games take the home nations, never Great Britain).

**Plan as written.** Great Britain plays the Olympics and the home nations everything else. A home nation that qualifies qualifies Great Britain, which takes one place however many of them do; the squad is picked from all four nations' players. Great Britain has no clubs, league or players of its own (now it has, counting the UK's people twice) and no ranking. Saves made before this must still load. *Done when:* in a seeded Olympic year no home nation plays the Olympics, Great Britain plays there only if one of them qualified, and no other competition has Great Britain in it.

<a id="w2"></a>
### W2 · Talent pool model
*done · 2026-12-02*

**Summary.** `TalentPoolModel`: pool size and mean skill from population and culture.

**Landed.** `simulation/world/TalentPoolModel.gd`: pool size from the square root of population and culture (at least 90, at most 1,400), mean skill from the log of population and culture; `pool_for()` is the interface A5 overrides. `AthleteGenerator.generate_for_nation()` draws base skill from the pool, ages from a pyramid peaking at 25, and sets `AthleteStats.nationality_id`. First-guess constants for P3.

**Plan as written.** Size each nation's pool and its average strength from inputs (population, volleyball culture, and later societal factors) behind one interface, so they can evolve over time. Every nation keeps a league and national team, the Vatican included, however unrealistic. Generate athletes with `AthleteGenerator` using a skill distribution, age pyramid and nationality.

<a id="w3"></a>
### W3 · Clubs & leagues
*done · 2026-12-02 → 2026-12-03*

**Summary.** `WorldGenerator` builds clubs and league pyramids at a scale (default 0.1; small nations play two-club leagues). Open: W3.1.

**Landed.** Done with placeholders. `WorldGenerator` gives each nation one club per squad's worth of athletes (at least one six-club league), in tiers of up to 12 (at most 4 tiers), each a C2 league format (top tier with 8-team play-offs). `ClubData` has a placeholder name ("<nation> VC <n>"), reputation (from its squad, 0-1 worldwide), budget (reputation x GDP per person x 60) and facilities; `LeagueData` has a foreign-player cap (3). Generation runs from `WorldBootstrapStage` only when `SimulationWorldState.generation_settings` is set (`WorldGenerationSettings`: scale, a subset of nations, sizes). Full world: 222 nations, about 67,000 athletes, 4,400 clubs, 460 leagues, in about 150 s headless then (27 s since A4 made national-team selection faster; `tools/world/generate_world.gd`). **Not done:** club names and cities (no data), promotion places beyond a default of 2 (open: W3.1). **Default world cut to a tenth (user, 2026-12-03), to speed up testing:** `WorldGenerationSettings.DEFAULT_SCALE` is 0.1, so a new world is about 20,300 athletes and 1,355 clubs, generated in about 9 s; scale 1.0 is still the full world. Smaller nations play smaller leagues (decision 44): at the default scale 162 nations have a two-club league, and the world is about 8,600 athletes and 560 clubs, generated in about 4 s.

**Plan as written.** Generate clubs (name, city, reputation, budget, facilities) and league pyramids per nation: tier count, teams per tier, foreign-player caps. Implement `WorldBootstrapStage`.

<a id="w4"></a>
### W4 · Initial rosters
*done · 2026-12-02*

**Summary.** Best players to the best clubs, some abroad, the rest free agents.

**Landed.** Up to 10 % of each nation's best go abroad, never so many that its own clubs can't fill their squads, to the strongest clubs with foreign places; everyone else fills their own nation's clubs in order, best squads to the top; the rest are free agents (`world.free_agent_players`).

**Plan as written.** Use a simple initial assignment (best players to the best clubs, with some international movement) so the world starts in a plausible state. The real negotiation comes in E1.

<a id="w4b"></a>
### W4b · Backer and easter-egg injection
*done · 2026-12-03*

**Summary.** `Data/injections.json` places hand-made athletes, clubs and sponsors (Vatican Jesus, Venus Packaging). Open: W4b.2; the backers (W4b.1) are shelved.

**Landed.** Mechanism done, 2026-12-03, with one easter egg. `simulation/world/WorldInjections.gd` reads `Data/injections.json` (`WorldGenerationSettings.injections_path`, "" for none) after rosters are assigned and before national teams are picked. Athletes are generated like any other from an RNG seeded by their entry's id, then their `ratings` override the draw; they join the named club of their nation (else its top club), pushing the weakest out to the free agents, or become free agents. Club entries rename a generated club; sponsors go to `world.sponsors` for E3. `AthleteData.presentation_tags` carries flourishes for R5 (the sim never reads them). The file has Vatican Jesus (placeholder ratings, tagged `block_crucifix`, picked for the Vatican's national team) and Venus Packaging as the default sponsor. **Answered 2026-12-03:** the Penguins are the PEN nation itself (12 million penguins, not humans), so nothing more is needed for them; Vatican Jesus keeps his ratings. **Needs you:** the backers (the GDD's funding gimmick: people who fund the game appear as players in a minor professional league) — whether to keep the idea; the elephant stadium upgrade waits for E3's stadiums. Tests: `tests/world/injections_test.gd`. *Since:* E3 (2026-12-12) gives every club a stadium and pays the default sponsor.

**Plan as written.** Add a data file of hand-authored athletes, teams and sponsors placed into the world at generation. This covers the funding gimmick (backers become players in a minor professional league) and the easter eggs: Vatican Jesus, who blocks crucifixion-style; Venus Packaging as the default sponsor; the elephant stadium upgrade; the Linux-penguin "Penguins" team.

<a id="w5"></a>
### W5 · National teams
*done · 2026-12-02*

**Summary.** 14 nationals picked by role fit at generation; A4 reselects them every year.

**Landed.** Done as generation. `WorldGenerator.select_national_team()`: 14 nationals by role fit (2 setters, 2 liberos, 2 opposites, 4 middles, 4 outsides; fewer outsides and middles for a smaller squad), into `world.national_team_by_nation`. National coaches are the default AI strategy. **Not done** then: re-selection over time (since done every year by A4), eligibility changes (naturalisation, still open in E2), and `NationalProgrammeStage`'s competition calendar (C5 built it in `InternationalCircuit` instead; the stage is still a stub, P4.2).

**Plan as written.** Implement `NationalProgrammeStage`: eligibility, selection of the best 12–14 by role, and national coaches as abstract AI.
