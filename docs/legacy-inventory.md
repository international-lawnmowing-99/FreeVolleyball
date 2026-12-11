# FreeVolleyball — Legacy code inventory

Written 2026-12-01 from the function headers, comments and the parts of each file the roadmap needed (not every line of the 11.6k). Line counts are for each file. Chunk IDs show who owns the decision; decisions are in docs/decisions.md. Updated 2026-12-05: rows whose chunk was "now" became chunk P4.1, which archived them the same day except two resources the legacy match still writes (now R7) and `GlobalVariables.gd`, restored 2026-12-08 (now P4).

Decision key: **Port** (rewrite the logic in `_newhierarchy`, then archive the legacy file), **Reference** (read for rules and numbers, write fresh code), **Keep** (reuse as presentation or assets when the R-chunks start), **Replace** (superseded by a named chunk; archive it when that chunk lands), **Archive** (dead, debug or stub: move it to `_archive/` now, see AGENTS.md), **Done** (already handled). Nothing is deleted outright (decision 23).

## 1. Serve, flight and blocking (M2b, M2c)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/Maths.gd` (autoload) | 293 | Parabola solvers: `FindParabolaForGivenSpeed`, `CalculateBallOverNetVelocity`, `FindNetPass`, `FindWellBehavedParabola`, `FindDownwardsParabola`, `BallMaxHeight`, `TimeTillBallAtPosition` | **Done** for the over-net solver: kept as `BallFlight.legacy_velocity_over_net()` (decision 18). `SetAttempt` carries its own ports of the set parabolas. Archive when the 3D scene goes (R7) | M2c, R7 |
| `Scripts/MatchScene/Ball.gd` | 137 | `Serve()` applies an impulse; `MAX_SERVE_SPEED = 140`; topspin as a gravity scale | Reference (the speed cap and topspin idea); the rest is Replace | M2c |
| `Scripts/MatchScene/BlockResolver.gd` | 219 | Kill, reflect, touch, snick and net-fault outcomes; roll-off between blockers by reach height; attack roll against block roll | Reference. Legacy `SnickBlock` is a substantial redirect, so it maps to `deflection`; a real snick is new (decision 19). The reach test feeds the over-the-block weighing in M3b | M3, M3b |
| `Scripts/State/Team/TeamDefend.gd` | 212 | Blocking shapes: triple left and right, double, triple pipe; reacts to the set and to an opposite pass | Reference | M3b, M5 |
| `Scripts/State/Athlete/AthleteBlockState.gd` | 161 | Block commitment | Replace | M3b |
| `Scripts/ServingMachine.gd`, `Scenes/ServingMachine.tscn` | 40 | Practice ball launcher | Archive | R7 |

## 2. Serve choice, first contact and defence (M2c, M2d, M7b)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/State/Athlete/AthleteComputer/AthleteComputerServeState.gd` | 265 | AI serve: type and target | Reference | M2c, M7b |
| `Scripts/State/Athlete/AthleteHuman/AthleteHumanServeState.gd` | 389 | Human serve: type (under-arm, jump, float), aggression and target marker; inaccuracy `(100 − serve) / 25` | Reference. The inaccuracy wasn't brought in: serve error is M2c's angular scatter (decision 42); the rest is an example `DecisionProvider` (decision 20) | M2c, M7b |
| `Scenes/ServeUI.gd` (its scene is `Scenes/MatchScene/MatchUI/ServeUI.tscn`) | 120 | Serve type and aggression buttons; repeat last serve | Keep for the human provider | R6 |
| `Scripts/State/Athlete/AthletePassState.gd` | 275 | First contact: pass to target | Reference | M2d |
| `Scripts/State/Athlete/AthleteDefendState.gd`, `AthleteCoverState.gd`, `AthleteFreeBallState.gd`, `AthleteTransitionState.gd`, `AthleteChillState.gd` | 26, 29, 18, 31, 25 | Defence, cover, free-ball, transition and idle states | Replace | M2d, M3 |
| `Scripts/State/Team/TeamReceive.gd`, `TeamPreReceive.gd`, `TeamPreService.gd`, `TeamServe.gd`, `TeamSpike.gd`, `TeamMiddleBlock.gd`, `TeamCelebrate.gd` | 69, 41, 59, 15, 133, 9, 9 | Team-level phase states | Replace | R7 |
| `Scripts/State/TeamState.gd`, `AthleteState.gd`, `State.gd`, `StateMachine.gd` | 15, 12, 10, 30 | State machine base classes | Replace | R7 |

