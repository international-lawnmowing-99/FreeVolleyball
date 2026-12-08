# Player movement: what the legacy code does, what the new planner does, and what to change

M12 (see CHANGELOG.md), written 2026-12-03. R2b found that players in the replay are metres
from the ball at their own touches. This note compares how the legacy 3D match moved players
with how the new simulation's `PlayerMovementPlanner` does it. It then lists the changes to
agree before any code is written. Measurements are from seed 7, the first 60 rallies (`print_match.gd` setup).

## 1. The legacy code

Each `Athlete` node (`Scripts/MatchScene/Athlete.gd`) runs a state machine
(`Scripts/State/Athlete/*`). Every frame the current state's `Update()` may change
`moveTarget`, and `BaseMove()` then moves the node towards it.

**General mechanics**

- **Movement:** a straight line at `stats.speed`, from a standing start to full speed with no
  reaction time, snapping onto the target within 0.1 m. `Move()` has acceleration
  (10 m/s²) and braking (stopping distance `v² / 2a`) but nothing calls it, and `MAXSPEED = 13` is unused.
- **Facing:** `look_at` the target while moving, unless passing. Players look at the ball while standing.
- **Jumps:** the node becomes a rigid body thrown on a parabola (`Maths.FindWellBehavedParabola`)
  of the athlete's vertical jump. A landing is detected when it reaches the floor going down, then `ReEvaluateState()`
  picks the next state from the team's state.
- **Fatigue:** `freshness` drains per frame moved and per jump.
- **Randomness and timers:** the global `randf`, and `await` timers for "admire the pass, then
  transition".

**Per state**

| State | Where the player goes | When | Worth keeping |
|---|---|---|---|
| Pass (`AthletePassState`) | Where the ball's path crosses the athlete's dig height, ±0.25 m at random, then 0.5 m further back along the line from the server. The dig platform turns towards where the path meets a 0.66 m circle around them. | At once, on the true trajectory. Before moving, the receiver judges in or out and doesn't play a ball going out. | **Yes:** intercept the ball's path at contact height and stand behind it. Decide in or out first. |
| Set (`AthleteSetState`) | Already at the reception target from the transition. | **Jumps when the jump's time to peak ≥ the time until the ball reaches jump-set height** (or uses standing-set height). `TimeToJumpSet` adds the time to land, to move, and to jump. | **Yes:** time the jump backwards from when the ball arrives. |
| Spike (`AthleteSpikeState`) | Take-off spot = the set target mirrored through the jump's peak (a "parallelogram"). The landing is shortened if the jump would cross the net. | **Starts the run-up when the time to jump peak (run-up + rise) ≥ the time until the ball reaches the set target.** | **Yes**, the main lesson: run-up start, take-off and contact are planned *backwards from the contact*. The net clamp is also worth keeping. |
| Transition (`AthleteTransitionState`) | The run-up start: 3 m plus half the jump behind the requested set; the setter goes to a fixed transition spot by front/back row. | After the pass. | The run-up depth as a starting value only. The spots are hard-coded per role. |
| Block (`AthleteBlockState`) | Fixed spots by role (middle at the centre, pins at ±3 m, 0.5 m off the net). After a commit jump the middle moves next to the pin on the set's side. | **Commit: jumps when the attacker's time to spike + the ball's travel to the net (at 100 km/h) ≤ the blocker's jump time.** Read blocking is only stubbed. | **Yes:** time the block jump from the attacker's timing. |
| Defend / Cover / Free ball / Chill | Fixed spots by role (`Enums.Role`). Cover goes halfway to the set target. | On a state change. | Only "cover halfway to the set target", as a placeholder heuristic. |
| Serve (`AthleteComputerServeState`) | Walks to a run-up start behind a take-off point picked at random, tosses, then runs up. | **Starts the run-up when the ball's time to reach spike height ≤ the time to jump peak.** | **Yes:** the run-up is timed from the toss, so contact happens at the jump peak. |

**Not worth keeping:**

