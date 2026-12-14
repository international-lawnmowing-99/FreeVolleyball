# Changelog: Phase 4: Calendar and competitions

Changelog entries for this phase, moved from `CHANGELOG.md` (which is now the index: one summary row per chunk, linking here). Entries are history: see "How to read this file" there.

<a id="c1"></a>
### C1 · Calendar core
*done · 2026-12-02*

**Summary.** `GameDate` and `Calendar`: per-day buckets, simulation flags, stop events, `advance_until_stop()`.

**Landed.** Done, as a standalone core in `simulation/calendar/`. `GameDate`: dates as day numbers since 1 January 2000 (pure Gregorian maths, weekdays, ISO and readable forms). `Calendar`: today, `advance_day()` and `advance_until_stop()` (the G2 "continue" button), events as plain data in per-day buckets that are dropped once played, handlers per event kind, per-day simulation flags (the standing daily flags plus each event's: matches, training, condition, transfers, finance, youth, rankings), stop events (a human team's match), `schedule_rounds()` turning C2 fixtures into match days, and `to_dict`/`from_dict`. Not yet wired to the world: nothing creates a world calendar or plays its matches until C3. Tests: `tests/calendar/calendar_test.gd`.

**Plan as written.** Add an in-game date, a **daily** advance loop and an event queue. Each day gets a "what to simulate" flag set (the GDD's simulation flags), and the useful parts of legacy `ScheduledMatch`/`Tournament` are ported. Avoid one big central list that has items removed from it; the GDD names this as the slowest operation. Keep per-day buckets or indices instead.

<a id="c2"></a>
### C2 · Competition formats as data
*done · 2026-12-02*

**Summary.** Points rules, standings and tie-breakers, fixtures, series, qualification and format presets as data; `CompetitionRunner`. Open: C2.1, C2.2.

**Landed.** Done, as pure logic in `simulation/competition/`. `PointsRule` (set score -> table points: FIVB 3/3/2/1, best of three, wins only); `Standings` (tables from plain results `{home, away, sets: [Vector2i]}`, so a default is an ordinary 0-25 x3 result; tie-breakers as data: wins, match points, set ratio, point ratio, sets won, head-to-head for exactly two level teams, then seeding); `Fixtures` (circle-method single or double round robin with byes, serpentine pools, knockout brackets with seeded byes); `Series` (best of 1/3/5, better seed at home in games 1, 3, 5); `Qualification` (top of pools, best n-th places compared per match, promotion and relegation); `CompetitionFormat` (stages as data plus the points rule, tie-breakers and the F8 `RulesProfile`; presets: league with play-offs, Olympics with best thirds and bronze, 32-team world championship, Pan-Am Games with 14-player squads); `CompetitionRunner` (plays a format through a `play` Callable; `simulated_play()` uses MatchSimulation with match-local seeds). Not covered yet: knockout draws that keep teams from the same pool apart (the bracket simply follows the qualifying order; *since* C2.1, 2026-12-05), the Olympic injury 13th (a squad rule for later), and dates (since given by C3's `SeasonSchedule`). Open: C2.1, C2.2. Tests: `tests/competition/competition_test.gd`.

**Plan as written.** Support round robin (single or double), pools to knockout, serpentine seeding, best-third-place qualifiers, play-off series (best of 3/5), promotion/relegation, and tie-breakers (match points, set ratio, point ratio). Points rules should be data too, e.g. 3-0 / 3-1 = 3 points and 3-2 = 2 + 1. Squad size is a rule (12, plus an injury 13th at the Olympics; 14 at the Pan-Am Games). Each competition names its F8 `RulesProfile` (squad size, liberos, substitutions, timeouts, sets and points), so a league, a youth event and the Olympics can each play by their own rules.

<a id="c2-1"></a>
### C2.1 · Knockouts keep teams from the same pool apart
*done · 2026-12-05*

**Summary.** After pools, a knockout's first round swaps lower seeds so no pair comes from one pool.

**Landed.** `Fixtures.knockout_first_round_apart(seeded, pool_of)` starts from the seeded bracket and, for each first-round pair of two teams from one pool, swaps its lower seed with another pair's lower seed (the nearest in seeding first) when both pairs end up from different pools; byes never move, and a pair with nowhere to go stays. `CompetitionRunner` uses it for a knockout that follows a pools stage (`_pool_of()` reads the stage's pools); `CompetitionProgress` replays through the runner, so the live season and the circuits get it too. It is a fixed rule, not a random draw, so a seeded competition still plays the same. In the Olympic format the 3 v 6 quarter-final was always a pool rematch (the third pool's winner and runner-up); now it isn't. Only the first round: later rounds follow the bracket, and the FIVB's halves for pool winners and runners-up aren't modelled. Tests: `tests/competition/competition_test.gd` (`test_first_round_keeps_pools_apart`, the Olympic format).

**Plan as written.** Knockout draws that keep teams from the same pool apart (brackets follow the qualifying order now).

<a id="c3"></a>
### C3 · Domestic season
*done · 2026-12-02 → 2026-12-03*

**Summary.** Leagues, cups, play-offs, promotion and relegation, played day by day on SuperLega-style dates (`LiveSeason`). Open: C3.1.

**Landed.** Machinery done; the full detailed season isn't affordable yet. `simulation/season/SeasonRunner.gd` plays every nation's league tiers (C2 formats with top-tier play-offs) and a national cup (`CompetitionFormat.cup()`), records tables and champions, and moves clubs between tiers (2 up, 2 down). (P2 since: background mode plus threads bring the estimate to about 26.5 hours on 2 threads.) Matches go through a `play` Callable: `detailed_play()` is MatchSimulation for every match (decision 4); `rating_play()` is a clearly labelled stand-in from squad strength for tests and previews. Timing (`tools/season/run_season.gd --detailed`): about 8.3 s per detailed match headless, so a full world's league season (~4,400 clubs, ~49,000 matches) would take about 113 hours. (Today a detailed match takes about 4 s, 1.5 s in background mode, and decision 39 plays in detail only the human managers' leagues.) That was the profiling result decision 4 waited for: P2 (threads, native core) and/or M11 (fast sim) come next for the world loop. Matches have dates since 2026-12-03 (`simulation/season/SeasonSchedule.gd`): the season is played ahead (each match has its own seed) and revealed on its day, as docs/technical-notes.md §1 plans; dates follow the Italian SuperLega since 2026-12-03 (user: real-world data): league rounds on Sundays from the third Sunday of October with a Wednesday round whenever the rest wouldn't fit before March, play-offs (best of five throughout) from the second Sunday after the last round with a game every three or four days, cup rounds on Wednesdays every three weeks from November and a Final Four on the first weekend of February, a human club's match days are stop events, and `table()` gives a league's table so far. Since then the career plays the season day by day (`simulation/competition/CompetitionProgress.gd`, `simulation/season/LiveSeason.gd`): each league tier and cup only has its next round slot on the calendar, every match is played on its day with the teams as they are then, the next slot is scheduled when one completes, and promotion and relegation are settled at the season's end; with the same teams it gives exactly SeasonRunner's league tables, champions and promotions (tested), while the cup is now drawn before the season. Not yet: clash checks with the international and club calendars (C3.1). Tests: `tests/world/season_test.gd`, `tests/world/season_schedule_test.gd`. *Since:* C3.1 (2026-12-05) keeps league and play-off days off the cup's days and stops the cup's Wednesday cadence at the Final Four.

**Plan as written.** Leagues and national cups for every nation, run with the detailed sim (note the time per season). *Done:* a headless one-season run produces tables and champions for all nations.

<a id="c3-1"></a>
### C3.1 · Calendar clash checks
*done · 2026-12-05*

**Summary.** `CalendarClashes` finds clashes between the domestic, club and international calendars; the domestic calendar has none with itself. Open: C3.2, C5.5.

**Landed.** `simulation/calendar/CalendarClashes.gd` checks plain data: dated domestic matches (`domestic_matches()` from SeasonRunner outcomes and SeasonSchedule's dates, which LiveSeason shares), the club competitions' entrants (`club_entries()` from `ClubCircuit.history`), the national competitions' entrants (`international_entries()`) and which clubs each national team's players play for (`squad_clubs()`). The club and international competitions are each played on one day, so `SPANS` gives each its real length (first guesses from the 2024–2026 editions: Club World Championship 6 days, CEV Final Four 2, VNL 54 or 41 in an Olympic year, Olympics 16, World Championship 19, …). It reports four kinds: a club with two domestic matches on a day (`same_day`), a domestic match inside a club competition the club is in (`club_competition`), a domestic match of a club with a national team's player inside that team's competition (`national_team`), and a nation in two overlapping international competitions (`international_overlap`). It only finds clashes; nothing is moved. `tools/calendar/clash_report.gd` prints a season's spans and clashes. **Fixed on the way:** the cup final (the Final Four Sunday) fell on a league Sunday, and in small leagues already in their play-offs by February a play-off game could too (25 clubs on a full-scale subset world); the league and its play-offs now keep off the cup's days (its early-round Wednesdays, the Wednesday before the Final Four and the Final Four weekend, `SeasonSchedule.is_cup_day()`), and the cup's 21-day cadence no longer flags Wednesdays after the Final Four, which had pushed some play-off games back. **Found and left (they need a decision):** the Club World Championship (16–21 December) spans a league Sunday, so its entrants have a league match during it (6 on the default world, 28 on a full-scale subset with the African championship and the play-offs); in the year before an Olympics the Pan American Games (from 24 July) overlap the VNL (to early August) for the American VNL members (5). No `national_team` clashes: domestic seasons end by May and the national teams start in late May or June, though call-ups don't exist yet (C5.4). Tests: `tests/calendar/calendar_clashes_test.gd` (spans, each kind on hand-made data, the generated domestic calendar over three seasons, the cup cadence, squad clubs).

**Plan as written.** Clash checks between the domestic (`SeasonSchedule`), club (`ClubCircuit`) and international (`InternationalCircuit`) calendars.

<a id="c3-2"></a>
### C3.2 · The league pauses for the Club World Championship
*done · 2026-12-05 · decision 53*

**Summary.** The championship is drawn at the season's start; nations with a club in it play no league round during it (decision 53). Open: C3.3.

**Landed.** `ClubCircuit.draw_club_world()` draws the Club World Championship's host and entrants when the season starts (`CareerLoop._start_season`, from the season just finished, as before) and keeps them in `drawn` (saved) until `play_competition()` plays it on its day with the same clubs. `LiveSeason.paused` (nation -> first and last days, saved with the season) holds its span (16–21 December, `CalendarClashes.span_of`) for each nation with a club in it, and `SeasonSchedule.skip_pauses()` moves a league or play-off slot that falls in a pause to the next slot after it; `SeasonSchedule.date_results()` and `CalendarClashes.domestic_matches()` take the same pauses, and `tools/calendar/clash_report.gd` applies them. The host is now drawn in October instead of December, so the career's random sequence moved (deterministic as before). On the default world the clash report now finds none; on the full-scale subset the Club World Championship's league clashes are gone and 20 remain: cup rounds on its first day (16 December) and the South American and African club championships against league and play-off days (C3.3, a question). Tests: `tests/calendar/calendar_clashes_test.gd` (the pause, the early draw played as drawn, the save).

**Plan as written.** Resolve club-competition clashes that `CalendarClashes` reports: the Club World Championship spans a league Sunday for its entrants. Postpone the entrants' matches, pause the league, or play on (the user chose to pause the league of a nation with a club in it).

<a id="c3-3"></a>
### C3.3 · Every club competition pauses its entrants' calendars
*done · 2026-12-05 · decision 57*

**Summary.** All club competitions are drawn at the season's start; entrants' leagues pause for them, cups for the Club World Championship; no clashes left (decision 57).

**Landed.** `ClubCircuit.draw()` draws every club competition of the season at its start (C3.2's draw, widened; `draw_club_world()` now returns its first), keyed by the calendar year each is played in; the entrants are the same then as on the day, since each qualifies from the season before and the coefficients that seed it move only with continental matches. `LiveSeason.pause_for()` turns the draw into pauses: each nation with a club in a competition pauses its league and play-offs during it (`paused`), and for the Club World Championship its cup too (`cup_paused`, saved): a cup round in it moves to the first Wednesday after (`SeasonSchedule.skip_cup_pauses()`), which still comes before the next round three weeks on. `CareerLoop._start_season` uses both; `CalendarClashes.domestic_matches()` and `tools/calendar/clash_report.gd` apply the same pauses. On the full-scale subset (14 nations) the clash report now finds none (20 before), and the last domestic match is on 16 May, well before the season's end. Tests: `tests/calendar/calendar_clashes_test.gd`.

**Plan as written.** The Club World Championship pauses the league (decision 53), but a cup round can fall on its first day, and the South American (February) and African (late April) club championships meet league and play-off days. Pause those too, or let them clash? (The user chose to pause them.)

<a id="c4"></a>
### C4 · Continental club competitions
*done · 2026-12-03*

**Summary.** Real-world club calendar via `ClubCircuit`: Club World Championship and the CEV, AVC, CSV and CAVB competitions.

**Landed.** Done with placeholders, 2026-12-03. `simulation/competition/ClubCircuit.gd` (kept as `world.club_circuit`) plays, from the domestic outcomes of the season just finished (`SeasonRunner.outcomes`), a continental club competition per confederation and the Club World Championship (on the dates of the real-world shape below), through `CompetitionRunner` with any club play Callable (the quick model or the play policy). *First version (replaced the same day by the real-world shape below):* each continental competition takes the holder, then each nation's top-league clubs in finishing order, three places for the three strongest leagues, two for the next five, one for the rest, up to 20 in pools of four; the **Asian Club Championship** mirrors the Asian national event: one club per nation, its league champion, in the order of the national teams' world ranking (association strength without one). The Club World Championship has the host nation's champion (the host drawn from each confederation's strongest league), the five continental champions and the strongest runners-up, 8 in all. New format `CompetitionFormat.club_championship(n)`: the continental championship's pools and knockout under the club game's rules (12 on the sheet). Places and seeding follow C6's club and association coefficients, with squad strength (the mean of the nation's top-tier clubs) standing in for the first year and breaking ties. `schedule()` puts the competitions on a `Calendar`; `tools/world/run_club_competitions.gd` plays seasons and prints the podiums (about 5 s a year on the default world). **Real-world shape (2026-12-03, user: follow real-world data):** `competitions_in(y)` is the club season starting in y: the Club World Championship on 16 December (host's champion, CEV 2, CSV 2, AVC 2, CAVB 1 from the season before's continental finals; the first season falls back to each confederation's strongest league), the South American (February, 8), African (late April, 16) and AVC (mid-May, 12, league champions) competitions, and the CEV Champions League (Final Four mid-May: holder plus 3/3/3/2/2/2 then 1 places, up to 32, a qualifying round for two places past the best 18, five pools of four, pool winners to the quarter-finals and the seconds and best third into play-offs, best of three for two legs). NORCECA has no men's club championship, so none. Each is played whole on its last day. **Not done:** clash checks with domestic fixtures (C3.1), and prize money for club competitions (E3). Tests: `tests/competition/club_circuit_test.gd`.

**Plan as written.** Champions League-style competitions, the Asian Club Championship (qualification mirrors the Asian national event) and the Club World Championship, with qualification from the domestic results.

<a id="c5"></a>
### C5 · International calendar
*done · 2026-12-03 → 2026-12-06*

**Summary.** VNL (18 teams, Final Eight), Olympics, World Championship, continental championships, Asian and Pan American Games on real dates; squads called up for each competition, with declines. Open: C5.1–C5.3, C5.4.1, C5.4.2.

*Since:* C5.3 (2026-12-10) plays the VNL's preliminary round in weekly pools of six instead of one twelve-round stage.

*Since:* C5.1 (2026-12-10) adds the African Games and the other multi-sport games.

*Since:* C5.6 (2026-12-14): the Olympics' continental places go to the continental champions of two years before again (LA28's real route); the January Olympic qualifiers are off, and Europe plays a championship qualifier in August of odd years.

*Since:* C5.2 (2026-12-10): the Olympics' continental places go to the winners of continental Olympic qualifiers in January, not to the continental champions of two years before (who still take them when no qualifier was played).

**Landed.** C5.4, call-ups, 2026-12-06 (decision 66). Before each national-team competition every entrant calls up its squad afresh from all its players (`simulation/competition/NationalCallUps.gd`, picking by role as `WorldGenerator.select_national_team` does), keeping the team's identity; until now squads were chosen only at the year end. Players aged 29 or more among a nation's best 30 may decline: at 29, 10 % for the VNL, 15 % for a multi-sport games, 5 % for a continental championship, 2 % for the World Championship and none for the Olympics, rising each year older (to at most 60 %); first guesses for the balance pass. Whoever declined isn't in that competition's second team either (`InternationalCircuit.declined_now`), and the history entry keeps who declined (`"declined"`). The manager hears which of their players were called up (first or second team) and who declined. No national-team competition overlaps the club season (the clash report finds none for 2026–2028), so the rule that a called-up player misses his club's matches (decision 66) has nothing to apply to yet (C5.4.1, since done for the January Olympic qualifiers of C5.2); rest after a summer of national duty waits for A3's fatigue (C5.4.2). Tests: `tests/competition/international_circuit_test.gd` (call-ups and declines; the determinism test now restores the squads between runs), `tests/world/call_up_news_test.gd`.

**Landed.** Done for the Olympics, World Championship, continental championships, VNL, Asian Games and Pan American Games, 2026-12-03; real-world formats and dates since the user's answer that day: the VNL with 18 teams, twelve matches each and a Final Eight from 10 June (20 May in Olympic years); the Olympics from 15 July; continental championships in even years with each confederation's 2026 shape (Europe 24 in pools of six, Asia 12, Africa 16, NORCECA 8, South America 6); the World Championship (now called the World Cup by FIVB) in odd years from 10 September; the Asian Games two years before an Olympics and the Pan American Games the year before. The VNL Final Eight's host (2026-12-04): drawn from the best-ranked 40 % of the members, it plays the Final Eight from whatever place it finished, taking the eighth (a round-robin stage's `host`). Not yet: the African Games, continental Olympic qualifiers. `simulation/competition/InternationalCircuit.gd` holds the national ranking (C6, seeded from each national team's starting six), the VNL membership and every competition's entrants, host, final ranking and champion, as plain data. `competitions_in(year)` gives the year's competitions and the start dates above (continental championships in early to mid September, from `InternationalCircuit.CONTINENTAL`), so an Olympics has continental champions from two years before and a World Championship from the year before. `run_year()` qualifies teams by the GDD's rules below, plays them through `CompetitionRunner` (the quick model for now: `quick_play()`), updates the ranking at each competition's match weight, then relegates the VNL's last place for the best-ranked outsider. New formats: `CompetitionFormat.nations_league()` (twelve matches each in one round-robin stage of 18, then the Final Eight with a bronze match) and `continental_championship(n)` (pools, then a knockout; each confederation's size and pools are in `InternationalCircuit.CONTINENTAL`). Hosts are drawn from the best-ranked 40 % of eligible nations. `schedule()` puts the competitions on a `Calendar`. `tools/world/run_international.gd` plays years on a world: the default world plays a year in 1–2 s. **Not done:** the other multi-sport games (C5.1), qualification tournaments (C5.2), the real VNL's weekly pools (C5.3), clash checks with club seasons (C3.1), national teams in the play policy (decision 39; with G1's national-team modes), and squad call-ups or rest (C5.4). **Seen in passing, for P3:** the strongest national teams are the most populous nations (India, Nigeria, Indonesia), because the talent pools (W2) weight population heavily and most nations have the default volleyball culture. Tests: `tests/competition/international_circuit_test.gd`.

**Plan as written.** Schedule these around club seasons, using the qualification rules written in the GDD:

- **Olympics** (every 4 years): host, continental champions from 2 years before, top 3 from the previous year's World Championship, and the top 3 in the rankings. Three pools of 4, with serpentine seeding; the top 2 plus the two best thirds go through to quarter-finals.

- **Continental championships** (every 2 years).

- **World Championship**: hosts, holder, top 3 from each continental championship, and the rest from the rankings.

- **VNL**: last place is relegated; the highest-ranked unrepresented team comes in.

- **Multi-sport games**: African, Asian, European, Pan American, Pacific, Arab and Commonwealth Games, and the Pan-Am event in August with 6–14 teams.

<a id="c5-1"></a>
### C5.1 · The other multi-sport games
*done · 2026-12-10*

**Summary.** The African, European, Pacific, Arab and Commonwealth Games every four years, each open to its own nations (memberships, not only confederations), with no ranking points; VNL members send second teams to those that overlap the VNL.

**Landed.** `InternationalCircuit.MULTI_SPORT` gains five games, played like the Asian and Pan American Games (pools, then a knockout with a bronze match, through `pools_then_knockout`). A games may now list the `"nations"` that may enter (a membership that isn't a confederation) or `"exclude"` some of its confederations' nations; `InternationalCircuit._eligible()` applies both to entrants and hosts. The memberships are constants: `COMMONWEALTH` (the members and the home nations and territories in the nation data; Great Britain doesn't play, decision 68), `ARAB_LEAGUE` (22 members across CAVB and AVC), `PACIFIC_GAMES` (17 Pacific Community members; Australia and New Zealand don't enter its volleyball) and `HOME_NATIONS` (left out of the European Games, which Great Britain plays, as docs/nation-data.md infers). Nations the data lacks (Jersey, Guernsey, the Isle of Man, Niue, Wallis and Futuna) are left out. First guesses, from recent editions:

| Games | Year | Start | Days | Teams, shape | Basis |
| - | - | - | - | - | - |
| Commonwealth | two before an Olympics (2026, 2030) | 23 July | 11 | 12, two pools, top four to quarter-finals | Glasgow 2026's dates; indoor volleyball has never been on its programme (only beach) |
| European | the year before (2027) | 20 June | 15 | 12, two pools of six, quarter-finals | Baku 2015, the only edition with indoor volleyball |
| Arab | the year before | 5 July | 11 | 8, two pools, semi-finals | Algeria 2023; the real cycle is irregular |
| Pacific | the year before | 7 July | 12 | 8, two pools, semi-finals | Apia 2019 (Honiara 2023 was in late November, which would put it in the club season) |
| African | the year before | 20 August | 11 | 10, two pools of five, semi-finals | Rabat 2019 (Accra's 2023 Games slipped to March 2024) |

All give no ranking points (`multi_sport`, decision 55) and use the multi-sport decline chances (C5.4). The European, Arab and Commonwealth Games overlap the VNL, so VNL members send second teams to them (decision 54, through the existing check); the Pacific Games overlap it too, but no Pacific nation is a VNL member. The African Games, after the VNL and before the World Championship, keep national teams. Spans are in `CalendarClashes.SPANS`; the clash report finds no new clash for 2025–2027 (2025/26 still has six same-day domestic clashes in China, from before this chunk). The Competitions page names the games from `MULTI_SPORT` (`CompetitionsView.competition_name()`). Old saves load unchanged; their calendars pick the new games up from the next year scheduled. `tools/world/run_international.gd -- --years=4` plays 2027 with seven competitions in about 2.2 s. Tests: `tests/competition/international_circuit_test.gd` (the cycle; every membership's nations exist and sit in the games' confederations; who may enter each games; four games played with members only, second teams at the European Games, national teams at the African Games, no ranking points; a world without Pacific nations skips the Pacific Games).

*Since:* W1.3 (2026-12-10): the European Games take the home nations, not Great Britain (decision 68: Great Britain plays the Olympics only); `HOME_NATIONS` is no longer excluded from them.

**Plan as written.** The other multi-sport games: African, European, Pacific, Arab and Commonwealth Games (C5's plan: "Multi-sport games: African, Asian, European, Pan American, Pacific, Arab and Commonwealth Games").

*Since:* C5.1.1 (2026-12-14): the Commonwealth Games have volleyball only from 2034 (decision 82).

<a id="c5-2"></a>
### C5.2 · Continental Olympic qualifiers
*done · 2026-12-10*

**Summary.** In January of an Olympic year each confederation plays an Olympic qualifier among its best-ranked nations not already in; the winners take the Olympics' continental places. The first national-team events in the club season.

**Landed.** The real route for LA28 has no indoor Olympic qualifiers (host, the five 2026 continental champions, the 2027 World Cup's top three and three by ranking after the 2028 VNL's preliminary round), which is the route the game already had, so there were no places left for a qualifier (docs/done-when.md Q5). The places come from the continental champions instead: as in the Tokyo 2020 route, the last with continental qualifiers, each confederation's place goes to the winner of its continental Olympic qualifier, played in January of the Olympic year; the host, the World Championship's top three and three by ranking stay as they were. `InternationalCircuit.OLYMPIC_QUALIFIERS` holds each one's start, days, size and shape, first guesses from Tokyo 2020's men's tournaments:

| Qualifier | Start | Days | Teams, shape | Basis |
| - | - | - | - | - |
| CEV | 5 January | 6 | 8, two pools of four, semi-finals and final | Berlin 2020 |
| AVC | 7 January | 6 | 8, the same | Jiangmen 2020 |
| CAVB | 5 January | 5 | 5, a round robin, the top team wins | Cairo 2020 |
| NORCECA | 10 January | 3 | 4, a round robin | Vancouver 2020 |
| CSV | 10 January | 3 | 4, a round robin | Bogotá 2020 |

`competitions_in()` lists them in Olympic years (ids `olympic_qualifier_<confederation>`, kind `olympic_qualification`, which `WorldRanking` already weighed at 35). Entrants are the confederation's best-ranked nations not already at the Olympics (`olympic_qualified_before()`: the host and the previous year's World Championship top three; a home nation among them keeps all four home, W1.3), seeded by ranking; a qualifier is hosted by one of its entrants (the best-ranked 40 %). The Olympic host is now drawn when the year's first qualifier is played and kept in `olympic_hosts` (saved; a save from before has none and draws it at the Olympics, as before). The Olympics' `entrants()` take each confederation's qualifier winner, or its continental champion from two years before when no qualifier was played (a save from before, or too few teams). `CompetitionFormat.olympic_qualifier()` gives the shape (no bronze match). Call-ups decline at 3 % at 29, plus 2 % a year (a first guess between a continental championship and the VNL). `CalendarClashes.span_of()` reads the days from `OLYMPIC_QUALIFIERS`; the clash report for 2027 now finds 18 national-team clashes, all in the qualifiers (league matches on 9 January 2028), which C5.4.1 deals with. `InternationalCircuit.title_of()` names competitions for the news and the Competitions page ("CEV Olympic Qualifier"); `competition_in(year, id)` replaces lookups by position. Results for an Olympic year differ from before for the same seed (the qualifiers draw hosts before the VNL). `tools/world/run_international.gd -- --years=4` plays 2028 with twelve competitions in about 3 s. Tests: `tests/competition/qualifiers_test.gd` (the calendar has them; the qualified stay home; winners go through, the host kept, a save keeps it), `tests/calendar/calendar_clashes_test.gd` (qualifiers show as national-team clashes), `tests/competition/international_circuit_test.gd` and `great_britain_test.gd` (the cycle and the Olympics with qualifiers).

**Plan as written.** Qualification tournaments, such as the continental Olympic qualifiers; done when places left open for a qualifier are filled by its result and not by ranking (docs/done-when.md: the calendar has them, winners go through, the qualified stay home, overlaps with the club season are found). Out: club absences (C5.4.1), zonal pre-qualifiers.

*Since:* 2026-12-14 (decision 95): off. `InternationalCircuit.olympic_qualifiers` (a static flag, false) keeps them out of `competitions_in`; all their code stays for a future qualification cycle, and their tests turn the flag on. The Olympics take the continental champions of two years before again, as LA28 really does.

<a id="c5-3"></a>
### C5.3 · The real VNL's weekly pools
*done · 2026-12-10*

**Summary.** The VNL's preliminary round is three weeks of three pools of six on the real editions' dates, each pool hosted by a member, in one table; clash checks see its weeks and Final Eight.

*Since:* C5.3.1 (2026-12-10): the career plays each week and the Final Eight on its own day.

**Landed.** `Fixtures.weekly_pools()` deals eighteen seeded teams into three weeks of three pools of six, as the real VNL has played since 2025: each team plays four of its pool's five others a week (`pool_of_six_rounds()`, four rounds of three matches), so twelve matches against twelve different opponents, nobody twice. Week 1's pools are the seeds dealt in a serpentine; weeks 2 and 3 each take one pair of week-1 pool-mates that didn't meet from every pool, arranged so no two teams meet twice and every pool of every week has the same seed total (a fixed construction, not a draw, so the same entrants give the same pools). `CompetitionFormat.nations_league()`'s first stage has `"weekly_pools": true`; `CompetitionRunner` plays it week by week (labels "week 2 pool B round 6", round numbers 1–12 running through the weeks, so `CompetitionProgress` and G0's tournaments still see twelve round slots) into one table, and keeps the pools in the stage output and `CompetitionSummary` (`"weeks"`). With other than eighteen teams (a small world, a custom tournament) it falls back to the first twelve rounds of a round robin as before. `InternationalCircuit.vnl_schedule(year)` gives the weeks' and Final Eight's dates, first guesses from the real editions as offsets from the VNL's start: weeks at +0, +14 and +35 days, five days each, the Final Eight from +49 for five days (2025 men's: 11–15 June, 25–29 June, 16–20 July, 30 July – 3 August); in an Olympic year +0, +14 and +28, six days each, the Final Eight from +37 for four days (2024). The women's real weeks are a week earlier; one calendar serves both. The VNL's history entry gains `"weeks"` ([{start_day, end_day, pools: [{host, teams}]}]) and `"finals"`; each pool's host is one of its members, drawn from the best-ranked 40 % (`HOST_POOL_SHARE`) of those that haven't hosted a pool that year (first guess; the Final Eight's host is drawn as before). Older saves' VNL entries have neither and show as before. `CalendarClashes.span_of()` takes the VNL's span from `vnl_schedule()` (the same 54 and 41 days as `SPANS`), and `international_entries()` gives a played VNL as its three weeks for every entrant and the Final Eight for its eight, so the gaps between weeks no longer count as national-team clashes. The Competitions page lists each week's pools, hosts and dates (`CompetitionsView.vnl_week_lines()`), and `tools/world/run_international.gd` prints each week's hosts. The VNL is still played whole on its first day in the career, like every national-team competition (C5.3.1), and the clash report still finds no national-team clash for 2026–2028, so C5.4.1 still waits for C5.2. VNL results differ from before for the same seed (new game keys). Tests: `tests/competition/competition_test.gd` (the pools' properties; the format's weeks, one table and twelve slots), `tests/competition/international_circuit_test.gd` (dates, hosts, page lines), `tests/calendar/calendar_clashes_test.gd` (clashes only within the weeks).

**Plan as written.** The real VNL's weekly pools (one twelve-round stage now); with C5.2's qualifiers, the first national-team events in the club season, which C5.4.1's call-ups then apply to.

<a id="c5-3-1"></a>
### C5.3.1 · The VNL played week by week
*done · 2026-12-10*

**Summary.** In the career each VNL week and the Final Eight are played on their own days, each with a squad called up from the nation's registered list of 30; a save between weeks plays on the same.

**Landed.** `InternationalCircuit.schedule()` puts the VNL on the calendar as four events, one per preliminary week (`"part": "week"`, `"week"` 0–2) and one for the Final Eight (`"part": "finals"`), on their first days; `play_on_day()` plays an event's part (the career's `_on_international` calls it; a calendar from an older save has the single VNL event, played whole as before). The VNL's first week draws the Final Eight's host, calls the squads up (C5.4, with declines) and has each entrant register a list (`NationalCallUps.register()`: the squad, then its best other willing players, up to `REGISTERED`, 30, a first guess from the real VNL's longer list); each week then calls the squad up again from that list (`call_up_registered()`, by role as `call_up` picks, less anyone retired), plays its 36 matches and gives the ranking their points; the Final Eight calls up once more, plays and writes the history entry. Until A3's fatigue and injuries a week's squad changes only when the list does (players retiring at the year end on 30 June, between weeks), or after another competition between the weeks (the European Games) called the squad up for itself. The VNL in play is `vnl_live` (entrants, host, declines, registered lists, the preliminary results by game key, weeks played), saved with the circuit, so a career saved between weeks plays on the same. Each run goes through `CompetitionRunner` with the results kept so far; a later week's matches get a stand-in result that is never kept (fixtures don't depend on results). `play_competition()` (run_year, the tools) plays the VNL through the same steps one after another, so its results are as before: `run_international.gd -- --years=4` prints the same VNL podiums. A VNL of other than eighteen teams has no weeks and is played whole in its first week. The news gives each week's table leaders ("Volleyball Nations League 2027, week 1: NED top the table, ahead of CHN, JPN."); call-ups are news in the first week; news and call-up lines now name competitions by `InternationalCircuit.title_of()`. A career of 21 nations played to August 2027 and saved and loaded on 30 June, between weeks, finished the VNL. Tests: `tests/competition/vnl_weeks_test.gd` (four events on their days; a week is played on its day and nothing before; the same VNL as played whole; a save between weeks changes nothing; each week's squad comes from the list; without weeks the first plays it whole).

**Plan as written.** The VNL played week by week in the career: each preliminary week and the Final Eight on its own dates (it is played whole on its first day now, like every national-team competition), with a squad called up for each week from a registered list, as the real VNL allows.

<a id="c5-4-1"></a>
### C5.4.1 · Called-up players miss club matches
*done · 2026-12-10 · decision 66*

**Summary.** A player called up for a national-team event in the club season (the January Olympic qualifiers) is out of his club's matches, quick and detailed, until it ends and back the day after; a club always keeps six; the news and Squad tab say who is away until when.

**Landed.** `simulation/competition/NationalDuty.gd` keeps the players away in `world.national_duty` (`{"athlete", "club", "team", "competition", "until"}`, saved with the world and restored on load; an old save has none). When the career plays a national-team competition (or a VNL week or Final Eight) whose span falls in the club season (from the league's first round to the season's end, while domestic matches remain: `CareerLoop._in_club_season`), `_send_on_national_duty` sends every player of its squads (national teams, second teams, Great Britain) who is at a club away until its last day: in the squad and paid but out of every lineup and match (`TeamData.unavailable`, as P6.1's suspensions: a starter means a new six, a bench player just leaves the bench), so quick matches (which read the six) and detailed ones (six and bench) both play without him. National-team events are now scheduled before the club matches of their first day (calendar order −1), so he misses that day's too, and a `national_duty_end` event the day after the span brings everyone back (an AI club picks its six again; a human's six stands, with him on the bench). Whatever was played ahead goes when squads change (P2). A player who declined isn't in the squad, so he plays for his club. A club is never left with fewer than six: the players called up last (entrants in seeding order, each squad in its order) stay once the rest are away. A player also suspended or waiting for a late registration stays out until all are done (`Suspensions._release` and `Registrations.release` check `NationalDuty.is_away`, and the other way round); one who leaves his club drops his duty (`Registrations.forget`); any duty left at the season's end lapses. The human club's news says who is away, with whom and until when ("Away at the CEV Olympic Qualifier until Monday 10 January 2028, missing our matches: …") and who is back; the Squad tab marks them ✈ and lists them with the date (`SquadView.away_text`); a lineup with one of them is refused ("is away with the national team"). In practice only the January Olympic qualifiers (C5.2) are in the club season: a six-nation career with detailed human matches played through January 2028 sent up to 69 players away and had none in a lineup. `CalendarClashes` still reports these as `national_team` clashes (18 for 2027/28 on the default world), now handled by the absences. Not done (out): compensation, postponing matches, clubs refusing. Tests: `tests/world/call_up_absence_test.gd` (he misses the club's matches and returns, a save keeps him away; a refusal keeps him at the club; every club can field six; no absence for a September event), `tests/world/call_up_news_test.gd` (the club is told the dates, the Squad tab shows them, a lineup with him is refused, back after the qualifier).

**Plan as written.** A called-up player misses his club's matches during the event (decision 66), once a calendar puts a national-team event in the club season. Done when a player on national duty is missing from his club's matches on those dates, quick and detailed, and back on the next (docs/done-when.md: unavailable for the event's span; a refusal keeps him at the club; a club short of six keeps the latest call-ups; the news and Squad tab say who is away and until when).

*Since:* 2026-12-14: inactive but kept. With C5.2's January Olympic qualifiers off, no national-team competition falls in the club season (the clash report finds none for 2027–2028), so nobody is taken from his club. Its tests turn the qualifiers on.

<a id="c5-5"></a>
### C5.5 · Second teams at the Pan American Games
*done · 2026-12-05 · decision 54*

**Summary.** VNL members send their second teams to multi-sport games that overlap the VNL (decision 54).

**Landed.** `InternationalCircuit.play_competition()` checks each multi-sport games against the year's VNL (`CalendarClashes.span_of`): when they overlap (the Pan American Games from 24 July against the VNL to early August, the year before an Olympics), each VNL member enters as "<nation>/B" (`SECOND_TEAM_SUFFIX`) with `second_team()`: chosen like the national team (`WorldGenerator.select_national_team`) from the nation's players outside the national squad, best first, or the national team itself if there aren't six. The Asian Games (late September) don't overlap and keep national teams. `quick_play()` builds second teams on first use (locked, since round robins may play on threads), and the history keeps the "/B" ids, so the clash report no longer sees the VNL members in both; the Competitions page shows them as "BRA B". Tests: `tests/competition/international_circuit_test.gd`.

**Plan as written.** The Pan American Games overlap the VNL the year before an Olympics: send a second team, skip one, or move a date (the user chose a second team).

<a id="c5-1-1"></a>
### C5.1.1 · Commonwealth volleyball from 2034
*done · 2026-12-14 · decision 82*

**Summary.** Indoor volleyball is at the Commonwealth Games from 2034, every four years, and the manager hears of it on 1 January 2034.

**Landed.** `InternationalCircuit.COMMONWEALTH_VOLLEYBALL_FROM` (2034) and `_games_has_volleyball()` keep the Commonwealth Games out of `competitions_in` before then (they were in from 2026). `CareerLoop._on_day_start` sends an "international" news item on 1 January 2034. Tests: `tests/competition/championship_qualifier_test.gd` (`test_commonwealth_volleyball_from_2034`, `test_the_manager_hears_on_new_year_2034`); `international_circuit_test.gd`'s cycle and multi-sport tests look for the games in 2034.

**Plan as written.** Indoor volleyball joins the Commonwealth Games only from 2034 (today from 2026), with a message to the manager on 1 January 2034 (decision 82).

<a id="c5-6"></a>
### C5.6 · Continental championship qualifiers
*done · 2026-12-14 · decision 95*

**Summary.** Europe's championship qualifier, as EuroVolley 2026's: in August of the year before the championship, seven pools of three home and away, the winners and five best runners-up joining twelve that go straight in. Replaces C5.2's Olympic qualifiers.

**Landed.** `InternationalCircuit.CONTINENTAL_QUALIFIERS` (Europe only) puts `continental_qualifier_CEV` in odd years from 13 August (the real one ran in windows from August 2024 to 13–17 August 2025; played whole here on the last window's first day, a 5-day span in `CalendarClashes.SPANS`). Twelve go straight in (`_continental_direct()`: the previous edition's top twelve, or the best ranked in a new world); the next 21 play. `CompetitionFormat.championship_qualifier()` gives pools of three, a double round robin, the pool winners and best runners-up through (`best_count`), shrinking for a small world. The qualifier's history entry keeps `"direct"` and `"qualified"` (saved), and the championship's entrants are its host, the direct, the qualified, then the ranking to 24. Ranking weight 17.5 (`continental_qualification`, the last FIVB table with a line for it); call-ups decline at 8 % at 29, plus 3 % a year (a first guess); the news says who went through. Other confederations' championships still fill by ranking (Asia's 2026 entrants were confirmed by the AVC rather than played for). The clash report finds no national-team clash for 2027 or 2028. Results for odd years differ from before for the same seed. Tests: `tests/competition/championship_qualifier_test.gd` (calendar, format, who goes straight in, who reaches the championship, a save keeps them); `international_circuit_test.gd` (the cycle and a played run).

**Plan as written.** The user chose qualifiers for the continental championships over Olympic qualifiers (decision 95): replace C5.2's January Olympic qualifiers, keeping them and C5.4.1 present but inactive for a future qualification cycle. Players staying with their clubs is preferred.

<a id="c6"></a>
### C6 · Rankings
*done · 2026-12-02 → 2026-12-03*

**Summary.** FIVB-style national ranking; club and association coefficients for seeding. Open: C6.1.

**Landed.** Done for national teams. `simulation/competition/WorldRanking.gd`, modelled on the FIVB World Ranking: the points gap (x 8/1000) shifts a standard normal cut at -1.06, -0.394, 0, 0.394, 1.06 into the probabilities of 0-3 ... 3-0 (values -2, -1.5, -1, +1, +1.5, +2); the expected result is their weighted sum, and each team moves by (actual - expected) x match weight / 8, zero-sum. Match weights are data (friendly 10 up to Olympics 50); the constants should be checked against the current FIVB document (*since* C6.1, 2026-12-05: checked, with the 2026 weights and the winner's minimum). Club coefficients, added 2026-12-03 for C4 (`ClubCircuit`): 2 points a continental match won, 1 for each knockout match played and 2 for the title, kept per year; a club's coefficient is its points over the last five years and an association's is, per year, its clubs' points over how many it entered, summed. They decide the continental places and the seeding. The points are first guesses. Tests: `tests/competition/world_ranking_test.gd`, `tests/competition/club_circuit_test.gd`.

**Plan as written.** A national ranking points system (Elo-like or similar to the real one), plus club coefficients if needed for seeding.

<a id="c6-1"></a>
### C6.1 · Check the ranking constants against the FIVB's documents
*partial (what is left is in ROADMAP.md) · 2026-12-05*

**Summary.** Method confirmed; 2026 weights and the winner's 0.01 minimum applied. Open: C6.1 (club coefficients), C6.2.

**Landed.** Checked `WorldRanking` against the FIVB's "World Ranking: how it works" and "Volleyball World Ranking Examples", Szczecinski and Roatis's analysis of the FIVB ranking (arXiv 2408.01603, 2024) and Wikipedia's "FIVB Senior World Rankings" (citing the FIVB Board decisions of 13 April 2025 and 27 February 2026). Confirmed: Δ = 8 × gap / 1000, cut-points ±1.06, ±0.394 and 0, result values ±2, ±1.5, ±1, points = (result − expected) × weight / 8, zero-sum. Changed: the weights to those in force from 2026 (World Championship 45 → 50, continental championships 35 → 40; new `continental_event` 30 and `zonal_event` 20 for later competitions; the unused `world_cup` and `world_championship_qualification` gone), and a winner never loses points: when the formula would, the winner gains 0.01 and the loser loses 0.01 (`MIN_CHANGE`). **Not done:** the club coefficients are still first guesses (no published target to check them against), and the FIVB counts neither friendlies nor multi-sport games, which still carry weights here (C6.2). Tests: `tests/competition/world_ranking_test.gd`.

**Plan as written.** Check the ranking constants against the current FIVB document; tune the club-coefficient points (first guesses).

<a id="c6-2"></a>
### C6.2 · No ranking points for multi-sport games and friendlies
*done · 2026-12-05 · decision 55*

**Summary.** As for the FIVB (decision 55).

**Landed.** `WorldRanking.MATCH_WEIGHTS` gives `multi_sport` (the Asian and Pan American Games, which `InternationalCircuit` now enters under that kind instead of `continental_cup`) and `friendly` a weight of 0, and `apply()` leaves the points alone for a match of weight 0 (the winner's 0.01 minimum doesn't apply to a match that doesn't count). Tests: `tests/competition/world_ranking_test.gd`, `tests/competition/international_circuit_test.gd`.

**Plan as written.** The FIVB gives no ranking points for multi-sport games (Asian, Pan American) or friendlies; ours weighed them 20 and 10. Follow the FIVB? (The user chose to.)
