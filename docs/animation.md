# FreeVolleyball — Animation: IK and procedural motion

Planned 2026-12-02. The aim has two parts: **hands, forearms and feet meet the ball and the floor where they really are** (IK that lines up with the recorded ball, not with a canned clip), and **no two athletes move alike** (procedural variation layered on shared clips). This is presentation work, so it follows the rules in the architecture rules in ROADMAP.md: it reads the timeline (R1) and never changes an outcome. It sits in Phase 2 after R4 and alongside or after R5, and visuals stay the lowest priority (decision 2). The exceptions are the seams in section 5, which are cheap now and belong to the chunks they name.

## 1. What the legacy code does

A scan of `Scripts/MatchScene/Athlete.gd`, `Scripts/State/Athlete/*` and `Scenes/new new woman import.tscn` (the MakeHuman-based placeholder model):

- **Two `SkeletonIK3D` nodes, arms only.** `LeftHandSkeletonIK` and `RightHandSkeletonIK` run from `upperarm01.L/R` to `wrist.L/R`, aimed at the `LeftHandTarget` / `RightHandTarget` markers, with `max_iterations = 5` and no magnet (pole) set. There is no IK on legs, spine or head. `Scripts/IKTarget.gd` is an unused stub.
- **IK switches on and off rather than blending.** Every state sets `interpolation` straight to 0 or 1 (`AthleteSetState.Enter` sets 0 and then 1 on the next line). The commented-out `lerp` lines in the set and block states show smoothing was tried and dropped.
- **Hands chase the live ball.** Targets are copied from `ball.position` every frame. For the set ([AthleteSetState.gd:88](Scripts/State/Athlete/AthleteSetState.gd:88)) both hands sit at the ball ± `basis.x / 8`, clamped in model space. On the spike ([AthleteSpikeState.gd:103](Scripts/State/Athlete/AthleteSpikeState.gd:103)) and both serve states, the right hand points at the ball from take-off to landing. The hand tracks the ball during flight instead of arriving at the contact point at contact time, so there is no arm swing, and attacks are always right-handed.
- **Block hands aim at a fixed point.** While watching, the targets are 2 m up and 2 m in front of the model ([AthleteBlockState.gd:61](Scripts/State/Athlete/AthleteBlockState.gd:61)), which just straightens the arms. In the jump, both hands go to the *same* point, the set target, so they overlap.
- **The dig uses no IK.** `AthletePassState` blends `DigPreparation` into `DigContact` by time-to-ball, and `RotateDigPlatform` ([Athlete.gd:191](Scripts/MatchScene/Athlete.gd:191)) yaws `spine01`/`spine02` by half the angle each using `set_bone_global_pose_override`. The platform only turns about the vertical axis, never tilts or drops to the ball's height (the GDD's "dig IK in the vertical plane" bug).
- **Locomotion slides.** `BaseMove` ([Athlete.gd:246](Scripts/MatchScene/Athlete.gd:246)) moves the root at constant `stats.speed` with no acceleration and feeds the *world* direction `(dir.x, dir.z)` into the `MoveTree` 2D blend space, so walk, back-pedal and strafe are only right when the athlete faces +Z. `look_at_from_position` snaps facing. Nothing locks feet, so they skate.
- **Every athlete is the same.** One model, one `AnimationTree` (idle, four walk directions, dig preparation and contact, neutral), the same timings, and a uniform scale of `height / 1.8` (`TeamNode.gd:158`). Only the shirt colour differs.
- **Smaller things.** `SkeletonIK3D` and `set_bone_global_pose_override` are deprecated in Godot 4.x. Execution order depends on `process_priority = 1`. In the set state `localLeftIK`/`localRightIK` are computed and never used, and one clamp has its bounds reversed.

## 2. How to do better

1. **Use Godot's modifier stack.** This 4.7 build has the `SkeletonModifier3D` family: `TwoBoneIK3D`, `FABRIK3D`, `CCDIK3D`, `JacobianIK3D`, `SplineIK3D`, `LookAtModifier3D`, `AimModifier3D`, `CopyTransformModifier3D`, `BoneTwistDisperser3D`, `LimitAngularVelocityModifier3D`, `SpringBoneSimulator3D` and `ModifierBoneTarget3D`. Modifiers run in tree order after the `AnimationTree` and each has an `influence`, which gives a defined order and blending without `process_priority`. Arms and legs are two-bone chains, so `TwoBoneIK3D` with pole targets solves them exactly and keeps elbows and knees from flipping.