- per-frame node logic and `await` timers;
- the global `randf`;
- spots hard-coded per `Enums.Role` (the role model in M5 supersedes them);
- the human/AI asymmetry for which half a team is on;
- constant speed with no reaction or acceleration;
- moving on the *true* trajectory (perception is M3b's job now);
- `freshness` (replaced by M8's load model).

## 2. The new planner

`PlayerMovementPlanner` is called once per touch, from `RallyRecorder.record_ball_touch`, as
`advance_phase(ctx, phase, …, end_time)`.

- **Windows:** the window runs from the previous touch's time to `end_time`, which is when *this* touch's ball arrives.
  - The plan for a phase is the plan for what happens *after* that touch: during the serve's flight the receivers move, and during the attack's flight the attacker jumps and recovers.
  - Each player's tracking state ends the window wherever their plan has got them by `end_time`.
- **Two kinds of plan:**
  - `_apply_ground_plan`: a straight line at `athlete.speed`, no reaction, no acceleration;
  - `_apply_jump_recovery_plan`: run-up, take-off, contact, landing and recovery, all timed forwards from the start of the window.
- **Where players go:** formation and role spots from `TeamStrategy`, in team space, converted with
  `CourtGeometry`.
- **What resolution reads:** some of these positions. `choose_digger` and the first-contact
  reach distance read the tracked positions (serve reception reads the formation instead).
  Everything else (blocker reach in M3b, the hitter's adjustment) uses its own sums.

## 3. Why players are far from the ball (R2b)

Distance from the toucher to where the ball leaves, median (90th percentile):

| Touch | As recorded | Using the snapshot from contact time |
|---|---|---|
| serve | 3.3 m | 3.0 m (3.6) |
| receive | 3.8 m | 1.9 m (4.8) |
| set | 0.0 m | 1.3 m (4.1) |
| spike | 4.8 m | 5.2 m (5.3) |
| block | 0.7 m | 0.8 m (2.2) |
| dig | 4.4 m | 1.7 m (2.7) |

The set looks right as recorded only because the setter's plan for the set window ends at the pass target, which is where the set was played from.

Four causes, in order of size:

1. **The snapshot is one flight late.**
   - The timeline stamps a touch at contact time, `timestamp − flight_time` in `MatchTimelineRecorder.record_rally`.
   - But its players come from the context built at the *end* of that flight (`ctx.ball_time` in `_build_phase_context_snapshot`).
   - Using the previous touch's snapshot halves the receive and dig gaps.
2. **Plans run after the contact they lead to.**
   - The attacker's run-up and jump are planned in the *attack* window, which starts when the ball has already been hit. During the set they only reach the run-up start, 3 m and more back, which explains the 5 m.
   - The server's run-up is likewise planned during the serve's flight.
   - The legacy code planned backwards from the contact instead.
3. **The receiver runs to the pass target**, where the ball is going, during the reception
   window (`_plan_receive_phase` uses `reception_target` as the receiver's own "contact").
4. **Movement and resolution are separate models.**
   - The engine decides who reaches a ball (M3b reach, the first-contact reach distance), and the planner then moves players with its own straight-line sums.
   - Nothing makes the two agree, so a contact the engine allows can be one the planner never got the player to.

## 4. Proposed changes (to agree before coding)

These follow the rules decided since the legacy code was written:

- Movement is decided in the sim, and every random roll goes through the injected RNG. Graphics only read the record. (AGENTS.md rules 2–4)
- Positions are planned in team space and converted only through `CourtGeometry`. The court symmetry test must keep passing.
- Behaviour comes from roles (M5) and perception (M3b): players move on what they read, not on the true ball.
- The spike contact comes from the jump physics, and the hitter adjusts to an imperfect set (`docs/spike-contact.md`).
- Reach means moving, then jumping, in the time available (the M3b blocker fix).
- A replay can place each athlete at a contact without accumulated state (docs/animation.md §2's contact planner, docs/replay-viewer.md §2's playback as a pure function of time).

The changes:

1. **Plan backwards from the next contact (the legacy lesson).**
   - Once the engine knows who plays the next ball and where (receiver, setter, attacker, blockers, digger), that player's plan *ends* at the contact point at the contact time.
   - For a jump, the steps run backwards: take-off at contact − time to peak, then run-up start at take-off − run-up time, then wait (or adjust) before that.
   - Everyone else moves to their role spot for what comes next.
   - This replaces "the phase after the touch" with "the next contact".
2. **One movement model for the planner and the engine.**
   - A function that gives how long an athlete needs to reach a spot, with reaction time, acceleration to top speed and the final step or lunge.
   - The planner moves players with it, and the reach checks in resolution use it too (first-contact reach, blocker reach, the hitter's adjustment).
   - Then a contact the engine allows is one the replay can show.
   - Starting values: legacy's 10 m/s² acceleration, a reaction time of about 0.2–0.3 s that shrinks with `game_read`, and top speed from `speed`.
3. **Record each touch at contact time.**
   - The timeline takes a touch's players from the moment of contact.
   - Each player's path also goes on the timeline, as timed waypoints the planner already makes (`substeps`), so `MatchPlaybackController.state_at()` follows the real path rather than a straight line between snapshots.
   - A test checks that every toucher is within reach of the ball at their touch.
4. **The receiver stays at the contact** and recovers into transition from there, instead of
   running to the pass target.
5. **The server's toss, run-up and jump end at the serve contact** at the rally's start, then
   the server moves into the court during the flight (legacy timing).
6. **Move on what is read.** Defenders and blockers move on the M3b perceived picture, not the
   true flight; the receiver on the read of the serve, with the in-or-out decision first
   (legacy did this, and `RallyEngine._leaves_ball` already makes the call).

Expected effects:

- Seeded matches will change. If (2) changes who can reach what, outcomes change too, so M10 calibration needs rerunning.
- Background mode would also record paths, which may cost some speed.
- Changes 3 and 4 alone fix most of the receive and dig gap without changing outcomes.

## 6. Progress

Measured with `tools/replay/touch_gaps.gd` (two seeded matches, metres from the toucher to
the ball at contact, median and 90th percentile):

| Touch | Before | After 3 and 4 |
|---|---|---|
| serve | 3.2 (3.6) | 3.0 (3.6) |
| receive | 3.9 (5.3) | 1.9 (4.0) |
| set | 0.0 (1.1) | 1.3 (4.1) |
| spike | 4.8 (5.0) | 5.2 (5.3) |
| block | 0.7 (2.0) | 0.7 (2.1) |
| dig | 4.0 (6.5) | 1.3 (2.7) |

- **3 (done, 2026-12-03):** each touch's players come from the snapshot taken at the end of
  the flight before, which is this touch's contact; the serve has its own, from the
  rally's start. The set's 0.0 was an artefact of the late snapshot. Waypoints followed:
  in detail mode the planner samples each plan every 0.15 s (`PlayerMovementPlanner._record_path`),
  each touch's players carry their path to the next contact (`path`, [time, x, y, z] on
  the timeline's clock), and `MatchPlaybackController.state_at` follows it, eased onto the
  next snapshot. Detail mode costs about 17 % more (20.8 → 24.4 ms a rally); background
  mode is unchanged.
- **4 (done):** the passer plays the ball where it met them and recovers into transition
  from there (`recover_from_pass`), instead of running to the pass target. Outcomes are
  unchanged.
- **5 (done):** the server's toss, run-up and jump are planned backwards from the serve's
  contact (the ball's flight origin) at the rally's time zero; the opening snapshot shows
  the server there, and the server lands and moves in during the flight.
- **1 (done):** whoever plays a ball is placed at the contact when they play it
  (`PlayerMovementPlanner.place_at_contact`), so their next window starts there, and the
  hitter's approach is planned backwards in the set's window: waiting at the run-up start,
  then run-up and take-off timed to meet the ball at the end of the set's flight. Blockers
  are left where their plan put them (their hands reach from their jump spot, and one who
  missed wasn't at the ball). Every toucher is now at the ball, so the measure becomes how
  fast they had to move to get there from where they stood at the touch before:

  | Touch | Speed needed, median (90th pct) | Over 7 m/s |
  |---|---|---|
  | receive | 1.4 (2.9) | 0 % |
  | set | 1.2 (4.0) | 0 % |
  | spike | 6.6 (15.0) | 45 % |
  | block | 7.2 (23.3) | 52 % |
  | dig | 2.9 (5.5) | 5 % |

  The spike and block numbers are what change 2 (one movement model for the planner and the
  engine's reach) has to bring down: the engine lets hitters and blockers reach contacts the
  planner can't get them to. Seeded matches change (the toucher's position feeds later
  reach checks); outcomes overall are expected to move little.
- **2 (done):** `simulation/physics/MovementModel.gd` is the one model: reaction (0.2–0.3 s
  by game_read, more for an unreadable ball), acceleration at 10 m/s² to top speed, a
  shuffle (55 % of top speed, facing the ball) or a turn and run, whichever is faster, and
  a 1.6 m lunge whose use costs the touch (up to 0.15 difficulty). The planner's ground
  moves, run-ups and recoveries use it; so do the engine's first-contact reach, the hitter's
  adjustment to the set, the blocker's reach along the net (a shuffle only: blockers face
  the net) and the hitter's approach time. Two changes came with it:
  - **Only hitters who can get there are set:** from where they stand at the pass, a hitter
    must reach the run-up start and run up (one planned move, no reaction) and rise to the
    contact before the pass and the set have flown; a late option is dropped, and if every
    one is late the least late stays.
  - **The approach spans the pass and the set:** the chosen hitter's approach is planned
    backwards from the hit in both windows, so a run-up that starts before the set shows.

  | Touch | Speed needed, median (90th pct) | Over 7 m/s |
  |---|---|---|
  | receive | 1.2 (2.5) | 0 % |
  | set | 1.4 (4.0) | 0 % |
  | spike | 3.1 (5.8) | 6 % |
  | dig | 2.6 (5.3) | 6 % |

  Calibration (default run, gap 0, before → after): kills per attack 20.3 % → 20.3 %,
  blocked 22.6 % → 24.5 %, perfect passes 47.6 % → 42.8 %, reception errors 4.2 % → 8.2 %,
  aces 8.8 % → 11.4 % of points. Receivers reach less than the old shortcut allowed
  (acceleration and a reaction before every move), and the lunge costs the touch; that is
  for M10b's tuning, not changed here.
- **6 (done):** after a serve in play, the receiver whose zone it looks like reads where it
  will meet them and where it would land, off by the same misjudgement as leaving a ball
  (it shrinks with game_read), and moves on that read (`RallyState.serve_read`); one who
  reads it out stays in shape (`judge_out`). Nobody tracks the server's aim any more. The
  planner never read the true attack flight for defenders: diggers hold their shape and
  blockers move on M3b's threat reads, so the serve was the only place to fix.

## 5. Questions for you

*Answered 2026-12-03: yes to all four.* Players arrive early and wait; the starting values
stand, and a lunge or dive extends reach at a cost to the touch's quality; the sim tells a
shuffle (facing the ball) from a turn-and-run, with different speeds; the work goes in the
suggested order (3 and 4, then 1 and 5, then 2, then 6).


1. **Arrive early or just in time?** Players could get to their contact spot as early as
   possible and wait, as real players do (my default), or arrive just in time.
2. **Movement values:** are acceleration about 10 m/s², reaction time 0.2–0.3 s scaled by
   game read, and top speed from `speed` the right starting values? Should a lunge or dive
   extend reach at a cost to the touch's quality? (M2d's pass already has a reach-distance
   difficulty.)
3. **Footwork:** should the sim tell a shuffle (facing the ball) from a run (turning), with
   different speeds, or leave that to presentation (docs/animation.md)?
4. **Order of work:**
   - My suggestion is 3 and 4 first: recording only, and outcomes unchanged.
   - Then 1 and 5 (the planner).
   - Then 2 (the shared model, which changes outcomes).
   - Then 6 (perception).
