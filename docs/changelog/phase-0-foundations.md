# Changelog: Phase 0: Foundations

Changelog entries for this phase, moved from `CHANGELOG.md` (which is now the index: one summary row per chunk, linking here). Entries are history: see "How to read this file" there.

<a id="f1"></a>
### F1 · Repo hygiene
*done · 2026-11-30*

**Summary.** Saves and zip backups untracked, stray root files gone; saves go to `user://`.

**Landed.** Done.

**Plan as written.** Untrack `save_test.tres` and the `*.zip` backups (`git rm --cached`, see the baseline entry for the commands). `*.zip` is already in the working-tree `.gitignore`. Move or delete the root `ServingStrategyIndividual.gd`, `blankfile.txt` and `.codex`. Saves should go to `user://`, not `res://`. *Done:* `git ls-files` has no zips or saves, and the project opens without errors.

<a id="f2"></a>
### F2 · Headless test runner
*done · 2026-11-30*

**Summary.** `tests/run_all.gd` finds `*_test.gd`, runs files in parallel workers, never hangs, exits 0 or 1.

**Landed.** Done.

**Plan as written.** Add `_newhierarchy/tests/run_all.gd` (a SceneTree script) that finds `*_test.gd`, runs each test, prints pass/fail, always `quit(code)`s, and never hangs on a failed assertion. Use explicit checks instead of `assert`. Fix or update `SystemValidatorSmokeTest` (it fails at line 20). *Done:* `godot --headless -s res://_newhierarchy/tests/run_all.gd` exits 0 or 1.

<a id="f2-1"></a>
### F2.1 · Quick test run
*done · 2026-12-08*

**Summary.** `run_all.gd -- --quick` leaves out the tests files list in `SLOW_TESTS` (~27 s, the usual check before a commit); short files share a worker.

**Landed.** On a 6-core, 12-thread machine the suite took about 84 s and 810 s of processor time, all of it busy. Short files (and short tests of `PARALLEL_TESTS` files) now share a worker, because starting a process and compiling the sim cost more than most files' tests; if a shared worker dies, its files run again one to a worker. Workers skip Godot's crash handler, which took over a minute to print a backtrace. `CalibrationHarness` plays in background mode (the same report, 2.35 times as fast, `run_calibration.gd` included), `determinism_test` plays six blocks of rallies instead of eight, and a filter applies before files are loaded with `--serial` too. A file's `SLOW_TESTS` (tests over about 5 s in a full run, plus those sharing the same long match) are left out by `--quick`; the runner fails a file whose list names a missing test. Full suite about 70 s; quick run about 27 s. `AGENTS.md` asks for the quick run before a commit, not the whole suite, and `tools/cloud_setup.sh` runs it.

**Plan as written.** Make the tests faster, add a quick run, and don't require every test once it exists (the user, 2026-12-08).

<a id="f3"></a>
### F3 · Cut the Console/UI dependency from sim data
*done · 2026-11-30*

**Summary.** Sim data no longer touches `Console` or `PlayerChoiceState`; `AthleteGenerator(rng)`; a headless match plays to the end.

**Landed.** Done.

**Plan as written.** Remove `Console` and `PlayerChoiceState` from `TeamData`. Move player generation into a sim-side `AthleteGenerator(rng)` and route logging through `SimulationEventLog`. *Done:* a headless script builds two teams and runs `MatchSimulation.play_match()` to completion with a fixed seed.

<a id="f4"></a>
### F4 · Own athlete model
*done · 2026-12-03*

**Summary.** `AthleteData` is the sim's athlete (identity, physicals, skills, potential, hidden temperament); legacy `AthleteStats` subclasses it.