2. **Plan the contact; don't chase the ball.** The replay knows from the record where the ball will be and when each contact happens (the trajectory parameters from M2c). For each touch, compute the contact point and time ahead and work backwards: the clip, its playback rate, the root position and the IK target are all chosen so that **the hand is on the ball surface at the recorded contact time**. Between touches, IK influence follows a curve keyed to time-to-contact (ease in over roughly 0.2–0.4 s, peak at contact, ease out), so it never switches.

3. **Hit points are shaped per skill.** Each technique has its own contact geometry: two hands above the forehead, thumbs back, for a set; a single palm high in front of the hitting shoulder for a spike or float serve; the forearm platform below the waist for a pass or dig; both hands reaching over the net for a block, spread to the width of the ball's path, not overlapping. The target is the ball's centre offset by its radius along the contact normal, and the hand's orientation comes from the outgoing velocity.

4. **Warp the body, then fine-tune with IK.** Big errors are fixed by moving the body: shift the root, lean, deepen the knee bend or stretch the jump within the athlete's reach envelope (height, arm span, standing reach and jump from `AthleteData`), and time-warp the clip so its contact marker lands on the contact time. IK only absorbs the last few centimetres. If the gap is still larger than the reach envelope allows, record a presentation diagnostic: it means the sim put the athlete somewhere a real body couldn't play the ball from, which is a sim bug worth a test.

5. **Fix the dig in the vertical plane.** The platform's normal should bisect the reversed incoming direction and the outgoing direction to the pass target, as a real platform does. The hips drop through leg IK so the forearms meet the ball at its recorded height, and spine twist and tilt use an `AimModifier3D`/`BoneTwistDisperser3D` pair instead of pose overrides. Lunges and sprawls come from the same reach envelope when the ball is far away.

6. **Plant the feet.** Feed the blend space with *local* velocity, scale playback rate by speed over stride length, add acceleration and deceleration with lean (also a GDD bug), turn in place with a step instead of snapping, and lock each planted foot with `TwoBoneIK3D` until the clip lifts it. The floor is flat at `y = 0`, so no ray casts are needed.

7. **Point the head and eyes.** A `LookAtModifier3D` follows an attention target from the timeline: the ball by default, the hitter for a blocker reading the play, the setter for a hitter waiting for the set. It has angle limits and a short, per-athlete reaction delay.

## 3. Procedural variation: no two athletes alike

All variation is **cosmetic and deterministic**:

- **Seed it from the athlete's stable ID** (a hash of the key, never `Time`), and per touch from `(athlete seed, rally number, touch index)`. Watching a replay again, a multiplayer spectator (N16) and a bug report all see the same motion.
- **Presentation never draws from the sim's RNG.** One extra draw there would change match outcomes and break F6's determinism test. The presentation keeps its own `RandomNumberGenerator` and noise objects.
- **Make it frame-rate independent.** Sample noise and curves by timeline time, not by frame count.

Each athlete gets a **motion signature**: a small `Resource` derived from the seed plus attributes, so it can be recomputed and never needs saving. It has three layers:

