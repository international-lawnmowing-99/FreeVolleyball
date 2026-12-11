# FreeVolleyball — Roadmap

The plan of record: what the game is, the rules every change follows, and the work still to do.
What has landed is in `CHANGELOG.md`; answered design questions are in `docs/decisions.md`.

## How to use this file

- **Start at "Next up" (section 5),** then find the chunk on the board (section 7) and read its spec.
- **Statuses:** `todo` · `partial` (some of it landed: `CHANGELOG.md` has what landed, the spec
  here has what is left) · `ask-first` (ask the user many questions before designing anything) ·
  `blocked:user` (waits on data or a decision only the user can give; listed in section 6) ·
  `idea` (not scheduled) · `late` (deliberately near the end).
- **IDs:** the letter is the phase. A letter suffix (M2b) is a sibling chunk planned with the
  original; a `.N` suffix (M3.1) is a follow-up split off a chunk that has landed.
- **Earlier work:** read the summary at the top of `CHANGELOG.md` (it ends at `## Entries`), then
  only the entry you need (`grep -n '^### M3 ' CHANGELOG.md`). Don't read the whole changelog.
- **When a chunk lands,** follow "Landing a chunk" in `AGENTS.md`: the chunk leaves this file and
  gets a changelog entry, and anything left over becomes a new row here.
- **Specs live in one place.** Most open specs are in section 7. The not-yet-started multiplayer
  chunks (N5 on), the animation chunks (V0–V9) and the replay-viewer chunks (R8–R16) keep their
  specs in their design documents, which the board names.

## 1. The game

A semi-serious volleyball manager. Every nation gets clubs, leagues and cups; nations play
international tournaments; matches are simulated first and *replayed* by the graphics.

- **In scope:** every nation, however small (decision 1); men's or women's volleyball, one per save
  (decisions 8, 13); real nation and competition names for now (decision 3); managers as entities
  who move between club and national jobs (decision 5); control between rallies, with in-rally
  input kept possible (decision 10); multiplayer head-to-head matches, shared career worlds and
  async leagues (decision 29).
- **Out of scope:** beach volleyball (decision 12); youth and development squads, deferred to a later
  release (decision 16); hotseat play and a server clock (decisions 29, 34).
- **Priorities:** the simulation and the manager game first; visuals are placeholders and come last
  (decision 2).
- **Sources:** the user's GDD and process flow (`.odt` files outside the repo); section 8 maps their
  items onto chunks.

## 2. Where things stand (2026-12-11)

