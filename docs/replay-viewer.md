# FreeVolleyball — Replay viewing: rewind, slow motion, many angles

Planned 2026-12-02. A human player can stop the match, **rewind and rewatch any point, in slow motion, from several angles at once**, including the eyes of a single player, the coach's bench or a seat in the stands. R1–R6 build the timeline and a player that plays it forwards. This section turns that player into a full replay viewer. Like docs/animation.md, it is presentation only: it reads the timeline and never changes an outcome.

## 1. Why the architecture already allows it

- **The replay is a record, not a recording.** The timeline (R1) holds events, player snapshots and ball trajectory parameters, not video. Any moment can be rebuilt from it, from any camera, at any speed, so multiple angles and slow motion cost nothing extra to store. A rally is a few kilobytes.
- **The ball is a function of time.** Trajectory parameters give the exact ball position at any `t`, so seeking backwards is as cheap as playing forwards.
- **Matches can be rebuilt from seed and journal.** N0 makes a match reproducible from its seed and the command journal, so an old match's timeline can be regenerated on demand instead of stored, as long as the sim version hasn't changed (section 6).

## 2. The rule this adds: playback is a pure function of time

To scrub freely, the 3D scene at time `t` must depend only on `(timeline, t, camera)`, never on the frames played before it. That touches docs/animation.md:

- **No accumulated state in athlete poses.** Movement, clip choice and clip time are computed from the timeline at `t` (the contact planner in docs/animation.md §2 already works backwards from known contacts). Procedural noise and the motion signature are sampled by timeline time (docs/animation.md §3 already requires this).
- **Stateful effects get a pre-roll.** Spring bones (`SpringBoneSimulator3D`), foot locking and smoothed look-at depend on recent history. After a seek, reset them and simulate a short pre-roll (about 0.5 s of timeline time) without rendering, so they settle the same way whether you arrive by playing or by jumping.
- **The playback clock is separate from the engine clock.** Slow motion, pause and reverse change the playback clock (R3's `MatchPlaybackController`), never `Engine.time_scale`, so the UI, the camera fly-throughs and other viewports keep running normally.
- **Test it.** A headless test samples a rally's athlete poses at fixed times twice: once played straight through and once reached by seeking in random order, and requires the same bone transforms within a small tolerance.

## 3. Cameras and points of view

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
| **Free** | Orbit, pan and fly (`CameraController`, docs/legacy-inventory.md §9) | Can be parked anywhere and saved as a custom angle. |
| **Auto director** | Cuts between angles by event | Serve from the end line, the set from the broadcast camera, the attack and block from the net, a slow-motion repeat of the winning touch. |

**Layouts:** one view; two side by side; a 2×2 grid; one large with picture-in-picture. Each pane picks its own camera. All panes follow one playback clock, so they always show the same instant.

## 4. Features a replay viewer should have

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

## 5. Multiplayer and hidden information

- **A client can only replay what it received.** The per-manager view (docs/multiplayer.md §2) filters the timeline before it leaves the server, so the replay viewer has nothing hidden to show. Seam 5 (the multiplayer seams in ROADMAP.md) must therefore also mark intents in the timeline that reveal strategy without being visible on court (a blocker's planned commit, a standing order behind a substitution). The opponent's copy drops them.
- **"What they saw" is own-team only** in multiplayer: the opponent's decision options are hidden information.
- **Rewinding doesn't pause a live head-to-head match.** Each client rewinds its own copy locally, for example during the between-rally decision clock (docs/multiplayer.md §4). If the clock runs out, the match continues and the "back to live" button lights up.
- **Spectators (N16)** get the same viewer with the same delay.

## 6. Keeping replays

P1's replay storage policy decides what is kept. Two options work together:

- **Store the timeline** for matches the player watched or bookmarked, and every match of the player's teams (a few hundred kilobytes per match).
- **Regenerate the rest** from seed and command journal (N0), for any match in the world, as long as the sim version that played it is still the current one. After a sim change, a stored timeline still plays (it's versioned, R1), but a regenerated one would differ, so the save keeps the timeline for anything the player cares about.

## 7. Chunks

These extend Phase 2's R-chunks.

- **R8. Seekable playback.** The pure-function-of-time rule in section 2: seeking, reverse, variable speed, pre-roll for stateful effects. *Done:* the seek-versus-play pose test passes for a seeded match.
- **R9. Camera rig and presets.** Broadcast, end line, net, overhead, follow, free, saved custom angles. Depends on R4.
- **R10. Player, coach and spectator POV.** The head-bone camera with stabilisation, the bench camera, the seating plan from the stadium (E3).
- **R11. Multi-view.** `SubViewport` layouts sharing one world and one playback clock; picture-in-picture. Includes a performance budget and a lower-quality tier for extra panes on web and mobile (N15).
- **R12. Replay UI.** The scrubber with event markers, touch stepping, A–B loop, jumping by set and score or from the box score, instant replay and "back to live" in R6, bookmarks.
- **R13. Analysis overlays.** Trajectories, landing and line-call close-ups, names and formations, contact heights, block shadow, heat maps, telestrator.
- **R14. "What they saw."** The sim's event log already records decisions; add the options weighed and the perceived picture (M3b, M7b) to the timeline, and draw them. Own-team only in multiplayer (section 5).
- **R15. Auto director and highlights.** Event-driven camera cuts, automatic highlight reels.
- **R16. Sharing.** Replay file export and import with version checks, photo mode, offline video export (late).

Suggested order: R8 → R9 → R12 (a usable rewind with good cameras) → R10 → R11 → R13 → R14 → R15 → R16. R8 should land before docs/animation.md's V2, so the contact planner is written seekable from the start.

## 8. Still open

1. **Default layout for live watching:** a single broadcast view with instant replays, or broadcast plus a small coach's-view inset.
2. ~~How long to keep timelines~~ for other teams' matches: not at all, they are regenerated (decision 56, 2026-12-05).
3. **Whether replay files from a different sim version** should play with a warning or be refused.