1. **Style (seeded per athlete):** an approach rhythm (three-step or four-step, a stutter step, tempo ±10%), arm-swing amplitude in the approach, ready-stance width, depth and knee bend, the platform grip, the serve routine (number of bounces, spin in the hands, a breath, the toss height), the jump-float or jump-spin toss style, idle fidgets (shoe wipes, sleeve tugs, hand claps), celebration and commiseration sets, and posture (shoulders, head carriage).
2. **Attributes (from `AthleteData` and match state):** technique ratings blend between a clean form and a rough one (a weak passer's platform wobbles more, elbows bend and the stance is too upright); fatigue from M-chunk runtime state lowers the stance, slows recovery between rallies and adds hands-on-knees; `temperament` (P6) scales celebrations; `PressureModel` adds fidgets late in tight sets; handedness picks the hitting arm (section 5).
3. **Noise (per instance):** low-amplitude coherent noise (`FastNoiseLite` seeded per athlete) on spine, head and arms while idle or waiting, and small per-touch jitter on timing and target offsets, within limits that keep the contact plan (section 2, item 2) intact.

Body shape varies as well. The uniform `height / 1.8` scale makes everyone the same build. Later, limb lengths and shoulder width can vary per athlete (bone scale before IK). The plan-the-contact approach is what makes this safe: clips authored for one body won't put another body's hand on the ball, but IK will.

## 4. Rules

- **IK and variation never decide outcomes.** If the ball looks like it passes through a hand, fix the plan or the sim, not the result.
- **Hands below the head before the serve crosses the net** for the serving team (rule 12.5.3, noted under M6c), whatever the idle variation.
- **Pure maths, testable headless.** The contact planner, reach envelope, platform-plane solver and motion signature are `RefCounted` helpers in `presentation/athlete/` with headless tests. Only the thin node that applies them touches the skeleton.
- **A level-of-detail switch.** With twelve athletes plus the bench, the web and mobile clients (N15) need a cheaper tier: drop foot locking, secondary motion and noise for distant athletes, and keep contact IK always.

## 5. What the timeline must carry (seams for R1, F4 and M2)

- **Each touch's contact point, exact time and technique** (overhand set, jump set, platform, one-arm, tip, roll shot, block, the serve type), and which hand or hands made it. Ball trajectory parameters give the point; the technique and hands must be recorded. *(R1, M3.)*
- **Jump take-off and landing times and positions**, which `physics/SpikeJump.gd` already computes, so the replay doesn't have to guess them. *(R1.)*
- **Handedness on `AthleteData`.** It is a real attribute that changes attack angles and the blocker's read, so the sim owns it (about one person in ten is left-handed, and left-handers are over-represented in elite interactive sports such as volleyball). *(F4, generator.)*
- **An attention target per player per event** (who or what they are watching), next to R1's action/intent. *(R1.)*

## 6. Chunks (V)

- **V0. Animation bench.** A presentation scene with one `ReplayAthlete` on a court that plays one recorded or synthetic touch on a loop, with debug drawing for the reach envelope, contact point, IK targets and the contact error in centimetres. Depends on R1, R4 and R5's node. *Done:* any touch from a seeded match can be loaded and scrubbed.
- **V1. Port to the modifier stack.** Replace both `SkeletonIK3D` nodes with `TwoBoneIK3D` arms (pole targets behind the elbows) and `set_bone_global_pose_override` with modifiers. IK influence is a curve, never a switch. *Done:* no deprecated IK API remains in the presentation; a sweep test over targets around the body never flips an elbow.
- **V2. Contact planner.** The pure helper from section 2, items 2–4: touch + body → hand targets and orientations, influence curve, root offset, clip time warp, diagnostic. *Done:* headless tests show the hand within 3 cm of the ball surface at contact for every touch in a seeded match, and influence is continuous.
- **V3. Action clips and contact markers.** Clip selection per technique (replacing R5's "animation selection per touch type"), a `contact` marker in each clip, and time warping to it. Includes the two-handed set, the swing for spike and serve, and the block press over the net.
- **V4. Dig and pass.** The platform plane, hip drop through leg IK, spine twist and tilt, lunges and sprawls. Closes the GDD's vertical-plane bug.
- **V5. Locomotion and feet.** Local-space blending, stride matching, acceleration and lean, turning with a step, foot locking. Closes the GDD's acceleration and diagonal-jump bugs.
- **V6. Head and gaze.** `LookAtModifier3D` driven by the timeline's attention targets, with limits and reaction delay.
- **V7. Motion signature.** The seeded style, attribute and noise layers of section 3. *Done:* a test shows the signature is a pure function of (athlete ID, attributes); two athletes with different IDs differ in more than a set number of parameters; the bench can show the same touch played by two athletes side by side.
- **V8. Secondary motion and fatigue posture.** `SpringBoneSimulator3D` for the ponytail and shirt, breathing, and the fatigue and pressure poses between rallies.
- **V9. Body proportions (late, with new models).** Per-athlete limb and shoulder scaling under the IK.

Suggested order: the section 5 seams with R1 and F4; then, after R5, V0 → V1 → V2 → V3 → V4 → V5, which gives athletes that hit the ball; then V6 → V7 → V8, which makes them individuals; V9 when the placeholder model is replaced.

## 7. Still open

1. **Where new clips come from.** The placeholder model has seven clips. Set, spike, serve, block, sprawl and celebrations need authoring, motion capture or openly licensed sources, and the licence must be compatible with the GPL.
2. **Whether handedness feeds the sim from day one** or starts as a recorded but unused attribute.
3. **How far variation goes before it hides information.** If rough technique looks rough, a sharp-eyed player can read hidden ratings from the animation. That is probably fine and even desirable, but it interacts with scouting fog (G3).
