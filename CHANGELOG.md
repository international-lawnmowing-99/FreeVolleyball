# FreeVolleyball — Changelog

What has landed, chunk by chunk. `ROADMAP.md` holds what is still to do; this file records what
was done, why, and how it measured at the time.

## How to read this file

- **This file is the index.** One summary row per chunk, by phase; each ID links to its entry.
  Never read the entry files whole.
- **Entries live in `docs/changelog/`**, one file per phase (`phase-1-match-engine.md`, …;
  `baseline.md` for the audit before Phase 0). Each starts with a `### <ID> · <title>` heading
  under an `<a id="m2-1"></a>` anchor (the ID in lower case, dots as dashes):
  `grep -n '^### M3 ' docs/changelog/*.md`, then read from that line to the next `### `.
- **Summary lines are current; entries are history.** Numbers in an entry (calibration rates,
  timings, counts) were measured when it landed, and later chunks may have moved them. Where a
  later chunk changed something an entry describes, the entry says so (*Since:* …, "then", "since
  done in …").
- **Partial chunks** have an entry for what has landed; what is left stays in `ROADMAP.md` under the
  same ID. "Open:" in a summary line names follow-up IDs in `ROADMAP.md`.
- **Commits** for a chunk: `git log --grep='^M3'`.
- **Adding an entry** when a chunk lands: see "Landing a chunk" in `AGENTS.md`. Check the index with
  `godot --headless -s res://_newhierarchy/tools/docs/changelog_index.gd` (`-- --fix` rewrites
  the row links; it never writes a missing row).

## Summary

### Phase 0: Foundations

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [F1](docs/changelog/phase-0-foundations.md#f1) | Repo hygiene | done | 2026-11-30 | Saves and zip backups untracked, stray root files gone; saves go to `user://`. |
| [F2](docs/changelog/phase-0-foundations.md#f2) | Headless test runner | done | 2026-11-30 | `tests/run_all.gd` finds `*_test.gd`, runs files in parallel workers, never hangs, exits 0 or 1. |
| [F2.1](docs/changelog/phase-0-foundations.md#f2-1) | Quick test run | done | 2026-12-08 | `run_all.gd -- --quick` leaves out the tests files list in `SLOW_TESTS` (~27 s, the usual check before a commit); short files share a worker. |
| [F3](docs/changelog/phase-0-foundations.md#f3) | Cut the Console/UI dependency from sim data | done | 2026-11-30 | Sim data no longer touches `Console` or `PlayerChoiceState`; `AthleteGenerator(rng)`; a headless match plays to the end. |
| [F4](docs/changelog/phase-0-foundations.md#f4) | Own athlete model | done | 2026-12-03 | `AthleteData` is the sim's athlete (identity, physicals, skills, potential, hidden temperament); legacy `AthleteStats` subclasses it. |
| [F5](docs/changelog/phase-0-foundations.md#f5) | Move Enums into the sim | done | 2026-11-30 | `SimEnums` in the sim; the boundary test forbids the legacy `Enums`. |
| [F6](docs/changelog/phase-0-foundations.md#f6) | Determinism test | done | 2026-11-30 | Same seed and inputs give identical results and replay hashes (`tests/match/determinism_test.gd`). |
| [F7](docs/changelog/phase-0-foundations.md#f7) | Write down conventions | done | 2026-11-30 | `AGENTS.md` (imported by `CLAUDE.md`): sim rules, coordinates, units, style, how to run things. |
| [F8](docs/changelog/phase-0-foundations.md#f8) | Gender setting and competition rules | done | 2026-12-02 | `RulesProfile` (net, court, squad, substitutions, timeouts, match format) chosen by world gender and competition. |
| [F8.1](docs/changelog/phase-0-foundations.md#f8-1) | The rest of `RulesProfile` | done | 2026-12-10 | Timeouts, technical timeouts, the set interval and the court come from the profile: each match holds its `CourtGeometry`, and courts from 14 m x 7 m up to the standard 18 m x 9 m are playable. |
| [F9](docs/changelog/phase-0-foundations.md#f9) | One source of court geometry | done | 2026-11-30 | `CourtGeometry` with real 9 m halves is the one source of court dimensions; symmetry test. |
| [F10](docs/changelog/phase-0-foundations.md#f10) | Split the longest sim files | done | 2026-12-08 | `RallyEngine` and `CareerLoop` keep the flow and the state; static helper classes hold the rest. `career_fingerprint_probe.gd` checks career refactors. |

### Phase 1: Match engine

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [M1](docs/changelog/phase-1-match-engine.md#m1) | Rename rally roles | done | 2026-11-30 | `RallyState` says `team_with_ball` / `team_without_ball`. |
| [M1b](docs/changelog/phase-1-match-engine.md#m1b) | Remove leftovers flagged in the process flow | done | 2026-11-30 | Receiver, setter, attacker and blocker chosen by role and position; touches fly to real points. |
| [M2](docs/changelog/phase-1-match-engine.md#m2) | Dig & transition loop | done | 2026-12-01 | Rallies cycle through any number of attacks, with touch faults and a safety cap. |
| [M2b](docs/changelog/phase-1-match-engine.md#m2b) | Outcome sets from the process flow | done | 2026-12-01 | Every attempt returns the design's outcome set (`AttemptResults`) and the engine routes on it. |
| [M2c](docs/changelog/phase-1-match-engine.md#m2c) | Ball flight for serve, attack and block | done | 2026-12-01 | `BallFlight`: real trajectories for serve, attack and block; faults come from the flight; spike contact from jump physics. |
| [M2d](docs/changelog/phase-1-match-engine.md#m2d) | One first-contact action | done | 2026-12-01 | `PassAttempt` plays every first contact, its difficulty from the incoming ball; the box score still splits reception and dig. |
| [M2.1](docs/changelog/phase-1-match-engine.md#m2-1) | The failing outcome test | done | 2026-12-11 | Spike errors were rare, not broken: `outcome_sets_test` plays seeded matches until it has seen every main outcome (3 to 15), and accepts an overpass attacked or reached for too early. Open: M10b.3. |
| [M3](docs/changelog/phase-1-match-engine.md#m3) | Off-system play | done | 2026-12-03 → 2026-12-04 | Snicks, five attack types, setter dumps, overpass attacks, second-ball chase and fallback, bad-set rescue, the dog shot. Open: M3.1. |
| [M3b](docs/changelog/phase-1-match-engine.md#m3b) | Perception and the threat model | done | 2026-12-02 | `ThreatModel`: blockers judged at the block plane, noisy reads, stacking and committing; hitters aim at open space. |
| [M3c](docs/changelog/phase-1-match-engine.md#m3c) | Receiver choice per athlete | done | 2026-12-02 | `ReceiverCall`: seam calls, collisions and "both leave it" from game read (communication and familiarity neutral until A2b). |
| [M4](docs/changelog/phase-1-match-engine.md#m4) | Finish the TeamStrategy split | done | 2026-12-01 | Strategy logic split into per-skill modules with tests; `TeamStrategy` holds the manager's settings and a facade. |
| [M5](docs/changelog/phase-1-match-engine.md#m5) | Drive rallies from roles | done | 2026-12-01 → 2026-12-02 | Every rally decision reads `RoleResolver`; built-in 5-1, 6-2 and 4-2 systems (M5a–M5i, docs/role-model.md). |
| [M6](docs/changelog/phase-1-match-engine.md#m6) | Libero & rotation legality | done | 2026-12-02 | `LiberoPlan` under the full FIVB libero rules, libero exchange, overlap and back-row attack faults. |
| [M6b](docs/changelog/phase-1-match-engine.md#m6b) | Net faults (rules 10, 11, 13.3.1, 14.3, 14.6) | done | 2026-12-02 → 2026-12-04 | Net touches, centre line, reaching beyond the net, ball in the net, external space; each fault names its rule. |
| [M6c](docs/changelog/phase-1-match-engine.md#m6c) | Screening (rule 12.5) | done | 2026-12-02 | Sight-line screening turns a screened serve into a fault; validator warning, which an edited serving formation (G4.2) can now trigger. |
| [M6d](docs/changelog/phase-1-match-engine.md#m6d) | Libero-set awareness (rule 19.3.1.4) | done | 2026-12-03 | Hitters may miss a libero's front-zone finger set and commit the 19.3.1.4 fault. |
| [M7](docs/changelog/phase-1-match-engine.md#m7) | Between-rally commands | done | 2026-12-01 | `MatchCommand` queue (subs, timeouts, tactics, libero change, set lineup) under FIVB limits; AI timeouts and set reviews. |
| [M7b](docs/changelog/phase-1-match-engine.md#m7b) | DecisionProvider seam | done | 2026-12-02 | Every in-rally choice goes through a `DecisionProvider` that may answer "pending"; optional serve clock. |
| [M7c](docs/changelog/phase-1-match-engine.md#m7c) | Timeout effect model | done | 2026-12-01 | Hidden per-save timeout effect drawn at new game, applied to the next rally by rejection sampling. |
| [M7d](docs/changelog/phase-1-match-engine.md#m7d) | Forced removals, incomplete teams and default (rules 6.4, 15.7, 15.8, 17.1, 19.4) | done | 2026-12-02 | Forced-removal chain: legal sub, exceptional sub, recovery, incomplete set or match, default. |
| [M8](docs/changelog/phase-1-match-engine.md#m8) | In-match fatigue, momentum and pressure | done | 2026-12-01 | `JumpDecayModel` load and recovery, score pressure, capped momentum, AI fatigue substitutions. |
| [M9](docs/changelog/phase-1-match-engine.md#m9) | Box score & stats | done | 2026-11-30 | `MatchResult` per player and team, reconciled with the score, with per-set lines (M9.1). |
| [M9.1](docs/changelog/phase-1-match-engine.md#m9-1) | Per-set box-score lines | done | 2026-12-11 | `MatchResult.set_lines`: each set's counts, from both match models, summing to the totals; the box score has an All / Set N filter. |
| [M10](docs/changelog/phase-1-match-engine.md#m10) | Calibration harness (report only) | done | 2026-12-01 | `tools/calibration/run_calibration.gd` reports rates by strength gap. |
| [M10b](docs/changelog/phase-1-match-engine.md#m10b) | Calibration target bands | done | 2026-12-04 | `calibration_bands_test` fails outside elite men's bands; the engine is tuned to them. Open: M10b.1, M10b.2. |
| [M11](docs/changelog/phase-1-match-engine.md#m11) | Fast-sim fidelity | done | 2026-12-02 | `QuickMatchModel`: rotation-aware logistic side-out fitted to the detailed engine, about 4 ms a match. |
| [M11b](docs/changelog/phase-1-match-engine.md#m11b) | Quick-model statistics for scouting | done | 2026-12-04 | `QuickMatchStats`: per-player box scores from quick matches that reconcile with the score. |
| [M11b.1](docs/changelog/phase-1-match-engine.md#m11b-1) | Box scores for scouted national-team matches | done | 2026-12-10 | A national-team match gets a box score when a watched club (the human's or a scouted one) has a player in either squad, none otherwise (decision 71). |
| [M11b.2](docs/changelog/phase-1-match-engine.md#m11b-2) | Setting errors in quick box scores | done | 2026-12-05 | The quick story draws setting errors from the setter's rating and the ball's quality, close to the detailed engine's rates. |
| [M12](docs/changelog/phase-1-match-engine.md#m12) | Player movement: learn from the legacy code | done | 2026-12-03 | `MovementModel` shared by planner and engine; every toucher gets to the ball by their own plan (M15); planned paths in the timeline (docs/movement-review.md). |
| [M14](docs/changelog/phase-1-match-engine.md#m14) | Decoy runs, momentum and the dead ball | done | 2026-12-14 | Every hitter runs their own approach (a committed quick middle jumps as a decoy); plans carry momentum and wait for landing, in the planner and the engine's reach alike; replays show 1.5 s of dead ball. |
| [M14.1](docs/changelog/phase-1-match-engine.md#m14-1) | Lanes for the quick and the pipe | done | 2026-12-14 | The quick is hit 1 m in front of the setter's target and the pipe a lane apart; the reacting blocker shuffles to the attack, and a block is played by a blocker who reaches it. |
| [M15](docs/changelog/phase-1-match-engine.md#m15) | Movement plans that hold | done | 2026-12-20 | Players are only where their plans take them (`PlayerMotion`), the engine and the planner share one sum for who reaches a ball, `MovementCheck` raises an error when a plan isn't kept, and every rally plays in real time. Open: M15.1, M15.2. |

### Phase 2: Replay and presentation

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [R1](docs/changelog/phase-2-replay-presentation.md#r1) | Match event timeline schema | done | 2026-12-02 | `MatchTimeline` v1 of `TimelineEvent`s, hashed, covering touches and every non-touch event. |
| [R1b](docs/changelog/phase-2-replay-presentation.md#r1b) | Text replay printer | done | 2026-12-02 | `TimelineTextPrinter` and `tools/replay/print_match.gd` print a match from its timeline. |
| [R2](docs/changelog/phase-2-replay-presentation.md#r2) | 2D replay helper | done | 2026-12-03 | `TimelinePlayer2D` / `TimelineCourt2D` at real proportions: play, step, scrub, speeds; the debug scene's court since R3. |
| [R2b](docs/changelog/phase-2-replay-presentation.md#r2b) | Revisit the 2D replay player | done | 2026-12-03 | Ball drawn at its ground position; the toucher gap traced to the planner and fixed in M12. |
| [R2b.1](docs/changelog/phase-2-replay-presentation.md#r2b-1) | Team-mates on the same spot: measured | done | 2026-12-05 | `tools/replay/teammate_gaps.gd` measures it (fixed in R2b.2); a ball landing no longer puts its last sender in the other half. |
| [R2b.2](docs/changelog/phase-2-replay-presentation.md#r2b-2) | Team-mates kept apart | done | 2026-12-05 | Off-ball players keep 1 m from each team-mate's goal; replay samples with two within 0.5 m fell from 35 % to 13 %. |
| [R2c](docs/changelog/phase-2-replay-presentation.md#r2c) | Match log beside the 2D court | done | 2026-12-09 | Every intention, read, rule check, roll, ball flight and movement as collapsible lines, muted by team, phase, type, player or result. A kept match gets them back by playing its recipe again (R2c.1). |
| [R2c.1](docs/changelog/phase-2-replay-presentation.md#r2c-1) | Saved matches get their notes back | done | 2026-12-11 | A kept match carries its seed, rules, squads at the start and commands; the log plays it again on a worker thread for the choices and rolls, and refuses if any event comes out differently. |
| [R3](docs/changelog/phase-2-replay-presentation.md#r3) | Presentation adapter scaffold | done | 2026-12-02 → 2026-12-05 | `MatchPlaybackController`: pure `state_at(t)`, seeking, growing timelines; the debug scene (now `presentation/debug/`) shows rallies through it, and `CourtMiniMap` and the step-through view are gone. |
| [R6](docs/changelog/phase-2-replay-presentation.md#r6) | Live "watch" mode | done | 2026-12-03 | Live match day in the hub: rally by rally on the 2D court, between-rally calls, assistant cover; the calls in lineup, substitution and tactics panels beside the court (R6.1), the next set's six and double substitutions (R6.2). Open: R6.3. |
| [R6.1](docs/changelog/phase-2-replay-presentation.md#r6-1) | The legacy match-UI panels on the live screen | done | 2026-12-11 | Lineup (rotation spots, liberos and the swap, bench), Substitutions (who comes off and on, each pairing's legality from the match's own check, substitutions left, calls pending) and Tactics (the system, then serve, receive, set, attack and block pages of every in-match tactic) beside the live court; they only read the match and send MatchCommands. |
| [R6.2](docs/changelog/phase-2-replay-presentation.md#r6-2) | The live screen between sets, and double substitutions | done | 2026-12-12 | Between sets the Lineup panel takes the next set's six and rotation (SET_LINEUP) and the libero swap, and "Auto" pauses at a set's end; the Substitutions panel calls several pairs (a double substitution, with an optional role swap) in one command. Both are refused with the command queue's reasons. Open: R6.3. |

### Phase 3: World model

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [W1](docs/changelog/phase-3-world-model.md#w1) | Data-driven nations | done | 2026-12-02 | `Data/nations.json` (222 nations) read by `NationCatalogue`. Open: W1.2. |
| [W1.1](docs/changelog/phase-3-world-model.md#w1-1) | Nation data | done | 2026-12-08 | GDP per capita (PPP), ISO codes and a results-based volleyball culture for every nation (docs/nation-data.md). |
| [W1.3](docs/changelog/phase-3-world-model.md#w1-3) | Great Britain at the Olympics only | done | 2026-12-10 | Great Britain has no clubs, league, players or ranking; a qualified home nation puts it in the Olympics, with a squad from all four; the home nations play everything else, the European Games included (decision 68). |
| [W2](docs/changelog/phase-3-world-model.md#w2) | Talent pool model | done | 2026-12-02 | `TalentPoolModel`: pool size and mean skill from population and culture. |
| [W3](docs/changelog/phase-3-world-model.md#w3) | Clubs & leagues | done | 2026-12-02 → 2026-12-03 | `WorldGenerator` builds clubs and league pyramids at a scale (default 0.1; small nations play two-club leagues). Open: W3.1. |
| [W4](docs/changelog/phase-3-world-model.md#w4) | Initial rosters | done | 2026-12-02 | Best players to the best clubs, some abroad, the rest free agents. |
| [W4b](docs/changelog/phase-3-world-model.md#w4b) | Backer and easter-egg injection | done | 2026-12-03 | `Data/injections.json` places hand-made athletes, clubs and sponsors (Vatican Jesus, Venus Packaging). Open: W4b.2; the backers (W4b.1) are shelved. |
| [W5](docs/changelog/phase-3-world-model.md#w5) | National teams | done | 2026-12-02 | 14 nationals picked by role fit at generation; A4 reselects them every year. |

### Phase 4: Calendar and competitions

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [C1](docs/changelog/phase-4-calendar-competitions.md#c1) | Calendar core | done | 2026-12-02 | `GameDate` and `Calendar`: per-day buckets, simulation flags, stop events, `advance_until_stop()`. |
| [C2](docs/changelog/phase-4-calendar-competitions.md#c2) | Competition formats as data | done | 2026-12-02 | Points rules, standings and tie-breakers, fixtures, series, qualification and format presets as data; `CompetitionRunner`. Open: C2.2. |
| [C2.1](docs/changelog/phase-4-calendar-competitions.md#c2-1) | Knockouts keep pools apart | done | 2026-12-05 | After pools, a knockout's first round swaps lower seeds so no pair comes from one pool. |
| [C3](docs/changelog/phase-4-calendar-competitions.md#c3) | Domestic season | done | 2026-12-02 → 2026-12-03 | Leagues, cups, play-offs, promotion and relegation, played day by day on SuperLega-style dates (`LiveSeason`), the league keeping off the cup's days. |
| [C3.1](docs/changelog/phase-4-calendar-competitions.md#c3-1) | Calendar clash checks | done | 2026-12-05 | `CalendarClashes` finds clashes between the domestic, club and international calendars; with C3.2–C3.3 and C5.5 there are none. |
| [C3.2](docs/changelog/phase-4-calendar-competitions.md#c3-2) | The league pauses for the Club World Championship | done | 2026-12-05 | The championship is drawn at the season's start; nations with a club in it play no league round during it (decision 53). |
| [C3.3](docs/changelog/phase-4-calendar-competitions.md#c3-3) | Every club competition pauses its entrants' calendars | done | 2026-12-05 | All club competitions are drawn at the season's start; entrants' leagues pause for them, cups for the Club World Championship; no clashes left (decision 57). |
| [C4](docs/changelog/phase-4-calendar-competitions.md#c4) | Continental club competitions | done | 2026-12-03 | Real-world club calendar via `ClubCircuit`: Club World Championship and the CEV, AVC, CSV and CAVB competitions. |
| [C5](docs/changelog/phase-4-calendar-competitions.md#c5) | International calendar | done | 2026-12-03 → 2026-12-06 | VNL (18 teams in three weeks of pools of six, Final Eight), Olympics (LA28's route: host, continental champions of two years before, World Championship podium, ranking), World Championship, continental championships, and seven multi-sport games (Asian, Pan American, African, European, Pacific, Arab, and Commonwealth from 2034) on real dates; Europe's championship qualifier in August; squads called up for each competition, with declines; the VNL played week by week in the career; a called-up player would miss his club's matches during an event in the club season (none is, while the Olympic qualifiers are off). Open: C5.4.2. |
| [C5.1](docs/changelog/phase-4-calendar-competitions.md#c5-1) | The other multi-sport games | done | 2026-12-10 | The African, European, Pacific, Arab and (from 2034, C5.1.1) Commonwealth Games every four years, each open to its own nations (memberships, not only confederations), with no ranking points; VNL members send second teams to those that overlap the VNL. The home nations play the European and Commonwealth Games (W1.3). |
| [C5.1.1](docs/changelog/phase-4-calendar-competitions.md#c5-1-1) | Commonwealth volleyball from 2034 | done | 2026-12-14 | Indoor volleyball is at the Commonwealth Games from 2034, every four years, and the manager hears of it on 1 January 2034 (decision 82). |
| [C5.2](docs/changelog/phase-4-calendar-competitions.md#c5-2) | Continental Olympic qualifiers | done | 2026-12-10 | Kept but off since 2026-12-14 (`InternationalCircuit.olympic_qualifiers`; LA28 has no indoor Olympic qualifiers). When on: in January of an Olympic year each confederation plays an Olympic qualifier (Tokyo 2020's shapes and dates) among its best-ranked nations not already in (the host, drawn first, and the World Championship's top three); the winners take the continental places the continental champions had. The first national-team events in the club season. |
| [C5.3](docs/changelog/phase-4-calendar-competitions.md#c5-3) | The real VNL's weekly pools | done | 2026-12-10 | The VNL's preliminary round is three weeks of three pools of six on the real editions' dates, each pool hosted by a member, in one table; clash checks see its weeks and Final Eight. |
| [C5.3.1](docs/changelog/phase-4-calendar-competitions.md#c5-3-1) | The VNL played week by week | done | 2026-12-10 | In the career each VNL week and the Final Eight are played on their own days, each with a squad called up from the nation's registered list of 30; a save between weeks plays on the same. |
| [C5.4.1](docs/changelog/phase-4-calendar-competitions.md#c5-4-1) | Called-up players miss club matches | done | 2026-12-10 | A player called up for a national-team event in the club season (the January Olympic qualifiers, off since 2026-12-14, so inactive but kept) is out of his club's matches, quick and detailed, until it ends and back the day after; a club always keeps six; the news and Squad tab say who is away until when (decision 66). |
| [C5.5](docs/changelog/phase-4-calendar-competitions.md#c5-5) | Second teams at the Pan American Games | done | 2026-12-05 | VNL members send their second teams to multi-sport games that overlap the VNL (decision 54). |
| [C5.6](docs/changelog/phase-4-calendar-competitions.md#c5-6) | Continental championship qualifiers | done | 2026-12-14 | Europe's championship qualifier, as EuroVolley 2026's: in August of the year before, seven pools of three home and away, the winners and five best runners-up joining twelve that go straight in. Replaces C5.2's Olympic qualifiers (decision 95). Other confederations still fill by ranking. |
| [C6](docs/changelog/phase-4-calendar-competitions.md#c6) | Rankings | done | 2026-12-02 → 2026-12-03 | FIVB-style national ranking; club and association coefficients for seeding. Open: C6.1. |
| [C6.1](docs/changelog/phase-4-calendar-competitions.md#c6-1) | Ranking constants checked against the FIVB | partial | 2026-12-05 | Method confirmed; 2026 weights and the winner's 0.01 minimum applied. Open: C6.1 (club coefficients). |
| [C6.2](docs/changelog/phase-4-calendar-competitions.md#c6-2) | No ranking points for multi-sport games and friendlies | done | 2026-12-05 | As for the FIVB (decision 55). |

### Phase 5: Athlete lifecycle

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [A1](docs/changelog/phase-5-athlete-lifecycle.md#a1) | Ageing & potential | done | 2026-12-03 | `AgeingModel`: decline (and, outside a career, yearly growth to potential; A2's weekly training grows careers); game read follows training age and never declines. Teenage growth and late bloomers came with A1.1. |
| [A1.1](docs/changelog/phase-5-athlete-lifecycle.md#a1-1) | Teenage growth & late bloomers | done | 2026-12-10 | Teenagers grow to an adult height fixed at birth (reaches with them) until 19; about 6–7 % of a cohort bloom late, their potential rising. Open: A1.2. |
| [A4](docs/changelog/phase-5-athlete-lifecycle.md#a4) | Youth intake & retirement | done | 2026-12-03 | `AthleteLifecycle.run_year`: ageing, retirement, academy intake, squad refills, national-team reselection; population stable over 20 years. |
| [A2](docs/changelog/phase-5-athlete-lifecycle.md#a2) | Training | partial | 2026-12-12 | Sim side (decision 84): plans per club and player (`TrainingPlanCommand`), weekly growth from training and game time replacing A1's yearly growth in a career, atrophy after a year of neglect, a physical peak with noise. Open: the training UI, the neglect definition, familiarity (A2b). |
| [A3](docs/changelog/phase-5-athlete-lifecycle.md#a3) | Form and injuries | partial | 2026-12-12 | Brittleness (visible, aged at the year end at a hidden rate, raised by major injuries and recent load); a roll per training session (five a week until A2); injured players miss matches in both engines and are back on the day; lasting damage; squad tab, news and a year-end summary. Open: form (Q10). Niggles: A3.1. |
| [A3b](docs/changelog/phase-5-athlete-lifecycle.md#a3b) | In-match injuries | done | 2026-12-12 | A roll per athlete on court per point on the match's own generator, more of it on net landings and dives (total unchanged, 4.45 per 1,000 player hours at brittleness 50); a serious injury stops the rally, which is replayed, and forces the player off through M7d's chain; the quick model rolls once a match per player; injuries carry into the career. Open: A3b.1 (recent load in detailed matches). |
| [A3.1](docs/changelog/phase-5-athlete-lifecycle.md#a3-1) | Niggles | done | 2026-12-12 | A 1–2 day injury is a niggle he plays on with (decision 81): lower jump and speed in matches (on the match's copies), 1.5 times the brittleness, longer for each match played, escalating to an injury on a further knock; AI clubs rest a niggled starter by E5's rest rule (more readily when the match matters less), AI coaches leave out a worsened one between sets; squad tab and news. |

### Phase 6: Economy and AI clubs

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [E1](docs/changelog/phase-6-economy-ai-clubs.md#e1) | Contracts & free agency | partial | 2026-12-04 | Wages and contract ends; AI clubs renew what they can afford; the human renews or releases in the Squad tab. |
| [E2](docs/changelog/phase-6-economy-ai-clubs.md#e2) | Transfers | partial | 2026-12-04 → 2026-12-06 | Transfers tab (sign, bid, loan), AI transfers in the summer and the winter windows, per-league transfer windows with Italy's late registrations and extra registration, AI bids, loan requests and loan offers, AI loans, options to buy. |
| [E3](docs/changelog/phase-6-economy-ai-clubs.md#e3) | Finances | partial | 2026-12-04 → 2026-12-12 | Every balance change is a ledger entry with a reason; stadiums and gate takings, sponsors with clauses (Venus Packaging), coach wages and overheads; seat upgrades as a command; the hub shows the season by reason. |
| [E4](docs/changelog/phase-6-economy-ai-clubs.md#e4) | Managers as entities | partial | 2026-12-03 | `ManagerData` for every club and national team: preferences, standing orders, career history; teams play their manager's way. |
| [E5](docs/changelog/phase-6-economy-ai-clubs.md#e5) | AI manager decisions | partial | 2026-12-03 → 2026-12-12 | AI managers pick the system that fits; youth_vs_stars and contract_style steer signings, renewals and lineups; no cap on a club's summer buys (youth-minded clubs end up younger, star-minded slightly stronger); season goals from squad, last season, reputation and the manager's ambition, weighed per club, judge the manager; rest rotation: before a match AI managers rest tired and niggled starters by their rest policy and how much the match matters (A3.2 folded in). Open: match preparation and season planning (ROADMAP). |
| [E6](docs/changelog/phase-6-economy-ai-clubs.md#e6) | Manager job market | partial | 2026-12-04 | Boards judge their manager against the season's goal (E5) and sack; offers to a sacked or rising human; out-of-work AI managers rehired. |

### Phase 7: Manager game loop and UI

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [G0](docs/changelog/phase-7-game-loop-ui.md#g0) | Main menu & game modes | done | 2026-12-03 → 2026-12-05 | Settings with autosave; the Antarctica fix; the one-off game and the tournament mode (presets, custom formats, a team from a save). |
| [G1](docs/changelog/phase-7-game-loop-ui.md#g1) | Career start | partial | 2026-12-12 | `GameMain`: title screen, new career (gender, world size, seed, nation, club, difficulty), a start page with the stadium, budget and board goal, saves under `user://saves/`. Open: national-team modes, the first budget split. |
| [G2](docs/changelog/phase-7-game-loop-ui.md#g2) | Management hub | done | 2026-12-03 → 2026-12-04 | `CareerLoop` (calendar, inbox, continue to the next stop) and the hub; parallel rounds and a faster year end. |
| [G3](docs/changelog/phase-7-game-loop-ui.md#g3) | Squad & player screens | done | 2026-12-03 → 2026-12-04 | Squad list, profiles with six years of ratings, scouting with fog of war (`Scouting`, `athlete_view`). |
| [G4](docs/changelog/phase-7-game-loop-ui.md#g4) | Tactics | done | 2026-12-03 → 2026-12-06 | Per-manager playbooks of systems, the legacy editor in a career mode, a system per match, a system per opponent as a standing order (G4.3), kept by AI managers too (G4.4); serve and receive editors on the live screen; serving formations and the setter target edited in the system editor (G4.2). Open: G4.2.1, G4.5. |
| [G4.2](docs/changelog/phase-7-game-loop-ui.md#g4-2) | Serving formations and the setter target in systems | done | 2026-12-11 | The system editor's Positions tab moves the serving team's players at the serve (per rotation, kept in rotation order) and the setter target, each change a checked `SystemPositionEdit`; saved with the system and played in the rally, so a formation that screens draws M6c's warning and its fault. Open: G4.2.1. |
| [G4.3](docs/changelog/phase-7-game-loop-ui.md#g4-3) | A system per opponent, kept as standing orders | done | 2026-12-10 | The manager keeps a system for any opponent club (`opponent_system` command, stored in `standing_orders` on the manager); it is set up when that opponent's match day comes, unless the match plan picks another. AI managers keep them too (G4.4). |
| [G4.4](docs/changelog/phase-7-game-loop-ui.md#g4-4) | AI managers keep a system per opponent | done | 2026-12-11 | Before each season an AI club manager keeps the 6-2 against league opponents whose block is clearly better than their attack (a 6-2 manager the 5-1 against a clearly weaker block), if the squad can play it, in the same standing order as a human's; detailed matches set the AI side up with it on a match-only copy of the team. Open: G4.5. |
| [G5](docs/changelog/phase-7-game-loop-ui.md#g5) | Match day | done | 2026-12-03 | Lineup and match plan, watch in 2D with the box score, quick or instant result. |
| [G6](docs/changelog/phase-7-game-loop-ui.md#g6) | Competition & world browsing | done | 2026-12-03 → 2026-12-06 | Tables, fixtures, drawn brackets, world ranking, club and international competitions and champions for any nation and club. |
| [G6.1](docs/changelog/phase-7-game-loop-ui.md#g6-1) | Club and international tables and brackets | partial | 2026-12-05 | Every club and national-team competition keeps its tables and bracket, shown on a Competitions page. Open: G6.1 (a drawn bracket). |

### Phase 8: Persistence, performance, polish

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [P1](docs/changelog/phase-8-persistence-polish.md#p1) | Save/load | done | 2026-12-03 → 2026-12-04 | Versioned world saves, career saves with the calendar, mid-match saves, autosave. Open: P1.1. |
| [P1.1](docs/changelog/phase-8-persistence-polish.md#p1-1) | Replay storage policy | done | 2026-12-05 | The career keeps the human clubs' own match timelines in the save; others are regenerated (decision 56). |
| [P2](docs/changelog/phase-8-persistence-polish.md#p2) | Performance | partial | 2026-12-02 → 2026-12-11 | Background mode, shared snapshots, behaviour cache (kept across rallies since 2026-12-10, through timeouts too, with kept role answers and defensive plans since 2026-12-11), typed movement-planner state, cheaper setter, condition and planner lookups, cheaper movement planning, set assessment and decision point, parallel rounds and tests; the career plays ahead while the manager reads (a match day within 1 s only after a while on the hub, on 2 cores). |
| [P4.1](docs/changelog/phase-8-persistence-polish.md#p4-1) | Archive the dead legacy files | done | 2026-12-05 | Six dead legacy scripts archived and detached from their scenes; two the legacy match still writes wait for R7, and `GlobalVariables.gd` for P4. |
| [P4.2](docs/changelog/phase-8-persistence-polish.md#p4-2) | Fill or archive the stub flow stages | done | 2026-12-05 | The seven stub stages and `TeamSeasonPlan` are gone, their TODOs on A2, A3, E1, E2, E3 and E5; `SimulationDirector` only starts the world. |
| [P6](docs/changelog/phase-8-persistence-polish.md#p6) | Temperament and sanctions (rules 16, 21) | done | 2026-12-03 → 2026-12-04 | FIVB sanction scale for players, bench and coaches, delays, the stuffed-repeatedly trigger; a disqualified athlete misses his club's next match of the competition (P6.1). |
| [P6.1](docs/changelog/phase-8-persistence-polish.md#p6-1) | Suspensions after a disqualification | done | 2026-12-10 | A player disqualified in a detailed match misses his club's next match of the same competition (`Suspensions.gd`, `TeamData.unavailable`); saved, news, lapses at the season's end. Open: P6.2. |
| [P6.2](docs/changelog/phase-8-persistence-polish.md#p6-2) | Suspensions, more | partial | 2026-12-11 | Suspended players are marked on the squad screen (⊘, matches left and why), in the pre-match lineup's choices (refused with the reason) and named as missing on the live lineup panel, whose bench cards say why a player is out. Open: P6.2 (carrying over, longer bans, coaches; questions for the user). |
| [U0](docs/changelog/phase-8-persistence-polish.md#u0) | Resizable window, scaling and layout classes | done | 2026-12-15 | UI scale (no stretch since U0.1) and text size settings, `UiLayout` classes and signal; the main screens hold at 1280×800, 1920×1080, 2560×1080 and 844×390 (layout test); screenshot tools take `--size=WxH`. |
| [U0.1](docs/changelog/phase-8-persistence-polish.md#u0-1) | Scale by the UI scale alone | done | 2026-12-15 | Stretch `disabled`; the UI scale (default: the platform's display scale) sets `content_scale_factor`, so 1080p at 100 % is Wide and 844×390 Medium; screens scroll in a frame when the window is smaller; the debug harness and legacy scene stretch to their 1920×1080 base. |
| [U1](docs/changelog/phase-8-persistence-polish.md#u1) | Theme from tokens, fonts, icons, formats and strings | done | 2026-12-15 | One generated theme from ui-design §7's tokens (Inter, Saira since U10, type variations, text size applied at runtime); `Icons`, `Fmt`, `tr()` with a strings table; overrides outside `presentation/ui/` frozen (124 → 8 calls), token contrast tested. Open: U1.1. |
| [U2](docs/changelog/phase-8-persistence-polish.md#u2) | Core components and the gallery | done | 2026-12-15 | Button kinds, DataTable, status badges, player chip and card, sheet, dialog, toast, empty states and rating bars in `presentation/ui/`, all states in `tools/ui/gallery.gd`; Squad and Competitions use DataTable, legality and status are a badge and a word. Open: U2.1, U2.2. |
| [U3](docs/changelog/phase-8-persistence-polish.md#u3) | The office shell, Home and the inbox | done | 2026-12-15 | Rail, top bar and a bottom bar whose primary action says what it does (Continue to a day, Go to the match, N items need you; Ctrl+Enter); Home with the next match, needs you, the league around the club, form, availability, money and board; decisions answered and news archived from the inbox; names link to Squad, Transfers or Competitions. Open: U3.1, U3.2. |
| [U4](docs/changelog/phase-8-persistence-polish.md#u4) | Match day as a full-screen mode | done | 2026-12-15 | The match day hides the office: scorebug, plain-words ticker, decision rail lit between rallies with queued calls as chips, transport (1×/2×/4×, skip, replay, auto, Finish with a confirmation), keys; pre-match, set break and full time with what it means; one score source; engine detail under "Show debug info"; reduced motion. One-off and tournament use the same frame. Open: U4.1, U4.2, U4.3. |
| [U7](docs/changelog/phase-8-persistence-polish.md#u7) | Club identity in the world data | done | 2026-12-17 | Every club has generated colours, a crest recipe and home, away and libero kits (own RNG per nation, saved with the world, old saves get them on load); `ClubTokens` (primary, secondary, deep, glow; match colours with the away side on its secondary under CIEDE2000 20, colour-vision aware); `ClubCrest` drawn as vectors at 16–160 px; the live court, scorebug (with crests) and log in club colours. Open: U7.1, U7.2, U7.3. |
| [U12](docs/changelog/phase-8-persistence-polish.md#u12) | The broadcast package and the broadcast court | partial | 2026-12-17 | The live court is drawn from a fixed broadcast camera behind one end line (net at the rule height, players as floor mark, column and numbered disc, blockers in the air, the flight in perspective); the point-by-point chart with rally and run chips on the rail; set-point and match-point tags on the slant; the point graphic between rallies with the same words in the ticker; all from the moment played back. Open: the rest of U12. |
| [U10](docs/changelog/phase-8-persistence-polish.md#u10) | The visual language of decision 97 ("Night court") | partial | 2026-12-17 | Ink-blue tokens and `surface.sunken`; Saira (width 75) for Display XL, Display, Title and Section label in capitals; the slant, club gradients, the mesh and light from one shader, the one large shadow, all asked of `UiKit`; the wordmark; the title screen (key-art light, Continue hero tile, mode tiles, ambient light); Home's club band, split poster, section labels, the club's row with a *You* tag and the squad strip with display figures; staggered entrances and the slant wipe. Club colours are a fallback until U7. Open: the rest of U10 (ROADMAP). |

### Phase 9: Multiplayer

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| [N0](docs/changelog/phase-9-multiplayer.md#n0) | Command journal replay test (can be done any time) | done | 2026-12-02 | A match rebuilds from seed and command journal to the same hash. |
| [N1](docs/changelog/phase-9-multiplayer.md#n1) | Dedicated server shell | done | 2026-12-03 | Rooms, loopback clients, a server-owned `MatchSimulation`; runs from the project or as an exported server (N1.1). |
| [N1.1](docs/changelog/phase-9-multiplayer.md#n1-1) | Server export | done | 2026-12-08 | `ServerMain.tscn` is the main scene of a dedicated-server export, which takes the same arguments as `server_main.gd`; the small export is N1.2. |
| [N1.2](docs/changelog/phase-9-multiplayer.md#n1-2) | A smaller server build | done | 2026-12-11 | `tools/server/build_server.sh` exports only the files the server reaches (`ServerFiles`): a 1.7 MB pack with no models, textures or fonts that plays seed 7 as the project does. Open: N1.3 (the binary with export templates). |
| [N2](docs/changelog/phase-9-multiplayer.md#n2) | Protocol & transport | done | 2026-12-03 | WebSocket server on localhost: sessions, reconnect and resume, size and rate limits; TLS, session expiry and the protocol document came with N2.1. |
| [N2.1](docs/changelog/phase-9-multiplayer.md#n2-1) | Server hardening | done | 2026-12-11 | Sessions expire after 24 h disconnected; docs/protocol.md documents every message; the server serves `wss://` with `--tls-cert=`/`--tls-key=`, or sits behind a reverse proxy (documented). |
| [N3](docs/changelog/phase-9-multiplayer.md#n3) | Accounts | done | 2026-12-03 | Accounts with PBKDF2 passwords, expiring tokens, mute and block lists. |
| [N4](docs/changelog/phase-9-multiplayer.md#n4) | Head-to-head match, full speed | done | 2026-12-03 → 2026-12-11 | Lobby with invite codes, ranked results to the ladder, the between-rally decision clock; the game's client (title screen → Head-to-head): connect, account, make or join a match by code, the streamed match on the 2D court with the clock and calls, the result screen with the box score. Open: N4.1, N4.2. |
| [N7](docs/changelog/phase-9-multiplayer.md#n7) | Points-budget teams | done | 2026-12-03 | One public price function; the server re-prices uploaded squads. Open: N7.1. |
| [N8](docs/changelog/phase-9-multiplayer.md#n8) | Ranked ladder | done | 2026-12-03 | Glicko-2 ratings, matchmaking, ranked rules, leaderboard; the rating period's length is a server setting (N8.1); the dedicated server saves it (N8.2). |
| [N8.1](docs/changelog/phase-9-multiplayer.md#n8-1) | Rating period length | done | 2026-12-11 | `--rating-period-days=`/`--rating-period-hours=` time the ladder's periods on the server's clock; by default they close by hand, as before. The official global ladder is N13's. |
| [N8.2](docs/changelog/phase-9-multiplayer.md#n8-2) | Server data | done | 2026-12-11 | The dedicated server loads and saves its accounts, ladder and moderation in `--data-dir=` (default `user://server/`), atomically, on a running-time clock that carries over restarts; a damaged file stops it instead of being overwritten. |
| [N14](docs/changelog/phase-9-multiplayer.md#n14) | Chat & moderation | done | 2026-12-03 | Preset phrases, optional free text, mute and block, reports, kick and ban; lobby chat, the word filter and report tools came with N14.1. |
| [N14.1](docs/changelog/phase-9-multiplayer.md#n14-1) | Lobby chat, word filter, report tools | done | 2026-12-11 | Lobby chat under the rooms' rules plus a flood limit; an optional word list masks free text and refuses names; admins list, read (with the chat lines around it) and resolve or dismiss reports, saved in moderation.json. |
