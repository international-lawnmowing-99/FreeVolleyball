# Changelog: Phase 1: Match engine

Changelog entries for this phase, moved from `CHANGELOG.md` (which is now the index: one summary row per chunk, linking here). Entries are history: see "How to read this file" there.

<a id="m1"></a>
### M1 · Rename rally roles
*done · 2026-11-30*

**Summary.** `RallyState` says `team_with_ball` / `team_without_ball`.

**Landed.** Done: `team_with_ball` / `team_without_ball`.

**Plan as written.** Replace `attacker`/`defender` in `RallyState` with `possessing_team` / `opponent_team` (or similar) and update all call sites. Pure refactor; F6 must still pass.

<a id="m1b"></a>
### M1b · Remove leftovers flagged in the process flow
*done · 2026-11-30*

**Summary.** Receiver, setter, attacker and blocker chosen by role and position; touches fly to real points.

**Landed.** Done.

**Plan as written.** Remove `_phase_trajectory` and `_choose_player_by_skill` (7 references) and replace them with role- and position-based choices. Serve, attack and block touches now fly to real points (serve target, a line-to-cross landing zone, a block deflection), so the receiver is whoever in the reception formation covers the serve's landing spot. Setter, fallback attacker and fallback blocker are chosen by role and rotation position; M5d–M5g replace these with behaviours.

<a id="m2"></a>
### M2 · Dig & transition loop
*done · 2026-12-01*

**Summary.** Rallies cycle through any number of attacks, with touch faults and a safety cap.

**Landed.** `DigAttempt` plays the first ball off an attack or block, and a ball the block sends back is covered by the attackers, so rallies now cycle until a dig misses, an attack errs, a kill block lands or a touch rule is broken (four touches, double contact; recorded as `fault` events). A cap of 25 attacks forces the next dig to miss. Seeded play gives about 80 % one-attack rallies, 16 % two, 3 % three; attack errors still ended most rallies until M2b/M2c. *Since:* M10b holds the current rates.

**Plan as written.** Add `DigAttempt`, then let the rally cycle dig → set → attack → block → (dig | cover) as many times as needed. Add a touch counter, four-touch and double faults, and a rally-length cap as a safety net. *Done:* the engine produces multi-attack rallies, and the rally-length histogram looks plausible.

- M2 question: Is it necessary to separate out digs from reception more generally. My preference is not to do so, but please let me know of the arguments for. I can see that deflections off a block change the reception skill, as the receiver can no longer rely on information gained from observing the spiker and must adjust to a new trajectory, but serves also clip the net. 

- *Answered 2026-12-01: one first-contact action (chunk M2d).* Serve reception and digs are the same action. What differs is how hard the incoming ball is, and that is a continuum (a block deflection or a net-cord serve takes away the read in the same way), so difficulty comes from the ball, not from the action type.

<a id="m2b"></a>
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

<a id="m2c"></a>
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

<a id="m2d"></a>
### M2d · One first-contact action
*done · 2026-12-01*

**Summary.** `PassAttempt` plays every first contact, its difficulty from the incoming ball; the box score still splits reception and dig.

**Landed.** `PassAttempt` plays every first contact and `DigAttempt` is gone. Difficulty comes from the incoming ball (`RallyState.incoming_flight`): speed less drag, read time, readability (serve 1, float wobble, spike 0.9, block 0.3, net cord 0) and spin; the athlete meets pace with `reception` and reading with `game_read`. Reaching the ball is a lunge plus running in the time left after reacting (measured from the reception formation for a serve). The aim moves from the setter to up-in-the-middle and the perfect/good tolerance widens as difficulty grows. Serves can now clip the tape and roll over (`net_cord` event). The record says `receive` for the first contact after a serve and `dig` otherwise; the only change to the M2b outcome set is that a reception can also be `not_reached`.

**Plan as written.** Merge `DigAttempt` into `PassAttempt` (or one new attempt that replaces both). Compute difficulty from the incoming ball: speed, time available to react, how readable it was (a serve's toss and approach or a hitter's arm read cleanly; a block deflection, a net cord or a float's wobble don't) and spin. Athletes may have two ratings that weigh differently with those inputs, for example reading/anticipation against handling pace. The target tolerance also follows difficulty: reception aims precisely at the setter, while on a hard dig "up and playable" counts as success. Who takes the ball (setters hidden from reception) stays with the role model. Statistics stay separate: the first contact after a serve is recorded as serve reception (with its reception grade), and every later first contact (off an attack, block, free ball or overpass) is recorded as a dig, so the box score keeps reception and dig lines apart even though the sim uses one action. *Done:* one attempt class handles every first contact; the outcome set from M2b is unchanged; tests cover a serve, a spike, a block deflection and a net-cord serve getting progressively harder; symmetry and determinism pass.

<a id="m2-1"></a>
### M2.1 · The failing outcome test
*done · 2026-12-11*

**Summary.** Spike errors were rare, not broken: `outcome_sets_test` plays seeded matches until it has seen every main outcome (3 to 15), and accepts an overpass attacked or reached for too early. Open: M10b.3.

**Landed.** `git bisect` (16fc2cd good, 93a4743 bad) put the first failure at 7ac3d42 (A1.1): teenagers now stand at their age's share of their adult height, which changes the generated squads, so seed 23's match (the only one of the three with a spike error) played differently. The rate did not change: over seeds 21-30 (full format, background, up to 200 rallies each) a spike error (an attack into the net or outside the antennae; one that lands out is `landing/out` and still an attack error in the box score) came in 0.25 % of attacks at 9922d74 (M10b), 0.30 % at 16fc2cd, 0.20 % just before A1.1 and 0.24 % now, about half a match's worth. A short calibration run (`--matches=6 --gaps=0`) gives attack errors of 9.4 % of attacks, inside M10b's 6-14 % band. So no engine change and no change to play. With about 1.5 spike errors expected in three matches, the fixed three seeds missed one about one time in five whenever anything upstream reshuffled them. `outcome_sets_test` now plays at least `MIN_MATCHES` (3) from `FIRST_SEED` (21) and then one more at a time until every outcome in `MAIN_OUTCOMES` and an overpass in play have shown up, up to `MAX_MATCHES` (15): a miss is then about one in 1,500. Seeds 21 on now take five matches (about 6 s, from 4 s); eight other starting seeds took three to five. Trying them showed a stale check: `test_ball_over_the_net_is_played_by_the_other_team` predated M3 and M6b, and failed on seed 401's rally 7, where the other team reached over the net for an overpass (`fault/attack_beyond_net`, rule 13.3.1). It now accepts the other team's dig, attack (M3) or fault, or a landing. That net and antenna faults are only about 3 % of attack errors is a calibration question, left as M10b.3 (decision 64). Tests: `outcome_sets` (12 passed) and the quick suite.

**Plan as written.** `outcome_sets_test::test_main_outcomes_all_occur` fails (no spike error in its 3 seeded matches, already at 93a4743): find whether spike errors became too rare or the test's seeds are too few. If an engine bug broke attack errors, fix it and show attack-error rates back in band; if spike errors are rare but present at the expected rate, make the test robust (more seeds or a short format, still quick) with a comment saying why. No retuning (decision 64).

<a id="m3"></a>
### M3 · Off-system play
*done · 2026-12-03 → 2026-12-04*

**Summary.** Snicks, five attack types, setter dumps, overpass attacks, second-ball chase and fallback, bad-set rescue, the dog shot. Open: M3.1.

