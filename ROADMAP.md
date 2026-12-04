# FreeVolleyball — Roadmap

Written 2026-11-29 from a full read of the repo at commit `b1cffbd` (plus uncommitted edits), and from two design documents kept outside the repo: *Volleyball GDD slash checklist.odt* (the GDD) and *volleyball process flow outline.odt* (the process flow). Section 7 maps their contents onto chunks. The goal is a semi-serious volleyball manager: every nation gets club competitions, nations play international tournaments, and matches are simulated first and *replayed* by the graphics.


## 1. Where the project is now

### Two codebases live side by side

|  | Legacy (`Scripts/`, `Scenes/`, ~11.5k lines) | New (`_newhierarchy/`, ~7.9k lines) |
| - | :-: | :-: |
| Match logic | Inside 3D nodes: `TeamNode`, `Athlete`, per-athlete/per-team state machines (`AthleteSpikeState` alone is 1,180 lines). Sim and rendering are fused. | `MatchSimulation` → `RallyEngine` → `*Attempt` → `*Outcome`. Pure `RefCounted`, seedable RNG. This is the right direction. |
| World | `GameWorld` → `Continent` → `Nation` → league of `TeamData`, built from `Data/nationsAndPop.txt`. Works, but it's tied to UI state (`PlayerChoiceState`). | `SimulationWorldState`, `SimulationDirector` and the stage classes (`WorldBootstrap`, `NationalProgram`, `SeasonPlanning`, `Training`, …) are **all stubs**: they log and leave TODOs. |
| Calendar/competitions | `Tournament` (round robin), `ScheduledMatch`, calendar UIs. | Nothing yet. |
| Graphics | 3D court, MakeHuman models, animations, camera, match UI panels. | `CourtMiniMap` 2D view and `simulation_scene.gd` debug harness (it's the current main scene). `presentation/{adapters,athlete,match}` are **empty folders**. |
| Tactics | Serve/receive/block option UIs. | `TeamSystem` with 36 `PlayerRoleDefinition`s (6 rotations × 6 players), `SystemValidator`, `SystemLibrary`, and the role/system editor in `Scenes/ManagementScene/Roles`. |


### What the new match engine does

- Serve → receive → set → attack → block, with skill-vs-skill rolls, serve plans (target, type, aggression), set-option analysis (`SetPlayAnalysis`), reachable-blocker analysis, and player movement tracking (`PlayerMovementPlanner`).

- It produces step messages, per-phase court snapshots and a replay dictionary (`RallyReplayBuilder`) per rally, and `Score` handles sets, the fifth set and side switches.

### Gaps and problems I found (with evidence)

1. **Rallies can't go past one attack.** `AttackAttempt` either errors or goes "in play". Then `BlockAttempt` resolves as *kill*, *stuff* or *soft touch*. A soft touch swaps teams but leaves `next_phase = Block` (`RallyEngine.gd:126`, `_resolve_defence_phase`), so the next loop blocks again with an empty set option and ends the rally as "no reachable blocker". There's no dig, transition attack, free ball, overpass, cover or tip.

2. **The sim still depends on the legacy layer.** The new code refers to `AthleteStats` 188 times. `AthleteData` is an empty `Resource`. `TeamData.Populate` calls the `Console` autoload (a UI scene) and takes `PlayerChoiceState`. Because of this a headless script **can't compile the match sim**: `godot --headless -s probe.gd` fails with *"Identifier not* *found: Console"*. I couldn't run a full match outside the editor to measure balance.

3. **Naming makes the rally hard to follow.** In `RallyState`, `attacker`/`defender` mean "team that last sent the ball over" and "team that has it now". `defender` is the side that sets and spikes.

4. **Tests are thin and one fails.** `SystemValidatorSmokeTest.gd:20` fails an assertion, and because `quit()` is never reached the process hangs. There's no test runner and nothing tests the match engine.

5. **Payloads are untyped.** Replays, snapshots and set options are nested `Dictionary`s with string keys, so the contract between sim and graphics isn't written down anywhere.

6. **`TeamStrategy.gd` is 1,242 lines**, and the commit message says it's "still junk". The folder `team/strategy/` already holds split-out stubs (`TeamServeStrategy`, `TeamBlockStrategy`, …) of 10–19 lines each.

7. **World scale.** The legacy rule `clamp(pop / 700000, 2, 30)` gives 223 nations, about 2,970 clubs and about 35,650 players. Every nation gets at least 2 clubs of 12, so the Vatican (pop. 900) fields 24 professionals. Whether full rally simulation of ~3k clubs' fixtures each week is fast enough in GDScript hasn't been measured.

8. **Repo hygiene.** `save_test.tres` (34 MB) and six `.zip` snapshot backups are tracked in git even though `.gitignore` lists `save_test.tres`. There's also a stray root `ServingStrategyIndividual.gd` and an empty `.codex` file.


## 2. Target architecture

```
Data (txt/json/tres)          ┌──────────────── SIMULATION (no Nodes, no autoloads) ─────────────┐
  nations, names, formats ──▶ │ world model ─▶ calendar ─▶ competitions ─▶ match sim (detailed)     │
                              │      ▲                                  │                         │
                              │ athlete lifecycle, finance, AI managers │ MatchTimeline / Result  │
                              └─────────────────────────────────────────┼─────────────────────────┘
                                                                        ▼  (versioned, typed)
                              ┌──────────────── PRESENTATION (reads records only) ───────────────┐
                              │ 2D court replay · 3D replay (legacy models/anims) · stats · UI     │
                              └──────────────────────────────────────────────────────────────────┘
                                 player input ─▶ Commands (tactics, subs, timeouts) ─▶ simulation
```

Rules I suggest committing to:

- **The simulation never touches `Node`, the scene tree or autoloads**, and every random roll goes through an injected `RandomNumberGenerator`. The same seed and inputs give the same match, and everything runs headless.

- **The graphics only consume records.** A 3D athlete animates toward keyframes; it never decides outcomes.

- **Players influence the sim only through commands** applied at legal decision points. At first that means between rallies (subs, timeouts, tactic changes) and before a match (lineups, systems). Keep the door open for an "arcade" mode with in-rally input (e.g. calling the set or the serve target), depending on user testing. Decision points inside the rally engine should go through one `DecisionProvider` interface (AI by default) so a human provider can be plugged in later.

- **Gender is chosen at new game.** Each save is one world, either men's or women's. Anything that depends on gender reads it from the world/competition rules: net height (2.43 m / 2.24 m), athlete generation ranges, calibration targets and models.

- **The world advances in daily ticks.** Coarsen only if performance requires it.

- **Simulation work is deterministic and isolatable**, so it can run on worker threads. Each match gets its own seed derived from `(world_seed, match_id)`, reads a snapshot of its inputs and returns a result without touching shared state. See section 8.

- **Every match is simulated in detail.** Don't optimise early. A statistical *fast* fidelity is added only once profiling shows world-scale detailed simulation is too slow (see M11, P2). Keep `MatchResult` / box score independent of the engine so a fast mode can be added later.

- **The replay is a timeline of key events.** Each entry has a timestamp, the event (serve, touch, block, substitution, timeout, fifth-set coin toss, side switch, …) and where every player is and what they're doing at that moment. Players react to events of every kind, not only ball contacts. The first consumer is a text printout, then the 2D helper. 3D comes last and interpolates between the same entries.


## 3. High-level phases

| Phase | Outcome | Depends on |
| - | - | - |
| **0. Foundations** | The sim compiles and runs headless, a test runner exists, the repo is cleaned, the legacy dependency is cut | — |
| **1. Complete match engine** | Full rally loop (dig/transition/free ball), libero, subs, timeouts, fatigue, box-score stats, AI in-match decisions, balance targets met | 0 |
| **2. Replay contract & presentation** | Typed, versioned replay schema, a 2D replay player, then a 3D replay that reuses legacy models and animations | 1 (schema can start in 0) |
| **3. World model** | Nations, talent pools scaled by population and volleyball culture, athletes, clubs, leagues, national federations | 0 |
| **4. Calendar & competitions** | Daily calendar, league formats, promotion/relegation, cups, continental club comps, VNL / Worlds / Olympics with qualification, rankings | 3, 1 |
| **5. Athlete lifecycle** | Ageing, potential, training, form, injuries, youth intake, retirement, national-team selection | 3, 4 |
| **6. Economy & AI clubs** | Contracts, wages, transfers/free agency, budgets, AI managers that build squads and pick tactics | 3, 5 |
| **7. Manager game loop & UI** | Career start, inbox/day advance, squad, tactics editor, match day (watch/skip), tables and stats | 1–6 |
| **8. Persistence, performance, polish** | Save/load of the whole world, multi-season soak tests, profiling, balance passes, retiring the legacy code | all |
| **9. Multiplayer** (section 10) | Dedicated server, head-to-head matches with live coach shouts, ranked ladder, shared and async career worlds | 7, 8 (seams in 10.3 apply now) |


Phases 1–2 and 3–4 can run in parallel once Phase 0 is done. Section 11 plans IK and procedural animation (V-chunks) as an extension of Phase 2. Section 12 plans the replay viewer (rewind, slow motion, multiple angles; R8–R16).


## 4. Session-sized chunks

Each chunk should fit one agent session. Each one lists what "done" means, which should be checkable headless wherever possible. IDs are for reference in commits and issues.

### Phase 0 — Foundations

- **F1. Repo hygiene.** *(Done.)* Untrack `save_test.tres` and the `*.zip` backups (`git rm --cached`, see section 8 for the commands). `*.zip` is already in the working-tree `.gitignore`. Move or delete the root `ServingStrategyIndividual.gd`, `blankfile.txt` and `.codex`. Saves should go to `user://`, not `res://`. *Done:* `git ls-files` has no zips or saves, and the project opens without errors.

- **F2. Headless test runner.** *(Done.)* Add `_newhierarchy/tests/run_all.gd` (a SceneTree script) that finds `*_test.gd`, runs each test, prints pass/fail, always `quit(code)`s, and never hangs on a failed assertion. Use explicit checks instead of `assert`. Fix or update `SystemValidatorSmokeTest` (it fails at line 20). *Done:* `godot --headless -s res://_newhierarchy/tests/run_all.gd` exits 0 or 1.

- **F3. Cut the Console/UI dependency from sim data.** *(Done.)* Remove `Console` and `PlayerChoiceState` from `TeamData`. Move player generation into a sim-side `AthleteGenerator(rng)` and route logging through `SimulationEventLog`. *Done:* a headless script builds two teams and runs `MatchSimulation.play_match()` to completion with a fixed seed.

- **F4. Own athlete model.** *(Done, 2026-12-03. `simulation/athlete/AthleteData.gd` is the sim's athlete: identity (`athlete_id`, names, `nationality_id`, `birth_date` as a `GameDate` day with `age_on()`), physicals, skills, `potential` (a placeholder ceiling on `overall()`, which moved here from `WorldGenerator`, until A1) and the hidden `temperament` (0–1, for P6). Copied fields keep their legacy names so the legacy `AthleteStats` could become a subclass of it, keeping only legacy-only fields (shirt number, freshness, salary, legacy `role`, …) and the old evaluations; the legacy scenes pass `AthleteStats.new` to `TeamData.Populate` so they still get those. Per-match runtime state: exported fields are what a save keeps; `rotation_position` is a plain (unsaved) field; fatigue lives in `MatchConditionTracker`, stats in `MatchStatsRecorder`, and both only touch `TeamMatchData`'s copies (a test now checks a match leaves every saved field of the world's athletes unchanged). The new traits come from an RNG seeded by the athlete's ID, so every seeded world, squad and match is exactly as before (fingerprints unchanged). `SimulationWorldState`'s empty `athletes`/`free_agents` lists and `TeamData.squad` are gone: `players`/`free_agent_players` and `match_players` hold the athletes. `sim_boundary_test` forbids `AthleteStats`. Tests: `tests/world/athlete_data_test.gd`.)* Fill in `AthleteData` (identity, nationality, DOB, physicals, skills, potential, hidden attributes such as `temperament` for P6) and give it a separate per-match runtime state (fatigue, on court, stats). Migrate `_newhierarchy` off `AthleteStats` (an adapter at first, then a full replacement). Copy `AthleteStats` fields into `AthleteData` as they are needed, but not its position evaluations (`SetterEvaluation` … `SkillTotal`): those get rebuilt more completely (decision 21). *Done:* no `AthleteStats` references under `_newhierarchy/simulation`.

- **F5. Move Enums into the sim.** *(Done: `SimEnums`; the boundary test forbids the legacy `Enums`.)* Copy the needed enums (`Phase`, `Role`, …) into `_newhierarchy/simulation/` and remove the `res://Scripts/World/Enums.gd` preloads.

- **F6. Determinism test.** *(Done: `tests/match/determinism_test.gd`, replay hash over 60 seeded rallies, both starting ends.)* Run the same seed twice and require identical results and replay hashes. Add it to the runner.

- **F7. Write down conventions.** *(Done: `AGENTS.md`, imported by `CLAUDE.md`.)* Add a short `CLAUDE.md`/`AGENTS.md`: sim rules (section 2), coordinate system (which axis is the net, which sign is which side), units (m, s), naming, and how to run tests. This saves every later session from rediscovering them.

- **F9. One source of court geometry.** *(Done: `CourtGeometry`, real 9 m halves, symmetry test.)* The new sim treats a half-court as 4.5 m deep (`RallyEngine.COURT_HALF_LENGTH`, serve-target bounds, server position), but a real half-court is 9 m, and the legacy 3D scene uses real depths. Put court dimensions in one `CourtGeometry` (later part of F8's `RulesProfile`), use real dimensions, and fix the inconsistent local-Z mirroring (see `AGENTS.md`, "Known geometry issues"). Expect rally balance to shift, so do this before M10 calibration.

- **F8. Gender setting and competition rules.** *(Done. `simulation/rules/RulesProfile.gd` (a Resource) holds the net height, court dimensions, squad size and liberos, substitutions per set (or unlimited) and whether re-entry rules apply, timeouts and their length, technical-timeout scores, sets to win, points per set and in the deciding set, the lead, the deciding-set switch score, the set interval and the warm-up. Presets: `fivb_men()` (also what `new()` gives, so default matches are unchanged: the seeded fingerprint is identical), `fivb_women()` (2.24 m) and `fivb_senior_event()` (14-player squads). `SimulationWorldState.gender` is stored in `WorldSaveData`, and `rules_for_competition()` picks a profile until C2's formats carry their own. `MatchSimulation` takes the profile as its fifth argument and passes it to `Score`, `TeamSetLedger` (via `MatchCommandQueue`), `RallyState` and the actions; `RallyEngine.NET_HEIGHT` is gone. The match squad is cut to the score sheet from the end of the bench. Not yet used: court dimensions (`validate()` rejects a non-standard court until `CourtGeometry` reads the profile), liberos (M6), timeout length, technical timeouts, the set interval and the warm-up (they need the clock and C2/P8). Tests: `tests/match/rules_profile_test.gd`.)* The gender is chosen once at new game and stored in the world. Add a `RulesProfile` chosen by world gender and competition, and replace the `NET_HEIGHT` constant in `RallyEngine` with a lookup. Competitions differ, so every number the rulebook fixes comes from the profile, never from a constant:

  - **Net and court:** net height (2.43 m men's, 2.24 m women's) and court dimensions.

  - **Squad:** players on the score sheet and the number of liberos. FIVB allows 12; FIVB senior events allow up to 14, and then two liberos are mandatory (rule 19.1.1). C2 lists other cases, such as an injury 13th at the Olympics.

  - **Interruptions:** substitutions per set (6 under FIVB; some leagues and youth or school competitions allow more, or unlimited) and whether the re-entry rules apply; timeouts per set and their length (30 s); technical timeouts for competitions that use them.

  - **Match format:** sets to win (best of 5 or best of 3), points per set and in the deciding set, the lead needed, and the score at which teams change ends in the deciding set. `Score` and `TeamSetLedger` read these instead of their constants.

  - **Times:** the interval between sets (3 min, rule 18.1) and the warm-up (6 or 10 min, rule 7.2; see P8).

  Points for a result and tie-breakers stay in the competition format (C2). *Done:* a women's match uses 2.24 m, and a test plays a best-of-3 match from a non-default profile with more substitutions and a 14-player squad.

### Phase 1 — Complete match engine

- **M1. Rename rally roles.** *(Done: `team_with_ball` / `team_without_ball`.)* Replace `attacker`/`defender` in `RallyState` with `possessing_team` / `opponent_team` (or similar) and update all call sites. Pure refactor; F6 must still pass.

- **M1b. Remove leftovers flagged in the process flow.** *(Done.)* Remove `_phase_trajectory` and `_choose_player_by_skill` (7 references) and replace them with role- and position-based choices. Serve, attack and block touches now fly to real points (serve target, a line-to-cross landing zone, a block deflection), so the receiver is whoever in the reception formation covers the serve's landing spot. Setter, fallback attacker and fallback blocker are chosen by role and rotation position; M5d–M5g replace these with behaviours.

- **M2. Dig & transition loop.** *(Done. `DigAttempt` plays the first ball off an attack or block,* *and a ball the block sends back is covered by the attackers, so rallies now cycle until a dig misses,* *an attack errs, a kill block lands or a touch rule is broken (four touches, double contact; recorded* *as `fault` events). A cap of 25 attacks forces the next dig to miss. Seeded play gives about 80 %* *one-attack rallies, 16 % two, 3 % three; attack errors still end most rallies until M2b/M2c.)* Add `DigAttempt`, then let the rally cycle dig → set → attack → block → (dig | cover) as many times as needed. Add a touch counter, four-touch and double faults, and a rally-length cap as a safety net. *Done:* the engine produces multi-attack rallies, and the rally-length histogram looks plausible.

  - M2 question: Is it necessary to separate out digs from reception more generally. My preference is not to do so, but please let me know of the arguments for. I can see that deflections off a block change the reception skill, as the receiver can no longer rely on information gained from observing the spiker and must adjust to a new trajectory, but serves also clip the net. 

  - *Answered 2026-12-01: one first-contact action (chunk M2d).* Serve reception and digs are the same action. What differs is how hard the incoming ball is, and that is a continuum (a block deflection or a net-cord serve takes away the read in the same way), so difficulty comes from the ball, not from the action type.

- **M2d. One first-contact action.** *(Done. `PassAttempt` plays every first contact and `DigAttempt` is gone. Difficulty comes from the incoming ball (`RallyState.incoming_flight`): speed less drag, read time, readability (serve 1, float wobble, spike 0.9, block 0.3, net cord 0) and spin; the athlete meets pace with `reception` and reading with `game_read`. Reaching the ball is a lunge plus running in the time left after reacting (measured from the reception formation for a serve). The aim moves from the setter to up-in-the-middle and the perfect/good tolerance widens as difficulty grows. Serves can now clip the tape and roll over (`net_cord` event). The record says `receive` for the first contact after a serve and `dig` otherwise; the only change to the M2b outcome set is that a reception can also be `not_reached`.)* Merge `DigAttempt` into `PassAttempt` (or one new attempt that replaces both). Compute difficulty from the incoming ball: speed, time available to react, how readable it was (a serve's toss and approach or a hitter's arm read cleanly; a block deflection, a net cord or a float's wobble don't) and spin. Athletes may have two ratings that weigh differently with those inputs, for example reading/anticipation against handling pace. The target tolerance also follows difficulty: reception aims precisely at the setter, while on a hard dig "up and playable" counts as success. Who takes the ball (setters hidden from reception) stays with the role model. Statistics stay separate: the first contact after a serve is recorded as serve reception (with its reception grade), and every later first contact (off an attack, block, free ball or overpass) is recorded as a dig, so the box score keeps reception and dig lines apart even though the sim uses one action. *Done:* one attempt class handles every first contact; the outcome set from M2b is unchanged; tests cover a serve, a spike, a block deflection and a net-cord serve getting progressively harder; symmetry and determinism pass.

- **M2b. Outcome sets from the process flow.** *(Done. `AttemptResults` lists each action's outcome* *set; every attempt writes one into `metadata["result"]` and `RallyEngine` routes on it. Passes and* *digs now miss their target by a distance from the skill margin and are classified by where the* *ball ends up; overpasses in play and sets over the net become a free ball for the other team (M3* *adds attacking them). Serve faults, spike errors and blocking errors are placeholder rolls until* *M2c; the spike error roll replaced one that put half of all attacks out.)* Make every attempt return exactly the outcomes the design lists:

  - Serve: in play or fault.

  - Pass: perfect (\< 0.25 m from target), playable, shank or fault, attackable overpass, free-ball overpass, overpass out.

  - Set: perfect, imperfect on own side, imperfect over the net, fault.

  - Spike: error (net, antenna, out) or in play.

  - Block: no touch, deflection onward, reflection back to the attacker's side, kill block, blocking error. M3 adds a snick (decision 19).

- Ball-handling errors are explicit outcomes, not side effects.

- **M2c. Ball flight for serve, attack and block.** *(Done. `simulation/physics/BallFlight.gd` holds the pure flight maths (three-point fit, speed solutions, net crossing with ball radius, antennae, in/out). Serves aim at a net clearance when the server has the power and are otherwise speed-limited; attacks pick the hardest shot that clears the tape; execution error perturbs the launch. Faults are recorded only when a rule is broken: into the net or outside the antennae at the hit, otherwise when the ball lands (a new `landing` event), and the receiving side may read a ball as out and leave it. Attack contact distance comes from the physics of the spike jump (`physics/SpikeJump.gd`, derived in [docs/spike-contact.md](docs/spike-contact.md)), and the hitter adjusts to an imperfect set. Each touch starts where the last left the ball, and the replay's `topspin` is the flight's gravity scale. Drag is a recorded `arrival_speed`, not integrated.)* Replace the fixed flight times and contact heights left by M1b (`RallyEngine.PLANNED_FLIGHT_TIMES`, `SERVE_CONTACT_HEIGHT`) with real trajectories, as pass and set already have. Put the maths in one pure static helper in the sim (e.g. `simulation/physics/BallFlight.gd`) with no `Maths`/`Console` autoloads, and use the injected RNG for every random roll.

  - **Contact point from the athlete:** a standing float is hit at about height + arm reach; a jump float or jump serve adds `vertical_jump`; the attack already uses `spike_height`.

  - **Port, provisionally, the legacy serve logic** (`Ball.Serve`, `Maths.CalculateBallOverNetVelocity`, `Maths.FindParabolaForGivenSpeed`). *(The over-net solver is kept as `BallFlight.legacy_velocity_over_net()`, tested against `velocity_through()`; decision 18.)* It picks a net-crossing height, solves for the velocity, and, if that's faster than `MAX_SERVE_SPEED` (140 km/h), switches to the low-angle parabola at about the maximum speed and then checks whether the ball still clears the net.

  - **Then improve how the speed over the net is calculated:**

    1. *Invert the inputs.* A server controls speed and spin, not the height the ball crosses the net. Take the intended speed from serve type, aggression and the server's power, solve the angle with the low-angle parabola for that speed, and let net clearance be the *result*. The legacy order (height first, speed second, then clamp) changes the clearance arbitrarily whenever the clamp fires, so a net fault depends on a cap rather than skill.

    2. *Replace the closed form nobody can derive.* "Through start, net point and target under gravity g" is a parabola through three points in the vertical plane of the flight: fit `y(s) = a·s² + b·s + c` along horizontal distance `s`; the horizontal speed is then `sqrt(-g / (2a))` (impossible if `a ≥ 0`, i.e. the net point is under the straight line) and the initial vertical speed is `b` times that. This is exact, short and testable, and fits the "aim at a clearance" mode for floats and safe serves.

    3. *Compute the net crossing with `CourtGeometry`,* not `startPos.x / (|start.x| + |target.x|)`, and check clearance against `NET_HEIGHT` plus the ball radius (0.105 m), not a hard-coded 2.5 m. Check the crossing `z` against the antennae too.

    4. *Execution error, not clamps.* Perturb the intended speed, angle and direction by an amount scaled by skill and aggression; serving into the net, long or wide then comes out of the flight (the serve faults M2b needs) instead of a separate probability roll.

    5. *Per-athlete speed limits* replace the 140 km/h constant (above the elite men's maximum), from serve power and serve type.

    6. *Spin and drag.* Legacy models topspin as a larger gravity scale; keep that as an effective-gravity parameter per serve type (jump serve \> 1, float = 1). Air drag is significant (a jump serve loses roughly a third of its speed by the receiver), so add a simple drag term or a calibrated flight-time factor; a float's wobble stays a reception difficulty modifier.

  - **Attack and block:** the same helper solves the attack from contact to landing at a speed from spike power and attack type (M3's tips and roll shots are slow, high solutions), with a check that the ball clears or meets the block. Block deflections get a speed and angle from how square the hands are.

  - *Done:* every serve, attack and block touch records a velocity that lands on its target under the same gravity the replay uses; tests cover hitting the target, net clearance, the antenna check and a side swap (symmetry); faults come from the flight, and the seeded fingerprint change is explained in the commit.

  - *The other net rules* (a ball driven into the net, a player touching the net, the centre line, reaching over the net) are in M6b.

- **M3. Off-system play.** *(In progress, 2026-12-03. Done: the snick (`AttemptResults.BLOCK_SNICK`): a ball that beats the block brushes the fingers 6 % of the time, 55 % when tooled; the flight is unchanged, the blockers touched it last, and the defence, which can't see it, judges it like any attack, so it may leave a snicked ball going out and lose the point. Attack types (`AttackAttempt.TYPES`): spike, controlled spike (72 % pace, 60 % of the error), tip (a soft ball over the hands into the short zone beside the nearest blocker), tool (the line through the outside edge of the nearest blocker's hands, followed until it is out) and recycle (a soft ball into the hands, which comes back for the attackers to cover). The hitter draws one by weight: the spike 1, the controlled swing rising with set difficulty, tip, tool and recycle only worth more with a block they can't go over (tool doubled when even the best hard line is behind the hands). Seeded play: about 75 % spikes, 12 % controlled, 7 % tips, 4 % tools, 2 % recycles, and a snick in about 2 % of blocks; first guesses for M10b. The attack type is in the timeline's details and the text printer. The setter dump is a decision (`RallyEngine._setter_dumps`): only a front-row setter whose role has `can_dump` (now on in the built-in setter role), never a libero, off a pass that arrives on their side within 1.5 m of the net and above the tape; the chance is 0.6 × dump rating × tightness × how open the short zone looks from the setter's noisy read of the blockers and defence. The dump is a tip from where the pass arrived, judged with `dump`, recorded as an attack with `dump` in its details: about 2 % of attacks in seeded play. An attackable overpass can now be attacked (`_plan_overpass_attack`): a front-row hitter whose block spot is within 2 m along the net and who can reach the ball 0.5 m into their own side, at least 0.2 m over the tape, takes it with a chance from 0.5 rising with game_read; the overpass's record is cut to end at that contact. Attackable overpasses are rare in seeded play (about one in 300 first contacts), so this is tested on a built ball. **Still to do:** free and down balls (they need decision 40(e): a hitter who can't reach a bad set; seeded sets never leave the contact under the tape yet), block cover on soft blocks, the short bias of bad sets (decision 40(d)'s note for later). *Decision 40 (a, b) done, 2026-12-03:* the second ball goes to the setter if they can reach the pass with no more of a lunge than the manager's `TeamStrategy.setter_chase` (a hub slider and an in-match tactic), else down the manager's `setter_fallback` chain (the libero, the nearest player who can set it on their feet, anyone who can play it), judged from where each stood at the pass over its flight (MovementModel); a stand-in at the end of a long lunge, or a ball nobody can reach, goes over as a free ball (`AttemptResults.SET_FREE_BALL_OVER`, counted against the rally's safety cap); a set from a lunge loses up to 30 % of set skill; the second-ball player now runs to where the pass is really going. Seeded play: about 1.5 % of second balls go over free. Calibration moved: kills per attack 20.3 % → 16.6 % at gap 0, setting errors up (for M10b). Tests: `tests/match/second_ball_test.gd`. The dog shot (answered 2026-12-03: attacking the serve on the first contact, a team tactic): `TeamStrategy.dog_shot_rate` (the manager's `dog_shot`, a hub slider) is the share of easy serves the receiver sends straight back with a controlled shot from under the tape (legal under 13.2.4), more often the easier the serve, judged with the mean of reception and spike; the decision kind `dog_shot` lets a seat call it. A player named Kevin Rudd, and no one else, has a gift for it: a wider window, twice the tries and +25 to the shot (user, 2026-12-03). Tests: `tests/match/dog_shot_test.gd`. The attack type and the dump are now offered to the `DecisionProvider` (kinds `attack_type` and `dump`, the AI's draw first; the server's seats answer them too).)* Add a sixth block outcome, **snick** (decision 19): a touch that leaves the flight as it was but makes the blockers the last to touch it, so a ball that lands out is the attackers' point. Its chance rises when the hitter aims at the block's edge (tooling the block), and the record keeps it for the stats and the replay (the referee is omniscient, so there is no video challenge: decision 26). Setter dumps become a decision, not the legacy 1-in-30 roll: the setter weighs the dump against the block and back-row defence it reads, its `dump` rating, how tight the pass is and whether it is front row. Section 9.3 lists the other setting rules worth bringing over from `TeamSet.gd` (decision 20). Add free balls, down balls, overpasses (and attacks on them), setter dumps, dog-shot serve receives (there are TODO hooks in `_resolve_pass` and `_resolve_set`), and block-cover on soft blocks. Attack types are spike, controlled spike, tip, tooling the block, and recycling off the block.

- **M3b. Perception and the threat model.** *(Done. `simulation/tactics/ThreatModel.gd`. Blocker reachability is fixed: blockers are judged where the attack crosses the block plane, from the spot the threat model puts them in, with arm reach plus moving along the net in the time the set gives them (the plan never had blocker start positions, so every blocker had been measured from the centre of the net); going over the hands is the block's own check. The setter weighs options by a noisy read of their chance to score against the block (over the block counts most), sets faster than 10.5 m/s are out, and a hitter who just played the first ball isn't set fast. Blockers estimate threat as P(being set) x P(score), reading the setter through noise and this match's set history (`TeamMatchData.set_lane_history`), and stack, commit (middle on a big quick) or drop off. The hitter reads the block and defence through noise and aims at open space outside the block's shadow. Reads scale with `game_read`. No reachable blocker fell from about 70 % to about 45 % of attacks, double blocks are rare (3 %), and kill blocks rose to about 17 % of attacks; all for M10b to tune.)* **Must also fix blocker reachability** (found in M2c): `SetPlayAnalysis.identify_reachable_blockers` drops a blocker whenever the attacker's contact height is above the blocker's `block_height`, and only allows `height / 3` of sideways reach with no time to move along the net, so in about 70 % of attacks nobody blocks (`no_reachable_blocker`). Blockers should be judged on whether they can get their hands into the ball's path at the block plane in time (move along the net, then jump), using the attack's flight (`RallyState.attack_flight`) rather than the contact height. Do this before M10b calibration. Hitting over the block is a big advantage, so both sides weigh it: the attacker (and the setter choosing an option) compares its contact height with the reach of the blockers who can get there, and the blocking team decides who to commit and how to set its defence knowing which hitters can go over it (decision 19). Blockers estimate each attacker's threat as P(score) × P(being set), shaped by pass quality, and use it to stack, commit or drop off. The setter's view of the options and the attacker's read of the block and defence are imperfect, scaled by `game_read`. The maximum set velocity (~10 m/s) limits which options can be reached. Set distribution preference (spread vs feed the best hitter) is a manager trait, and opponents adapt to it.

- **M3c. Receiver choice per athlete.** *(Done. `simulation/rally/ReceiverCall.gd` decides who takes a serve among the receivers the role resolver allows for the landing spot (`TeamReceiveStrategy.receiver_candidates_for_ball`). A serve well inside one receiver's area is theirs; one in the seam (the two nearest within 1.2 m of each other) is called by each of the two from their own read of the distances, off by an amount that shrinks with `game_read`. Agreeing calls decide it; a clash is sorted out by talking with a chance from communication and familiarity, else both going for it is a collision (one plays it, much harder) and both leaving it lets it land. Communication and familiarity have no data yet, so both are neutral (0.5) until F4 and A2b.)* Each athlete decides whether to take the serve. Collisions and "both leave it" become possible, with probabilities driven by communication, familiarity and game_read. A collision ends in one touch or none, never a simultaneous contact (decision 27, P7).

- **M4. Finish the TeamStrategy split.** Move logic out of the 1,242-line `TeamStrategy` into the existing `TeamServe/Receive/Setting/Attack/Block/LineupStrategy` files, with a clear interface each. Add behaviour tests per module. *(Done.)* `TeamStrategy` keeps the manager's settings and a thin facade; each module owns its logic and constants and reaches siblings through `team_strategy`. Tests are in `tests/strategy/`, and `tests/framework/fingerprint_probe.gd` prints a seeded full-match fingerprint for checking that refactors (M5a–M5g) change nothing. The new tests found two bugs, fixed in a separate commit: the receive formation was looked up by `setter position − 1` although `default_receive_rotations` runs setter in 1, 6, 5, 4, 3, 2; and lineup selection fell back to "the first six in the squad" for about 70% of generated squads, because the capped position pools left no valid assignment (they now widen).

- **M5. Drive rallies from roles.** *(Expanded into M5a–M5i in [docs/role-model.md](docs/role-model.md): roles as bundles of independent behaviours.)* Make `PlayerRoleDefinition.instructions_for()` decide receivers, setter, attack lanes, blockers and defensive slots during a rally, instead of the hard-coded `_attack_role_bucket`-style logic. *Done:* 5-1, 6-2 and 4-2 systems from the editor produce different, valid rotations. *(Done.)* M5a–M5i landed. Every rally decision (receive, second ball, attack options, block, defence, cover) reads `RoleResolver`. Lineups come from role fit into system slots, and position labels are gone from the sim. The editor offers built-in 5-1, 6-2 and 4-2 systems (`tests/system/system_rotations_test.gd` checks that they differ and validate) and edits a system as roles plus rotation exceptions.

- **M6. Libero & rotation legality.** *(Done. `simulation/match/LiberoReplacement.gd`: AI designation by libero-role fit (one libero, or two when the squad is over twelve or `TeamStrategy.libero_count_preference` asks for two; the better passer first). Usage follows the FIVB rules in full (revised 2026-12-02 at the user's request): a `LiberoPlan` (`simulation/team/LiberoPlan.gd`, `TeamStrategy.libero_plan`) says, for receiving and for serving rallies, which libero plays and whom they replace, in priority order: a role, the weakest back-row passer, any back-row player, or a system slot. The AI uses one libero for the back-row middle, or with two liberos the passer when receiving and the defender when serving, swapping by libero exchange. The libero leaves before the front row, and before the service spot unless `RulesProfile.libero_may_serve`; only the replaced player or the other libero may replace a libero; a completed rally separates voluntary replacements, and a forced exit isn't followed by an entry before the next rally, plays `TeamMatchData.libero_role` with no system slot, comes off at set breaks, and `LIBERO_CHANGE` swaps the libero on court. Replacements are logged as `libero_replacement` match events, not substitutions; the replaced player can only return for the libero. A front-zone libero sets with the forearms (no lift fault, 75 % skill). New rule faults with their rule numbers: positional (overlap at the serve, `simulation/rules/RotationOverlap.gd`, serving team judged first), back-row attack (take-off in front of the attack line, `SpikeJump.takeoff_distance`) and an attack off a libero's front-zone finger set. The serving team now stands in rotation order at the hit (`serve_hit` stance) and moves to M5g's lane spots while the serve flies, because a switching system stood illegally. `RoleLineupValidator` reports overlaps in each rotation's serving and receiving formation. Seeded play: libero on court in about 76 % of team-rallies, no overlaps with built-in systems, about one back-row attack fault per 600 rallies. Tests: `tests/match/libero_rotation_test.gd`.)* Add libero replacements, the restrictions on liberos setting with overhand fingers in front of the 3 m line, and back-row attack rules. Add overlap and rotation validity checks against `RoleLineupValidator`.

- **M6b. Net faults (rules 10, 11, 13.3.1, 14.3, 14.6).** *(Partly done. `simulation/rules/NetFaults.gd`: a hitter touching the net (11.4.4) or crossing the centre line (11.4.3), with chances rising with how tight the set was (and a bad set); a blocker doing either, rising with how far they moved along the net. One roll per attack and per block, so the seeded fingerprint changed (scores too); `RallyEngine.net_fault_scale` scales them. A back-row player or libero completing a block is a fault (14.6.2, 14.6.3); the AI never does it. Faults count as attack or blocking errors. Seeded rate about 0.6 net faults per set, for M10b to tune. Blockers now jump at the net on their own side (the replay had put them at the attacker's contact point, across the net). **Not done** (left for M3, which brings the overpasses and balls near the net they need): the ball driven into the net and played out of it (rule 10), chasing a first-hit ball through the external space, reaching beyond the net before the attack hit and attacking a ball that hasn't crossed (13.3.1, 14.3), and blocking from outside the antenna; blocking the serve can't happen, since the engine never blocks a serve. Tests: `tests/match/net_faults_test.gd`.)* M2c covers the ball crossing the net: the tape, the antennae and the crossing space. Every other net rule becomes a recorded fault that names its rule, with its chance coming from the action, not from a separate roll:

  - **Ball at the net (rule 10).** A ball driven into the net may be played out of it within the three hits, so it needs a damped rebound off the net. A first-hit ball that crosses outside the antennae into the opponents' free zone may be chased and played back through the same external space (10.1.2); one from the second or third hit is out the moment it crosses. A ball heading under the net is in play until it has fully crossed (10.1.3).

  - **Contact with the net (11.3, 11.4.4).** Touching the net between the antennae, or an antenna, during the action of playing the ball (take-off, hit or attempt, and landing) is a fault, and so is using the net for support. Touching it outside the antennae is not, nor is a ball driven into the net pushing it into a player (11.3.3). The chance rises for blockers who drift on a broad jump, hitters on a tight set, and anyone near the net when a ball is driven into it.

  - **Centre line and penetration under the net (11.2, 11.4.2, 11.4.3).** A foot may cross the centre line only if part of it stays on or above the line; a whole foot over is a fault, and so is interfering with the opponents' play. The chance comes from where a blocker or hitter lands, which depends on their drift and on how tight the set was.

  - **Reaching beyond the net (11.1, 11.4.1, 13.3.1, 14.3, 14.6.1, 14.6.5).** A blocker may touch the ball on the opponents' side only after the opponents' attack hit, so a tight set or a pass the opponents can still play can't be blocked early. An attacker must make contact in their own space but may follow through over the net. This matters most for M3's overpasses: a team may attack or block a ball only once it has crossed, or once the opponents have made their attack hit. Blocking from outside the antenna on the opponents' side is a fault.

  - **Other block faults (14.6).** Back-row players and liberos completing or taking part in a block (with M6), blocking the serve, and a ball sent out off the block (the attackers' point, as M2b and M3's snick already give).

  *Done:* a test forces each fault and checks the point and the recorded rule; seeded matches show net faults at a low, plausible rate (tune in M10b); symmetry and determinism pass.

- **M6c. Screening (rule 12.5).** *(Done. `simulation/rules/Screening.gd`: sight lines from each receiver's eyes to the contact point and along the flight, blocked by a serving player when they pass within 0.3 m of them below head height; a screen is two or more grouped players (within 1.2 m) that hide the hit and the flight until the ball has passed over them (the flight just before the net can never be hidden, so "up to the net" is read that way). `RallyEngine._check_screening` turns a screened serve into a serve fault (`fault_kind` "screening", rule 12.6.2.3). `SystemValidator` warns about a serving formation that screens a standard 5-1 reception; since M6 the serving team stands in rotation order at the hit and systems can't yet define a serving formation, so nothing can trigger it yet. With hands down, a standing group hides only a low serve (an underarm one) from close in front of the server; seeded play never screens and the fingerprint is unchanged. Tests: `tests/match/screening_test.gd`.)* The serving team must not hide the server's hit, or the ball's flight up to the net, from the receivers. That includes players standing grouped, or waving their arms, jumping or moving sideways as the serve is hit. The rules engine checks for it at every toss by examining the serving side's rotation: where the serving team's players stand (rotation positions plus the team's serving formation from its system), against the server's contact point and the serve's flight to the net plane.

- **M6d. Libero-set awareness (rule 19.3.1.4)** *(added 2026-12-03 at the user's request)*. *(Done, 2026-12-03. A libero in the front zone now sometimes keeps the finger set (`SetAttempt`: chance 0.1 + 0.25 × set/100, first guesses), which the set records as `libero_front_zone_overhand_set`. Before the attack the hitter may notice it (`RallyEngine._hitter_notices_libero_set`): the miss chance is 0.5 × (1 − game_read), up to doubled by score pressure (`PressureModel.pressure`) and × 1.5 in a transition (any attack after the first). A hitter who notices plays it from just under the tape as a tip (`libero_set_noticed` in the record); one who misses attacks above the net and `_attack_rule_fault` records `libero_front_zone_set_attack`, now naming rule 19.3.1.4 (13.3.6 kept as `also_rule`). Libero front-zone sets are rare in seeded play (none in four matches), so the tests force them. Tests: `tests/match/libero_set_awareness_test.gd`.)* Once M3 models the real libero front-zone rule, hitters must notice whether the ball they are about to attack came from a libero's overhand finger set inside the front zone. A player who reads it correctly attacks below the net height (or plays it safe); one who doesn't sometimes attacks it above the net and commits the fault. The chance of missing it falls with `game_read` and awareness under pressure (M8), and rises with a fast transition. Record it as a rule fault naming 19.3.1.4.

  - **The check:** draw the sight lines from each receiver in the reception formation to the contact point and along the flight until it reaches the net plane. A screen is two or more serving-team players standing grouped across those lines, so that the receivers can see neither the hit nor the flight. If either is visible, it is not a screen (12.5.2). A screened serve that passes over the screen is a serve fault: point and service to the receiving team (12.6.2.3).

  - **Avoiding it:** the AI's serving formations must not screen, and `SystemValidator` warns about a system whose serving formation screens in any rotation, so a human-built system from the role editor gets the warning before a match. The serve formation can still pull players aside for a server in a given rotation.

  - **Hands:** serving-team players must not raise their hands above their heads until the ball has crossed the net (12.5.3). The sim never does this; the R5 animations must not either.

  *Done:* a test builds a grouped formation in front of the server and gets a serve fault; a spread formation, or a group the sight lines miss, is legal; the validator flags a screening system; symmetry and determinism pass.

- **M7. Between-rally commands.** *(Done.)* *`MatchCommand` (substitution, multi-player* *substitution, timeout, tactic change, libero change, set lineup) is queued with* *`MatchSimulation.submit_command()` and applied at the decision point before the next rally, the* *team that lost the point first. `TeamSetLedger` holds the per-set limits (6 subs, 2 timeouts;* *F8 moves them to `RulesProfile`) and the FIVB re-entry rules, returning a reason string so M6 can* *add libero and rotation checks. Each set starts with a set break: substitutions are undone, AI* *teams pick their rotation via `TeamLineupStrategy.choose_rotation_for()` (`SetReviewStage`),* *humans may submit a `SET_LINEUP`, and first serve alternates (coin toss for the fifth set).* *`PointBreakStage` gives AI timeouts on opponent runs (ROADMAP 8.4 patterns, no RNG) and the* *planned 5-1 setter/opposite double sub when `TeamStrategy.plan_setter_opposite_double_sub` is* *on (off by default). Tactic changes are whitelisted (`MatchCommand.TACTIC_RANGES`); tactics and* *athlete roles are restored when the match ends. Applied and rejected commands are recorded in* *`match_events()` and the save; `TeamMatchStats` counts timeouts and substitutions. Timeouts have* *no effect on play yet (M7c). Calibration after M2 + M7 (40 matches): upset 25 / 12.5 / 12.5 / 0 / 0 %,* *side-out 34 / 35 / 34 / 26 / 23 %, about 1.6–2 AI timeouts per team per set, no AI subs.* Add a `MatchCommand` queue for substitutions (6 per set, re-entry rules), timeouts (2 per set) and tactic changes. The team that lost the point gets first chance to call a timeout. Add planned double-subs for the setter/opposite swap, libero changes, and a choice of new rotation at the end of each set. Wire up `PointBreakStage` and `SetReviewStage` for AI teams.

- **M7c. Timeout effect model.** *(Done.)* *`TimeoutEffectModel` (a Resource) is drawn once at new game (`SimulationWorldState.ensure_hidden_traits`, via `WorldBootstrapStage` when given the new game's RNG): normal, mean +0.5 pp, sd 1.5 pp, clamped −3…+5. It is stored in the new `WorldSaveData` (save as binary `.res`; text rounds floats) and in `MatchSaveData`, and never redrawn. Matches take it as `MatchSimulation.timeout_effect` (default: no effect). It applies only to the rally after the timeout, at full strength for runs ≤ 3 and margins ≤ 3, fading to zero by a run of 7 or a margin of 8, times `level_factor`. It is applied by rejection: with probability effect / (1 − q) the rally is re-simulated until the favoured team wins it (q = that team's phase win rate so far), so every rally shown is a real one and a zero effect draws no extra random numbers. The box score records side-out before and after timeouts and after runs of 3+ with no timeout; the harness reports them (`--timeout-effect=PP`). First report with a zero effect (40 matches, after M2b): the calling team sided out about 30 % in its last 4 receives before a timeout and 49–57 % straight after (35 % at gap 30), much like after runs with no timeout (38–58 %) and its overall side-out (48–55 %). Fatigue recovery at a timeout waits for M8. The harness default is now 6 matches per gap (about 110 s) since M2b made rallies longer.* Implement the hidden, per-save timeout effect described in section 8.4. *Done:* the M10 harness reproduces the "sideout looks better after a timeout" pattern even when the drawn effect is zero, and a test checks the drawn value is stored in the save and reused.

- **M7b. DecisionProvider seam.** *(Done. `simulation/decisions/DecisionProvider.gd` (the AI: keeps the AI's choice) and `ScriptedDecisionProvider.gd` (answers from a queue, the stand-in for a manager). The engine always works out the AI's choice first, with the same random numbers, then asks the team's provider (`TeamMatchData.decision_provider`, `MatchSimulation.set_decision_provider`) about the serve plan, who takes the serve (or leave it), the set option, the attack's landing spot and the reacting blocker. Requests and answers are plain data. A pending answer stops the match (`MatchSimulation.awaiting_decision`, `play_point` returns `awaiting_decision`); `answer_decision()` queues the answer and the rally is played again from its start with the restored RNG state and set history, which a test shows gives the same match as answering at once. Manager answers go in `decision_journal`. The optional serve clock (`TeamMatchData.serve_clock_enabled`): a serve-plan answer with `elapsed_seconds` over 8 is a `serve_delay` fault (12.4.4). AI-only matches are unchanged (fingerprint identical). Simplification: "block commitment" is the choice of the reacting blocker; the threat model still decides stacking and drop-offs. Tests: `tests/match/decision_provider_test.gd`.)* Route every in-rally choice (serve plan, receiver, set choice, attack type, block commitment) through a provider interface. The AI implementation is the default; a human "arcade" provider is a later experiment. **Optional serve clock:** when a human makes a serve decision, they can turn on a timer that mirrors the 8-second rule (12.4.4). It times only that decision, and if it runs out the serve is a fault (point and service to the opponent). It is off by default, and nothing else between rallies is timed (decision 25). **Multiplayer seam (10.3, rule 3):** let a provider answer "pending" so the engine can stop at a decision point and resume later, rather than blocking.

- **M7d. Forced removals, incomplete teams and default (rules 6.4, 15.7, 15.8, 17.1, 19.4).** *(Done. `MatchCommand.forced_removal(slot, key, reason)` (injury, illness, expulsion, disqualification) is the test-only stand-in for A3b and P6. `simulation/match/ForcedRemoval.gd` runs the chain: a legal substitution (best role fit), an exceptional one (outside the limit, counted in `TeamSetLedger.total_substitutions()`, player barred for the match), one 3-minute recovery per player for injury or illness, else incomplete for the set or the match (`MatchSimulation.declare_incomplete`, `Score.concede_set/concede_match`: the opponents get what they need, the incomplete team keeps its points). A removed libero hands over to the other libero or a re-designated player. `TeamMatchData.out_for_set` (expelled, cleared at the set break) and `out_for_match` (everyone else removed) feed substitution, lineup and AI bench checks; starters out for the match are replaced by role fit before a set, and a team with fewer than six eligible players then loses the match, or by default (0–3, every set 0–25) before the first rally. Events: `forced_removal`, `incomplete_set`, `incomplete_match`, `default`. Tests: `tests/match/forced_removal_test.gd`.)* Extend `TeamSetLedger` and `MatchSimulation` so a player can be forced off: injured or ill (A3b), expelled or disqualified (P6). The team then goes down the rules' chain until one step works:

  1. **A legal substitution** within the set's limits and the re-entry rules (15.6).

  2. **An exceptional substitution** (15.7, 15.8): any player not on court, except the liberos and their regular replacement player, may come in beyond the limits. It counts in the set's total of substitutions but not as a regular one, and the player who left may not return in the match. An injured libero is re-designated instead (19.4).

  3. **For injury or illness only, a 3-minute recovery** (17.1.2), at most once per player per match.

  4. **Otherwise the team is incomplete** (6.4.3, 7.3.1): it can't keep six players on court. It loses the set, or the match if it can't field six eligible players for the next set either (an expelled player may return in the next set; a disqualified or exceptionally replaced one may not). The opponent is given the points, or the points and sets, it needs to win; the incomplete team keeps what it had. This covers the case where a team runs out of eligible substitutes through injuries and sanctions.

  **Default** (6.4.1, 6.4.2) is the same at match start: a team that can't field six eligible players, or refuses to play, loses 0–3 with every set 0–25. C2 records it as a normal result with those scores, so tie-breakers use them. *Done:* tests force each step of the chain (legal substitution, exceptional substitution, recovery, incomplete for the set, incomplete for the match) and a default at match start, and the score and `MatchResult` follow rule 6.4. A test-only removal command stands in for injuries and sanctions until A3b and P6.

- **M8. In-match fatigue, momentum and pressure.** *(Done.)* *`JumpDecayModel` (simulation/athlete) is the two-phase model: 60–85 near-free max-effort jumps by stamina, then a sigmoid elastic loss (up to 12 %) and a slow exponential strength loss; rest clears load exponentially over hours (tau 1–2 h by stamina), one curve for timeouts, set breaks, the bench and days between matches. `LoadTrackingStage.rally_load()` reads committed rallies (spike, each blocker, jump serve = 1; set 0.5; dig/receive 0.2), so M7c re-simulations count once. `MatchConditionTracker` keeps each athlete copy's fresh ratings and, before every rally, writes base × fatigue × pressure × momentum onto the copy, so the rally engine is unchanged and the club's athletes are never touched. `PressureModel` adds score pressure (late and close, set point, deciding set) scaled by composure (game reading for now; serve hit hardest, up to 12 %) and a small capped momentum for a team on a run (not reset by timeouts, so M7c stays the only timeout effect). Load comes in with `set_starting_load()` and goes out as `PlayerMatchStats.jumps` and `end_load`. AI decisions see fatigue-only ratings; `PointBreakStage.decide_fatigue_substitution()` takes a tired starter (capacity < 0.93) off for a bench player at least 3 % better for the position and brings them back once rested, within the M7 ledger. Calibration before → after (30 matches): weaker team's point share 49.9/44.7/41.0/36.5/31.8 % → 49.3/47.4/40.0/37.2/32.8 %, side-out about 1 pp higher, 40–58 max-effort jumps per team per set, no AI fatigue subs (starters stay better than the bench; fatigue only bites in long five-setters).* Add per-touch load (`LoadTrackingStage`) using the two-phase `JumpDecayModel` from the process flow: the first ~60–85 max-effort jumps are close to free, then elastic capacity falls off sigmoidally, followed by a slow exponential strength loss. Add a stamina recovery curve between sets and matches, and score-pressure/nerves modifiers. AI subs should use them.

- **M9. Box score & stats.** *(Done.)* *Lives in `simulation/stats/`. `MatchStatsRecorder` reads each* *finished rally's event log into a `MatchResult` resource; `MatchSimulation.build_match_result()`.* *Points are credited from the rally's point winner, so the box score always matches the score.* *Digs are counted from M2's `DigAttempt` records. The first box scores showed that a failed spike* *and a stuff block both gave the point to the attacking team (side-out about 95 %); that is* *fixed. Attack errors now run near 50 %, so side-out is about 35 %. Don't tune this yet: the* *rates will move a lot as M2–M8 fill in the gameplay (see M10b).* Track per-player kills, errors, attack %, aces, reception grades, blocks and digs, and per-team side-out % and break-point %. Store a `MatchResult` resource. *Gap against the legacy stats screen (decision 22):* legacy kept reception counts per set and let the viewer filter by set; `MatchResult` has match totals only. Add per-set lines when G5 needs the filter.

- **M10. Calibration harness (report only).** *(Done.)* *`_newhierarchy/tools/calibration/`; run* *`godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd` (`-- --large` for* *60 matches per gap). Gaps 0/5/10/20/30 rating points, set exactly by shifting each squad's* *ratings about their common mean; match i uses the same squads and seed at every gap. First report* *(40 matches, base seed 10000): upset rate 62.5 / 25 / 12.5 / 12.5 / 0 %; weaker team's point* *share 51.8 / 47.1 / 43.0 / 38.2 / 30.0 %; side-out about 29–32 % at every gap; kill % about 30,* *attack error % about 60, blocked about 8; aces and service errors 0 % (the serve never fails or* *scores); reception error 2.5–12.5 % rising with gap; 4.4 contacts and 3.6 s ball time per rally;* *digs 0 (no `DigAttempt` until M2); about 150 rallies a match at gap 0.* Simulate N thousand matches between known-strength teams and report side-out %, ace/error rates, kill %, rally length and the upset curve against strength gap, all broken down by strength gap. No targets and no failing test yet: the point is to see how each later chunk moves the numbers. *Done:* one headless command prints the report from a fixed set of seeds, built on the M9 `MatchResult` stats.

- **M10b. Calibration target bands.** *(Done, 2026-12-04, first pass. `tests/match/calibration_bands_test.gd` plays 6 seeded matches at gaps 0 and 20 and fails outside the bands: even teams side out 60–71 %, kill 40–55 % of attacks, 6–14 % attack errors, 7–15 % blocked, aces 3–10 % and service errors 9–19 % of serves, reception errors 2–9 %, blocks 8–17 % of points; at a 20-point gap the stronger team sides out 5+ points more, the weaker still about half the time, wins 38–48 % of points and rarely the match. Tuned from blocks 35 % of points, kills 17 % and side-out 51 %: the block's roll ceiling is 0.8 of its rating, and it beats the attack into three bands (a deflection to its own defence, a reflection past 2×, a kill block past 4×); digs of attacks need the defender within 0.3–0.9 of their reach (serves 0.9–1.7), which no longer lets a lunge get to nearly every spike; attack readability 0.6; attack execution error down a fifth and serve error up a fifth; receivers misjudge in/out half as much and sort out seam calls more often (both had left about one serve in twenty to land). Full report (10 matches per gap): side-out 65.6 / 64.1 / 64.9 / 64.2 / 62.9 %, kills 47 %, blocked 11 %, aces 6 %, service errors 14 %, upsets 60 / 40 / 10 / 0 / 0 %. `tools/replay/dig_profile.gd` breaks down what each block result led to. Still open: side-out and transition attacks differ only through the set (51 % against 43 % kills), and the bands are elite men's for every world.)* Do this only once the gameplay chunks (M2–M8) are in. Commit target bands as a curve against strength gap, not single numbers: men's elite side-out ≈ 65–70 % for evenly matched teams, falling for the weaker team as the gap grows (but staying high, since receiving is an advantage), plus an upset rate at each gap. Fail the test when results drift outside the bands, then tune the engine to fit.

- **M11. Fast-sim fidelity.** *(Done, first version; needed per decision 39. `simulation/match/QuickMatchModel.gd`: point by point and rotation-aware, side-out chance from a logistic curve of the receiving six's passing and front-row attack against the serving six's server, block and defence, fitted to the detailed engine by `tools/calibration/fit_quick_model.gd` (3,492 rallies: bias -0.026, slope 0.020, 49 % side-out at an even gap). About 4 ms a match. On fresh pairings it agrees with the detailed winner in 10 of 12 and plays slightly more sets (4.2 vs 3.7), so it separates teams a little less than the engine; refit after M10b. `SeasonRunner.quick_play` and `policy_play`. Tests: `tests/match/quick_match_test.gd`.)* Build this only if P2 shows detailed simulation of every match is too slow. It would be a statistical match model (point-by-point, rotation-aware, driven by aggregated team ratings) fitted to M10's output. *Done:* the distributions match within tolerance, and the season time budget is met.

- **M12. Player movement: learn from the legacy code** *(added 2026-12-03 at the user's request)*. *(Done, 2026-12-03: all six changes and the playback waypoints; see the doc's progress section.)* *(Comparison written, 2026-12-03: [docs/movement-review.md](docs/movement-review.md). Legacy lesson: plan each run-up and jump backwards from when the ball arrives. Four causes of R2b's gap, six proposed changes and four questions. **Agreed 2026-12-03:** yes to all four questions (arrive early and wait; the starting values, with a lunge or dive extending reach at a cost to the touch; the sim tells a shuffle from a run; the order 3 and 4, then 1 and 5, then 2, then 6). **Changes 3, 4, 1 and 5 done** (2026-12-03): the timeline records players at each contact, the passer recovers from the contact, whoever plays a ball is at it (the hitter's approach planned backwards from the hit, the server's sequence ending at the serve's contact), so every toucher is at the ball; the measure is now the speed they needed to get there (`tools/replay/touch_gaps.gd`; tables in the doc), which change 2 must bring within reach for hitters and blockers. Results barely moved (12 matches at gap 0: kills 33.3 % vs 33.7 %, blocks 33.4 % both). Also fixed: M6d's under-the-tape attack now lets the set drop along its own path. Tests: `tests/replay/touch_positions_test.gd`. **Change 2 done** too: `simulation/physics/MovementModel.gd` (reaction, acceleration to top speed, shuffle or run, a lunge that costs the touch) is shared by the planner and every reach the engine judges, only hitters who can get to their approach in time are set, and the approach spans the pass and the set; the median hitter now needs 3.1 m/s, not 6.6. Calibration moved: blocked 22.6 % → 24.5 %, reception errors 4.2 % → 8.2 %, aces 8.8 % → 11.4 % of points (for M10b; numbers in the doc). Tests: `tests/physics/movement_model_test.gd`. **Change 6 done** too: receivers move on their read of the serve (in or out first). Waypoints done as well: the timeline carries each player's planned path between contacts and the playback follows it.)* Before fixing movement (R2b found players metres away from the ball at their own touches), examine how the legacy code moves players: `Scripts/MatchScene/Athlete.gd` (movement, dig platform, jump timing, transitions) and the state machines in `Scripts/State/Athlete/` (pass, set, spike with its run-up, block, defend, cover, free ball, transition, chill), and write down what each does well or badly against the new `PlayerMovementPlanner`. Take into account what has been decided since: movement belongs in the sim and is decided there, with every random roll through the injected RNG, and graphics only read the record (AGENTS.md rules 2–4; the legacy nodes move themselves every frame, which the sim must not copy, and section 11.1 notes their hands chase the live ball); positions are planned in team-relative space and converted only through `CourtGeometry` (never flip x alone or use `abs(x)`), and the symmetry test must keep passing; behaviour comes from roles (M5, [docs/role-model.md](docs/role-model.md)) and perception (M3b), so a player moves on what they read, not on the true ball; the spike contact comes from the jump physics and the hitter adjusts to an imperfect set ([docs/spike-contact.md](docs/spike-contact.md)); reachability is judged by moving then jumping in the time available (the M3b blocker fix); and the replay must let a presentation place each athlete at a contact without accumulated state (section 11.2's contact planner works backwards from known contacts, section 12.2's playback is a pure function of time). Decision 21 applies by analogy: take the model, not the node. *Done:* a written comparison (a short doc in `docs/`) and a list of changes for the movement planner, agreed with the user before the code changes.

### Phase 2 — Replay contract & presentation

- **R1. Match event timeline schema.** *(Done, additively. `simulation/replay/MatchTimeline.gd` (schema v1, `to_dict`/`from_dict`, `content_hash`) of `TimelineEvent`s (time on a match clock, type, cause, set, rally, score, team, actor, ball as origin + velocity + gravity scale + duration, every player's position, facing, action and intent, and details). `MatchTimelineRecorder` appends to `MatchSimulation.timeline` as the match plays: coin tosses (match and deciding set), lineups, side switches (between sets and at the deciding-set switch), every decision-point event (commands, libero replacements, removals, incomplete/default), each rally's line-up and touches, points, set and match ends. Player snapshots now carry `athlete_key`, so the seeded fingerprint's hash changed while every score and rally count stayed the same. **Not yet done:** the debug UI and `CourtMiniMap` still read the old per-rally dictionaries and `_snapshots_for_rally_steps`; switching them over belongs with R2/R3, where the UI can be checked by eye. Tests: `tests/replay/timeline_test.gd`.)* Define a versioned `MatchTimeline` made of `TimelineEvent`s. Each event has a time, type, cause, ball state (trajectory parameters, not sampled positions) and a snapshot of every player (position, facing, action/intent, e.g. "reacting to block", "jogging to bench"). It covers events that aren't touches too: coin tosses (match and fifth set), lineups, substitutions, libero swaps, timeouts and side switches. It replaces the ad-hoc dictionaries and the step-message alignment in `_snapshots_for_rally_steps`.

- **R1b. Text replay printer.** *(Done. `presentation/text/TimelineTextPrinter.gd` reads only the timeline and prints every event, with where each player was and what they were doing for each serve line-up and touch; `tools/replay/print_match.gd` prints a seeded match. It already shows a movement-planner quirk: blockers' jump positions can be up to about 1.3 m across the net, which matters for M6b's centre-line rule.)* Add a headless printer that turns a `MatchTimeline` into a readable log of each key step and where every player was. This is the first presentation layer and the main debugging tool for agents. *Done:* a test prints a full match from a seed.

- **R2. 2D replay helper.** *(Done, 2026-12-03, as a new player beside the old minimap. `presentation/match/TimelineCourt2D.gd` draws one instant from `MatchPlaybackController.state_at()` at the court's real proportions (18 × 9 m with the free zone, net vertical; the old minimap's half-scale depth is gone): players in team colours with liberos in yellow, a facing tick and the current event's actor ringed, the ball with its shadow and height, and the dotted ground track of the flight it is on (`state_at()` now also returns that `flight` event). `presentation/match/TimelinePlayer2D.gd` adds play and pause, stepping event by event, jumping rally by rally, speeds from 0.25x to 8x, a scrubber, the score and the current event in the text printer's words; keys are space, left/right and shift+left/right. Several events share a time (coin toss, lineups), so stepping and rally jumps go by event index (`MatchPlaybackController.seek_to_event()`). `tools/replay/view_match.gd` opens a seeded match in it (and saves a screenshot with `--at` and `--screenshot`); the debug scene's new *2D Replay* button opens the match so far. **Not done:** the debug scene's step-through view (*Next Rally Step*, *Replay Last Point*) still uses `CourtMiniMap` and the old per-rally dictionaries; retire both with R3's scene move. Seen in passing: two players of a team sometimes stand on the same spot between touches (seed 7, rally 2), for the movement planner. Tests: `tests/replay/timeline_player_test.gd`.)* Turn `CourtMiniMap` into a timeline player that steps event by event (play, pause, scrub) and draws players and ball. It reads only the `MatchTimeline`. Its job is to show what the sim is doing without needing the 3D work.

- **R2b. Revisit the 2D replay player** *(added 2026-12-03 at the user's request)*. *(The ball is now drawn over its ground position, on its track, with its height shown by size (up to 2.2 times at 6 m) and the label, plus a faint floor-size ring (2026-12-03, checked by screenshot under xvfb). Diagnosed 2026-12-03 in [docs/movement-review.md](docs/movement-review.md) section 3: (1) a touch's player snapshot is taken when its flight ends, not at contact, which alone halves the receive and dig gaps; (2) the planner plans the phase after each touch, so the attacker's run-up and jump happen after the attack, putting the attacker about 5 m from the ball at contact; (3) the receiver runs to the pass target; (4) movement and resolution use different models. The fixes are M12's proposed changes 1–5.)* Player movement doesn't line up with the ball. Measured on seed 7 (40 rallies), the toucher's recorded position at their own touch is far from where the ball leaves: median 3.3 m for serves, 3.8 m for receptions, 4.8 m for spikes and 4.5 m for digs (sets 0 m, blocks 0.7 m). So it is mostly not the drawing. Find which layer is at fault, in this order: (1) the timeline: whether the player snapshot attached to a touch is taken before players move (at plan time) rather than at contact (`MatchTimelineRecorder._players_from_context`); (2) the controller: `state_at()` moves players in a straight line from one snapshot to the next, so nobody is at the ball between snapshots; (3) the sim itself: whether `PlayerMovementPlanner` actually brings the player to the contact point (see M12). Then make the timeline carry each toucher at the contact point at contact time, with a test that the toucher is within reach of the ball at every touch. Also in this pass: the ball is drawn 0.25 × its height up the screen as a pseudo-perspective, which itself shifts it away from the player (draw it at its ground position and show height by size and label instead); two team-mates sometimes stand on the same spot between touches (seed 7, rally 2); and retire `CourtMiniMap` and the debug scene's step-through view.

- **R3. Presentation adapter scaffold.** *(Controller done. `presentation/adapters/MatchPlaybackController.gd`: a clock over a `MatchTimeline` with play, pause, speed (negative plays backwards), seek, step, `event_reached` and `time_changed` signals, and `state_at(t)`, a pure function of the timeline giving the current event, score, the ball on its trajectory and every player moved between snapshots (the R8 rule: seeking and playing agree, tested). It follows a timeline that grows while it plays (seam 6). **Not done:** moving `simulation_scene.gd` and `CourtMiniMap` onto it, which needs the UI checked by eye; that and R2 go together. Tests: `tests/replay/playback_controller_test.gd`.)* Fill `presentation/adapters` with `MatchPlaybackController` (a clock and the current record), which emits events to views. `simulation_scene.gd` becomes a thin debug UI on top of it.

- **R4. 3D court replay, ball only.** Port the court and camera (`CameraController`) and drive `Ball` from the trajectory parameters in the record.

- **R5. 3D athletes (late; visuals are lowest priority).** Write a new `ReplayAthlete` node that reuses the legacy models (placeholders for now), animations and IK but takes keyframes and contact events from the record. No state machine should decide outcomes. Add animation selection per touch type. Carry over the GDD's open 3D bug list as acceptance checks: acceleration and deceleration on direction changes, a cooldown on repeated block jumps, dig IK in the vertical plane, and no diagonal jumps from unfinished transitions. IK and procedural animation are planned in section 11 (V-chunks).

- **R6. Live "watch" mode.** *(Core done, 2026-12-03: `CareerLoop.begin_match_day()` sets the human club's match up unplayed, the screen plays it a rally at a time (`sim.play_point()`, the timeline growing as it goes), `submit_match_command` takes the manager's between-rally calls as plain `MatchCommand` data for their own team only, and `finish_match_day` plays any rest and puts the result into the season. A match the manager doesn't watch is coached by their AI assistant (`MatchSimulation.assisted_slots`); before, a human team's unwatched match had no timeouts or substitutions at all. Tests: `tests/world/career_loop_test.gd`. **Screen done** too: the hub's "Watch live" opens `presentation/career/LiveMatchView.gd`, which plays a rally, plays it back on the 2D court (the timeline growing, `TimelinePlayer2D.timeline_grew`), then waits for "Next rally" or runs on with "Auto"; between rallies the manager calls a timeout or a substitution; the score and sets, the rotation on court, serving or receiving, and timeouts and substitutions left stay in view, and the box score shows at full time; "Finish" (or "Continue") hands the rest to the assistant. Checked by screenshot (`tools/career/hub.gd --live=N`). Tactic changes for the rest of the match (the match's own strategy copy, so the club's saved tactics stay) and swapping the acting libero are on the screen too. "Stats" shows the box score so far during the match. **Not done:** re-hosting the legacy panels' layouts (the calls themselves are all on the screen).)* Simulate one rally, play it back, then wait for commands before the next. Show score, rotation and stats overlays. Re-host the legacy match UI panels (lineups, subs, tactics) so they talk to M7's command queue. **Multiplayer seam (10.3, rule 6):** play a timeline that grows while it plays.

- **R7. Retire legacy match logic.** Once R5 and R6 match the old features, archive the `Scripts/State/*` state machines and the `TeamNode`/`MatchManager` logic.

### Phase 3 — World model

- **W1. Data-driven nations.** *(Done except the data only you can supply. `Data/nations.json` (222 nations, generated from `nationsAndPop.txt`, which legacy code still reads): id (IOC, else FIFA), name, continent, confederation (by continent; Israel in CEV, Kazakhstan in AVC, Oceania and Antarctica in AVC), population, IOC and FIFA codes, and `iso`, `gdp_per_capita` and `volleyball_culture` left null: `NationData` then uses neutral defaults (GDP 10,000, culture 0.5) and flags them. `name_region` is the continent; there are no regional name lists yet. `NationCatalogue` loads it. **Needs you:** GDP, culture values and ISO codes; whether England, Scotland, Wales and Northern Ireland should stay alongside Great Britain.)* Convert `nationsAndPop.txt` to structured data (JSON or `.tres`) with an ISO/IOC code, continent/confederation (CAVB, AVC, CEV, NORCECA, CSV), population, GDP (for gate takings and naturalisation) and a **volleyball-culture factor**. Keep Antarctica (pop. 3,000). The GDD groups it with Oceania and Asia as one of "five continents". Add a name-pool region per nation; currently first and last names are one global list.

- **W2. Talent pool model.** *(Done. `simulation/world/TalentPoolModel.gd`: pool size from the square root of population and culture (at least 90, at most 1,400), mean skill from the log of population and culture; `pool_for()` is the interface A5 overrides. `AthleteGenerator.generate_for_nation()` draws base skill from the pool, ages from a pyramid peaking at 25, and sets `AthleteStats.nationality_id`. First-guess constants for P3.)* Size each nation's pool and its average strength from inputs (population, volleyball culture, and later societal factors) behind one interface, so they can evolve over time. Every nation keeps a league and national team, the Vatican included, however unrealistic. Generate athletes with `AthleteGenerator` using a skill distribution, age pyramid and nationality.

- **W3. Clubs & leagues.** *(Done with placeholders. `WorldGenerator` gives each nation one club per squad's worth of athletes (at least one six-club league), in tiers of up to 12 (at most 4 tiers), each a C2 league format (top tier with 8-team play-offs). `ClubData` has a placeholder name ("<nation> VC <n>"), reputation (from its squad, 0-1 worldwide), budget (reputation x GDP per person x 60) and facilities; `LeagueData` has a foreign-player cap (3). Generation runs from `WorldBootstrapStage` only when `SimulationWorldState.generation_settings` is set (`WorldGenerationSettings`: scale, a subset of nations, sizes). Full world: 222 nations, about 67,000 athletes, 4,400 clubs, 460 leagues, in about 150 s headless (`tools/world/generate_world.gd`), for P2. **Not done:** club names and cities (no data), promotion places beyond a default of 2. **Default world cut to a tenth (user, 2026-12-03), to speed up testing:** `WorldGenerationSettings.DEFAULT_SCALE` is 0.1, so a new world is about 20,300 athletes and 1,355 clubs, generated in about 9 s; scale 1.0 is still the full world. Smaller nations play smaller leagues (section 6, question 4): at the default scale 162 nations have a two-club league, and the world is about 8,600 athletes and 560 clubs, generated in about 4 s.)* Generate clubs (name, city, reputation, budget, facilities) and league pyramids per nation: tier count, teams per tier, foreign-player caps. Implement `WorldBootstrapStage`.

- **W4. Initial rosters.** *(Done. Up to 10 % of each nation's best go abroad, never so many that its own clubs can't fill their squads, to the strongest clubs with foreign places; everyone else fills their own nation's clubs in order, best squads to the top; the rest are free agents (`world.free_agent_players`).)* Use a simple initial assignment (best players to the best clubs, with some international movement) so the world starts in a plausible state. The real negotiation comes in E1.

- **W4b. Backer and easter-egg injection.** *(Mechanism done, 2026-12-03, with one easter egg. `simulation/world/WorldInjections.gd` reads `Data/injections.json` (`WorldGenerationSettings.injections_path`, "" for none) after rosters are assigned and before national teams are picked. Athletes are generated like any other from an RNG seeded by their entry's id, then their `ratings` override the draw; they join the named club of their nation (else its top club), pushing the weakest out to the free agents, or become free agents. Club entries rename a generated club; sponsors go to `world.sponsors` for E3. `AthleteData.presentation_tags` carries flourishes for R5 (the sim never reads them). The file has Vatican Jesus (placeholder ratings, tagged `block_crucifix`, picked for the Vatican's national team) and Venus Packaging as the default sponsor. **Answered 2026-12-03:** the Penguins are the PEN nation itself (12 million penguins, not humans), so nothing more is needed for them; Vatican Jesus keeps his ratings. **Needs you:** the backers (the GDD's funding gimmick: people who fund the game appear as players in a minor professional league) — whether to keep the idea; the elephant stadium upgrade waits for E3's stadiums. Tests: `tests/world/injections_test.gd`.)* Add a data file of hand-authored athletes, teams and sponsors placed into the world at generation. This covers the funding gimmick (backers become players in a minor professional league) and the easter eggs: Vatican Jesus, who blocks crucifixion-style; Venus Packaging as the default sponsor; the elephant stadium upgrade; the Linux-penguin "Penguins" team.

- **W5. National teams.** *(Done as generation. `WorldGenerator.select_national_team()`: 14 nationals by role fit (2 setters, 2 liberos, 2 opposites, 4 middles, 4 outsides; fewer outsides and middles for a smaller squad), into `world.national_team_by_nation`. National coaches are the default AI strategy. **Not done:** re-selection over time and eligibility changes (naturalisation, E2), and `NationalProgrammeStage`'s competition calendar (C5).)* Implement `NationalProgrammeStage`: eligibility, selection of the best 12–14 by role, and national coaches as abstract AI.

### Phase 4 — Calendar & competitions

- **C1. Calendar core.** *(Done, as a standalone core in `simulation/calendar/`. `GameDate`: dates as day numbers since 1 January 2000 (pure Gregorian maths, weekdays, ISO and readable forms). `Calendar`: today, `advance_day()` and `advance_until_stop()` (the G2 "continue" button), events as plain data in per-day buckets that are dropped once played, handlers per event kind, per-day simulation flags (the standing daily flags plus each event's: matches, training, condition, transfers, finance, youth, rankings), stop events (a human team's match), `schedule_rounds()` turning C2 fixtures into match days, and `to_dict`/`from_dict`. Not yet wired to the world: nothing creates a world calendar or plays its matches until C3. Tests: `tests/calendar/calendar_test.gd`.)* Add an in-game date, a **daily** advance loop and an event queue. Each day gets a "what to simulate" flag set (the GDD's simulation flags), and the useful parts of legacy `ScheduledMatch`/`Tournament` are ported. Avoid one big central list that has items removed from it; the GDD names this as the slowest operation. Keep per-day buckets or indices instead.

- **C2. Competition formats as data.** *(Done, as pure logic in `simulation/competition/`. `PointsRule` (set score -> table points: FIVB 3/3/2/1, best of three, wins only); `Standings` (tables from plain results `{home, away, sets: [Vector2i]}`, so a default is an ordinary 0-25 x3 result; tie-breakers as data: wins, match points, set ratio, point ratio, sets won, head-to-head for exactly two level teams, then seeding); `Fixtures` (circle-method single or double round robin with byes, serpentine pools, knockout brackets with seeded byes); `Series` (best of 1/3/5, better seed at home in games 1, 3, 5); `Qualification` (top of pools, best n-th places compared per match, promotion and relegation); `CompetitionFormat` (stages as data plus the points rule, tie-breakers and the F8 `RulesProfile`; presets: league with play-offs, Olympics with best thirds and bronze, 32-team world championship, Pan-Am Games with 14-player squads); `CompetitionRunner` (plays a format through a `play` Callable; `simulated_play()` uses MatchSimulation with match-local seeds). Not covered yet: knockout draws that keep teams from the same pool apart (the bracket simply follows the qualifying order), the Olympic injury 13th (a squad rule for later), and dates (C1). Tests: `tests/competition/competition_test.gd`.)* Support round robin (single or double), pools to knockout, serpentine seeding, best-third-place qualifiers, play-off series (best of 3/5), promotion/relegation, and tie-breakers (match points, set ratio, point ratio). Points rules should be data too, e.g. 3-0 / 3-1 = 3 points and 3-2 = 2 + 1. Squad size is a rule (12, plus an injury 13th at the Olympics; 14 at the Pan-Am Games). Each competition names its F8 `RulesProfile` (squad size, liberos, substitutions, timeouts, sets and points), so a league, a youth event and the Olympics can each play by their own rules.

- **C3. Domestic season.** *(Machinery done; the full detailed season isn't affordable yet. `simulation/season/SeasonRunner.gd` plays every nation's league tiers (C2 formats with top-tier play-offs) and a national cup (`CompetitionFormat.cup()`), records tables and champions, and moves clubs between tiers (2 up, 2 down). (P2 since: background mode plus threads bring the estimate to about 26.5 hours on 2 threads.) Matches go through a `play` Callable: `detailed_play()` is MatchSimulation for every match (decision 4); `rating_play()` is a clearly labelled stand-in from squad strength for tests and previews. Timing (`tools/season/run_season.gd --detailed`): about 8.3 s per detailed match headless, so a full world's league season (~4,400 clubs, ~49,000 matches) would take about 113 hours. That is the profiling result decision 4 waits for: P2 (threads, native core) and/or M11 (fast sim) come next for the world loop. Matches have dates since 2026-12-03 (`simulation/season/SeasonSchedule.gd`): the season is played ahead (each match has its own seed) and revealed on its day, as section 8.1 plans; dates follow the Italian SuperLega since 2026-12-03 (user: real-world data): league rounds on Sundays from the third Sunday of October with a Wednesday round whenever the rest wouldn't fit before March, play-offs (best of five throughout) from the second Sunday after the last round with a game every three or four days, cup rounds on Wednesdays every three weeks from November and a Final Four on the first weekend of February, a human club's match days are stop events, and `table()` gives a league's table so far. Since then the career plays the season day by day (`simulation/competition/CompetitionProgress.gd`, `simulation/season/LiveSeason.gd`): each league tier and cup only has its next round slot on the calendar, every match is played on its day with the teams as they are then, the next slot is scheduled when one completes, and promotion and relegation are settled at the season's end; with the same teams it gives exactly SeasonRunner's league tables, champions and promotions (tested), while the cup is now drawn before the season. Not yet: clashes with the international and club calendars. Tests: `tests/world/season_test.gd`, `tests/world/season_schedule_test.gd`.)* Leagues and national cups for every nation, run with the detailed sim (note the time per season). *Done:* a headless one-season run produces tables and champions for all nations.

- **C4. Continental club competitions.** *(Done with placeholders, 2026-12-03. `simulation/competition/ClubCircuit.gd` (kept as `world.club_circuit`) plays, from the domestic outcomes of the season just finished (`SeasonRunner.outcomes`), a continental club competition per confederation from early November and the Club World Championship in mid-December, through `CompetitionRunner` with any club play Callable (the quick model or the play policy). Each continental competition takes the holder, then each nation's top-league clubs in finishing order, three places for the three strongest leagues, two for the next five, one for the rest, up to 20 in pools of four; the **Asian Club Championship** mirrors the Asian national event: one club per nation, its league champion, in the order of the national teams' world ranking (association strength without one). The Club World Championship has the host nation's champion (the host drawn from each confederation's strongest league), the five continental champions and the strongest runners-up, 8 in all. New format `CompetitionFormat.club_championship(n)`: the continental championship's pools and knockout under the club game's rules (12 on the sheet). Places and seeding follow C6's club and association coefficients, with squad strength (the mean of the nation's top-tier clubs) standing in for the first year and breaking ties. `schedule()` puts the competitions on a `Calendar`; `tools/world/run_club_competitions.gd` plays seasons and prints the podiums (about 5 s a year on the default world). **Real-world shape (2026-12-03, user: follow real-world data):** `competitions_in(y)` is the club season starting in y: the Club World Championship on 16 December (host's champion, CEV 2, CSV 2, AVC 2, CAVB 1 from the season before's continental finals; the first season falls back to each confederation's strongest league), the South American (February, 8), African (late April, 16) and AVC (mid-May, 12, league champions) competitions, and the CEV Champions League (Final Four mid-May: holder plus 3/3/3/2/2/2 then 1 places, up to 32, a qualifying round for two places past the best 18, five pools of four, pool winners to the quarter-finals and the seconds and best third into play-offs, best of three for two legs). NORCECA has no men's club championship, so none. Each is played whole on its last day. **Not done:** clashes with domestic fixtures (C3 has no dates), and prize money (E3). Tests: `tests/competition/club_circuit_test.gd`.)* Champions League-style competitions, the Asian Club Championship (qualification mirrors the Asian national event) and the Club World Championship, with qualification from the domestic results.

- **C5. International calendar.** *(Done for the Olympics, World Championship, continental championships, VNL, Asian Games and Pan American Games, 2026-12-03; real-world formats and dates since the user's answer that day: the VNL with 18 teams, twelve matches each and a Final Eight from 10 June (20 May in Olympic years); the Olympics from 15 July; continental championships in even years with each confederation's 2026 shape (Europe 24 in pools of six, Asia 12, Africa 16, NORCECA 8, South America 6); the World Championship (now called the World Cup by FIVB) in odd years from 10 September; the Asian Games two years before an Olympics and the Pan American Games the year before. Not yet: the VNL host's guaranteed Final Eight place, the African Games, continental Olympic qualifiers. `simulation/competition/InternationalCircuit.gd` holds the national ranking (C6, seeded from each national team's starting six), the VNL membership and every competition's entrants, host, final ranking and champion, as plain data. `competitions_in(year)` gives the year's competitions and start dates: the VNL every year from late May; the Olympics every four years from 2028, from late July; continental championships in even years from late August (so an Olympics has champions from two years before); and the World Championship in odd years from mid-September (so an Olympics has one from the year before). `run_year()` qualifies teams by the GDD's rules below, plays them through `CompetitionRunner` (the quick model for now: `quick_play()`), updates the ranking at each competition's match weight, then relegates the VNL's last place for the best-ranked outsider. New formats: `CompetitionFormat.nations_league()` (16-team round robin, then top-eight knockout) and `continental_championship(n)` (pools of four, top two to a knockout with byes). Hosts are drawn from the best-ranked 40 % of eligible nations. `schedule()` puts the competitions on a `Calendar`. `tools/world/run_international.gd` plays years on a world: the default world plays a year in 1–2 s. **Not done:** multi-sport games, qualification tournaments, the real VNL's weekly pools, clash checks with club seasons (C3 has no dates yet), national teams in the play policy (decision 39), and squad call-ups or rest. **Seen in passing, for P3:** the strongest national teams are the most populous nations (India, Nigeria, Indonesia), because the talent pools (W2) weight population heavily and most nations have the default volleyball culture. Tests: `tests/competition/international_circuit_test.gd`.)* Schedule these around club seasons, using the qualification rules written in the GDD:

  - **Olympics** (every 4 years): host, continental champions from 2 years before, top 3 from the previous year's World Championship, and the top 3 in the rankings. Three pools of 4, with serpentine seeding; the top 2 plus the two best thirds go through to quarter-finals.

  - **Continental championships** (every 2 years).

  - **World Championship**: hosts, holder, top 3 from each continental championship, and the rest from the rankings.

  - **VNL**: last place is relegated; the highest-ranked unrepresented team comes in.

  - **Multi-sport games**: African, Asian, European, Pan American, Pacific, Arab and Commonwealth Games, and the Pan-Am event in August with 6–14 teams.

- The GDD's timing notes conflict slightly. Confirm the real cycle when this chunk is implemented: FIVB moved the World Championship to a two-year cycle in odd years from 2025. Keep the cycle in data so it's easy to correct.

- **C6. Rankings.** *(Done for national teams. `simulation/competition/WorldRanking.gd`, modelled on the FIVB World Ranking: the points gap (x 8/1000) shifts a standard normal cut at -1.06, -0.394, 0, 0.394, 1.06 into the probabilities of 0-3 ... 3-0 (values -2, -1.5, -1, +1, +1.5, +2); the expected result is their weighted sum, and each team moves by (actual - expected) x match weight / 8, zero-sum. Match weights are data (friendly 10 up to Olympics 50); the constants should be checked against the current FIVB document. Club coefficients, added 2026-12-03 for C4 (`ClubCircuit`): 2 points a continental match won, 1 for each knockout match played and 2 for the title, kept per year; a club's coefficient is its points over the last five years and an association's is, per year, its clubs' points over how many it entered, summed. They decide the continental places and the seeding. The points are first guesses. Tests: `tests/competition/world_ranking_test.gd`, `tests/competition/club_circuit_test.gd`.)* A national ranking points system (Elo-like or similar to the real one), plus club coefficients if needed for seeding.

### Phase 5 — Athlete lifecycle

- **A1. Ageing & potential.** *(Done, 2026-12-03, as a yearly model. `simulation/athlete/AgeingModel.gd`: `age_one_year(athlete, age, rng)` and `age_world(world, day, rng)`. Physical attributes (jump with the reach heights, speed, stamina) grow until 24 and decline from 28; skills grow until 27 and decline from 30. Game read is the only attribute that never declines (user, 2026-12-03): it is experience, so it follows the athlete's *training age* (`AthleteData.training_age`, years of serious training since starting at 10–16) rather than their chronological age, a level from 0 to 1 (user, 2026-12-03; every reader of it was rescaled so behaviour is unchanged for the same reading ability) where each year of training closes about 3.3 % of the gap to 1, fast in the first years and ever more slowly for a whole career without reaching 1 (a cohort goes 0.24 at 17 to 0.61 at 37). Decline is a fraction a year that rises with each year past its start, so a 34-year-old declines faster than a 29-year-old. Growth closes an even share of the gap to F4's `potential` each year until 27 (a quarter of it as jump while physical growth lasts) and never passes it. Placeholder generator values give a cohort of 17-year-olds +22 cm of jump to 24, skills +10 to 27, then about −14 % jump and −9 % skills from peak to 37. `tools/athlete/ageing_curves.gd` prints the cohort curves. Not yet: height growth in teenagers, late bloomers (potential that moves), and the daily calendar step, which A2 (training shapes the growth; it may also use training age for skills) and A4 (the yearly loop) bring. Tests: `tests/world/ageing_test.gd`.)* Model development curves per attribute (physical attributes peak earlier than technical ones and game-read) and decline from about 28–30.

- **A2. Training.** *(Skipped for now, 2026-12-03: when it comes up, ask the user many clarifying questions before designing anything.)* Implement `TrainingStage` for time split per player by skill focus, physical training (jump, speed, acceleration, arm swing; needed from about 28 to slow decline), load, and the connection (chemistry) bonus. Setter–hitter connection allows riskier quick sets off bad passes. Clubs only; national teams don't train long-term.

- **A2b. Play designer & familiarity.** Teams design plays (dummy runs plus attack options meant to overload blockers), and players' familiarity with each play grows through training and raises its success in matches.

- **A2c. Novel tactics and how the world adapts to them (idea, not yet scheduled).** A new tactic works best before opponents have seen it. Examples: a back-row middle dummying a quick from the front (a legal `decoy_lane`, see docs/role-model.md); a hitter who approaches the second ball as if to spike it and releases a set at the last moment. Model each tactic's surprise value as something opponents erode:

  - *Direct encounters:* each time a team defends against the tactic, its blockers and defenders read it better next time (feeds M3b perception: less chance of biting on the decoy or the fake).

  - *Scouting:* a club's scouts (E3) and video of matches it didn't play in (G3's fog of war) let it learn the tactic without facing it, more slowly and less completely.

  - *Diffusion:* as the tactic spreads, more teams know the counter by default, so the edge shrinks league- or world-wide. Copying is an AI manager choice (E4, E5): innovative managers adopt early, conservative ones late.

  - *Data:* per team (or manager), per tactic, a counter-familiarity value that rises with exposure and decays slowly when unused. It is stored in the save and updated only between matches, so in-match simulation stays a pure snapshot (section 8.1).

  It builds on M3b (perception), A2b (plays and familiarity) and E4/E5 (manager preferences).

- **A3. Form & injuries.** *(Skipped for now, 2026-12-03: when it comes up, ask the user many clarifying questions before designing anything.)* Implement `PlayerConditionStage`. Form comes from stacked sine waves plus a separate training/match-performance term. Injuries are either *acute* (out for a set time) or *ongoing niggles* (reduced physicals and higher acute risk while the player pushes through). Risk depends on load and age. A physio shortens recovery (E3).

- **A3b. In-match injuries.** Players can be injured during a rally, with A3's risk (load, age, niggles) and a higher chance on landings near the net (M6b) and on dives. A serious injury stops the rally, which is replayed (17.1.1). The player leaves through M7d's chain, down to the team being incomplete and losing the set or the match. AI managers may also take off a player whose niggle is getting worse. The injury and its length carry on into A3's lifecycle. *Done:* seeded matches show injuries at a plausible rate, and a seeded case runs the chain all the way to an incomplete team.

- **A4. Youth intake & retirement.** *(Done, 2026-12-03, with placeholders for contracts. `simulation/world/AthleteLifecycle.gd`: `run_year(world, year, rng)` ages everyone a year (A1), retires some, brings in the intake, refills squads and reselects national teams. The generator's age pyramid (normal around 25, now redrawn rather than clamped at 17 and 38, which had piled the tails onto the end ages) is the steady state, and both halves come from it: athletes enter at 17–25 (late developers too), as many at each age as the pyramid grows by there, times the nation's W2 pool size; those 19 and under come through a club academy picked by facilities (weight 0.5 + facilities), which lifts their skill by 5 per unit of facilities above the nation's mean. From 25, the retirement chance at each age is what the pyramid shrinks by there (all retire after 38), weighted by ability within the nation and ×1.5 without a club, normalised so the modifiers pick who retires, not how many. Clubs with room then sign their nation's best free agents, top tier first (a stand-in for E1/E2), and only changed squads repick lineups. Generated athletes now start lower by the growth they are expected to gain (`AthleteGenerator.expected_growth`), so worlds don't drift stronger as the young develop. Soak (`tools/world/run_years.gd`, 5 nations at scale 0.3, 20 years): population 987 → 996 (never off by more than 4 %), age bands within 3 points, mean overall +1.1; the national teams' mean rises about 3.5 over 20 years as stronger players stay longer, for P3 to look at. National-team selection was rewritten to compute each role fit once (same picks): full-world generation went from about 150 s to 27 s, and a full-world year end takes about 23 s. Tests: `tests/world/lifecycle_test.gd`.)* Add yearly intake per club scaled by facilities and the nation's talent-pool inputs (W2), and retirement driven by age, ability and contract. *Done:* a 20-season soak keeps the population size and age pyramid stable.

- **A5. Long-term societal factors (later).** Add slowly drifting per-nation factors (sport popularity, investment, demographics, …) that change the size and average strength of youth intake over decades. Plug them into the W2 interface.

### Phase 6 — Economy & AI clubs

- **E1. Contracts & free agency.** *(First version, 2026-12-04, for the playable game; numbers are placeholders: `simulation/economy/Economy.gd`. Every squad player has a wage and a last season (`AthleteData.wage`, `contract_until`); a player asks $19k a year at overall 50, 6 % more per point, less while young and a little less past 30 (fitted so the median club spends 70 % of its budget on wages). At the season end AI clubs keep their best they can afford (never dropping below ten) and the rest become free agents; the human club keeps the ones its manager renewed (Squad tab: Renew at their demand for one to three seasons, or Release, paying half the wages left), with a reminder in February, and the assistant keeps or signs enough to stay at ten. The year-end refill now signs only what a club can afford, and leaves the human club to its manager. **Not done:** negotiation beyond the demand, promises (playing time), happiness, agents.)* Add wage demands, length, promises (playing time) and happiness. Implement `negotiate_contracts` using the TODOs already in `WorldBootstrapStage`.

- **E2. Transfers.** *(First version, 2026-12-04: the hub's Transfers tab searches free agents or other clubs' players by role, overall and wage and shows their demand and value; Sign a free agent, or Bid for a player at their value (a club's best six cost twice that), within the squad size, the wage budget, the league's foreign-player cap and a reputation gap the player will accept; all as career commands. AI clubs buy from each other at each season's end (`Economy.ai_transfers`): each AI club, strongest first and with a 50 % chance, may buy one player who beats its weakest starter by 2 overall from a club no more than 0.05 above it in reputation that hasn't sold this summer, at the asking price, if the fee is at most half its balance and the wage fits (releasing its weakest player when the squad is full); sellers keep 11 players; human clubs are never touched. A standard world sees about 130 moves a summer, in half a second; the biggest five fees and every move in or out of the human's league make the news. The reputation gap a player accepts was 8.0 on a 0–1 scale, so it never applied; it is 0.12. A tiny world's pool can run dry (the default test world, 6 clubs and 87 athletes, had no free agents after a season and shrank to 62 athletes by the fifth), so every squad below 10 now calls youngsters up from its academy when no free agent is left (`Economy.emergency_signings`); the intake at tiny scales is worth a look in A4. **Not done:** loans, AI bids for the human's players, naturalisation.)* *(Transfer windows, 2026-12-04: `Data/transfer_windows.json` holds each nation's windows (user, 2026-12-04: published dates where a league has them, otherwise one window after the season that closes early enough for new signings to play the first round). Italy's are published (FIPAV's registration guide and the July 2026 Volley Mercato reports): the Volley Mercato 1–15 July, late summer registrations to 30 September (closing date assumed), and a winter window from 19 January to the end of the regular season; every other nation uses 1 July–30 September, two weeks before the league starts. No other league's dates were found (PlusLiga, the Turkish leagues and FIVB's transfer rules were searched). Each league keeps its windows (`LeagueData.transfer_windows`, saved), `TransferWindows` reads them, and the human manager's Sign and Bid are refused outside them (renewals and releases aren't); the career stops with news when a window opens and a week before it closes, and the Transfers tab says when it is open or opens next. AI clubs still do their summer business at the season's turn (30 June). **Not done:** Italy's late-registration rule (a domestic player registered after the Volley Mercato plays from the fourth round) is recorded in the data but not enforced, nor is the one extra registration each Italian team may make until 20 March; AI clubs don't use winter windows.)* Add buying/loaning between clubs, transfer windows and foreign-player caps. Add naturalisation later: a player from a lower-GDP nation who signs in a richer one may naturalise, unless national-team pay or a move to another country stops it.

- **E3. Finances.** *(First version, 2026-12-04: each club has a balance (saved), starting at 30 % of its budget; a new world raises a club's budget where its squad's wages wouldn't fit (budgets grow with reputation in a straight line, wages faster); at each season end the budget comes in as income, with prize money for the league finish (up to 20 % of the budget for first, half as much each tier down), and wages go out; fees move between balances. The hub shows the balance, wage bill and room. **Not done:** sponsors (W4b's are in the world, unused), gates, facilities spending.)* Add income and costs, with board expectations (`SeasonPlanningStage`).

  - **Income:** sponsors, possibly with performance or composition clauses (Venus Packaging is the default); gate takings from stadium size, form, style of play, star popularity, local economy (PPP), weekday and whether it's a final; concession prices; prize money.

  - **Costs:** wages, coach salary, stadium overheads and upgrades.

  - **Staff:** physio, assistant coaches, fitness coach, scouts.

- **E4. Managers as entities.** *(First part done, 2026-12-03. `simulation/world/ManagerData.gd`: id, name, nation, human flag and owner id (any number can be human, seam 2), reputation, a hidden temperament, tactical preferences (system, set distribution, front/back/middle/outside set preferences, block commitment, the setter-opposite double sub, libero style and count), strategic ones (youth vs stars, rest policy, contract style), standing orders as plain data (seam 7) and a career history of jobs. `apply_to(team)` writes the tactical preferences into the team's `TeamStrategy`, which is where the engine reads them, so a team plays its manager's way. World generation gives every club and national team a generated AI manager (`world.managers`, `world.manager_of`), and they save with the world. Two standing orders already shape the AI: the opponent run that brings a timeout and the jump capacity under which a tired starter is rested (`TeamStrategy.timeout_after_run`, `rest_tired_below`, defaults as before), and the manager's temperament gives the bench coach outbursts (P6). **Not done:** reading the strategic preferences (E5), real names, moving between jobs (E6), and the questions in `docs/Just a note about managers and clubs.odt` (how roles fit signing and lineups; whether owners have stylistic goals), which are for the user. Tests: `tests/world/managers_test.gd`.)* Each manager (AI or human) is a world entity with tactical preferences (systems, serve/attack style, sub habits) and strategic ones (youth vs stars, rest policy, contract style), plus reputation and a career history. Team behaviour is read from the manager, not the club. Reuse the `TeamLineupWeightProfile` concepts. Libero usage is one of these preferences (user, 2026-12-02): `TeamStrategy.libero_style` (auto, middle, weakest passer, dual, single) and `libero_count_preference` exist since M6 and move onto the manager here. **Multiplayer seams (10.3, rules 2 and 7):** any number of managers can be human, and standing orders are stored on the manager as data.

- **E5. AI manager decisions.** *(System choice done, 2026-12-03: `ManagerData.choose_system()` plays the system whose best lineup fits the squad better (RoleFit), leaning 3 % towards the manager's preference, so a 6-2 fan without two setters plays a 5-1; AI managers set their teams up again before every season in the career loop. Squad building, rest rotation and season goals wait for E1–E3 and A3.)* Implement squad building, choosing a system per squad, lineup and rest rotation, and season goals, all driven by the manager's preferences.

- **E6. Manager job market.** *(First version, 2026-12-04; numbers are first guesses: `simulation/career/Board.gd`. Before each season every board sets a league target from its squad's strength rank in the league (the top two must finish where they rank, the rest get one place of slack, and nobody is asked for more than avoiding relegation): "Win the league", "Finish in the top 4", "Avoid relegation", "Finish 7th or better", in the human's news. At the season's end the board's confidence (from 60 %) moves by 0.6 × places above or below the target as a share of the league, +25 % for promotion, −35 % for relegation, −15 % for ending in debt, and a manager below 30 % is sacked. Every manager's reputation moves the same way, more gently. Sacked AI managers are replaced by new generated ones. A sacked human gets three offers (vacancies that fit their reputation, then the strongest clubs below it, their own nation first) and must take one before the career goes on; a human who keeps the job may get up to two unasked offers from better clubs with a vacancy, which they can ignore. Taking a job (`take_job` command) hands the old club to a new AI manager and moves the human's tactics, matches and match days to the new club mid-season. The hub shows the target, the confidence and the reputation, and the offers as buttons. Tests: `tests/economy/board_test.gd`. **Not done:** mid-season sackings, applying for jobs, unemployed AI managers being rehired, national-team jobs, board goals beyond the league (cups, finances, youth).)* Add sacking (board expectations against results), vacancies, job offers and moves between clubs. National-team jobs can be held together with a club job, depending on game mode: offered on performance, assigned automatically, or declined entirely.

### Phase 7 — Manager game loop & UI

- **G0. Main menu & game modes.** *(The Antarctica bug is fixed, 2026-12-03: the legacy `PlayerChoiceState.ChooseRandom` now picks every nation with equal chance instead of a continent first; it compiles only inside the legacy scenes (it needs the `Console` autoload), so it was checked by an editor import, not a test.)* The main menu offers new one-off game, new career, new tournament, load and settings. One-off game: pick two teams or random, with team evaluations. Random picks should be weighted by nation, not continent-then-nation, which currently over-picks Antarctica (a bug, to be fixed). Tournament mode: pick the Olympics, VNL, Champions League or a custom format, and optionally use a team from a save. Settings include autosave and its interval.

- **G1. Career start.** *(Club game done, 2026-12-04: the project now starts in `presentation/game/GameMain.tscn`: a title screen (continue the latest save, new career, load, quit), the new-career screen (`NewCareerScreen.gd`: men's or women's volleyball, a world size (small, standard, full) and seed, the world generated on a thread, then a nation and a club from its leagues with each club's league, squad strength and budget), and the career hub, which now has Save and Menu; saves are `user://saves/<club>.res` with a small `.json` beside them for the load list (`CareerSaves.gd`). Starting a career and each "continue" run on a thread, so the window stays responsive. Fixed on the way: a generated world never took the chosen gender (`world.gender`), so women's careers played men's rules in detail. Tests: `tests/presentation/game_test.gd`. **Not done:** the national-team game modes (they need E6's job market), difficulty, and showing the stadium and budget and setting up training and budget allocation at the start (E3, A2).)* New game: choose a game mode (club only / club + national team offered on performance / national team assigned automatically / national team only), then a nation, club and difficulty, plus the world's gender (men's or women's). Rework `CareerStartScene`/`TeamPicker` against the new world model, using signals instead of the old dependency on the pre-match UI (a GDD bug). Show the squad, stadium and budget, and set up initial training and budget allocation.

- **G2. Management hub.** *(Year-end speed, 2026-12-04: the year's end in a standard world spent about 17 s outside the matches, mostly re-scoring athletes' role fits attribute by attribute by name: the AI managers' system choice (7.4 s) and the national-team selection (2.4 s). Role fits now score each athlete once from their fields (`RoleFit.scores`, `fit_scores`, `best_total`) and the system choice reuses one set of role demands (`ManagerData.candidate_systems`), so they take 1.4 s and 0.8 s; the whole year-end bookkeeping is about 5 s. Spreading the choices over the WorkerThreadPool gave nothing on two cores.)* *(Speed, 2026-12-04: a standard world's season took 6.5 minutes of "continue" on two cores, almost all of it the detailed matches of the human club's league (decision 39), one after another. Now each round's matches play together on the WorkerThreadPool (`LiveSeason.parallel`, results unchanged: a round's clubs share no athletes and every match has its own seed), and the human club's match skips the replay detail when nobody watches it: 4.2 minutes on two cores, less with more. The slowest stops are the year end (about 28 s) and the first rounds.)* *(Headless core done, 2026-12-03: `simulation/career/CareerLoop.gd` runs a calendar from 1 July, schedules each domestic season on it (day by day since 2026-12-03: C3's `LiveSeason`, with the play policy for human leagues, so tactics set in the hub count from the next match), keeps an inbox of news (the human clubs' results, champions, promotion and relegation, the athletes' year) and has `continue_to_next_stop()` for the "continue" button, stopping on the human clubs' match days and on 30 June, when the athletes' year is played (A4) and the next season is scheduled. The national teams' competitions (C5) and the club competitions (C4) are on the same calendar, each played on its first day (`InternationalCircuit.play_competition` / `ClubCircuit.play_competition`, split out of `run_year` with the same results), with podiums as news; the first winter's club competitions qualify from the season being played, as there is no season before it. A first hub screen (`presentation/career/CareerHub.gd`, opened by `tools/career/hub.gd`, checked by screenshot under xvfb): the club and date, the next match, the inbox, the league table so far and the continue button, with Squad (G3's first part: `SquadView`, the players with age, best court role, overall and visible skills, the starting six marked, a profile; hidden traits stay hidden) and Competitions (G6's first part: `CompetitionsView`, the nation's tables so far and the champions the world has recorded) tabs. A Tactics tab (G4's first part: `TacticsView`) sets the manager's playing preferences with sliders and choices and sends them as one command (`CareerLoop.submit`, checked against ranges and choices, journaled with its day; seam 1). **Not done:** scouting and fog of war on other clubs' players (G3), brackets and rankings (G6), and offers as stop events (E1/E2). The loop saves with the world (`CareerLoop.save_to()` / `load_from()`: the calendar with every event to come, the inbox, what's been revealed and the loop's random state), and a loaded career plays on with the same news as one that never saved. Tests: `tests/world/career_loop_test.gd`.)* Add the calendar, inbox/news, a "continue" button that advances to the next event, and stop conditions (a match day, an offer arrives).

- **G3. Squad & player screens.** *(Part done, 2026-12-03: the squad list and profile were in the Squad tab already (G5); now each athlete keeps their ratings at every year end (`AthleteData.history`, recorded by `AthleteLifecycle.run_year`, saved with the world) and the profile shows the last six years. **Needs you (fog of war):** how a manager learns about other clubs' players (scouts as staff, E3? matches played against them? watching matches? reputation alone?), how much each reveals and how fast it fades, and what an unknown rating shows (a range, a star band, nothing). The hidden traits (temperament) are already never shown.)* Add the squad list, player profile with attribute history, and scouting with fog of war on other players' attributes. **Multiplayer seam (10.3, rule 5):** mark hidden data so a per-manager view can leave it out.

- **G4. Tactics.** *(Done, 2026-12-04. Systems are saved per manager rather than per club, so a manager's own systems go with them between jobs (E4: a team plays its manager's way); the club's team holds the system it plays. Each manager has a playbook (`ManagerData.systems`, up to 20, saved with the world) of systems as plain data (`TeamSystem.to_dict()` / `from_dict()`, checked by `TeamSystem.problem_with()`: six roles, known behaviour fields and values in range, exceptions for real slots, rotations and phases; tactical positions aren't included, as nothing edits them yet). The Tactics tab's system choice lists the built-in 5-1, 6-2 and 4-2 and the playbook; "Edit systems…" opens the legacy role and system editor (`Scenes/ManagementScene/Roles/SystemEditor`) in a career mode (`open_for_playbook`) that works on a copy and hands each save back as plain data, never writing a team, a career or `user://systems.tres`; the tab sends it as a `save_system` command, and Delete sends `delete_system`. The career gives new systems their ids (`custom-<n>`), so ids never come from the client or the clock. The match plan (Squad tab) picks a system for the next match only (`match_plan`'s `system`, `CareerLoop.match_systems`, saved); the usual system comes back when that match's result is in. `ManagerData.play_system()` puts any system on a team: the 5-1 and 6-2 work as before, so AI teams are unchanged; others become the team's active system, with the two-setter flag on when it has two main setters. Fixed on the way: a human manager's system choice was overridden by E5's squad fit (`choose_system`); a human's choice is now final. Tests: `tests/world/playbook_test.gd`, the hub and editor-probe tests; `tools/career/hub.gd --systems` opens the editor for a screenshot. **Not done:** the legacy match-UI tactic editors (serve, receive, block options, section 9.8), editing tactical positions, and a system per opponent kept as standing orders.)* Integrate the System/Role editor into the club flow, save systems per team, and assign a system per match.

- **G5. Match day.** *(Done, 2026-12-03: the career holds the human club's match on its day (`LiveSeason.hold_human_matches`, `CareerLoop.match_day()`); the hub shows it, "Play and watch" plays it in full detail and opens it in a Match tab in the 2D timeline player with the box score under it (`BoxScoreView`: points, kills, attacks, errors, aces, blocks, digs and receptions per player; checked by screenshot), and "Continue" plays it for the result without watching. The starting six is set in the Squad tab, one choice per system slot (each starter plays that slot's role), sent as a `lineup` command the career checks. The match plan (Squad tab) picks who serves first and the libero, sent as a `match_plan` command: the career rotates the six to start with that server (a `set_lineup` command before the first serve), and the named libero is designated first and always makes the match squad (`TeamStrategy.libero_choice`). Live watching with calls between rallies is in (R6), and so is a quick sim: "Auto" with the 8x playback speed, while "Continue" gives the instant result. *Done.*)* Pre-match (lineup, starting rotation, libero), then watch (R6), quick-sim or instant result, then post-match stats.

- **G6. Competition & world browsing.** *(Done, 2026-12-03: the hub's Competitions tab (`presentation/career/CompetitionsView.gd`) has Tables (every tier of the club's nation so far), Fixtures (the club's results this season in every competition, and its next match), Brackets (the cup and the top league's play-offs, round by round, a series' games together), World ranking (the national teams, the club's nation marked) and Champions (every season's domestic champions and cup winners, kept in `CareerLoop.honours` and saved, and the club and international competitions' champions). Tests: `tests/presentation/career_hub_test.gd`. **Not done:** other nations' tables and fixtures (only the club's nation is browsable), and a drawn bracket rather than a list.)* Add tables, fixtures, brackets, world rankings and historical champions.

### Phase 8 — Persistence, performance, polish

- **P1. Save/load.** *(World save done, 2026-12-03. `simulation/model/WorldSave.gd` builds a `WorldSaveData` (`save/WorldSaveData.gd`, versioned, with `migrate()`): athletes and teams are Resources saved once each and shared wherever they are used (squads, national teams, free agents, the retired); everything else is plain data naming them by athlete id or team index: generation settings, clubs, league tiers with their formats, national teams, the international and club circuits, sponsors, and the hidden per-save values. `save_to()` / `load_from()` write and read binary `.res` under `user://`, so floats are exact; a loaded team's strategy is relinked to its team. A test saves a world that has played an international year and a club year, loads it, and checks that a domestic season and a year end come out the same as from the world that never saved; a second round trip changes nothing. The default world (8,600 athletes) saves in 0.7 s and loads in 0.5 s, 6.9 MB (`tools/world/save_world.gd`); most of it is each team's own copy of its role system, which could be shared for built-in systems. A career saves its calendar with the world (G2's `CareerLoop.save_to()`). **Not done:** saving mid-match (a `MatchSimulation` snapshot), a replay storage policy, and autosave (G0's settings). Tests: `tests/world/world_save_test.gd`.)* Serialize the whole world: athletes, team strategies, stadiums, the date, and standings in every competition. Use IDs instead of object references, versioned migrations, and a replay storage policy (keep only the user's matches?). Saving mid-match should store a `MatchSimulation` snapshot (seed, timeline so far, rotations, states), which the sim/replay split makes small. Add autosave. *Done:* save, load, advance a season, and the result matches a run that never saved. **Multiplayer seam (10.3, rule 8):** a save loads headless with no UI state.

- **P2. Performance.** *(First pass done, 2026-12-02. Profile of a rally: the engine's `Resolve` about 60 %, of which per-touch player snapshots 27 % and movement planning 23 %; replay payloads, court snapshots and recording another 35 %. Changes: snapshots are built once and shared instead of deep-copied three times (detailed matches about 25 % faster, same results); `MatchSimulation.record_detail = false` (background mode) skips snapshots, replay payloads and step text while playing identically, about 2.5x faster; `CompetitionRunner.prefetched()` / `parallel_round_robins` play a round robin's games on the `WorkerThreadPool`, with the same results as sequential (each game has its own seed). A full world's league season went from about 113 to about 26.5 hours on 2 threads (`tools/season/run_season.gd --detailed`). Then a per-rally cache of resolved role behaviours (`TeamMatchData.behaviour_cache`, on only while `RallyEngine.Resolve` runs; about 455 resolutions a rally were 61 % of a background match): a full match from 6.4 to 4.1 s in detail and from 2.6 to 1.5 s in background, same results. **Still to do:** a time budget per in-game day, background pre-simulation, profiling the movement planner and the engine itself, then P2b (native core) or M11 (fast sim). Second pass (2026-12-03): the test runner runs files in parallel worker processes, longest first by recorded times, with per-test workers for files that opt in (`PARALLEL_TESTS`); the slowest test files play background or short-format matches (`tests/framework/MatchFixtures.gd`) where they don't read detail; the suite went from 222 s to about 27 s on a 6-core, 12-thread machine. In the engine, profiled by wrapping every sim function in timers (a throwaway script, reverted after), three changes with identical seeded fingerprints: `TeamMatchData.build_phase_context` no longer computes a formation spot as a `get()` default for every player of every snapshot; `RoleResolver.setter_for` shares the per-rally behaviour cache (formation planning asked it about 50 times a rally); and court snapshots for the debug step view are shared rather than deep-copied. A rally went from 38.6 to 23.1 ms in detail and from 12.8 to 10.3 ms in background (`tools/perf/bench_match.gd`). What's left in background mode is spread out: the movement planner's dictionaries (about a third, to revisit with M12), role resolution (cached per rally; caching across rallies needs invalidation on rotation, substitution and tactic changes), and the condition tracker writing ratings before each rally. Tests: `tests/match/performance_test.gd`.)* Profile a full world season, set a time budget per in-game day, and run independent matches on the `WorkerThreadPool`, with background pre-simulation (section 8). Then consider moving the rally engine to a native extension (section 8).

- **P2b. Native sim core (exploratory).** Port the rally engine to Rust (gdext) or C++ (godot-cpp) behind the same interface. Validate it seed-for-seed against the GDScript version using the M10 harness.

- **P3. Balance passes.** Use the M10 harness at world scale and check that dynasties, upsets and talent flows look plausible.

- **P4. Remove legacy.** Archive (decision 23) whatever in `Scripts/` and `Scenes/` has been superseded, and promote `_newhierarchy/` to the top level.

- **P5. Calendar display (fun, late).** Show dates in local calendars, e.g. the Juche calendar for the DPRK.

- **P6. Temperament and sanctions (rules 16, 21).** *(Done for players, 2026-12-03. `simulation/rules/Sanctions.gd` is the pure model: the chance a court player loses their temper before a rally (5e-5 at temperament 0.5, scaling with temperament cubed, up to 5x under full score pressure and +40 % per point of a run against, capped at 6), what they did (minor misconduct, delay, rude, offensive, aggression; the severe ones likelier when hot-headed) and the FIVB scale: verbal warning then misconduct warning for the team's minor misconducts, penalty, expulsion, disqualification, with a repeat by the same member one step heavier than their last (21.4.2), and delay warning then delay penalties. `MatchSimulation._check_misconduct()` runs at each decision point after the commands, with its own generator (`sanction_rng`, seeded from the match's) so a seeded match plays the same rallies until someone blows up; `sanction_scale` scales it (tests force it). `impose_sanction()` records a `sanction` event (match events, timeline, text printer), gives a penalty's point and service to the opponents outside any rally (it can end a set or the match), and removes an expelled or disqualified player through M7d's chain (a disqualified player who was already expelled is moved to out-for-the-match). A substitution the queue rejects at the decision point is a delay (16.1.3); any other rejected request is let go once (15.11) and is a delay after that. Box score: `sanction_warnings`, `sanction_penalties`, `expulsions`, `disqualifications` per team (penalty points count as opponent errors), and a calibration row. 30 seeded full matches gave 7 sanctions: 4 verbal warnings, a delay warning, a penalty and a delay penalty. Coaches lose their temper too since E4 (`TeamStrategy.coach_temperament`, from the manager): recorded under the member key "coach", with points for penalties and nobody to take off. **Not done:** bench players' outbursts, suspensions for later matches (C2), and the stuffed-repeatedly trigger (runs and score pressure stand in). Tests: `tests/match/sanctions_test.gd`.)* Add a hidden `temperament` rating to athletes (reserve it in F4 so saves don't need migrating) and to managers (E4). Very occasionally, under pressure (M8's pressure model: a close late score, a long run against, being stuffed repeatedly), a player or coach blows up and the referee applies the FIVB scale:

  - *Minor misconduct* (21.1): a verbal warning, then a yellow card. Recorded, but no sanction.

  - *Rude conduct* (21.2.1): a penalty, which is a point and service to the opponent. A second rude conduct by the same team member in the match is an expulsion.

  - *Offensive conduct* (21.2.2): expulsion, out for the rest of the set. A second offensive conduct is a disqualification.

  - *Aggression* (21.2.3): disqualification, out for the rest of the match. A competition may add a suspension for later matches (C2).

  An expelled or disqualified player leaves through M7d's chain, which can leave the team incomplete. Delays (rule 16) belong here too: a team's first delay in a match is a delay warning, and every later one is a delay penalty (point and service). Delays come from temperament and from requests the ledger rejects as illegal (16.1.3). Sanctions are applied between rallies, and those given before or between sets count in the next set (16.2.4, 21.5). Each is a timeline event (R1) and a box-score line (M9). *Done:* a test forces each level and checks the point, the removal and the record; long seeded runs show cards rarely enough that each one is a talking point.

- **P7. Revisit simultaneous contacts (rule 9.1.2, late).** Until then, action resolution never produces one: team-mates never touch the ball at the same instant (M3c), and a ball contested above the net goes to one team. Decide whether joust and simultaneous team-mate contacts are worth modelling (decision 27).

- **P8. Watchable warm-up (polish).** The official warm-up (rule 7.2: 10 minutes at FIVB events, otherwise 6 or 10, from the F8 `RulesProfile`) plays with R5's warm-up animations. The player can watch all of it, and it ends at the allotted time; skipping, which most players will do, goes straight to the match.

**Suggested first ten sessions:** F1 → F2 → F3 → F7 → F4 → F6 → R1 → R1b → M1 → M2 (F1–F3 and F7 done; slot F9 in before M2). The timeline and text printer come early because they are how you (and agents) will see what the engine does during M2 and onwards. M10 calibration follows. Once the sim runs headless with tests, everything else gets cheaper and safer for agents.


## 5. Design decisions (answered 2026-11-29)

1. **The Vatican stays.** Every nation gets clubs and a national team, however unrealistic. Later, long-term societal factors will drive the number and average strength of youth players (W2, A5).

2. **Visuals are placeholders.** The single female model is a stand-in, and tidying the visuals is last on the list.

3. **Use real names** for nations and competitions for now.

4. **Simulate every match in detail.** Scale down (M11) only when profiling shows it's too slow. *(Revised 2026-12-02, see decision 39: profiling showed it, so only human managers' leagues are simulated in detail.)*

5. **Managers are entities** with tactical and strategic preferences. They can move between jobs or be sacked. Depending on game mode, a manager can run a club and a national team at once. The national job can be offered on performance, assigned automatically, or turned off (E4–E6, G1). This replaces the process flow's "separate coaches, maybe for the sequel".

6. **The replay is a timeline of key events** with every player's position and reaction: to a block, a substitution, even the fifth-set coin toss. A text printout comes first, then the 2D helper, then 3D (R1, R1b, R2, R5).

7. **Reuse the legacy 3D assets** in a new replay-only renderer.

8. **Men's and women's both exist.** Net height and other rules follow the game's gender setting (F8).

9. **Daily ticks**, coarsened only if performance requires it.

10. **In-match control is between rallies first.** An in-rally "arcade" input mode stays possible via the `DecisionProvider` seam (M7b), depending on user testing.

11. **Stay in GDScript for now.** No C\#. A native Rust/C++ sim core is something to explore later (P2b; see section 8).

12. **No beach volleyball.**

13. **Gender is chosen at new game**, one gender per save (F8, G1).

14. **The Antarctica bias in random team selection is a bug** (G0).

15. **Timeouts get a hidden effect drawn at random for each new game**, based on the research in section 8.4 (M7c).

16. **Youth/development teams are deferred to a later release.** They are not in the current scope. Youth intake (A4) still exists so the population renews; there's just no separate development squad to manage.

### Answered 2026-12-01: reusing legacy code (section 9)

17. **`Score` lives in the sim.** It moved from `Scenes/Score.gd` to `simulation/match/Score.gd` unchanged, with a rules test (`tests/match/score_test.gd`).

18. **Keep the legacy serve solver as a function.** `Maths.CalculateBallOverNetVelocity` is kept as `BallFlight.legacy_velocity_over_net()`, even though `velocity_through()` supersedes it. The legacy serve inaccuracy, `(100 − serve) / 25` metres of target spread, is a starting value only (see section 6).

19. **Blocking.** A **snick** is a block touch that changes the ball's flight imperceptibly: the kind a video challenge would query. It matters mainly when the ball then lands out, because the blockers touched it last and the attacking team wins the point. A **deflection** stays the name for a touch that changes the flight substantially (`AttemptResults.BLOCK_DEFLECTION`). The sim has no snick yet, and legacy's `SnickBlock` doesn't match this definition: it sends the ball off on a new random flight, which is really a deflection. Whether a hitter can go over the block matters a lot: both offence and defence weigh it (M3b).

20. **Setting.** The legacy dump was a random 1-in-30 roll with no strategy; M3 makes it a decision. Other `TeamSet.gd` rules are listed in section 9.3 for a choice of what to bring over (section 6). The legacy serve states stay as reference for the M7b `DecisionProvider` until R7.

21. **Athletes.** Copy `AthleteStats` fields into `AthleteData` as needed (F4). Don't port the position evaluations; they will be rebuilt more completely.

22. **Stats.** Use the new box score (M9); the legacy stats screens are layouts only. The one thing they had that the new one doesn't is a per-set breakdown.

23. **Archive, don't delete.** Retired legacy files go to the gitignored `_archive/` at their old paths (AGENTS.md). Section 9's **Delete** became **Archive**. Debug scenes still in use stay where they are.

24. **Finance and training scenes stay** until E3 and A2 start.

### Answered 2026-12-02: the FIVB rules 2025–2028

25. **Real time starts at the toss.** Outside the window from the server's toss to the end of the rally the game isn't real time: between-rally decisions wait for the player, and each rally's presentation starts at the toss. The one exception is an optional serve clock for a human serving (M7b).

26. **The referee is omniscient.** Every call is correct, so there is no video challenge, challenge referee or referee error. Snicks are still recorded (decision 19) for the stats and the replay.

27. **No simultaneous contacts for now.** Rule 9.1.2 is avoided by never resolving an action into one; P7 revisits it near the end.

28. **Temperament and sanctions come late** (P6), with delays bundled in. In-match injuries (A3b), forced removals and incomplete teams (M7d), every net fault (M6b), screening (M6c) and per-competition rules (F8, C2) are planned.

### Answered 2026-12-02: multiplayer (section 10)

29. **Three modes:** head-to-head matches, a shared career world, and async leagues. No hotseat.

30. **Strangers can play**, so the server owns the world and every result; clients only send commands and receive views (10.2).

31. **Hosting is both:** a community dedicated server anyone can run, and optionally an official server with a global ladder.

32. **Human against human is live**, with a decision clock between rallies and in-rally **coach shouts** that the opponent also hears. This is the use case for M7b's arcade seam (decision 10). Quicker speeds with fewer interjections are available (10.4).

33. **Head-to-head teams** come from a shared world, a career club on the server, or a points budget built from any world (including a squad uploaded from a saved game), with separate options to clear injuries and form. Results can count for a ranked ladder.

34. **The calendar advances by ready-up or by the league's admin.** No server clock.

35. **An absent manager is covered by AI** with their standing orders, then sacked after an absence the league sets.

36. **Clients run on desktop, web and mobile**, so the transport is WebSocket over TLS.

37. **Communication is preset phrases;** free text only where a server's admin turns it on.

38. **Build late, keep the seams now** (10.3).

39. **Only the human managers' leagues are simulated in detail** (2026-12-02). Every match in a league that has a human manager's club, and every match a human manager's club plays (cups), uses MatchSimulation; everything else uses the quick model (M11). Profiling: a detailed match is about 1.5 s in background mode, so a full world's season in detail would take about 26 hours; under this policy it takes about 6.5 minutes (`SeasonRunner.policy_play`).

### Answered 2026-12-03: setting rules for M3 (section 9.3)

40. **Setting rules from `TeamSet.gd`.**
    - (a) *Setter reach* stays, but how much responsibility the setter takes is the manager's setting: from setting only balls they reach comfortably up to chasing balls they must dive for. A team-strategy value, open to in-match tactic changes like the others.
    - (b) *Fallback chain* is the manager's to specify: who takes the second ball when the setter can't, in what order. Default order: the libero (in by default), then the nearest player who can standing-set, then anyone who can play it, then a free ball over.
    - (c) *Libero in the front zone:* model the real rule (rule 19.3.1.4: an attack completed above the net off a libero's overhand finger set from the front zone is a fault), not the legacy ban on the libero setting there. Hitters' awareness of it is M6d.
    - (d) *Bad sets:* for now, a random error in speed and in 3D direction that grows with how bad the set is. Note for later: it may be better to roll for the *type* of bad set (tight over the net, tight own side, short, long, low…) and then model its flight.
    - (e) *Hitter reaction to a bad set:* keep as listed.
    - (f) is already in M3b; (g) the dump becomes a decision (decision 20).
    - Attack-type frequencies (spike, controlled spike, tip, tooling, recycling) are left to calibration (M10b), not set now.

## 6. Still open

The 2026-12-01 questions about legacy code are answered in section 5 (decisions 17–24). Two follow-ups remain, plus later questions.

1. **Legacy serve inaccuracy is a margin, not scatter.** *(Answered 2026-12-03: an angle. M2c's angular scatter stays, and the legacy margin isn't brought in; how wide the angle is gets tuned in M10b.)* In `AthleteHumanServeState`, `(100 − serve) / 25` metres is drawn as a circle around the target and keeps randomly chosen targets that far inside the lines. The legacy serve has no scatter at all. M2c landed with angular scatter: at serve 50, moderate float, about 0.4 m sideways over 16 m. Options were: (a) use the legacy number as the line margin when `TeamServeStrategy` picks a target, and leave M2c's scatter as it is; (b) widen M2c's scatter to about 2 m at serve 50, which would make serve faults much more common; (c) neither. Nothing changes for now; revisit with M10b calibration.

2. **Which `TeamSet.gd` rules come into M3?** *(Answered 2026-12-03; see decision 40 in section 5. M3 is unblocked.)*

3. **Rename `AthleteData`'s copied fields to snake_case?** *(Answered 2026-12-03: yes, now, and elsewhere. Done: every camelCase field the sim copied from legacy classes (`AthleteData`, `TeamData`, `TeamStrategy`, `TeamLineupWeightProfile`, `SimulationWorldState`) is snake_case, as are `TeamData.populate`, `RallyEngine.resolve` and `SimulationWorldState.load_text`; the legacy scenes that share these objects were renamed with them.)*

4. **How to cut the world to a tenth?** *(Raised and answered 2026-12-03: (b), smaller leagues for smaller nations; the user is happy for many small nations to have only two clubs. Done: `TalentPoolModel.MIN_SIZE` is 30 (two squads of 14 and two spare) and `WorldGenerationSettings.min_teams_per_tier` is 2, so the default world (scale 0.1) is about 8,600 athletes and 560 clubs, 162 nations with a two-club league, generated in about 4 s.)*

5. **The international cycle (C5).** *(Raised 2026-12-03; answered the same day: follow real-world data. Done; see C5.)* The GDD gives qualification rules but not every year, size or format. For now: the World Championship every two years in odd years (FIVB's pattern from 2025), continental championships every two years in even years (the GDD's "continental champions from 2 years before" an Olympics needs them in Olympic years minus two), the VNL with 16 teams playing one round robin and a top-eight knockout (the real VNL plays twelve matches each in three weekly pools, out of 18 teams), continental championships of up to 24 teams in pools of four, and hosts drawn from the best-ranked 40 %. Which of these should change, and in which order should the multi-sport games come in?

## 7. Where the design documents landed

| Document item | Chunk |
| - | - |
| Main menu, one-off game, tournament mode, settings and autosave | G0, P1 |
| New career, budget, home screen, transfers, naturalisation | G1, G2, E2, E3 |
| Calendar, list of matches, injury duration display | C1, G2, A3 |
| Training, play designer, familiarity, setter–hitter connection | A2, A2b |
| Sponsors, gate takings, stadium, staff | E3 |
| Simulation flags, threading, avoiding big central lists | C1, P2 (section 8) |
| Olympics, Worlds, continentals, VNL, multi-sport games, Asian Club | C2, C4, C5 |
| Funding gimmick and easter eggs | W4b |
| Bugs list (legacy 3D) | R5 acceptance checks; the team-picker bug in G1 |
| Process flow: roles definition | M5 (already reflected in `PlayerRoleDefinition`) |
| Process flow: world creation, season plan, national teams | W2–W5, E1, E5 |
| Process flow: rally outcome sets, threat model, attack types | M2b, M3, M3b, M3c |
| Process flow: point-break / set / match reviews | M7, M7c, E5 |
| Development team ("future editions") | Deferred to a later release |
| Process flow: JumpDecayModel fatigue | M8 |
| Process flow: form sine waves, acute vs ongoing injuries | A3 |
| Process flow: remove `_phase_trajectory`, `_choose_player_by_skill` | M1b |


## 8. Technical advice

### 8.1 Background simulation thread

Yes, a thread can keep simulating while the player clicks around. Determinism makes it safe, as long as the design follows three rules:

1. **Match-local seeds.** Seed each match from `hash(world_seed, match_id)`, not from a shared RNG. The result is then the same whether the match is simulated now, later, or on another thread.

2. **Snapshot in, result out.** A worker gets a frozen copy of its inputs (both squads with their condition, tactics and rules) and returns a `MatchResult` + `MatchTimeline`. Only the main thread applies results to the world, in a fixed order (by date, then match ID). Godot `Resource`/`RefCounted` objects are not safe to mutate from two threads, so workers must never write to shared world objects.

3. **Know what is "frozen".** A fixture can be pre-simulated only once nothing the player can still do could change its inputs. A conservative rule is: pre-simulate fixtures that don't involve the player's teams, up to the next point where the player could affect them (transfer deadlines, national call-ups). Results are only *revealed* when the calendar reaches their day. If the player does something that touches a pre-simulated match's inputs, throw that result away and re-simulate. With fixed seeds, results that don't depend on the change come out identical anyway.

Two other points:

- **Day-to-day dependency.** A team's match on day D depends on fatigue and injuries from its match on day D-n. Pre-simulation therefore runs as a pipeline per team rather than all at once.

- **Within a day,** independent matches are parallel by nature, so use `WorkerThreadPool.add_group_task`. GDScript threading works, but each GDScript thread is still interpreted. A native core (8.2) multiplies the gain.

This matches the GDD's idea of doing the work "in the background while the player isn't spamming the simulate button", but it doesn't need locking. Results are simply applied when the calendar catches up.

### 8.2 GDScript vs C\#, C++ or Rust

|  | Speed vs GDScript (tight numeric loops) | Pros | Cons |
| - | - | - | - |
| **GDScript** (now) | 1× | Fastest iteration, no build step, all agents and docs know it | Interpreted, slow numeric loops; threads help but each is still slow |
| **C\#** | Often around 5–20× | Mature tooling, unit tests outside the engine, easy threading, value-type structs | Separate .NET build of Godot; web export support historically lagging; GC pauses; mixing GDScript and C\# adds friction. You've ruled it out, and I agree it's the weakest of the three for this project. |
| **C++ (godot-cpp GDExtension)** | Often 10–100× | Maximum speed, first-party bindings, same API as the engine | Manual memory safety, a crash takes down the editor, slower builds and iteration, build per export platform |
| **Rust (godot-rust `gdext`)** | Similar to C++ | Memory safety, `cargo test` without Godot, easy data parallelism (`rayon`), strong fit for a pure deterministic core | Bindings not yet 1.0 (API changes), learning curve, the borrow checker resists object-graph models, build per export platform |


The speed figures are rough orders of magnitude for numeric code. Measure your own loop with the M10 harness before deciding.

**Recommendation:** stay in GDScript, but write the simulation so a port is mechanical when you decide:

- Use plain data with integer IDs instead of object references (this is also what P1 save/load needs).

- Keep the boundary narrow: `simulate_match(inputs, seed) -> (result, timeline)`.

- Avoid engine types inside the core other than `Vector3` and the RNG.

If you go native, I'd pick **Rust** for a standalone `volley_sim` crate with a thin `gdext` binding. The simulation is exactly the kind of pure, testable, parallel core where Rust's safety and `cargo test` pay off, and the GDScript version becomes the reference implementation. Port only the hot loop (the rally engine, possibly athlete generation), not the management layer. Godot's `RandomNumberGenerator` is based on PCG32. If the Rust side reimplements the same generator and float conversion, the two versions should give identical results for the same seed, which makes validating the port exact rather than statistical. Verify that early.

### 8.3 Removing the zips and saves

I measured what they cost. In git history `save_test.tres` and the six zips take only **about** **0.3 MB** of the 290 MB `.git` folder (the 34 MB save compresses very well). Almost all of the repo size is `Models/` (the biggest are `Models/new…` at about 66 MB, `default` about 45 MB and `floor.material` about 45 MB). So:

1. **Stop tracking them (recommended, safe, no history rewrite).** This keeps the local files.

```
git rm --cached save_test.tres Scenes.zip Scripts.zip _newhierarchy.zip _newhierarchy26.02.2026.zip _newhierarchy15.04.2026.zip _newhierarchy11.09.2026.zip
```

`*.zip` is already in your working-copy `.gitignore`, and `save_test.tres` already was. Then commit. Move the files themselves out of the project (e.g. `~/backups/FreeVolleyball/`) or delete them. Git history already holds the code they snapshot. Point saves at `user://` so new ones never land in the repo.

2. **Purging them from history isn't worth it.** It would save about 0.3 MB, but it rewrites every commit hash and needs a force-push to GitHub. If you ever want to shrink the repo, the target is `Models/`, using `git filter-repo` (not installed here) or moving the models to Git LFS. Treat that as a separate, deliberate step with a backup clone first.

### 8.4 Timeouts: what the research says, and a model

**The research**

- **Lebedew & Raymond, Polish PlusLiga 2015/16** (143 of 181 matches). Sideout averaged **0.50** over the four points before a timeout and **0.67** after it. But comparable runs *without* a timeout recovered just as much. Timeouts and no timeouts were "equally effective" in the short term, with only a slight, non-significant upward tendency. Lebedew stresses that this is one league and one season, observational data (a coin-toss experiment would be needed for cause and effect), and that "no significant effect" means weak or patchy, not proven zero.

- **Lebedew, German men's league (2012):** a sideout was about **0.4 % more likely** after a timeout than at any other time, which he reads as essentially no effect. Data came from scoresheets, so how points were won isn't known.

- **Raymond, A. Lebedew & Le, beach volleyball** (1,300 matches, more than 3,700 timeouts): sideout after a timeout was no different from baseline overall. **Below World Tour level** there was evidence of an increase, particularly after losing two points.

- **Huynh et al. 2025, NCAA D-I women** (2,529 timeouts): sideout after timeouts was similar to typical play. It was higher when the timeout came **early in a run** and with the score **within 3 points**.

- **Fernández-Echeverría et al. 2019, Spanish U-14/U-16** (232 timeouts): timeouts called after **≤ 2 lost rallies** at a **2–3 point** margin "worked" most often (model-predicted 80.5 %). This compares timeouts only with each other, with no no-timeout baseline, so it says *when* timeouts look best, not whether they help.

- **Other analyses conflict.** Some NCAA blog analyses (Trinsey; evollve) found neutral or even negative effects.

**Reading it:** at elite level the true effect is near zero. Any effect that exists is small, depends on conditions (early in a run, close score) and is larger at lower levels. The apparent success of timeouts comes largely from **regression to the mean**: coaches call them after an unusual run, and sideout returns to normal anyway.

**A model for the game (M7c).** The numbers below are design choices, not research results.

1. **The sim reproduces the illusion for free.** A team that just lost three points will usually side out next time anyway, so coaches and players will feel timeouts work even when the drawn effect is zero. That's the behaviour the research describes.

2. **Draw a hidden `timeout_effect` at new game**, e.g. from a normal distribution with mean about +0.5 percentage points of sideout and sd about 1.5 pp, clamped to −3…+5 pp. It is sometimes slightly negative and usually negligible. Store it in the save. Never show it to the player, though a stats-savvy assistant coach could hint at it.

3. **Apply it only to the next rally, scaled by conditions.**

   - Full strength when the run is ≤ 2–3 points and the margin is ≤ 3.

   - Fading to about 0 for long runs or blowouts.

   - Multiplied by a **level factor** (about 1× elite, rising to about 2–3× in amateur or youth competitions).

4. **Add small real side-effects that aren't psychological**, applied whatever the draw: a little fatigue recovery, and the chance to submit tactic changes (M7). These are mechanisms the research didn't measure.

5. **Give managers beliefs.** Each AI manager has a "timeout faith" trait (E4) that drives *when* they call timeouts, independent of the true effect. The calling patterns found in the research make good defaults: mostly at −2 to −4, more often late in the set, rarely by the serving team.

Sources: [The Truth About Timeouts](https://marklebedew.com/2016/07/07/3496) · [Timeout Studies – Loose Ends](https://marklebedew.com/2016/07/21/timeout-studies-loose-ends/) · [Timing Timeouts](https://marklebedew.com/2013/12/01/timing-timeouts) · [Timeouts In Beach Volleyball](https://marklebedew.com/2019/11/05/timeouts-in-beach-volleyball/) · [Huynh et al. 2025](https://openresearch-repository.anu.edu.au/entities/publication/1d92088a-d838-46b8-9f5d-a34310604d66) · [Fernández-Echeverría et al. 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6844263) · [Gold Medal Squared on Trinsey](https://goldmedalsquared.com/post/when-do-volleyball-timeouts-work-best) · [evollve (NCAA)](https://evollve.substack.com/p/dont-just-do-something-stand-there)

## 9. Legacy code inventory

Written 2026-12-01 from the function headers, comments and the parts of each file the roadmap needed (not every line of the 11.6k). Line counts are for each file. Chunk IDs show who owns the decision. Open decisions are in section 6.

Decision key: **Port** (rewrite the logic in `_newhierarchy`, then archive the legacy file), **Reference** (read for rules and numbers, write fresh code), **Keep** (reuse as presentation or assets when the R-chunks start), **Replace** (superseded by a named chunk; archive it when that chunk lands), **Archive** (dead, debug or stub: move it to `_archive/` now, see AGENTS.md), **Done** (already handled). Nothing is deleted outright (decision 23).

### 9.1 Serve, flight and blocking (M2b, M2c)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/Maths.gd` (autoload) | 293 | Parabola solvers: `FindParabolaForGivenSpeed`, `CalculateBallOverNetVelocity`, `FindNetPass`, `FindWellBehavedParabola`, `FindDownwardsParabola`, `BallMaxHeight`, `TimeTillBallAtPosition` | **Done** for the over-net solver: kept as `BallFlight.legacy_velocity_over_net()` (decision 18). `SetAttempt` carries its own ports of the set parabolas. Archive when the 3D scene goes (R7) | M2c, R7 |
| `Scripts/MatchScene/Ball.gd` | 137 | `Serve()` applies an impulse; `MAX_SERVE_SPEED = 140`; topspin as a gravity scale | Reference (the speed cap and topspin idea); the rest is Replace | M2c |
| `Scripts/MatchScene/BlockResolver.gd` | 219 | Kill, reflect, touch, snick and net-fault outcomes; roll-off between blockers by reach height; attack roll against block roll | Reference. Legacy `SnickBlock` is a substantial redirect, so it maps to `deflection`; a real snick is new (decision 19). The reach test feeds the over-the-block weighing in M3b | M3, M3b |
| `Scripts/State/Team/TeamDefend.gd` | 212 | Blocking shapes: triple left and right, double, triple pipe; reacts to the set and to an opposite pass | Reference | M3b, M5 |
| `Scripts/State/Athlete/AthleteBlockState.gd` | 161 | Block commitment | Replace | M3b |
| `Scripts/ServingMachine.gd`, `Scenes/ServingMachine.tscn` | 40 | Practice ball launcher | Archive | R7 |

### 9.2 Serve choice, first contact and defence (M2c, M2d, M7b)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/State/Athlete/AthleteComputer/AthleteComputerServeState.gd` | 265 | AI serve: type and target | Reference | M2c, M7b |
| `Scripts/State/Athlete/AthleteHuman/AthleteHumanServeState.gd` | 389 | Human serve: type (under-arm, jump, float), aggression and target marker; inaccuracy `(100 − serve) / 25` | Reference. The inaccuracy is a line margin, not scatter (section 6); the rest is an example `DecisionProvider` (decision 20) | M2c, M7b |
| `Scenes/ServeUI.gd` (its scene is `Scenes/MatchScene/MatchUI/ServeUI.tscn`) | 120 | Serve type and aggression buttons; repeat last serve | Keep for the human provider | R6 |
| `Scripts/State/Athlete/AthletePassState.gd` | 275 | First contact: pass to target | Reference | M2d |
| `Scripts/State/Athlete/AthleteDefendState.gd`, `AthleteCoverState.gd`, `AthleteFreeBallState.gd`, `AthleteTransitionState.gd`, `AthleteChillState.gd` | 26, 29, 18, 31, 25 | Defence, cover, free-ball, transition and idle states | Replace | M2d, M3 |
| `Scripts/State/Team/TeamReceive.gd`, `TeamPreReceive.gd`, `TeamPreService.gd`, `TeamServe.gd`, `TeamSpike.gd`, `TeamMiddleBlock.gd`, `TeamCelebrate.gd` | 69, 41, 59, 15, 133, 9, 9 | Team-level phase states | Replace | R7 |
| `Scripts/State/TeamState.gd`, `AthleteState.gd`, `State.gd`, `StateMachine.gd` | 15, 12, 10, 30 | State machine base classes | Replace | R7 |

### 9.3 Attack and set (M2b, M3, M3b)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/State/Athlete/AthleteSpikeState.gd` | 1182 | Attack choice: `ChooseSpikingStrategy`, `ReadBlock`, `ReadDefence`, permissible angles, landing check | Reference: the largest attack-decision code, source of attack types (M3's list is the first set) and of perception for M3b | M3, M3b |
| `Scripts/State/Athlete/AthleteSetState.gd` | 167 | Setter's jump or standing set | Reference | M2b, M3 |
| `Scripts/State/Team/TeamSet.gd` | 835 | Setter choice, dumps, bad-set scrambles, out-of-system setter search | Reference: rules (a) to (g) below | M3 |
| `Scripts/MatchScene/Set.gd` | 17 | Set request: target and height | Archive with the 3D scene (`_newhierarchy` has no `Set.new`) | R7 |

Setting rules in `TeamSet.gd`, for decision 20 and section 6:

- (a) *Setter reach.* The designated setter sets only if they can get to the ball on their own side at jump-set height, or else standing-set height, in time (`AthleteCanJumpSet`, `AthleteCanStandingSet`). `SetAttempt` already has a reaction time and a lateness cost.
- (b) *Fallback chain.* If the setter can't: the libero (when the plan says so), then the nearest player who can standing-set (legacy has a TODO for a nominated reserve setter), then anyone who can play the second ball, otherwise a free ball over.
- (c) *Libero in the front zone.* Legacy stops the libero standing-setting inside the 3 m line. That simplifies the real rule (an attack above the net off a libero's front-zone finger set is a fault), which belongs in M6.
- (d) *Kinds of bad set.* Tight over the net (the opponents can block or attack it), tight on the own side, and an ordinary bad set. Errors come in direction, height and speed, and short is the commonest. `SetAttempt` has the first two; the short bias is new.
- (e) *Hitter reaction to a bad set.* The planned hitter re-checks whether they can still reach it (reaction, run-up and jump time). If not, another hitter takes it, or else someone rolls or pushes it over, or it goes over as a free ball. Legacy stubs the roll (`AthleteCanStandingRollBadSet` returns false).
- (f) *Choosing the hitter* (comments only): quick threat and block commitment, match-ups, predictability, whether the hitter can get back to the run-up, and a set speed of 10–11 m/s at most. This is already in M3b.
- (g) *Dump:* front-row setter, pass within 2 m of the net, a 1-in-30 roll, a random target in the opponents' front court, difficulty up to the setter's `dump` rating. Reworked as a decision (decision 20).

### 9.4 Team, rotation and libero (M5, M6, M7)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/TeamNode.gd` | 793 | Rotation, libero change, auto lineup, transition positions, block attempt | Reference for M6; Replace as a node (R7) | M6 |
| `Scripts/MatchScene/PseudoTeam.gd` | 131 | A UI helper: copies a `TeamNode` so the block, libero and receive option panels can preview a future rotation without changing the match. Superseded by `RolePreviewResolver`. Its one rule, that the libero replaces the back-row middle and comes off before rotating to the front, belongs in M6 | Archive with those panels | M6, R6 |
| `Scripts/MatchScene/MatchManager.gd` | 396 | Match and set flow, point and set events, fifth-set swap | Replace. The 8-point side swap already lives in `RallyState` | R7 |
| `Scenes/MatchScene/MatchUI/TeamLineUpsUI.gd`, `TeamSubstitutionUI.gd`, `LiberoOptionsPanel.gd`, `LiberoOptionsNameCard.gd` | 212, 200, 258, 20 | Captain, libero and substitution UI and their rules | Keep the UI for R6; move the rules into `TeamSetLedger` | M6, R6 |
| `Scripts/SubstitutionInfo.gd`, `Scripts/Stats/AthleteMatchPassingStats.gd` | 6, 11 | Empty resources | Archive (M9 has `PlayerMatchStats`) | now |

### 9.5 Score, logging and the current dependency

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scenes/Score.gd` | 85 | Set and match score, fifth set, winner, `serialise` | **Done**: moved to `simulation/match/Score.gd` with a rules test (decision 17) | — |
| `Scenes/MatchScene/MatchUI/Console.gd`, `ConsoleLine.gd` (+ `Console.tscn`) | 31, 12 | Autoload log panel used by most legacy scripts | Replace. The sim logs through `SimulationEventLog`; the panel comes back as a presentation view | R6 |
| `Scripts/World/Enums.gd` (autoload) | 47 | Legacy enums | Archive once the legacy UI moves to `SimEnums` (follows F5) | F5 follow-up |
| `Scripts/GlobalVariables.gd` | 4 | Stub, not an autoload | Archive | now |

### 9.6 Athletes and world data (F4, W1, C1, C2, C6, P1)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/World/AthleteStats.gd` | 139 | The legacy athlete; since F4 a subclass of `AthleteData` holding legacy-only fields, position evaluations and `SkillTotal` | Done in F4 (decision 21: evaluations not ported); archive with the legacy scenes (R7/P4) | F4 |
| `Scripts/World/PlayerChoiceState.gd` | 43 | UI selection of nation, club and team; random pick (continent, then nation) | Replace. The uniform continent-then-nation pick (lines 36–38) is the Antarctica bias | G0, G1 |
| `Scripts/World/NewMatchData.gd` | 73 | Random match setup: gender, home side, serving side | Replace | G0 |
| `Scripts/World/GameWorld.gd` | 276 | World container. `LoadText` and `split` parse `nationsAndPop.txt`; `SimulateDay` collects fixtures; `CreateYearlyTournaments` only prints; `UpdateWorldRankings` sorts | Port the text loader into W1; Replace the rest | W1, C1, C6 |
| `Scripts/World/Nation.gd`, `Scripts/World/Continent.gd` | 39, 9 | Nation and continent resources | Replace | W1 |
| `Scripts/World/NationalTeam.gd` | 17 | Extends the new `TeamData` with `SelectNationalTeam` | Replace | W5 |
| `Scripts/Tournament.gd` | 91 | Round robin with a bye, home teams, past winners, ranking seeding | Reference for the round-robin logic; Replace the resource type | C2 |
| `Scripts/ScheduledMatch.gd` | 21 | Scheduled match resource | Replace | C1 |
| `Scripts/SavedCareer.gd` | 27 | Saves a `GameWorld` resource to `user://save_test.tres` | Replace with an ID-based, versioned format | P1 |
| `Scripts/Logs/MatchLog.gd` | 3 | Empty resource | Archive | now |

### 9.7 Menus, career and calendar UI

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scenes/MainMenu.gd` (+ `.tscn`) | 63 | Main menu: new game, career, quick and custom match, load | Replace | G0 |
| `Scenes/CareerStartScene.gd` (+ `.tscn`) | 62 | Career start; uses `Tournament` and `ScheduledMatch` | Replace | G1 |
| `Scenes/TeamPicker.gd` (+ `.tscn`) | 58 | Team picker and `probabilities()` for random choice | Reference for weighting by nation; Replace | G0 |
| `Scenes/ManagementScene/ManagementScene.gd` (+ `.tscn`) | 61 | Next match and next day buttons, `SimulateDay`, date formatting | Replace | G2 |
| `Scenes/ManagementScene/CalendarScene/` (`CalendarScene.gd`, `SeasonOverviewBackground.gd`, `WeekLine.gd`, `MonthLine.tscn`, `TournamentDisplayRect.tscn`) | 19, 116, 5 | Season overview and week-line calendar | Reference for layout; Replace | C1, G2 |
| `Scenes/ManagementScene/Conventional Calendar Scene/calendarStandardUI.gd` (+ `CalendarStandard.tscn`) | 108 | Standard calendar screen | Reference | C1 |
| `Scenes/ManagementScene/FinanceScene.tscn`, `TrainingScene.tscn` | scenes only | Finance and training screens with no scripts | Keep until E3 and A2 start (decision 24) | E3, A2 |
| `Scenes/ManagementScene/Roles/SystemEditor.gd`, `SystemCourtView.gd` (+ `PlayerRoleEditor.tscn`, `SystemEditor.tscn`) | 527, 15 | System and role editor. Already loads `TeamSystem`, `SystemLibrary`, `SystemValidator` and `PlayerRoleDefinition` from `_newhierarchy` | Keep and extend; the only legacy UI running on new code | G4 |

### 9.8 Match UI (R6, G5, M9)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scenes/MatchScene/MatchUI/PreMatchUI.gd` (+ `.tscn`) | 243 | Pre-match flow: intro, lineups, substitution, start options | Keep for G5 | G5 |
| `Scenes/MatchScene/MatchUI/TeamChoice.gd` | 195 | Team choice | Replace | G1 |
| `Scenes/MatchScene/MatchUI/PostMatchUI.gd`, `MatchStatistics.gd`, `PlayerStatsTable.gd`, `PlayerStatsRow.gd`, `PlayerStatsViewer.gd`, `StatsTable.gd`, `PassingStatsRow.gd` | 34, 75, 149, 50, 12, 7, 46 | Stats screens. Only passing is implemented: perfect, good, poor and error per set, a rating of (3·perfect + 2·good + poor) / attempts, and a filter by set. The serve, set, attack and block tabs are empty. `PlayerStatsTable` lists ratings, not match stats | Use the new box score (decision 22); keep the layouts. Gap: per-set lines | G5, M9 |
| `Scenes/MatchScene/MatchUI/TeamTacticsUI.gd`, `ServeOptionsUI.gd`, `ReceiveOptionsUI.gd`, `BlockOptionsUI.gd`, `BlockingIndividualUI.gd` | 82, 33, 183, 72, 73 | Tactic editors for serve, receive, set, attack and block | Keep for R6 and G4; each edit becomes a `MatchCommand` (M7) | R6, G4 |
| `Scenes/MatchScene/MatchUI/MatchUI.gd`, `NameCard.gd`, `OnCourtPlayerUI.gd`, `TirednessBar.gd`, `CourtRepresentationUI.gd`, `ReceiverRepresentationUI.gd`, `TeamInfoUI.gd`, `Scenes/ScoreUI.gd` | 33, 90, 24, 17, 38, 36, 51, 111 | On-court and bench cards, freshness bar, 2D court and scoreboard | Keep; `CourtRepresentationUI` is a reference for R2 | R2, R6, M8 |
| `Scenes/MatchScene/MatchUI/DodgyTossUI.gd` | 160 | Coin toss and the serve, receive and side choices | Keep; the toss becomes a timeline event (R1) | R1, R6 |
| `Scenes/MatchScene/FrameStepper.gd`, `MatchUI/AthleteTacticsPickerUI.gd` (empty), `MatchUI/InteractWithOnCourtPlayerButton.gd`, `Scenes/sillydebug.gd`, `Scripts/AthleteDebugTextHolder.gd` | 36, 1, 6, 13, 28 | Debug and helper scripts | Archive | now |

### 9.9 3D match and presentation (R4, R5)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/MatchScene/Athlete.gd` | 303 | Athlete node: movement, dig platform, jump timing, transitions | Replace as a node; keep the model and animation hooks | R5 |
| `Scripts/MatchScene/CameraController.gd` | 245 | Camera rig (third-party; keep the name) | Keep | R4 |
| `Scripts/MatchScene/camera_control_gui.gd`, `fps_counter.gd` | 302, 27 | Camera GUI and FPS label (third-party) | Keep if R4 uses them; otherwise Archive | R4 |
| `Scripts/IKTarget.gd` | 7 | IK target stub, unused | Archive (section 11 uses `ModifierBoneTarget3D` and markers) | V1 |
| `Scenes/MatchScene/*.tscn` (`MatchScene`, `Match Root`, `default stadium`, `net`, `ball`, `ballModel`, `Athlete/`, the match-UI scenes) | scenes | 3D match scene and assets | Keep the assets; Replace the scene shell | R4, R5 |

### 9.10 Test and experiment scenes (no chunk)

**Archived** on 2026-12-01 (decision 23): `Scenes/Lads.tscn`, `Scenes/makehumanTest.tscn` with `Scripts/makehumanTest.gd`, `Scenes/woman giving finger.tscn` (used only by `Lads`), and `Scenes/Fatness test.tscn` with `Scripts/Fatness test.gd`.

**Still in use, so they stay:** `Scenes/debugCube.tscn`, `debugCylinder.tscn` and `debugSphere.tscn` are debug markers in `Scenes/MatchScene/MatchScene.tscn`, and `Scenes/new new woman import.tscn` (with `.gd`) is the athlete model in `Scenes/MatchScene/Athlete/Athlete.tscn`. Archive the markers with the scene shell (R4). The model is a placeholder asset (decision 2).



## 10. Multiplayer

Planned 2026-12-02 from a question-and-answer session (decisions 29–38). Multiplayer is built **late**, after Phase 7 and the save/performance work in Phase 8, but the seams in 10.3 apply **now**, to the chunks they name, so nothing built in the meantime blocks it.

### 10.1 What multiplayer means here

Three modes, in build order:

1. **Head-to-head match.** Two managers play one match against each other, online. Teams come from a shared world (clubs or nations), a manager's career club on that server, or a **custom team built on a points budget** from any world (the default world, the server's world, or a squad uploaded from either player's saved game). Before the match the two sides can agree to **clear injuries** and, separately, to **clear form**, to even things up. Matches can count towards a **ranked ladder**.

2. **Shared career world.** Several managers each take a job (club or national team) in one world, like a Football Manager network game. Every other job is held by an AI manager (E4). Human clubs meet in the same leagues and cups.

3. **Async league.** The same shared world, played over days or weeks. Managers log in when they like and leave orders. The world advances when the league's admin says so (10.5).

Players can be **strangers** (public servers), so the design assumes any client may be modified. Clients run on **desktop, web and mobile**.

Not planned: hotseat (several people on one computer), a server clock that advances the world on a timer, and free-text chat on public servers.

### 10.2 Architecture: the server owns everything

```
 client (desktop / web / mobile)            server (headless Godot build)
 ┌────────────────────────────┐  commands   ┌──────────────────────────────────────────┐
 │ UI · replay player (R2–R5) │ ──────────▶ │ validate ▶ command journal ▶ simulation  │
 │ holds only its own view    │ ◀────────── │ per-manager views, fog of war filtered   │
 └────────────────────────────┘  views and  └──────────────────────────────────────────┘
                                 timelines
```

- **The server is a headless export of this same project.** It runs the simulation exactly as single player does. One server process hosts several *rooms*: head-to-head matches and career worlds.

- **Clients are thin.** They send commands (M7's `MatchCommand` and its world-level equivalents) and receive *views*: the slice of the world their manager is allowed to see, plus match timelines (R1) streamed event by event. A client never simulates anything that decides an outcome. This is the "graphics only read records" rule (section 2) stretched across a network.

- **Why not lockstep?** Lockstep is the classic approach for deterministic games: every machine runs the same simulation and only commands are exchanged, which saves bandwidth and server load. It is the wrong fit here for three reasons. (a) Every client would hold the whole world, including the opponent's hidden data (scouted attributes, standing orders, the hidden timeout effect), and the code is GPL, so a modified client could simply read it. (b) Strangers need a referee that no player controls. (c) Determinism across machines isn't guaranteed: browser (WebAssembly), ARM phones and x86 desktops can differ in the last bit of `sin`, `exp` or `pow`, and one bit is enough to make two worlds drift apart. Determinism still pays off on the server, where one machine replays its own command journal (below).

- **Command journal.** The server records every accepted command with its *logical position* (date, match ID, set, rally, decision index), never the wall-clock time it arrived. A world is its last save plus its journal: replaying the journal from the save must give the identical world (F6's determinism, extended). This gives crash recovery, audits of disputed results, and bug reports that reproduce exactly.

- **Transport: WebSocket over TLS (`wss://`) everywhere.** Browsers can't open raw UDP connections, so one WebSocket server serves desktop, web and mobile alike. A manager game sends little data (a rally's timeline is a few kilobytes) and doesn't need UDP's low latency. Use Godot's `WebSocketPeer` with our own small, versioned message protocol rather than Godot's high-level RPCs, which are tied to node paths in the scene tree (against sim rule 1) and expose more surface than a public server should. Decode with `JSON` or with `bytes_to_var` *without* objects (never `allow_objects = true`), cap message sizes and rate-limit each connection.

- **Hosting: both.** Anyone can run a **community dedicated server** (one download, one command). Optionally an **official server** run by the project adds accounts and a global ranked ladder. Community servers can register with an optional public server list; players can also join by address or invite code. Each server's admin is trusted for that server's rooms. A server needs a TLS certificate for web clients (Let's Encrypt or a reverse proxy); the server guide (N13) covers this.

- **Versions.** Client and server compare protocol and timeline (R1) versions in the handshake and refuse to pair if they differ.

### 10.3 Seams to keep now

Each rule names the chunk it attaches to. They cost little now and are expensive to retrofit.

1. **Every human input is a serialisable command.** Already true for `MatchCommand` (athlete keys, not objects). Keep it true for everything Phase 7's UI does to the world (training plans, transfer offers, tactics, lineups, contract talks): the UI builds a command, the sim validates it and returns a reason string when it refuses, then applies it. UI code never writes to world objects directly. Add `to_dict()`/`from_dict()` and a round-trip test as each command type appears. Free-text fields such as `MatchCommand.reason` are for logs only and never reach another player. *(M7, Phase 7 G-chunks, E1, E2.)*

2. **No singleton "the player".** There's no global "the human's team" (the legacy `PlayerChoiceState` pattern). The world holds managers (E4), each flagged human or AI with an owner ID, and any number can be human. *(E4, G1, G2.)*

3. **The rally engine can stop and resume at a decision point.** When M7b routes in-rally choices through `DecisionProvider`, the engine shouldn't assume a provider answers immediately. Let a provider return "pending" so the engine can save its place and continue when the answer arrives (`advance_to_next_decision()`), instead of blocking inside a loop. Live shouts (N5) and the human arcade provider both depend on this; a server can't block one room while it waits for a player. *(M7b.)*

4. **Inputs have a logical position, not a time.** Commands carry (date, match, set, rally, decision index), and the RNG never draws differently because of when something arrived, only because of what arrived and at which logical position. *(M7, M7b, C1.)*

5. **Hidden information is marked as hidden.** Scouting fog (G3), other managers' standing orders and tactics, the hidden timeout effect (M7c) and AI intentions must be identifiable in the data, so a per-manager view can leave them out. *(G3, M7c, E4, E5.)*

6. **The replay player accepts a growing timeline.** R2 and R6 should play a timeline that gets events appended while it plays (streaming), not only a complete one. *(R1, R2, R6.)*

7. **Standing orders are data.** A manager's preferences for what to do when they aren't there to decide (lineup rules, sub habits, "timeout after a run of 3") are stored on the manager entity and read by the AI. Single player uses them for quick-sim; multiplayer uses them for offline managers and quick matches. *(E4, E5, M7.)*

8. **Saves are server-portable.** P1's save format must load headless with no UI state, so a server can host a world started as a single-player career. *(P1.)*

### 10.4 Matches between two humans

- **Live, with a decision clock.** Both managers watch the same streamed timeline. Between rallies each can submit commands (subs, timeouts, tactic changes) until a short decision clock runs out (default about 10 s, a room setting). This replaces decision 25's "between-rally decisions wait for the player", which stays true in single player. A timeout pauses the clock for its length, as in a real match.

- **Coach shouts during the rally.** A manager can shout an instruction from a **fixed catalogue**: "Use the pipe!", "Go to the middle!", "Tip it!", "Serve short!", "Serve at number 7!", "Watch the pipe!", "Commit on the middle!" and so on. This is the in-rally "arcade" input that M7b's `DecisionProvider` seam was kept open for (decision 10).
  - *Effect:* a shout biases the shouting team's provider at the next matching decision (the setter's choice, the serve plan, a blocker's commitment). How much depends on the athlete (game read, and later composure and chemistry), so it is advice, not remote control.
  - *It is heard.* The opponent sees and hears every shout as it happens, and their players' perception (M3b) can use it: shouting "use the pipe!" tells the blockers where the set is going. The opponent can counter-shout ("watch the pipe!"). Whether to shout is a gamble.
  - *Timing:* the server simulates the rally one decision at a time (seam 3), in step with playback. Clients play about 0.3–0.5 s behind the server, and each decision has a short window for shouts to arrive, so both players get the same chance despite different connection speeds. A shout counts at the first decision whose window it reaches, and the server records it at that logical position (seam 4).
  - *Limits:* a cooldown (one shout per team per rally, as a starting value) and diminishing effect from repeating the same shout.

- **Match speeds** (both managers agree, or the league sets it):
  - **Full:** every rally watched, live shouts, decision clock between rallies.
  - **Quick:** condensed playback (key rallies only, or the rest at high speed). Shouts become an *emphasis* that starts with the next rally and fades over a few rallies, so rallies can be computed whole. Commands only at set breaks, in timeouts, or when a manager calls a pause (limited number).
  - **Instant:** standing orders only (seam 7); both see the result and can watch the replay afterwards.

- **Disconnects.** The team is run by its AI assistant using standing orders until the manager reconnects (with a session token) within a grace period. The match never waits. Phones drop connections often, so this path is normal, not an edge case.

- **Points-budget teams.** The server prices every athlete from their attributes with one public price function, rising in every attribute, and a squad must fit the budget. Squads uploaded from a local save are untrusted: the server re-prices them from the uploaded numbers and rejects values outside the generator's ranges (W2, A4). Because the price rises with every attribute, editing a save to inflate a player only makes them more expensive, so the budget keeps an uploaded team fair. "Clear injuries" and "clear form" are two separate toggles; fatigue always starts fresh.

### 10.5 The shared career world

- **Seats.** A world has a number of human seats. A new human takes a vacant job or applies for one through the job market (E6). Every other job is AI.

- **Advancing the calendar.** Each league picks one of:
  - **Ready-up:** every human clicks *continue*, and the day advances when all are ready (or after a ready timeout the admin sets). Best for live sessions.
  - **Admin advances:** the league's admin advances the world, by a day or to a date, for example once a week. This is the async mode: managers log in between advances, leave orders and check results. Automatic deadlines are a possible later addition.

- **Match days.** Every match on a day is simulated on the server, in the background where nothing a human can still do affects it (section 8.1). A human may watch their own match live (full or quick speed). Two humans who are both online can play their match live (10.4); otherwise it is played from standing orders. Under ready-up, the day ends when every live match has finished.

- **Absence.** A human who isn't there is covered by an AI assistant following their standing orders. After an absence the league sets (in days of real time or in in-game matches), they are sacked and the job goes to the market (E6) for a human or an AI.

- **The server owns the save.** Clients keep nothing authoritative. The admin can export the world, import it into another server, or start a server world from a single-player career save (seam 8).

### 10.6 Players and community

- **Accounts per server.** A community server keeps its own accounts (name, password hash, session tokens). The official server adds the global ladder. Linking accounts across servers is out of scope.

- **Ranked ladder.** A rating per manager per server (Glicko-2, which copes better than Elo with players who play rarely), matchmaking by rating, and fixed ranked rules: points-budget teams, an agreed speed, no clearing toggles that only one side wants.

- **Communication.** Preset phrases everywhere ("Good game!", the shout catalogue). Free-text chat only on servers whose admin turns it on, for friend leagues. Every player can always mute or block another, and can report to the server's admin, who can kick and ban.

- **Spectators (later).** Read-only viewers of a live match, with a delay so they can't relay standing orders or tactics to the opponent in time to matter.

### 10.7 Chunks (Phase 9)

Seams (10.3) are folded into the chunks they name and need no chunk of their own, except N0.

- **N0. Command journal replay test (can be done any time).** *(Done. `MatchCommand.from_dict()` rebuilds any command from `to_dict()` (which now also carries substitution slots). `MatchSimulation.command_journal` records every accepted `submit_command()` with its logical position (`set`, `before_rally`); AI commands come from the seed and aren't journaled. `submit_journal_for_next_rally()` replays a journal, and `MatchSaveData` stores it. `tests/match/command_journal_test.gd` round-trips every command type and rebuilds a 110-rally match with a human team (timeout, substitution, tactic change, libero change, forced removal, set-2 lineup) to the same rally-by-rally hash; R1's timeline hash can replace it later.)* Serialise every `MatchCommand` submitted during a seeded match, then rebuild the match from seed + journal and require the same timeline hash. Add `to_dict()`/`from_dict()` to `MatchCommand`. *Done:* the test passes, and a round-trip test covers every command type.

- **N1. Dedicated server shell.** *(Done except the export preset, 2026-12-03. `_newhierarchy/server/`: `ServerMessages` (protocol v1: plain dictionaries through `var_to_bytes`/`bytes_to_var` with objects never allowed, a 256 KB cap, version checks), `RoomManager` (hello with protocol and timeline versions first, then create a room, join a seat, commands, decision answers, advance; it never blocks and returns the replies to send), `MatchRoom` (the server-owned MatchSimulation; a seated client's in-rally decisions come through a `ScriptedDecisionProvider`, so the match stops at them until the client answers; commands only for your own team; the timeline streamed to both seats as it grows) and `LoopbackClient` (an in-process client holding only the timeline it was sent; it answers decisions with the AI's choice unless given its own). `server_main.gd` is the entry script: until N2's transport it plays a loopback match and prints it (seed 7: 1,522 events streamed to each client, about 1,300 messages, 4.5 s). A test plays a full match between two loopback clients: both hold the server's exact timeline, and with AI answers it is the same match as the AI playing alone. **Needs you:** the headless server export preset; `export_presets.cfg` is still Godot 3's, with paths on your machine. Tests: `tests/server/loopback_match_test.gd`.)* A headless server export preset and entry script, a room manager, and an in-process loopback "client" that plays a head-to-head match through the message layer with no network. *Done:* a headless test plays a full match between two loopback clients.

- **N2. Protocol & transport.** *(Done for ws:// on localhost, 2026-12-03. `server/WebSocketServerTransport.gd` accepts WebSocket connections on a `TCPServer`, never blocks (`poll()`), caps message size and rate-limits each connection (200 a second; the rest of that second's messages are refused). `RoomManager` now has sessions: hello gets a random session token; a later hello with the token (and how many events the client has) takes the session back, rejoins its seats and sends the missed events. A dropped connection leaves its seats to the AI (`MatchRoom.leave`) until it returns. Decision requests carry a key and are asked again on every advance until answered, so a lost message can't stall a room; repeated or overtaken answers are stale and ignored. `server/WebSocketMatchClient.gd` is a headless client for tests and bots. `server_main.gd -- --listen=PORT` serves rooms until stopped. A test plays a short match on localhost, drops the away client after six rallies, plays on under AI cover, reconnects it with its token, and finishes with both clients holding the server's exact timeline. **Not done:** TLS (`listen()` takes `TLSOptions`, untested here; a reverse proxy works too), session expiry, and a protocol document beyond `ServerMessages`' header. Tests: `tests/server/websocket_match_test.gd`.)* The versioned message schema, a WebSocket (`wss://`) transport, a handshake with version checks, session tokens, reconnect and resume, size limits and rate limits. *Done:* two headless clients on localhost play a match; killing and reconnecting one mid-match resumes it under AI cover.

- **N3. Accounts.** *(Done, 2026-12-03. `server/AccountStore.gd`: names of 3–20 letters, digits or underscores, unique whatever the case; passwords of at least 8 characters stored as PBKDF2-HMAC-SHA256 (20,000 rounds, random salt, checked against RFC 7914's vector) and compared in constant time; the same answer for an unknown name and a wrong password; random login tokens kept only as their SHA-256, expiring after 30 days, with logout; mute (one way) and block (both ways, for invites and matches later) lists; `to_dict`/`from_dict` for saving. `RoomManager` takes an optional store and handles `register` and `login` (by password or account token) messages; `account_of(session)` names the account. Not yet used to gate rooms or invites (N4). Tests: `tests/server/accounts_test.gd`.)* Per-server registration and login, password hashing, tokens, mute and block lists. *Done:* tests for register, login, a bad password and token expiry.

- **N4. Head-to-head match, full speed.** *(Lobby part done, 2026-12-03: `RoomManager` takes the server's world and ladder; `invite` gives a random six-character code for a chosen team ("club:<id>" or "national:<nation>"), `accept` with another team creates the room and seats host and guest; blocked players can't take each other's invites, the same team can't play itself, and a ranked match's result goes to the ladder once. Tests: `tests/server/lobby_test.gd`. The between-rally decision clock (`MatchRoom.decision_clock`, a room setting; 0 is off): the next rally starts when every present seated manager is ready (an "advance" means ready) or the clock runs out, and an accepted timeout stops it for the timeout's length; the transport runs every room's clock each poll (`RoomManager.tick`). Tests: `tests/server/decision_clock_test.gd`. **Not done:** the result screen and streamed playback on a client (with R6).)* Lobby and invite codes, team choice from the server's world, streamed timeline playback (seam 6), the between-rally decision clock, AI cover on disconnect, the result screen. Depends on R6, M7, N2.

- **N5. Live coach shouts.** The shout catalogue, the resumable rally (seam 3, from M7b), decision windows and the playback buffer, shouts shown to both sides, the perception hook for the listening team (M3b), cooldown and diminishing effect. *Done:* seeded tests show "use the pipe!" raising pipe sets and "watch the pipe!" raising pipe blocks, and shouts land at the same logical position whatever the simulated lag.

- **N6. Match speeds & standing orders.** Quick and instant speeds, shout-as-emphasis, standing-order editing in the UI (the data comes from seam 7).

- **N7. Points-budget teams.** *(Done except the builder screen, 2026-12-03. `simulation/athlete/AthletePricing.gd`: one public price rising in every attribute that helps on court (skills above 20 to the power 1.6, so stars cost more than the sum of their parts; height, jump, speed, stamina and game read linearly), range checks against what the generator, ageing and injections produce (a test ages a world five years and every athlete passes), reach heights that must follow from height and jump, and `build_within_budget()`, a greedy builder by overall per price. `server/TeamUpload.gd` rebuilds an uploaded squad from plain data, checks types, ranges, duplicates and size, re-prices it on the server whatever the client claimed, and refuses it over budget; the clear-injuries and clear-form toggles travel with it until A3 gives athletes injuries and form (fatigue never travels: it isn't saved data). The weights are first guesses. **Not done:** the team-builder screen (G-phase) and choosing from a server's world or an uploaded save in the lobby (N4). Tests: `tests/server/team_upload_test.gd`.)* The price function, the team builder (from any world: default, server, uploaded save), server-side re-pricing and range checks, and the clear-injuries and clear-form toggles. *Done:* a doctored upload is either rejected or priced over budget.

- **N8. Ranked ladder.** *(Done as server logic, 2026-12-03. `server/Glicko2.gd` implements Glicko-2 (tested against Glickman's worked example: 1464.06, 151.52, 0.05999). `server/RankedLadder.gd`: ratings per account, rated once per period against opponents' start-of-period ratings (idle players only grow less sure); a matchmaking queue pairing the longest-waiting player with the closest rating inside both players' windows (100 points, widening 5 a second up to 600), never a blocked pair (N3); the ranked rules as data (points-budget squads of 12, FIVB format, full speed, injuries and form cleared; the budget of 1,800 is a first guess against N7's prices); and a leaderboard of players with at least 5 rated games and a deviation under 150. Saved with `to_dict()`. Ranked rooms from N4's lobby report their results to it. **Not done:** how long a period is (a server setting), and the official server's global ladder (N13). Tests: `tests/server/ranked_ladder_test.gd`.)* Glicko-2 ratings, matchmaking, ranked rules, leaderboards.

- **N9. Shared career world.** Career rooms with seats, joining and applying, per-manager views (seam 5), every Phase 7 action as a command (seam 1), ready-up and admin advance, the server-owned save. Depends on Phase 7, P1, P2, N2.

- **N10. Live career match days.** Concurrent human matches on a match day, live head-to-head between online humans, standing orders otherwise, the day completing when live matches end.

- **N11. Absence, AI cover and vacancies.** The AI assistant from standing orders, the league's absence limit, sacking and handing the job to E6's market.

- **N12. Async leagues.** Leaving orders between advances, admin tools (advance by a day or to a date), a "what happened since you were last here" summary.

- **N13. Server list, official server and server guide.** Optional registration with a public list, join by address or invite code, a guide for running a community server (TLS, backups, updates), and the official server's operations.

- **N14. Chat & moderation.** *(Done as server logic, 2026-12-03. `server/ChatModeration.gd`: a catalogue of preset phrases (ids, so clients can translate them), free text only when the admin turns it on (200 characters at most), delivery that skips anyone who muted or blocked the sender (N3's lists), reports kept for the admin, admins named in the server's config who can kick (the transport closes the account's connections) and ban for a time or for ever (no login while banned; admins can't ban admins). `RoomManager` handles `chat` (to the other seat of the room), `report`, `kick` and `ban`. **Not done:** chat outside rooms (lobbies, N4), the shout catalogue (N5), a word filter for free text, and admin tools to read reports. Tests: `tests/server/chat_moderation_test.gd`.)* Preset phrases, free-text chat as an admin option, reporting, kick and ban.

- **N15. Web & mobile clients.** Web export (single-threaded build, `wss://` only), mobile layouts for the management and match screens, and reconnect behaviour when a phone sleeps or changes network.

- **N16. Spectators (later).** Delayed, read-only match viewing.

Suggested order: N0 now; then, after Phase 7 and P1–P2, N1 → N2 → N3 → N4 → N5 → N6 → N7 → N8 (head-to-head is complete and testable with strangers); then N9 → N10 → N11 → N12; N13–N15 run alongside wherever they're needed; N16 last.

### 10.8 Still open

1. **Shout catalogue and effect sizes.** Which shouts, how strongly each biases a decision, and how much the listening team gains. Calibrate with M10's harness once N5 exists.
2. **Decision clock length** and the number of pauses in quick matches.
3. **The price function** for points-budget teams, and the default budget.
4. **Whether the official server runs at all**, and if so who pays for it and who moderates it.
5. **Notifications for async leagues** (email or push when the admin advances) are out of scope until N12 shows they're needed.


## 11. Animation: IK and procedural motion

Planned 2026-12-02. The aim has two parts: **hands, forearms and feet meet the ball and the floor where they really are** (IK that lines up with the recorded ball, not with a canned clip), and **no two athletes move alike** (procedural variation layered on shared clips). This is presentation work, so it follows the rules in section 2: it reads the timeline (R1) and never changes an outcome. It sits in Phase 2 after R4 and alongside or after R5, and visuals stay the lowest priority (decision 2). The exceptions are the seams in section 11.5, which are cheap now and belong to the chunks they name.

### 11.1 What the legacy code does

A scan of `Scripts/MatchScene/Athlete.gd`, `Scripts/State/Athlete/*` and `Scenes/new new woman import.tscn` (the MakeHuman-based placeholder model):

- **Two `SkeletonIK3D` nodes, arms only.** `LeftHandSkeletonIK` and `RightHandSkeletonIK` run from `upperarm01.L/R` to `wrist.L/R`, aimed at the `LeftHandTarget` / `RightHandTarget` markers, with `max_iterations = 5` and no magnet (pole) set. There is no IK on legs, spine or head. `Scripts/IKTarget.gd` is an unused stub.
- **IK switches on and off rather than blending.** Every state sets `interpolation` straight to 0 or 1 (`AthleteSetState.Enter` sets 0 and then 1 on the next line). The commented-out `lerp` lines in the set and block states show smoothing was tried and dropped.
- **Hands chase the live ball.** Targets are copied from `ball.position` every frame. For the set ([AthleteSetState.gd:88](Scripts/State/Athlete/AthleteSetState.gd:88)) both hands sit at the ball ± `basis.x / 8`, clamped in model space. On the spike ([AthleteSpikeState.gd:103](Scripts/State/Athlete/AthleteSpikeState.gd:103)) and both serve states, the right hand points at the ball from take-off to landing. The hand tracks the ball during flight instead of arriving at the contact point at contact time, so there is no arm swing, and attacks are always right-handed.
- **Block hands aim at a fixed point.** While watching, the targets are 2 m up and 2 m in front of the model ([AthleteBlockState.gd:61](Scripts/State/Athlete/AthleteBlockState.gd:61)), which just straightens the arms. In the jump, both hands go to the *same* point, the set target, so they overlap.
- **The dig uses no IK.** `AthletePassState` blends `DigPreparation` into `DigContact` by time-to-ball, and `RotateDigPlatform` ([Athlete.gd:191](Scripts/MatchScene/Athlete.gd:191)) yaws `spine01`/`spine02` by half the angle each using `set_bone_global_pose_override`. The platform only turns about the vertical axis, never tilts or drops to the ball's height (the GDD's "dig IK in the vertical plane" bug).
- **Locomotion slides.** `BaseMove` ([Athlete.gd:246](Scripts/MatchScene/Athlete.gd:246)) moves the root at constant `stats.speed` with no acceleration and feeds the *world* direction `(dir.x, dir.z)` into the `MoveTree` 2D blend space, so walk, back-pedal and strafe are only right when the athlete faces +Z. `look_at_from_position` snaps facing. Nothing locks feet, so they skate.
- **Every athlete is the same.** One model, one `AnimationTree` (idle, four walk directions, dig preparation and contact, neutral), the same timings, and a uniform scale of `height / 1.8` (`TeamNode.gd:158`). Only the shirt colour differs.
- **Smaller things.** `SkeletonIK3D` and `set_bone_global_pose_override` are deprecated in Godot 4.x. Execution order depends on `process_priority = 1`. In the set state `localLeftIK`/`localRightIK` are computed and never used, and one clamp has its bounds reversed.

### 11.2 How to do better

1. **Use Godot's modifier stack.** This 4.7 build has the `SkeletonModifier3D` family: `TwoBoneIK3D`, `FABRIK3D`, `CCDIK3D`, `JacobianIK3D`, `SplineIK3D`, `LookAtModifier3D`, `AimModifier3D`, `CopyTransformModifier3D`, `BoneTwistDisperser3D`, `LimitAngularVelocityModifier3D`, `SpringBoneSimulator3D` and `ModifierBoneTarget3D`. Modifiers run in tree order after the `AnimationTree` and each has an `influence`, which gives a defined order and blending without `process_priority`. Arms and legs are two-bone chains, so `TwoBoneIK3D` with pole targets solves them exactly and keeps elbows and knees from flipping.

2. **Plan the contact; don't chase the ball.** The replay knows from the record where the ball will be and when each contact happens (the trajectory parameters from M2c). For each touch, compute the contact point and time ahead and work backwards: the clip, its playback rate, the root position and the IK target are all chosen so that **the hand is on the ball surface at the recorded contact time**. Between touches, IK influence follows a curve keyed to time-to-contact (ease in over roughly 0.2–0.4 s, peak at contact, ease out), so it never switches.

3. **Hit points are shaped per skill.** Each technique has its own contact geometry: two hands above the forehead, thumbs back, for a set; a single palm high in front of the hitting shoulder for a spike or float serve; the forearm platform below the waist for a pass or dig; both hands reaching over the net for a block, spread to the width of the ball's path, not overlapping. The target is the ball's centre offset by its radius along the contact normal, and the hand's orientation comes from the outgoing velocity.

4. **Warp the body, then fine-tune with IK.** Big errors are fixed by moving the body: shift the root, lean, deepen the knee bend or stretch the jump within the athlete's reach envelope (height, arm span, standing reach and jump from `AthleteData`), and time-warp the clip so its contact marker lands on the contact time. IK only absorbs the last few centimetres. If the gap is still larger than the reach envelope allows, record a presentation diagnostic: it means the sim put the athlete somewhere a real body couldn't play the ball from, which is a sim bug worth a test.

5. **Fix the dig in the vertical plane.** The platform's normal should bisect the reversed incoming direction and the outgoing direction to the pass target, as a real platform does. The hips drop through leg IK so the forearms meet the ball at its recorded height, and spine twist and tilt use an `AimModifier3D`/`BoneTwistDisperser3D` pair instead of pose overrides. Lunges and sprawls come from the same reach envelope when the ball is far away.

6. **Plant the feet.** Feed the blend space with *local* velocity, scale playback rate by speed over stride length, add acceleration and deceleration with lean (also a GDD bug), turn in place with a step instead of snapping, and lock each planted foot with `TwoBoneIK3D` until the clip lifts it. The floor is flat at `y = 0`, so no ray casts are needed.

7. **Point the head and eyes.** A `LookAtModifier3D` follows an attention target from the timeline: the ball by default, the hitter for a blocker reading the play, the setter for a hitter waiting for the set. It has angle limits and a short, per-athlete reaction delay.

### 11.3 Procedural variation: no two athletes alike

All variation is **cosmetic and deterministic**:

- **Seed it from the athlete's stable ID** (a hash of the key, never `Time`), and per touch from `(athlete seed, rally number, touch index)`. Watching a replay again, a multiplayer spectator (N16) and a bug report all see the same motion.
- **Presentation never draws from the sim's RNG.** One extra draw there would change match outcomes and break F6's determinism test. The presentation keeps its own `RandomNumberGenerator` and noise objects.
- **Make it frame-rate independent.** Sample noise and curves by timeline time, not by frame count.

Each athlete gets a **motion signature**: a small `Resource` derived from the seed plus attributes, so it can be recomputed and never needs saving. It has three layers:

1. **Style (seeded per athlete):** an approach rhythm (three-step or four-step, a stutter step, tempo ±10%), arm-swing amplitude in the approach, ready-stance width, depth and knee bend, the platform grip, the serve routine (number of bounces, spin in the hands, a breath, the toss height), the jump-float or jump-spin toss style, idle fidgets (shoe wipes, sleeve tugs, hand claps), celebration and commiseration sets, and posture (shoulders, head carriage).
2. **Attributes (from `AthleteData` and match state):** technique ratings blend between a clean form and a rough one (a weak passer's platform wobbles more, elbows bend and the stance is too upright); fatigue from M-chunk runtime state lowers the stance, slows recovery between rallies and adds hands-on-knees; `temperament` (P6) scales celebrations; `PressureModel` adds fidgets late in tight sets; handedness picks the hitting arm (section 11.5).
3. **Noise (per instance):** low-amplitude coherent noise (`FastNoiseLite` seeded per athlete) on spine, head and arms while idle or waiting, and small per-touch jitter on timing and target offsets, within limits that keep the contact plan (section 11.2, item 2) intact.

Body shape varies as well. The uniform `height / 1.8` scale makes everyone the same build. Later, limb lengths and shoulder width can vary per athlete (bone scale before IK). The plan-the-contact approach is what makes this safe: clips authored for one body won't put another body's hand on the ball, but IK will.

### 11.4 Rules

- **IK and variation never decide outcomes.** If the ball looks like it passes through a hand, fix the plan or the sim, not the result.
- **Hands below the head before the serve crosses the net** for the serving team (rule 12.5.3, noted under M6c), whatever the idle variation.
- **Pure maths, testable headless.** The contact planner, reach envelope, platform-plane solver and motion signature are `RefCounted` helpers in `presentation/athlete/` with headless tests. Only the thin node that applies them touches the skeleton.
- **A level-of-detail switch.** With twelve athletes plus the bench, the web and mobile clients (N15) need a cheaper tier: drop foot locking, secondary motion and noise for distant athletes, and keep contact IK always.

### 11.5 What the timeline must carry (seams for R1, F4 and M2)

- **Each touch's contact point, exact time and technique** (overhand set, jump set, platform, one-arm, tip, roll shot, block, the serve type), and which hand or hands made it. Ball trajectory parameters give the point; the technique and hands must be recorded. *(R1, M3.)*
- **Jump take-off and landing times and positions**, which `physics/SpikeJump.gd` already computes, so the replay doesn't have to guess them. *(R1.)*
- **Handedness on `AthleteData`.** It is a real attribute that changes attack angles and the blocker's read, so the sim owns it (about one person in ten is left-handed, and left-handers are over-represented in elite interactive sports such as volleyball). *(F4, generator.)*
- **An attention target per player per event** (who or what they are watching), next to R1's action/intent. *(R1.)*

### 11.6 Chunks (V)

- **V0. Animation bench.** A presentation scene with one `ReplayAthlete` on a court that plays one recorded or synthetic touch on a loop, with debug drawing for the reach envelope, contact point, IK targets and the contact error in centimetres. Depends on R1, R4 and R5's node. *Done:* any touch from a seeded match can be loaded and scrubbed.
- **V1. Port to the modifier stack.** Replace both `SkeletonIK3D` nodes with `TwoBoneIK3D` arms (pole targets behind the elbows) and `set_bone_global_pose_override` with modifiers. IK influence is a curve, never a switch. *Done:* no deprecated IK API remains in the presentation; a sweep test over targets around the body never flips an elbow.
- **V2. Contact planner.** The pure helper from section 11.2, items 2–4: touch + body → hand targets and orientations, influence curve, root offset, clip time warp, diagnostic. *Done:* headless tests show the hand within 3 cm of the ball surface at contact for every touch in a seeded match, and influence is continuous.
- **V3. Action clips and contact markers.** Clip selection per technique (replacing R5's "animation selection per touch type"), a `contact` marker in each clip, and time warping to it. Includes the two-handed set, the swing for spike and serve, and the block press over the net.
- **V4. Dig and pass.** The platform plane, hip drop through leg IK, spine twist and tilt, lunges and sprawls. Closes the GDD's vertical-plane bug.
- **V5. Locomotion and feet.** Local-space blending, stride matching, acceleration and lean, turning with a step, foot locking. Closes the GDD's acceleration and diagonal-jump bugs.
- **V6. Head and gaze.** `LookAtModifier3D` driven by the timeline's attention targets, with limits and reaction delay.
- **V7. Motion signature.** The seeded style, attribute and noise layers of section 11.3. *Done:* a test shows the signature is a pure function of (athlete ID, attributes); two athletes with different IDs differ in more than a set number of parameters; the bench can show the same touch played by two athletes side by side.
- **V8. Secondary motion and fatigue posture.** `SpringBoneSimulator3D` for the ponytail and shirt, breathing, and the fatigue and pressure poses between rallies.
- **V9. Body proportions (late, with new models).** Per-athlete limb and shoulder scaling under the IK.

Suggested order: the section 11.5 seams with R1 and F4; then, after R5, V0 → V1 → V2 → V3 → V4 → V5, which gives athletes that hit the ball; then V6 → V7 → V8, which makes them individuals; V9 when the placeholder model is replaced.

### 11.7 Still open

1. **Where new clips come from.** The placeholder model has seven clips. Set, spike, serve, block, sprawl and celebrations need authoring, motion capture or openly licensed sources, and the licence must be compatible with the GPL.
2. **Whether handedness feeds the sim from day one** or starts as a recorded but unused attribute.
3. **How far variation goes before it hides information.** If rough technique looks rough, a sharp-eyed player can read hidden ratings from the animation. That is probably fine and even desirable, but it interacts with scouting fog (G3).


## 12. Replay viewing: rewind, slow motion, many angles

Planned 2026-12-02. A human player can stop the match, **rewind and rewatch any point, in slow motion, from several angles at once**, including the eyes of a single player, the coach's bench or a seat in the stands. R1–R6 build the timeline and a player that plays it forwards. This section turns that player into a full replay viewer. Like section 11, it is presentation only: it reads the timeline and never changes an outcome.

### 12.1 Why the architecture already allows it

- **The replay is a record, not a recording.** The timeline (R1) holds events, player snapshots and ball trajectory parameters, not video. Any moment can be rebuilt from it, from any camera, at any speed, so multiple angles and slow motion cost nothing extra to store. A rally is a few kilobytes.
- **The ball is a function of time.** Trajectory parameters give the exact ball position at any `t`, so seeking backwards is as cheap as playing forwards.
- **Matches can be rebuilt from seed and journal.** N0 makes a match reproducible from its seed and the command journal, so an old match's timeline can be regenerated on demand instead of stored, as long as the sim version hasn't changed (section 12.6).

### 12.2 The rule this adds: playback is a pure function of time

To scrub freely, the 3D scene at time `t` must depend only on `(timeline, t, camera)`, never on the frames played before it. That touches section 11:

- **No accumulated state in athlete poses.** Movement, clip choice and clip time are computed from the timeline at `t` (the contact planner in section 11.2 already works backwards from known contacts). Procedural noise and the motion signature are sampled by timeline time (section 11.3 already requires this).
- **Stateful effects get a pre-roll.** Spring bones (`SpringBoneSimulator3D`), foot locking and smoothed look-at depend on recent history. After a seek, reset them and simulate a short pre-roll (about 0.5 s of timeline time) without rendering, so they settle the same way whether you arrive by playing or by jumping.
- **The playback clock is separate from the engine clock.** Slow motion, pause and reverse change the playback clock (R3's `MatchPlaybackController`), never `Engine.time_scale`, so the UI, the camera fly-throughs and other viewports keep running normally.
- **Test it.** A headless test samples a rally's athlete poses at fixed times twice: once played straight through and once reached by seeking in random order, and requires the same bone transforms within a small tolerance.

### 12.3 Cameras and points of view

Every camera is a `Camera3D` reading the same `World3D`. Several views at once are `SubViewport`s sharing that world, so the scene is built once and drawn several times.

| View | What it shows | Notes |
| - | - | - |
| **Broadcast** | High sideline camera that pans with the ball | The default for live watching (R6). |
| **End line** | Behind the server or the receivers | Best for serve and reception patterns. |
| **Net / referee** | The first referee's stand, or a low camera on the net post | Best for net touches, blocks, centre-line calls. |
| **Overhead (tactical)** | Straight down, orthographic | Formations and coverage; can show the 2D helper (R2) instead. |
| **Player POV** | From the head bone of any athlete, at their eye height, with their field of view | Smoothed and stabilised (head bob damped, horizon kept level) so it doesn't cause motion sickness; an over-the-shoulder variant sits just behind the head. |
| **Coach** | From the bench or the coach's zone at the side | What the manager would really see; on by default as one of the multi-view panes. |
| **Spectator** | Any seat in the stadium, picked on a seating plan | Height and distance follow the stadium (E3); crowd heads can block the view. |
| **Follow** | Chases one athlete or the ball | Ball cam rides just behind the ball's flight. |
| **Free** | Orbit, pan and fly (`CameraController`, section 9.9) | Can be parked anywhere and saved as a custom angle. |
| **Auto director** | Cuts between angles by event | Serve from the end line, the set from the broadcast camera, the attack and block from the net, a slow-motion repeat of the winning touch. |

**Layouts:** one view; two side by side; a 2×2 grid; one large with picture-in-picture. Each pane picks its own camera. All panes follow one playback clock, so they always show the same instant.

### 12.4 Features a replay viewer should have

Playback and navigation:
- Play, pause, step one frame, step one *touch* (jump to the next or previous contact), and reverse play.
- Speeds from 0.1× to 4×, with smooth slow motion (it's interpolated from the record, so there is no frame stutter).
- A scrubber with event markers: serves, touches, blocks, faults, timeouts, substitutions, side switches. Hovering shows what happened.
- Jump to any rally by set and score ("set 3, 22–21"), or from a row in the box score (M9).
- Loop an A–B section, such as a single attack, to study it.
- Instant replay: in live watching (R6), the last point plays again automatically (optional, skippable) from the auto director's best angle, in slow motion.
- "Back to live": when rewinding during a live match, one button returns to the current rally.

Analysis overlays (each toggleable, drawn by presentation from the record):
- Ball trail and the full trajectory arc, with speed at contact and at landing (M2c records `arrival_speed`).
- The landing spot with an in/out close-up for line calls. The referee is omniscient (decision 26), so this explains a call rather than challenging it.
- Player names, numbers and roles over heads; the current rotation and formation lines.
- Contact heights and jump heights; the block's shadow (the area of court it covers); antenna and net-clearance markers.
- Heat maps and serve or attack charts for the match so far.
- **"What they saw" (manager insight).** For one athlete, show the options the sim weighed and the one chosen: the setter's set choice, the hitter's shot, the blocker's read (M3b perception, M7b decisions, from the event log). This explains *why* a point went the way it did, and is the most manager-game-specific feature here.
- Telestrator: draw arrows, circles and lines on a paused frame; freeze-frame with drawings is a "coaching board" moment.

Sharing and keeping:
- Bookmarks on any moment, with a note.
- An automatic highlights reel per match: aces, stuff blocks, long rallies, set and match points, comebacks, with a configurable length.
- A photo mode: free camera, depth of field, hide the UI, save a screenshot.
- Export a replay file (the timeline plus a version header) that another player can open in their copy of the game. Exporting video is optional and late: Godot's Movie Maker mode can write frames offline at any quality.

Comfort and accessibility:
- Keyboard and gamepad shortcuts for every playback control.
- Overlay colours that work for colour-blind players, and text sizes that scale.
- Audio follows playback speed: crowd and ball sounds slow down and drop in pitch in slow motion, or switch to a muffled "slow-mo" bed, as a setting.

### 12.5 Multiplayer and hidden information

- **A client can only replay what it received.** The per-manager view (section 10.2) filters the timeline before it leaves the server, so the replay viewer has nothing hidden to show. Seam 5 (section 10.3) must therefore also mark intents in the timeline that reveal strategy without being visible on court (a blocker's planned commit, a standing order behind a substitution). The opponent's copy drops them.
- **"What they saw" is own-team only** in multiplayer: the opponent's decision options are hidden information.
- **Rewinding doesn't pause a live head-to-head match.** Each client rewinds its own copy locally, for example during the between-rally decision clock (section 10.4). If the clock runs out, the match continues and the "back to live" button lights up.
- **Spectators (N16)** get the same viewer with the same delay.

### 12.6 Keeping replays

P1's replay storage policy decides what is kept. Two options work together:

- **Store the timeline** for matches the player watched or bookmarked, and every match of the player's teams (a few hundred kilobytes per match).
- **Regenerate the rest** from seed and command journal (N0), for any match in the world, as long as the sim version that played it is still the current one. After a sim change, a stored timeline still plays (it's versioned, R1), but a regenerated one would differ, so the save keeps the timeline for anything the player cares about.

### 12.7 Chunks

These extend Phase 2's R-chunks.

- **R8. Seekable playback.** The pure-function-of-time rule in section 12.2: seeking, reverse, variable speed, pre-roll for stateful effects. *Done:* the seek-versus-play pose test passes for a seeded match.
- **R9. Camera rig and presets.** Broadcast, end line, net, overhead, follow, free, saved custom angles. Depends on R4.
- **R10. Player, coach and spectator POV.** The head-bone camera with stabilisation, the bench camera, the seating plan from the stadium (E3).
- **R11. Multi-view.** `SubViewport` layouts sharing one world and one playback clock; picture-in-picture. Includes a performance budget and a lower-quality tier for extra panes on web and mobile (N15).
- **R12. Replay UI.** The scrubber with event markers, touch stepping, A–B loop, jumping by set and score or from the box score, instant replay and "back to live" in R6, bookmarks.
- **R13. Analysis overlays.** Trajectories, landing and line-call close-ups, names and formations, contact heights, block shadow, heat maps, telestrator.
- **R14. "What they saw."** The sim's event log already records decisions; add the options weighed and the perceived picture (M3b, M7b) to the timeline, and draw them. Own-team only in multiplayer (section 12.5).
- **R15. Auto director and highlights.** Event-driven camera cuts, automatic highlight reels.
- **R16. Sharing.** Replay file export and import with version checks, photo mode, offline video export (late).

Suggested order: R8 → R9 → R12 (a usable rewind with good cameras) → R10 → R11 → R13 → R14 → R15 → R16. R8 should land before section 11's V2, so the contact planner is written seekable from the start.

### 12.8 Still open

1. **Default layout for live watching:** a single broadcast view with instant replays, or broadcast plus a small coach's-view inset.
2. **How long to keep timelines** for other teams' matches, given they can mostly be regenerated.
3. **Whether replay files from a different sim version** should play with a warning or be refused.