## 3. Attack and set (M2b, M3, M3b)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/State/Athlete/AthleteSpikeState.gd` | 1182 | Attack choice: `ChooseSpikingStrategy`, `ReadBlock`, `ReadDefence`, permissible angles, landing check | Reference: the largest attack-decision code, source of attack types (M3's list is the first set) and of perception for M3b | M3, M3b |
| `Scripts/State/Athlete/AthleteSetState.gd` | 167 | Setter's jump or standing set | Reference | M2b, M3 |
| `Scripts/State/Team/TeamSet.gd` | 835 | Setter choice, dumps, bad-set scrambles, out-of-system setter search | Reference: rules (a) to (g) below | M3 |
| `Scripts/MatchScene/Set.gd` | 17 | Set request: target and height | Archive with the 3D scene (`_newhierarchy` has no `Set.new`) | R7 |

Setting rules in `TeamSet.gd`, for decisions 20 and 40 (all handled since, in M3, M3b and M6d):

- (a) *Setter reach.* The designated setter sets only if they can get to the ball on their own side at jump-set height, or else standing-set height, in time (`AthleteCanJumpSet`, `AthleteCanStandingSet`). `SetAttempt` already has a reaction time and a lateness cost.
- (b) *Fallback chain.* If the setter can't: the libero (when the plan says so), then the nearest player who can standing-set (legacy has a TODO for a nominated reserve setter), then anyone who can play the second ball, otherwise a free ball over.
- (c) *Libero in the front zone.* Legacy stops the libero standing-setting inside the 3 m line. That simplifies the real rule (an attack above the net off a libero's front-zone finger set is a fault), which belongs in M6.
- (d) *Kinds of bad set.* Tight over the net (the opponents can block or attack it), tight on the own side, and an ordinary bad set. Errors come in direction, height and speed, and short is the commonest. `SetAttempt` has the first two; the short bias is new.
- (e) *Hitter reaction to a bad set.* The planned hitter re-checks whether they can still reach it (reaction, run-up and jump time). If not, another hitter takes it, or else someone rolls or pushes it over, or it goes over as a free ball. Legacy stubs the roll (`AthleteCanStandingRollBadSet` returns false).
- (f) *Choosing the hitter* (comments only): quick threat and block commitment, match-ups, predictability, whether the hitter can get back to the run-up, and a set speed of 10–11 m/s at most. This is already in M3b.
- (g) *Dump:* front-row setter, pass within 2 m of the net, a 1-in-30 roll, a random target in the opponents' front court, difficulty up to the setter's `dump` rating. Reworked as a decision (decision 20).

## 4. Team, rotation and libero (M5, M6, M7)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/TeamNode.gd` | 793 | Rotation, libero change, auto lineup, transition positions, block attempt | Reference for M6; Replace as a node (R7) | M6 |
| `Scripts/MatchScene/PseudoTeam.gd` | 131 | A UI helper: copies a `TeamNode` so the block, libero and receive option panels can preview a future rotation without changing the match. Superseded by `RolePreviewResolver`. Its one rule, that the libero replaces the back-row middle and comes off before rotating to the front, belongs in M6 | Archive with those panels | M6, R6 |
| `Scripts/MatchScene/MatchManager.gd` | 396 | Match and set flow, point and set events, fifth-set swap | Replace. The 8-point side swap already lives in `RallyState` | R7 |
| `Scenes/MatchScene/MatchUI/TeamLineUpsUI.gd`, `TeamSubstitutionUI.gd`, `LiberoOptionsPanel.gd`, `LiberoOptionsNameCard.gd` | 212, 200, 258, 20 | Captain, libero and substitution UI and their rules | The rules are in `TeamSetLedger` and the substitution and lineup layouts are rebuilt on the live screen (R6.1: `LiveSubstitutionPanel`, `LiveLineupPanel`); the pre-match captain and libero choice waits for G5. Archive with the legacy match (R7) | M6, R6, G5, R7 |
| `Scripts/SubstitutionInfo.gd`, `Scripts/Stats/AthleteMatchPassingStats.gd` | 6, 11 | Small resources the legacy match still writes (`MatchManager` sets `startingRotationPosition`; `AthletePassState` counts passes); nothing reads them | Archive with the legacy match states (M9 has `PlayerMatchStats`); P4.1 found them still referenced | R7 |

## 5. Score, logging and the current dependency

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scenes/Score.gd` | 85 | Set and match score, fifth set, winner, `serialise` | **Done**: moved to `simulation/match/Score.gd` with a rules test (decision 17) | — |
| `Scenes/MatchScene/MatchUI/Console.gd`, `ConsoleLine.gd` (+ `Console.tscn`) | 31, 12 | Autoload log panel used by most legacy scripts | Replace. The sim logs through `SimulationEventLog`; the panel comes back as a presentation view | R6 |
| `Scripts/World/Enums.gd` (autoload) | 47 | Legacy enums | Archive once the legacy UI moves to `SimEnums` (follows F5) | F5 follow-up |
| `Scripts/GlobalVariables.gd` | 4 | Holds the legacy saved career in a static variable (`class_name`, not an autoload); the legacy menu, career start, management and calendar scripts use it | Archive with those screens; P4.1 archived it and it was restored 2026-12-08 | P4 |

## 6. Athletes and world data (F4, W1, C1, C2, C6, P1)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/World/AthleteStats.gd` | 139 | The legacy athlete; since F4 a subclass of `AthleteData` holding legacy-only fields, position evaluations and `SkillTotal` | Done in F4 (decision 21: evaluations not ported); archive with the legacy scenes (R7/P4) | F4 |
| `Scripts/World/PlayerChoiceState.gd` | 43 | UI selection of nation, club and team; random pick (continent, then nation) | Replace. The uniform continent-then-nation pick (lines 36–38) was the Antarctica bias (fixed in G0, 2026-12-03) | G0, G1 |
| `Scripts/World/NewMatchData.gd` | 73 | Random match setup: gender, home side, serving side | Replace | G0 |
| `Scripts/World/GameWorld.gd` | 276 | World container. `LoadText` and `split` parse `nationsAndPop.txt`; `SimulateDay` collects fixtures; `CreateYearlyTournaments` only prints; `UpdateWorldRankings` sorts | Port the text loader into W1; Replace the rest | W1, C1, C6 |
| `Scripts/World/Nation.gd`, `Scripts/World/Continent.gd` | 39, 9 | Nation and continent resources | Replace | W1 |
| `Scripts/World/NationalTeam.gd` | 17 | Extends the new `TeamData` with `SelectNationalTeam` | Replace | W5 |
| `Scripts/Tournament.gd` | 91 | Round robin with a bye, home teams, past winners, ranking seeding | Reference for the round-robin logic; Replace the resource type | C2 |
| `Scripts/ScheduledMatch.gd` | 21 | Scheduled match resource | Replace | C1 |
| `Scripts/SavedCareer.gd` | 27 | Saves a `GameWorld` resource to `user://save_test.tres` | Replace with an ID-based, versioned format | P1 |
| `Scripts/Logs/MatchLog.gd` | 3 | Empty resource | Archived 2026-12-05 | P4.1 |

## 7. Menus, career and calendar UI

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

## 8. Match UI (R6, G5, M9)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scenes/MatchScene/MatchUI/PreMatchUI.gd` (+ `.tscn`) | 243 | Pre-match flow: intro, lineups, substitution, start options | Keep for G5 | G5 |
| `Scenes/MatchScene/MatchUI/TeamChoice.gd` | 195 | Team choice | Replace | G1 |
| `Scenes/MatchScene/MatchUI/PostMatchUI.gd`, `MatchStatistics.gd`, `PlayerStatsTable.gd`, `PlayerStatsRow.gd`, `PlayerStatsViewer.gd`, `StatsTable.gd`, `PassingStatsRow.gd` | 34, 75, 149, 50, 12, 7, 46 | Stats screens. Only passing is implemented: perfect, good, poor and error per set, a rating of (3·perfect + 2·good + poor) / attempts, and a filter by set. The serve, set, attack and block tabs are empty. `PlayerStatsTable` lists ratings, not match stats | Use the new box score (decision 22); keep the layouts. Gap: per-set lines | G5, M9 |
| `Scenes/MatchScene/MatchUI/TeamTacticsUI.gd`, `ServeOptionsUI.gd`, `ReceiveOptionsUI.gd`, `BlockOptionsUI.gd`, `BlockingIndividualUI.gd` | 82, 33, 183, 72, 73 | Tactic editors for serve, receive, set, attack and block | Rebuilt on the live screen as `LiveTacticsPanel` (R6.1), each edit a `MatchCommand`; the per-rotation block and receive layouts have no in-match command and stay with G4's system editor. Archive with the legacy match (R7) | R6, G4, R7 |
| `Scenes/MatchScene/MatchUI/MatchUI.gd`, `NameCard.gd`, `OnCourtPlayerUI.gd`, `TirednessBar.gd`, `CourtRepresentationUI.gd`, `ReceiverRepresentationUI.gd`, `TeamInfoUI.gd`, `Scenes/ScoreUI.gd` | 33, 90, 24, 17, 38, 36, 51, 111 | On-court and bench cards, freshness bar, 2D court and scoreboard | Keep; `CourtRepresentationUI` is a reference for R2 | R2, R6, M8 |
| `Scenes/MatchScene/MatchUI/DodgyTossUI.gd` | 160 | Coin toss and the serve, receive and side choices | Keep; the toss becomes a timeline event (R1) | R1, R6 |
| `Scenes/MatchScene/FrameStepper.gd`, `MatchUI/AthleteTacticsPickerUI.gd` (empty), `MatchUI/InteractWithOnCourtPlayerButton.gd`, `Scenes/sillydebug.gd`, `Scripts/AthleteDebugTextHolder.gd` | 36, 1, 6, 13, 28 | Debug and helper scripts | Archived 2026-12-05. The scenes lost the frame stepper, the state label and the 3D name labels; the Interact button's toggle moved into `OnCourtPlayerUI.gd` | P4.1 |

## 9. 3D match and presentation (R4, R5)

| File | Lines | What it holds | Decision | Chunk |
| - | - | - | - | - |
| `Scripts/MatchScene/Athlete.gd` | 303 | Athlete node: movement, dig platform, jump timing, transitions | Replace as a node; keep the model and animation hooks | R5 |
| `Scripts/MatchScene/CameraController.gd` | 245 | Camera rig (third-party; keep the name) | Keep | R4 |
| `Scripts/MatchScene/camera_control_gui.gd`, `fps_counter.gd` | 302, 27 | Camera GUI and FPS label (third-party) | Keep if R4 uses them; otherwise Archive | R4 |
| `Scripts/IKTarget.gd` | 7 | IK target stub, unused | Archive (docs/animation.md uses `ModifierBoneTarget3D` and markers) | V1 |
| `Scenes/MatchScene/*.tscn` (`MatchScene`, `Match Root`, `default stadium`, `net`, `ball`, `ballModel`, `Athlete/`, the match-UI scenes) | scenes | 3D match scene and assets | Keep the assets; Replace the scene shell | R4, R5 |

## 10. Test and experiment scenes (no chunk)

**Archived** on 2026-12-01 (decision 23): `Scenes/Lads.tscn`, `Scenes/makehumanTest.tscn` with `Scripts/makehumanTest.gd`, `Scenes/woman giving finger.tscn` (used only by `Lads`), and `Scenes/Fatness test.tscn` with `Scripts/Fatness test.gd`.

**Still in use, so they stay:** `Scenes/debugCube.tscn`, `debugCylinder.tscn` and `debugSphere.tscn` are debug markers in `Scenes/MatchScene/MatchScene.tscn`, and `Scenes/new new woman import.tscn` (with `.gd`) is the athlete model in `Scenes/MatchScene/Athlete/Athlete.tscn`. Archive the markers with the scene shell (R4). The model is a placeholder asset (decision 2).