**Landed.** Done, 2026-12-04; started 2026-12-03. Done: the snick (`AttemptResults.BLOCK_SNICK`): a ball that beats the block brushes the fingers 6 % of the time, 55 % when tooled; the flight is unchanged, the blockers touched it last, and the defence, which can't see it, judges it like any attack, so it may leave a snicked ball going out and lose the point. Attack types (`AttackAttempt.TYPES`): spike, controlled spike (72 % pace, 60 % of the error), tip (a soft ball over the hands into the short zone beside the nearest blocker), tool (the line through the outside edge of the nearest blocker's hands, followed until it is out) and recycle (a soft ball into the hands, which comes back for the attackers to cover). The hitter draws one by weight: the spike 1, the controlled swing rising with set difficulty, tip, tool and recycle only worth more with a block they can't go over (tool doubled when even the best hard line is behind the hands). Seeded play: about 75 % spikes, 12 % controlled, 7 % tips, 4 % tools, 2 % recycles, and a snick in about 2 % of blocks; first guesses for M10b. The attack type is in the timeline's details and the text printer. The setter dump is a decision (`RallyEngine._setter_dumps`): only a front-row setter whose role has `can_dump` (now on in the built-in setter role), never a libero, off a pass that arrives on their side within 1.5 m of the net and above the tape; the chance is 0.6 × dump rating × tightness × how open the short zone looks from the setter's noisy read of the blockers and defence. The dump is a tip from where the pass arrived, judged with `dump`, recorded as an attack with `dump` in its details: about 2 % of attacks in seeded play. An attackable overpass can now be attacked (`_plan_overpass_attack`): a front-row hitter whose block spot is within 2 m along the net and who can reach the ball 0.5 m into their own side, at least 0.2 m over the tape, takes it with a chance from 0.5 rising with game_read; the overpass's record is cut to end at that contact. Attackable overpasses are rare in seeded play (about one in 300 first contacts), so this is tested on a built ball. *Decision 40(e) done, 2026-12-04:* a hitter more than 0.5 m late for the best point of a bad set (about one set in 70 in seeded play; a jump's drift covers less) can't take it (`RallyEngine._hitter_misses_set`, from the set's new `hitter_late_by`). Then another hitter who can get there in time attacks it (from where they stand, run and jump, `SetAttempt.choose_contact`); else whoever can get to it highest between the tape and their jump-set reach (back-row players only behind the attack line) rolls or pushes it over as a controlled attack at 70 % of their spike (a down ball); else whoever can reach it plays a free ball over from there; else the nearest player does at full stretch. The record says which (`bad_set_rescue`: `other_hitter`, `down_ball`, `free_ball`), and the set's record ends where the ball was played. Seeded play: about 0.5 % of sets, mostly down balls; calibration bands unchanged. Tests: `tests/match/bad_set_test.gd`; `tools/replay/bad_sets.gd` counts set qualities, lateness and rescues. Block cover was already in place (M5g's cover spots by `cover_slot` while the attack is played, and a ball reflected off the block is dug by the attackers as cover), so no new work was needed for it. **Later:** the short bias of bad sets (decision 40(d)'s note). *Decision 40 (a, b) done, 2026-12-03:* the second ball goes to the setter if they can reach the pass with no more of a lunge than the manager's `TeamStrategy.setter_chase` (a hub slider and an in-match tactic), else down the manager's `setter_fallback` chain (the libero, the nearest player who can set it on their feet, anyone who can play it), judged from where each stood at the pass over its flight (MovementModel); a stand-in at the end of a long lunge, or a ball nobody can reach, goes over as a free ball (`AttemptResults.SET_FREE_BALL_OVER`, counted against the rally's safety cap); a set from a lunge loses up to 30 % of set skill; the second-ball player now runs to where the pass is really going. Seeded play: about 1.5 % of second balls go over free. Calibration moved: kills per attack 20.3 % → 16.6 % at gap 0, setting errors up (for M10b). Tests: `tests/match/second_ball_test.gd`. The dog shot (answered 2026-12-03: attacking the serve on the first contact, a team tactic): `TeamStrategy.dog_shot_rate` (the manager's `dog_shot`, a hub slider) is the share of easy serves the receiver sends straight back with a controlled shot from under the tape (legal under 13.2.4), more often the easier the serve, judged with the mean of reception and spike; the decision kind `dog_shot` lets a seat call it. A player named Kevin Rudd, and no one else, has a gift for it: a wider window, twice the tries and +25 to the shot (user, 2026-12-03). Tests: `tests/match/dog_shot_test.gd`. The attack type and the dump are now offered to the `DecisionProvider` (kinds `attack_type` and `dump`, the AI's draw first; the server's seats answer them too).

**Plan as written.** Add a sixth block outcome, **snick** (decision 19): a touch that leaves the flight as it was but makes the blockers the last to touch it, so a ball that lands out is the attackers' point. Its chance rises when the hitter aims at the block's edge (tooling the block), and the record keeps it for the stats and the replay (the referee is omniscient, so there is no video challenge: decision 26). Setter dumps become a decision, not the legacy 1-in-30 roll: the setter weighs the dump against the block and back-row defence it reads, its `dump` rating, how tight the pass is and whether it is front row. Docs/legacy-inventory.md §3 lists the other setting rules worth bringing over from `TeamSet.gd` (decision 20). Add free balls, down balls, overpasses (and attacks on them), setter dumps, dog-shot serve receives (there are TODO hooks in `_resolve_pass` and `_resolve_set`), and block-cover on soft blocks. Attack types are spike, controlled spike, tip, tooling the block, and recycling off the block.

<a id="m3b"></a>
### M3b · Perception and the threat model
*done · 2026-12-02*

**Summary.** `ThreatModel`: blockers judged at the block plane, noisy reads, stacking and committing; hitters aim at open space.

**Landed.** `simulation/tactics/ThreatModel.gd`. Blocker reachability is fixed: blockers are judged where the attack crosses the block plane, from the spot the threat model puts them in, with arm reach plus moving along the net in the time the set gives them (the plan never had blocker start positions, so every blocker had been measured from the centre of the net); going over the hands is the block's own check. The setter weighs options by a noisy read of their chance to score against the block (over the block counts most), sets faster than 10.5 m/s are out, and a hitter who just played the first ball isn't set fast. Blockers estimate threat as P(being set) x P(score), reading the setter through noise and this match's set history (`TeamMatchData.set_lane_history`), and stack, commit (middle on a big quick) or drop off. The hitter reads the block and defence through noise and aims at open space outside the block's shadow. Reads scale with `game_read`. No reachable blocker fell from about 70 % to about 45 % of attacks, double blocks are rare (3 %), and kill blocks rose to about 17 % of attacks; all for M10b to tune.

**Plan as written.** **Must also fix blocker reachability** (found in M2c): `SetPlayAnalysis.identify_reachable_blockers` drops a blocker whenever the attacker's contact height is above the blocker's `block_height`, and only allows `height / 3` of sideways reach with no time to move along the net, so in about 70 % of attacks nobody blocks (`no_reachable_blocker`). Blockers should be judged on whether they can get their hands into the ball's path at the block plane in time (move along the net, then jump), using the attack's flight (`RallyState.attack_flight`) rather than the contact height. Do this before M10b calibration. Hitting over the block is a big advantage, so both sides weigh it: the attacker (and the setter choosing an option) compares its contact height with the reach of the blockers who can get there, and the blocking team decides who to commit and how to set its defence knowing which hitters can go over it (decision 19). Blockers estimate each attacker's threat as P(score) × P(being set), shaped by pass quality, and use it to stack, commit or drop off. The setter's view of the options and the attacker's read of the block and defence are imperfect, scaled by `game_read`. The maximum set velocity (~10 m/s) limits which options can be reached. Set distribution preference (spread vs feed the best hitter) is a manager trait, and opponents adapt to it.

<a id="m3c"></a>
### M3c · Receiver choice per athlete
*done · 2026-12-02*

**Summary.** `ReceiverCall`: seam calls, collisions and "both leave it" from game read (communication and familiarity neutral until A2b).

**Landed.** `simulation/rally/ReceiverCall.gd` decides who takes a serve among the receivers the role resolver allows for the landing spot (`TeamReceiveStrategy.receiver_candidates_for_ball`). A serve well inside one receiver's area is theirs; one in the seam (the two nearest within 1.2 m of each other) is called by each of the two from their own read of the distances, off by an amount that shrinks with `game_read`. Agreeing calls decide it; a clash is sorted out by talking with a chance from communication and familiarity, else both going for it is a collision (one plays it, much harder) and both leaving it lets it land. Communication and familiarity have no data yet, so both are neutral (0.5) until A2b (F4 didn't add them).

**Plan as written.** Each athlete decides whether to take the serve. Collisions and "both leave it" become possible, with probabilities driven by communication, familiarity and game_read. A collision ends in one touch or none, never a simultaneous contact (decision 27, P7).

<a id="m4"></a>
### M4 · Finish the TeamStrategy split
*done · 2026-12-01*

**Summary.** Strategy logic split into per-skill modules with tests; `TeamStrategy` holds the manager's settings and a facade.

**Landed.** `TeamStrategy` keeps the manager's settings and a thin facade; each module owns its logic and constants and reaches siblings through `team_strategy`. Tests are in `tests/strategy/`, and `tests/framework/fingerprint_probe.gd` prints a seeded full-match fingerprint for checking that refactors (M5a–M5g) change nothing. The new tests found two bugs, fixed in a separate commit: the receive formation was looked up by `setter position − 1` although `default_receive_rotations` runs setter in 1, 6, 5, 4, 3, 2; and lineup selection fell back to "the first six in the squad" for about 70% of generated squads, because the capped position pools left no valid assignment (they now widen).

**Plan as written.** Move logic out of the 1,242-line `TeamStrategy` into the existing `TeamServe/Receive/Setting/Attack/Block/LineupStrategy` files, with a clear interface each. Add behaviour tests per module.

<a id="m5"></a>
### M5 · Drive rallies from roles
*done · 2026-12-01 → 2026-12-02*

**Summary.** Every rally decision reads `RoleResolver`; built-in 5-1, 6-2 and 4-2 systems (M5a–M5i, docs/role-model.md).

**Landed.** Expanded into M5a–M5i in [docs/role-model.md](docs/role-model.md): roles as bundles of independent behaviours.

**Landed.** M5a–M5i landed. Every rally decision (receive, second ball, attack options, block, defence, cover) reads `RoleResolver`. Lineups come from role fit into system slots, and position labels are gone from the sim. The editor offers built-in 5-1, 6-2 and 4-2 systems (`tests/system/system_rotations_test.gd` checks that they differ and validate) and edits a system as roles plus rotation exceptions.

**Plan as written.** Make `PlayerRoleDefinition.instructions_for()` decide receivers, setter, attack lanes, blockers and defensive slots during a rally, instead of the hard-coded `_attack_role_bucket`-style logic. *Done:* 5-1, 6-2 and 4-2 systems from the editor produce different, valid rotations.

<a id="m6"></a>
### M6 · Libero & rotation legality
*done · 2026-12-02*

**Summary.** `LiberoPlan` under the full FIVB libero rules, libero exchange, overlap and back-row attack faults.

**Landed.** `simulation/match/LiberoReplacement.gd`: AI designation by libero-role fit (one libero, or two when the squad is over twelve or `TeamStrategy.libero_count_preference` asks for two; the better passer first). Usage follows the FIVB rules in full (revised 2026-12-02 at the user's request): a `LiberoPlan` (`simulation/team/LiberoPlan.gd`, `TeamStrategy.libero_plan`) says, for receiving and for serving rallies, which libero plays and whom they replace, in priority order: a role, the weakest back-row passer, any back-row player, or a system slot. The AI uses one libero for the back-row middle, or with two liberos the passer when receiving and the defender when serving, swapping by libero exchange. The libero leaves before the front row, and before the service spot unless `RulesProfile.libero_may_serve`; only the replaced player or the other libero may replace a libero; a completed rally separates voluntary replacements, and a forced exit isn't followed by an entry before the next rally, plays `TeamMatchData.libero_role` with no system slot, comes off at set breaks, and `LIBERO_CHANGE` swaps the libero on court. Replacements are logged as `libero_replacement` match events, not substitutions; the replaced player can only return for the libero. A front-zone libero sets with the forearms (no lift fault, 75 % skill). New rule faults with their rule numbers: positional (overlap at the serve, `simulation/rules/RotationOverlap.gd`, serving team judged first), back-row attack (take-off in front of the attack line, `SpikeJump.takeoff_distance`) and an attack off a libero's front-zone finger set. The serving team now stands in rotation order at the hit (`serve_hit` stance) and moves to M5g's lane spots while the serve flies, because a switching system stood illegally. `RoleLineupValidator` reports overlaps in each rotation's serving and receiving formation. Seeded play: libero on court in about 76 % of team-rallies, no overlaps with built-in systems, about one back-row attack fault per 600 rallies. Tests: `tests/match/libero_rotation_test.gd`.

**Plan as written.** Add libero replacements, the restrictions on liberos setting with overhand fingers in front of the 3 m line, and back-row attack rules. Add overlap and rotation validity checks against `RoleLineupValidator`.

<a id="m6b"></a>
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

<a id="m6c"></a>
### M6c · Screening (rule 12.5)
*done · 2026-12-02*

**Summary.** Sight-line screening turns a screened serve into a fault; validator warning (nothing can trigger it until G4.2).

**Landed.** `simulation/rules/Screening.gd`: sight lines from each receiver's eyes to the contact point and along the flight, blocked by a serving player when they pass within 0.3 m of them below head height; a screen is two or more grouped players (within 1.2 m) that hide the hit and the flight until the ball has passed over them (the flight just before the net can never be hidden, so "up to the net" is read that way). `RallyEngine._check_screening` turns a screened serve into a serve fault (`fault_kind` "screening", rule 12.6.2.3). `SystemValidator` warns about a serving formation that screens a standard 5-1 reception; since M6 the serving team stands in rotation order at the hit and systems can't yet define a serving formation, so nothing can trigger it yet. With hands down, a standing group hides only a low serve (an underarm one) from close in front of the server; seeded play never screens and the fingerprint is unchanged. Tests: `tests/match/screening_test.gd`.

**Plan as written.** The serving team must not hide the server's hit, or the ball's flight up to the net, from the receivers. That includes players standing grouped, or waving their arms, jumping or moving sideways as the serve is hit. The rules engine checks for it at every toss by examining the serving side's rotation: where the serving team's players stand (rotation positions plus the team's serving formation from its system), against the server's contact point and the serve's flight to the net plane.

- **The check:** draw the sight lines from each receiver in the reception formation to the contact point and along the flight until it reaches the net plane. A screen is two or more serving-team players standing grouped across those lines, so that the receivers can see neither the hit nor the flight. If either is visible, it is not a screen (12.5.2). A screened serve that passes over the screen is a serve fault: point and service to the receiving team (12.6.2.3).

- **Avoiding it:** the AI's serving formations must not screen, and `SystemValidator` warns about a system whose serving formation screens in any rotation, so a human-built system from the role editor gets the warning before a match. The serve formation can still pull players aside for a server in a given rotation.

- **Hands:** serving-team players must not raise their hands above their heads until the ball has crossed the net (12.5.3). The sim never does this; the R5 animations must not either.

*Done:* a test builds a grouped formation in front of the server and gets a serve fault; a spread formation, or a group the sight lines miss, is legal; the validator flags a screening system; symmetry and determinism pass.

*Since:* G4.2 (2026-12-11): systems have a serving formation the manager edits, the rally stands the serving team in it, and the validator also checks an underarm serve (struck low, the one a standing group can hide), so an edited formation that screens gets the warning and, in play, the fault.

<a id="m6d"></a>
### M6d · Libero-set awareness (rule 19.3.1.4)
*done · 2026-12-03 · added 2026-12-03 at the user's request*

**Summary.** Hitters may miss a libero's front-zone finger set and commit the 19.3.1.4 fault.

**Landed.** Done, 2026-12-03. A libero in the front zone now sometimes keeps the finger set (`SetAttempt`: chance 0.1 + 0.25 × set/100, first guesses), which the set records as `libero_front_zone_overhand_set`. Before the attack the hitter may notice it (`RallyEngine._hitter_notices_libero_set`): the miss chance is 0.5 × (1 − game_read), up to doubled by score pressure (`PressureModel.pressure`) and × 1.5 in a transition (any attack after the first). A hitter who notices plays it from just under the tape as a tip (`libero_set_noticed` in the record); one who misses attacks above the net and `_attack_rule_fault` records `libero_front_zone_set_attack`, now naming rule 19.3.1.4 (13.3.6 kept as `also_rule`). Libero front-zone sets are rare in seeded play (none in four matches), so the tests force them. Tests: `tests/match/libero_set_awareness_test.gd`.

**Plan as written.** Once M3 models the real libero front-zone rule, hitters must notice whether the ball they are about to attack came from a libero's overhand finger set inside the front zone. A player who reads it correctly attacks below the net height (or plays it safe); one who doesn't sometimes attacks it above the net and commits the fault. The chance of missing it falls with `game_read` and awareness under pressure (M8), and rises with a fast transition. Record it as a rule fault naming 19.3.1.4.

<a id="m7"></a>
### M7 · Between-rally commands
*done · 2026-12-01*

**Summary.** `MatchCommand` queue (subs, timeouts, tactics, libero change, set lineup) under FIVB limits; AI timeouts and set reviews.

**Landed.** `MatchCommand` (substitution, multi-player substitution, timeout, tactic change, libero change, set lineup) is queued with `MatchSimulation.submit_command()` and applied at the decision point before the next rally, the team that lost the point first. `TeamSetLedger` holds the per-set limits (6 subs, 2 timeouts; now from F8's `RulesProfile`) and the FIVB re-entry rules, returning a reason string so M6 can add libero and rotation checks. Each set starts with a set break: substitutions are undone, AI teams pick their rotation via `TeamLineupStrategy.choose_rotation_for()` (`SetReviewStage`), humans may submit a `SET_LINEUP`, and first serve alternates (coin toss for the fifth set). `PointBreakStage` gives AI timeouts on opponent runs (docs/timeouts.md patterns, no RNG) and the planned 5-1 setter/opposite double sub when `TeamStrategy.plan_setter_opposite_double_sub` is on (off by default). Tactic changes are whitelisted (`MatchCommand.TACTIC_RANGES`); tactics and athlete roles are restored when the match ends. Applied and rejected commands are recorded in `match_events()` and the save; `TeamMatchStats` counts timeouts and substitutions. Timeouts had no effect on play until M7c. Calibration after M2 + M7 (40 matches): upset 25 / 12.5 / 12.5 / 0 / 0 %, side-out 34 / 35 / 34 / 26 / 23 %, about 1.6–2 AI timeouts per team per set, no AI subs.

**Plan as written.** Add a `MatchCommand` queue for substitutions (6 per set, re-entry rules), timeouts (2 per set) and tactic changes. The team that lost the point gets first chance to call a timeout. Add planned double-subs for the setter/opposite swap, libero changes, and a choice of new rotation at the end of each set. Wire up `PointBreakStage` and `SetReviewStage` for AI teams.

<a id="m7b"></a>
### M7b · DecisionProvider seam
*done · 2026-12-02*

**Summary.** Every in-rally choice goes through a `DecisionProvider` that may answer "pending"; optional serve clock.

**Landed.** `simulation/decisions/DecisionProvider.gd` (the AI: keeps the AI's choice) and `ScriptedDecisionProvider.gd` (answers from a queue, the stand-in for a manager). The engine always works out the AI's choice first, with the same random numbers, then asks the team's provider (`TeamMatchData.decision_provider`, `MatchSimulation.set_decision_provider`) about the serve plan, who takes the serve (or leave it), the set option, the attack's landing spot and the reacting blocker. Requests and answers are plain data. A pending answer stops the match (`MatchSimulation.awaiting_decision`, `play_point` returns `awaiting_decision`); `answer_decision()` queues the answer and the rally is played again from its start with the restored RNG state and set history, which a test shows gives the same match as answering at once. Manager answers go in `decision_journal`. The optional serve clock (`TeamMatchData.serve_clock_enabled`): a serve-plan answer with `elapsed_seconds` over 8 is a `serve_delay` fault (12.4.4). AI-only matches are unchanged (fingerprint identical). Simplification: "block commitment" is the choice of the reacting blocker; the threat model still decides stacking and drop-offs. Tests: `tests/match/decision_provider_test.gd`.

**Plan as written.** Route every in-rally choice (serve plan, receiver, set choice, attack type, block commitment) through a provider interface. The AI implementation is the default; a human "arcade" provider is a later experiment. **Optional serve clock:** when a human makes a serve decision, they can turn on a timer that mirrors the 8-second rule (12.4.4). It times only that decision, and if it runs out the serve is a fault (point and service to the opponent). It is off by default, and nothing else between rallies is timed (decision 25). **Multiplayer seam (multiplayer seam 3):** let a provider answer "pending" so the engine can stop at a decision point and resume later, rather than blocking.

<a id="m7c"></a>
### M7c · Timeout effect model
*done · 2026-12-01*

**Summary.** Hidden per-save timeout effect drawn at new game, applied to the next rally by rejection sampling.

**Landed.** `TimeoutEffectModel` (a Resource) is drawn once at new game (`SimulationWorldState.ensure_hidden_traits`, via `WorldBootstrapStage` when given the new game's RNG): normal, mean +0.5 pp, sd 1.5 pp, clamped −3…+5. It is stored in the new `WorldSaveData` (save as binary `.res`; text rounds floats) and in `MatchSaveData`, and never redrawn. Matches take it as `MatchSimulation.timeout_effect` (default: no effect). It applies only to the rally after the timeout, at full strength for runs ≤ 3 and margins ≤ 3, fading to zero by a run of 7 or a margin of 8, times `level_factor`. It is applied by rejection: with probability effect / (1 − q) the rally is re-simulated until the favoured team wins it (q = that team's phase win rate so far), so every rally shown is a real one and a zero effect draws no extra random numbers. The box score records side-out before and after timeouts and after runs of 3+ with no timeout; the harness reports them (`--timeout-effect=PP`). First report with a zero effect (40 matches, after M2b): the calling team sided out about 30 % in its last 4 receives before a timeout and 49–57 % straight after (35 % at gap 30), much like after runs with no timeout (38–58 %) and its overall side-out (48–55 %). Fatigue recovery at a timeout came with M8. The harness default is now 6 matches per gap (about 110 s) since M2b made rallies longer.

**Plan as written.** Implement the hidden, per-save timeout effect described in docs/timeouts.md. *Done:* the M10 harness reproduces the "sideout looks better after a timeout" pattern even when the drawn effect is zero, and a test checks the drawn value is stored in the save and reused.

<a id="m7d"></a>
### M7d · Forced removals, incomplete teams and default (rules 6.4, 15.7, 15.8, 17.1, 19.4)
*done · 2026-12-02*

**Summary.** Forced-removal chain: legal sub, exceptional sub, recovery, incomplete set or match, default.

*Since:* A3b (2026-12-12) forces injured players off through this chain from real in-match injuries, and a serious injury skips the 3-minute recovery; the command remains for illness and tests.

**Landed.** `MatchCommand.forced_removal(slot, key, reason)` (injury, illness, expulsion, disqualification) is the test-only stand-in for A3b and P6. `simulation/match/ForcedRemoval.gd` runs the chain: a legal substitution (best role fit), an exceptional one (outside the limit, counted in `TeamSetLedger.total_substitutions()`, player barred for the match), one 3-minute recovery per player for injury or illness, else incomplete for the set or the match (`MatchSimulation.declare_incomplete`, `Score.concede_set/concede_match`: the opponents get what they need, the incomplete team keeps its points). A removed libero hands over to the other libero or a re-designated player. `TeamMatchData.out_for_set` (expelled, cleared at the set break) and `out_for_match` (everyone else removed) feed substitution, lineup and AI bench checks; starters out for the match are replaced by role fit before a set, and a team with fewer than six eligible players then loses the match, or by default (0–3, every set 0–25) before the first rally. Events: `forced_removal`, `incomplete_set`, `incomplete_match`, `default`. Tests: `tests/match/forced_removal_test.gd`.

**Plan as written.** Extend `TeamSetLedger` and `MatchSimulation` so a player can be forced off: injured or ill (A3b), expelled or disqualified (P6). The team then goes down the rules' chain until one step works:

1. **A legal substitution** within the set's limits and the re-entry rules (15.6).

2. **An exceptional substitution** (15.7, 15.8): any player not on court, except the liberos and their regular replacement player, may come in beyond the limits. It counts in the set's total of substitutions but not as a regular one, and the player who left may not return in the match. An injured libero is re-designated instead (19.4).

3. **For injury or illness only, a 3-minute recovery** (17.1.2), at most once per player per match.

4. **Otherwise the team is incomplete** (6.4.3, 7.3.1): it can't keep six players on court. It loses the set, or the match if it can't field six eligible players for the next set either (an expelled player may return in the next set; a disqualified or exceptionally replaced one may not). The opponent is given the points, or the points and sets, it needs to win; the incomplete team keeps what it had. This covers the case where a team runs out of eligible substitutes through injuries and sanctions.

**Default** (6.4.1, 6.4.2) is the same at match start: a team that can't field six eligible players, or refuses to play, loses 0–3 with every set 0–25. C2 records it as a normal result with those scores, so tie-breakers use them. *Done:* tests force each step of the chain (legal substitution, exceptional substitution, recovery, incomplete for the set, incomplete for the match) and a default at match start, and the score and `MatchResult` follow rule 6.4. A test-only removal command stands in for injuries and sanctions until A3b and P6.

<a id="m8"></a>
### M8 · In-match fatigue, momentum and pressure
*done · 2026-12-01*

**Summary.** `JumpDecayModel` load and recovery, score pressure, capped momentum, AI fatigue substitutions.

**Landed.** `JumpDecayModel` (simulation/athlete) is the two-phase model: 60–85 near-free max-effort jumps by stamina, then a sigmoid elastic loss (up to 12 %) and a slow exponential strength loss; rest clears load exponentially over hours (tau 1–2 h by stamina), one curve for timeouts, set breaks, the bench and days between matches. `LoadTrackingStage.rally_load()` reads committed rallies (spike, each blocker, jump serve = 1; set 0.5; dig/receive 0.2), so M7c re-simulations count once. `MatchConditionTracker` keeps each athlete copy's fresh ratings and, before every rally, writes base × fatigue × pressure × momentum onto the copy, so the rally engine is unchanged and the club's athletes are never touched. `PressureModel` adds score pressure (late and close, set point, deciding set) scaled by composure (game reading for now; serve hit hardest, up to 12 %) and a small capped momentum for a team on a run (not reset by timeouts, so M7c stays the only timeout effect). Load comes in with `set_starting_load()` and goes out as `PlayerMatchStats.jumps` and `end_load`. AI decisions see fatigue-only ratings; `PointBreakStage.decide_fatigue_substitution()` takes a tired starter (capacity < 0.93) off for a bench player at least 3 % better for the position and brings them back once rested, within the M7 ledger. Calibration before → after (30 matches): weaker team's point share 49.9/44.7/41.0/36.5/31.8 % → 49.3/47.4/40.0/37.2/32.8 %, side-out about 1 pp higher, 40–58 max-effort jumps per team per set, no AI fatigue subs (starters stay better than the bench; fatigue only bites in long five-setters).

**Plan as written.** Add per-touch load (`LoadTrackingStage`) using the two-phase `JumpDecayModel` from the process flow: the first ~60–85 max-effort jumps are close to free, then elastic capacity falls off sigmoidally, followed by a slow exponential strength loss. Add a stamina recovery curve between sets and matches, and score-pressure/nerves modifiers. AI subs should use them.

<a id="m9"></a>
### M9 · Box score & stats
*done · 2026-11-30*

**Summary.** `MatchResult` per player and team, reconciled with the score. Open: M9.1.

**Landed.** Lives in `simulation/stats/`. `MatchStatsRecorder` reads each finished rally's event log into a `MatchResult` resource; `MatchSimulation.build_match_result()`. Points are credited from the rally's point winner, so the box score always matches the score. Digs were counted from M2's `DigAttempt` records; since M2d every first contact that isn't a serve reception counts as a dig. The first box scores showed that a failed spike and a stuff block both gave the point to the attacking team (side-out about 95 %); that is fixed. Attack errors then ran near 50 %, so side-out was about 35 %; M10b has since tuned the engine (side-out about 65 % at an even gap).

**Plan as written.** Track per-player kills, errors, attack %, aces, reception grades, blocks and digs, and per-team side-out % and break-point %. Store a `MatchResult` resource. *Gap against the legacy stats screen (decision 22):* legacy kept reception counts per set and let the viewer filter by set; `MatchResult` has match totals only. Add per-set lines when G5 needs the filter.

*Since:* M9.1 (2026-12-11) added per-set lines (`MatchResult.set_lines`) and the box score's set filter.

<a id="m9-1"></a>
### M9.1 · Per-set box-score lines
*done · 2026-12-11*

**Summary.** `MatchResult.set_lines`: each set's counts, from both match models, summing to the totals; the box score has an All / Set N filter.

**Landed.** `simulation/stats/MatchResult.gd` holds `set_lines`, one `MatchResult` per set (`set_number` 1, 2, …; `set_scores` that set's score, empty while it is played; `winner_slot` its winner). A set's line is the totals less a snapshot of the totals at the set's start (`mark_set`, `refresh_set_lines`), so the totals are the sum of the sets by construction and the counting code is untouched; the snapshot covers `PlayerMatchStats.COUNT_FIELDS` and `TeamMatchStats.COUNT_FIELDS` (new lists of every count), rallies, contacts and rally time. The M8 load figures (`jumps`, `end_load`) stay match-only. `MatchStatsRecorder` marks the set from each rally's `set_number`, each command or sanction event's `set` and each penalty point's set (`record_penalty_point(winner, set_number)`, which `MatchSimulation` now passes), so a timeout called before a set's first rally counts in that set. The quick model fills the same lines (`QuickMatchStats.begin_set`, called per set by `QuickMatchModel._play` when it draws statistics; nothing draws from an RNG, so scores are unchanged). Versioning: `MatchResult.schema_version` (`SCHEMA_VERSION` 2); the field defaults to 1 so a saved result from before M9.1 (no such field, no set lines) loads as version 1. No save holds a `MatchResult` today (scouting keeps its own aggregates), so the round trip is tested through `ResourceSaver`. The box score (`presentation/career/BoxScoreView.gd`, now a VBox with `filter` and `table`) has a row of All / Set 1… buttons above the table, as the legacy stats screen's set selection, hidden for a result without set lines; the choice stays while the live screen refreshes it, and it is on both the live screen's Stats and the watched match's Match tab. Screenshot: `tools/career/hub.gd --live=70 --stats-set=2`. Tests: `tests/match/set_lines_test.gd` (every count is listed; detailed and quick totals equal the sum of their sets, team and player; hand-built records, timeouts and penalties go to their set; the open set refreshes; a save round trip and an old-style result; the filter). Fingerprints unchanged.

**Plan as written.** Per-set box-score lines, for a by-set filter like the legacy stats screen (decision 22): recorded alongside the match totals (which must equal the sum of the sets), in both match models where cheap, kept through save/load and versioned, with an All / Set N filter on the match stats screen.

<a id="m10"></a>
### M10 · Calibration harness (report only)
*done · 2026-12-01*

**Summary.** `tools/calibration/run_calibration.gd` reports rates by strength gap.

**Landed.** `_newhierarchy/tools/calibration/`; run `godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd` (`-- --large` for 60 matches per gap). Gaps 0/5/10/20/30 rating points, set exactly by shifting each squad's ratings about their common mean; match i uses the same squads and seed at every gap. First report (40 matches, base seed 10000): upset rate 62.5 / 25 / 12.5 / 12.5 / 0 %; weaker team's point share 51.8 / 47.1 / 43.0 / 38.2 / 30.0 %; side-out about 29–32 % at every gap; kill % about 30, attack error % about 60, blocked about 8; aces and service errors 0 % (the serve never fails or scores); reception error 2.5–12.5 % rising with gap; 4.4 contacts and 3.6 s ball time per rally; digs 0 (no `DigAttempt` until M2); about 150 rallies a match at gap 0.

**Plan as written.** Simulate N thousand matches between known-strength teams and report side-out %, ace/error rates, kill %, rally length and the upset curve against strength gap, all broken down by strength gap. No targets and no failing test yet: the point is to see how each later chunk moves the numbers. *Done:* one headless command prints the report from a fixed set of seeds, built on the M9 `MatchResult` stats.

<a id="m10b"></a>
### M10b · Calibration target bands
*done · 2026-12-04*

**Summary.** `calibration_bands_test` fails outside elite men's bands; the engine is tuned to them. Open: M10b.1, M10b.2.

**Landed.** Done, 2026-12-04, first pass. `tests/match/calibration_bands_test.gd` plays 6 seeded matches at gaps 0 and 20 and fails outside the bands: even teams side out 60–71 %, kill 40–55 % of attacks, 6–14 % attack errors, 7–15 % blocked, aces 3–10 % and service errors 9–19 % of serves, reception errors 2–9 %, blocks 8–17 % of points; at a 20-point gap the stronger team sides out 5+ points more, the weaker still about half the time, wins 38–48 % of points and rarely the match. Tuned from blocks 35 % of points, kills 17 % and side-out 51 %: the block's roll ceiling is 0.8 of its rating, and it beats the attack into three bands (a deflection to its own defence, a reflection past 2×, a kill block past 4×); digs of attacks need the defender within 0.3–0.9 of their reach (serves 0.9–1.7), which no longer lets a lunge get to nearly every spike; attack readability 0.6; attack execution error down a fifth and serve error up a fifth; receivers misjudge in/out half as much and sort out seam calls more often (both had left about one serve in twenty to land). Full report (10 matches per gap): side-out 65.6 / 64.1 / 64.9 / 64.2 / 62.9 %, kills 47 %, blocked 11 %, aces 6 %, service errors 14 %, upsets 60 / 40 / 10 / 0 / 0 %. `tools/replay/dig_profile.gd` breaks down what each block result led to. Still open: side-out and transition attacks differ only through the set (51 % against 43 % kills), and the bands are elite men's for every world.

**Plan as written.** Do this only once the gameplay chunks (M2–M8) are in. Commit target bands as a curve against strength gap, not single numbers: men's elite side-out ≈ 65–70 % for evenly matched teams, falling for the weaker team as the gap grows (but staying high, since receiving is an advantage), plus an upset rate at each gap. Fail the test when results drift outside the bands, then tune the engine to fit.

<a id="m11"></a>
### M11 · Fast-sim fidelity
*done · 2026-12-02*

**Summary.** `QuickMatchModel`: rotation-aware logistic side-out fitted to the detailed engine, about 4 ms a match.

**Landed.** Done, first version; needed per decision 39. `simulation/match/QuickMatchModel.gd`: point by point and rotation-aware, side-out chance from a logistic curve of the receiving six's passing and front-row attack against the serving six's server, block and defence, fitted to the detailed engine by `tools/calibration/fit_quick_model.gd` (3,492 rallies: bias -0.026, slope 0.020, 49 % side-out at an even gap). About 4 ms a match. On fresh pairings it agrees with the detailed winner in 10 of 12 and plays slightly more sets (4.2 vs 3.7), so it separates teams a little less than the engine; refit after M10b (done 2026-12-04 with M11b: side-out 64.5 % at an even gap, bias 0.599, slope 0.0084). `SeasonRunner.quick_play` and `policy_play`. Tests: `tests/match/quick_match_test.gd`.

**Plan as written.** Build this only if P2 shows detailed simulation of every match is too slow. It would be a statistical match model (point-by-point, rotation-aware, driven by aggregated team ratings) fitted to M10's output. *Done:* the distributions match within tolerance, and the season time budget is met.

<a id="m11b"></a>
### M11b · Quick-model statistics for scouting
*done · 2026-12-04 · added 2026-12-04 at the user's request*

**Summary.** `QuickMatchStats`: per-player box scores from quick matches that reconcile with the score. Open: M11b.1, M11b.2 (both since done).

**Landed.** Done, 2026-12-04. `simulation/match/QuickMatchStats.gd`: `QuickMatchModel.play_result()` plays the same match as `play()` (the same set scores; the statistics draw from their own RNG) and returns a `MatchResult` with every player's line. For each rally the quick model has decided, it draws a short story (serve, reception grade, each attack and how it ended, who set, blocked or dug it) from the players' ratings and their system slot's role (the starting six are in slot order; a custom role falls back to a guess from the six), with the bench's best libero passing and digging for the back-row middle, and redraws until the story ends with the quick model's winner, so the box score reconciles with the score (every point has a cause; side-outs, aces, kills and errors add up). `tools/calibration/quick_stats.gd` plays the M10 harness's pairings both ways and prints the rates by role and strength gap side by side; tuned on 16 matches at gaps 0 and 20 to within a few points of the detailed engine (kills about 50 %, middles about 60 %, attack errors and blocked about 9 % each, aces about 5 %, service errors about 14 %, 84 % of receptions perfect or good; attacks, receptions, blocks, digs and assists per set by role). The quick model's side-out curve was refitted on the way (M11 asked for it after M10b): 64.5 % at an even gap, not 49 %. In the career, `SeasonRunner.quick_play` counts a box score for watched clubs only (`watched`, `on_result`), the play policy no longer plays a scouted club's matches in detail, and the club competitions (C4) count for the human club and the scouted ones (`CareerLoop._watched_clubs`). Tests: `tests/match/quick_stats_test.gd`. **Not done:** national-team matches count nothing (who would watch them is a question for the user; *since* M11b.1, 2026-12-10); setting errors aren't drawn (*since* M11b.2, 2026-12-05).

**Plan as written.** The quick model (M11) gives only set scores, so G3's scouts have nothing to count in cups, club and international competitions, or (today) any other quick-model match. Make it also produce per-player box-score lines (serves, aces, service errors, receptions by grade, attacks, kills, errors, blocked attacks, assists, blocks, digs) consistent with its point-by-point play and each player's ratings and role, cheaply enough for a world's season. Then G3's scouts can report from any match, and a scouted club no longer needs its matches played in detail (`SeasonRunner.policy_play`'s `scouted`). *Done:* over seeded seasons the quick model's per-player rates (kill %, reception grades, aces and blocks per set) fall within the detailed engine's bands by role and strength gap (M10b), and scouting reports come from quick-model matches.

<a id="m11b-1"></a>
### M11b.1 · Box scores for scouted national-team matches
*done · 2026-12-10*

**Summary.** A national-team match gets a box score when a watched club (the human's or a scouted one) has a player in either squad, none otherwise (decision 71).

**Landed.** `InternationalCircuit.quick_play()` takes the watched clubs (club id -> true) and an `on_result` Callable, as `SeasonRunner.quick_play` does for clubs. A club has an interest in a national-team match when one of its players is in either squad, second teams included (docs/done-when.md's Q2): the watched clubs' players are gathered once per Callable (club squads don't change during a competition) and each match reads the two squads as they were called up (C5.4). Such a match is played with `QuickMatchModel.play_result()`, the same set scores as `play()`, and its box score goes to `on_result`; every other match, and every match when no club is watched or no Callable is given, is played as before with no box score drawn. `CareerLoop._on_international()` passes `_watched_clubs` and records the counts with the scouts' reports after the competition, in game-key order so worker threads can't change the reports' order. Results don't change for the same seed. Tests: `tests/competition/international_circuit_test.gd` (a box score for each of Italy's matches when an Italian international's club is watched, none for a match without its players, none when nobody watches, the same scores either way, second teams included), `tests/world/scouting_test.gd` (a VNL in a career adds to the scouted club's internationals' reports, and only national squads' players are counted).

**Plan as written.** Box scores for national-team quick matches that at least one observing club has an interest in (decision 71); none when nobody is scouting. Clubs' matches have this already (`CareerLoop._watched_clubs`).

<a id="m11b-2"></a>
### M11b.2 · Setting errors in quick-model box scores
*done · 2026-12-05*

**Summary.** The quick story draws setting errors from the setter's rating and the ball's quality, close to the detailed engine's rates.

**Landed.** `QuickMatchStats._attack_step()` first asks whether the set goes wrong: logistic of `SET_ERROR_LOGIT` (−5.9) + `SET_ERROR_SLOPE` (−0.18) per point of the setter's `set` rating against the match's mean skill + `SET_ERROR_QUALITY` (−1.5) × (quality − 1), for whoever sets (the setter most of the time, else the libero or another player; nobody when the hitter sets themselves). A setting error ends the rally for the other team, counts on the setter's line (`setting_errors`) and as an opponent error, and no attack is counted. `tools/calibration/quick_stats.gd` now prints setting errors per set by role. Measured over 40 matches per gap, detailed | quick, setting errors per team per set: even teams 0.10 | 0.10; at a gap of 20 the strong side 0.03 | 0.03 and the weak 0.45 | 0.31 (its setter 0.34 | 0.18; the quick libero errs a little more often instead). Tests: `tests/match/quick_stats_test.gd` (the reconciliation now counts setting errors; a weaker team's sets go wrong more often).

**Plan as written.** Setting errors in quick-model box scores.

<a id="m12"></a>
### M12 · Player movement: learn from the legacy code
*done · 2026-12-03 · added 2026-12-03 at the user's request*

**Summary.** `MovementModel` shared by planner and engine; every toucher is at the ball; planned paths in the timeline (docs/movement-review.md).

**Landed.** Done, 2026-12-03: all six changes and the playback waypoints; see the doc's progress section.

**Landed.** Comparison written, 2026-12-03: [docs/movement-review.md](docs/movement-review.md). Legacy lesson: plan each run-up and jump backwards from when the ball arrives. Four causes of R2b's gap, six proposed changes and four questions. **Agreed 2026-12-03:** yes to all four questions (arrive early and wait; the starting values, with a lunge or dive extending reach at a cost to the touch; the sim tells a shuffle from a run; the order 3 and 4, then 1 and 5, then 2, then 6). **Changes 3, 4, 1 and 5 done** (2026-12-03): the timeline records players at each contact, the passer recovers from the contact, whoever plays a ball is at it (the hitter's approach planned backwards from the hit, the server's sequence ending at the serve's contact), so every toucher is at the ball; the measure is now the speed they needed to get there (`tools/replay/touch_gaps.gd`; tables in the doc), which change 2 must bring within reach for hitters and blockers. Results barely moved (12 matches at gap 0: kills 33.3 % vs 33.7 %, blocks 33.4 % both). Also fixed: M6d's under-the-tape attack now lets the set drop along its own path. Tests: `tests/replay/touch_positions_test.gd`. **Change 2 done** too: `simulation/physics/MovementModel.gd` (reaction, acceleration to top speed, shuffle or run, a lunge that costs the touch) is shared by the planner and every reach the engine judges, only hitters who can get to their approach in time are set, and the approach spans the pass and the set; the median hitter now needs 3.1 m/s, not 6.6. Calibration moved: blocked 22.6 % → 24.5 %, reception errors 4.2 % → 8.2 %, aces 8.8 % → 11.4 % of points (for M10b; numbers in the doc). Tests: `tests/physics/movement_model_test.gd`. **Change 6 done** too: receivers move on their read of the serve (in or out first). Waypoints done as well: the timeline carries each player's planned path between contacts and the playback follows it.

*Since:* M15 stopped putting whoever plays a ball on it: they get there by their own plan, or stretch for it, or miss it.

**Plan as written.** Before fixing movement (R2b found players metres away from the ball at their own touches), examine how the legacy code moves players: `Scripts/MatchScene/Athlete.gd` (movement, dig platform, jump timing, transitions) and the state machines in `Scripts/State/Athlete/` (pass, set, spike with its run-up, block, defend, cover, free ball, transition, chill), and write down what each does well or badly against the new `PlayerMovementPlanner`. Take into account what has been decided since: movement belongs in the sim and is decided there, with every random roll through the injected RNG, and graphics only read the record (AGENTS.md rules 2–4; the legacy nodes move themselves every frame, which the sim must not copy, and docs/animation.md §1 notes their hands chase the live ball); positions are planned in team-relative space and converted only through `CourtGeometry` (never flip x alone or use `abs(x)`), and the symmetry test must keep passing; behaviour comes from roles (M5, [docs/role-model.md](docs/role-model.md)) and perception (M3b), so a player moves on what they read, not on the true ball; the spike contact comes from the jump physics and the hitter adjusts to an imperfect set ([docs/spike-contact.md](docs/spike-contact.md)); reachability is judged by moving then jumping in the time available (the M3b blocker fix); and the replay must let a presentation place each athlete at a contact without accumulated state (docs/animation.md §2's contact planner works backwards from known contacts, docs/replay-viewer.md §2's playback is a pure function of time). Decision 21 applies by analogy: take the model, not the node. *Done:* a written comparison (a short doc in `docs/`) and a list of changes for the movement planner, agreed with the user before the code changes.

<a id="m14"></a>
### M14 · Decoy runs, momentum and the dead ball
*done · 2026-12-14*

**Summary.** Every hitter runs their own approach; players carry momentum and can't change course in the air; replays cut the 15 s between rallies short.

**Landed.** Reported by the user from the 2D replay: off-ball hitters bunched on one spot, turned round instantly, and the wait after each point was about 15 s.
- *The bunching* was a bug: `TeamReceiveStrategy.receive_transition_local` sent every hitter to the run-up start of the set the setter would choose, so on a quick set they all met there. Now only that hitter does. In `PlayerMovementPlanner`, every hitter with a set option (`ctx.set_options`) goes into their own approach while the pass flies, the passer included (decision 96). While the set flies, a hitter it isn't for runs on as if it were theirs: one already off the ground when they can read the set (a quick middle) jumps as a decoy and covers once down (`_decoy_plan`); the others pull up and brake into their cover spot.
- *Momentum* (`MovementModel`, `PlayerTrack.motion`): a new ground plan carries the last one on through the player's reaction, and a player who has taken off waits until they land plus `LANDING_RECOVERY` (0.2 s). Then they carry their speed on if the new goal is within about 45° of their heading, or brake at 10 m/s² (sliding on) and set off from standing. The engine's reach uses the same rules: `RallyEngine._distance_to_ball` adds what a player in the air or running the wrong way loses (`MovementModel.reach_moving`, `PlayerMovementPlanner.motion_at`), so the digger chosen and the touch chance match what the replay can show.
- *The dead ball*: `MatchPlaybackController` shows 1.5 s of a gap after a point, timeout, substitution or set break (`dead_ball_hold`), then jumps to 1.5 s before the next event so the server's run-up still shows. The match clock, seeking and `state_at()` keep the real gaps.
- Tests: `momentum_test` (new), `playback_controller_test` (the dead ball), `receive_strategy_test` (someone else's quick set). Every quick and slow test passes; `calibration_bands_test` holds. Every seeded match changes.
- Measured with `tools/replay/teammate_gaps.gd -- --matches=2 --seed=7` (team-mates within 0.5 m): after a reception, 30.4 % of samples before and 19.8 % after; over all samples, 17.2 % before and 10.8 % after. After a set the share rose from 16.6 % to 23.9 %. The decoy runs show that the middle's quick and the back-row pipe share the centre lane, and that the quick's contact is on the setter's spot (M14.1).

*Since:* M14.1 gave the quick and the pipe their own lanes; after a set the share is now 11.9 %.

*Since:* M15 replaced `PlayerTrack.motion`'s nested functions, `motion_at` and the jump recovery plan with `PlayerMotion`, and fixed the dead-ball jump, which skipped every rally after the first.

**Plan as written.** Players who don't attack shouldn't bunch: they start their attack runs even when they aren't the chosen hitter, with defined target areas, and adjust to each other. Turning round to cover isn't instant: players have momentum to overcome, and one who has jumped stays on their trajectory until they land. The long wait after points (about 15 s) should go.

<a id="m14-1"></a>
### M14.1 · Lanes for the quick and the pipe
*done · 2026-12-14*

**Summary.** The quick is hit in front of the setter's target and the pipe a lane apart, both following the setter's target; blocks are played by a blocker who reaches the ball.

**Landed.**
- *Lanes* (`TeamAttackStrategy.centre_lane_z`): the middle's quick is hit `QUICK_FROM_SETTER` (1.0 m) in front of the setter's target, towards position 4, and the pipe `PIPE_FROM_QUICK` (1.6 m) on the other side of the quick's lane. With the default target (1.7 m off the net, centre) that is z = +1.0 for the quick and −0.6 for the pipe, where both were 0. Contact spots, transition spots and run-ups follow, and so does a setter target moved in the system editor. The other lanes are unchanged.
- *The block follows the attack*: the reacting blocker shuffles along the net towards the attack before jumping, as far as `ThreatModel.lateral_reach` lets them, which is what the engine already counted on (`PlayerMovementPlanner._reacting_block_spot`). Once the ball is hit, they aim at where it crosses the net.
- *An older engine bug*: when no blocker could reach the planned attack, `_resolve_block` named a fallback blocker. The block was then judged on whoever reached the ball's real crossing point, but credited to the fallback, up to 5 m away. `BlockAttempt` now hands the block to the best-placed blocker who reaches it, and the planner jumps that player. This changes who is credited with blocks in the box score.
- The setter's target itself is unchanged. Moving it to about 1 m off the net and right of centre is still under AGENTS.md "Known geometry issues": it broke previews, setting-window and seeded tests, and is a balance change of its own.
- Tests: `attack_strategy_test::test_the_quick_and_the_pipe_have_their_own_lanes` (new); `attack_roles_test` reads the quick's lane; `match_commands_test`'s set-break lineup no longer picks a libero by chance. Every quick and slow test passes; `calibration_bands_test` holds. Every seeded match changes.
- Measured over 2 matches, seed 7:
  - Team-mates within 0.5 m (`teammate_gaps`): 11.9 % of samples after a set (23.9 % at M14), 13.8 % after a reception (19.8 %).
  - Blocks that touched with the blocker more than 1.5 m from the ball: 3 of 130 (17 of 120 before M14.1).
  - Still high after a dig: 26.9 % (27 % before M14).

**Plan as written.** Attack lanes overlap: the middle's quick and the back-row pipe both use the centre lane (z = 0), so their approaches run through each other, and the quick's contact is on the setter's spot. Give each attack its own lane relative to the setter (a quick in front of or behind them, the pipe off-centre) and check the depths (AGENTS.md "Known geometry issues").

<a id="m15"></a>
### M15 · Movement plans that hold
*done · 2026-12-20*

**Summary.** Players are only ever where their own plans take them: no teleports, no jump-land-spike, every rally plays in real time, and `MovementCheck` reports an error when a plan isn't kept.

**Landed.** Reported by the user from a one-off match: the animation failed after the first rally, and players teleported, or jumped, landed and then spiked.
- *The stall*: `MatchPlaybackController.advance()` made its jump over the dead ball again on every frame left in the same gap, so each rally after the first was skipped to its end. It now jumps once a gap.
- *Jump, land, spike*: a run-up's take-off point carried the height of the ball, so hitters floated up on the run-up and dropped before their jump. *Teleports*: jump plans began at the run-up's start wherever the player was, whoever touched the ball was put on it, and blocks jumped after the block.
- *The plan* (`PlayerMotion`): an ordered list of runs, slides and jumps, each beginning where the one before ends; a new plan keeps the pieces up to the moment it takes over. `PlayerMovementPlanner.meeting` works out how a player gets to a ball (run-up, take-off, top of the jump at the contact) and how far short they are. The engine asks the same function who can reach a ball, so what it decides is what the replay shows.
- *Failure conditions* (`MovementCheck`): missed_position, jumped_place, too_fast, too_high, no_landing, missed_ball and too_low. Each is a `push_error` (so it fails any test it happens in) and a row in `RallyState.movement_faults`.
- *Consequences in the rally*: a ball nobody can get to drops (it used to be played anyway); a net cord or short serve goes to the team-mate who can reach it; a setter who can't get up in time doesn't dump; a block is made only by blockers who are up beside the ball, all who can get there closing up; a hitter holds up for a libero's finger set only if they can be there.
- *Between rallies*: the timeline records 1.5 s after the point, and the walk to the next formation with the server's run-up; the playback shows both. It no longer eases players onto the next snapshot, and `BroadcastCourtPainter` no longer makes up a block jump: blockers really jump.
- Tests: `movement_plan_test` (new: seeded matches with no fault, and each rule set off by a plan broken on purpose), `playback_controller_test` (every rally in real time). `tools/replay/movement_audit.gd` samples the playback at 60 Hz and counts what a body can't do. Every seeded match changes.
- Measured, per rally, with the audit: 3.8 teleports, 0.65 second jumps and 0.47 touches out of reach before (405 rallies); none of any over 2,385 rallies after. Calibration stays in its bands; the second band of `PassAttempt`'s touch ratios moved from 0.3–0.9 to 0.4–1.0, since a digger's early moves had been counted twice. A detailed match takes 27.9 ms a rally (23.3 before) and a background one 9.5 ms (6.7); about 0.7 ms of that is the checks (M15.2).

**Plan as written.** Find why the animation fails after one rally and why players teleport or jump, land and then spike. Players plan where they will be for each phase of the rally from their speed and vertical jump, and an error is raised if they aren't where they expected to be when they expected to be.