- **Playable:** a single-player club career. The title screen leads to a new career (men's or
  women's, a world size and seed, a nation and a club) and the career hub: inbox, squad with
  contracts and scouting, tactics with a system editor and a system per opponent, transfers within transfer windows,
  competitions (tables, brackets, rankings, champions), a live match day on the 2D court with
  between-rally calls, season goals and sackings, saves and autosave.
- **Underneath:** the detailed match engine (the full rally loop and FIVB rules, fatigue, pressure,
  perception, calibrated to elite men's bands), a quick model for leagues without a human manager
  (decision 39), a generated world of 222 nations, domestic seasons, club and international
  competitions on real-world calendars, ageing, intake and retirement, first versions of
  contracts, transfers, finances, AI managers and the job market, and a headless server with
  head-to-head logic. The title screen also offers a one-off game and a tournament mode (G0).
- **Not yet:** training, form and injuries (A2, A3: ask first); national-team careers (G1); anything 3D (R4, R5, V0–V9); the replay viewer (R8–R16);
  multiplayer clients and shared worlds (N4 on).
- **Speed:** a background rally takes about 4.3 ms on a 2-core machine, and a match day meets the
  1 s budget (decision 63) only after the manager has spent a while on the hub. Further speed work
  waits until the end (decision 79).
- **Code:** `_newhierarchy/` is about 40k lines of GDScript. The legacy `Scripts/` and `Scenes/`
  (about 11.5k) still hold the 3D match scene, its assets and the system editor the career uses.

## 3. Architecture rules

```
Data (txt/json/tres)          ┌──────────────── SIMULATION (no Nodes, no autoloads) ─────────────┐
  nations, names, formats ──▶ │ world model ─▶ calendar ─▶ competitions ─▶ match sim              │
                              │      ▲                          (detailed or quick model)        │
                              │ athlete lifecycle, finance, AI managers │ MatchTimeline / Result  │
                              └─────────────────────────────────────────┼─────────────────────────┘
                                                                        ▼  (versioned, typed)
                              ┌──────────────── PRESENTATION (reads records only) ───────────────┐
                              │ text printer · 2D court player · 3D replay (later) · stats · UI  │
                              └──────────────────────────────────────────────────────────────────┘
                                 player input ─▶ Commands (tactics, subs, timeouts) ─▶ simulation
```

`AGENTS.md` turns these into the day-to-day sim rules.

- **The simulation never touches `Node`, the scene tree or autoloads,** and every random roll goes
  through an injected `RandomNumberGenerator`. The same seed and inputs give the same match, and
  everything runs headless.
- **The graphics only consume records.** A 3D athlete will animate toward keyframes; it never
  decides outcomes.
- **Players influence the sim only through commands** at legal decision points: between rallies
  (subs, timeouts, tactic changes) and before a match (lineups, systems). Every in-rally choice
  goes through the `DecisionProvider` (M7b), so a human provider (arcade input, coach shouts) can
  be plugged in.
- **Gender is chosen at new game.** Anything that depends on it (net height, generation ranges,
  calibration targets) reads it from the world or competition rules (`RulesProfile`).
- **The world advances in daily ticks** (decision 9).
- **Simulation work is deterministic and isolatable.** Each match is seeded from
  `(world_seed, match_id)`, reads a snapshot of its inputs and returns a result without touching
  shared state, so it can run on worker threads (docs/technical-notes.md §1).
- **Detail where a human is watching.** Matches in a league with a human manager's club, and every
  match a human's club plays, use the detailed engine; everything else uses the quick model
  (decision 39). Both produce the same `MatchResult` box score (M11b).
- **The replay is a timeline of key events** (R1): each entry has a time, the event and where every
  player is and what they're doing. The text printer and the 2D player read it now; 3D will
  interpolate between the same entries. Playback is a pure function of time
  (docs/replay-viewer.md §2).

### Multiplayer seams (apply now)

Multiplayer is built late (docs/multiplayer.md), but these rules apply to today's work. Each names
the chunks it attaches to. They cost little now and are expensive to retrofit.

1. **Every human input is a serialisable command.** True for `MatchCommand` (athlete keys, not
   objects) and the career's commands. Keep it true for everything the UI does to the world
   (training plans, transfer offers, tactics, lineups, contract talks): the UI builds a command,
   the sim validates it and returns a reason string when it refuses, then applies it. UI code never
   writes to world objects directly. Add `to_dict()`/`from_dict()` and a round-trip test as each
   command type appears. Free-text fields such as `MatchCommand.reason` are for logs only and never
   reach another player. *(M7, the G-chunks, E1, E2.)*
2. **No singleton "the player".** There's no global "the human's team" (the legacy
   `PlayerChoiceState` pattern). The world holds managers (E4), each flagged human or AI with an
   owner ID, and any number can be human. *(E4, G1, G2.)*
3. **The rally engine can stop and resume at a decision point.** A `DecisionProvider` may answer
   "pending": the match stops (`MatchSimulation.awaiting_decision`) and, once answered, replays the
   rally from its start with the restored RNG state (M7b). Never block inside a loop waiting for an
   answer: live shouts (N5) and the arcade provider depend on this, and a server can't block one
   room while it waits for a player. *(M7b.)*
4. **Inputs have a logical position, not a time.** Commands carry (date, match, set, rally, decision
   index), and the RNG never draws differently because of when something arrived, only because of
   what arrived and at which logical position. *(M7, M7b, C1.)*
5. **Hidden information is marked as hidden.** Scouting fog (G3), other managers' standing orders
   and tactics, the hidden timeout effect (M7c) and AI intentions must be identifiable in the data,
   so a per-manager view (`CareerLoop.athlete_view()`) can leave them out. *(G3, M7c, E4, E5.)*
6. **The replay player accepts a growing timeline.** The playback controller (R3) and the live
   match (R6) play a timeline that gets events appended while it plays; keep it so. *(R1, R2, R6.)*
7. **Standing orders are data.** A manager's preferences for what to do when they aren't there to
   decide (lineup rules, sub habits, "timeout after a run of 3") are stored on the manager entity
   and read by the AI. Single player uses them for quick-sim; multiplayer uses them for offline
   managers and quick matches. *(E4, E5, M7.)*
8. **Saves are server-portable.** The save format loads headless with no UI state, so a server can
   host a world started as a single-player career. *(P1.)*

## 4. Phases

| Phase | Outcome | State | Depends on |
| - | - | - | - |
| **0. Foundations** | The sim runs headless with tests; repo clean; legacy dependency cut | Done | — |
| **1. Match engine** | Full rally loop, FIVB rules, libero, subs, timeouts, fatigue, box score, AI decisions, calibration | Done; follow-ups | 0 |
| **2. Replay & presentation** | Timeline, text printer, 2D player, then 3D replay and the replay viewer | 2D and the playback controller done; 3D, V and R8+ not started | 1 |
| **3. World model** | Nations, talent pools, athletes, clubs, leagues, national teams | Done; data follow-ups | 0 |
| **4. Calendar & competitions** | Daily calendar, formats, domestic, club and international competitions, rankings | Done; follow-ups | 3, 1 |
| **5. Athlete lifecycle** | Ageing, training, form, injuries, intake, retirement | A1, A1.1, A4 done; A2, A3 ask first | 3, 4 |
| **6. Economy & AI clubs** | Contracts, transfers, finances, AI managers, job market | First versions of all six | 3, 5 |
| **7. Game loop & UI** | Career start, hub, squad, tactics, match day, browsing | Club career playable; G0 done; G1 partial | 1–6 |
| **8. Persistence, performance, polish** | Save/load, then performance, balance and calibration (last before polish, decisions 64, 79), retiring legacy, polish | P1, P4.1, P4.2, P6, P6.1 done; P2 partial, rest deferred to the end | all |
| **9. Multiplayer** | Server, head-to-head, ranked ladder, shared and async worlds | Server logic of N0–N4, N7, N8, N14; clients open | 7, 8 |

## 5. Next up

A suggestion, in order; reorder freely. Each needs nothing from the user (the E-pieces need only a
"done when" confirmed, section 6). Features come first; speed, balance and calibration wait for the
end (decisions 64, 79), and visuals come after the sim and the manager game (decision 2).

**The match and its screens**
1. **M2.1** The failing outcome test: find whether spike errors became too rare or the test's
   seeds are too few. A correctness check before more is built on the engine.
2. **G4.4** AI managers choose a system per opponent and keep it in their standing orders.
3. **G4.2** Editing tactical positions and serving formations in systems (lets M6c's screening
   warning fire).
4. **R6.1** Re-host the legacy match-UI panels (lineups, subs, tactics) on the live screen.
5. **P6.2** (display part) Show suspensions on the squad and lineup screens.
6. **M9.1** Per-set box-score lines, with a by-set filter on the match stats screen.

**The manager game**
7. **E4** Managers' stylistic preferences in signings and lineups: players who fit the roles of the
   manager's system (decisions 70, 75).
8. **E2** Naturalisation and national-team eligibility; late registrations by AI clubs; the real
   roster rules (decision 62: find the figures, then foreign-player caps per league).
9. **E3** Income and costs: sponsors (W4b's), gate takings, club-competition prize money, coach
   salaries and stadium overheads.
10. **E6** National-team jobs, held with a club job by game mode (decision 5); out-of-work
    managers' reputations fading.
11. **G1** The national-team game modes (needs 10), then difficulty and the start-of-career stadium
    and budget view.

**Multiplayer, server side and client** (docs/multiplayer.md)
12. **N2.1** TLS in practice (or document the reverse-proxy route); **N1.2** a smaller server build;
    **N8.1** the rating period as a server setting; **N14.1** lobby chat, word filter, report tools.
13. **N4** The client side of a head-to-head match, then **N7.1** the team-builder screen.

**Visuals** (decision 2)
14. **R4** 3D court replay, ball only; then **G7**'s prototype (docs/athlete-models.md).

**Last, before polish** (decisions 64, 79): P2's remaining speed work and P2b, then P3, M10b.1,
M10b.2 and C6.1.

When the user is ready: A2 (training) and A3 (form and niggles) unblock A2b, A3b, C2.2, C5.4.2 and
E5's rest rotation. The injury part of A3 is designed (docs/injuries.md).

## 6. Waiting on the user

- **E4** Should owners have stylistic goals ("play our youth"), or only pick managers whose style they like?
- **A3** Injuries are designed (docs/injuries.md). Still open: can a player play on with a niggle (the
  spec's "ongoing" injuries), and at what cost? How does form work: the sine waves in the spec,
  recent results, or both?
- **A2** Training: how much does the manager set (a weekly plan, individual focus, or intensity only)?
  Does an assistant do it by default? Do sessions happen daily, each with its injury roll?
- **E6** Are managers sacked mid-season, or only at its end as now?
- **E5** Season goals: a human manager's ambition counts as neutral when the board sets the goal.
  Should the human state one (a promise at the season's start), or keep it neutral? Decision 75 allows
  one to three stated goals; only the league goal exists. Which others come first (the cup, a
  continental place, finances, as in E6's left list), and does missing any one of them cost
  confidence, or only missing all?
- **C5.1** Indoor volleyball has never been on the Commonwealth Games' programme (only beach, and not
  at Glasgow 2026), and the European Games had it only in 2015. Both are in, as the GDD lists them:
  keep them, or drop either?
- **P6.2** Does a suspension not served by the season's end carry into the next (today it lapses)?
  Should aggression bring longer bans, and can coaches be disqualified?
- **"Done when" to confirm** for the E-pieces in Next up (proposed): E4, a seeded run where
  managers' signings and lineups fit their system's roles measurably better than chance; E2, a
  seeded case of a player naturalising and switching national team, and a league's foreign-player
  cap holding through a transfer window; E3, a season's club accounts showing each new income and
  cost line; E6, national-team managers hired, sacked and rehired over seeded years.
- **Data only the user can give:** regional name lists (W1.2), club names and cities (W3.1), real
  manager names (E4).
- **Design questions still open:** docs/multiplayer.md §8 (shouts, decision clock, price function,
  official server, notifications), docs/animation.md §7 (clip sources, handedness, how far
  variation goes), docs/replay-viewer.md §8 (live layout, replays from older sim versions).

## 7. Open chunks

### Board

**Phase 1: Match engine**

| ID | What | Status | Needs |
| - | - | - | - |
| M2.1 | `outcome_sets_test::test_main_outcomes_all_occur` fails (no spike error in its 3 seeded matches, already at 93a4743): find whether spike errors became too rare or the test's seeds are too few. | todo | — |
| M3.1 | Bad sets by type: roll for the kind of bad set (tight over the net, tight own side, short, long, low) and model its flight, with short the commonest (decision 40(d)). | idea | — |
| M9.1 | Per-set box-score lines, for a by-set filter like the legacy stats screen (decision 22). | todo | a screen that needs it |

**Phase 2: Replay and presentation**

| ID | What | Status | Needs |
| - | - | - | - |
| R4 | 3D court replay, ball only (spec below). | todo | — |
| R5 | 3D athletes (spec below). | late | R4 |
| R6.1 | Re-host the legacy match-UI panel layouts (lineups, subs, tactics) on the live screen; the calls themselves already work. | todo | — |
| R7 | Retire legacy match logic (spec below). | late | R5, R6.1 |
| R8–R16 | The replay viewer: seekable playback, cameras, POVs, multi-view, replay UI, overlays, "what they saw", auto director, sharing. | todo | R4 (specs: docs/replay-viewer.md §7) |
| V0–V9 | Animation: bench, modifier stack, contact planner, clips, dig, locomotion, gaze, motion signature, secondary motion, body proportions. | todo | R5 (specs: docs/animation.md §6) |

**Phase 3: World model**

| ID | What | Status | Needs |
| - | - | - | - |
| W1.2 | Regional name lists: `name_region` is the continent and names are one global list. | todo | name data |
| W3.1 | Club names and cities (no data yet); promotion places beyond the default of 2. | todo | data |
| W4b.1 | The backers: shelved (decision 69). | idea | — |
| W4b.2 | The elephant stadium upgrade easter egg. | todo | E3's stadiums |

**Phase 4: Calendar and competitions**

| ID | What | Status | Needs |
| - | - | - | - |
| C2.2 | The Olympic injury 13th (a squad rule). | todo | A3 |
| C5.4.2 | Rest after a summer of national duty. | todo | A3 |

**Phase 5: Athlete lifecycle**

| ID | What | Status | Needs |
| - | - | - | - |
| A1.2 | Teenage growth by gender (girls finish growing earlier); early burn-out (potential that falls). | idea | — |
| A2 | Training (spec below). | ask-first | — |
| A2b | Play designer and familiarity (spec below). | todo | A2 |
| A2c | Novel tactics and how the world adapts to them (spec below). | idea | M3b, A2b, E4, E5 |
| A3 | Form and injuries (spec below). | ask-first | — |
| A3b | In-match injuries (spec below). | todo | A3 |
| A5 | Long-term societal factors (spec below). | late | W2 |

**Phase 6: Economy and AI clubs**

| ID | What | Status | Needs |
| - | - | - | - |
| E1 | Contracts and free agency (spec below). | partial | — |
| E2 | Transfers (spec below). | partial | — |
| E3 | Finances (spec below). | partial | — |
| E4 | Managers as entities (spec below). | partial | — |
| E5 | AI manager decisions (spec below). | partial | A3 for rest rotation |
| E6 | Manager job market (spec below). | partial | — |

**Phase 7: Game loop and UI**

| ID | What | Status | Needs |
| - | - | - | - |
| G1 | Career start (spec below). | partial | E6 for national-team modes |
| G4.2 | Editing tactical positions and serving formations in systems; M6c's screening warning needs a serving formation before anything can trigger it. | todo | — |
| G4.4 | AI managers choose a system per opponent and keep it in the same standing order (`ManagerData.OPPONENT_SYSTEMS`); today they choose once a season by squad fit (E5). | todo | — |
| G7 | Player editor (spec below). | todo | — |

**Phase 8: Persistence, performance, polish**

| ID | What | Status | Needs |
| - | - | - | - |
| P4 | Remove legacy (spec below). | late | R7 |
| P5 | Calendar display in local calendars (spec below). | late | — |
| P6.2 | Suspensions, more: show them on the squad and lineup screens; whether an unserved one carries into next season (today it lapses); longer bans for aggression; coaches' disqualifications. | todo | — |
| P7 | Revisit simultaneous contacts (spec below). | late | — |
| P8 | Watchable warm-up (spec below). | late | R5 |

**Speed, balance and calibration** (decisions 64, 79: all of it waits until just before polish;
first-guess numbers and today's speed stay as they are until then)

| ID | What | Status | Needs |
| - | - | - | - |
| P2 | Performance (spec below). | late | the other phases' features |
| P2b | Native sim core (spec below). | late | P2 |
| P3 | Balance passes (spec below), including every chunk's first-guess numbers (nation culture, economy, loans, managers' leans, ageing). | late | the other phases' features |
| M10b.1 | Calibration bands for the women's game and for lower levels; every world uses elite men's bands now. | late | P3 |
| M10b.2 | Side-out and transition attacks differ only through the set (51 % against 43 % kills at M10b); decide whether transition play needs more. | late | P3 |
| C6.1 | Tune the club-coefficient points (first guesses; the national ranking was checked against the FIVB's documents). | late | targets |

**Phase 9: Multiplayer**

| ID | What | Status | Needs |
| - | - | - | - |
| N1.2 | A smaller server build: it carries the game's models and textures. | todo | — |
| N2.1 | TLS in practice: `listen()` takes `TLSOptions` but nothing sets up a certificate or tests `wss://` (or document the reverse-proxy route). Session expiry and docs/protocol.md are done. | partial | — |
| N4 | Head-to-head match: the client side (spec below). | partial | R6 |
| N7.1 | The team-builder screen; choosing a team from a server's world or an uploaded save in the lobby. | todo | N4 |
| N8.1 | How long a rating period is (a server setting); the official global ladder (N13). | todo | — |
| N14.1 | Chat outside rooms (lobbies), a word filter for free text, admin tools to read reports. | todo | — |
| N5, N6, N9–N13, N15, N16 | Coach shouts, match speeds, shared career worlds, live career match days, absence, async leagues, server list and guide, web and mobile clients, spectators. | todo | Phase 7, P1, P2 (specs: docs/multiplayer.md §7) |

**After the first release**

| ID | What | Status | Needs |
| - | - | - | - |
| G7.1 | A savefile editor (decision 78). | late | G7 |
| E5.2 | Revisit what season goals drive: squad building, young players' minutes, the owner's and fans' mood (decision 76). | late | E5 |

### Specs

Each spec says why, what is left, when it is done, and what to read first where that is known.
"Done when: to agree" means the original plan gave no checkable criterion; agree one with the user
before starting.

#### R4 · 3D court replay, ball only
`todo` · decision 7
- **Scope:** port the court and camera (`CameraController`) and drive `Ball` from the trajectory
  parameters in the record.
- **Done when:** to agree.
- **Read first:** docs/legacy-inventory.md §9; docs/replay-viewer.md §2 (playback is a pure
  function of time).

#### R5 · 3D athletes
`late` (visuals are the lowest priority, decision 2) · needs R4
- **Scope:** a new `ReplayAthlete` node that reuses the legacy models (placeholders for now),
  animations and IK but takes keyframes and contact events from the record. No state machine
  decides outcomes. Animation selection per touch type. IK and procedural animation are the V
  chunks (docs/animation.md).
- **Done when:** the GDD's open 3D bug list passes as acceptance checks: acceleration and
  deceleration on direction changes, a cooldown on repeated block jumps, dig IK in the vertical
  plane, and no diagonal jumps from unfinished transitions.

#### R7 · Retire legacy match logic
`late` · needs R5, R6.1
- **Scope:** once R5 and R6 match the old features, archive the `Scripts/State/*` state machines and
  the `TeamNode`/`MatchManager` logic (decision 23).
- **Done when:** to agree.

#### A2 · Training
`ask-first` (decision 52)
- **Scope as first planned:** a training stage (the old `TrainingStage` stub went in P4.2) for a
  weekly schedule around fixtures, travel and recovery, and time split per player by skill
  focus, physical training (jump, speed, acceleration, arm swing; needed from about 28 to slow
  decline), load, and the connection (chemistry) bonus. Setter–hitter connection allows riskier
  quick sets off bad passes. Clubs only; national teams don't train long-term. A1's training age
  may feed it.
- **Done when:** to agree with the user.

#### A2b · Play designer and familiarity
`todo` · needs A2
- **Scope:** teams design plays (dummy runs plus attack options meant to overload blockers), and
  players' familiarity with each play grows through training and raises its success in matches.
  Communication and familiarity also feed M3c's receiver calls, which treat both as neutral (0.5)
  until then.
- **Done when:** to agree.

#### A2c · Novel tactics and how the world adapts to them
`idea`, not scheduled · builds on M3b (perception), A2b (plays and familiarity) and E4/E5
(manager preferences)

A new tactic works best before opponents have seen it. Examples: a back-row middle dummying a quick
from the front (a legal `decoy_lane`, see docs/role-model.md); a hitter who approaches the second
ball as if to spike it and releases a set at the last moment. Model each tactic's surprise value as
something opponents erode:

- *Direct encounters:* each time a team defends against the tactic, its blockers and defenders read
  it better next time (feeds M3b perception: less chance of biting on the decoy or the fake).
- *Scouting:* a club's scouts (E3) and video of matches it didn't play in (G3's fog of war) let it
  learn the tactic without facing it, more slowly and less completely.
- *Diffusion:* as the tactic spreads, more teams know the counter by default, so the edge shrinks
  league- or world-wide. Copying is an AI manager choice (E4, E5): innovative managers adopt early,
  conservative ones late.
- *Data:* per team (or manager), per tactic, a counter-familiarity value that rises with exposure
  and decays slowly when unused. It is stored in the save and updated only between matches, so
  in-match simulation stays a pure snapshot (docs/technical-notes.md §1).

#### A3 · Form and injuries
`ask-first` (decision 52)
- **Decided (72):** injuries come from a per-athlete brittleness number, rolled before each point and
  each training session; how far under the roll falls sets the severity, from a day off to the season;
  major ones can permanently lower physical attributes. Brittleness is visible; age, major injuries and
  fatigue raise it (74). Formulae and numbers: docs/injuries.md. Open questions: section 6.
- **Scope as first planned:** a condition stage (the old `PlayerConditionStage` stub went in P4.2).
  Form comes from stacked sine
  waves plus a separate training/match-performance term. Injuries are either *acute* (out for a set
  time) or *ongoing niggles* (reduced physicals and higher acute risk while the player pushes
  through). Risk depends on load and age. A physio shortens recovery (E3).
- **Done when:** to agree with the user.

#### A3b · In-match injuries
`todo` · needs A3 · decision 72 (a roll before each point for each athlete on court)
- **Scope:** players can be injured during a rally, with A3's risk (brittleness, load, age, niggles) and a higher
  chance on landings near the net (M6b) and on dives. A serious injury stops the rally, which is
  replayed (17.1.1). The player leaves through M7d's chain, down to the team being incomplete and
  losing the set or the match. AI managers may also take off a player whose niggle is getting
  worse. The injury and its length carry on into A3's lifecycle. `MatchCommand.forced_removal`
  is the test-only stand-in until then.
- **Done when:** seeded matches show injuries at a plausible rate, and a seeded case runs the chain
  all the way to an incomplete team.

#### A5 · Long-term societal factors
`late`
- **Scope:** slowly drifting per-nation factors (sport popularity, investment, demographics, …) that
  change the size and average strength of youth intake over decades, plugged into W2's
  `TalentPoolModel.pool_for()` interface (decision 1).
- **Done when:** to agree.

#### E1 · Contracts and free agency
`partial` · landed: wages, contract ends, AI renewals, the human's Renew and Release (CHANGELOG E1)
- **Left:** negotiation beyond the player's demand, promises (playing time), happiness, agents.
  The first plan (the old `negotiate_contracts` stub, removed in P4.2): clubs' spending priorities
  against each athlete's goals, promises, wage demand and expected court time; happiness and the
  wish to re-sign from the offer's quality and whether promises were kept. Retirement
  driven by contract (A4 retires by age and ability only).
- **Done when:** to agree. Numbers so far are placeholders.

#### E2 · Transfers
`partial` · landed: the Transfers tab, AI transfers in the summer and winter windows, transfer windows with Italy's registration rules, AI bids, loans and loan offers (CHANGELOG E2)
- **Left:** naturalisation (a player from a lower-GDP nation who signs in a richer one may naturalise, unless
  national-team pay or a move to another country stops it; national-team eligibility follows);
  late registrations by AI clubs (only the human's are restricted: the AI's summer moves fall in
  the first period); league-specific foreign-player caps. Real roster rules to revisit (decision 62): Italy's SuperLega requires a
  minimum number of Italians on court (set by Lega Pallavolo Serie A each season; figures to find in
  its RAC rules); Turkey's leagues have used "3+1" and later "2+1" foreign-player rules (two on court,
  one on the bench); Korea's V-League allows one foreign and one Asian-quota player (three from
  2027-28) with fixed salaries and replacements only to the fifth round; Japan's SV.League allows
  three foreign players from 2026-27.
- **Done when:** to agree.

#### E3 · Finances
`partial` · landed: club balances, budget and league prize money in, wages out (CHANGELOG E3)
- **Left:**
  - *Income:* sponsors (W4b's are in the world, unused), possibly with performance or composition
    clauses (Venus Packaging is the default); gate takings from stadium size, form, style of play,
    star popularity, local economy (PPP), weekday and whether it's a final; concession prices;
    prize money for the club competitions (C4).
  - *Costs:* coach salary, stadium overheads and upgrades, facilities spending.
  - *Staff:* physio, assistant coaches, fitness coach, scouts (G3's two scouts are a placeholder).
  - The club's budget split between training, facilities, staff, scouting and operations.
  - Board expectations beyond E6's league target.
- **Done when:** to agree.

#### E4 · Managers as entities
`partial` · landed: `ManagerData` for every club and national team (CHANGELOG E4)
- **Left:** real manager names (data); acting on the strategic preferences (youth or stars, rest
  policy, contract style), which is E5; decision 70: managers' stylistic preferences in signings and
  lineups (players who fit the roles of the manager's system), with the manager in charge of signings
  and the club judging them by its stated goals (E6). Decision 75: the club sets the budget, the wage limit and
  one to three stated goals, can only hire and sack, and can't block a sale.
- **Done when:** to agree.

#### E5 · AI manager decisions
`partial` · landed: system choice by squad fit; signings, renewals and lineups by youth_vs_stars and contract style; season goals from decision 65's criteria, judging the manager (CHANGELOG E5)
- **Left:** rest rotation (waits for A3), driven by the manager's preferences (E4). From the stubs removed in P4.2: *match preparation* per opponent
  (the squad from fatigue, injuries and fit; libero use; the starting rotation; serve targets such
  as a weak passer or the libero; receive plans and play calls); *season planning* (a goal such as
  a top-half finish or a semi-final, sponsor and fan expectations, depth and contingency lineups,
  minutes for young players, resting stars to peak for decisive matches); and *after each match*,
  the result against the goal, morale, and the next training focus (with A2).
- **Done when** (decision 59): AI managers sign, keep and start players by their preferences (youth
  or stars, contract style), and a seeded run over several seasons shows it (youth-minded clubs end
  up younger; star-minded ones needn't end up stronger, decision 73); rest rotation follows the
  manager's rest policy once A3 lands.

#### E6 · Manager job market
`partial` · landed: boards, targets, sackings, offers, rehiring (CHANGELOG E6)
- **Left:** mid-season sackings; applying for jobs; national-team jobs, held together with a club job
  depending on game mode (offered on performance, assigned automatically, or declined: decision 5,
  G1); board goals beyond the league (cups, finances, youth); out-of-work managers' reputations
  fading. Numbers are first guesses.
- **Done when:** to agree.

#### G1 · Career start
`partial` · landed: the club game from `GameMain` (CHANGELOG G1)
- **Left:** the national-team game modes (club and national team offered on performance, national
  team assigned automatically, national team only; they need E6's national-team jobs, and the play
  policy must then cover national teams, decision 39); difficulty; showing the stadium and budget
  and setting up training and budget allocation at the start (E3, A2).
- **Done when:** to agree.

#### G7 · Player editor
`todo` · decisions 69 and 77
- **Scope:** a screen with an athlete's stats on one side and a 3D model with modifiable physical
  attributes on the other, open only before a game is started (decision 77). MakeHuman targets as blend
  shapes on one base athlete. Edits go through commands, and appearance is saved data the sim never
  reads.
- **First:** the prototype in docs/athlete-models.md, which decides whether the approach holds.
- **Done when:** to agree.
- **Read first:** docs/athlete-models.md.

#### P2 · Performance
`late` (decision 79) · partial · landed: three passes; playing ahead while the manager reads; typed planner state and role behaviours kept across rallies; cheaper role, setter, condition and planner lookups; cheaper movement planning, set assessment and decision point (CHANGELOG P2)
- **Left:** the budget holds only once the manager has spent a while on the hub (on 2 cores), since a
  week's work is several seconds of one core's time, mostly the human league's detailed matches. What
  is left is interpreter overhead spread over many small steps: the movement planner is still about
  30 % of a background rally (setting up each rally's tracks, about 24 `PlayerTrack`s; the defensive
  plan lookups asked again in the set, attack and block phases); the set assessment about 11 %
  (evaluating the attacking options about 4 %); recording in background mode (the timeline about 5 %,
  the box score 2 %); the decision point about 8 % (AI substitutions, the libero check, tempers).
  Then decide on P2b.
- **Done when** (decision 63): "continue" through a match day takes at most 1 s on a default-size
  world, with the other matches simulated in the background while the human plays.
- **Read first:** `tools/perf/bench_match.gd`.

#### P2b · Native sim core
`late` (decision 79; exploratory) · decision 11
- **Scope:** port the rally engine to Rust (gdext) or C++ (godot-cpp) behind the same interface
  (docs/technical-notes.md §2).
- **Done when:** it matches the GDScript version seed for seed on the M10 harness.

#### P3 · Balance passes
`late` · decision 64: just before polish
- **Scope:** use the M10 harness at world scale and check that dynasties, upsets and talent flows
  look plausible. Known leads: small strong nations (Slovenia, Serbia) come out too weak and India and
  Indonesia too strong, since culture comes from results and W2 counts population again
  (docs/nation-data.md); clubs in rich nations have far more wage room than the rest (budgets follow
  GDP, wages don't); national
  teams' mean overall rises about 3.5 over 20 years (A4); a tiny world's intake can run dry (E2);
  every club's mean age falls from 28 to about 25 over five year ends (E5, 2026-12-06).
- **Done when:** to agree; this chunk needs measurable targets before it starts.

#### P4 · Remove legacy
`late` · needs R7 · decision 23
- **Scope:** archive whatever in `Scripts/` and `Scenes/` has been superseded
  (docs/legacy-inventory.md) and promote `_newhierarchy/` to the top level.
- **Done when:** to agree.

#### P5 · Calendar display
`late` (fun)
- **Scope:** show dates in local calendars, e.g. the Juche calendar for the DPRK.

#### P7 · Revisit simultaneous contacts (rule 9.1.2)
`late` · decision 27
- **Scope:** until then, action resolution never produces one: team-mates never touch the ball at the
  same instant (M3c), and a ball contested above the net goes to one team. Decide whether joust and
  simultaneous team-mate contacts are worth modelling.

#### P8 · Watchable warm-up
`late` (polish) · needs R5
- **Scope:** the official warm-up (rule 7.2: 10 minutes at FIVB events, otherwise 6 or 10, from the
  F8 `RulesProfile`) plays with R5's warm-up animations. The player can watch all of it, and it
  ends at the allotted time; skipping, which most players will do, goes straight to the match.

#### N4 · Head-to-head match, full speed
`partial` · landed: lobby, invite codes, ranked results, the decision clock (CHANGELOG N4)
- **Left:** streamed timeline playback on a client (multiplayer seam 6) and the result screen, with
  R6's live view; AI cover on disconnect is in N2.
- **Done when:** two clients on localhost play a full match from the lobby to the result screen.

## 8. Where the design documents landed

| Document item | Chunk |
| - | - |
| Main menu, one-off game, tournament mode, settings and autosave | G0, P1 |
| New career, budget, home screen, transfers, naturalisation | G1, G2, E2, E3 |
| Calendar, list of matches, injury duration display | C1, G2, A3 |
| Training, play designer, familiarity, setter–hitter connection | A2, A2b |
| Sponsors, gate takings, stadium, staff | E3 |
| Simulation flags, threading, avoiding big central lists | C1, P2 (docs/technical-notes.md) |
| Olympics, Worlds, continentals, VNL, multi-sport games, Asian Club | C2, C4, C5 |
| Funding gimmick and easter eggs | W4b |
| Bugs list (legacy 3D) | R5 acceptance checks; the team-picker bug in G0 (fixed) |
| Process flow: roles definition | M5 (`PlayerRoleDefinition`) |
| Process flow: world creation, season plan, national teams | W2–W5, E1, E5 |
| Process flow: rally outcome sets, threat model, attack types | M2b, M3, M3b, M3c |
| Process flow: point-break / set / match reviews | M7, M7c, E5 |
| Development team ("future editions") | Deferred to a later release (decision 16) |
| Process flow: JumpDecayModel fatigue | M8 |
| Process flow: form sine waves, acute vs ongoing injuries | A3 |
| Process flow: remove `_phase_trajectory`, `_choose_player_by_skill` | M1b |
| Note on managers and clubs (`docs/Just a note about managers and clubs.odt`) | E4 (decision 70) |

## 9. Other documents

| File | What it holds |
| - | - |
| `CHANGELOG.md` | Every chunk that has landed: a one-line summary each, then the full entries. |
| `docs/decisions.md` | Every answered design question, numbered (decisions 1–79). |
| `docs/nation-data.md` | Where GDP and volleyball culture come from, the formula, and when Great Britain plays. |
| `docs/athlete-models.md` | Options for customisable 3D athletes and the recommendation (G7). |
| `docs/injuries.md` | Brittleness and injuries: the research, the formulae and the numbers (A3, A3b). |
| `docs/technical-notes.md` | Background simulation threads; GDScript against C#, C++ or Rust. |
| `docs/timeouts.md` | The timeout research and the model M7c built. |
| `docs/legacy-inventory.md` | Every legacy file and what happens to it. |
| `docs/multiplayer.md` | Multiplayer design and the specs of chunks N5 on. |
| `docs/protocol.md` | The server's wire protocol as the code has it (N2.1). |
| `docs/animation.md` | IK and procedural animation, and chunks V0–V9. |
| `docs/replay-viewer.md` | Rewind, slow motion and cameras, and chunks R8–R16. |
| `docs/role-model.md`, `docs/movement-review.md`, `docs/spike-contact.md` | Designs behind M5, M12 and M2c's spike contact. |