**Landed.** Done, 2026-12-03. `simulation/athlete/AthleteData.gd` is the sim's athlete: identity (`athlete_id`, names, `nationality_id`, `birth_date` as a `GameDate` day with `age_on()`), physicals, skills, `potential` (a placeholder ceiling on `overall()`, which moved here from `WorldGenerator`, until A1) and the hidden `temperament` (0–1, for P6). Copied fields keep their legacy names so the legacy `AthleteStats` could become a subclass of it, keeping only legacy-only fields (shirt number, freshness, salary, legacy `role`, …) and the old evaluations; the legacy scenes pass `AthleteStats.new` to `TeamData.Populate` so they still get those. Per-match runtime state: exported fields are what a save keeps; `rotation_position` is a plain (unsaved) field; fatigue lives in `MatchConditionTracker`, stats in `MatchStatsRecorder`, and both only touch `TeamMatchData`'s copies (a test now checks a match leaves every saved field of the world's athletes unchanged). The new traits come from an RNG seeded by the athlete's ID, so every seeded world, squad and match is exactly as before (fingerprints unchanged). `SimulationWorldState`'s empty `athletes`/`free_agents` lists and `TeamData.squad` are gone: `players`/`free_agent_players` and `match_players` hold the athletes. `sim_boundary_test` forbids `AthleteStats`. Tests: `tests/world/athlete_data_test.gd`.

*Since:* the fields and methods first copied from legacy classes (`AthleteData`, `TeamData`, `TeamStrategy`, `SimulationWorldState`) were renamed to snake_case on 2026-12-03, together with every legacy caller (moved from `AGENTS.md`, 2026-12-08).

**Plan as written.** Fill in `AthleteData` (identity, nationality, DOB, physicals, skills, potential, hidden attributes such as `temperament` for P6) and give it a separate per-match runtime state (fatigue, on court, stats). Migrate `_newhierarchy` off `AthleteStats` (an adapter at first, then a full replacement). Copy `AthleteStats` fields into `AthleteData` as they are needed, but not its position evaluations (`SetterEvaluation` … `SkillTotal`): those get rebuilt more completely (decision 21). *Done:* no `AthleteStats` references under `_newhierarchy/simulation`.

<a id="f5"></a>
### F5 · Move Enums into the sim
*done · 2026-11-30*

**Summary.** `SimEnums` in the sim; the boundary test forbids the legacy `Enums`.

**Landed.** Done: `SimEnums`; the boundary test forbids the legacy `Enums`.

**Plan as written.** Copy the needed enums (`Phase`, `Role`, …) into `_newhierarchy/simulation/` and remove the `res://Scripts/World/Enums.gd` preloads.

<a id="f6"></a>
### F6 · Determinism test
*done · 2026-11-30*

**Summary.** Same seed and inputs give identical results and replay hashes (`tests/match/determinism_test.gd`).

**Landed.** Done: `tests/match/determinism_test.gd`, replay hash over 60 seeded rallies, both starting ends.

**Plan as written.** Run the same seed twice and require identical results and replay hashes. Add it to the runner.

<a id="f7"></a>
### F7 · Write down conventions
*done · 2026-11-30*

**Summary.** `AGENTS.md` (imported by `CLAUDE.md`): sim rules, coordinates, units, style, how to run things.

**Landed.** Done: `AGENTS.md`, imported by `CLAUDE.md`.

**Plan as written.** Add a short `CLAUDE.md`/`AGENTS.md`: sim rules (the architecture rules in ROADMAP.md), coordinate system (which axis is the net, which sign is which side), units (m, s), naming, and how to run tests. This saves every later session from rediscovering them.

<a id="f8"></a>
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

<a id="f8-1"></a>
### F8.1 · Read the rest of `RulesProfile`
*done · 2026-12-10* (first piece 2026-12-05)

**Summary.** Timeouts, technical timeouts, the set interval and the court come from the profile: each match holds its `CourtGeometry`, and courts from 14 m x 7 m up to the standard 18 m x 9 m are playable.

**Landed.** The timeline's clock already read `timeout_seconds` and `set_interval_seconds`; the players' rest didn't: `MatchConditionTracker` had its own `TIMEOUT_SECONDS` (30) and `SET_BREAK_SECONDS` (180), now gone, and a timeout and a set break rest everyone for the profile's times (the same numbers by default, so seeded matches are unchanged). Technical timeouts (`technical_timeouts_at`, empty in the FIVB profiles): at the decision point after the leading team reaches a listed score, outside the deciding set, both teams rest for the new `technical_timeout_seconds` (60, as when the FIVB had them), once a set at each score; it is a `technical_timeout` timeline event with its length on the clock, the text printer names it, and since neither team called it there is no hidden timeout effect (M7c). `validate()` refuses negative times and a technical timeout at a score below 1. **Not done:** court dimensions from the profile (`CourtGeometry` is still static and `validate()` still refuses a non-standard court). Tests: `tests/match/technical_timeout_test.gd`.

**Landed (2026-12-10): court size per match.** `CourtGeometry` is now also a value (`half_length`, `half_width`, `attack_line`, `contains()`, `keep_in_free_zone()`); its constants are the standard court, `CourtGeometry.standard()` holds them, and static callers without a match still use them. `RulesProfile.court()` builds the match's court (the shared standard one for the default dimensions); `MatchSimulation.court` and `RallyState.court()` read it. On it: `BallFlight.lands_in`, `inside_antennae`, `judge` and `follow` (an optional court; the standard one when null), so serves, attacks, free balls, net cords, leaving a ball, reading a serve and where an unplayed ball lands all judge in and out on the match's court; the back-row take-off fault and the set technique read its attack line; pass classification (`PassAttempt.classify`), the attack's aim grid (kept in proportion), tool, tip, recycle and deeper targets, the block's deflections, the post rescue and the serve's contact point and motion plan read its lines; serve targets are clamped the same distance inside its end line and sidelines; the server keeps their distance behind its end line; and the planner keeps every goal and recovery spot inside the court's 3 m free zone (`PlayerTrack.court`). `validate()` accepts courts from 7 m to 9 m deep a half, 7 m to 9 m wide, with an attack line from 2 m to 3 m in the front half; it refuses anything larger than standard (the tactics are laid out for it and are not retuned). A non-standard timeline records its court (`MatchTimeline.court`, empty for the standard court so standard timelines and their hashes are unchanged), and the 2D player draws the match's own court, attack lines and antennae at the standard view's scale (`TimelineCourt2D.court_lines()`). The standard court plays exactly as before: both fingerprint probes are unchanged. Still on the standard court by design: formation and tactic spots (scaling them is tactics retuning, out of scope), and the back-row contact depth `SpikeJump` plans from the 3 m line, which is behind any accepted attack line and so always legal. Tests: new `tests/match/court_size_test.gd` (a ball judged on a 15 m x 8 m court, no player planned outside its free zone, a seeded match there plays to the end and its timeline keeps the court), `rules_profile_test::test_other_courts_are_accepted_in_range`, `timeline_player_test::test_the_court_follows_the_profile`.

**Plan as written.** Read the rest of `RulesProfile`: court dimensions (`CourtGeometry` from the profile; `validate()` rejects a non-standard court until then), timeout length, technical timeouts, the set interval. The warm-up is P8.

*Court size, as proposed in `docs/done-when.md` (2026-12-09):* a match played under a profile with another court size keeps every line call, position and serve to that court, and a standard match is unchanged. (a) `CourtGeometry` becomes a value the match holds, the standard one giving today's play; (b) in, out, attack line, flight and planner read it; (c) `validate()` accepts sensible sizes and refuses the rest, and a seeded match plays to the end on a smaller court; (d) the 2D player draws the match's own lines. Out: beach volleyball, tactics retuned for other sizes, a screen to choose a size, player counts other than six.

<a id="f9"></a>
### F9 · One source of court geometry
*done · 2026-11-30*

**Summary.** `CourtGeometry` with real 9 m halves is the one source of court dimensions; symmetry test.

**Landed.** Done: `CourtGeometry`, real 9 m halves, symmetry test.

*Moved from `AGENTS.md`, 2026-12-08:* the sim uses real dimensions (9 m from net to end line, 9 m wide, attack line at 3 m), all from `CourtGeometry`. Depth values in strategy and role data were doubled from the old 4.5 m half-court, so the layout is unchanged but at real scale; the pass target when the setter passes (3.13 m) was already real-scale and left alone. Local z mirroring was inconsistent; all conversions now go through `CourtGeometry`. The debug scene's 2D minimap panel was laid out for a square court and now maps 18 m onto the same panel, so it draws depth at half the scale of width (R3 retires it). Back-row attack contact was then about 5.5–5.9 m from the net. *Since:* M2c takes contact depth from the spike jump (`docs/spike-contact.md`).

**Plan as written.** The new sim treats a half-court as 4.5 m deep (`RallyEngine.COURT_HALF_LENGTH`, serve-target bounds, server position), but a real half-court is 9 m, and the legacy 3D scene uses real depths. Put court dimensions in one `CourtGeometry` (later part of F8's `RulesProfile`), use real dimensions, and fix the inconsistent local-Z mirroring (see `AGENTS.md`, "Known geometry issues"). Expect rally balance to shift, so do this before M10 calibration.

<a id="f10"></a>
### F10 · Split the longest sim files
*done · 2026-12-08*

**Summary.** `RallyEngine` and `CareerLoop` keep the flow and the state; static helper classes hold the rest. `career_fingerprint_probe.gd` checks career refactors.

**Landed.** The same play and the same careers: both fingerprint probes are unchanged, and so is the time a rally takes. `RallyEngine.gd` went from 2,109 to about 990 lines: `RallyRecorder` (touches, snapshots, step text), `RallyFaults` (rule faults), `RallyRescues` (balls that went wrong, free balls) and `RallySetPlanner` (the second ball, the dump). `CareerLoop.gd` went from 1,629 to about 850: `CareerCommands` (one function per command; the club check and the journal entry are in one place), `CareerBoard` (targets, verdicts, the job market) and `CareerTransfers` (windows, bids, the winter market and their news). The new classes are static functions that take the engine or the loop, so saves and the public API are unchanged. `VectorData` replaces 13 copies of the Vector3-to-dictionary helpers, `RallyState.match_data_for()` two copies of that lookup, and gravity is defined only in `BallFlight`. New: `tests/framework/career_fingerprint_probe.gd`, three seasons of a manager who sends every kind of command, is sacked and takes a new job, then a detailed match day. `PlayerMovementPlanner` and `MatchSimulation` are long but each does one job, so they were left.

**Plan as written.** Split the two longest and most often changed sim files along their own seams without changing behaviour (the user, 2026-12-08).
