# FreeVolleyball — Changelog

What has landed, chunk by chunk. `ROADMAP.md` holds what is still to do; this file records what
was done, why, and how it measured at the time.

## How to read this file

- **Read the summary, not the whole file.** The summary has one line per chunk and ends at the
  `## Entries` heading: `sed -n '1,/^## Entries/p' CHANGELOG.md`.
- **Then read only the entry you need.** Each entry starts with a `### <ID> · <title>` heading:
  `grep -n '^### M3 ' CHANGELOG.md`, then read from that line to the next `### `.
- **Summary lines are current; entries are history.** Numbers in an entry (calibration rates,
  timings, counts) were measured when it landed, and later chunks may have moved them. Where a
  later chunk changed something an entry describes, the entry says so (*Since:* …, "then", "since
  done in …").
- **Partial chunks** have an entry for what has landed; what is left stays in `ROADMAP.md` under the
  same ID. "Open:" in a summary line names follow-up IDs in `ROADMAP.md`.
- **Commits** for a chunk: `git log --grep='^M3'`.
- **Adding an entry** when a chunk lands: see "Landing a chunk" in `AGENTS.md`.

## Summary

### Phase 0: Foundations

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| F1 | Repo hygiene | done | 2026-11-30 | Saves and zip backups untracked, stray root files gone; saves go to `user://`. |
| F2 | Headless test runner | done | 2026-11-30 | `tests/run_all.gd` finds `*_test.gd`, runs files in parallel workers, never hangs, exits 0 or 1. |
| F2.1 | Quick test run | done | 2026-12-08 | `run_all.gd -- --quick` leaves out the tests files list in `SLOW_TESTS` (~27 s, the usual check before a commit); short files share a worker. |
| F3 | Cut the Console/UI dependency from sim data | done | 2026-11-30 | Sim data no longer touches `Console` or `PlayerChoiceState`; `AthleteGenerator(rng)`; a headless match plays to the end. |
| F4 | Own athlete model | done | 2026-12-03 | `AthleteData` is the sim's athlete (identity, physicals, skills, potential, hidden temperament); legacy `AthleteStats` subclasses it. |
| F5 | Move Enums into the sim | done | 2026-11-30 | `SimEnums` in the sim; the boundary test forbids the legacy `Enums`. |
| F6 | Determinism test | done | 2026-11-30 | Same seed and inputs give identical results and replay hashes (`tests/match/determinism_test.gd`). |
| F7 | Write down conventions | done | 2026-11-30 | `AGENTS.md` (imported by `CLAUDE.md`): sim rules, coordinates, units, style, how to run things. |
| F8 | Gender setting and competition rules | done | 2026-12-02 | `RulesProfile` (net, court, squad, substitutions, timeouts, match format) chosen by world gender and competition. |
| F8.1 | The rest of `RulesProfile` | done | 2026-12-10 | Timeouts, technical timeouts, the set interval and the court come from the profile: each match holds its `CourtGeometry`, and courts from 14 m x 7 m up to the standard 18 m x 9 m are playable. |
| F9 | One source of court geometry | done | 2026-11-30 | `CourtGeometry` with real 9 m halves is the one source of court dimensions; symmetry test. |
| F10 | Split the longest sim files | done | 2026-12-08 | `RallyEngine` and `CareerLoop` keep the flow and the state; static helper classes hold the rest. `career_fingerprint_probe.gd` checks career refactors. |

### Phase 1: Match engine

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| M1 | Rename rally roles | done | 2026-11-30 | `RallyState` says `team_with_ball` / `team_without_ball`. |
| M1b | Remove leftovers flagged in the process flow | done | 2026-11-30 | Receiver, setter, attacker and blocker chosen by role and position; touches fly to real points. |
| M2 | Dig & transition loop | done | 2026-12-01 | Rallies cycle through any number of attacks, with touch faults and a safety cap. |
| M2b | Outcome sets from the process flow | done | 2026-12-01 | Every attempt returns the design's outcome set (`AttemptResults`) and the engine routes on it. |
| M2c | Ball flight for serve, attack and block | done | 2026-12-01 | `BallFlight`: real trajectories for serve, attack and block; faults come from the flight; spike contact from jump physics. |
| M2d | One first-contact action | done | 2026-12-01 | `PassAttempt` plays every first contact, its difficulty from the incoming ball; the box score still splits reception and dig. |
| M2.1 | The failing outcome test | done | 2026-12-11 | Spike errors were rare, not broken: `outcome_sets_test` plays seeded matches until it has seen every main outcome (3 to 15), and accepts an overpass attacked or reached for too early. Open: M10b.3. |
| M3 | Off-system play | done | 2026-12-03 → 2026-12-04 | Snicks, five attack types, setter dumps, overpass attacks, second-ball chase and fallback, bad-set rescue, the dog shot. Open: M3.1. |
| M3b | Perception and the threat model | done | 2026-12-02 | `ThreatModel`: blockers judged at the block plane, noisy reads, stacking and committing; hitters aim at open space. |
| M3c | Receiver choice per athlete | done | 2026-12-02 | `ReceiverCall`: seam calls, collisions and "both leave it" from game read (communication and familiarity neutral until A2b). |
| M4 | Finish the TeamStrategy split | done | 2026-12-01 | Strategy logic split into per-skill modules with tests; `TeamStrategy` holds the manager's settings and a facade. |
| M5 | Drive rallies from roles | done | 2026-12-01 → 2026-12-02 | Every rally decision reads `RoleResolver`; built-in 5-1, 6-2 and 4-2 systems (M5a–M5i, docs/role-model.md). |
| M6 | Libero & rotation legality | done | 2026-12-02 | `LiberoPlan` under the full FIVB libero rules, libero exchange, overlap and back-row attack faults. |
| M6b | Net faults (rules 10, 11, 13.3.1, 14.3, 14.6) | done | 2026-12-02 → 2026-12-04 | Net touches, centre line, reaching beyond the net, ball in the net, external space; each fault names its rule. |
| M6c | Screening (rule 12.5) | done | 2026-12-02 | Sight-line screening turns a screened serve into a fault; validator warning (nothing can trigger it until G4.2). |
| M6d | Libero-set awareness (rule 19.3.1.4) | done | 2026-12-03 | Hitters may miss a libero's front-zone finger set and commit the 19.3.1.4 fault. |
| M7 | Between-rally commands | done | 2026-12-01 | `MatchCommand` queue (subs, timeouts, tactics, libero change, set lineup) under FIVB limits; AI timeouts and set reviews. |
| M7b | DecisionProvider seam | done | 2026-12-02 | Every in-rally choice goes through a `DecisionProvider` that may answer "pending"; optional serve clock. |
| M7c | Timeout effect model | done | 2026-12-01 | Hidden per-save timeout effect drawn at new game, applied to the next rally by rejection sampling. |
| M7d | Forced removals, incomplete teams and default (rules 6.4, 15.7, 15.8, 17.1, 19.4) | done | 2026-12-02 | Forced-removal chain: legal sub, exceptional sub, recovery, incomplete set or match, default. |
| M8 | In-match fatigue, momentum and pressure | done | 2026-12-01 | `JumpDecayModel` load and recovery, score pressure, capped momentum, AI fatigue substitutions. |
| M9 | Box score & stats | done | 2026-11-30 | `MatchResult` per player and team, reconciled with the score. Open: M9.1. |
| M10 | Calibration harness (report only) | done | 2026-12-01 | `tools/calibration/run_calibration.gd` reports rates by strength gap. |
| M10b | Calibration target bands | done | 2026-12-04 | `calibration_bands_test` fails outside elite men's bands; the engine is tuned to them. Open: M10b.1, M10b.2. |
| M11 | Fast-sim fidelity | done | 2026-12-02 | `QuickMatchModel`: rotation-aware logistic side-out fitted to the detailed engine, about 4 ms a match. |
| M11b | Quick-model statistics for scouting | done | 2026-12-04 | `QuickMatchStats`: per-player box scores from quick matches that reconcile with the score. |
| M11b.1 | Box scores for scouted national-team matches | done | 2026-12-10 | A national-team match gets a box score when a watched club (the human's or a scouted one) has a player in either squad, none otherwise (decision 71). |
| M11b.2 | Setting errors in quick box scores | done | 2026-12-05 | The quick story draws setting errors from the setter's rating and the ball's quality, close to the detailed engine's rates. |
| M12 | Player movement: learn from the legacy code | done | 2026-12-03 | `MovementModel` shared by planner and engine; every toucher is at the ball; planned paths in the timeline (docs/movement-review.md). |

### Phase 2: Replay and presentation

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| R1 | Match event timeline schema | done | 2026-12-02 | `MatchTimeline` v1 of `TimelineEvent`s, hashed, covering touches and every non-touch event. |
| R1b | Text replay printer | done | 2026-12-02 | `TimelineTextPrinter` and `tools/replay/print_match.gd` print a match from its timeline. |
| R2 | 2D replay helper | done | 2026-12-03 | `TimelinePlayer2D` / `TimelineCourt2D` at real proportions: play, step, scrub, speeds; the debug scene's court since R3. |
| R2b | Revisit the 2D replay player | done | 2026-12-03 | Ball drawn at its ground position; the toucher gap traced to the planner and fixed in M12. |
| R2b.1 | Team-mates on the same spot: measured | done | 2026-12-05 | `tools/replay/teammate_gaps.gd` measures it (fixed in R2b.2); a ball landing no longer puts its last sender in the other half. |
| R2b.2 | Team-mates kept apart | done | 2026-12-05 | Off-ball players keep 1 m from each team-mate's goal; replay samples with two within 0.5 m fell from 35 % to 13 %. |
| R2c | Match log beside the 2D court | done | 2026-12-09 | Every intention, read, rule check, roll, ball flight and movement as collapsible lines, muted by team, phase, type, player or result. Matches loaded from a save lack the choices and rolls. |
| R3 | Presentation adapter scaffold | done | 2026-12-02 → 2026-12-05 | `MatchPlaybackController`: pure `state_at(t)`, seeking, growing timelines; the debug scene (now `presentation/debug/`) shows rallies through it, and `CourtMiniMap` and the step-through view are gone. |
| R6 | Live "watch" mode | done | 2026-12-03 | Live match day in the hub: rally by rally on the 2D court, between-rally calls, assistant cover. Open: R6.1. |

### Phase 3: World model

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| W1 | Data-driven nations | done | 2026-12-02 | `Data/nations.json` (222 nations) read by `NationCatalogue`. Open: W1.2. |
| W1.1 | Nation data | done | 2026-12-08 | GDP per capita (PPP), ISO codes and a results-based volleyball culture for every nation (docs/nation-data.md). |
| W1.3 | Great Britain at the Olympics only | done | 2026-12-10 | Great Britain has no clubs, league, players or ranking; a qualified home nation puts it in the Olympics, with a squad from all four; the home nations play everything else, the European Games included (decision 68). |
| W2 | Talent pool model | done | 2026-12-02 | `TalentPoolModel`: pool size and mean skill from population and culture. |
| W3 | Clubs & leagues | done | 2026-12-02 → 2026-12-03 | `WorldGenerator` builds clubs and league pyramids at a scale (default 0.1; small nations play two-club leagues). Open: W3.1. |
| W4 | Initial rosters | done | 2026-12-02 | Best players to the best clubs, some abroad, the rest free agents. |
| W4b | Backer and easter-egg injection | done | 2026-12-03 | `Data/injections.json` places hand-made athletes, clubs and sponsors (Vatican Jesus, Venus Packaging). Open: W4b.2; the backers (W4b.1) are shelved. |
| W5 | National teams | done | 2026-12-02 | 14 nationals picked by role fit at generation; A4 reselects them every year. |

### Phase 4: Calendar and competitions

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| C1 | Calendar core | done | 2026-12-02 | `GameDate` and `Calendar`: per-day buckets, simulation flags, stop events, `advance_until_stop()`. |
| C2 | Competition formats as data | done | 2026-12-02 | Points rules, standings and tie-breakers, fixtures, series, qualification and format presets as data; `CompetitionRunner`. Open: C2.2. |
| C2.1 | Knockouts keep pools apart | done | 2026-12-05 | After pools, a knockout's first round swaps lower seeds so no pair comes from one pool. |
| C3 | Domestic season | done | 2026-12-02 → 2026-12-03 | Leagues, cups, play-offs, promotion and relegation, played day by day on SuperLega-style dates (`LiveSeason`), the league keeping off the cup's days. |
| C3.1 | Calendar clash checks | done | 2026-12-05 | `CalendarClashes` finds clashes between the domestic, club and international calendars; with C3.2–C3.3 and C5.5 there are none. |
| C3.2 | The league pauses for the Club World Championship | done | 2026-12-05 | The championship is drawn at the season's start; nations with a club in it play no league round during it (decision 53). |
| C3.3 | Every club competition pauses its entrants' calendars | done | 2026-12-05 | All club competitions are drawn at the season's start; entrants' leagues pause for them, cups for the Club World Championship; no clashes left (decision 57). |
| C4 | Continental club competitions | done | 2026-12-03 | Real-world club calendar via `ClubCircuit`: Club World Championship and the CEV, AVC, CSV and CAVB competitions. |
| C5 | International calendar | done | 2026-12-03 → 2026-12-06 | VNL (18 teams in three weeks of pools of six, Final Eight), Olympics (its continental places from January's Olympic qualifiers), World Championship, continental championships, and seven multi-sport games (Asian, Pan American, African, European, Pacific, Arab and Commonwealth Games) on real dates; squads called up for each competition, with declines; the VNL played week by week in the career; a called-up player misses his club's matches during an event in the club season. Open: C5.4.2. |
| C5.1 | The other multi-sport games | done | 2026-12-10 | The African, European, Pacific, Arab and Commonwealth Games every four years, each open to its own nations (memberships, not only confederations), with no ranking points; VNL members send second teams to those that overlap the VNL. The home nations play the European and Commonwealth Games (W1.3). |
| C5.2 | Continental Olympic qualifiers | done | 2026-12-10 | In January of an Olympic year each confederation plays an Olympic qualifier (Tokyo 2020's shapes and dates) among its best-ranked nations not already in (the host, drawn first, and the World Championship's top three); the winners take the continental places the continental champions had. The first national-team events in the club season. |
| C5.3 | The real VNL's weekly pools | done | 2026-12-10 | The VNL's preliminary round is three weeks of three pools of six on the real editions' dates, each pool hosted by a member, in one table; clash checks see its weeks and Final Eight. |
| C5.3.1 | The VNL played week by week | done | 2026-12-10 | In the career each VNL week and the Final Eight are played on their own days, each with a squad called up from the nation's registered list of 30; a save between weeks plays on the same. |
| C5.4.1 | Called-up players miss club matches | done | 2026-12-10 | A player called up for a national-team event in the club season (the January Olympic qualifiers) is out of his club's matches, quick and detailed, until it ends and back the day after; a club always keeps six; the news and Squad tab say who is away until when (decision 66). |
| C5.5 | Second teams at the Pan American Games | done | 2026-12-05 | VNL members send their second teams to multi-sport games that overlap the VNL (decision 54). |
| C6 | Rankings | done | 2026-12-02 → 2026-12-03 | FIVB-style national ranking; club and association coefficients for seeding. Open: C6.1. |
| C6.1 | Ranking constants checked against the FIVB | partial | 2026-12-05 | Method confirmed; 2026 weights and the winner's 0.01 minimum applied. Open: C6.1 (club coefficients). |
| C6.2 | No ranking points for multi-sport games and friendlies | done | 2026-12-05 | As for the FIVB (decision 55). |

### Phase 5: Athlete lifecycle

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| A1 | Ageing & potential | done | 2026-12-03 | `AgeingModel`: yearly growth to potential and decline; game read follows training age and never declines. Teenage growth and late bloomers came with A1.1. |
| A1.1 | Teenage growth & late bloomers | done | 2026-12-10 | Teenagers grow to an adult height fixed at birth (reaches with them) until 19; about 6–7 % of a cohort bloom late, their potential rising. Open: A1.2. |
| A4 | Youth intake & retirement | done | 2026-12-03 | `AthleteLifecycle.run_year`: ageing, retirement, academy intake, squad refills, national-team reselection; population stable over 20 years. |

### Phase 6: Economy and AI clubs

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| E1 | Contracts & free agency | partial | 2026-12-04 | Wages and contract ends; AI clubs renew what they can afford; the human renews or releases in the Squad tab. |
| E2 | Transfers | partial | 2026-12-04 → 2026-12-06 | Transfers tab (sign, bid, loan), AI transfers in the summer and the winter windows, per-league transfer windows with Italy's late registrations and extra registration, AI bids, loan requests and loan offers, AI loans, options to buy. |
| E3 | Finances | partial | 2026-12-04 | Club balances: budget and league prize money in, wages out; fees move between clubs. |
| E4 | Managers as entities | partial | 2026-12-03 | `ManagerData` for every club and national team: preferences, standing orders, career history; teams play their manager's way. |
| E5 | AI manager decisions | partial | 2026-12-03 → 2026-12-10 | AI managers pick the system that fits; youth_vs_stars and contract_style steer signings, renewals and lineups; no cap on a club's summer buys (youth-minded clubs end up younger, star-minded slightly stronger); season goals from squad, last season, reputation and the manager's ambition, weighed per club, judge the manager. Open: rest rotation (A3). |
| E6 | Manager job market | partial | 2026-12-04 | Boards judge their manager against the season's goal (E5) and sack; offers to a sacked or rising human; out-of-work AI managers rehired. |

### Phase 7: Manager game loop and UI

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| G0 | Main menu & game modes | done | 2026-12-03 → 2026-12-05 | Settings with autosave; the Antarctica fix; the one-off game and the tournament mode (presets, custom formats, a team from a save). |
| G1 | Career start | partial | 2026-12-04 | `GameMain`: title screen, new career (gender, world size, seed, nation, club), saves under `user://saves/`. |
| G2 | Management hub | done | 2026-12-03 → 2026-12-04 | `CareerLoop` (calendar, inbox, continue to the next stop) and the hub; parallel rounds and a faster year end. |
| G3 | Squad & player screens | done | 2026-12-03 → 2026-12-04 | Squad list, profiles with six years of ratings, scouting with fog of war (`Scouting`, `athlete_view`). |
| G4 | Tactics | done | 2026-12-03 → 2026-12-06 | Per-manager playbooks of systems, the legacy editor in a career mode, a system per match, a system per opponent as a standing order (G4.3), kept by AI managers too (G4.4); serve and receive editors on the live screen. Open: G4.2, G4.5. |
| G4.3 | A system per opponent, kept as standing orders | done | 2026-12-10 | The manager keeps a system for any opponent club (`opponent_system` command, stored in `standing_orders` on the manager); it is set up when that opponent's match day comes, unless the match plan picks another. AI managers keep them too (G4.4). |
| G4.4 | AI managers keep a system per opponent | done | 2026-12-11 | Before each season an AI club manager keeps the 6-2 against league opponents whose block is clearly better than their attack (a 6-2 manager the 5-1 against a clearly weaker block), if the squad can play it, in the same standing order as a human's; detailed matches set the AI side up with it on a match-only copy of the team. Open: G4.5. |
| G5 | Match day | done | 2026-12-03 | Lineup and match plan, watch in 2D with the box score, quick or instant result. |
| G6 | Competition & world browsing | done | 2026-12-03 → 2026-12-06 | Tables, fixtures, drawn brackets, world ranking, club and international competitions and champions for any nation and club. |
| G6.1 | Club and international tables and brackets | partial | 2026-12-05 | Every club and national-team competition keeps its tables and bracket, shown on a Competitions page. Open: G6.1 (a drawn bracket). |

### Phase 8: Persistence, performance, polish

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| P1 | Save/load | done | 2026-12-03 → 2026-12-04 | Versioned world saves, career saves with the calendar, mid-match saves, autosave. Open: P1.1. |
| P1.1 | Replay storage policy | done | 2026-12-05 | The career keeps the human clubs' own match timelines in the save; others are regenerated (decision 56). |
| P2 | Performance | partial | 2026-12-02 → 2026-12-11 | Background mode, shared snapshots, behaviour cache (kept across rallies since 2026-12-10, through timeouts too, with kept role answers and defensive plans since 2026-12-11), typed movement-planner state, cheaper setter, condition and planner lookups, cheaper movement planning, set assessment and decision point, parallel rounds and tests; the career plays ahead while the manager reads (a match day within 1 s only after a while on the hub, on 2 cores). |
| P4.1 | Archive the dead legacy files | done | 2026-12-05 | Six dead legacy scripts archived and detached from their scenes; two the legacy match still writes wait for R7, and `GlobalVariables.gd` for P4. |
| P4.2 | Fill or archive the stub flow stages | done | 2026-12-05 | The seven stub stages and `TeamSeasonPlan` are gone, their TODOs on A2, A3, E1, E2, E3 and E5; `SimulationDirector` only starts the world. |
| P6 | Temperament and sanctions (rules 16, 21) | done | 2026-12-03 → 2026-12-04 | FIVB sanction scale for players, bench and coaches, delays, the stuffed-repeatedly trigger; a disqualified athlete misses his club's next match of the competition (P6.1). |
| P6.1 | Suspensions after a disqualification | done | 2026-12-10 | A player disqualified in a detailed match misses his club's next match of the same competition (`Suspensions.gd`, `TeamData.unavailable`); saved, news, lapses at the season's end. Open: P6.2. |

### Phase 9: Multiplayer

| ID | Chunk | Status | Landed | Summary |
| - | - | - | - | - |
| N0 | Command journal replay test (can be done any time) | done | 2026-12-02 | A match rebuilds from seed and command journal to the same hash. |
| N1 | Dedicated server shell | done | 2026-12-03 | Rooms, loopback clients, a server-owned `MatchSimulation`; runs from the project or as an exported server (N1.1). |
| N1.1 | Server export | done | 2026-12-08 | `ServerMain.tscn` is the main scene of a dedicated-server export, which takes the same arguments as `server_main.gd`. Open: N1.2. |
| N2 | Protocol & transport | done | 2026-12-03 | WebSocket server on localhost: sessions, reconnect and resume, size and rate limits. Open: N2.1. |
| N2.1 | Server hardening | partial | 2026-12-05 | Sessions expire after 24 h disconnected; docs/protocol.md documents every message. Open: N2.1 (TLS in practice). |
| N3 | Accounts | done | 2026-12-03 | Accounts with PBKDF2 passwords, expiring tokens, mute and block lists. |
| N4 | Head-to-head match, full speed | partial | 2026-12-03 | Lobby with invite codes, ranked results to the ladder, the between-rally decision clock. |
| N7 | Points-budget teams | done | 2026-12-03 | One public price function; the server re-prices uploaded squads. Open: N7.1. |
| N8 | Ranked ladder | done | 2026-12-03 | Glicko-2 ratings, matchmaking, ranked rules, leaderboard. Open: N8.1. |
| N14 | Chat & moderation | done | 2026-12-03 | Preset phrases, optional free text, mute and block, reports, kick and ban. Open: N14.1. |

## Entries

### Baseline · The repo on 2026-11-29
*the audit the roadmap was first written from, at commit `b1cffbd`*

**Summary.** Two codebases side by side; the new sim was stubs plus a one-attack rally engine that could not compile headless; tests were thin and one hung. Since then: gap 1 was closed by M2, gap 2 by F3 and F4, gap 3 by M1, gap 4 by F2, gap 5 by R1's versioned timeline, gap 6 by M4 and gap 8 by F1; gap 7 led to W2–W3, P2 and decision 39. The first sessions ran F1 → F2 → F3 → F7 → F4 → F6 → R1 → R1b → M1 → M2, with F9 before M2.

#### Two codebases live side by side

|  | Legacy (`Scripts/`, `Scenes/`, ~11.5k lines) | New (`_newhierarchy/`, ~7.9k lines) |
| - | :-: | :-: |
| Match logic | Inside 3D nodes: `TeamNode`, `Athlete`, per-athlete/per-team state machines (`AthleteSpikeState` alone is 1,180 lines). Sim and rendering are fused. | `MatchSimulation` → `RallyEngine` → `*Attempt` → `*Outcome`. Pure `RefCounted`, seedable RNG. This is the right direction. |
| World | `GameWorld` → `Continent` → `Nation` → league of `TeamData`, built from `Data/nationsAndPop.txt`. Works, but it's tied to UI state (`PlayerChoiceState`). | `SimulationWorldState`, `SimulationDirector` and the stage classes (`WorldBootstrap`, `NationalProgram`, `SeasonPlanning`, `Training`, …) are **all stubs**: they log and leave TODOs. |
| Calendar/competitions | `Tournament` (round robin), `ScheduledMatch`, calendar UIs. | Nothing yet. |
| Graphics | 3D court, MakeHuman models, animations, camera, match UI panels. | `CourtMiniMap` 2D view and `simulation_scene.gd` debug harness (it's the current main scene). `presentation/{adapters,athlete,match}` are **empty folders**. |
| Tactics | Serve/receive/block option UIs. | `TeamSystem` with 36 `PlayerRoleDefinition`s (6 rotations × 6 players), `SystemValidator`, `SystemLibrary`, and the role/system editor in `Scenes/ManagementScene/Roles`. |


#### What the new match engine does

- Serve → receive → set → attack → block, with skill-vs-skill rolls, serve plans (target, type, aggression), set-option analysis (`SetPlayAnalysis`), reachable-blocker analysis, and player movement tracking (`PlayerMovementPlanner`).

- It produces step messages, per-phase court snapshots and a replay dictionary (`RallyReplayBuilder`) per rally, and `Score` handles sets, the fifth set and side switches.

#### Gaps and problems I found (with evidence)

1. **Rallies can't go past one attack.** `AttackAttempt` either errors or goes "in play". Then `BlockAttempt` resolves as *kill*, *stuff* or *soft touch*. A soft touch swaps teams but leaves `next_phase = Block` (`RallyEngine.gd:126`, `_resolve_defence_phase`), so the next loop blocks again with an empty set option and ends the rally as "no reachable blocker". There's no dig, transition attack, free ball, overpass, cover or tip.

2. **The sim still depends on the legacy layer.** The new code refers to `AthleteStats` 188 times. `AthleteData` is an empty `Resource`. `TeamData.Populate` calls the `Console` autoload (a UI scene) and takes `PlayerChoiceState`. Because of this a headless script **can't compile the match sim**: `godot --headless -s probe.gd` fails with *"Identifier not* *found: Console"*. I couldn't run a full match outside the editor to measure balance.

3. **Naming makes the rally hard to follow.** In `RallyState`, `attacker`/`defender` mean "team that last sent the ball over" and "team that has it now". `defender` is the side that sets and spikes.

4. **Tests are thin and one fails.** `SystemValidatorSmokeTest.gd:20` fails an assertion, and because `quit()` is never reached the process hangs. There's no test runner and nothing tests the match engine.

5. **Payloads are untyped.** Replays, snapshots and set options are nested `Dictionary`s with string keys, so the contract between sim and graphics isn't written down anywhere.

6. **`TeamStrategy.gd` is 1,242 lines**, and the commit message says it's "still junk". The folder `team/strategy/` already holds split-out stubs (`TeamServeStrategy`, `TeamBlockStrategy`, …) of 10–19 lines each.

7. **World scale.** The legacy rule `clamp(pop / 700000, 2, 30)` gives 223 nations, about 2,970 clubs and about 35,650 players. Every nation gets at least 2 clubs of 12, so the Vatican (pop. 900) fields 24 professionals. Whether full rally simulation of ~3k clubs' fixtures each week is fast enough in GDScript hasn't been measured.

8. **Repo hygiene.** `save_test.tres` (34 MB) and six `.zip` snapshot backups are tracked in git even though `.gitignore` lists `save_test.tres`. There's also a stray root `ServingStrategyIndividual.gd` and an empty `.codex` file.



#### Removing the zips and saves (old section 8.3)


I measured what they cost. In git history `save_test.tres` and the six zips take only **about** **0.3 MB** of the 290 MB `.git` folder (the 34 MB save compresses very well). Almost all of the repo size is `Models/` (the biggest are `Models/new…` at about 66 MB, `default` about 45 MB and `floor.material` about 45 MB). So:

1. **Stop tracking them (recommended, safe, no history rewrite).** This keeps the local files.

```
git rm --cached save_test.tres Scenes.zip Scripts.zip _newhierarchy.zip _newhierarchy26.02.2026.zip _newhierarchy15.04.2026.zip _newhierarchy11.09.2026.zip
```

`*.zip` is already in your working-copy `.gitignore`, and `save_test.tres` already was. Then commit. Move the files themselves out of the project (e.g. `~/backups/FreeVolleyball/`) or delete them. Git history already holds the code they snapshot. Point saves at `user://` so new ones never land in the repo.

2. **Purging them from history isn't worth it.** It would save about 0.3 MB, but it rewrites every commit hash and needs a force-push to GitHub. If you ever want to shrink the repo, the target is `Models/`, using `git filter-repo` (not installed here) or moving the models to Git LFS. Treat that as a separate, deliberate step with a backup clone first.

## Phase 0: Foundations

### F1 · Repo hygiene
*done · 2026-11-30*

**Summary.** Saves and zip backups untracked, stray root files gone; saves go to `user://`.

**Landed.** Done.

**Plan as written.** Untrack `save_test.tres` and the `*.zip` backups (`git rm --cached`, see the baseline entry for the commands). `*.zip` is already in the working-tree `.gitignore`. Move or delete the root `ServingStrategyIndividual.gd`, `blankfile.txt` and `.codex`. Saves should go to `user://`, not `res://`. *Done:* `git ls-files` has no zips or saves, and the project opens without errors.

### F2 · Headless test runner
*done · 2026-11-30*

**Summary.** `tests/run_all.gd` finds `*_test.gd`, runs files in parallel workers, never hangs, exits 0 or 1.

**Landed.** Done.

**Plan as written.** Add `_newhierarchy/tests/run_all.gd` (a SceneTree script) that finds `*_test.gd`, runs each test, prints pass/fail, always `quit(code)`s, and never hangs on a failed assertion. Use explicit checks instead of `assert`. Fix or update `SystemValidatorSmokeTest` (it fails at line 20). *Done:* `godot --headless -s res://_newhierarchy/tests/run_all.gd` exits 0 or 1.

### F2.1 · Quick test run
*done · 2026-12-08*

**Summary.** `run_all.gd -- --quick` leaves out the tests files list in `SLOW_TESTS` (~27 s, the usual check before a commit); short files share a worker.

**Landed.** On a 6-core, 12-thread machine the suite took about 84 s and 810 s of processor time, all of it busy. Short files (and short tests of `PARALLEL_TESTS` files) now share a worker, because starting a process and compiling the sim cost more than most files' tests; if a shared worker dies, its files run again one to a worker. Workers skip Godot's crash handler, which took over a minute to print a backtrace. `CalibrationHarness` plays in background mode (the same report, 2.35 times as fast, `run_calibration.gd` included), `determinism_test` plays six blocks of rallies instead of eight, and a filter applies before files are loaded with `--serial` too. A file's `SLOW_TESTS` (tests over about 5 s in a full run, plus those sharing the same long match) are left out by `--quick`; the runner fails a file whose list names a missing test. Full suite about 70 s; quick run about 27 s. `AGENTS.md` asks for the quick run before a commit, not the whole suite, and `tools/cloud_setup.sh` runs it.

**Plan as written.** Make the tests faster, add a quick run, and don't require every test once it exists (the user, 2026-12-08).

### F3 · Cut the Console/UI dependency from sim data
*done · 2026-11-30*

**Summary.** Sim data no longer touches `Console` or `PlayerChoiceState`; `AthleteGenerator(rng)`; a headless match plays to the end.

**Landed.** Done.

**Plan as written.** Remove `Console` and `PlayerChoiceState` from `TeamData`. Move player generation into a sim-side `AthleteGenerator(rng)` and route logging through `SimulationEventLog`. *Done:* a headless script builds two teams and runs `MatchSimulation.play_match()` to completion with a fixed seed.

### F4 · Own athlete model
*done · 2026-12-03*

**Summary.** `AthleteData` is the sim's athlete (identity, physicals, skills, potential, hidden temperament); legacy `AthleteStats` subclasses it.

**Landed.** Done, 2026-12-03. `simulation/athlete/AthleteData.gd` is the sim's athlete: identity (`athlete_id`, names, `nationality_id`, `birth_date` as a `GameDate` day with `age_on()`), physicals, skills, `potential` (a placeholder ceiling on `overall()`, which moved here from `WorldGenerator`, until A1) and the hidden `temperament` (0–1, for P6). Copied fields keep their legacy names so the legacy `AthleteStats` could become a subclass of it, keeping only legacy-only fields (shirt number, freshness, salary, legacy `role`, …) and the old evaluations; the legacy scenes pass `AthleteStats.new` to `TeamData.Populate` so they still get those. Per-match runtime state: exported fields are what a save keeps; `rotation_position` is a plain (unsaved) field; fatigue lives in `MatchConditionTracker`, stats in `MatchStatsRecorder`, and both only touch `TeamMatchData`'s copies (a test now checks a match leaves every saved field of the world's athletes unchanged). The new traits come from an RNG seeded by the athlete's ID, so every seeded world, squad and match is exactly as before (fingerprints unchanged). `SimulationWorldState`'s empty `athletes`/`free_agents` lists and `TeamData.squad` are gone: `players`/`free_agent_players` and `match_players` hold the athletes. `sim_boundary_test` forbids `AthleteStats`. Tests: `tests/world/athlete_data_test.gd`.

*Since:* the fields and methods first copied from legacy classes (`AthleteData`, `TeamData`, `TeamStrategy`, `SimulationWorldState`) were renamed to snake_case on 2026-12-03, together with every legacy caller (moved from `AGENTS.md`, 2026-12-08).

**Plan as written.** Fill in `AthleteData` (identity, nationality, DOB, physicals, skills, potential, hidden attributes such as `temperament` for P6) and give it a separate per-match runtime state (fatigue, on court, stats). Migrate `_newhierarchy` off `AthleteStats` (an adapter at first, then a full replacement). Copy `AthleteStats` fields into `AthleteData` as they are needed, but not its position evaluations (`SetterEvaluation` … `SkillTotal`): those get rebuilt more completely (decision 21). *Done:* no `AthleteStats` references under `_newhierarchy/simulation`.

### F5 · Move Enums into the sim
*done · 2026-11-30*

**Summary.** `SimEnums` in the sim; the boundary test forbids the legacy `Enums`.

**Landed.** Done: `SimEnums`; the boundary test forbids the legacy `Enums`.

**Plan as written.** Copy the needed enums (`Phase`, `Role`, …) into `_newhierarchy/simulation/` and remove the `res://Scripts/World/Enums.gd` preloads.

### F6 · Determinism test
*done · 2026-11-30*

**Summary.** Same seed and inputs give identical results and replay hashes (`tests/match/determinism_test.gd`).

**Landed.** Done: `tests/match/determinism_test.gd`, replay hash over 60 seeded rallies, both starting ends.

**Plan as written.** Run the same seed twice and require identical results and replay hashes. Add it to the runner.

### F7 · Write down conventions
*done · 2026-11-30*

**Summary.** `AGENTS.md` (imported by `CLAUDE.md`): sim rules, coordinates, units, style, how to run things.

**Landed.** Done: `AGENTS.md`, imported by `CLAUDE.md`.

**Plan as written.** Add a short `CLAUDE.md`/`AGENTS.md`: sim rules (the architecture rules in ROADMAP.md), coordinate system (which axis is the net, which sign is which side), units (m, s), naming, and how to run tests. This saves every later session from rediscovering them.

### F8 · Gender setting and competition rules
*done · 2026-12-02*

**Summary.** `RulesProfile` (net, court, squad, substitutions, timeouts, match format) chosen by world gender and competition.

**Landed.** `simulation/rules/RulesProfile.gd` (a Resource) holds the net height, court dimensions, squad size and liberos, substitutions per set (or unlimited) and whether re-entry rules apply, timeouts and their length, technical-timeout scores, sets to win, points per set and in the deciding set, the lead, the deciding-set switch score, the set interval and the warm-up. Presets: `fivb_men()` (also what `new()` gives, so default matches are unchanged: the seeded fingerprint is identical), `fivb_women()` (2.24 m) and `fivb_senior_event()` (14-player squads). `SimulationWorldState.gender` is stored in `WorldSaveData`, and `rules_for_competition()` picks a profile until C2's formats carry their own. `MatchSimulation` takes the profile as its fifth argument and passes it to `Score`, `TeamSetLedger` (via `MatchCommandQueue`), `RallyState` and the actions; `RallyEngine.NET_HEIGHT` is gone. The match squad is cut to the score sheet from the end of the bench. Not yet used: court dimensions (`validate()` rejects a non-standard court until `CourtGeometry` reads the profile), timeout length, technical timeouts, the set interval and the warm-up (they need the clock and C2/P8). *Since:* M6 reads the libero rules from the profile; the rest is F8.1 (court dimensions too, 2026-12-10) and P8. Tests: `tests/match/rules_profile_test.gd`.

**Plan as written.** The gender is chosen once at new game and stored in the world. Add a `RulesProfile` chosen by world gender and competition, and replace the `NET_HEIGHT` constant in `RallyEngine` with a lookup. Competitions differ, so every number the rulebook fixes comes from the profile, never from a constant:

- **Net and court:** net height (2.43 m men's, 2.24 m women's) and court dimensions.

- **Squad:** players on the score sheet and the number of liberos. FIVB allows 12; FIVB senior events allow up to 14, and then two liberos are mandatory (rule 19.1.1). C2 lists other cases, such as an injury 13th at the Olympics.

- **Interruptions:** substitutions per set (6 under FIVB; some leagues and youth or school competitions allow more, or unlimited) and whether the re-entry rules apply; timeouts per set and their length (30 s); technical timeouts for competitions that use them.

- **Match format:** sets to win (best of 5 or best of 3), points per set and in the deciding set, the lead needed, and the score at which teams change ends in the deciding set. `Score` and `TeamSetLedger` read these instead of their constants.

- **Times:** the interval between sets (3 min, rule 18.1) and the warm-up (6 or 10 min, rule 7.2; see P8).

Points for a result and tie-breakers stay in the competition format (C2). *Done:* a women's match uses 2.24 m, and a test plays a best-of-3 match from a non-default profile with more substitutions and a 14-player squad.

### F8.1 · Read the rest of `RulesProfile`
*done · 2026-12-10* (first piece 2026-12-05)

**Summary.** Timeouts, technical timeouts, the set interval and the court come from the profile: each match holds its `CourtGeometry`, and courts from 14 m x 7 m up to the standard 18 m x 9 m are playable.

**Landed.** The timeline's clock already read `timeout_seconds` and `set_interval_seconds`; the players' rest didn't: `MatchConditionTracker` had its own `TIMEOUT_SECONDS` (30) and `SET_BREAK_SECONDS` (180), now gone, and a timeout and a set break rest everyone for the profile's times (the same numbers by default, so seeded matches are unchanged). Technical timeouts (`technical_timeouts_at`, empty in the FIVB profiles): at the decision point after the leading team reaches a listed score, outside the deciding set, both teams rest for the new `technical_timeout_seconds` (60, as when the FIVB had them), once a set at each score; it is a `technical_timeout` timeline event with its length on the clock, the text printer names it, and since neither team called it there is no hidden timeout effect (M7c). `validate()` refuses negative times and a technical timeout at a score below 1. **Not done:** court dimensions from the profile (`CourtGeometry` is still static and `validate()` still refuses a non-standard court). Tests: `tests/match/technical_timeout_test.gd`.

**Landed (2026-12-10): court size per match.** `CourtGeometry` is now also a value (`half_length`, `half_width`, `attack_line`, `contains()`, `keep_in_free_zone()`); its constants are the standard court, `CourtGeometry.standard()` holds them, and static callers without a match still use them. `RulesProfile.court()` builds the match's court (the shared standard one for the default dimensions); `MatchSimulation.court` and `RallyState.court()` read it. On it: `BallFlight.lands_in`, `inside_antennae`, `judge` and `follow` (an optional court; the standard one when null), so serves, attacks, free balls, net cords, leaving a ball, reading a serve and where an unplayed ball lands all judge in and out on the match's court; the back-row take-off fault and the set technique read its attack line; pass classification (`PassAttempt.classify`), the attack's aim grid (kept in proportion), tool, tip, recycle and deeper targets, the block's deflections, the post rescue and the serve's contact point and motion plan read its lines; serve targets are clamped the same distance inside its end line and sidelines; the server keeps their distance behind its end line; and the planner keeps every goal and recovery spot inside the court's 3 m free zone (`PlayerTrack.court`). `validate()` accepts courts from 7 m to 9 m deep a half, 7 m to 9 m wide, with an attack line from 2 m to 3 m in the front half; it refuses anything larger than standard (the tactics are laid out for it and are not retuned). A non-standard timeline records its court (`MatchTimeline.court`, empty for the standard court so standard timelines and their hashes are unchanged), and the 2D player draws the match's own court, attack lines and antennae at the standard view's scale (`TimelineCourt2D.court_lines()`). The standard court plays exactly as before: both fingerprint probes are unchanged. Still on the standard court by design: formation and tactic spots (scaling them is tactics retuning, out of scope), and the back-row contact depth `SpikeJump` plans from the 3 m line, which is behind any accepted attack line and so always legal. Tests: new `tests/match/court_size_test.gd` (a ball judged on a 15 m x 8 m court, no player planned outside its free zone, a seeded match there plays to the end and its timeline keeps the court), `rules_profile_test::test_other_courts_are_accepted_in_range`, `timeline_player_test::test_the_court_follows_the_profile`.

**Plan as written.** Read the rest of `RulesProfile`: court dimensions (`CourtGeometry` from the profile; `validate()` rejects a non-standard court until then), timeout length, technical timeouts, the set interval. The warm-up is P8.

*Court size, as proposed in `docs/done-when.md` (2026-12-09):* a match played under a profile with another court size keeps every line call, position and serve to that court, and a standard match is unchanged. (a) `CourtGeometry` becomes a value the match holds, the standard one giving today's play; (b) in, out, attack line, flight and planner read it; (c) `validate()` accepts sensible sizes and refuses the rest, and a seeded match plays to the end on a smaller court; (d) the 2D player draws the match's own lines. Out: beach volleyball, tactics retuned for other sizes, a screen to choose a size, player counts other than six.

### F9 · One source of court geometry
*done · 2026-11-30*

**Summary.** `CourtGeometry` with real 9 m halves is the one source of court dimensions; symmetry test.

**Landed.** Done: `CourtGeometry`, real 9 m halves, symmetry test.

*Moved from `AGENTS.md`, 2026-12-08:* the sim uses real dimensions (9 m from net to end line, 9 m wide, attack line at 3 m), all from `CourtGeometry`. Depth values in strategy and role data were doubled from the old 4.5 m half-court, so the layout is unchanged but at real scale; the pass target when the setter passes (3.13 m) was already real-scale and left alone. Local z mirroring was inconsistent; all conversions now go through `CourtGeometry`. The debug scene's 2D minimap panel was laid out for a square court and now maps 18 m onto the same panel, so it draws depth at half the scale of width (R3 retires it). Back-row attack contact was then about 5.5–5.9 m from the net. *Since:* M2c takes contact depth from the spike jump (`docs/spike-contact.md`).

**Plan as written.** The new sim treats a half-court as 4.5 m deep (`RallyEngine.COURT_HALF_LENGTH`, serve-target bounds, server position), but a real half-court is 9 m, and the legacy 3D scene uses real depths. Put court dimensions in one `CourtGeometry` (later part of F8's `RulesProfile`), use real dimensions, and fix the inconsistent local-Z mirroring (see `AGENTS.md`, "Known geometry issues"). Expect rally balance to shift, so do this before M10 calibration.

### F10 · Split the longest sim files
*done · 2026-12-08*

**Summary.** `RallyEngine` and `CareerLoop` keep the flow and the state; static helper classes hold the rest. `career_fingerprint_probe.gd` checks career refactors.

**Landed.** The same play and the same careers: both fingerprint probes are unchanged, and so is the time a rally takes. `RallyEngine.gd` went from 2,109 to about 990 lines: `RallyRecorder` (touches, snapshots, step text), `RallyFaults` (rule faults), `RallyRescues` (balls that went wrong, free balls) and `RallySetPlanner` (the second ball, the dump). `CareerLoop.gd` went from 1,629 to about 850: `CareerCommands` (one function per command; the club check and the journal entry are in one place), `CareerBoard` (targets, verdicts, the job market) and `CareerTransfers` (windows, bids, the winter market and their news). The new classes are static functions that take the engine or the loop, so saves and the public API are unchanged. `VectorData` replaces 13 copies of the Vector3-to-dictionary helpers, `RallyState.match_data_for()` two copies of that lookup, and gravity is defined only in `BallFlight`. New: `tests/framework/career_fingerprint_probe.gd`, three seasons of a manager who sends every kind of command, is sacked and takes a new job, then a detailed match day. `PlayerMovementPlanner` and `MatchSimulation` are long but each does one job, so they were left.

**Plan as written.** Split the two longest and most often changed sim files along their own seams without changing behaviour (the user, 2026-12-08).

## Phase 1: Match engine

### M1 · Rename rally roles
*done · 2026-11-30*

**Summary.** `RallyState` says `team_with_ball` / `team_without_ball`.

**Landed.** Done: `team_with_ball` / `team_without_ball`.

**Plan as written.** Replace `attacker`/`defender` in `RallyState` with `possessing_team` / `opponent_team` (or similar) and update all call sites. Pure refactor; F6 must still pass.

### M1b · Remove leftovers flagged in the process flow
*done · 2026-11-30*

**Summary.** Receiver, setter, attacker and blocker chosen by role and position; touches fly to real points.

**Landed.** Done.

**Plan as written.** Remove `_phase_trajectory` and `_choose_player_by_skill` (7 references) and replace them with role- and position-based choices. Serve, attack and block touches now fly to real points (serve target, a line-to-cross landing zone, a block deflection), so the receiver is whoever in the reception formation covers the serve's landing spot. Setter, fallback attacker and fallback blocker are chosen by role and rotation position; M5d–M5g replace these with behaviours.

### M2 · Dig & transition loop
*done · 2026-12-01*

**Summary.** Rallies cycle through any number of attacks, with touch faults and a safety cap.

**Landed.** `DigAttempt` plays the first ball off an attack or block, and a ball the block sends back is covered by the attackers, so rallies now cycle until a dig misses, an attack errs, a kill block lands or a touch rule is broken (four touches, double contact; recorded as `fault` events). A cap of 25 attacks forces the next dig to miss. Seeded play gives about 80 % one-attack rallies, 16 % two, 3 % three; attack errors still ended most rallies until M2b/M2c. *Since:* M10b holds the current rates.

**Plan as written.** Add `DigAttempt`, then let the rally cycle dig → set → attack → block → (dig | cover) as many times as needed. Add a touch counter, four-touch and double faults, and a rally-length cap as a safety net. *Done:* the engine produces multi-attack rallies, and the rally-length histogram looks plausible.

- M2 question: Is it necessary to separate out digs from reception more generally. My preference is not to do so, but please let me know of the arguments for. I can see that deflections off a block change the reception skill, as the receiver can no longer rely on information gained from observing the spiker and must adjust to a new trajectory, but serves also clip the net. 

- *Answered 2026-12-01: one first-contact action (chunk M2d).* Serve reception and digs are the same action. What differs is how hard the incoming ball is, and that is a continuum (a block deflection or a net-cord serve takes away the read in the same way), so difficulty comes from the ball, not from the action type.

### M2b · Outcome sets from the process flow
*done · 2026-12-01*

**Summary.** Every attempt returns the design's outcome set (`AttemptResults`) and the engine routes on it.

**Landed.** `AttemptResults` lists each action's outcome set; every attempt writes one into `metadata["result"]` and `RallyEngine` routes on it. Passes and digs now miss their target by a distance from the skill margin and are classified by where the ball ends up; overpasses in play and sets over the net become a free ball for the other team (M3 adds attacking them). Serve faults, spike errors and blocking errors were placeholder rolls until M2c (since replaced by faults from the flight and, in M6b, the net rules); the spike error roll replaced one that put half of all attacks out.

**Plan as written.** Make every attempt return exactly the outcomes the design lists:

- Serve: in play or fault.

- Pass: perfect (\< 0.25 m from target), playable, shank or fault, attackable overpass, free-ball overpass, overpass out.

- Set: perfect, imperfect on own side, imperfect over the net, fault.

- Spike: error (net, antenna, out) or in play.

- Block: no touch, deflection onward, reflection back to the attacker's side, kill block, blocking error. M3 adds a snick (decision 19).

- Ball-handling errors are explicit outcomes, not side effects.

### M2c · Ball flight for serve, attack and block
*done · 2026-12-01*

**Summary.** `BallFlight`: real trajectories for serve, attack and block; faults come from the flight; spike contact from jump physics.

**Landed.** `simulation/physics/BallFlight.gd` holds the pure flight maths (three-point fit, speed solutions, net crossing with ball radius, antennae, in/out). Serves aim at a net clearance when the server has the power and are otherwise speed-limited; attacks pick the hardest shot that clears the tape; execution error perturbs the launch. Faults are recorded only when a rule is broken: into the net or outside the antennae at the hit, otherwise when the ball lands (a new `landing` event), and the receiving side may read a ball as out and leave it. Attack contact distance comes from the physics of the spike jump (`physics/SpikeJump.gd`, derived in [docs/spike-contact.md](docs/spike-contact.md)), and the hitter adjusts to an imperfect set. Each touch starts where the last left the ball, and the replay's `topspin` is the flight's gravity scale. Drag is a recorded `arrival_speed`, not integrated.

**Plan as written.** Replace the fixed flight times and contact heights left by M1b (`RallyEngine.PLANNED_FLIGHT_TIMES`, `SERVE_CONTACT_HEIGHT`) with real trajectories, as pass and set already have. Put the maths in one pure static helper in the sim (e.g. `simulation/physics/BallFlight.gd`) with no `Maths`/`Console` autoloads, and use the injected RNG for every random roll.

- **Contact point from the athlete:** a standing float is hit at about height + arm reach; a jump float or jump serve adds `vertical_jump`; the attack already uses `spike_height`.

- **Port, provisionally, the legacy serve logic** (`Ball.Serve`, `Maths.CalculateBallOverNetVelocity`, `Maths.FindParabolaForGivenSpeed`). *(The over-net solver is kept as `BallFlight.legacy_velocity_over_net()`, tested against `velocity_through()`; decision 18.)* It picks a net-crossing height, solves for the velocity, and, if that's faster than `MAX_SERVE_SPEED` (140 km/h), switches to the low-angle parabola at about the maximum speed and then checks whether the ball still clears the net.

- **Then improve how the speed over the net is calculated:**

  1. *Invert the inputs.* A server controls speed and spin, not the height the ball crosses the net. Take the intended speed from serve type, aggression and the server's power, solve the angle with the low-angle parabola for that speed, and let net clearance be the *result*. The legacy order (height first, speed second, then clamp) changes the clearance arbitrarily whenever the clamp fires, so a net fault depends on a cap rather than skill.

  2. *Replace the closed form nobody can derive.* "Through start, net point and target under gravity g" is a parabola through three points in the vertical plane of the flight: fit `y(s) = a·s² + b·s + c` along horizontal distance `s`; the horizontal speed is then `sqrt(-g / (2a))` (impossible if `a ≥ 0`, i.e. the net point is under the straight line) and the initial vertical speed is `b` times that. This is exact, short and testable, and fits the "aim at a clearance" mode for floats and safe serves.

  3. *Compute the net crossing with `CourtGeometry`,* not `startPos.x / (|start.x| + |target.x|)`, and check clearance against `NET_HEIGHT` plus the ball radius (0.105 m), not a hard-coded 2.5 m. Check the crossing `z` against the antennae too.

  4. *Execution error, not clamps.* Perturb the intended speed, angle and direction by an amount scaled by skill and aggression; serving into the net, long or wide then comes out of the flight (the serve faults M2b needs) instead of a separate probability roll.

  5. *Per-athlete speed limits* replace the 140 km/h constant (above the elite men's maximum), from serve power and serve type.

  6. *Spin and drag.* Legacy models topspin as a larger gravity scale; keep that as an effective-gravity parameter per serve type (jump serve \> 1, float = 1). Air drag is significant (a jump serve loses roughly a third of its speed by the receiver), so add a simple drag term or a calibrated flight-time factor; a float's wobble stays a reception difficulty modifier.

- **Attack and block:** the same helper solves the attack from contact to landing at a speed from spike power and attack type (M3's tips and roll shots are slow, high solutions), with a check that the ball clears or meets the block. Block deflections get a speed and angle from how square the hands are.

- *Done:* every serve, attack and block touch records a velocity that lands on its target under the same gravity the replay uses; tests cover hitting the target, net clearance, the antenna check and a side swap (symmetry); faults come from the flight, and the seeded fingerprint change is explained in the commit.

- *The other net rules* (a ball driven into the net, a player touching the net, the centre line, reaching over the net) are in M6b.

### M2d · One first-contact action
*done · 2026-12-01*

**Summary.** `PassAttempt` plays every first contact, its difficulty from the incoming ball; the box score still splits reception and dig.

**Landed.** `PassAttempt` plays every first contact and `DigAttempt` is gone. Difficulty comes from the incoming ball (`RallyState.incoming_flight`): speed less drag, read time, readability (serve 1, float wobble, spike 0.9, block 0.3, net cord 0) and spin; the athlete meets pace with `reception` and reading with `game_read`. Reaching the ball is a lunge plus running in the time left after reacting (measured from the reception formation for a serve). The aim moves from the setter to up-in-the-middle and the perfect/good tolerance widens as difficulty grows. Serves can now clip the tape and roll over (`net_cord` event). The record says `receive` for the first contact after a serve and `dig` otherwise; the only change to the M2b outcome set is that a reception can also be `not_reached`.

**Plan as written.** Merge `DigAttempt` into `PassAttempt` (or one new attempt that replaces both). Compute difficulty from the incoming ball: speed, time available to react, how readable it was (a serve's toss and approach or a hitter's arm read cleanly; a block deflection, a net cord or a float's wobble don't) and spin. Athletes may have two ratings that weigh differently with those inputs, for example reading/anticipation against handling pace. The target tolerance also follows difficulty: reception aims precisely at the setter, while on a hard dig "up and playable" counts as success. Who takes the ball (setters hidden from reception) stays with the role model. Statistics stay separate: the first contact after a serve is recorded as serve reception (with its reception grade), and every later first contact (off an attack, block, free ball or overpass) is recorded as a dig, so the box score keeps reception and dig lines apart even though the sim uses one action. *Done:* one attempt class handles every first contact; the outcome set from M2b is unchanged; tests cover a serve, a spike, a block deflection and a net-cord serve getting progressively harder; symmetry and determinism pass.

### M2.1 · The failing outcome test
*done · 2026-12-11*

**Summary.** Spike errors were rare, not broken: `outcome_sets_test` plays seeded matches until it has seen every main outcome (3 to 15), and accepts an overpass attacked or reached for too early. Open: M10b.3.

**Landed.** `git bisect` (16fc2cd good, 93a4743 bad) put the first failure at 7ac3d42 (A1.1): teenagers now stand at their age's share of their adult height, which changes the generated squads, so seed 23's match (the only one of the three with a spike error) played differently. The rate did not change: over seeds 21-30 (full format, background, up to 200 rallies each) a spike error (an attack into the net or outside the antennae; one that lands out is `landing/out` and still an attack error in the box score) came in 0.25 % of attacks at 9922d74 (M10b), 0.30 % at 16fc2cd, 0.20 % just before A1.1 and 0.24 % now, about half a match's worth. A short calibration run (`--matches=6 --gaps=0`) gives attack errors of 9.4 % of attacks, inside M10b's 6-14 % band. So no engine change and no change to play. With about 1.5 spike errors expected in three matches, the fixed three seeds missed one about one time in five whenever anything upstream reshuffled them. `outcome_sets_test` now plays at least `MIN_MATCHES` (3) from `FIRST_SEED` (21) and then one more at a time until every outcome in `MAIN_OUTCOMES` and an overpass in play have shown up, up to `MAX_MATCHES` (15): a miss is then about one in 1,500. Seeds 21 on now take five matches (about 6 s, from 4 s); eight other starting seeds took three to five. Trying them showed a stale check: `test_ball_over_the_net_is_played_by_the_other_team` predated M3 and M6b, and failed on seed 401's rally 7, where the other team reached over the net for an overpass (`fault/attack_beyond_net`, rule 13.3.1). It now accepts the other team's dig, attack (M3) or fault, or a landing. That net and antenna faults are only about 3 % of attack errors is a calibration question, left as M10b.3 (decision 64). Tests: `outcome_sets` (12 passed) and the quick suite.

**Plan as written.** `outcome_sets_test::test_main_outcomes_all_occur` fails (no spike error in its 3 seeded matches, already at 93a4743): find whether spike errors became too rare or the test's seeds are too few. If an engine bug broke attack errors, fix it and show attack-error rates back in band; if spike errors are rare but present at the expected rate, make the test robust (more seeds or a short format, still quick) with a comment saying why. No retuning (decision 64).

### M3 · Off-system play
*done · 2026-12-03 → 2026-12-04*

**Summary.** Snicks, five attack types, setter dumps, overpass attacks, second-ball chase and fallback, bad-set rescue, the dog shot. Open: M3.1.

**Landed.** Done, 2026-12-04; started 2026-12-03. Done: the snick (`AttemptResults.BLOCK_SNICK`): a ball that beats the block brushes the fingers 6 % of the time, 55 % when tooled; the flight is unchanged, the blockers touched it last, and the defence, which can't see it, judges it like any attack, so it may leave a snicked ball going out and lose the point. Attack types (`AttackAttempt.TYPES`): spike, controlled spike (72 % pace, 60 % of the error), tip (a soft ball over the hands into the short zone beside the nearest blocker), tool (the line through the outside edge of the nearest blocker's hands, followed until it is out) and recycle (a soft ball into the hands, which comes back for the attackers to cover). The hitter draws one by weight: the spike 1, the controlled swing rising with set difficulty, tip, tool and recycle only worth more with a block they can't go over (tool doubled when even the best hard line is behind the hands). Seeded play: about 75 % spikes, 12 % controlled, 7 % tips, 4 % tools, 2 % recycles, and a snick in about 2 % of blocks; first guesses for M10b. The attack type is in the timeline's details and the text printer. The setter dump is a decision (`RallyEngine._setter_dumps`): only a front-row setter whose role has `can_dump` (now on in the built-in setter role), never a libero, off a pass that arrives on their side within 1.5 m of the net and above the tape; the chance is 0.6 × dump rating × tightness × how open the short zone looks from the setter's noisy read of the blockers and defence. The dump is a tip from where the pass arrived, judged with `dump`, recorded as an attack with `dump` in its details: about 2 % of attacks in seeded play. An attackable overpass can now be attacked (`_plan_overpass_attack`): a front-row hitter whose block spot is within 2 m along the net and who can reach the ball 0.5 m into their own side, at least 0.2 m over the tape, takes it with a chance from 0.5 rising with game_read; the overpass's record is cut to end at that contact. Attackable overpasses are rare in seeded play (about one in 300 first contacts), so this is tested on a built ball. *Decision 40(e) done, 2026-12-04:* a hitter more than 0.5 m late for the best point of a bad set (about one set in 70 in seeded play; a jump's drift covers less) can't take it (`RallyEngine._hitter_misses_set`, from the set's new `hitter_late_by`). Then another hitter who can get there in time attacks it (from where they stand, run and jump, `SetAttempt.choose_contact`); else whoever can get to it highest between the tape and their jump-set reach (back-row players only behind the attack line) rolls or pushes it over as a controlled attack at 70 % of their spike (a down ball); else whoever can reach it plays a free ball over from there; else the nearest player does at full stretch. The record says which (`bad_set_rescue`: `other_hitter`, `down_ball`, `free_ball`), and the set's record ends where the ball was played. Seeded play: about 0.5 % of sets, mostly down balls; calibration bands unchanged. Tests: `tests/match/bad_set_test.gd`; `tools/replay/bad_sets.gd` counts set qualities, lateness and rescues. Block cover was already in place (M5g's cover spots by `cover_slot` while the attack is played, and a ball reflected off the block is dug by the attackers as cover), so no new work was needed for it. **Later:** the short bias of bad sets (decision 40(d)'s note). *Decision 40 (a, b) done, 2026-12-03:* the second ball goes to the setter if they can reach the pass with no more of a lunge than the manager's `TeamStrategy.setter_chase` (a hub slider and an in-match tactic), else down the manager's `setter_fallback` chain (the libero, the nearest player who can set it on their feet, anyone who can play it), judged from where each stood at the pass over its flight (MovementModel); a stand-in at the end of a long lunge, or a ball nobody can reach, goes over as a free ball (`AttemptResults.SET_FREE_BALL_OVER`, counted against the rally's safety cap); a set from a lunge loses up to 30 % of set skill; the second-ball player now runs to where the pass is really going. Seeded play: about 1.5 % of second balls go over free. Calibration moved: kills per attack 20.3 % → 16.6 % at gap 0, setting errors up (for M10b). Tests: `tests/match/second_ball_test.gd`. The dog shot (answered 2026-12-03: attacking the serve on the first contact, a team tactic): `TeamStrategy.dog_shot_rate` (the manager's `dog_shot`, a hub slider) is the share of easy serves the receiver sends straight back with a controlled shot from under the tape (legal under 13.2.4), more often the easier the serve, judged with the mean of reception and spike; the decision kind `dog_shot` lets a seat call it. A player named Kevin Rudd, and no one else, has a gift for it: a wider window, twice the tries and +25 to the shot (user, 2026-12-03). Tests: `tests/match/dog_shot_test.gd`. The attack type and the dump are now offered to the `DecisionProvider` (kinds `attack_type` and `dump`, the AI's draw first; the server's seats answer them too).

**Plan as written.** Add a sixth block outcome, **snick** (decision 19): a touch that leaves the flight as it was but makes the blockers the last to touch it, so a ball that lands out is the attackers' point. Its chance rises when the hitter aims at the block's edge (tooling the block), and the record keeps it for the stats and the replay (the referee is omniscient, so there is no video challenge: decision 26). Setter dumps become a decision, not the legacy 1-in-30 roll: the setter weighs the dump against the block and back-row defence it reads, its `dump` rating, how tight the pass is and whether it is front row. Docs/legacy-inventory.md §3 lists the other setting rules worth bringing over from `TeamSet.gd` (decision 20). Add free balls, down balls, overpasses (and attacks on them), setter dumps, dog-shot serve receives (there are TODO hooks in `_resolve_pass` and `_resolve_set`), and block-cover on soft blocks. Attack types are spike, controlled spike, tip, tooling the block, and recycling off the block.

### M3b · Perception and the threat model
*done · 2026-12-02*

**Summary.** `ThreatModel`: blockers judged at the block plane, noisy reads, stacking and committing; hitters aim at open space.

**Landed.** `simulation/tactics/ThreatModel.gd`. Blocker reachability is fixed: blockers are judged where the attack crosses the block plane, from the spot the threat model puts them in, with arm reach plus moving along the net in the time the set gives them (the plan never had blocker start positions, so every blocker had been measured from the centre of the net); going over the hands is the block's own check. The setter weighs options by a noisy read of their chance to score against the block (over the block counts most), sets faster than 10.5 m/s are out, and a hitter who just played the first ball isn't set fast. Blockers estimate threat as P(being set) x P(score), reading the setter through noise and this match's set history (`TeamMatchData.set_lane_history`), and stack, commit (middle on a big quick) or drop off. The hitter reads the block and defence through noise and aims at open space outside the block's shadow. Reads scale with `game_read`. No reachable blocker fell from about 70 % to about 45 % of attacks, double blocks are rare (3 %), and kill blocks rose to about 17 % of attacks; all for M10b to tune.

**Plan as written.** **Must also fix blocker reachability** (found in M2c): `SetPlayAnalysis.identify_reachable_blockers` drops a blocker whenever the attacker's contact height is above the blocker's `block_height`, and only allows `height / 3` of sideways reach with no time to move along the net, so in about 70 % of attacks nobody blocks (`no_reachable_blocker`). Blockers should be judged on whether they can get their hands into the ball's path at the block plane in time (move along the net, then jump), using the attack's flight (`RallyState.attack_flight`) rather than the contact height. Do this before M10b calibration. Hitting over the block is a big advantage, so both sides weigh it: the attacker (and the setter choosing an option) compares its contact height with the reach of the blockers who can get there, and the blocking team decides who to commit and how to set its defence knowing which hitters can go over it (decision 19). Blockers estimate each attacker's threat as P(score) × P(being set), shaped by pass quality, and use it to stack, commit or drop off. The setter's view of the options and the attacker's read of the block and defence are imperfect, scaled by `game_read`. The maximum set velocity (~10 m/s) limits which options can be reached. Set distribution preference (spread vs feed the best hitter) is a manager trait, and opponents adapt to it.

### M3c · Receiver choice per athlete
*done · 2026-12-02*

**Summary.** `ReceiverCall`: seam calls, collisions and "both leave it" from game read (communication and familiarity neutral until A2b).

**Landed.** `simulation/rally/ReceiverCall.gd` decides who takes a serve among the receivers the role resolver allows for the landing spot (`TeamReceiveStrategy.receiver_candidates_for_ball`). A serve well inside one receiver's area is theirs; one in the seam (the two nearest within 1.2 m of each other) is called by each of the two from their own read of the distances, off by an amount that shrinks with `game_read`. Agreeing calls decide it; a clash is sorted out by talking with a chance from communication and familiarity, else both going for it is a collision (one plays it, much harder) and both leaving it lets it land. Communication and familiarity have no data yet, so both are neutral (0.5) until A2b (F4 didn't add them).

**Plan as written.** Each athlete decides whether to take the serve. Collisions and "both leave it" become possible, with probabilities driven by communication, familiarity and game_read. A collision ends in one touch or none, never a simultaneous contact (decision 27, P7).

### M4 · Finish the TeamStrategy split
*done · 2026-12-01*

**Summary.** Strategy logic split into per-skill modules with tests; `TeamStrategy` holds the manager's settings and a facade.

**Landed.** `TeamStrategy` keeps the manager's settings and a thin facade; each module owns its logic and constants and reaches siblings through `team_strategy`. Tests are in `tests/strategy/`, and `tests/framework/fingerprint_probe.gd` prints a seeded full-match fingerprint for checking that refactors (M5a–M5g) change nothing. The new tests found two bugs, fixed in a separate commit: the receive formation was looked up by `setter position − 1` although `default_receive_rotations` runs setter in 1, 6, 5, 4, 3, 2; and lineup selection fell back to "the first six in the squad" for about 70% of generated squads, because the capped position pools left no valid assignment (they now widen).

**Plan as written.** Move logic out of the 1,242-line `TeamStrategy` into the existing `TeamServe/Receive/Setting/Attack/Block/LineupStrategy` files, with a clear interface each. Add behaviour tests per module.

### M5 · Drive rallies from roles
*done · 2026-12-01 → 2026-12-02*

**Summary.** Every rally decision reads `RoleResolver`; built-in 5-1, 6-2 and 4-2 systems (M5a–M5i, docs/role-model.md).

**Landed.** Expanded into M5a–M5i in [docs/role-model.md](docs/role-model.md): roles as bundles of independent behaviours.

**Landed.** M5a–M5i landed. Every rally decision (receive, second ball, attack options, block, defence, cover) reads `RoleResolver`. Lineups come from role fit into system slots, and position labels are gone from the sim. The editor offers built-in 5-1, 6-2 and 4-2 systems (`tests/system/system_rotations_test.gd` checks that they differ and validate) and edits a system as roles plus rotation exceptions.

**Plan as written.** Make `PlayerRoleDefinition.instructions_for()` decide receivers, setter, attack lanes, blockers and defensive slots during a rally, instead of the hard-coded `_attack_role_bucket`-style logic. *Done:* 5-1, 6-2 and 4-2 systems from the editor produce different, valid rotations.

### M6 · Libero & rotation legality
*done · 2026-12-02*

**Summary.** `LiberoPlan` under the full FIVB libero rules, libero exchange, overlap and back-row attack faults.

**Landed.** `simulation/match/LiberoReplacement.gd`: AI designation by libero-role fit (one libero, or two when the squad is over twelve or `TeamStrategy.libero_count_preference` asks for two; the better passer first). Usage follows the FIVB rules in full (revised 2026-12-02 at the user's request): a `LiberoPlan` (`simulation/team/LiberoPlan.gd`, `TeamStrategy.libero_plan`) says, for receiving and for serving rallies, which libero plays and whom they replace, in priority order: a role, the weakest back-row passer, any back-row player, or a system slot. The AI uses one libero for the back-row middle, or with two liberos the passer when receiving and the defender when serving, swapping by libero exchange. The libero leaves before the front row, and before the service spot unless `RulesProfile.libero_may_serve`; only the replaced player or the other libero may replace a libero; a completed rally separates voluntary replacements, and a forced exit isn't followed by an entry before the next rally, plays `TeamMatchData.libero_role` with no system slot, comes off at set breaks, and `LIBERO_CHANGE` swaps the libero on court. Replacements are logged as `libero_replacement` match events, not substitutions; the replaced player can only return for the libero. A front-zone libero sets with the forearms (no lift fault, 75 % skill). New rule faults with their rule numbers: positional (overlap at the serve, `simulation/rules/RotationOverlap.gd`, serving team judged first), back-row attack (take-off in front of the attack line, `SpikeJump.takeoff_distance`) and an attack off a libero's front-zone finger set. The serving team now stands in rotation order at the hit (`serve_hit` stance) and moves to M5g's lane spots while the serve flies, because a switching system stood illegally. `RoleLineupValidator` reports overlaps in each rotation's serving and receiving formation. Seeded play: libero on court in about 76 % of team-rallies, no overlaps with built-in systems, about one back-row attack fault per 600 rallies. Tests: `tests/match/libero_rotation_test.gd`.

**Plan as written.** Add libero replacements, the restrictions on liberos setting with overhand fingers in front of the 3 m line, and back-row attack rules. Add overlap and rotation validity checks against `RoleLineupValidator`.

### M6b · Net faults (rules 10, 11, 13.3.1, 14.3, 14.6)
*done · 2026-12-02 → 2026-12-04*

**Summary.** Net touches, centre line, reaching beyond the net, ball in the net, external space; each fault names its rule.

**Landed.** Done, 2026-12-04. `simulation/rules/NetFaults.gd`: a hitter touching the net (11.4.4) or crossing the centre line (11.4.3), with chances rising with how tight the set was (and a bad set); a blocker doing either, rising with how far they moved along the net. One roll per attack and per block, so the seeded fingerprint changed (scores too); `RallyEngine.net_fault_scale` scales them. A back-row player or libero completing a block is a fault (14.6.2, 14.6.3); the AI never does it. Faults count as attack or blocking errors. Seeded rate about 0.6 net faults per set, for M10b to tune. Blockers now jump at the net on their own side (the replay had put them at the attacker's contact point, across the net). Tests: `tests/match/net_faults_test.gd`. *The rest, 2026-12-04, after M3: *reaching beyond the net**: a set that passes within 0.4 m of the net while 0.2 m or more over the tape (about 3 % of attacks) may be blocked in the hitters' space before the attack hit, more the closer it came and the more the blocking team commits (`NetFaults.early_block_chance`, up to 40 %, about one call in five or six matches): the blockers' fault, 14.6.1 (`block_beyond_net`); an overpass attacker who meets the ball before it has crossed (`NetFaults.overpass_early_chance`, up to 12 % for a poor reader): the attackers' fault, 13.3.1 (`attack_beyond_net`). **Ball in the net (10.3)**: an attack driven into the net with a team touch left (a dog shot, a dump, an overpass attack, a down ball off a second touch) drops just inside the team's own side, and a team-mate who can get there (not the player who drove it in) plays it out: up into the court and over by a third player, or straight over as a free ball if it is the last touch (`into_net`, then `out_of_net`); otherwise it stays an attack error. **External space (8.4.3, 10.1.2)**: a first-hit ball that crosses outside the antennae is out the moment it crosses (the other team's point wherever it lands) unless a team-mate can run round the post and play it before it comes down to 0.8 m, back through the external space, after which the team plays it over (`external_space`). Penalty points (21.2) now count apart in the box score (`points_from_penalties`, not opponent errors), which the reconciliation tests had missed. **Can't happen in the engine, by construction:** blocking from outside the antenna in the opponents' space (blocks are always made in the blocking team's own space, 0.25 m in) and blocking the serve (the engine never blocks a serve). In seeded play the new cases are rare: early blocks as above, and no ball played out of the net or chased through the external space in 1,600 rallies (dog shots and dumps into the net with a touch left, and first hits outside the antennae, hardly happen yet); the numbers are first guesses for M10b. Tests: `tests/match/net_play_test.gd`.

**Plan as written.** M2c covers the ball crossing the net: the tape, the antennae and the crossing space. Every other net rule becomes a recorded fault that names its rule, with its chance coming from the action, not from a separate roll:

- **Ball at the net (rule 10).** A ball driven into the net may be played out of it within the three hits, so it needs a damped rebound off the net. A first-hit ball that crosses outside the antennae into the opponents' free zone may be chased and played back through the same external space (10.1.2); one from the second or third hit is out the moment it crosses. A ball heading under the net is in play until it has fully crossed (10.1.3).

- **Contact with the net (11.3, 11.4.4).** Touching the net between the antennae, or an antenna, during the action of playing the ball (take-off, hit or attempt, and landing) is a fault, and so is using the net for support. Touching it outside the antennae is not, nor is a ball driven into the net pushing it into a player (11.3.3). The chance rises for blockers who drift on a broad jump, hitters on a tight set, and anyone near the net when a ball is driven into it.

- **Centre line and penetration under the net (11.2, 11.4.2, 11.4.3).** A foot may cross the centre line only if part of it stays on or above the line; a whole foot over is a fault, and so is interfering with the opponents' play. The chance comes from where a blocker or hitter lands, which depends on their drift and on how tight the set was.

- **Reaching beyond the net (11.1, 11.4.1, 13.3.1, 14.3, 14.6.1, 14.6.5).** A blocker may touch the ball on the opponents' side only after the opponents' attack hit, so a tight set or a pass the opponents can still play can't be blocked early. An attacker must make contact in their own space but may follow through over the net. This matters most for M3's overpasses: a team may attack or block a ball only once it has crossed, or once the opponents have made their attack hit. Blocking from outside the antenna on the opponents' side is a fault.

- **Other block faults (14.6).** Back-row players and liberos completing or taking part in a block (with M6), blocking the serve, and a ball sent out off the block (the attackers' point, as M2b and M3's snick already give).

*Done:* a test forces each fault and checks the point and the recorded rule; seeded matches show net faults at a low, plausible rate (tune in M10b); symmetry and determinism pass.

### M6c · Screening (rule 12.5)
*done · 2026-12-02*

**Summary.** Sight-line screening turns a screened serve into a fault; validator warning (nothing can trigger it until G4.2).

**Landed.** `simulation/rules/Screening.gd`: sight lines from each receiver's eyes to the contact point and along the flight, blocked by a serving player when they pass within 0.3 m of them below head height; a screen is two or more grouped players (within 1.2 m) that hide the hit and the flight until the ball has passed over them (the flight just before the net can never be hidden, so "up to the net" is read that way). `RallyEngine._check_screening` turns a screened serve into a serve fault (`fault_kind` "screening", rule 12.6.2.3). `SystemValidator` warns about a serving formation that screens a standard 5-1 reception; since M6 the serving team stands in rotation order at the hit and systems can't yet define a serving formation, so nothing can trigger it yet. With hands down, a standing group hides only a low serve (an underarm one) from close in front of the server; seeded play never screens and the fingerprint is unchanged. Tests: `tests/match/screening_test.gd`.

**Plan as written.** The serving team must not hide the server's hit, or the ball's flight up to the net, from the receivers. That includes players standing grouped, or waving their arms, jumping or moving sideways as the serve is hit. The rules engine checks for it at every toss by examining the serving side's rotation: where the serving team's players stand (rotation positions plus the team's serving formation from its system), against the server's contact point and the serve's flight to the net plane.

- **The check:** draw the sight lines from each receiver in the reception formation to the contact point and along the flight until it reaches the net plane. A screen is two or more serving-team players standing grouped across those lines, so that the receivers can see neither the hit nor the flight. If either is visible, it is not a screen (12.5.2). A screened serve that passes over the screen is a serve fault: point and service to the receiving team (12.6.2.3).

- **Avoiding it:** the AI's serving formations must not screen, and `SystemValidator` warns about a system whose serving formation screens in any rotation, so a human-built system from the role editor gets the warning before a match. The serve formation can still pull players aside for a server in a given rotation.

- **Hands:** serving-team players must not raise their hands above their heads until the ball has crossed the net (12.5.3). The sim never does this; the R5 animations must not either.

*Done:* a test builds a grouped formation in front of the server and gets a serve fault; a spread formation, or a group the sight lines miss, is legal; the validator flags a screening system; symmetry and determinism pass.

### M6d · Libero-set awareness (rule 19.3.1.4)
*done · 2026-12-03 · added 2026-12-03 at the user's request*

**Summary.** Hitters may miss a libero's front-zone finger set and commit the 19.3.1.4 fault.

**Landed.** Done, 2026-12-03. A libero in the front zone now sometimes keeps the finger set (`SetAttempt`: chance 0.1 + 0.25 × set/100, first guesses), which the set records as `libero_front_zone_overhand_set`. Before the attack the hitter may notice it (`RallyEngine._hitter_notices_libero_set`): the miss chance is 0.5 × (1 − game_read), up to doubled by score pressure (`PressureModel.pressure`) and × 1.5 in a transition (any attack after the first). A hitter who notices plays it from just under the tape as a tip (`libero_set_noticed` in the record); one who misses attacks above the net and `_attack_rule_fault` records `libero_front_zone_set_attack`, now naming rule 19.3.1.4 (13.3.6 kept as `also_rule`). Libero front-zone sets are rare in seeded play (none in four matches), so the tests force them. Tests: `tests/match/libero_set_awareness_test.gd`.

**Plan as written.** Once M3 models the real libero front-zone rule, hitters must notice whether the ball they are about to attack came from a libero's overhand finger set inside the front zone. A player who reads it correctly attacks below the net height (or plays it safe); one who doesn't sometimes attacks it above the net and commits the fault. The chance of missing it falls with `game_read` and awareness under pressure (M8), and rises with a fast transition. Record it as a rule fault naming 19.3.1.4.

### M7 · Between-rally commands
*done · 2026-12-01*

**Summary.** `MatchCommand` queue (subs, timeouts, tactics, libero change, set lineup) under FIVB limits; AI timeouts and set reviews.

**Landed.** `MatchCommand` (substitution, multi-player substitution, timeout, tactic change, libero change, set lineup) is queued with `MatchSimulation.submit_command()` and applied at the decision point before the next rally, the team that lost the point first. `TeamSetLedger` holds the per-set limits (6 subs, 2 timeouts; now from F8's `RulesProfile`) and the FIVB re-entry rules, returning a reason string so M6 can add libero and rotation checks. Each set starts with a set break: substitutions are undone, AI teams pick their rotation via `TeamLineupStrategy.choose_rotation_for()` (`SetReviewStage`), humans may submit a `SET_LINEUP`, and first serve alternates (coin toss for the fifth set). `PointBreakStage` gives AI timeouts on opponent runs (docs/timeouts.md patterns, no RNG) and the planned 5-1 setter/opposite double sub when `TeamStrategy.plan_setter_opposite_double_sub` is on (off by default). Tactic changes are whitelisted (`MatchCommand.TACTIC_RANGES`); tactics and athlete roles are restored when the match ends. Applied and rejected commands are recorded in `match_events()` and the save; `TeamMatchStats` counts timeouts and substitutions. Timeouts had no effect on play until M7c. Calibration after M2 + M7 (40 matches): upset 25 / 12.5 / 12.5 / 0 / 0 %, side-out 34 / 35 / 34 / 26 / 23 %, about 1.6–2 AI timeouts per team per set, no AI subs.

**Plan as written.** Add a `MatchCommand` queue for substitutions (6 per set, re-entry rules), timeouts (2 per set) and tactic changes. The team that lost the point gets first chance to call a timeout. Add planned double-subs for the setter/opposite swap, libero changes, and a choice of new rotation at the end of each set. Wire up `PointBreakStage` and `SetReviewStage` for AI teams.

### M7b · DecisionProvider seam
*done · 2026-12-02*

**Summary.** Every in-rally choice goes through a `DecisionProvider` that may answer "pending"; optional serve clock.

**Landed.** `simulation/decisions/DecisionProvider.gd` (the AI: keeps the AI's choice) and `ScriptedDecisionProvider.gd` (answers from a queue, the stand-in for a manager). The engine always works out the AI's choice first, with the same random numbers, then asks the team's provider (`TeamMatchData.decision_provider`, `MatchSimulation.set_decision_provider`) about the serve plan, who takes the serve (or leave it), the set option, the attack's landing spot and the reacting blocker. Requests and answers are plain data. A pending answer stops the match (`MatchSimulation.awaiting_decision`, `play_point` returns `awaiting_decision`); `answer_decision()` queues the answer and the rally is played again from its start with the restored RNG state and set history, which a test shows gives the same match as answering at once. Manager answers go in `decision_journal`. The optional serve clock (`TeamMatchData.serve_clock_enabled`): a serve-plan answer with `elapsed_seconds` over 8 is a `serve_delay` fault (12.4.4). AI-only matches are unchanged (fingerprint identical). Simplification: "block commitment" is the choice of the reacting blocker; the threat model still decides stacking and drop-offs. Tests: `tests/match/decision_provider_test.gd`.

**Plan as written.** Route every in-rally choice (serve plan, receiver, set choice, attack type, block commitment) through a provider interface. The AI implementation is the default; a human "arcade" provider is a later experiment. **Optional serve clock:** when a human makes a serve decision, they can turn on a timer that mirrors the 8-second rule (12.4.4). It times only that decision, and if it runs out the serve is a fault (point and service to the opponent). It is off by default, and nothing else between rallies is timed (decision 25). **Multiplayer seam (multiplayer seam 3):** let a provider answer "pending" so the engine can stop at a decision point and resume later, rather than blocking.

### M7c · Timeout effect model
*done · 2026-12-01*

**Summary.** Hidden per-save timeout effect drawn at new game, applied to the next rally by rejection sampling.

**Landed.** `TimeoutEffectModel` (a Resource) is drawn once at new game (`SimulationWorldState.ensure_hidden_traits`, via `WorldBootstrapStage` when given the new game's RNG): normal, mean +0.5 pp, sd 1.5 pp, clamped −3…+5. It is stored in the new `WorldSaveData` (save as binary `.res`; text rounds floats) and in `MatchSaveData`, and never redrawn. Matches take it as `MatchSimulation.timeout_effect` (default: no effect). It applies only to the rally after the timeout, at full strength for runs ≤ 3 and margins ≤ 3, fading to zero by a run of 7 or a margin of 8, times `level_factor`. It is applied by rejection: with probability effect / (1 − q) the rally is re-simulated until the favoured team wins it (q = that team's phase win rate so far), so every rally shown is a real one and a zero effect draws no extra random numbers. The box score records side-out before and after timeouts and after runs of 3+ with no timeout; the harness reports them (`--timeout-effect=PP`). First report with a zero effect (40 matches, after M2b): the calling team sided out about 30 % in its last 4 receives before a timeout and 49–57 % straight after (35 % at gap 30), much like after runs with no timeout (38–58 %) and its overall side-out (48–55 %). Fatigue recovery at a timeout came with M8. The harness default is now 6 matches per gap (about 110 s) since M2b made rallies longer.

**Plan as written.** Implement the hidden, per-save timeout effect described in docs/timeouts.md. *Done:* the M10 harness reproduces the "sideout looks better after a timeout" pattern even when the drawn effect is zero, and a test checks the drawn value is stored in the save and reused.

### M7d · Forced removals, incomplete teams and default (rules 6.4, 15.7, 15.8, 17.1, 19.4)
*done · 2026-12-02*

**Summary.** Forced-removal chain: legal sub, exceptional sub, recovery, incomplete set or match, default.

**Landed.** `MatchCommand.forced_removal(slot, key, reason)` (injury, illness, expulsion, disqualification) is the test-only stand-in for A3b and P6. `simulation/match/ForcedRemoval.gd` runs the chain: a legal substitution (best role fit), an exceptional one (outside the limit, counted in `TeamSetLedger.total_substitutions()`, player barred for the match), one 3-minute recovery per player for injury or illness, else incomplete for the set or the match (`MatchSimulation.declare_incomplete`, `Score.concede_set/concede_match`: the opponents get what they need, the incomplete team keeps its points). A removed libero hands over to the other libero or a re-designated player. `TeamMatchData.out_for_set` (expelled, cleared at the set break) and `out_for_match` (everyone else removed) feed substitution, lineup and AI bench checks; starters out for the match are replaced by role fit before a set, and a team with fewer than six eligible players then loses the match, or by default (0–3, every set 0–25) before the first rally. Events: `forced_removal`, `incomplete_set`, `incomplete_match`, `default`. Tests: `tests/match/forced_removal_test.gd`.

**Plan as written.** Extend `TeamSetLedger` and `MatchSimulation` so a player can be forced off: injured or ill (A3b), expelled or disqualified (P6). The team then goes down the rules' chain until one step works:

1. **A legal substitution** within the set's limits and the re-entry rules (15.6).

2. **An exceptional substitution** (15.7, 15.8): any player not on court, except the liberos and their regular replacement player, may come in beyond the limits. It counts in the set's total of substitutions but not as a regular one, and the player who left may not return in the match. An injured libero is re-designated instead (19.4).

3. **For injury or illness only, a 3-minute recovery** (17.1.2), at most once per player per match.

4. **Otherwise the team is incomplete** (6.4.3, 7.3.1): it can't keep six players on court. It loses the set, or the match if it can't field six eligible players for the next set either (an expelled player may return in the next set; a disqualified or exceptionally replaced one may not). The opponent is given the points, or the points and sets, it needs to win; the incomplete team keeps what it had. This covers the case where a team runs out of eligible substitutes through injuries and sanctions.

**Default** (6.4.1, 6.4.2) is the same at match start: a team that can't field six eligible players, or refuses to play, loses 0–3 with every set 0–25. C2 records it as a normal result with those scores, so tie-breakers use them. *Done:* tests force each step of the chain (legal substitution, exceptional substitution, recovery, incomplete for the set, incomplete for the match) and a default at match start, and the score and `MatchResult` follow rule 6.4. A test-only removal command stands in for injuries and sanctions until A3b and P6.

### M8 · In-match fatigue, momentum and pressure
*done · 2026-12-01*

**Summary.** `JumpDecayModel` load and recovery, score pressure, capped momentum, AI fatigue substitutions.

**Landed.** `JumpDecayModel` (simulation/athlete) is the two-phase model: 60–85 near-free max-effort jumps by stamina, then a sigmoid elastic loss (up to 12 %) and a slow exponential strength loss; rest clears load exponentially over hours (tau 1–2 h by stamina), one curve for timeouts, set breaks, the bench and days between matches. `LoadTrackingStage.rally_load()` reads committed rallies (spike, each blocker, jump serve = 1; set 0.5; dig/receive 0.2), so M7c re-simulations count once. `MatchConditionTracker` keeps each athlete copy's fresh ratings and, before every rally, writes base × fatigue × pressure × momentum onto the copy, so the rally engine is unchanged and the club's athletes are never touched. `PressureModel` adds score pressure (late and close, set point, deciding set) scaled by composure (game reading for now; serve hit hardest, up to 12 %) and a small capped momentum for a team on a run (not reset by timeouts, so M7c stays the only timeout effect). Load comes in with `set_starting_load()` and goes out as `PlayerMatchStats.jumps` and `end_load`. AI decisions see fatigue-only ratings; `PointBreakStage.decide_fatigue_substitution()` takes a tired starter (capacity < 0.93) off for a bench player at least 3 % better for the position and brings them back once rested, within the M7 ledger. Calibration before → after (30 matches): weaker team's point share 49.9/44.7/41.0/36.5/31.8 % → 49.3/47.4/40.0/37.2/32.8 %, side-out about 1 pp higher, 40–58 max-effort jumps per team per set, no AI fatigue subs (starters stay better than the bench; fatigue only bites in long five-setters).

**Plan as written.** Add per-touch load (`LoadTrackingStage`) using the two-phase `JumpDecayModel` from the process flow: the first ~60–85 max-effort jumps are close to free, then elastic capacity falls off sigmoidally, followed by a slow exponential strength loss. Add a stamina recovery curve between sets and matches, and score-pressure/nerves modifiers. AI subs should use them.

### M9 · Box score & stats
*done · 2026-11-30*

**Summary.** `MatchResult` per player and team, reconciled with the score. Open: M9.1.

**Landed.** Lives in `simulation/stats/`. `MatchStatsRecorder` reads each finished rally's event log into a `MatchResult` resource; `MatchSimulation.build_match_result()`. Points are credited from the rally's point winner, so the box score always matches the score. Digs were counted from M2's `DigAttempt` records; since M2d every first contact that isn't a serve reception counts as a dig. The first box scores showed that a failed spike and a stuff block both gave the point to the attacking team (side-out about 95 %); that is fixed. Attack errors then ran near 50 %, so side-out was about 35 %; M10b has since tuned the engine (side-out about 65 % at an even gap).

**Plan as written.** Track per-player kills, errors, attack %, aces, reception grades, blocks and digs, and per-team side-out % and break-point %. Store a `MatchResult` resource. *Gap against the legacy stats screen (decision 22):* legacy kept reception counts per set and let the viewer filter by set; `MatchResult` has match totals only. Add per-set lines when G5 needs the filter.

### M10 · Calibration harness (report only)
*done · 2026-12-01*

**Summary.** `tools/calibration/run_calibration.gd` reports rates by strength gap.

**Landed.** `_newhierarchy/tools/calibration/`; run `godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd` (`-- --large` for 60 matches per gap). Gaps 0/5/10/20/30 rating points, set exactly by shifting each squad's ratings about their common mean; match i uses the same squads and seed at every gap. First report (40 matches, base seed 10000): upset rate 62.5 / 25 / 12.5 / 12.5 / 0 %; weaker team's point share 51.8 / 47.1 / 43.0 / 38.2 / 30.0 %; side-out about 29–32 % at every gap; kill % about 30, attack error % about 60, blocked about 8; aces and service errors 0 % (the serve never fails or scores); reception error 2.5–12.5 % rising with gap; 4.4 contacts and 3.6 s ball time per rally; digs 0 (no `DigAttempt` until M2); about 150 rallies a match at gap 0.

**Plan as written.** Simulate N thousand matches between known-strength teams and report side-out %, ace/error rates, kill %, rally length and the upset curve against strength gap, all broken down by strength gap. No targets and no failing test yet: the point is to see how each later chunk moves the numbers. *Done:* one headless command prints the report from a fixed set of seeds, built on the M9 `MatchResult` stats.

### M10b · Calibration target bands
*done · 2026-12-04*

**Summary.** `calibration_bands_test` fails outside elite men's bands; the engine is tuned to them. Open: M10b.1, M10b.2.

**Landed.** Done, 2026-12-04, first pass. `tests/match/calibration_bands_test.gd` plays 6 seeded matches at gaps 0 and 20 and fails outside the bands: even teams side out 60–71 %, kill 40–55 % of attacks, 6–14 % attack errors, 7–15 % blocked, aces 3–10 % and service errors 9–19 % of serves, reception errors 2–9 %, blocks 8–17 % of points; at a 20-point gap the stronger team sides out 5+ points more, the weaker still about half the time, wins 38–48 % of points and rarely the match. Tuned from blocks 35 % of points, kills 17 % and side-out 51 %: the block's roll ceiling is 0.8 of its rating, and it beats the attack into three bands (a deflection to its own defence, a reflection past 2×, a kill block past 4×); digs of attacks need the defender within 0.3–0.9 of their reach (serves 0.9–1.7), which no longer lets a lunge get to nearly every spike; attack readability 0.6; attack execution error down a fifth and serve error up a fifth; receivers misjudge in/out half as much and sort out seam calls more often (both had left about one serve in twenty to land). Full report (10 matches per gap): side-out 65.6 / 64.1 / 64.9 / 64.2 / 62.9 %, kills 47 %, blocked 11 %, aces 6 %, service errors 14 %, upsets 60 / 40 / 10 / 0 / 0 %. `tools/replay/dig_profile.gd` breaks down what each block result led to. Still open: side-out and transition attacks differ only through the set (51 % against 43 % kills), and the bands are elite men's for every world.

**Plan as written.** Do this only once the gameplay chunks (M2–M8) are in. Commit target bands as a curve against strength gap, not single numbers: men's elite side-out ≈ 65–70 % for evenly matched teams, falling for the weaker team as the gap grows (but staying high, since receiving is an advantage), plus an upset rate at each gap. Fail the test when results drift outside the bands, then tune the engine to fit.

### M11 · Fast-sim fidelity
*done · 2026-12-02*

**Summary.** `QuickMatchModel`: rotation-aware logistic side-out fitted to the detailed engine, about 4 ms a match.

**Landed.** Done, first version; needed per decision 39. `simulation/match/QuickMatchModel.gd`: point by point and rotation-aware, side-out chance from a logistic curve of the receiving six's passing and front-row attack against the serving six's server, block and defence, fitted to the detailed engine by `tools/calibration/fit_quick_model.gd` (3,492 rallies: bias -0.026, slope 0.020, 49 % side-out at an even gap). About 4 ms a match. On fresh pairings it agrees with the detailed winner in 10 of 12 and plays slightly more sets (4.2 vs 3.7), so it separates teams a little less than the engine; refit after M10b (done 2026-12-04 with M11b: side-out 64.5 % at an even gap, bias 0.599, slope 0.0084). `SeasonRunner.quick_play` and `policy_play`. Tests: `tests/match/quick_match_test.gd`.

**Plan as written.** Build this only if P2 shows detailed simulation of every match is too slow. It would be a statistical match model (point-by-point, rotation-aware, driven by aggregated team ratings) fitted to M10's output. *Done:* the distributions match within tolerance, and the season time budget is met.

### M11b · Quick-model statistics for scouting
*done · 2026-12-04 · added 2026-12-04 at the user's request*

**Summary.** `QuickMatchStats`: per-player box scores from quick matches that reconcile with the score. Open: M11b.1, M11b.2 (both since done).

**Landed.** Done, 2026-12-04. `simulation/match/QuickMatchStats.gd`: `QuickMatchModel.play_result()` plays the same match as `play()` (the same set scores; the statistics draw from their own RNG) and returns a `MatchResult` with every player's line. For each rally the quick model has decided, it draws a short story (serve, reception grade, each attack and how it ended, who set, blocked or dug it) from the players' ratings and their system slot's role (the starting six are in slot order; a custom role falls back to a guess from the six), with the bench's best libero passing and digging for the back-row middle, and redraws until the story ends with the quick model's winner, so the box score reconciles with the score (every point has a cause; side-outs, aces, kills and errors add up). `tools/calibration/quick_stats.gd` plays the M10 harness's pairings both ways and prints the rates by role and strength gap side by side; tuned on 16 matches at gaps 0 and 20 to within a few points of the detailed engine (kills about 50 %, middles about 60 %, attack errors and blocked about 9 % each, aces about 5 %, service errors about 14 %, 84 % of receptions perfect or good; attacks, receptions, blocks, digs and assists per set by role). The quick model's side-out curve was refitted on the way (M11 asked for it after M10b): 64.5 % at an even gap, not 49 %. In the career, `SeasonRunner.quick_play` counts a box score for watched clubs only (`watched`, `on_result`), the play policy no longer plays a scouted club's matches in detail, and the club competitions (C4) count for the human club and the scouted ones (`CareerLoop._watched_clubs`). Tests: `tests/match/quick_stats_test.gd`. **Not done:** national-team matches count nothing (who would watch them is a question for the user; *since* M11b.1, 2026-12-10); setting errors aren't drawn (*since* M11b.2, 2026-12-05).

**Plan as written.** The quick model (M11) gives only set scores, so G3's scouts have nothing to count in cups, club and international competitions, or (today) any other quick-model match. Make it also produce per-player box-score lines (serves, aces, service errors, receptions by grade, attacks, kills, errors, blocked attacks, assists, blocks, digs) consistent with its point-by-point play and each player's ratings and role, cheaply enough for a world's season. Then G3's scouts can report from any match, and a scouted club no longer needs its matches played in detail (`SeasonRunner.policy_play`'s `scouted`). *Done:* over seeded seasons the quick model's per-player rates (kill %, reception grades, aces and blocks per set) fall within the detailed engine's bands by role and strength gap (M10b), and scouting reports come from quick-model matches.

### M11b.1 · Box scores for scouted national-team matches
*done · 2026-12-10*

**Summary.** A national-team match gets a box score when a watched club (the human's or a scouted one) has a player in either squad, none otherwise (decision 71).

**Landed.** `InternationalCircuit.quick_play()` takes the watched clubs (club id -> true) and an `on_result` Callable, as `SeasonRunner.quick_play` does for clubs. A club has an interest in a national-team match when one of its players is in either squad, second teams included (docs/done-when.md's Q2): the watched clubs' players are gathered once per Callable (club squads don't change during a competition) and each match reads the two squads as they were called up (C5.4). Such a match is played with `QuickMatchModel.play_result()`, the same set scores as `play()`, and its box score goes to `on_result`; every other match, and every match when no club is watched or no Callable is given, is played as before with no box score drawn. `CareerLoop._on_international()` passes `_watched_clubs` and records the counts with the scouts' reports after the competition, in game-key order so worker threads can't change the reports' order. Results don't change for the same seed. Tests: `tests/competition/international_circuit_test.gd` (a box score for each of Italy's matches when an Italian international's club is watched, none for a match without its players, none when nobody watches, the same scores either way, second teams included), `tests/world/scouting_test.gd` (a VNL in a career adds to the scouted club's internationals' reports, and only national squads' players are counted).

**Plan as written.** Box scores for national-team quick matches that at least one observing club has an interest in (decision 71); none when nobody is scouting. Clubs' matches have this already (`CareerLoop._watched_clubs`).

### M11b.2 · Setting errors in quick-model box scores
*done · 2026-12-05*

**Summary.** The quick story draws setting errors from the setter's rating and the ball's quality, close to the detailed engine's rates.

**Landed.** `QuickMatchStats._attack_step()` first asks whether the set goes wrong: logistic of `SET_ERROR_LOGIT` (−5.9) + `SET_ERROR_SLOPE` (−0.18) per point of the setter's `set` rating against the match's mean skill + `SET_ERROR_QUALITY` (−1.5) × (quality − 1), for whoever sets (the setter most of the time, else the libero or another player; nobody when the hitter sets themselves). A setting error ends the rally for the other team, counts on the setter's line (`setting_errors`) and as an opponent error, and no attack is counted. `tools/calibration/quick_stats.gd` now prints setting errors per set by role. Measured over 40 matches per gap, detailed | quick, setting errors per team per set: even teams 0.10 | 0.10; at a gap of 20 the strong side 0.03 | 0.03 and the weak 0.45 | 0.31 (its setter 0.34 | 0.18; the quick libero errs a little more often instead). Tests: `tests/match/quick_stats_test.gd` (the reconciliation now counts setting errors; a weaker team's sets go wrong more often).

**Plan as written.** Setting errors in quick-model box scores.

### M12 · Player movement: learn from the legacy code
*done · 2026-12-03 · added 2026-12-03 at the user's request*

**Summary.** `MovementModel` shared by planner and engine; every toucher is at the ball; planned paths in the timeline (docs/movement-review.md).

**Landed.** Done, 2026-12-03: all six changes and the playback waypoints; see the doc's progress section.

**Landed.** Comparison written, 2026-12-03: [docs/movement-review.md](docs/movement-review.md). Legacy lesson: plan each run-up and jump backwards from when the ball arrives. Four causes of R2b's gap, six proposed changes and four questions. **Agreed 2026-12-03:** yes to all four questions (arrive early and wait; the starting values, with a lunge or dive extending reach at a cost to the touch; the sim tells a shuffle from a run; the order 3 and 4, then 1 and 5, then 2, then 6). **Changes 3, 4, 1 and 5 done** (2026-12-03): the timeline records players at each contact, the passer recovers from the contact, whoever plays a ball is at it (the hitter's approach planned backwards from the hit, the server's sequence ending at the serve's contact), so every toucher is at the ball; the measure is now the speed they needed to get there (`tools/replay/touch_gaps.gd`; tables in the doc), which change 2 must bring within reach for hitters and blockers. Results barely moved (12 matches at gap 0: kills 33.3 % vs 33.7 %, blocks 33.4 % both). Also fixed: M6d's under-the-tape attack now lets the set drop along its own path. Tests: `tests/replay/touch_positions_test.gd`. **Change 2 done** too: `simulation/physics/MovementModel.gd` (reaction, acceleration to top speed, shuffle or run, a lunge that costs the touch) is shared by the planner and every reach the engine judges, only hitters who can get to their approach in time are set, and the approach spans the pass and the set; the median hitter now needs 3.1 m/s, not 6.6. Calibration moved: blocked 22.6 % → 24.5 %, reception errors 4.2 % → 8.2 %, aces 8.8 % → 11.4 % of points (for M10b; numbers in the doc). Tests: `tests/physics/movement_model_test.gd`. **Change 6 done** too: receivers move on their read of the serve (in or out first). Waypoints done as well: the timeline carries each player's planned path between contacts and the playback follows it.

**Plan as written.** Before fixing movement (R2b found players metres away from the ball at their own touches), examine how the legacy code moves players: `Scripts/MatchScene/Athlete.gd` (movement, dig platform, jump timing, transitions) and the state machines in `Scripts/State/Athlete/` (pass, set, spike with its run-up, block, defend, cover, free ball, transition, chill), and write down what each does well or badly against the new `PlayerMovementPlanner`. Take into account what has been decided since: movement belongs in the sim and is decided there, with every random roll through the injected RNG, and graphics only read the record (AGENTS.md rules 2–4; the legacy nodes move themselves every frame, which the sim must not copy, and docs/animation.md §1 notes their hands chase the live ball); positions are planned in team-relative space and converted only through `CourtGeometry` (never flip x alone or use `abs(x)`), and the symmetry test must keep passing; behaviour comes from roles (M5, [docs/role-model.md](docs/role-model.md)) and perception (M3b), so a player moves on what they read, not on the true ball; the spike contact comes from the jump physics and the hitter adjusts to an imperfect set ([docs/spike-contact.md](docs/spike-contact.md)); reachability is judged by moving then jumping in the time available (the M3b blocker fix); and the replay must let a presentation place each athlete at a contact without accumulated state (docs/animation.md §2's contact planner works backwards from known contacts, docs/replay-viewer.md §2's playback is a pure function of time). Decision 21 applies by analogy: take the model, not the node. *Done:* a written comparison (a short doc in `docs/`) and a list of changes for the movement planner, agreed with the user before the code changes.

## Phase 2: Replay and presentation

### R1 · Match event timeline schema
*done · 2026-12-02*

**Summary.** `MatchTimeline` v1 of `TimelineEvent`s, hashed, covering touches and every non-touch event.

**Landed.** Done, additively. `simulation/replay/MatchTimeline.gd` (schema v1, `to_dict`/`from_dict`, `content_hash`) of `TimelineEvent`s (time on a match clock, type, cause, set, rally, score, team, actor, ball as origin + velocity + gravity scale + duration, every player's position, facing, action and intent, and details). `MatchTimelineRecorder` appends to `MatchSimulation.timeline` as the match plays: coin tosses (match and deciding set), lineups, side switches (between sets and at the deciding-set switch), every decision-point event (commands, libero replacements, removals, incomplete/default), each rally's line-up and touches, points, set and match ends. Player snapshots now carry `athlete_key`, so the seeded fingerprint's hash changed while every score and rally count stayed the same. **Not yet done:** the debug UI and `CourtMiniMap` still read the old per-rally dictionaries and `_snapshots_for_rally_steps`; switching them over belongs with R2/R3, where the UI can be checked by eye (still open: R3). Tests: `tests/replay/timeline_test.gd`. *Since:* R3 moved the debug scene onto the timeline and removed `_snapshots_for_rally_steps` and `CourtMiniMap` (2026-12-05).

**Plan as written.** Define a versioned `MatchTimeline` made of `TimelineEvent`s. Each event has a time, type, cause, ball state (trajectory parameters, not sampled positions) and a snapshot of every player (position, facing, action/intent, e.g. "reacting to block", "jogging to bench"). It covers events that aren't touches too: coin tosses (match and fifth set), lineups, substitutions, libero swaps, timeouts and side switches. It replaces the ad-hoc dictionaries and the step-message alignment in `_snapshots_for_rally_steps`.

### R1b · Text replay printer
*done · 2026-12-02*

**Summary.** `TimelineTextPrinter` and `tools/replay/print_match.gd` print a match from its timeline.

**Landed.** `presentation/text/TimelineTextPrinter.gd` reads only the timeline and prints every event, with where each player was and what they were doing for each serve line-up and touch; `tools/replay/print_match.gd` prints a seeded match. It already shows a movement-planner quirk: blockers' jump positions can be up to about 1.3 m across the net, which matters for M6b's centre-line rule.

**Plan as written.** Add a headless printer that turns a `MatchTimeline` into a readable log of each key step and where every player was. This is the first presentation layer and the main debugging tool for agents. *Done:* a test prints a full match from a seed.

### R2 · 2D replay helper
*done · 2026-12-03*

**Summary.** `TimelinePlayer2D` / `TimelineCourt2D` at real proportions: play, step, scrub, speeds. The debug scene's old minimap is R3's.

**Landed.** Done, 2026-12-03, as a new player beside the old minimap. `presentation/match/TimelineCourt2D.gd` draws one instant from `MatchPlaybackController.state_at()` at the court's real proportions (18 × 9 m with the free zone, net vertical; the old minimap's half-scale depth is gone): players in team colours with liberos in yellow, a facing tick and the current event's actor ringed, the ball with its shadow and height, and the dotted ground track of the flight it is on (`state_at()` now also returns that `flight` event). `presentation/match/TimelinePlayer2D.gd` adds play and pause, stepping event by event, jumping rally by rally, speeds from 0.25x to 8x, a scrubber, the score and the current event in the text printer's words; keys are space, left/right and shift+left/right. Several events share a time (coin toss, lineups), so stepping and rally jumps go by event index (`MatchPlaybackController.seek_to_event()`). `tools/replay/view_match.gd` opens a seeded match in it (and saves a screenshot with `--at` and `--screenshot`); the debug scene's new *2D Replay* button opens the match so far. **Not done:** the debug scene's step-through view (*Next Rally Step*, *Replay Last Point*) still uses `CourtMiniMap` and the old per-rally dictionaries; retire both with R3's scene move (*since* done in R3, 2026-12-05). Seen in passing: two players of a team sometimes stand on the same spot between touches (seed 7, rally 2), for the movement planner (open: R2b.1). Tests: `tests/replay/timeline_player_test.gd`.

**Plan as written.** Turn `CourtMiniMap` into a timeline player that steps event by event (play, pause, scrub) and draws players and ball. It reads only the `MatchTimeline`. Its job is to show what the sim is doing without needing the 3D work.

### R2b · Revisit the 2D replay player
*done · 2026-12-03 · added 2026-12-03 at the user's request*

**Summary.** Ball drawn at its ground position; the toucher gap traced to the planner and fixed in M12. Open: R2b.1.

**Landed.** The ball is now drawn over its ground position, on its track, with its height shown by size (up to 2.2 times at 6 m) and the label, plus a faint floor-size ring (2026-12-03, checked by screenshot under xvfb). Diagnosed 2026-12-03 in [docs/movement-review.md](docs/movement-review.md) ROADMAP.md: (1) a touch's player snapshot is taken when its flight ends, not at contact, which alone halves the receive and dig gaps; (2) the planner plans the phase after each touch, so the attacker's run-up and jump happen after the attack, putting the attacker about 5 m from the ball at contact; (3) the receiver runs to the pass target; (4) movement and resolution use different models. The fixes are M12's proposed changes 1–5.

**Plan as written.** Player movement doesn't line up with the ball. Measured on seed 7 (40 rallies), the toucher's recorded position at their own touch is far from where the ball leaves: median 3.3 m for serves, 3.8 m for receptions, 4.8 m for spikes and 4.5 m for digs (sets 0 m, blocks 0.7 m). So it is mostly not the drawing. Find which layer is at fault, in this order: (1) the timeline: whether the player snapshot attached to a touch is taken before players move (at plan time) rather than at contact (`MatchTimelineRecorder._players_from_context`); (2) the controller: `state_at()` moves players in a straight line from one snapshot to the next, so nobody is at the ball between snapshots; (3) the sim itself: whether `PlayerMovementPlanner` actually brings the player to the contact point (see M12). Then make the timeline carry each toucher at the contact point at contact time, with a test that the toucher is within reach of the ball at every touch. Also in this pass: the ball is drawn 0.25 × its height up the screen as a pseudo-perspective, which itself shifts it away from the player (draw it at its ground position and show height by size and label instead); two team-mates sometimes stand on the same spot between touches (seed 7, rally 2); and retire `CourtMiniMap` and the debug scene's step-through view.

### R2b.1 · Check whether team-mates still stand on the same spot
*done · 2026-12-05*

**Summary.** `tools/replay/teammate_gaps.gd` measures it (still common: R2b.2); a ball landing no longer puts its last sender in the other half.

**Landed.** `tools/replay/teammate_gaps.gd` samples a seeded match's replay through `MatchPlaybackController.state_at()` every 0.1 s and counts, by the event on show, how often two players of one team are closer than a distance. On seeds 7 and 8 (full matches): 35 % of samples have two team-mates within 0.5 m and 7 % within 5 cm, most after a set (61 % within 0.5 m), a reception (52 %) or a dig (45 %), and least after a serve (7 %). The worst cases are exact: after a dig, two or more players are sent to the same point on the centre line of their half (for example both to (6.90, 0.00), and four of six on z = 0), so the cause is the movement planner's transition and cover targets (`TeamStrategy`'s `receive_transition_local`, `attack_cover_local`), not the drawing. That is R2b.2. **Fixed on the way:** `RallyEngine._record_ball_touch()` placed the actor of every outcome at the ball (M12 change 1), including a `landing`, whose actor is only the last to send the ball, so at every kill or ball out the spiker was drawn where the ball came down, often deep in the other half (92 and 98 snapshots on seeds 7 and 8). A landing now places nobody; scores and rallies are unchanged, since a landing ends the rally. Tests: `tests/replay/player_sides_test.gd` (nobody more than 1 m into the other half; it fails without the fix).

**Plan as written.** Check whether two team-mates still stand on the same spot between touches (seen on seed 7, rally 2, before M12).

### R2b.2 · Keep team-mates off the same spot
*done · 2026-12-05*

**Summary.** Off-ball players keep 1 m from each team-mate's goal; replay samples with two within 0.5 m fell from 35 % to 13 %.

**Landed.** The cause (R2b.1's probe): role targets coincide. `TeamAttackStrategy.attack_cover_base_local()` comes from the role's transition spot, so two players of one role, or an opposite and an outside, get the same base (both (4.1, −1.7)); cover buckets and the clamps at the court's edge do the same. Rather than retune every role table, `PlayerMovementPlanner._spread_team_goals()` runs after each team's phase is planned: in court order, a player on an off-ball ground move (`SPREADABLE_STATES`: transition spacing, cover, defence after the block, defensive reads, readjusting, recovering from a pass) whose goal is within `MIN_TEAMMATE_SPACING` (1 m) of a goal already taken moves to the nearest spot in steps of 1 m that isn't (team-relative, kept 0.5–8.5 m off the net and inside the sidelines, so both ends mirror) and their move is planned again. Ball players, hitters, setters and blockers are never moved, and claim their spots first. Measured with `tools/replay/teammate_gaps.gd` on seeds 7 and 8: samples with two team-mates within 0.5 m fell from 35 % to 13 %; the worst pairs (two players on the same transition spot) from 183 to 4 snapshots; what remains is mostly in motion, or a quick hitter next to the setter. The M10 calibration report (30 matches) moved only within its noise (kill rate 46–48 %, side-out 64–68 %, 0.38 digs per rally either way). Tests pass, the court symmetry test included.

**Plan as written.** Team-mates share a spot: the movement planner sends several players to the same transition or cover point (35 % of replay samples have two within 0.5 m; worst after sets, receptions and digs). Spread the targets in `TeamStrategy` and measure with `tools/replay/teammate_gaps.gd`.

### R2c · Match log beside the 2D court
*done · 2026-12-09*

**Summary.** Every intention, read, rule check, roll, ball flight and movement as collapsible lines, muted by team, phase, type, player or result.

**Landed.** The sim writes notes as it decides (`simulation/rally/RallyTrace.gd`, in `RallyState.trace`), only when `record_detail` is on: the serve plan and its draws, who takes the ball, the set options and their weights, the block plan, the attacker's spots, every roll, the rule checks, the players' condition, the bench's calls and where all twelve players are going. `MatchTimelineRecorder` puts them on the events as `TimelineEvent.trace` and `facts`, which are in memory only: saves, streams and hashes are unchanged, and a match loaded from a save shows what its events hold, without the choices and rolls. `presentation/text/MatchLog.gd` turns a timeline into messages and filters them; `presentation/match/MatchLogPanel.gd` is the terminal box, in `TimelinePlayer2D` (beside the court, or under it when narrower than 1,100 px), so the live match, the replay tool and the debug harness all have it. It shows nothing later than the clock. `print_match.gd -- --log` prints the same headless, and `view_match.gd -- --open-steps` opens every step. Tests: `tests/replay/match_log_test.gd`. The fingerprint probe is unchanged. `bench_match.gd`, one run each: detail 23.0 to 27.7 ms a rally, background 9.3 to 10.0.

**Plan as written.** (User, 2026-12-09.) In the 2D view, say what happens at every decision point in a dedicated terminal-like box: phase, team, player, intention and execution with its roll, then the ball struck and every player's position and where they are moving to. Collapsible, with message types muted or unmuted by their common attributes, and everything the sim processes shown.

### R3 · Presentation adapter scaffold
*done · 2026-12-02 → 2026-12-05*

**Summary.** `MatchPlaybackController`: pure `state_at(t)`, seeking, growing timelines; the debug scene shows rallies through it, and `CourtMiniMap` and the step-through view are gone.

**Landed.** Controller done. `presentation/adapters/MatchPlaybackController.gd`: a clock over a `MatchTimeline` with play, pause, speed (negative plays backwards), seek, step, `event_reached` and `time_changed` signals, and `state_at(t)`, a pure function of the timeline giving the current event, score, the ball on its trajectory and every player moved between snapshots (the R8 rule: seeking and playing agree, tested). It follows a timeline that grows while it plays (seam 6). **Not done:** moving `simulation_scene.gd` and `CourtMiniMap` onto it, which needs the UI checked by eye; that and R2 go together. Tests: `tests/replay/playback_controller_test.gd`.

**Landed (2026-12-05).** The debug harness moved to `presentation/debug/` (`SimulationScene.tscn`, `simulation_scene.gd`, `CourtLineupView`), so `simulation/` has no UI left and the boundary test exempts nothing. Its court is now an embedded `TimelinePlayer2D` over the match's own timeline, which after *Play Point* or *Play Set* learns the new events (seam 6) and plays the last rally from its first event; the separate *2D Replay* window went with it. Retired: `CourtMiniMap`, the *Next Rally Step*, *Replay Last Point* and *Next Replay Frame* buttons, the replay text panel, and in `MatchSimulation` `next_rally_step()`, the step queue (`pending_rally_steps`, `pending_court_snapshots`, `pending_serve_plan_locked`), `_build_pending_court_snapshots()` and `_snapshots_for_rally_steps()`; whether a rally is prepared but unscored is now `pending_rally_result`. The per-rally replay payloads (`rally_replays`, a point's `"replay"`) stay: tests and saves read them. A stray 40-pixel shoe texture in the scene, which failed to load in the cloud, is gone too. The status text, lineup view and strategy panel still read the live match: they are sim debugging, not replay. Checked by eye under xvfb with the new `tools/debug/sim_scene.gd`. Tests: the step-through test went with `next_rally_step()`; the rest pass.

**Plan as written.** Fill `presentation/adapters` with `MatchPlaybackController` (a clock and the current record), which emits events to views. `simulation_scene.gd` becomes a thin debug UI on top of it.

### R6 · Live "watch" mode
*done · 2026-12-03*

**Summary.** Live match day in the hub: rally by rally on the 2D court, between-rally calls, assistant cover. Open: R6.1.

**Landed.** Core done, 2026-12-03: `CareerLoop.begin_match_day()` sets the human club's match up unplayed, the screen plays it a rally at a time (`sim.play_point()`, the timeline growing as it goes), `submit_match_command` takes the manager's between-rally calls as plain `MatchCommand` data for their own team only, and `finish_match_day` plays any rest and puts the result into the season. A match the manager doesn't watch is coached by their AI assistant (`MatchSimulation.assisted_slots`); before, a human team's unwatched match had no timeouts or substitutions at all. Tests: `tests/world/career_loop_test.gd`. **Screen done** too: the hub's "Watch live" opens `presentation/career/LiveMatchView.gd`, which plays a rally, plays it back on the 2D court (the timeline growing, `TimelinePlayer2D.timeline_grew`), then waits for "Next rally" or runs on with "Auto"; between rallies the manager calls a timeout or a substitution; the score and sets, the rotation on court, serving or receiving, and timeouts and substitutions left stay in view, and the box score shows at full time; "Finish" (or "Continue") hands the rest to the assistant. Checked by screenshot (`tools/career/hub.gd --live=N`). Tactic changes for the rest of the match (the match's own strategy copy, so the club's saved tactics stay) and swapping the acting libero are on the screen too. "Stats" shows the box score so far during the match. **Not done:** re-hosting the legacy panels' layouts (the calls themselves are all on the screen).

**Plan as written.** Simulate one rally, play it back, then wait for commands before the next. Show score, rotation and stats overlays. Re-host the legacy match UI panels (lineups, subs, tactics) so they talk to M7's command queue. **Multiplayer seam (multiplayer seam 6):** play a timeline that grows while it plays.

## Phase 3: World model

### W1 · Data-driven nations
*done · 2026-12-02*

**Summary.** `Data/nations.json` (222 nations) read by `NationCatalogue`. Open: W1.2.

**Landed.** Done except the data only you can supply. `Data/nations.json` (222 nations, generated from `nationsAndPop.txt`, which legacy code still reads): id (IOC, else FIFA), name, continent, confederation (by continent; Israel in CEV, Kazakhstan in AVC, Oceania and Antarctica in AVC), population, IOC and FIFA codes, and `iso`, `gdp_per_capita` and `volleyball_culture` left null: `NationData` then uses neutral defaults (GDP 10,000, culture 0.5) and flags them. `name_region` is the continent; there are no regional name lists yet. `NationCatalogue` loads it. **Needs you:** GDP, culture values and ISO codes; whether England, Scotland, Wales and Northern Ireland should stay alongside Great Britain. *Since:* W1.1 (2026-12-08) filled the data in, and decision 68 keeps all five.

**Plan as written.** Convert `nationsAndPop.txt` to structured data (JSON or `.tres`) with an ISO/IOC code, continent/confederation (CAVB, AVC, CEV, NORCECA, CSV), population, GDP (for gate takings and naturalisation) and a **volleyball-culture factor**. Keep Antarctica (pop. 3,000). The GDD groups it with Oceania and Asia as one of "five continents". Add a name-pool region per nation; currently first and last names are one global list.

### W1.1 · Nation data
*done · 2026-12-08*

**Summary.** GDP per capita (PPP), ISO codes and a results-based volleyball culture for every nation. Open: W1.3 (since done).

**Landed.** 2026-12-08 (decisions 67, 68). `tools/nation_data/nation_inputs.csv` holds the raw figures and `build_nations.py` turns them into `Data/nations.json`; docs/nation-data.md has the formula, the sources, their weak spots and which competitions Great Britain plays. Antarctica and the Penguins keep the default GDP. Chile's population was 170,499 and is now 18,729,160 (also in `nationsAndPop.txt`). The strongest national squads in a default world (seed 91) were India, Pakistan, China, Indonesia and the USA, and are now Brazil, the USA, Italy, China and Poland; the world is 8,098 athletes and 535 clubs (8,627 and 559 before). `WorldGenerator.BUDGET_PER_GDP` went from 60 to 20, because with real GDP the median club spent only 26 % of its budget on wages; it is 63 % again. Two things the new data brought up: the hub said "No match scheduled" for a club resting in a league with an odd number of clubs, and now says it rests; and `lifecycle_test`'s age-band tolerance was inside the sampling noise of its 300 athletes (the old data broke it on 4 of 8 seeds), so it is 0.08, not 0.05. Tests: `tests/world/world_generation_test.gd`, `tests/presentation/career_hub_test.gd`.

**Plan as written.** Nation data from the user: GDP per capita, volleyball culture and ISO codes for each nation, and whether England, Scotland, Wales and Northern Ireland stay alongside Great Britain.

### W1.3 · Great Britain at the Olympics only
*done · 2026-12-10*

**Summary.** Great Britain has no clubs, league, players or ranking; a qualified home nation puts it in the Olympics, with a squad from all four; the home nations play everything else, the European Games included (decision 68).

**Landed.** `NationCatalogue.GREAT_BRITAIN`, `HOME_NATIONS` and `is_olympics_only()`. `WorldGenerator` skips Great Britain, so a new world gives it no athletes, clubs, league, national team or manager (the UK's people are no longer counted twice); it stays in the nation data for its name. `InternationalCircuit`: `_ranked_nations()`, `seed_ranking()` and `_eligible()` leave it out, so it enters nothing by ranking, membership or confederation; the Olympic entrants (`_with_great_britain()`) replace every qualified home nation by one Great Britain place where the first of them stood and fill the places left from the ranking without home nations; a home nation drawn to host the Olympics hosts as Great Britain; Great Britain is seeded as its best home nation. Its squad, `great_britain_team()`, is picked like a national team from the home nations' players (and Great Britain's own, in an older world), less those who declined: `NationalCallUps.call_up_combined()` asks the best 30 of them, with the Olympics' decline chances. Like a second team it is built when it plays, not kept. Its Olympic results give nobody ranking points. `CalendarClashes.squad_clubs()` counts its players' clubs, and the call-up news names the human clubs' British players called up for Great Britain. **The European Games now take the home nations** (decision 68: "Great Britain plays the Olympics and the home nations everything else"); C5.1 had them play as Great Britain, from docs/nation-data.md's inference about real entries. **Older saves** load as they are: Great Britain's clubs, league and players stay (docs/done-when.md Q3), but its ranking points are dropped when the circuit loads, it gives up a VNL place to the best-ranked nation outside on the next competition, and it plays only the Olympics, for its home nations. `tools/world/run_international.gd -- --years=4` plays 2025–2028 in under 3 s a year (no home nation qualified for 2028, so Great Britain didn't play; Northern Ireland reached the VNL). Tests: `tests/competition/great_britain_test.gd` (no clubs, players, league or ranking in a new world; two qualifiers take one place and the next nation fills the spare; none qualified, no Great Britain; a home nation hosting; the squad from more than one home nation; an Olympics played with Great Britain unranked; over 2025–2028 only the Olympics has Great Britain (slow); an older world and circuit follow the rule), `tests/competition/international_circuit_test.gd` (the European Games take the home nations, never Great Britain).

**Plan as written.** Great Britain plays the Olympics and the home nations everything else. A home nation that qualifies qualifies Great Britain, which takes one place however many of them do; the squad is picked from all four nations' players. Great Britain has no clubs, league or players of its own (now it has, counting the UK's people twice) and no ranking. Saves made before this must still load. *Done when:* in a seeded Olympic year no home nation plays the Olympics, Great Britain plays there only if one of them qualified, and no other competition has Great Britain in it.

### W2 · Talent pool model
*done · 2026-12-02*

**Summary.** `TalentPoolModel`: pool size and mean skill from population and culture.

**Landed.** `simulation/world/TalentPoolModel.gd`: pool size from the square root of population and culture (at least 90, at most 1,400), mean skill from the log of population and culture; `pool_for()` is the interface A5 overrides. `AthleteGenerator.generate_for_nation()` draws base skill from the pool, ages from a pyramid peaking at 25, and sets `AthleteStats.nationality_id`. First-guess constants for P3.

**Plan as written.** Size each nation's pool and its average strength from inputs (population, volleyball culture, and later societal factors) behind one interface, so they can evolve over time. Every nation keeps a league and national team, the Vatican included, however unrealistic. Generate athletes with `AthleteGenerator` using a skill distribution, age pyramid and nationality.

### W3 · Clubs & leagues
*done · 2026-12-02 → 2026-12-03*

**Summary.** `WorldGenerator` builds clubs and league pyramids at a scale (default 0.1; small nations play two-club leagues). Open: W3.1.

**Landed.** Done with placeholders. `WorldGenerator` gives each nation one club per squad's worth of athletes (at least one six-club league), in tiers of up to 12 (at most 4 tiers), each a C2 league format (top tier with 8-team play-offs). `ClubData` has a placeholder name ("<nation> VC <n>"), reputation (from its squad, 0-1 worldwide), budget (reputation x GDP per person x 60) and facilities; `LeagueData` has a foreign-player cap (3). Generation runs from `WorldBootstrapStage` only when `SimulationWorldState.generation_settings` is set (`WorldGenerationSettings`: scale, a subset of nations, sizes). Full world: 222 nations, about 67,000 athletes, 4,400 clubs, 460 leagues, in about 150 s headless then (27 s since A4 made national-team selection faster; `tools/world/generate_world.gd`). **Not done:** club names and cities (no data), promotion places beyond a default of 2 (open: W3.1). **Default world cut to a tenth (user, 2026-12-03), to speed up testing:** `WorldGenerationSettings.DEFAULT_SCALE` is 0.1, so a new world is about 20,300 athletes and 1,355 clubs, generated in about 9 s; scale 1.0 is still the full world. Smaller nations play smaller leagues (decision 44): at the default scale 162 nations have a two-club league, and the world is about 8,600 athletes and 560 clubs, generated in about 4 s.

**Plan as written.** Generate clubs (name, city, reputation, budget, facilities) and league pyramids per nation: tier count, teams per tier, foreign-player caps. Implement `WorldBootstrapStage`.

### W4 · Initial rosters
*done · 2026-12-02*

**Summary.** Best players to the best clubs, some abroad, the rest free agents.

**Landed.** Up to 10 % of each nation's best go abroad, never so many that its own clubs can't fill their squads, to the strongest clubs with foreign places; everyone else fills their own nation's clubs in order, best squads to the top; the rest are free agents (`world.free_agent_players`).

**Plan as written.** Use a simple initial assignment (best players to the best clubs, with some international movement) so the world starts in a plausible state. The real negotiation comes in E1.

### W4b · Backer and easter-egg injection
*done · 2026-12-03*

**Summary.** `Data/injections.json` places hand-made athletes, clubs and sponsors (Vatican Jesus, Venus Packaging). Open: W4b.2; the backers (W4b.1) are shelved.

**Landed.** Mechanism done, 2026-12-03, with one easter egg. `simulation/world/WorldInjections.gd` reads `Data/injections.json` (`WorldGenerationSettings.injections_path`, "" for none) after rosters are assigned and before national teams are picked. Athletes are generated like any other from an RNG seeded by their entry's id, then their `ratings` override the draw; they join the named club of their nation (else its top club), pushing the weakest out to the free agents, or become free agents. Club entries rename a generated club; sponsors go to `world.sponsors` for E3. `AthleteData.presentation_tags` carries flourishes for R5 (the sim never reads them). The file has Vatican Jesus (placeholder ratings, tagged `block_crucifix`, picked for the Vatican's national team) and Venus Packaging as the default sponsor. **Answered 2026-12-03:** the Penguins are the PEN nation itself (12 million penguins, not humans), so nothing more is needed for them; Vatican Jesus keeps his ratings. **Needs you:** the backers (the GDD's funding gimmick: people who fund the game appear as players in a minor professional league) — whether to keep the idea; the elephant stadium upgrade waits for E3's stadiums. Tests: `tests/world/injections_test.gd`.

**Plan as written.** Add a data file of hand-authored athletes, teams and sponsors placed into the world at generation. This covers the funding gimmick (backers become players in a minor professional league) and the easter eggs: Vatican Jesus, who blocks crucifixion-style; Venus Packaging as the default sponsor; the elephant stadium upgrade; the Linux-penguin "Penguins" team.

### W5 · National teams
*done · 2026-12-02*

**Summary.** 14 nationals picked by role fit at generation; A4 reselects them every year.

**Landed.** Done as generation. `WorldGenerator.select_national_team()`: 14 nationals by role fit (2 setters, 2 liberos, 2 opposites, 4 middles, 4 outsides; fewer outsides and middles for a smaller squad), into `world.national_team_by_nation`. National coaches are the default AI strategy. **Not done** then: re-selection over time (since done every year by A4), eligibility changes (naturalisation, still open in E2), and `NationalProgrammeStage`'s competition calendar (C5 built it in `InternationalCircuit` instead; the stage is still a stub, P4.2).

**Plan as written.** Implement `NationalProgrammeStage`: eligibility, selection of the best 12–14 by role, and national coaches as abstract AI.

## Phase 4: Calendar and competitions

### C1 · Calendar core
*done · 2026-12-02*

**Summary.** `GameDate` and `Calendar`: per-day buckets, simulation flags, stop events, `advance_until_stop()`.

**Landed.** Done, as a standalone core in `simulation/calendar/`. `GameDate`: dates as day numbers since 1 January 2000 (pure Gregorian maths, weekdays, ISO and readable forms). `Calendar`: today, `advance_day()` and `advance_until_stop()` (the G2 "continue" button), events as plain data in per-day buckets that are dropped once played, handlers per event kind, per-day simulation flags (the standing daily flags plus each event's: matches, training, condition, transfers, finance, youth, rankings), stop events (a human team's match), `schedule_rounds()` turning C2 fixtures into match days, and `to_dict`/`from_dict`. Not yet wired to the world: nothing creates a world calendar or plays its matches until C3. Tests: `tests/calendar/calendar_test.gd`.

**Plan as written.** Add an in-game date, a **daily** advance loop and an event queue. Each day gets a "what to simulate" flag set (the GDD's simulation flags), and the useful parts of legacy `ScheduledMatch`/`Tournament` are ported. Avoid one big central list that has items removed from it; the GDD names this as the slowest operation. Keep per-day buckets or indices instead.

### C2 · Competition formats as data
*done · 2026-12-02*

**Summary.** Points rules, standings and tie-breakers, fixtures, series, qualification and format presets as data; `CompetitionRunner`. Open: C2.1, C2.2.

**Landed.** Done, as pure logic in `simulation/competition/`. `PointsRule` (set score -> table points: FIVB 3/3/2/1, best of three, wins only); `Standings` (tables from plain results `{home, away, sets: [Vector2i]}`, so a default is an ordinary 0-25 x3 result; tie-breakers as data: wins, match points, set ratio, point ratio, sets won, head-to-head for exactly two level teams, then seeding); `Fixtures` (circle-method single or double round robin with byes, serpentine pools, knockout brackets with seeded byes); `Series` (best of 1/3/5, better seed at home in games 1, 3, 5); `Qualification` (top of pools, best n-th places compared per match, promotion and relegation); `CompetitionFormat` (stages as data plus the points rule, tie-breakers and the F8 `RulesProfile`; presets: league with play-offs, Olympics with best thirds and bronze, 32-team world championship, Pan-Am Games with 14-player squads); `CompetitionRunner` (plays a format through a `play` Callable; `simulated_play()` uses MatchSimulation with match-local seeds). Not covered yet: knockout draws that keep teams from the same pool apart (the bracket simply follows the qualifying order; *since* C2.1, 2026-12-05), the Olympic injury 13th (a squad rule for later), and dates (since given by C3's `SeasonSchedule`). Open: C2.1, C2.2. Tests: `tests/competition/competition_test.gd`.

**Plan as written.** Support round robin (single or double), pools to knockout, serpentine seeding, best-third-place qualifiers, play-off series (best of 3/5), promotion/relegation, and tie-breakers (match points, set ratio, point ratio). Points rules should be data too, e.g. 3-0 / 3-1 = 3 points and 3-2 = 2 + 1. Squad size is a rule (12, plus an injury 13th at the Olympics; 14 at the Pan-Am Games). Each competition names its F8 `RulesProfile` (squad size, liberos, substitutions, timeouts, sets and points), so a league, a youth event and the Olympics can each play by their own rules.

### C2.1 · Knockouts keep teams from the same pool apart
*done · 2026-12-05*

**Summary.** After pools, a knockout's first round swaps lower seeds so no pair comes from one pool.

**Landed.** `Fixtures.knockout_first_round_apart(seeded, pool_of)` starts from the seeded bracket and, for each first-round pair of two teams from one pool, swaps its lower seed with another pair's lower seed (the nearest in seeding first) when both pairs end up from different pools; byes never move, and a pair with nowhere to go stays. `CompetitionRunner` uses it for a knockout that follows a pools stage (`_pool_of()` reads the stage's pools); `CompetitionProgress` replays through the runner, so the live season and the circuits get it too. It is a fixed rule, not a random draw, so a seeded competition still plays the same. In the Olympic format the 3 v 6 quarter-final was always a pool rematch (the third pool's winner and runner-up); now it isn't. Only the first round: later rounds follow the bracket, and the FIVB's halves for pool winners and runners-up aren't modelled. Tests: `tests/competition/competition_test.gd` (`test_first_round_keeps_pools_apart`, the Olympic format).

**Plan as written.** Knockout draws that keep teams from the same pool apart (brackets follow the qualifying order now).

### C3 · Domestic season
*done · 2026-12-02 → 2026-12-03*

**Summary.** Leagues, cups, play-offs, promotion and relegation, played day by day on SuperLega-style dates (`LiveSeason`). Open: C3.1.

**Landed.** Machinery done; the full detailed season isn't affordable yet. `simulation/season/SeasonRunner.gd` plays every nation's league tiers (C2 formats with top-tier play-offs) and a national cup (`CompetitionFormat.cup()`), records tables and champions, and moves clubs between tiers (2 up, 2 down). (P2 since: background mode plus threads bring the estimate to about 26.5 hours on 2 threads.) Matches go through a `play` Callable: `detailed_play()` is MatchSimulation for every match (decision 4); `rating_play()` is a clearly labelled stand-in from squad strength for tests and previews. Timing (`tools/season/run_season.gd --detailed`): about 8.3 s per detailed match headless, so a full world's league season (~4,400 clubs, ~49,000 matches) would take about 113 hours. (Today a detailed match takes about 4 s, 1.5 s in background mode, and decision 39 plays in detail only the human managers' leagues.) That was the profiling result decision 4 waited for: P2 (threads, native core) and/or M11 (fast sim) come next for the world loop. Matches have dates since 2026-12-03 (`simulation/season/SeasonSchedule.gd`): the season is played ahead (each match has its own seed) and revealed on its day, as docs/technical-notes.md §1 plans; dates follow the Italian SuperLega since 2026-12-03 (user: real-world data): league rounds on Sundays from the third Sunday of October with a Wednesday round whenever the rest wouldn't fit before March, play-offs (best of five throughout) from the second Sunday after the last round with a game every three or four days, cup rounds on Wednesdays every three weeks from November and a Final Four on the first weekend of February, a human club's match days are stop events, and `table()` gives a league's table so far. Since then the career plays the season day by day (`simulation/competition/CompetitionProgress.gd`, `simulation/season/LiveSeason.gd`): each league tier and cup only has its next round slot on the calendar, every match is played on its day with the teams as they are then, the next slot is scheduled when one completes, and promotion and relegation are settled at the season's end; with the same teams it gives exactly SeasonRunner's league tables, champions and promotions (tested), while the cup is now drawn before the season. Not yet: clash checks with the international and club calendars (C3.1). Tests: `tests/world/season_test.gd`, `tests/world/season_schedule_test.gd`. *Since:* C3.1 (2026-12-05) keeps league and play-off days off the cup's days and stops the cup's Wednesday cadence at the Final Four.

**Plan as written.** Leagues and national cups for every nation, run with the detailed sim (note the time per season). *Done:* a headless one-season run produces tables and champions for all nations.

### C3.1 · Calendar clash checks
*done · 2026-12-05*

**Summary.** `CalendarClashes` finds clashes between the domestic, club and international calendars; the domestic calendar has none with itself. Open: C3.2, C5.5.

**Landed.** `simulation/calendar/CalendarClashes.gd` checks plain data: dated domestic matches (`domestic_matches()` from SeasonRunner outcomes and SeasonSchedule's dates, which LiveSeason shares), the club competitions' entrants (`club_entries()` from `ClubCircuit.history`), the national competitions' entrants (`international_entries()`) and which clubs each national team's players play for (`squad_clubs()`). The club and international competitions are each played on one day, so `SPANS` gives each its real length (first guesses from the 2024–2026 editions: Club World Championship 6 days, CEV Final Four 2, VNL 54 or 41 in an Olympic year, Olympics 16, World Championship 19, …). It reports four kinds: a club with two domestic matches on a day (`same_day`), a domestic match inside a club competition the club is in (`club_competition`), a domestic match of a club with a national team's player inside that team's competition (`national_team`), and a nation in two overlapping international competitions (`international_overlap`). It only finds clashes; nothing is moved. `tools/calendar/clash_report.gd` prints a season's spans and clashes. **Fixed on the way:** the cup final (the Final Four Sunday) fell on a league Sunday, and in small leagues already in their play-offs by February a play-off game could too (25 clubs on a full-scale subset world); the league and its play-offs now keep off the cup's days (its early-round Wednesdays, the Wednesday before the Final Four and the Final Four weekend, `SeasonSchedule.is_cup_day()`), and the cup's 21-day cadence no longer flags Wednesdays after the Final Four, which had pushed some play-off games back. **Found and left (they need a decision):** the Club World Championship (16–21 December) spans a league Sunday, so its entrants have a league match during it (6 on the default world, 28 on a full-scale subset with the African championship and the play-offs); in the year before an Olympics the Pan American Games (from 24 July) overlap the VNL (to early August) for the American VNL members (5). No `national_team` clashes: domestic seasons end by May and the national teams start in late May or June, though call-ups don't exist yet (C5.4). Tests: `tests/calendar/calendar_clashes_test.gd` (spans, each kind on hand-made data, the generated domestic calendar over three seasons, the cup cadence, squad clubs).

**Plan as written.** Clash checks between the domestic (`SeasonSchedule`), club (`ClubCircuit`) and international (`InternationalCircuit`) calendars.

### C3.2 · The league pauses for the Club World Championship
*done · 2026-12-05 · decision 53*

**Summary.** The championship is drawn at the season's start; nations with a club in it play no league round during it (decision 53). Open: C3.3.

**Landed.** `ClubCircuit.draw_club_world()` draws the Club World Championship's host and entrants when the season starts (`CareerLoop._start_season`, from the season just finished, as before) and keeps them in `drawn` (saved) until `play_competition()` plays it on its day with the same clubs. `LiveSeason.paused` (nation -> first and last days, saved with the season) holds its span (16–21 December, `CalendarClashes.span_of`) for each nation with a club in it, and `SeasonSchedule.skip_pauses()` moves a league or play-off slot that falls in a pause to the next slot after it; `SeasonSchedule.date_results()` and `CalendarClashes.domestic_matches()` take the same pauses, and `tools/calendar/clash_report.gd` applies them. The host is now drawn in October instead of December, so the career's random sequence moved (deterministic as before). On the default world the clash report now finds none; on the full-scale subset the Club World Championship's league clashes are gone and 20 remain: cup rounds on its first day (16 December) and the South American and African club championships against league and play-off days (C3.3, a question). Tests: `tests/calendar/calendar_clashes_test.gd` (the pause, the early draw played as drawn, the save).

**Plan as written.** Resolve club-competition clashes that `CalendarClashes` reports: the Club World Championship spans a league Sunday for its entrants. Postpone the entrants' matches, pause the league, or play on (the user chose to pause the league of a nation with a club in it).

### C3.3 · Every club competition pauses its entrants' calendars
*done · 2026-12-05 · decision 57*

**Summary.** All club competitions are drawn at the season's start; entrants' leagues pause for them, cups for the Club World Championship; no clashes left (decision 57).

**Landed.** `ClubCircuit.draw()` draws every club competition of the season at its start (C3.2's draw, widened; `draw_club_world()` now returns its first), keyed by the calendar year each is played in; the entrants are the same then as on the day, since each qualifies from the season before and the coefficients that seed it move only with continental matches. `LiveSeason.pause_for()` turns the draw into pauses: each nation with a club in a competition pauses its league and play-offs during it (`paused`), and for the Club World Championship its cup too (`cup_paused`, saved): a cup round in it moves to the first Wednesday after (`SeasonSchedule.skip_cup_pauses()`), which still comes before the next round three weeks on. `CareerLoop._start_season` uses both; `CalendarClashes.domestic_matches()` and `tools/calendar/clash_report.gd` apply the same pauses. On the full-scale subset (14 nations) the clash report now finds none (20 before), and the last domestic match is on 16 May, well before the season's end. Tests: `tests/calendar/calendar_clashes_test.gd`.

**Plan as written.** The Club World Championship pauses the league (decision 53), but a cup round can fall on its first day, and the South American (February) and African (late April) club championships meet league and play-off days. Pause those too, or let them clash? (The user chose to pause them.)

### C4 · Continental club competitions
*done · 2026-12-03*

**Summary.** Real-world club calendar via `ClubCircuit`: Club World Championship and the CEV, AVC, CSV and CAVB competitions.

**Landed.** Done with placeholders, 2026-12-03. `simulation/competition/ClubCircuit.gd` (kept as `world.club_circuit`) plays, from the domestic outcomes of the season just finished (`SeasonRunner.outcomes`), a continental club competition per confederation and the Club World Championship (on the dates of the real-world shape below), through `CompetitionRunner` with any club play Callable (the quick model or the play policy). *First version (replaced the same day by the real-world shape below):* each continental competition takes the holder, then each nation's top-league clubs in finishing order, three places for the three strongest leagues, two for the next five, one for the rest, up to 20 in pools of four; the **Asian Club Championship** mirrors the Asian national event: one club per nation, its league champion, in the order of the national teams' world ranking (association strength without one). The Club World Championship has the host nation's champion (the host drawn from each confederation's strongest league), the five continental champions and the strongest runners-up, 8 in all. New format `CompetitionFormat.club_championship(n)`: the continental championship's pools and knockout under the club game's rules (12 on the sheet). Places and seeding follow C6's club and association coefficients, with squad strength (the mean of the nation's top-tier clubs) standing in for the first year and breaking ties. `schedule()` puts the competitions on a `Calendar`; `tools/world/run_club_competitions.gd` plays seasons and prints the podiums (about 5 s a year on the default world). **Real-world shape (2026-12-03, user: follow real-world data):** `competitions_in(y)` is the club season starting in y: the Club World Championship on 16 December (host's champion, CEV 2, CSV 2, AVC 2, CAVB 1 from the season before's continental finals; the first season falls back to each confederation's strongest league), the South American (February, 8), African (late April, 16) and AVC (mid-May, 12, league champions) competitions, and the CEV Champions League (Final Four mid-May: holder plus 3/3/3/2/2/2 then 1 places, up to 32, a qualifying round for two places past the best 18, five pools of four, pool winners to the quarter-finals and the seconds and best third into play-offs, best of three for two legs). NORCECA has no men's club championship, so none. Each is played whole on its last day. **Not done:** clash checks with domestic fixtures (C3.1), and prize money for club competitions (E3). Tests: `tests/competition/club_circuit_test.gd`.

**Plan as written.** Champions League-style competitions, the Asian Club Championship (qualification mirrors the Asian national event) and the Club World Championship, with qualification from the domestic results.

### C5 · International calendar
*done · 2026-12-03 → 2026-12-06*

**Summary.** VNL (18 teams, Final Eight), Olympics, World Championship, continental championships, Asian and Pan American Games on real dates; squads called up for each competition, with declines. Open: C5.1–C5.3, C5.4.1, C5.4.2.

*Since:* C5.3 (2026-12-10) plays the VNL's preliminary round in weekly pools of six instead of one twelve-round stage.

*Since:* C5.1 (2026-12-10) adds the African Games and the other multi-sport games.

*Since:* C5.2 (2026-12-10): the Olympics' continental places go to the winners of continental Olympic qualifiers in January, not to the continental champions of two years before (who still take them when no qualifier was played).

**Landed.** C5.4, call-ups, 2026-12-06 (decision 66). Before each national-team competition every entrant calls up its squad afresh from all its players (`simulation/competition/NationalCallUps.gd`, picking by role as `WorldGenerator.select_national_team` does), keeping the team's identity; until now squads were chosen only at the year end. Players aged 29 or more among a nation's best 30 may decline: at 29, 10 % for the VNL, 15 % for a multi-sport games, 5 % for a continental championship, 2 % for the World Championship and none for the Olympics, rising each year older (to at most 60 %); first guesses for the balance pass. Whoever declined isn't in that competition's second team either (`InternationalCircuit.declined_now`), and the history entry keeps who declined (`"declined"`). The manager hears which of their players were called up (first or second team) and who declined. No national-team competition overlaps the club season (the clash report finds none for 2026–2028), so the rule that a called-up player misses his club's matches (decision 66) has nothing to apply to yet (C5.4.1, since done for the January Olympic qualifiers of C5.2); rest after a summer of national duty waits for A3's fatigue (C5.4.2). Tests: `tests/competition/international_circuit_test.gd` (call-ups and declines; the determinism test now restores the squads between runs), `tests/world/call_up_news_test.gd`.

**Landed.** Done for the Olympics, World Championship, continental championships, VNL, Asian Games and Pan American Games, 2026-12-03; real-world formats and dates since the user's answer that day: the VNL with 18 teams, twelve matches each and a Final Eight from 10 June (20 May in Olympic years); the Olympics from 15 July; continental championships in even years with each confederation's 2026 shape (Europe 24 in pools of six, Asia 12, Africa 16, NORCECA 8, South America 6); the World Championship (now called the World Cup by FIVB) in odd years from 10 September; the Asian Games two years before an Olympics and the Pan American Games the year before. The VNL Final Eight's host (2026-12-04): drawn from the best-ranked 40 % of the members, it plays the Final Eight from whatever place it finished, taking the eighth (a round-robin stage's `host`). Not yet: the African Games, continental Olympic qualifiers. `simulation/competition/InternationalCircuit.gd` holds the national ranking (C6, seeded from each national team's starting six), the VNL membership and every competition's entrants, host, final ranking and champion, as plain data. `competitions_in(year)` gives the year's competitions and the start dates above (continental championships in early to mid September, from `InternationalCircuit.CONTINENTAL`), so an Olympics has continental champions from two years before and a World Championship from the year before. `run_year()` qualifies teams by the GDD's rules below, plays them through `CompetitionRunner` (the quick model for now: `quick_play()`), updates the ranking at each competition's match weight, then relegates the VNL's last place for the best-ranked outsider. New formats: `CompetitionFormat.nations_league()` (twelve matches each in one round-robin stage of 18, then the Final Eight with a bronze match) and `continental_championship(n)` (pools, then a knockout; each confederation's size and pools are in `InternationalCircuit.CONTINENTAL`). Hosts are drawn from the best-ranked 40 % of eligible nations. `schedule()` puts the competitions on a `Calendar`. `tools/world/run_international.gd` plays years on a world: the default world plays a year in 1–2 s. **Not done:** the other multi-sport games (C5.1), qualification tournaments (C5.2), the real VNL's weekly pools (C5.3), clash checks with club seasons (C3.1), national teams in the play policy (decision 39; with G1's national-team modes), and squad call-ups or rest (C5.4). **Seen in passing, for P3:** the strongest national teams are the most populous nations (India, Nigeria, Indonesia), because the talent pools (W2) weight population heavily and most nations have the default volleyball culture. Tests: `tests/competition/international_circuit_test.gd`.

**Plan as written.** Schedule these around club seasons, using the qualification rules written in the GDD:

- **Olympics** (every 4 years): host, continental champions from 2 years before, top 3 from the previous year's World Championship, and the top 3 in the rankings. Three pools of 4, with serpentine seeding; the top 2 plus the two best thirds go through to quarter-finals.

- **Continental championships** (every 2 years).

- **World Championship**: hosts, holder, top 3 from each continental championship, and the rest from the rankings.

- **VNL**: last place is relegated; the highest-ranked unrepresented team comes in.

- **Multi-sport games**: African, Asian, European, Pan American, Pacific, Arab and Commonwealth Games, and the Pan-Am event in August with 6–14 teams.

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

### C5.3 · The real VNL's weekly pools
*done · 2026-12-10*

**Summary.** The VNL's preliminary round is three weeks of three pools of six on the real editions' dates, each pool hosted by a member, in one table; clash checks see its weeks and Final Eight.

*Since:* C5.3.1 (2026-12-10): the career plays each week and the Final Eight on its own day.

**Landed.** `Fixtures.weekly_pools()` deals eighteen seeded teams into three weeks of three pools of six, as the real VNL has played since 2025: each team plays four of its pool's five others a week (`pool_of_six_rounds()`, four rounds of three matches), so twelve matches against twelve different opponents, nobody twice. Week 1's pools are the seeds dealt in a serpentine; weeks 2 and 3 each take one pair of week-1 pool-mates that didn't meet from every pool, arranged so no two teams meet twice and every pool of every week has the same seed total (a fixed construction, not a draw, so the same entrants give the same pools). `CompetitionFormat.nations_league()`'s first stage has `"weekly_pools": true`; `CompetitionRunner` plays it week by week (labels "week 2 pool B round 6", round numbers 1–12 running through the weeks, so `CompetitionProgress` and G0's tournaments still see twelve round slots) into one table, and keeps the pools in the stage output and `CompetitionSummary` (`"weeks"`). With other than eighteen teams (a small world, a custom tournament) it falls back to the first twelve rounds of a round robin as before. `InternationalCircuit.vnl_schedule(year)` gives the weeks' and Final Eight's dates, first guesses from the real editions as offsets from the VNL's start: weeks at +0, +14 and +35 days, five days each, the Final Eight from +49 for five days (2025 men's: 11–15 June, 25–29 June, 16–20 July, 30 July – 3 August); in an Olympic year +0, +14 and +28, six days each, the Final Eight from +37 for four days (2024). The women's real weeks are a week earlier; one calendar serves both. The VNL's history entry gains `"weeks"` ([{start_day, end_day, pools: [{host, teams}]}]) and `"finals"`; each pool's host is one of its members, drawn from the best-ranked 40 % (`HOST_POOL_SHARE`) of those that haven't hosted a pool that year (first guess; the Final Eight's host is drawn as before). Older saves' VNL entries have neither and show as before. `CalendarClashes.span_of()` takes the VNL's span from `vnl_schedule()` (the same 54 and 41 days as `SPANS`), and `international_entries()` gives a played VNL as its three weeks for every entrant and the Final Eight for its eight, so the gaps between weeks no longer count as national-team clashes. The Competitions page lists each week's pools, hosts and dates (`CompetitionsView.vnl_week_lines()`), and `tools/world/run_international.gd` prints each week's hosts. The VNL is still played whole on its first day in the career, like every national-team competition (C5.3.1), and the clash report still finds no national-team clash for 2026–2028, so C5.4.1 still waits for C5.2. VNL results differ from before for the same seed (new game keys). Tests: `tests/competition/competition_test.gd` (the pools' properties; the format's weeks, one table and twelve slots), `tests/competition/international_circuit_test.gd` (dates, hosts, page lines), `tests/calendar/calendar_clashes_test.gd` (clashes only within the weeks).

**Plan as written.** The real VNL's weekly pools (one twelve-round stage now); with C5.2's qualifiers, the first national-team events in the club season, which C5.4.1's call-ups then apply to.

### C5.3.1 · The VNL played week by week
*done · 2026-12-10*

**Summary.** In the career each VNL week and the Final Eight are played on their own days, each with a squad called up from the nation's registered list of 30; a save between weeks plays on the same.

**Landed.** `InternationalCircuit.schedule()` puts the VNL on the calendar as four events, one per preliminary week (`"part": "week"`, `"week"` 0–2) and one for the Final Eight (`"part": "finals"`), on their first days; `play_on_day()` plays an event's part (the career's `_on_international` calls it; a calendar from an older save has the single VNL event, played whole as before). The VNL's first week draws the Final Eight's host, calls the squads up (C5.4, with declines) and has each entrant register a list (`NationalCallUps.register()`: the squad, then its best other willing players, up to `REGISTERED`, 30, a first guess from the real VNL's longer list); each week then calls the squad up again from that list (`call_up_registered()`, by role as `call_up` picks, less anyone retired), plays its 36 matches and gives the ranking their points; the Final Eight calls up once more, plays and writes the history entry. Until A3's fatigue and injuries a week's squad changes only when the list does (players retiring at the year end on 30 June, between weeks), or after another competition between the weeks (the European Games) called the squad up for itself. The VNL in play is `vnl_live` (entrants, host, declines, registered lists, the preliminary results by game key, weeks played), saved with the circuit, so a career saved between weeks plays on the same. Each run goes through `CompetitionRunner` with the results kept so far; a later week's matches get a stand-in result that is never kept (fixtures don't depend on results). `play_competition()` (run_year, the tools) plays the VNL through the same steps one after another, so its results are as before: `run_international.gd -- --years=4` prints the same VNL podiums. A VNL of other than eighteen teams has no weeks and is played whole in its first week. The news gives each week's table leaders ("Volleyball Nations League 2027, week 1: NED top the table, ahead of CHN, JPN."); call-ups are news in the first week; news and call-up lines now name competitions by `InternationalCircuit.title_of()`. A career of 21 nations played to August 2027 and saved and loaded on 30 June, between weeks, finished the VNL. Tests: `tests/competition/vnl_weeks_test.gd` (four events on their days; a week is played on its day and nothing before; the same VNL as played whole; a save between weeks changes nothing; each week's squad comes from the list; without weeks the first plays it whole).

**Plan as written.** The VNL played week by week in the career: each preliminary week and the Final Eight on its own dates (it is played whole on its first day now, like every national-team competition), with a squad called up for each week from a registered list, as the real VNL allows.

### C5.4.1 · Called-up players miss club matches
*done · 2026-12-10 · decision 66*

**Summary.** A player called up for a national-team event in the club season (the January Olympic qualifiers) is out of his club's matches, quick and detailed, until it ends and back the day after; a club always keeps six; the news and Squad tab say who is away until when.

**Landed.** `simulation/competition/NationalDuty.gd` keeps the players away in `world.national_duty` (`{"athlete", "club", "team", "competition", "until"}`, saved with the world and restored on load; an old save has none). When the career plays a national-team competition (or a VNL week or Final Eight) whose span falls in the club season (from the league's first round to the season's end, while domestic matches remain: `CareerLoop._in_club_season`), `_send_on_national_duty` sends every player of its squads (national teams, second teams, Great Britain) who is at a club away until its last day: in the squad and paid but out of every lineup and match (`TeamData.unavailable`, as P6.1's suspensions: a starter means a new six, a bench player just leaves the bench), so quick matches (which read the six) and detailed ones (six and bench) both play without him. National-team events are now scheduled before the club matches of their first day (calendar order −1), so he misses that day's too, and a `national_duty_end` event the day after the span brings everyone back (an AI club picks its six again; a human's six stands, with him on the bench). Whatever was played ahead goes when squads change (P2). A player who declined isn't in the squad, so he plays for his club. A club is never left with fewer than six: the players called up last (entrants in seeding order, each squad in its order) stay once the rest are away. A player also suspended or waiting for a late registration stays out until all are done (`Suspensions._release` and `Registrations.release` check `NationalDuty.is_away`, and the other way round); one who leaves his club drops his duty (`Registrations.forget`); any duty left at the season's end lapses. The human club's news says who is away, with whom and until when ("Away at the CEV Olympic Qualifier until Monday 10 January 2028, missing our matches: …") and who is back; the Squad tab marks them ✈ and lists them with the date (`SquadView.away_text`); a lineup with one of them is refused ("is away with the national team"). In practice only the January Olympic qualifiers (C5.2) are in the club season: a six-nation career with detailed human matches played through January 2028 sent up to 69 players away and had none in a lineup. `CalendarClashes` still reports these as `national_team` clashes (18 for 2027/28 on the default world), now handled by the absences. Not done (out): compensation, postponing matches, clubs refusing. Tests: `tests/world/call_up_absence_test.gd` (he misses the club's matches and returns, a save keeps him away; a refusal keeps him at the club; every club can field six; no absence for a September event), `tests/world/call_up_news_test.gd` (the club is told the dates, the Squad tab shows them, a lineup with him is refused, back after the qualifier).

**Plan as written.** A called-up player misses his club's matches during the event (decision 66), once a calendar puts a national-team event in the club season. Done when a player on national duty is missing from his club's matches on those dates, quick and detailed, and back on the next (docs/done-when.md: unavailable for the event's span; a refusal keeps him at the club; a club short of six keeps the latest call-ups; the news and Squad tab say who is away and until when).

### C5.5 · Second teams at the Pan American Games
*done · 2026-12-05 · decision 54*

**Summary.** VNL members send their second teams to multi-sport games that overlap the VNL (decision 54).

**Landed.** `InternationalCircuit.play_competition()` checks each multi-sport games against the year's VNL (`CalendarClashes.span_of`): when they overlap (the Pan American Games from 24 July against the VNL to early August, the year before an Olympics), each VNL member enters as "<nation>/B" (`SECOND_TEAM_SUFFIX`) with `second_team()`: chosen like the national team (`WorldGenerator.select_national_team`) from the nation's players outside the national squad, best first, or the national team itself if there aren't six. The Asian Games (late September) don't overlap and keep national teams. `quick_play()` builds second teams on first use (locked, since round robins may play on threads), and the history keeps the "/B" ids, so the clash report no longer sees the VNL members in both; the Competitions page shows them as "BRA B". Tests: `tests/competition/international_circuit_test.gd`.

**Plan as written.** The Pan American Games overlap the VNL the year before an Olympics: send a second team, skip one, or move a date (the user chose a second team).

### C6 · Rankings
*done · 2026-12-02 → 2026-12-03*

**Summary.** FIVB-style national ranking; club and association coefficients for seeding. Open: C6.1.

**Landed.** Done for national teams. `simulation/competition/WorldRanking.gd`, modelled on the FIVB World Ranking: the points gap (x 8/1000) shifts a standard normal cut at -1.06, -0.394, 0, 0.394, 1.06 into the probabilities of 0-3 ... 3-0 (values -2, -1.5, -1, +1, +1.5, +2); the expected result is their weighted sum, and each team moves by (actual - expected) x match weight / 8, zero-sum. Match weights are data (friendly 10 up to Olympics 50); the constants should be checked against the current FIVB document (*since* C6.1, 2026-12-05: checked, with the 2026 weights and the winner's minimum). Club coefficients, added 2026-12-03 for C4 (`ClubCircuit`): 2 points a continental match won, 1 for each knockout match played and 2 for the title, kept per year; a club's coefficient is its points over the last five years and an association's is, per year, its clubs' points over how many it entered, summed. They decide the continental places and the seeding. The points are first guesses. Tests: `tests/competition/world_ranking_test.gd`, `tests/competition/club_circuit_test.gd`.

**Plan as written.** A national ranking points system (Elo-like or similar to the real one), plus club coefficients if needed for seeding.

### C6.1 · Check the ranking constants against the FIVB's documents
*partial (what is left is in ROADMAP.md) · 2026-12-05*

**Summary.** Method confirmed; 2026 weights and the winner's 0.01 minimum applied. Open: C6.1 (club coefficients), C6.2.

**Landed.** Checked `WorldRanking` against the FIVB's "World Ranking: how it works" and "Volleyball World Ranking Examples", Szczecinski and Roatis's analysis of the FIVB ranking (arXiv 2408.01603, 2024) and Wikipedia's "FIVB Senior World Rankings" (citing the FIVB Board decisions of 13 April 2025 and 27 February 2026). Confirmed: Δ = 8 × gap / 1000, cut-points ±1.06, ±0.394 and 0, result values ±2, ±1.5, ±1, points = (result − expected) × weight / 8, zero-sum. Changed: the weights to those in force from 2026 (World Championship 45 → 50, continental championships 35 → 40; new `continental_event` 30 and `zonal_event` 20 for later competitions; the unused `world_cup` and `world_championship_qualification` gone), and a winner never loses points: when the formula would, the winner gains 0.01 and the loser loses 0.01 (`MIN_CHANGE`). **Not done:** the club coefficients are still first guesses (no published target to check them against), and the FIVB counts neither friendlies nor multi-sport games, which still carry weights here (C6.2). Tests: `tests/competition/world_ranking_test.gd`.

**Plan as written.** Check the ranking constants against the current FIVB document; tune the club-coefficient points (first guesses).

### C6.2 · No ranking points for multi-sport games and friendlies
*done · 2026-12-05 · decision 55*

**Summary.** As for the FIVB (decision 55).

**Landed.** `WorldRanking.MATCH_WEIGHTS` gives `multi_sport` (the Asian and Pan American Games, which `InternationalCircuit` now enters under that kind instead of `continental_cup`) and `friendly` a weight of 0, and `apply()` leaves the points alone for a match of weight 0 (the winner's 0.01 minimum doesn't apply to a match that doesn't count). Tests: `tests/competition/world_ranking_test.gd`, `tests/competition/international_circuit_test.gd`.

**Plan as written.** The FIVB gives no ranking points for multi-sport games (Asian, Pan American) or friendlies; ours weighed them 20 and 10. Follow the FIVB? (The user chose to.)

## Phase 5: Athlete lifecycle

### A1 · Ageing & potential
*done · 2026-12-03*

**Summary.** `AgeingModel`: yearly growth to potential and decline; game read follows training age and never declines. Open: A1.1.

**Landed.** Done, 2026-12-03, as a yearly model. `simulation/athlete/AgeingModel.gd`: `age_one_year(athlete, age, rng)` and `age_world(world, day, rng)`. Physical attributes (jump with the reach heights, speed, stamina) grow until 24 and decline from 28; skills grow until 27 and decline from 30. Game read is the only attribute that never declines (user, 2026-12-03): it is experience, so it follows the athlete's *training age* (`AthleteData.training_age`, years of serious training since starting at 10–16) rather than their chronological age, a level from 0 to 1 (user, 2026-12-03; every reader of it was rescaled so behaviour is unchanged for the same reading ability) where each year of training closes about 3.3 % of the gap to 1, fast in the first years and ever more slowly for a whole career without reaching 1 (a cohort goes 0.24 at 17 to 0.61 at 37). Decline is a fraction a year that rises with each year past its start, so a 34-year-old declines faster than a 29-year-old. Growth closes an even share of the gap to F4's `potential` each year until 27 (a quarter of it as jump while physical growth lasts) and never passes it. Placeholder generator values give a cohort of 17-year-olds +22 cm of jump to 24, skills +10 to 27, then about −14 % jump and −9 % skills from peak to 37. `tools/athlete/ageing_curves.gd` prints the cohort curves. Not yet: height growth in teenagers, late bloomers (potential that moves) (*Since:* both landed with A1.1, 2026-12-10), and the daily calendar step, which A2 (training shapes the growth; it may also use training age for skills) and A4 (the yearly loop) bring. Tests: `tests/world/ageing_test.gd`.

**Plan as written.** Model development curves per attribute (physical attributes peak earlier than technical ones and game-read) and decline from about 28–30.

### A1.1 · Teenage growth & late bloomers
*done · 2026-12-10*

**Summary.** Teenagers grow to an adult height fixed at birth (reaches with them) until 19; about 6–7 % of a cohort bloom late, their potential rising. Open: A1.2.

**Landed.** Done, 2026-12-10. `AthleteData.adult_height` (saved) is fixed at birth: `AthleteGenerator` draws it with the same formula and rolls as before (so adults keep today's spread, mean 1.75 m, spread about 0.137 m), works out potential from the adult reach as before, then stands a teenager at his age's share of it (`AgeingModel.adult_height_share`; first guesses 0.93 at 14, 0.96 at 15, 0.98 at 16, 0.99 at 17, 0.996 at 18, 1 from 19, a boy's curve). Each year end `AgeingModel.age_one_year` grows the height to next age's share with no roll, and `AgeingModel.set_height` moves every reach height with it by the generator's factors (spike 1.25, block 1.2, dig 1/1.6, both set reaches 1.15); if the taller reach lifts the overall past potential, the potential follows. A 17-year-old grows about 2 cm. **Late bloomers:** from 18 to 23, each year has a 1 % chance (injected RNG) that potential rises by 4–10 overall points, and the growth years left let the athlete use it: 37 of a 500-strong cohort bloomed (`tools/athlete/ageing_curves.gd`, which now prints height and the bloomer count). **Old saves:** an athlete with no adult height (0) is taken as already grown: at his next year end his current height becomes his adult height (pre-A1.1 heights were all drawn as adult ones). `TeamUpload` doesn't carry the new field (an uploaded squad only plays). Soak (`tools/world/run_years.gd`, BRA/ITA/USA, scale 0.3, 10 years, seeds 1–3) against the code before: population and age bands as stable, mean overall within 0.7 of before; the national teams' top-14 mean ends between 0.7 lower and 4.9 higher by seed (late bloomers make a few stars; for P3, decision 64). `career_fingerprint_probe.gd` changes from the first line (generated teenagers are shorter, and ageing takes more rolls), as expected for a feature. Tests: `tests/world/ageing_test.gd` (`teenagers_grow_and_adults_do_not`, `reach_follows_height`, `adult_heights_keep_their_spread`, `late_bloomers_are_rare_and_seeded`, `old_save_athlete_counts_as_grown`); `lifecycle_test` (20-season soak included), athlete, save, world_save and the quick suite pass. Not done (A1.2): a girls' curve (the one curve is used for women's worlds too), early burn-out; growth injuries go to A3, and showing potential to the manager stays with scouting.

**Plan as written.** Players under about 19 get taller toward an adult height fixed at birth, taking the reaches with them; adults' heights overall stay as generated now; a small share bloom late, their potential rising by seed; the population stays stable (`lifecycle_test::test_twenty_seasons_keep_population_and_pyramid_stable`). Out: early burn-out, growth injuries, showing potential to the manager.

### A4 · Youth intake & retirement
*done · 2026-12-03*

**Summary.** `AthleteLifecycle.run_year`: ageing, retirement, academy intake, squad refills, national-team reselection; population stable over 20 years.

**Landed.** Done, 2026-12-03, with placeholders for contracts. `simulation/world/AthleteLifecycle.gd`: `run_year(world, year, rng)` ages everyone a year (A1), retires some, brings in the intake, refills squads and reselects national teams. The generator's age pyramid (normal around 25, now redrawn rather than clamped at 17 and 38, which had piled the tails onto the end ages) is the steady state, and both halves come from it: athletes enter at 17–25 (late developers too), as many at each age as the pyramid grows by there, times the nation's W2 pool size; those 19 and under come through a club academy picked by facilities (weight 0.5 + facilities), which lifts their skill by 5 per unit of facilities above the nation's mean. From 25, the retirement chance at each age is what the pyramid shrinks by there (all retire after 38), weighted by ability within the nation and ×1.5 without a club, normalised so the modifiers pick who retires, not how many. Clubs with room then sign their nation's best free agents, top tier first (a stand-in for E1/E2), and only changed squads repick lineups. Generated athletes now start lower by the growth they are expected to gain (`AthleteGenerator.expected_growth`), so worlds don't drift stronger as the young develop. Soak (`tools/world/run_years.gd`, 5 nations at scale 0.3, 20 years): population 987 → 996 (never off by more than 4 %), age bands within 3 points, mean overall +1.1; the national teams' mean rises about 3.5 over 20 years as stronger players stay longer, for P3 to look at. National-team selection was rewritten to compute each role fit once (same picks): full-world generation went from about 150 s to 27 s, and a full-world year end takes about 23 s. Tests: `tests/world/lifecycle_test.gd`.

**Plan as written.** Add yearly intake per club scaled by facilities and the nation's talent-pool inputs (W2), and retirement driven by age, ability and contract. *Done:* a 20-season soak keeps the population size and age pyramid stable.

## Phase 6: Economy and AI clubs

### E1 · Contracts & free agency
*partial (what is left is in ROADMAP.md) · 2026-12-04*

**Summary.** Wages and contract ends; AI clubs renew what they can afford; the human renews or releases in the Squad tab.

**Landed.** First version, 2026-12-04, for the playable game; numbers are placeholders: `simulation/economy/Economy.gd`. Every squad player has a wage and a last season (`AthleteData.wage`, `contract_until`); a player asks $19k a year at overall 50, 6 % more per point, less while young and a little less past 30 (fitted so the median club spends 70 % of its budget on wages). At the season end AI clubs keep their best they can afford (never dropping below ten) and the rest become free agents; the human club keeps the ones its manager renewed (Squad tab: Renew at their demand for one to three seasons, or Release, paying half the wages left), with a reminder in February, and the assistant keeps or signs enough to stay at ten. The year-end refill now signs only what a club can afford, and leaves the human club to its manager. **Not done:** negotiation beyond the demand, promises (playing time), happiness, agents.

**Plan as written.** Add wage demands, length, promises (playing time) and happiness. Implement `negotiate_contracts` using the TODOs already in `WorldBootstrapStage`.

### E2 · Transfers
*partial (what is left is in ROADMAP.md) · 2026-12-04 → 2026-12-06*

**Summary.** Transfers tab (sign, bid, loan), AI transfers at the season's end, per-league transfer windows, AI bids and loan requests, AI loans, options to buy.

**Landed.** First version, 2026-12-04: the hub's Transfers tab searches free agents or other clubs' players by role, overall and wage and shows their demand and value; Sign a free agent, or Bid for a player at their value (a club's best six cost twice that), within the squad size, the wage budget, the league's foreign-player cap and a reputation gap the player will accept; all as career commands. AI clubs buy from each other at each season's end (`Economy.ai_transfers`; *Since 2026-12-06, decision 62: in rounds, with no limit on a club's buys; see E5*): each AI club, strongest first and with a 50 % chance, may buy one player who beats its weakest starter by 2 overall from a club no more than 0.05 above it in reputation that hasn't sold this summer, at the asking price, if the fee is at most half its balance and the wage fits (releasing its weakest player when the squad is full); sellers keep 11 players; human clubs are never touched. A standard world sees about 130 moves a summer, in half a second; the biggest five fees and every move in or out of the human's league make the news. The reputation gap a player accepts was 8.0 on a 0–1 scale, so it never applied; it is 0.12. A tiny world's pool can run dry (the default test world, 6 clubs and 87 athletes, had no free agents after a season and shrank to 62 athletes by the fifth), so every squad below 10 now calls youngsters up from its academy when no free agent is left (`Economy.emergency_signings`); the intake at tiny scales is worth a look (P3). **Not done:** loans, AI bids for the human's players, naturalisation.

**Landed.** Transfer windows, 2026-12-04: `Data/transfer_windows.json` holds each nation's windows (user, 2026-12-04: published dates where a league has them, otherwise one window after the season that closes early enough for new signings to play the first round). Italy's are published (FIPAV's registration guide and the July 2026 Volley Mercato reports): the Volley Mercato 1–15 July, late summer registrations to 30 September (closing date assumed), and a winter window from 19 January to the end of the regular season; every other nation uses 1 July–30 September, two weeks before the league starts. No other league's dates were found (PlusLiga, the Turkish leagues and FIVB's transfer rules were searched). Each league keeps its windows (`LeagueData.transfer_windows`, saved), `TransferWindows` reads them, and the human manager's Sign and Bid are refused outside them (renewals and releases aren't); the career stops with news when a window opens and a week before it closes, and the Transfers tab says when it is open or opens next. AI clubs still do their summer business at the season's turn (30 June). **Not done:** Italy's late-registration rule (a domestic player registered after the Volley Mercato plays from the fourth round) is recorded in the data but not enforced, nor is the one extra registration each Italian team may make until 20 March; AI clubs don't use winter windows.

**Landed.** AI bids for the human's players, 2026-12-05 (decision 60: bids first, loans later): `Economy.ai_bids()` (pure) picks, with a 60 % chance per check, up to two AI clubs that want one of the human club's best eight players (the player beats their weakest starter by 2 overall), can pay the asking price (twice the value for one of the club's best six) raised by up to 25 % out of half their balance, and would be joined by the player (`signing_problem()`, with a full squad releasing its weakest player as the summer's AI transfers do, `make_room()`); nothing is bid while the human squad would drop to 11. `CareerLoop` asks when the human club's window opens and a week before it closes; each bid is news and waits in `pending_bids` (saved) until the window closes. The career commands `accept_bid` (the buyer makes room, `Economy.buy()` moves the player and the fee, other bids for them lapse, the sale is news) and `reject_bid` answer them; the Transfers tab lists the bids with Accept and Reject. A summer on a 0.3-scale Italian and Brazilian world brought 0 to 3 bids for a mid-table club, none for the strongest (nobody can afford its players or is close enough for them to accept). `tools/career/hub.gd --until-bid` continues until a bid arrives, for a screenshot (checked). Tests: `tests/economy/economy_test.gd`. **Not done:** loans (next), naturalisation, Italy's registration rules, AI winter windows.

**Landed.** Loans, 2026-12-06 (decision 61). `simulation/economy/Loans.gd`: the loans in force are plain data in `world.loans` (saved with the world), one per athlete. The borrower pays a loan fee (10 % of the player's value, 50 % more with an option to buy) and his whole wage (he sits in its squad); his contract stays with the parent, whose squad keeps a place for him (`Loans.squad_places()`, now used by `signing_problem()` and `make_room()`). A parent lends players aged 23 or under outside its best six; an option to buy at its asking price or more makes it lend anyone, for half the fee. An AI borrower takes a player who would start for it, or with an option a prospect up to 6 below its weakest starter, and makes room by releasing its weakest own player, as for a bid. Loans end at the season's end (`Loans.end_season()`, before the accounts): an AI borrower takes up an option if the player is now in its best six and the price is at most 80 % of its balance, and everyone else goes home; the human takes up an option at any time with `exercise_option`. A loaned player can't be bought, released or renewed by the borrower, and isn't lent on again. AI clubs lend their most promising young non-starter down to a less reputable club at the season's start with a 35 % chance (`Loans.ai_loans()`: 119 loans among a default world's 559 clubs, a mean reputation drop of 0.10, all back at the season's end); they ask to borrow the human's youngsters with the bids (`Loans.ai_requests()`, 30 % with an option at 1.2 times the value), as bids of kind "loan" that `accept_bid` and `reject_bid` answer. The career commands `loan_out` (to the most reputable club interested, or a named one) and `loan_in` work inside the transfer windows. The Transfers tab lists the club's loans (with "Buy" for an option), loan requests with the bids, and a "Your squad" search; a Loan fee and an Option to buy go with a Loan out or Borrow button. `tools/career/hub.gd --loan` loans a player out for a screenshot (checked). Tests: `tests/economy/loans_test.gd`. The numbers are first guesses.

**Landed.** Loan offers, winter windows and Italy's registration rules, 2026-12-06. *Loan offers:* AI clubs with players to spare offer the human club their young non-starters who would start for it (`Loans.ai_offers()`: at each window check with a 40 % chance, up to two offers from the best six candidates, some with an option to buy), as bids of kind "loan_offer" in the inbox and the Transfers tab; accepting one needs room in the squad (a full squad keeps the offer while it makes room). *Winter windows:* AI clubs buy in their league's windows that open from November on (`CareerLoop._schedule_ai_winter_windows()`, an "ai_winter_window" event on each opening day), from clubs whose own window is open that day, with 35 % of the summer's chance to buy (`Economy.ai_transfers()` gains buyer and seller filters and an activity factor; players on loan aren't for sale and loaned-out players keep their places); whatever was played ahead is thrown away (P2), and the manager hears of moves in their league. *Late registrations:* a window's `eligible_from_round` is enforced (`simulation/economy/Registrations.gd`): an Italian, or a player from an Italian club, signed or borrowed by the human club in Italy's late summer registrations (16 July to 30 September) is in the squad and paid but left out of every lineup and match (`TeamData.unavailable`) until the league's fourth round comes up, when `LiveSeason` releases him; a foreign player new to the league plays at once. The waiting registrations are saved with the world. *Extra registration:* a window may limit how many players a club signs in it (`max_signings`); Italy's one extra registration from 28 February to 20 March is in the data, and the AI market doesn't run in it. Tests: `tests/economy/loans_test.gd` (offers), `tests/economy/winter_window_test.gd`, `tests/economy/late_registration_test.gd`; `tests/economy/transfer_windows_test.gd` now expects Italy's four windows.

**Plan as written.** Add buying/loaning between clubs, transfer windows and foreign-player caps. Add naturalisation later: a player from a lower-GDP nation who signs in a richer one may naturalise, unless national-team pay or a move to another country stops it.

### E3 · Finances
*partial (what is left is in ROADMAP.md) · 2026-12-04*

**Summary.** Club balances: budget and league prize money in, wages out; fees move between clubs.

**Landed.** First version, 2026-12-04: each club has a balance (saved), starting at 30 % of its budget; a new world raises a club's budget where its squad's wages wouldn't fit (budgets grow with reputation in a straight line, wages faster); at each season end the budget comes in as income, with prize money for the league finish (up to 20 % of the budget for first, half as much each tier down), and wages go out; fees move between balances. The hub shows the balance, wage bill and room. **Not done:** sponsors (W4b's are in the world, unused), gates, facilities spending.

**Plan as written.** Add income and costs, with board expectations (`SeasonPlanningStage`).

- **Income:** sponsors, possibly with performance or composition clauses (Venus Packaging is the default); gate takings from stadium size, form, style of play, star popularity, local economy (PPP), weekday and whether it's a final; concession prices; prize money.

- **Costs:** wages, coach salary, stadium overheads and upgrades.

- **Staff:** physio, assistant coaches, fitness coach, scouts.

### E4 · Managers as entities
*partial (what is left is in ROADMAP.md) · 2026-12-03*

**Summary.** `ManagerData` for every club and national team: preferences, standing orders, career history; teams play their manager's way.

**Landed.** First part done, 2026-12-03. `simulation/world/ManagerData.gd`: id, name, nation, human flag and owner id (any number can be human, seam 2), reputation, a hidden temperament, tactical preferences (system, set distribution, front/back/middle/outside set preferences, block commitment, the setter-opposite double sub, libero style and count), strategic ones (youth vs stars, rest policy, contract style), standing orders as plain data (seam 7) and a career history of jobs. `apply_to(team)` writes the tactical preferences into the team's `TeamStrategy`, which is where the engine reads them, so a team plays its manager's way. World generation gives every club and national team a generated AI manager (`world.managers`, `world.manager_of`), and they save with the world. Two standing orders already shape the AI: the opponent run that brings a timeout and the jump capacity under which a tired starter is rested (`TeamStrategy.timeout_after_run`, `rest_tired_below`, defaults as before), and the manager's temperament gives the bench coach outbursts (P6). **Not done:** reading the strategic preferences (E5), real names, moving between jobs (since done in E6), and the questions in `docs/Just a note about managers and clubs.odt` (how roles fit signing and lineups; whether owners have stylistic goals), which are for the user. Tests: `tests/world/managers_test.gd`.

**Plan as written.** Each manager (AI or human) is a world entity with tactical preferences (systems, serve/attack style, sub habits) and strategic ones (youth vs stars, rest policy, contract style), plus reputation and a career history. Team behaviour is read from the manager, not the club. Reuse the `TeamLineupWeightProfile` concepts. Libero usage is one of these preferences (user, 2026-12-02): `TeamStrategy.libero_style` (auto, middle, weakest passer, dual, single) and `libero_count_preference` exist since M6 and move onto the manager here. **Multiplayer seams (multiplayer seams 2 and 7):** any number of managers can be human, and standing orders are stored on the manager as data.

### E5 · AI manager decisions
*partial (what is left is in ROADMAP.md) · 2026-12-03 → 2026-12-10*

**Summary.** AI managers pick the system that fits their squad before each season.

**Landed.** System choice done, 2026-12-03: `ManagerData.choose_system()` plays the system whose best lineup fits the squad better (RoleFit), leaning 3 % towards the manager's preference, so a 6-2 fan without two setters plays a 5-1; AI managers set their teams up again before every season in the career loop. Squad building, rest rotation and season goals wait for E1–E3 and A3.

**Landed.** Squads by preference, 2026-12-05 (decision 59, partly met): a manager's `youth_vs_stars` and `contract_style` now steer their club's business. `Economy.lean_of()` turns them into a youth lean (1 at youth_vs_stars 0, nothing from 0.5), a star lean (1 at 1) and long or short contracts, and `Economy.appeal()` rates a player as their overall plus, for youth, `YOUTH_GROWTH` (1.5) × their growth room (potential − overall). *Signing* (the summer's AI transfers): a youth-minded buyer also looks at prospects of 23 or under whose potential would be an upgrade and whose overall is within 6 of it, and takes the most appealing of up to eight candidates; a star-minded one buys more often (up to 90 % a summer, from 50 %) and spends up to 80 % of its balance on a fee (from 50 %). *Keeping* (contract ends): clubs keep whom they rate highest by appeal; youth-minded ones let players go from 28 (34 before), star-minded ones keep them to 36. *Contracts* run one or two seasons for short-contract managers, two or three for long ones. *Starting*: `TeamStrategy.youth_lean` (set by `ManagerData.apply_to`) gives prospects up to 6 fit points in `RoleFit.best_lineup()` (its new `bonus`). A neutral manager does business as before. Measured with the new `tools/world/manager_preferences.gd` (every manager made fully youth- or star-minded, alternately down the reputation order; year ends without matches) on the default world, seeds 3 and 8: after two year ends the youth-minded clubs are 0.3–0.5 years younger, start 22–26 % of players aged 23 or under against 16–17 %, and have more growth room; after five, 0.3–0.4 years younger and 34–36 % against 28–29 %. **Not met:** star-minded clubs aren't measurably stronger now (their starting six is level, and youth clubs' prospects catch up by year five): about 100 transfers a summer across 559 clubs, most clubs with little money, move squads too little; it needs a livelier market (E3's money, more signings) or a stronger lean, a question for the user. Letting the free-agent refill pick by preference too (`AthleteLifecycle`) made the world's age pyramid drift (lifecycle_test's 25-and-over band 0.30 → 0.36 over 20 years), so it was left out. Tests: `tests/world/manager_preferences_test.gd` (younger, more growth room and more young starters after three year ends, on a ten-nation world; checked on seeds 5–7); the summer market test now asks for at least three transfers (its seed gives three).

**Landed.** No cap on a club's summer buys, 2026-12-06 (decision 62). `Economy.ai_transfers()` ran one pass in which each AI club bought at most one player; it now runs in rounds: in each round every club still in the market may buy one player (with its manager's chance, 50 % neutral to 90 % star-minded), a club stays in while it keeps buying, and a seller sells at most one player a round; lineups are picked again between rounds, so the next buy must beat the new weakest starter. Money, squad size, wage room and the players' reputation rule are the only limits. A default world's first summer: 174 moves by 136 clubs, at most 3 by one club, in 0.4 s. `tools/world/manager_preferences.gd` over five year ends: star-minded clubs make 187 buys to youth-minded clubs' 108 in the fifth summer (118 to 74 before), and their starting six is 0.5 better at year 5 (54.1 to 53.6; it was 0.1 worse with one buy a summer), the best seven equal. So star-minded clubs are now stronger, but only slightly: what holds them back is money and wage room, and that a player moves only to a club at most 0.05 below his own in reputation. Every club's mean age falls from 28 to about 25 over the five years with or without this change (a lifecycle trend for P3).

**Landed.** Season goals, 2026-12-10 (decisions 65, 75 and 76). `simulation/career/SeasonGoals.gd` sets every club's league goal before the season from four criteria: where its squad's strength ranks it in the league, last season's place (in the same tier; a promoted club's form says stay up, a relegated one's go straight back up; none in a career's first season), where its reputation ranks it, and its manager's ambition (a new hidden `ManagerData.ambition`, 0–1 around 0.5, in the new `ManagerData.HIDDEN_FIELDS` with temperament; a human manager counts as neutral, and a manager from an older save as 0.5). Each club weighs them differently: squad 0.4–1.0, last season 0–0.8, reputation 0–0.6, drawn from (career seed, club id), so they need no save; the expected place is the weighted mean of the criteria's places, less up to 2 places (`AMBITION_PLACES`) for a fully ambitious manager at a club that listens fully (the ambition weight, 0–1). E6's rules turn it into the goal: the expected top two must finish there, the rest get one place of slack, nobody is asked for more than staying up. A club that weighs last season most, and finished lower than its goal would ask, states a conditional goal: "Finish 4th or better, or improve on last season's 9th" (decision 65's example). In one league an "or" of two places is met by the looser, so the goal's `target` is that place, and its `alternatives` keep both for the text and `SeasonGoals.met`. The goals replace `Board.expectations_for` (removed) in `CareerBoard.set_expectations`; `Board.judge` is unchanged in its numbers, names the goal in its reasons and reports `met`. Goals drive only the manager's job (decision 76): confidence, sackings, reputation and the offers as before. The news and hub say "goal" for "target". All numbers are first guesses (decision 64). Tests: `tests/economy/season_goals_test.gd` (agreeing criteria give E6's old targets; weights differ by club and repeat by seed; ambition and last season move the goal; promoted and relegated clubs; the conditional goal met or missed; goals from before this load and judge by their target; the career sets every club's goal, ambition is hidden and saves); `board_test`'s sacking test now checks that the next season's goals weigh last season. The career fingerprint probe's hashes change from the first stop (the news says "goal"; the counts of news and commands and the human's club stay the same).

*Since:* G4.4 (2026-12-11): after the season's system choice, a club's AI manager also keeps a system per league opponent (`ManagerData.plan_opponent_systems`).

**Plan as written.** Implement squad building, choosing a system per squad, lineup and rest rotation, and season goals, all driven by the manager's preferences. Season goals are set by decision 65's criteria and judge the manager, and nothing else for now (decision 76).

### E6 · Manager job market
*partial (what is left is in ROADMAP.md) · 2026-12-04*

**Summary.** Boards set league targets and sack; offers to a sacked or rising human; out-of-work AI managers rehired.

*Since:* 2026-12-10, the board's target is E5's season goal (`SeasonGoals`), set from squad, last season, reputation and the manager's ambition; `Board.expectations_for` is gone.

**Landed.** First version, 2026-12-04; numbers are first guesses: `simulation/career/Board.gd`. Before each season every board sets a league target from its squad's strength rank in the league (the top two must finish where they rank, the rest get one place of slack, and nobody is asked for more than avoiding relegation): "Win the league", "Finish in the top 4", "Avoid relegation", "Finish 7th or better", in the human's news. At the season's end the board's confidence (from 60 %) moves by 0.6 × places above or below the target as a share of the league, +25 % for promotion, −35 % for relegation, −15 % for ending in debt, and a manager below 30 % is sacked. Every manager's reputation moves the same way, more gently. Sacked AI managers are replaced by new generated ones. A sacked human gets three offers (vacancies that fit their reputation, then the strongest clubs below it, their own nation first) and must take one before the career goes on; a human who keeps the job may get up to two unasked offers from better clubs with a vacancy, which they can ignore. Taking a job (`take_job` command) hands the old club to a new AI manager and moves the human's tactics, matches and match days to the new club mid-season. The hub shows the target, the confidence and the reputation, and the offers as buttons. Tests: `tests/economy/board_test.gd`. **Rehiring, 2026-12-04:** a club looking for an AI manager first takes the best-regarded one out of work whose reputation is within 0.1 of what it looks for (club reputation × 0.8 + 0.1), who never worked there and wasn't let go that day; only if nobody fits is a new one generated (`CareerLoop._unemployed_manager_for`). **Not done:** mid-season sackings, applying for jobs, national-team jobs, board goals beyond the league (cups, finances, youth), and out-of-work managers' reputations fading.

**Plan as written.** Add sacking (board expectations against results), vacancies, job offers and moves between clubs. National-team jobs can be held together with a club job, depending on game mode: offered on performance, assigned automatically, or declined entirely.

## Phase 7: Manager game loop and UI

### G0 · Main menu & game modes
*done · 2026-12-03 → 2026-12-05*

**Summary.** Settings with autosave; the Antarctica fix; the one-off game and the tournament mode (presets, custom formats, a team from a save).

**Landed.** The game modes, 2026-12-05 (decision 58). The title screen offers "One-off game" and "Tournament". `simulation/modes/OneOffGame.gd` names teams by key (`club:<id>`, `national:<nation>`), lists them by nation, picks at random nation first and then team (every nation as likely), evaluates a team (its starting six's overall, skills and height, and its best player) and makes the match, marking the coached side human so the AI leaves its calls alone (`release()` undoes it); national teams play under a senior FIVB event's rules. `presentation/game/OneOffScreen.gd` generates a world on a thread, picks each side by nation and team or at random, shows both evaluations, and lets the player coach either side or just watch; the match is shown live in `LiveMatchView`, which now works without a career (`watch()`; coaching only the human's side). `simulation/modes/TournamentMode.gd` runs the Olympics, the VNL, the Champions League or a custom format (4 to 32 club or national teams, pools, how many go through, the knockout's series) round by round with `CompetitionProgress`: the player's matches wait to be watched live or played at once, the rest are played with the quick model, and a team from a career save can take a place (`SAVE_KEY`). `presentation/game/TournamentScreen.gd` sets it up, plays on to the player's next match and shows the standings and the bracket with the player's team in bold. Checked by screenshot (`tools/game/screens.gd --screen=one_off|one_off_live|tournament|tournament_done`). Tests: `tests/modes/game_modes_test.gd`.

**Landed.** Settings, 2026-12-04: the title screen has Settings (`GameMain.show_settings`): autosave on or off and how often (every stop, week or month of game time; weekly by default), kept in `user://settings.cfg` (`presentation/game/GameSettings.gd`); the hub autosaves after "continue" once the interval has passed, one save per club named `<club>_autosave`, listed and loaded like any other. Checked by screenshot (`tools/game/screens.gd --screen=settings`). Tests: `tests/presentation/settings_test.gd`.

**Landed.** The Antarctica bug is fixed, 2026-12-03: the legacy `PlayerChoiceState.ChooseRandom` now picks every nation with equal chance instead of a continent first; it compiles only inside the legacy scenes (it needs the `Console` autoload), so it was checked by an editor import, not a test.

**Plan as written.** The main menu offers new one-off game, new career, new tournament, load and settings. One-off game: pick two teams or random, with team evaluations. Random picks should be weighted by nation, not continent-then-nation, which currently over-picks Antarctica (a bug, to be fixed). Tournament mode: pick the Olympics, VNL, Champions League or a custom format, and optionally use a team from a save. Settings include autosave and its interval.

### G1 · Career start
*partial (what is left is in ROADMAP.md) · 2026-12-04*

**Summary.** `GameMain`: title screen, new career (gender, world size, seed, nation, club), saves under `user://saves/`.

**Landed.** Club game done, 2026-12-04: the project now starts in `presentation/game/GameMain.tscn`: a title screen (continue the latest save, new career, load, quit), the new-career screen (`NewCareerScreen.gd`: men's or women's volleyball, a world size (small, standard, full) and seed, the world generated on a thread, then a nation and a club from its leagues with each club's league, squad strength and budget), and the career hub, which now has Save and Menu; saves are `user://saves/<club>.res` with a small `.json` beside them for the load list (`CareerSaves.gd`). Starting a career and each "continue" run on a thread, so the window stays responsive. Fixed on the way: a generated world never took the chosen gender (`world.gender`), so women's careers played men's rules in detail. Tests: `tests/presentation/game_test.gd`. **Not done:** the national-team game modes (they need E6's job market), difficulty, and showing the stadium and budget and setting up training and budget allocation at the start (E3, A2).

**Plan as written.** New game: choose a game mode (club only / club + national team offered on performance / national team assigned automatically / national team only), then a nation, club and difficulty, plus the world's gender (men's or women's). Rework `CareerStartScene`/`TeamPicker` against the new world model, using signals instead of the old dependency on the pre-match UI (a GDD bug). Show the squad, stadium and budget, and set up initial training and budget allocation.

### G2 · Management hub
*done · 2026-12-03 → 2026-12-04*

**Summary.** `CareerLoop` (calendar, inbox, continue to the next stop) and the hub; parallel rounds and a faster year end.

**Landed.** Year-end speed, 2026-12-04: the year's end in a standard world spent about 17 s outside the matches, mostly re-scoring athletes' role fits attribute by attribute by name: the AI managers' system choice (7.4 s) and the national-team selection (2.4 s). Role fits now score each athlete once from their fields (`RoleFit.scores`, `fit_scores`, `best_total`) and the system choice reuses one set of role demands (`ManagerData.candidate_systems`), so they take 1.4 s and 0.8 s; the whole year-end bookkeeping is about 5 s. Spreading the choices over the WorkerThreadPool gave nothing on two cores.

**Landed.** Speed, 2026-12-04: a standard world's season took 6.5 minutes of "continue" on two cores, almost all of it the detailed matches of the human club's league (decision 39), one after another. Now each round's matches play together on the WorkerThreadPool (`LiveSeason.parallel`, results unchanged: a round's clubs share no athletes and every match has its own seed), and the human club's match skips the replay detail when nobody watches it: 4.2 minutes on two cores, less with more. The slowest stops are the year end (about 28 s) and the first rounds.

**Landed.** Headless core done, 2026-12-03: `simulation/career/CareerLoop.gd` runs a calendar from 1 July, schedules each domestic season on it (day by day since 2026-12-03: C3's `LiveSeason`, with the play policy for human leagues, so tactics set in the hub count from the next match), keeps an inbox of news (the human clubs' results, champions, promotion and relegation, the athletes' year) and has `continue_to_next_stop()` for the "continue" button, stopping on the human clubs' match days and on 30 June, when the athletes' year is played (A4) and the next season is scheduled. The national teams' competitions (C5) and the club competitions (C4) are on the same calendar, each played on its first day (`InternationalCircuit.play_competition` / `ClubCircuit.play_competition`, split out of `run_year` with the same results), with podiums as news; the first winter's club competitions qualify from the season being played, as there is no season before it. A first hub screen (`presentation/career/CareerHub.gd`, opened by `tools/career/hub.gd`, checked by screenshot under xvfb): the club and date, the next match, the inbox, the league table so far and the continue button, with Squad (G3's first part: `SquadView`, the players with age, best court role, overall and visible skills, the starting six marked, a profile; hidden traits stay hidden) and Competitions (G6's first part: `CompetitionsView`, the nation's tables so far and the champions the world has recorded) tabs. A Tactics tab (G4's first part: `TacticsView`) sets the manager's playing preferences with sliders and choices and sends them as one command (`CareerLoop.submit`, checked against ranges and choices, journaled with its day; seam 1). **Not done** then: scouting and fog of war (since done in G3), brackets and rankings (since done in G6), and offers as stop events (job offers came with E6; offers for the human's players are still open in E2). The loop saves with the world (`CareerLoop.save_to()` / `load_from()`: the calendar with every event to come, the inbox, what's been revealed and the loop's random state), and a loaded career plays on with the same news as one that never saved. Tests: `tests/world/career_loop_test.gd`.

**Plan as written.** Add the calendar, inbox/news, a "continue" button that advances to the next event, and stop conditions (a match day, an offer arrives).

### G3 · Squad & player screens
*done · 2026-12-03 → 2026-12-04*

**Summary.** Squad list, profiles with six years of ratings, scouting with fog of war (`Scouting`, `athlete_view`).

**Landed.** Part done, 2026-12-03: the squad list and profile were in the Squad tab already (G5); now each athlete keeps their ratings at every year end (`AthleteData.history`, recorded by `AthleteLifecycle.run_year`, saved with the world) and the profile shows the last six years. **Fog of war (2026-12-04, user's decision: scouted by default, with an option to see everything; scouts are exact because they only count touches):** `simulation/career/Scouting.gd`. A manager knows their own players fully; of everyone else they see public facts (age, nation, club, position, height, spike and block reach, contract, wage demand and value) and the statistics counted in the matches their staff watched: every match their own club plays, and every match of the clubs their scouts follow (`scout` command; two scouts, a placeholder until E3's staff). Only detailed matches had touches, so the play policy played a scouted club's matches in detail wherever it was (since M11b the quick model counts a box score instead); a match's counts are made on its worker thread and recorded with its result. Nobody reports a rating. `CareerLoop.athlete_view()` is the per-manager view (seam 5): ratings appear only for the manager's own players or with the all-visible option (new-career screen, or the Transfers tab: `ratings_visible` command). The Transfers tab shows height, reaches, matches watched and "?" for an unknown overall, sorts by transfer value instead of overall, and shows the scouts' counts for the selected player, with a button to scout their club. Tests: `tests/world/scouting_test.gd`. **Not done:** scouts as staff with costs (E3); national-team matches give nothing to count (M11b gave the quick-model club matches box scores; *since* M11b.1, 2026-12-10, national-team matches count too); wage demands and transfer values still follow the hidden overall, so the market price hints at strength (as it does in real life).

**Plan as written.** Add the squad list, player profile with attribute history, and scouting with fog of war on other players' attributes. **Multiplayer seam (multiplayer seam 5):** mark hidden data so a per-manager view can leave it out.

### G4 · Tactics
*done · 2026-12-03 → 2026-12-04*

**Summary.** Per-manager playbooks of systems, the legacy editor in a career mode, a system per match, a system per opponent (G4.3, and for AI managers G4.4). Open: G4.2, G4.5.

**Landed.** Done, 2026-12-04. Systems are saved per manager rather than per club, so a manager's own systems go with them between jobs (E4: a team plays its manager's way); the club's team holds the system it plays. Each manager has a playbook (`ManagerData.systems`, up to 20, saved with the world) of systems as plain data (`TeamSystem.to_dict()` / `from_dict()`, checked by `TeamSystem.problem_with()`: six roles, known behaviour fields and values in range, exceptions for real slots, rotations and phases; tactical positions aren't included, as nothing edits them yet). The Tactics tab's system choice lists the built-in 5-1, 6-2 and 4-2 and the playbook; "Edit systems…" opens the legacy role and system editor (`Scenes/ManagementScene/Roles/SystemEditor`) in a career mode (`open_for_playbook`) that works on a copy and hands each save back as plain data, never writing a team, a career or `user://systems.tres`; the tab sends it as a `save_system` command, and Delete sends `delete_system`. The career gives new systems their ids (`custom-<n>`), so ids never come from the client or the clock. The match plan (Squad tab) picks a system for the next match only (`match_plan`'s `system`, `CareerLoop.match_systems`, saved); the usual system comes back when that match's result is in. `ManagerData.play_system()` puts any system on a team: the 5-1 and 6-2 work as before, so AI teams are unchanged; others become the team's active system, with the two-setter flag on when it has two main setters. Fixed on the way: a human manager's system choice was overridden by E5's squad fit (`choose_system`); a human's choice is now final. Tests: `tests/world/playbook_test.gd`, the hub and editor-probe tests; `tools/career/hub.gd --systems` opens the editor for a screenshot. **Not done:** the legacy match-UI tactic editors (serve, receive, block options, docs/legacy-inventory.md §8), editing tactical positions, and a system per opponent kept as standing orders. *Since:* G4.3 (2026-12-10) keeps a system per opponent.

**Plan as written.** Integrate the System/Role editor into the club flow, save systems per team, and assign a system per match.

**Landed.** G4.1, the match screen's tactic editors, 2026-12-06. The legacy serve, receive and block editors (docs/legacy-inventory.md §8) were mostly stubs, so the live screen offers what the engine reads, each change a `MatchCommand` TACTIC_CHANGE on the match's own copy of the strategy. Serve: how often the servers aim at each target (the weakest or strongest receiver, the libero, a middle attacker, deep middle, short, the seams), use each serve type and take each level of risk, as keys like `serve_target:target_libero` and `serve_type:jump` (0 to 3; `MatchCommand.SERVE_WEIGHT_GROUPS`), written into a copy of the match strategy's `serving_strategies`. Receive: a player's part in serve receive for the rest of the match (none, secondary or primary), as `receive_priority:<athlete key>`, kept in `TeamMatchData.receive_priorities` and applied over the role by `RoleResolver`. Block: block commitment, as before. `MatchCommand.tactic_range()` validates every key. Tests: `tests/match/match_commands_test.gd` (no jump serves after setting their weight to 0; a player made a primary receiver is among the receivers; the club's strategy untouched). Checked by screenshot.

### G4.3 · A system per opponent, kept as standing orders
*done · 2026-12-10*

**Summary.** The manager keeps a system for any opponent club as a standing order on the manager entity; it is set up when that opponent's match day comes, unless the match plan picks another.

**Landed.** Done, 2026-12-10. *Data (seam 7):* `ManagerData.standing_orders["opponent_systems"]` (`ManagerData.OPPONENT_SYSTEMS`) maps an opponent club id to a system id (a built-in or one of the playbook's); `system_against()` reads it and `set_system_against()` writes it, removing the key when no order is left. It saves and loads with the manager (an older save has no key and so no orders). *Command (seam 1):* `{"type": "opponent_system", "club", "opponent", "system"}` (`CareerCommands.opponent_system()` builds it, `opponent_system_from_dict()` checks its shape), a club command, refused with a reason for an unknown club, the club itself, an unknown system or a club you don't manage; `"system": ""` goes back to the usual system. Deleting a playbook system also drops the orders that named it. *Applying:* `CareerLoop.match_system_for()` gives a human club's system for its waiting match day: the match plan's (G4) first, as the more particular choice, then the order for that opponent. `_apply_manager()` plays it on top of the manager's usual set-up, so it is applied when the match day comes up (`continue_to_next_stop()` calls `_prepare_match_day()` after the calendar stops), straight away when an order or plan changes while the match day waits, and the usual system comes back once the result is in (or the next waiting match day's own). Since only a match day's opponent is certain before it is played, the order covers the matches held for their day (G5), which is every match a human club plays in a real career; the club competitions, played with the quick model, don't read systems. *UI:* the Tactics tab has an "Against [club] play [system] Keep" row (the next match day's opponent first, then the club's league, then clubs with orders already) and lists the orders kept; the Squad tab's match plan says "Kept for this opponent (6-2)" in place of "Usual" when one applies. `tools/career/hub.gd --opponents` keeps the 6-2 for the first opponent and shows the tab (checked by screenshot, and `--systems` still opens the editor). *AI managers:* they read the same data (the career calls the same `ManagerData` methods) but set no orders yet; E5's squad-fit choice stays once a season (G4.4). Career fingerprint unchanged. Fixed on the way: `mid_match_save_test`'s hub test left its pre-simulation thread playing after the test (a hub out of the tree never runs `_exit_tree`), which broke the next test that loaded a save in the same worker; it now stops it. Tests: `tests/world/opponent_systems_test.gd` (the command through JSON and bytes; refusals; the order on the manager, through a manager round trip, an old save and a career save; the match day set up with the 6-2 against an opponent with an order, the match plan winning over it, clearing it at once, the usual system after the match and against other opponents).

*Since:* G4.4 (2026-12-11): AI managers now set these orders too, and an AI club plays its order in detailed matches (on a match-only copy of its team, not through `_apply_manager`).

**Plan as written.** A system per opponent, kept as standing orders: the human manager chooses which system the club uses against a particular opponent; the choice is stored as standing-order data on the manager entity (seam 7), set through a serialisable command with validation and a refusal reason (seam 1), saved and loaded, and applied when a match against that opponent is set up (falling back to the default system). Exposed in the Tactics tab.

### G4.4 · AI managers keep a system per opponent
*done · 2026-12-11*

**Summary.** Before each season an AI club manager plans the system they keep against each club of their league, in the same standing order as a human's (`ManagerData.OPPONENT_SYSTEMS`), and the detailed matches they play set the AI side up with it.

**Landed.** Done, 2026-12-11. *The choice* (`ManagerData`, numbers first guesses, decision 64): the opponent's block is the mean block of its three best blockers, the manager's attack the mean spike of their own three best attackers (`top_three()`). `opponent_system_choice()`: a manager whose usual system (E5's `choose_system`) is the 5-1 keeps the 6-2, which always has three hitters in the front row, against a block at least `OPPONENT_BLOCK_EDGE` (5 rating points) better than their attack; a 6-2 manager keeps the 5-1, with their best setter on court all match, against a block that much weaker; anything closer is the usual system, and other systems are left alone. Only if the squad can play the other system: its best lineup must fit at least 98 % as well as the usual one's (`OPPONENT_FIT_TOLERANCE`, `system_fits()`, factored out of `choose_system`). No dice: it reads only the squads, so it is deterministic. *When:* `CareerLoop._managers_review_squads()` (before each season, after E5's choice) calls `plan_opponent_systems()` for every AI club manager with its league's other clubs; the orders are planned afresh each time (earlier ones go), a human manager's are never touched, and an AI manager who takes a new job drops theirs (`take_job`), since they were planned for the old squad. In the career fingerprint's Italian world 12 of 20 managers keep 39 orders between them, all 6-2s against the stronger clubs. *Applying:* `ManagerData.team_for_match()` gives the team a club sends out against an opponent: its own team, or, when its AI manager keeps another system for that opponent, a match-only copy (`team_against()`: the same athletes, a copy of the strategy with `play_system()` applied, and the best six for that system, chosen without numbering the shared athletes' rotation spots). Nothing is written on the club's team, so matches played together on worker threads or ahead of their day (P2) stay apart, and a human club's team, which the career sets up itself (G4.3), is never swapped. `CompetitionRunner.simulated_play()` takes an optional `team_for` Callable, which `SeasonRunner.detailed_play()` passes, and `CareerLoop._match_day_sim()` uses it for the human club's opponent (so a mid-match save rebuilds the same match). The quick model doesn't read systems, so the orders count in detailed matches only: the leagues of human managers' clubs. *Hidden (seam 5):* `ManagerData.HIDDEN_FIELDS` now lists `standing_orders`, so a per-manager view can leave out other managers' orders, these AI tactical intentions among them. *Saves:* the orders are standing-order data on the manager and save and load with the world. *Fingerprints:* the match fingerprint is unchanged; the career fingerprint is too, since its three seasons use the quick model and its detailed Vatican match day has no order (Vatican's AI club is weaker than the human's at everything). AI play in detailed matches does change: in `career_loop_test`'s Vatican world the AI club now keeps the 6-2 against the stronger human club and lost every match too clearly for the assistant to make a call, so that test plays without AI orders. Tests: `tests/world/ai_opponent_systems_test.gd` (the choice at the edge; a seeded league where each AI manager, with the 5-1 and then the 6-2 as usual, keeps another system against some opponents and not others, as the rule says; no orders for a squad with one setter; a human's orders untouched; the match-only copy set up for the 6-2 while the club's team, its six and their rotation spots stay as they were, without an unavailable player; a short detailed match playing the kept system; a career planning orders for its league, the human's opponent playing its order on the match day, and the orders through a career save; a new job dropping an AI manager's orders). **Not done** (G4.5): orders for cup and club-competition opponents and for national teams, planning again after the winter window or injuries, and whether the rule wins matches (balance waits for the end, decisions 64 and 79).

**Plan as written.** AI managers choose a system per opponent and keep it in the same standing order (`ManagerData.OPPONENT_SYSTEMS`); today they choose once a season by squad fit (E5). Before an AI manager's match (or when its fixtures are known), the AI decides whether to keep a specific system for that opponent from something checkable and explainable (the opponent's squad against the AI's systems, using the squad-fit scoring), stores it exactly like the human's, and the match setup uses it; modest and easy to tune; hidden information marked (seam 5).

### G5 · Match day
*done · 2026-12-03*

**Summary.** Lineup and match plan, watch in 2D with the box score, quick or instant result.

**Landed.** Done, 2026-12-03: the career holds the human club's match on its day (`LiveSeason.hold_human_matches`, `CareerLoop.match_day()`); the hub shows it, "Play and watch" plays it in full detail and opens it in a Match tab in the 2D timeline player with the box score under it (`BoxScoreView`: points, kills, attacks, errors, aces, blocks, digs and receptions per player; checked by screenshot), and "Continue" plays it for the result without watching. The starting six is set in the Squad tab, one choice per system slot (each starter plays that slot's role), sent as a `lineup` command the career checks. The match plan (Squad tab) picks who serves first and the libero, sent as a `match_plan` command: the career rotates the six to start with that server (a `set_lineup` command before the first serve), and the named libero is designated first and always makes the match squad (`TeamStrategy.libero_choice`). Live watching with calls between rallies is in (R6), and so is a quick sim: "Auto" with the 8x playback speed, while "Continue" gives the instant result. *Done.*

**Plan as written.** Pre-match (lineup, starting rotation, libero), then watch (R6), quick-sim or instant result, then post-match stats.

### G6 · Competition & world browsing
*done · 2026-12-03 → 2026-12-06*

**Summary.** Tables, fixtures, brackets, world ranking and champions for any nation and club. 

**Landed.** Done, 2026-12-03: the hub's Competitions tab (`presentation/career/CompetitionsView.gd`) has Tables (every tier of the club's nation so far), Fixtures (the club's results this season in every competition, and its next match), Brackets (the cup and the top league's play-offs, round by round, a series' games together), World ranking (the national teams, the club's nation marked) and Champions (every season's domestic champions and cup winners, kept in `CareerLoop.honours` and saved, and the club and international competitions' champions). Tests: `tests/presentation/career_hub_test.gd`. **Other nations, 2026-12-04:** a Nation and a Club choice above the tabs browse any nation's tables, brackets and domestic champions and any club's fixtures; the choice starts at the manager's own and stays while the career goes on (`CompetitionsView.browse()`, checked by screenshot under xvfb). **Not done:** a drawn bracket rather than a list, and the club and national-team competitions' own tables and brackets (only their champions are kept; *since* G6.1, 2026-12-05, they are).

**Plan as written.** Add tables, fixtures, brackets, world rankings and historical champions.

**Landed.** G6.1, drawn brackets, 2026-12-06. `presentation/career/BracketView.gd` draws a knockout bracket: a column per round, a box per tie with both teams (the winner in gold, the highlighted teams in blue) and its games' scores in a column of their own, and a line from each winner to their next tie; a tie sits level with the ties that fed it, so brackets in any order or with byes read. The Brackets page draws the nation's cup and top league play-offs from this season's results (`CompetitionsView.live_bracket()`: a series' games are one tie, its winner whoever of its teams plays a later round or won the final), highlighting the manager's own club; the Club and international page keeps its pools as text and draws each knockout stage with its third-place match, the browsed nation's teams highlighted. Both pages are now scrolling lists (`CompetitionsView.page_text()` gives their text for tests); `brackets_text()` and `circuits_text()` stay for tools and tests. Checked by screenshot (`hub.gd --tab=3 --page=2` and `--page=4`).

### G6.1 · Tables and brackets for the club and international competitions
*partial (what is left is in ROADMAP.md) · 2026-12-05*

**Summary.** Every club and national-team competition keeps its tables and bracket, shown on a Competitions page. Open: G6.1 (a drawn bracket).

**Landed.** `simulation/competition/CompetitionSummary.gd` turns a `CompetitionRunner` outcome into plain data small enough to save: per stage, the pools' tables (played, won, lost, points, sets) or the knockout's rounds of ties (both teams, each game's score from the first-named side, the winner) and the bronze match. `ClubCircuit` and `InternationalCircuit` keep it in each history entry (`"stages"`), so it is saved with the world; editions played before this have none and say so. The hub's Competitions tab has a sixth page, **Club and international**: the latest edition of every club and national-team competition, newest first, with its host, winner, tables and knockout rounds named Final, Semi-finals, Quarter-finals or Round of N, the browsed nation's clubs or national team in bold. `tools/career/hub.gd` takes `--page=N` to open a Competitions page for a screenshot (checked by eye under xvfb). **Not done:** a drawn bracket instead of lists, for these and the domestic cups. Tests: `tests/competition/competition_test.gd` (the summary of an Olympic tournament, and that it survives JSON), `tests/presentation/career_hub_test.gd` (the page after a season; the summary is in the circuit's save).

**Plan as written.** Drawn brackets; tables and brackets for the club and international competitions (only their champions are kept now).

## Phase 8: Persistence, performance, polish

### P1 · Save/load
*done · 2026-12-03 → 2026-12-04*

**Summary.** Versioned world saves, career saves with the calendar, mid-match saves, autosave. Open: P1.1.

**Landed.** World save done, 2026-12-03. `simulation/model/WorldSave.gd` builds a `WorldSaveData` (`save/WorldSaveData.gd`, versioned, with `migrate()`): athletes and teams are Resources saved once each and shared wherever they are used (squads, national teams, free agents, the retired); everything else is plain data naming them by athlete id or team index: generation settings, clubs, league tiers with their formats, national teams, the international and club circuits, sponsors, and the hidden per-save values. `save_to()` / `load_from()` write and read binary `.res` under `user://`, so floats are exact; a loaded team's strategy is relinked to its team. A test saves a world that has played an international year and a club year, loads it, and checks that a domestic season and a year end come out the same as from the world that never saved; a second round trip changes nothing. The default world (8,600 athletes) saves in 0.7 s and loads in 0.5 s, 6.9 MB (`tools/world/save_world.gd`). Since 2026-12-04 a team playing an unchanged built-in system (5-1, 6-2, 4-2) is saved as the system's id and rebuilt on loading (`WorldSave.write`): the default world's save went from 7.8 MB to 6.2 MB; the rest is mostly the athletes and each team's strategy. A career saves its calendar with the world (G2's `CareerLoop.save_to()`). **Mid-match saves, 2026-12-04:** a career saved during a live match day keeps the match as its key, the rally reached, the assisted slots and the manager's command journal (`CareerLoop.match_snapshot`, in the career's save as `live_match`; seed and journal rebuild it, N0); a loaded save rebuilds it rally for rally (`resume_match_day`, the same timeline hash) and the hub reopens the Live tab there; the hub's Save no longer finishes the match first. A match waiting on an in-rally decision (M7b) isn't kept (nothing in the career asks one yet). The hub's switch to a new tab is now also made deferred, since a tab added that frame wasn't selectable (the Live tab had stayed behind Home). Tests: `tests/world/mid_match_save_test.gd`. Autosave is in too (G0's settings, 2026-12-04). **Not done:** a replay storage policy. Tests: `tests/world/world_save_test.gd`.

**Plan as written.** Serialize the whole world: athletes, team strategies, stadiums, the date, and standings in every competition. Use IDs instead of object references, versioned migrations, and a replay storage policy (keep only the user's matches?). Saving mid-match should store a `MatchSimulation` snapshot (seed, timeline so far, rotations, states), which the sim/replay split makes small. Add autosave. *Done:* save, load, advance a season, and the result matches a run that never saved. **Multiplayer seam (multiplayer seam 8):** a save loads headless with no UI state.

### P1.1 · Replay storage policy
*done · 2026-12-05 · decision 56*

**Summary.** The career keeps the human clubs' own match timelines in the save; others are regenerated (decision 56).

**Landed.** `CareerLoop.replays` (game key -> `MatchTimeline.to_dict()`, saved with the career) gets the timeline of every match a human club plays in detail: a match day (`finish_match_day`) and a match the play policy plays in detail without holding (`_on_played`, locked since rounds may play on threads). `CareerLoop.replay(key)` gives it back. Nothing else is kept: per docs/replay-viewer.md §6, any other match is replayed from its seed and inputs when wanted; that replaying is the replay viewer's (R8 on), and so is a screen to open a kept replay. Tests: `tests/world/career_loop_test.gd` (a match day's replay is kept, only the human club's, and survives the save).

**Plan as written.** A replay storage policy (docs/replay-viewer.md §6). The user chose: keep the human managers' own matches' timelines; regenerate the rest.

### P2 · Performance
*partial (what is left is in ROADMAP.md) · 2026-12-02 → 2026-12-11*

**Summary.** Background mode, shared snapshots, behaviour cache, parallel rounds and tests: a rally takes about 23 ms in detail, 10 ms in background.

**Landed.** First pass done, 2026-12-02. Profile of a rally: the engine's `Resolve` about 60 %, of which per-touch player snapshots 27 % and movement planning 23 %; replay payloads, court snapshots and recording another 35 %. Changes: snapshots are built once and shared instead of deep-copied three times (detailed matches about 25 % faster, same results); `MatchSimulation.record_detail = false` (background mode) skips snapshots, replay payloads and step text while playing identically, about 2.5x faster; `CompetitionRunner.prefetched()` / `parallel_round_robins` play a round robin's games on the `WorkerThreadPool`, with the same results as sequential (each game has its own seed). A full world's league season went from about 113 to about 26.5 hours on 2 threads (`tools/season/run_season.gd --detailed`). Then a per-rally cache of resolved role behaviours (`TeamMatchData.behaviour_cache`, on only while `RallyEngine.Resolve` runs; about 455 resolutions a rally were 61 % of a background match): a full match from 6.4 to 4.1 s in detail and from 2.6 to 1.5 s in background, same results. **Still to do:** a time budget per in-game day, background pre-simulation, profiling the movement planner and the engine itself, then P2b (native core) or M11 (fast sim; since built). Second pass (2026-12-03): the test runner runs files in parallel worker processes, longest first by recorded times, with per-test workers for files that opt in (`PARALLEL_TESTS`); the slowest test files play background or short-format matches (`tests/framework/MatchFixtures.gd`) where they don't read detail; the suite went from 222 s to about 27 s on a 6-core, 12-thread machine. In the engine, profiled by wrapping every sim function in timers (a throwaway script, reverted after), three changes with identical seeded fingerprints: `TeamMatchData.build_phase_context` no longer computes a formation spot as a `get()` default for every player of every snapshot; `RoleResolver.setter_for` shares the per-rally behaviour cache (formation planning asked it about 50 times a rally); and court snapshots for the debug step view are shared rather than deep-copied. A rally went from 38.6 to 23.1 ms in detail and from 12.8 to 10.3 ms in background (`tools/perf/bench_match.gd`). What's left in background mode is spread out: the movement planner's dictionaries (about a third, to revisit with M12), role resolution (cached per rally; caching across rallies needs invalidation on rotation, substitution and tactic changes), and the condition tracker writing ratings before each rally. Tests: `tests/match/performance_test.gd`.

**Landed.** Playing ahead, 2026-12-06 (decision 63: "continue" through a match day within 1 s on a default-size world). `tools/perf/match_day_time.gd` times each stop of a career as the game plays it (the human's league in detail): on this 2-core cloud machine a match day took 2.3 to 3.0 s, about 1.1 s for the human's own match and the rest for the week's other matches (mostly the five other detailed matches of the human's league). Now, while the hub is idle, `CareerLoop.presimulate()` plays ahead on a background thread: the human's waiting match as the assistant would coach it, and the next two round slots of every competition whose teams are certain (`CompetitionProgress.upcoming()`: the fixtures that are the same whether the unknown results go home or away), a processor's worth at a time on the WorkerThreadPool, the human's match with the first of them. Results go to `LiveSeason.presimulated` (not saved) and are used when their day comes. A match's result depends only on its key and the two squads, so this changes nothing (tested: eight stops with and without give the same results and news); any command throws everything played ahead away, since a command can change a squad, and continue, match days and saves wait for the thread, which stops after the games in hand. The hub starts it after each redraw and stops it when it closes. Match days, by how long the manager reads first (mean and worst of six): straight through 2.6 s and 3.0 s (as before); 1 s, 1.1 s and 1.7 s; 2 s, 0.48 s and 0.83 s; 3 s, 0.16 s and 0.75 s (the worst is the stop across the winter break). With more cores the reading needed shrinks in proportion. A profile of a background rally (two seeded matches, 6.2 ms a rally): the movement planner 46 % (planning each phase 40 %: the serve 8 %, spreading team-mates apart 6 %, finding each player's tracking state 4 %, every other phase 2–4 %; setting up the rally 7 %), the rest of the rally engine 36 %, the condition tracker, box score and timeline 6 %. No single hot spot: the gain is in the planner's dictionaries as a whole. **Not done:** making the week's work itself cheaper, so the budget holds sooner (see ROADMAP P2). Tests: `tests/world/presimulation_test.gd`.

**Landed.** Cheaper rallies, 2026-12-06, the same play (the fingerprint probe unchanged): the planner finds each player's tracking state by athlete instead of building a string key each time (`RallyState.tracking_by_athlete`); a player's phase position is cached for the rally alongside the role behaviours (`TeamMatchData.get_phase_position_for_player`; positions were 14 % of a background rally); the search for the slowest set to each hitter tests only whether a parabola exists at each step and works out the velocity once, for both arcs (`SetPlayAnalysis._slowest_speed`); and a background rally doesn't build the movement substeps only the replay reads. `bench_match.gd` on four seeds: background 6.45 to 5.65 ms a rally (12 % less), detail 15.9 to 15.2 ms.

**Landed.** Typed planner state and role behaviours kept across rallies, 2026-12-10, the same play (both fingerprint probes unchanged). The movement planner keeps each player's state in a typed `PlayerTrack` (`simulation/team/PlayerTrack.gd`) instead of a dictionary of string keys; `RallyState.player_tracking_states`, `initial_player_tracking_states` and `tracking_by_athlete` hold them, and the readers (`TeamMatchData.build_phase_context`, the timeline's opening line-up, the replay's serve stub, the match log's movement lines, the engine's tracked-position lookups) read the fields, writing the same snapshot dictionaries as before. That alone was about 5 % of a background rally, less than the earlier profile's "a third" suggested: the planner's time is mostly in what it asks (role behaviours, phase positions, strategy targets), not in the dictionaries. So, second: `RoleResolver.behaviours_for` hands out its cached answers read-only (`make_read_only()`) instead of copying each (about 52,000 copies in two matches), and finds the usual no-situation answers by athlete and phase without building a string key. Third, the role-resolution lever: those answers and the phase positions (`get_phase_position_for_player`) are kept across rallies in `TeamMatchData.resolved_behaviours` / `resolved_positions`. `refresh_resolved_behaviours()`, at each rally's start, assigns slots as the rally's first role question would, then picks the set kept for exactly the team's state, compared by value: the court in order with its rotation spots, the liberos, the system slots, the match's exceptions and receive priorities, the libero role, the strategy and its system; the court cycles through its rotations and libero swaps, so the sets come back. Every applied command forgets them all (`MatchCommandQueue.apply`; a tactic change writes the strategy in place). Answers with a situation (they may hold a reach check) stay per rally. Checked by comparing every cache hit with a fresh resolution (a throwaway hook) through the quick suite, every match test with the slow ones, the career tests and both probes: no difference. `bench_match.gd` on seeds 3, 5, 9 and 11, best of three runs alternated with the old code on this noisy 2-core cloud machine: background 8.8 to 7.1 ms a rally (about 19 % less), detail 27.1 to 25.4 ms. `match_day_time.gd --stops=10` straight through, same machine and session: match days mean 4.2 s and worst 6.4 s before, 3.3 to 3.8 s and 5.0 to 6.2 s after (this machine is slower than the one that measured 2.6 s on 2026-12-06), so the budget still needs the manager on the hub first. A rough profile (every function wrapped in timers, before the kept sets were keyed by the whole state): the planner about a third of a background match (spread over the phases' target lookups through the strategy), the per-rally setter cache about 9 %, the condition tracker about 3 %, the rest of the rally engine about 37 % and the match loop around it about 20 %. Tests: the quick suite, `match`, `career`, `movement`, `rally`, `determinism`, `court_symmetry`, `sim_boundary`, `performance`, `role`.

**Landed.** Cheaper lookups, 2026-12-10, the same play (both fingerprint probes unchanged). Profiled first (every engine function wrapped in timers, a throwaway script): the biggest single cost was resolving role behaviours afresh, about 9,200 times in two background matches and 9 % of the time, two thirds of them from `RoleResolver.setter_for`, whose `{"first_contact": …}` situation kept its answers per rally. Changes, each checked against the fingerprint probe: `RoleResolver.behaviours_for` treats a situation that can't change the answer (no `can_reach`, in system) as none, so the setter's questions share the answers kept across rallies, and its default situation is one shared empty dictionary; `setter_for`'s per-rally cache key is an array, not a formatted string; a timeout no longer forgets the kept behaviours and positions (it changes only the ledger; timeouts were 30 of 51 forgettings in two matches); the kept phase positions are found by athlete, phase and a small number instead of a five-element array key (`TeamMatchData.get_phase_position_for_player`); the planner's defensive target with no positioning plan is the "block" phase position, so it is read from there (`PlayerMovementPlanner._defensive_target`); a ground move works out the shuffle and run times once for its cover time, footwork and distance covered (`MovementModel.covered_with`, with `shuffle_time` and `run_time` now public); spreading team-mates apart works out which goals may move and where in its loops; a rally's tracks build each player key once; the set search works out the distances once rather than at each of its 19 steps (`SetPlayAnalysis._parabola_exists_over`). The condition tracker writes each rating by name instead of through a loop over field names, finds each athlete's entry once per match instead of by key before every rally, and skips the pressure step when there is neither pressure nor momentum (every factor is then exactly 1); the misconduct check no longer formats names for the match log in background mode. Role resolutions in two matches went from about 9,200 to 1,800. Checked by comparing every cache hit (behaviours, setter, phase positions) with a fresh answer (a throwaway hook) through the quick suite, every `match` test with the slow ones and the `career` tests: no difference. `bench_match.gd` on seeds 3, 5, 9 and 11, alternated with the old code on this noisy 2-core cloud machine, best of three: background 7.9 to 6.8 ms a rally, detail 29.0 to 28.7 ms (detail is mostly recording); background only, best of six, 7.4 to 6.2 ms (about 16 % less). `match_day_time.gd --stops=10` straight through, two runs each: match days mean 3.9 and 4.1 s, worst 7.0 and 6.2 s before; mean 3.2 and 3.2 s, worst 5.3 and 5.1 s after. A background rally now: the movement planner about a third (ground-move plans 7 %, phase positions 8 %, spreading 5 %, setting up the tracks 6 %), the set assessment 13 %, the decision point 7 %, the timeline 4 %, the condition tracker 3 %. Tests: the quick suite, `match`, `career`, `movement`, `rally`, `determinism`, `court_symmetry`, `sim_boundary`, `role`, `performance`, `condition`.

**Landed.** Cheaper movement planning, 2026-12-11, the same play (both fingerprint probes unchanged after each change). Profiled first (every planner, strategy, role and movement-model function wrapped in self-time timers, a throwaway script): the planner's cost was per-player overhead at every contact, not one hot spot. A ground move works out its reaction, cover time, footwork and distance covered in one call (`MovementModel.ground_move`, the same numbers to the bit), and a player already on their goal skips the move maths. `PlayerMovementPlanner._plan_team_phase` tells the phase apart once per team (`PhaseKind`), finds each track by athlete and hands the tracks to the spreading, which no longer looks them up again and checks the usual "clear of everyone" case inline. The rally's setup finds the server and the court once per team, and each athlete's stats key, name and track keys are made once a match (`TeamMatchData.track_labels`); `PlayerTrack` drops initialisers that only wrote type defaults. A passer's team-mates work out their transition target only when they go there. Answers that follow only from the kept role behaviours are kept with them (`TeamMatchData.kept_answer` / `keep_answer`, `KeptAnswer`): the attack waiting spot and cover job (`TeamAttackStrategy`), the back-court defence spot (`TeamBlockStrategy`) and `RoleResolver.attack_kind`. In background mode the move after the ball lands isn't planned (`RallyRecorder.record_ball_touch`): nothing reads it there, and the replay, step view and trace that do run only in detail. `bench_match.gd` on seeds 3, 5, 9 and 11, alternated with the old code on the noisy 2-core cloud machine: background best of six 5.08 to 4.72 ms a rally (median 5.35 to 4.94, about 7 % less); detail 20.5 to 20.1 ms. The planner went from about 1.70 to 1.35 ms a rally (timers at its entry points). Tests: the quick suite, `movement`, `rally`, `determinism`, `court_symmetry`, `sim_boundary`, `performance`, `role`.

**Landed.** Cheaper set assessment and decision point, 2026-12-11, the same play (both fingerprint probes unchanged after every change). The defensive positioning plan, before the threats move it, depends only on the kept role behaviours and phase positions, so it is kept with them (`TeamMatchData.resolved_plans`, chosen and forgotten with the others); each caller gets its own copy whose lanes still point at the same blocker entries (`SetPlayAnalysis._copy_positioning_plan`). `choose_reacting_blocker` makes the reach test itself instead of deep-copying every blocker plan; the slowest-set search's parabola test works out the speed-independent parts once (same products, same order); `_refine_set_options_for_pass` writes into the options it was given instead of deep copies. Names and tracking keys are kept for the match (`TeamMatchData.labels_for` / `keys_for`, moved from the planner), and the set assessment, `RallyEngine._distance_to_ball`, `RallyRescues._tracked_position` and `build_phase_context` use these stored strings instead of formatting `"%s::%s"` (the same text, so two teams with the same name behave as before). `PointBreakStage.decide_fatigue_substitution` looks up a player's role only when that player may come off; `TeamSystem.initialise_default_roles` returns at once when it has nothing to do; the condition tracker skips a ratings write when the load, pressure and momentum equal its last write to that athlete (the bench before every rally, players resting at zero load: this assumes nothing else writes an athlete's ratings mid-match); the timeline's list of touch-detail keys is a constant. Checked with throwaway hooks (every kept-plan hit compared with a fresh build, every skipped condition write redone and compared) through the quick suite, every `match` test with the slow ones, `career` and both probes: no difference. `bench_match.gd`, same seeds and method: background best of nine 4.66 to 4.29 ms a rally, median 4.84 to 4.65 (about 4 % less); detail about 20 ms either way. Per part: the set assessment 546–604 to 467 µs a call, the decision point 468–499 to 364–383 µs a rally, the condition tracker's two passes 187–206 to 140 µs, the commit 577–614 to 537 µs. A background rally now, roughly: the rally engine about 75 % (the movement planner about 30 % of the whole, the set assessment about 11 %, option evaluation about 4 %), the commit about 11 % (timeline 4.7 %, box score 2.1 %), the decision point about 8 % (AI substitutions 2.2 %, libero 1.6 %, tempers 1.4 %), the condition passes about 3 %, creating the `RallyState` about 1.7 %. Seen in passing: `outcome_sets_test::test_main_outcomes_all_occur` ("never saw spike/error in 3 matches") already failed at 93a4743, before either piece. Tests: the quick suite, `match`, `career`, `role`, `movement`, `rally`, `libero`, `decision`, `condition`, `strategy`, `determinism`, `court_symmetry`, `sim_boundary`, `performance`.

**Plan as written.** Profile a full world season, set a time budget per in-game day, and run independent matches on the `WorkerThreadPool`, with background pre-simulation (docs/technical-notes.md). Then consider moving the rally engine to a native extension (docs/technical-notes.md).

### P4.1 · Archive the dead legacy files
*done · 2026-12-05*

**Summary.** Six dead legacy scripts archived and detached from their scenes; two the legacy match still writes wait for R7, and `GlobalVariables.gd` for P4.

**Landed.** Archived to `_archive/` (with their `.uid` files) and untracked: `Scripts/GlobalVariables.gd`, `Scripts/Logs/MatchLog.gd`, `Scenes/MatchScene/FrameStepper.gd`, `Scenes/MatchScene/MatchUI/AthleteTacticsPickerUI.gd`, `Scenes/MatchScene/MatchUI/InteractWithOnCourtPlayerButton.gd`, `Scenes/sillydebug.gd` and `Scripts/AthleteDebugTextHolder.gd`. Five were still attached to legacy scenes, so the scenes changed: `MatchScene.tscn` lost the frame stepper on its lights node and the `sillydebug` state label (and `MatchManager` its `StartDebug` call), `Athlete.tscn` lost its floating 3D name label (`TextHolder`), `AthleteTacticsPickerUI.tscn` lost its empty script, and the on-court card's Interact button now toggles its tactics picker through `OnCourtPlayerUI._on_interact_pressed()`. **Not archived:** `Scripts/SubstitutionInfo.gd` and `Scripts/Stats/AthleteMatchPassingStats.gd`, which the inventory called empty but the legacy match writes (`MatchManager` sets each starter's `startingRotationPosition`; `AthletePassState` counts passes into `AthleteStats.matchPassingStats`); nothing reads them, and they go with the legacy match states (R7, docs/legacy-inventory.md). The project imports cleanly and the tests pass.

*Since:* `Scripts/GlobalVariables.gd` was restored on 2026-12-08. Five legacy scripts still use its class name (`MainMenu`, `CareerStartScene`, `ManagementScene`, `CalendarScene`, `SeasonOverviewBackground`) and failed to parse without it; it goes with those screens (P4).

**Plan as written.** Archive the files docs/legacy-inventory.md marks for P4.1 (they were marked "now" on 2026-12-01 and are still tracked): `Scripts/SubstitutionInfo.gd`, `Scripts/Stats/AthleteMatchPassingStats.gd`, `Scripts/GlobalVariables.gd`, `Scripts/Logs/MatchLog.gd`, `Scenes/MatchScene/FrameStepper.gd`, `Scenes/MatchScene/MatchUI/AthleteTacticsPickerUI.gd`, `Scenes/MatchScene/MatchUI/InteractWithOnCourtPlayerButton.gd`, `Scenes/sillydebug.gd`, `Scripts/AthleteDebugTextHolder.gd`. Follow `AGENTS.md`: check no scene or script references each one by path or `uid://` first. *Done when:* none is tracked, the project imports without errors and the tests pass.

### P4.2 · Fill or archive the stub flow stages
*done · 2026-12-05*

**Summary.** The seven stub stages and `TeamSeasonPlan` are gone, their TODOs on A2, A3, E1, E2, E3 and E5; `SimulationDirector` only starts the world.

**Landed.** Deleted (new code, so not archived; git has them): `NationalProgrammeStage` (national teams are `WorldGenerator.select_national_team()` and A4's yearly reselection, their calendar `InternationalCircuit`), `SeasonPlanningStage`, `TrainingStage`, `PlayerConditionStage`, `MatchPreparationStage`, `MatchReviewStage` and `TeamSeasonPlan`, which only they used. `WorldBootstrapStage` keeps its real work (hidden traits, then `WorldGenerator`) and lost its per-team stub calls, which logged three lines for every club at world generation. `SimulationDirector` now holds only the bootstrap stage and `generate_game_world()`; the match stages it also built (`PointBreakStage`, `SetReviewStage`, `LoadTrackingStage`) were never used through it, since `MatchSimulation` makes its own. The TODOs went to the specs that own them: contract negotiation to E1, foreign-player caps to E2, the budget split to E3, match preparation, season planning and post-match review to E5, the training schedule to A2, form and injuries to A3 (already its scope). Tests pass unchanged.

**Plan as written.** `simulation/flow/stages/` still has stubs that only log and hold TODOs: `WorldBootstrapStage`, `NationalProgrammeStage`, `SeasonPlanningStage`, `TrainingStage`, `PlayerConditionStage`, `MatchPreparationStage` and `MatchReviewStage`. Their work has moved elsewhere (`WorldGenerator`, `AthleteLifecycle`, `InternationalCircuit`, `Board`, `CareerLoop`) or belongs to open chunks (A2, A3, E1). For each, move its TODOs to the chunk that owns them, then delete the stub or point it at the real code. *Done when:* no stage is a stub, `SimulationDirector` runs only real stages, and the tests pass.

### P6 · Temperament and sanctions (rules 16, 21)
*done · 2026-12-03 → 2026-12-04*

**Summary.** FIVB sanction scale for players, bench and coaches, delays, the stuffed-repeatedly trigger; a disqualified athlete misses his club's next match of the competition (P6.1).

**Landed.** Done for players, 2026-12-03. `simulation/rules/Sanctions.gd` is the pure model: the chance a court player loses their temper before a rally (5e-5 at temperament 0.5, scaling with temperament cubed, up to 5x under full score pressure and +40 % per point of a run against, capped at 6), what they did (minor misconduct, delay, rude, offensive, aggression; the severe ones likelier when hot-headed) and the FIVB scale: verbal warning then misconduct warning for the team's minor misconducts, penalty, expulsion, disqualification, with a repeat by the same member one step heavier than their last (21.4.2), and delay warning then delay penalties. `MatchSimulation._check_misconduct()` runs at each decision point after the commands, with its own generator (`sanction_rng`, seeded from the match's) so a seeded match plays the same rallies until someone blows up; `sanction_scale` scales it (tests force it). `impose_sanction()` records a `sanction` event (match events, timeline, text printer), gives a penalty's point and service to the opponents outside any rally (it can end a set or the match), and removes an expelled or disqualified player through M7d's chain (a disqualified player who was already expelled is moved to out-for-the-match). A substitution the queue rejects at the decision point is a delay (16.1.3); any other rejected request is let go once (15.11) and is a delay after that. Box score: `sanction_warnings`, `sanction_penalties`, `expulsions`, `disqualifications` per team (penalty points count as opponent errors), and a calibration row. 30 seeded full matches gave 7 sanctions: 4 verbal warnings, a delay warning, a penalty and a delay penalty. Coaches lose their temper too since E4 (`TeamStrategy.coach_temperament`, from the manager): recorded under the member key "coach", with points for penalties and nobody to take off. The stuffed-repeatedly trigger (2026-12-04): each kill block a hitter has run into in the last 8 rallies after the first adds 1.5 to the outburst multiplier (up to 3 of them), counted from the box score (`MatchSimulation.stuffed_rallies`); first guesses. Bench players lose their temper too (2026-12-04), at 0.3 of a court player's chance with the same score and run; an expelled or disqualified one just becomes unavailable (M7d's chain). **Not done:** suspensions for later matches (C2; *since done in P6.1*). Tests: `tests/match/sanctions_test.gd`.

**Plan as written.** Add a hidden `temperament` rating to athletes (reserve it in F4 so saves don't need migrating) and to managers (E4). Very occasionally, under pressure (M8's pressure model: a close late score, a long run against, being stuffed repeatedly), a player or coach blows up and the referee applies the FIVB scale:

- *Minor misconduct* (21.1): a verbal warning, then a yellow card. Recorded, but no sanction.

- *Rude conduct* (21.2.1): a penalty, which is a point and service to the opponent. A second rude conduct by the same team member in the match is an expulsion.

- *Offensive conduct* (21.2.2): expulsion, out for the rest of the set. A second offensive conduct is a disqualification.

- *Aggression* (21.2.3): disqualification, out for the rest of the match. A competition may add a suspension for later matches (C2).

An expelled or disqualified player leaves through M7d's chain, which can leave the team incomplete. Delays (rule 16) belong here too: a team's first delay in a match is a delay warning, and every later one is a delay penalty (point and service). Delays come from temperament and from requests the ledger rejects as illegal (16.1.3). Sanctions are applied between rallies, and those given before or between sets count in the next set (16.2.4, 21.5). Each is a timeline event (R1) and a box-score line (M9). *Done:* a test forces each level and checks the point, the removal and the record; long seeded runs show cards rarely enough that each one is a talking point.

### P6.1 · Suspensions after a disqualification
*done · 2026-12-10*

**Summary.** A player disqualified in a detailed match misses his club's next match of the same competition; saved, in the news, and lapses at the season's end.

**Landed.** `simulation/rules/Suspensions.gd` holds the suspensions in force as plain data in `world.suspensions` (`{"athlete", "club", "competition", "matches"}`, saved with the world; an old save without them loads with none). `Suspensions.disqualified(sim, home, away)` reads a finished match's `sanction` events (athletes only: the coach's key and the team's are skipped) and only reads, so the career notes it from `_on_played` on the worker thread that played the match (P2) and from `finish_match_day`, under `_watched_lock`, by game key; a match played ahead and thrown away notes again when it is played for real, and one without a disqualification clears its key. `CareerLoop._on_result` then calls `Suspensions.after_match()`: the two clubs' suspended players have served one match of that competition (a cup match doesn't serve a league suspension), and the match's disqualified athletes are suspended for `MATCHES_FOR_DISQUALIFICATION` (1, a first guess after the FIVB's own competitions' automatic one-match suspension; decision 64) more. A suspended player is in the squad and paid but out of every lineup and off the bench (`TeamData.unavailable`, as E2's late registrations): a starter means a new six, a bench player just leaves the bench, so a human manager's six stands; when he has served it an AI club picks its six again and a human club gets him back on the bench. A player both waiting for a late registration and suspended stays out until both are done (`Registrations.release` now checks). Whenever a suspension starts or ends, whatever was played ahead goes (`season.presimulated`, the human's own match played ahead). The human club's suspensions are news ("… is suspended for the league's next match"), and the lineup command refuses a suspended player with "is suspended". Suspensions not served by the season's end lapse (`Suspensions.end_season`, at the start of `_on_season_end`), so none carries into a league the club has left; a player who leaves his club (`Registrations.forget`: sold, released, loaned out) drops his. Only detailed matches have sanctions, so in practice suspensions arise in the human clubs' leagues and matches (decision 39). Tests: `tests/competition/suspension_test.gd` (a match names its disqualified athletes, served in the next match of the competition only, a human six stands, saves keep it, lapsing at the season's end, both a late registration and a suspension hold, leaving drops it, the career suspends with the result and clears what was played ahead).

**Plan as written.** Suspensions for later matches after a disqualification (C2's competition rules); `TeamData.unavailable`, from E2's late registrations, can carry them.

## Phase 9: Multiplayer

### N2.1 · TLS, session expiry and a protocol document
*partial (what is left is in ROADMAP.md) · 2026-12-05*

**Summary.** Sessions expire after 24 h disconnected; docs/protocol.md documents every message. Open: N2.1 (TLS in practice).

**Landed.** `RoomManager.SESSION_EXPIRY` (24 hours, a first guess): `tick()` (on the transport's clock) calls `expire_sessions()`, which forgets a session that has stayed disconnected that long, with its token, greeting and login, so the token no longer resumes it; its seats stay with the AI cover. A session that comes back in time is untouched, and a connected one never expires. `docs/protocol.md` is the protocol as the code has it: transport and encoding, the session (hello, tokens, resuming with `have`, expiry), every client and server message with its fields and replies, the lobby's invites and team keys, rooms, the decision clock and chat; `ServerMessages`' outdated header now points to it. **Not done:** TLS beyond `listen()`'s `TLSOptions` parameter (no certificate setup or test; a reverse proxy is the other route). Tests: `tests/server/session_expiry_test.gd`.

**Plan as written.** TLS (`wss://`; `listen()` takes `TLSOptions`, or a reverse proxy), session expiry, a protocol document beyond `ServerMessages`' header.

### N0 · Command journal replay test (can be done any time)
*done · 2026-12-02*

**Summary.** A match rebuilds from seed and command journal to the same hash.

**Landed.** `MatchCommand.from_dict()` rebuilds any command from `to_dict()` (which now also carries substitution slots). `MatchSimulation.command_journal` records every accepted `submit_command()` with its logical position (`set`, `before_rally`); AI commands come from the seed and aren't journaled. `submit_journal_for_next_rally()` replays a journal, and `MatchSaveData` stores it. `tests/match/command_journal_test.gd` round-trips every command type and rebuilds a 110-rally match with a human team (timeout, substitution, tactic change, libero change, forced removal, set-2 lineup) to the same rally-by-rally hash; R1's timeline hash can replace it later.

**Plan as written.** Serialise every `MatchCommand` submitted during a seeded match, then rebuild the match from seed + journal and require the same timeline hash. Add `to_dict()`/`from_dict()` to `MatchCommand`. *Done:* the test passes, and a round-trip test covers every command type.

### N1 · Dedicated server shell
*done · 2026-12-03*

**Summary.** Rooms, loopback clients, a server-owned `MatchSimulation`; runs from the project or as an exported server (N1.1).

**Landed.** Done except the export preset, 2026-12-03. `_newhierarchy/server/`: `ServerMessages` (protocol v1: plain dictionaries through `var_to_bytes`/`bytes_to_var` with objects never allowed, a 256 KB cap, version checks), `RoomManager` (hello with protocol and timeline versions first, then create a room, join a seat, commands, decision answers, advance; it never blocks and returns the replies to send), `MatchRoom` (the server-owned MatchSimulation; a seated client's in-rally decisions come through a `ScriptedDecisionProvider`, so the match stops at them until the client answers; commands only for your own team; the timeline streamed to both seats as it grows) and `LoopbackClient` (an in-process client holding only the timeline it was sent; it answers decisions with the AI's choice unless given its own). `server_main.gd` is the entry script: without `--listen` it plays a loopback match and prints it (seed 7: 1,522 events streamed to each client, about 1,300 messages, 4.5 s). A test plays a full match between two loopback clients: both hold the server's exact timeline, and with AI answers it is the same match as the AI playing alone. **Needs you:** the headless server export preset; `export_presets.cfg` is still Godot 3's, with paths on your machine. *Since:* the user removed that Godot 3 file on 2026-12-05; the preset landed as N1.1 (2026-12-08). Tests: `tests/server/loopback_match_test.gd`.

**Plan as written.** A headless server export preset and entry script, a room manager, and an in-process loopback "client" that plays a head-to-head match through the message layer with no network. *Done:* a headless test plays a full match between two loopback clients.

### N1.1 · Server export
*done · 2026-12-08*

**Summary.** `ServerMain.tscn` is the main scene of a dedicated-server export, which takes the same arguments as `server_main.gd`. Open: N1.2.

**Landed.** An exported build ignores `-s`, so the server's work moved from `server_main.gd` to `ServerNode.gd`, and `project.godot` gives the `dedicated_server` feature its own main scene, `ServerMain.tscn`. `export_presets.cfg` is the user's and gitignored: it now has a "Linux Server" preset (the Linux one with `dedicated_server=true`) beside the user's Windows and Linux ones, and all three include `Data/*.txt`, without which an export has no name lists. Checked with a release export: it plays the seed 7 loopback match as the project does (1–3, 1,792 events). The build is about 580 MB of mostly models and textures (open: N1.2).

**Plan as written.** The headless server export preset, which needed the user's export setup.

### N2 · Protocol & transport
*done · 2026-12-03*

**Summary.** WebSocket server on localhost: sessions, reconnect and resume, size and rate limits. Open: N2.1.

**Landed.** Done for ws:// on localhost, 2026-12-03. `server/WebSocketServerTransport.gd` accepts WebSocket connections on a `TCPServer`, never blocks (`poll()`), caps message size and rate-limits each connection (200 a second; the rest of that second's messages are refused). `RoomManager` now has sessions: hello gets a random session token; a later hello with the token (and how many events the client has) takes the session back, rejoins its seats and sends the missed events. A dropped connection leaves its seats to the AI (`MatchRoom.leave`) until it returns. Decision requests carry a key and are asked again on every advance until answered, so a lost message can't stall a room; repeated or overtaken answers are stale and ignored. `server/WebSocketMatchClient.gd` is a headless client for tests and bots. `server_main.gd -- --listen=PORT` serves rooms until stopped. A test plays a short match on localhost, drops the away client after six rallies, plays on under AI cover, reconnects it with its token, and finishes with both clients holding the server's exact timeline. **Not done:** TLS (`listen()` takes `TLSOptions`, untested here; a reverse proxy works too), session expiry, and a protocol document beyond `ServerMessages`' header. Tests: `tests/server/websocket_match_test.gd`.

**Plan as written.** The versioned message schema, a WebSocket (`wss://`) transport, a handshake with version checks, session tokens, reconnect and resume, size limits and rate limits. *Done:* two headless clients on localhost play a match; killing and reconnecting one mid-match resumes it under AI cover.

### N3 · Accounts
*done · 2026-12-03*

**Summary.** Accounts with PBKDF2 passwords, expiring tokens, mute and block lists.

**Landed.** Done, 2026-12-03. `server/AccountStore.gd`: names of 3–20 letters, digits or underscores, unique whatever the case; passwords of at least 8 characters stored as PBKDF2-HMAC-SHA256 (20,000 rounds, random salt, checked against RFC 7914's vector) and compared in constant time; the same answer for an unknown name and a wrong password; random login tokens kept only as their SHA-256, expiring after 30 days, with logout; mute (one way) and block (both ways, for invites and matches later) lists; `to_dict`/`from_dict` for saving. `RoomManager` takes an optional store and handles `register` and `login` (by password or account token) messages; `account_of(session)` names the account. Not yet used to gate rooms or invites (N4). Tests: `tests/server/accounts_test.gd`.

**Plan as written.** Per-server registration and login, password hashing, tokens, mute and block lists. *Done:* tests for register, login, a bad password and token expiry.

### N4 · Head-to-head match, full speed
*partial (what is left is in ROADMAP.md) · 2026-12-03*

**Summary.** Lobby with invite codes, ranked results to the ladder, the between-rally decision clock.

**Landed.** Lobby part done, 2026-12-03: `RoomManager` takes the server's world and ladder; `invite` gives a random six-character code for a chosen team ("club:<id>" or "national:<nation>"), `accept` with another team creates the room and seats host and guest; blocked players can't take each other's invites, the same team can't play itself, and a ranked match's result goes to the ladder once. Tests: `tests/server/lobby_test.gd`. The between-rally decision clock (`MatchRoom.decision_clock`, a room setting; 0 is off): the next rally starts when every present seated manager is ready (an "advance" means ready) or the clock runs out, and an accepted timeout stops it for the timeout's length; the transport runs every room's clock each poll (`RoomManager.tick`). Tests: `tests/server/decision_clock_test.gd`. **Not done:** the result screen and streamed playback on a client (with R6).

**Plan as written.** Lobby and invite codes, team choice from the server's world, streamed timeline playback (seam 6), the between-rally decision clock, AI cover on disconnect, the result screen. Depends on R6, M7, N2.

### N7 · Points-budget teams
*done · 2026-12-03*

**Summary.** One public price function; the server re-prices uploaded squads. Open: N7.1.

**Landed.** Done except the builder screen, 2026-12-03. `simulation/athlete/AthletePricing.gd`: one public price rising in every attribute that helps on court (skills above 20 to the power 1.6, so stars cost more than the sum of their parts; height, jump, speed, stamina and game read linearly), range checks against what the generator, ageing and injections produce (a test ages a world five years and every athlete passes), reach heights that must follow from height and jump, and `build_within_budget()`, a greedy builder by overall per price. `server/TeamUpload.gd` rebuilds an uploaded squad from plain data, checks types, ranges, duplicates and size, re-prices it on the server whatever the client claimed, and refuses it over budget; the clear-injuries and clear-form toggles travel with it until A3 gives athletes injuries and form (fatigue never travels: it isn't saved data). The weights are first guesses. **Not done:** the team-builder screen (G-phase) and choosing from a server's world or an uploaded save in the lobby (N4). Tests: `tests/server/team_upload_test.gd`.

**Plan as written.** The price function, the team builder (from any world: default, server, uploaded save), server-side re-pricing and range checks, and the clear-injuries and clear-form toggles. *Done:* a doctored upload is either rejected or priced over budget.

### N8 · Ranked ladder
*done · 2026-12-03*

**Summary.** Glicko-2 ratings, matchmaking, ranked rules, leaderboard. Open: N8.1.

**Landed.** Done as server logic, 2026-12-03. `server/Glicko2.gd` implements Glicko-2 (tested against Glickman's worked example: 1464.06, 151.52, 0.05999). `server/RankedLadder.gd`: ratings per account, rated once per period against opponents' start-of-period ratings (idle players only grow less sure); a matchmaking queue pairing the longest-waiting player with the closest rating inside both players' windows (100 points, widening 5 a second up to 600), never a blocked pair (N3); the ranked rules as data (points-budget squads of 12, FIVB format, full speed, injuries and form cleared; the budget of 1,800 is a first guess against N7's prices); and a leaderboard of players with at least 5 rated games and a deviation under 150. Saved with `to_dict()`. Ranked rooms from N4's lobby report their results to it. **Not done:** how long a period is (a server setting), and the official server's global ladder (N13). Tests: `tests/server/ranked_ladder_test.gd`.

**Plan as written.** Glicko-2 ratings, matchmaking, ranked rules, leaderboards.

### N14 · Chat & moderation
*done · 2026-12-03*

**Summary.** Preset phrases, optional free text, mute and block, reports, kick and ban. Open: N14.1.

**Landed.** Done as server logic, 2026-12-03. `server/ChatModeration.gd`: a catalogue of preset phrases (ids, so clients can translate them), free text only when the admin turns it on (200 characters at most), delivery that skips anyone who muted or blocked the sender (N3's lists), reports kept for the admin, admins named in the server's config who can kick (the transport closes the account's connections) and ban for a time or for ever (no login while banned; admins can't ban admins). `RoomManager` handles `chat` (to the other seat of the room), `report`, `kick` and `ban`. **Not done:** chat outside rooms (lobbies, N4), the shout catalogue (N5), a word filter for free text, and admin tools to read reports. Tests: `tests/server/chat_moderation_test.gd`.

**Plan as written.** Preset phrases, free-text chat as an admin option, reporting, kick and ban.
