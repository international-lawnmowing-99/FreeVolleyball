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

## 2. Where things stand (2026-12-05)

- **Playable:** a single-player club career. The title screen leads to a new career (men's or
  women's, a world size and seed, a nation and a club) and the career hub: inbox, squad with
  contracts and scouting, tactics with a system editor, transfers within transfer windows,
  competitions (tables, brackets, rankings, champions), a live match day on the 2D court with
  between-rally calls, board targets and sackings, saves and autosave.
- **Underneath:** the detailed match engine (the full rally loop and FIVB rules, fatigue, pressure,
  perception, calibrated to elite men's bands), a quick model for leagues without a human manager
  (decision 39), a generated world of 222 nations, domestic seasons, club and international
  competitions on real-world calendars, ageing, intake and retirement, first versions of
  contracts, transfers, finances, AI managers and the job market, and a headless server with
  head-to-head logic.
- **Not yet:** training, form and injuries (A2, A3: ask first); national-team careers and the one-off
  and tournament modes (G0, G1); anything 3D (R4, R5, V0–V9); the replay viewer (R8–R16);
  multiplayer clients and shared worlds (N4 on).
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
| **2. Replay & presentation** | Timeline, text printer, 2D player, then 3D replay and the replay viewer | 2D done; R3 partial; 3D, V and R8+ not started | 1 |
| **3. World model** | Nations, talent pools, athletes, clubs, leagues, national teams | Done; data follow-ups | 0 |
| **4. Calendar & competitions** | Daily calendar, formats, domestic, club and international competitions, rankings | Done; follow-ups | 3, 1 |
| **5. Athlete lifecycle** | Ageing, training, form, injuries, intake, retirement | A1, A4 done; A2, A3 ask first | 3, 4 |
| **6. Economy & AI clubs** | Contracts, transfers, finances, AI managers, job market | First versions of all six | 3, 5 |
| **7. Game loop & UI** | Career start, hub, squad, tactics, match day, browsing | Club career playable; G0, G1 partial | 1–6 |
| **8. Persistence, performance, polish** | Save/load, performance, balance, retiring legacy, polish | P1, P6 done; P2 partial | all |
| **9. Multiplayer** | Server, head-to-head, ranked ladder, shared and async worlds | Server logic of N0–N4, N7, N8, N14; clients open | 7, 8 |

## 5. Next up

A suggestion, in order; reorder freely. Each needs nothing from the user.

1. **P4.1** Archive the dead legacy files (small).
2. **R3** Move the debug scene onto the playback controller and retire `CourtMiniMap`.
3. **C3.1** Clash checks between the domestic, club and international calendars.
4. **G0** The one-off game and tournament modes.
5. **E5** AI squad building and lineups (rest rotation waits for A3).
6. **E2** Loans and AI bids for the human's players.
7. **P2** A time budget per in-game day and background pre-simulation.

When the user is ready: question sessions for A2 (training) and A3 (form and injuries).

## 6. Waiting on the user

- **W1.1** Nation data: GDP per capita, volleyball culture and ISO codes for each nation, and
  whether England, Scotland, Wales and Northern Ireland stay alongside Great Britain.
- **W4b.1** The backers (the GDD's funding gimmick: people who fund the game appear as players in a
  minor professional league): keep the idea?
- **E4** The questions in `docs/Just a note about managers and clubs.odt`: how roles fit signing and
  lineups, and whether owners have stylistic goals.
- **M11b.1** Should quick-model national-team matches count box scores, and who would watch them?
- **N1.1** The headless server export preset. There is no `export_presets.cfg` now (the user removed
  the old Godot 3 one on 2026-12-05), so presets need the user's export setup.
- **A2, A3** Training, and form and injuries: ask many clarifying questions first (decision 52).
- **Design questions still open:** docs/multiplayer.md §8 (shouts, decision clock, price function,
  official server, notifications), docs/animation.md §7 (clip sources, handedness, how far
  variation goes), docs/replay-viewer.md §8 (live layout, how long to keep timelines, replays from
  older sim versions).

## 7. Open chunks

### Board

**Phase 0: Foundations**

| ID | What | Status | Needs |
| - | - | - | - |
| F8.1 | Read the rest of `RulesProfile`: court dimensions (`CourtGeometry` from the profile; `validate()` rejects a non-standard court until then), timeout length, technical timeouts, the set interval. The warm-up is P8. | todo | — |

**Phase 1: Match engine**

| ID | What | Status | Needs |
| - | - | - | - |
| M3.1 | Bad sets by type: roll for the kind of bad set (tight over the net, tight own side, short, long, low) and model its flight, with short the commonest (decision 40(d)). | idea | — |
| M9.1 | Per-set box-score lines, for a by-set filter like the legacy stats screen (decision 22). | todo | a screen that needs it |
| M10b.1 | Calibration bands for the women's game and for lower levels; every world uses elite men's bands now. | todo | — |
| M10b.2 | Side-out and transition attacks differ only through the set (51 % against 43 % kills at M10b); decide whether transition play needs more. | todo | — |
| M11b.1 | Box scores for national-team quick matches (see section 6). | blocked:user | — |
| M11b.2 | Setting errors in quick-model box scores. | todo | — |

**Phase 2: Replay and presentation**

| ID | What | Status | Needs |
| - | - | - | - |
| R2b.1 | Check whether two team-mates still stand on the same spot between touches (seen on seed 7, rally 2, before M12). | todo | — |
| R3 | Presentation adapter: move the debug scene onto the controller (spec below). | partial | — |
| R4 | 3D court replay, ball only (spec below). | todo | R3 |
| R5 | 3D athletes (spec below). | late | R4 |
| R6.1 | Re-host the legacy match-UI panel layouts (lineups, subs, tactics) on the live screen; the calls themselves already work. | todo | — |
| R7 | Retire legacy match logic (spec below). | late | R5, R6.1 |
| R8–R16 | The replay viewer: seekable playback, cameras, POVs, multi-view, replay UI, overlays, "what they saw", auto director, sharing. | todo | R4 (specs: docs/replay-viewer.md §7) |
| V0–V9 | Animation: bench, modifier stack, contact planner, clips, dig, locomotion, gaze, motion signature, secondary motion, body proportions. | todo | R5 (specs: docs/animation.md §6) |

**Phase 3: World model**

| ID | What | Status | Needs |
| - | - | - | - |
| W1.1 | Nation data from the user (section 6). | blocked:user | — |
| W1.2 | Regional name lists: `name_region` is the continent and names are one global list. | todo | name data |
| W3.1 | Club names and cities (no data yet); promotion places beyond the default of 2. | todo | data |
| W4b.1 | The backers (section 6). | blocked:user | — |
| W4b.2 | The elephant stadium upgrade easter egg. | todo | E3's stadiums |

**Phase 4: Calendar and competitions**

| ID | What | Status | Needs |
| - | - | - | - |
| C2.1 | Knockout draws that keep teams from the same pool apart (brackets follow the qualifying order now). | todo | — |
| C2.2 | The Olympic injury 13th (a squad rule). | todo | — |
| C3.1 | Clash checks between the domestic (`SeasonSchedule`), club (`ClubCircuit`) and international (`InternationalCircuit`) calendars. | todo | — |
| C5.1 | The other multi-sport games: African, European, Pacific, Arab and Commonwealth Games. | todo | — |
| C5.2 | Qualification tournaments, such as the continental Olympic qualifiers. | todo | — |
| C5.3 | The real VNL's weekly pools (one twelve-round stage now). | todo | — |
| C5.4 | National-team call-ups and rest around the club season. | todo | — |
| C6.1 | Check the ranking constants against the current FIVB document; tune the club-coefficient points (first guesses). | todo | — |

**Phase 5: Athlete lifecycle**

| ID | What | Status | Needs |
| - | - | - | - |
| A1.1 | Height growth in teenagers; late bloomers (potential that moves). | todo | — |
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
| E4 | Managers as entities (spec below). | partial | user (section 6) |
| E5 | AI manager decisions (spec below). | partial | A3 for rest rotation |
| E6 | Manager job market (spec below). | partial | — |

**Phase 7: Game loop and UI**

| ID | What | Status | Needs |
| - | - | - | - |
| G0 | Main menu and game modes (spec below). | partial | — |
| G1 | Career start (spec below). | partial | E6 for national-team modes |
| G4.1 | The legacy match-UI tactic editors (serve, receive and block options; docs/legacy-inventory.md §8), each edit a `MatchCommand`. | todo | — |
| G4.2 | Editing tactical positions and serving formations in systems; M6c's screening warning needs a serving formation before anything can trigger it. | todo | — |
| G4.3 | A system per opponent, kept as standing orders. | todo | — |
| G6.1 | Drawn brackets; tables and brackets for the club and international competitions (only their champions are kept now). | todo | — |

**Phase 8: Persistence, performance, polish**

| ID | What | Status | Needs |
| - | - | - | - |
| P1.1 | A replay storage policy (docs/replay-viewer.md §6). | todo | — |
| P2 | Performance (spec below). | partial | — |
| P2b | Native sim core (spec below). | idea | P2 |
| P3 | Balance passes (spec below). | todo | — |
| P4 | Remove legacy (spec below). | late | R7 |
| P4.1 | Archive the dead legacy files (spec below). | todo | — |
| P4.2 | Fill or archive the stub flow stages (spec below). | todo | — |
| P5 | Calendar display in local calendars (spec below). | late | — |
| P6.1 | Suspensions for later matches after a disqualification (C2's competition rules). | todo | — |
| P7 | Revisit simultaneous contacts (spec below). | late | — |
| P8 | Watchable warm-up (spec below). | late | R5 |

**Phase 9: Multiplayer**

| ID | What | Status | Needs |
| - | - | - | - |
| N1.1 | The headless server export preset (section 6). | blocked:user | — |
| N2.1 | TLS (`wss://`; `listen()` takes `TLSOptions`, or a reverse proxy), session expiry, a protocol document beyond `ServerMessages`' header. | todo | — |
| N4 | Head-to-head match: the client side (spec below). | partial | R6 |
| N7.1 | The team-builder screen; choosing a team from a server's world or an uploaded save in the lobby. | todo | N4 |
| N8.1 | How long a rating period is (a server setting); the official global ladder (N13). | todo | — |
| N14.1 | Chat outside rooms (lobbies), a word filter for free text, admin tools to read reports. | todo | — |
| N5, N6, N9–N13, N15, N16 | Coach shouts, match speeds, shared career worlds, live career match days, absence, async leagues, server list and guide, web and mobile clients, spectators. | todo | Phase 7, P1, P2 (specs: docs/multiplayer.md §7) |

### Specs

Each spec says why, what is left, when it is done, and what to read first where that is known.
"Done when: to agree" means the original plan gave no checkable criterion; agree one with the user
before starting.

#### R3 · Presentation adapter scaffold
`partial` · landed: `MatchPlaybackController` (CHANGELOG R3)
- **Left:** move `simulation_scene.gd` onto `MatchPlaybackController` as a thin debug UI; retire
  `CourtMiniMap`, the debug scene's step-through view (*Next Rally Step*, *Replay Last Point*) and
  the old per-rally dictionaries (`_snapshots_for_rally_steps`) it reads. R1 and R2 left this here.
- **Done when:** the debug scene reads only the timeline through the controller, nothing references
  `CourtMiniMap`, and the UI is checked by eye (a screenshot under xvfb).

#### R4 · 3D court replay, ball only
`todo` · needs R3 · decision 7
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
- **Scope as first planned:** `TrainingStage` (a stub today) for time split per player by skill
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
- **Scope as first planned:** `PlayerConditionStage` (a stub today). Form comes from stacked sine
  waves plus a separate training/match-performance term. Injuries are either *acute* (out for a set
  time) or *ongoing niggles* (reduced physicals and higher acute risk while the player pushes
  through). Risk depends on load and age. A physio shortens recovery (E3).
- **Done when:** to agree with the user.

#### A3b · In-match injuries
`todo` · needs A3
- **Scope:** players can be injured during a rally, with A3's risk (load, age, niggles) and a higher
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
  `WorldBootstrapStage`'s `negotiate_contracts` TODOs were the original hook (see P4.2). Retirement
  driven by contract (A4 retires by age and ability only).
- **Done when:** to agree. Numbers so far are placeholders.

#### E2 · Transfers
`partial` · landed: the Transfers tab, AI transfers at the season's end, transfer windows (CHANGELOG E2)
- **Left:** loans; AI bids for the human's players, arriving as stop events (from G2's plan);
  naturalisation (a player from a lower-GDP nation who signs in a richer one may naturalise, unless
  national-team pay or a move to another country stops it; national-team eligibility follows);
  Italy's late-registration rule and the extra registration each Italian team may make until
  20 March are in the data but not enforced; AI clubs don't use winter windows.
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
  - Board expectations beyond E6's league target.
- **Done when:** to agree.

#### E4 · Managers as entities
`partial` · landed: `ManagerData` for every club and national team (CHANGELOG E4)
- **Left:** real manager names (data); acting on the strategic preferences (youth or stars, rest
  policy, contract style), which is E5; the user's questions (section 6).
- **Done when:** to agree.

#### E5 · AI manager decisions
`partial` · landed: system choice by squad fit (CHANGELOG E5)
- **Left:** squad building, lineup and rest rotation (waits for A3), and season goals, all driven by
  the manager's preferences (E4).
- **Done when:** to agree.

#### E6 · Manager job market
`partial` · landed: boards, targets, sackings, offers, rehiring (CHANGELOG E6)
- **Left:** mid-season sackings; applying for jobs; national-team jobs, held together with a club job
  depending on game mode (offered on performance, assigned automatically, or declined: decision 5,
  G1); board goals beyond the league (cups, finances, youth); out-of-work managers' reputations
  fading. Numbers are first guesses.
- **Done when:** to agree.

#### G0 · Main menu and game modes
`partial` · landed: settings with autosave, the Antarctica fix (CHANGELOG G0)
- **Left:** the one-off game (pick two teams or random, with team evaluations; random picks weighted
  by nation) and the tournament mode (pick the Olympics, VNL, Champions League or a custom format,
  and optionally use a team from a save), both from the title screen (`GameMain`).
- **Done when:** to agree.

#### G1 · Career start
`partial` · landed: the club game from `GameMain` (CHANGELOG G1)
- **Left:** the national-team game modes (club and national team offered on performance, national
  team assigned automatically, national team only; they need E6's national-team jobs, and the play
  policy must then cover national teams, decision 39); difficulty; showing the stadium and budget
  and setting up training and budget allocation at the start (E3, A2).
- **Done when:** to agree.

#### P2 · Performance
`partial` · landed: two passes (CHANGELOG P2)
- **Left:** a time budget per in-game day; background pre-simulation (docs/technical-notes.md §1);
  the movement planner's dictionaries (about a third of a background rally); caching role
  resolution across rallies (needs invalidation on rotation, substitution and tactic changes); the
  condition tracker writing ratings before each rally. Then decide on P2b.
- **Done when:** to agree, starting with the budget's number.
- **Read first:** `tools/perf/bench_match.gd`.

#### P2b · Native sim core
`idea` (exploratory) · decision 11
- **Scope:** port the rally engine to Rust (gdext) or C++ (godot-cpp) behind the same interface
  (docs/technical-notes.md §2).
- **Done when:** it matches the GDScript version seed for seed on the M10 harness.

#### P3 · Balance passes
`todo`
- **Scope:** use the M10 harness at world scale and check that dynasties, upsets and talent flows
  look plausible. Known leads: the strongest national teams are the most populous nations (W2
  weights population heavily and most nations have the default culture; W1.1 would help); national
  teams' mean overall rises about 3.5 over 20 years (A4); a tiny world's intake can run dry (E2).
- **Done when:** to agree; this chunk needs measurable targets before it starts.

#### P4 · Remove legacy
`late` · needs R7 · decision 23
- **Scope:** archive whatever in `Scripts/` and `Scenes/` has been superseded
  (docs/legacy-inventory.md) and promote `_newhierarchy/` to the top level.
- **Done when:** to agree.

#### P4.1 · Archive the dead legacy files
`todo`
- **Scope:** archive the files docs/legacy-inventory.md marks for P4.1 (they were marked "now" on
  2026-12-01 and are still tracked): `Scripts/SubstitutionInfo.gd`,
  `Scripts/Stats/AthleteMatchPassingStats.gd`, `Scripts/GlobalVariables.gd`,
  `Scripts/Logs/MatchLog.gd`, `Scenes/MatchScene/FrameStepper.gd`,
  `Scenes/MatchScene/MatchUI/AthleteTacticsPickerUI.gd`,
  `Scenes/MatchScene/MatchUI/InteractWithOnCourtPlayerButton.gd`, `Scenes/sillydebug.gd`,
  `Scripts/AthleteDebugTextHolder.gd`. Follow `AGENTS.md`: check no scene or script references
  each one by path or `uid://` first.
- **Done when:** none is tracked, the project imports without errors and the tests pass.

#### P4.2 · Fill or archive the stub flow stages
`todo`
- **Scope:** `simulation/flow/stages/` still has stubs that only log and hold TODOs:
  `WorldBootstrapStage`, `NationalProgrammeStage`, `SeasonPlanningStage`, `TrainingStage`,
  `PlayerConditionStage`, `MatchPreparationStage` and `MatchReviewStage`. Their work has moved
  elsewhere (`WorldGenerator`, `AthleteLifecycle`, `InternationalCircuit`, `Board`, `CareerLoop`) or
  belongs to open chunks (A2, A3, E1). For each, move its TODOs to the chunk that owns them, then
  delete the stub or point it at the real code.
- **Done when:** no stage is a stub, `SimulationDirector` runs only real stages, and the tests pass.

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
| Note on managers and clubs (`docs/Just a note about managers and clubs.odt`) | E4 (questions open) |

## 9. Other documents

| File | What it holds |
| - | - |
| `CHANGELOG.md` | Every chunk that has landed: a one-line summary each, then the full entries. |
| `docs/decisions.md` | Every answered design question, numbered (decisions 1–52). |
| `docs/technical-notes.md` | Background simulation threads; GDScript against C#, C++ or Rust. |
| `docs/timeouts.md` | The timeout research and the model M7c built. |
| `docs/legacy-inventory.md` | Every legacy file and what happens to it. |
| `docs/multiplayer.md` | Multiplayer design and the specs of chunks N5 on. |
| `docs/animation.md` | IK and procedural animation, and chunks V0–V9. |
| `docs/replay-viewer.md` | Rewind, slow motion and cameras, and chunks R8–R16. |
| `docs/role-model.md`, `docs/movement-review.md`, `docs/spike-contact.md` | Designs behind M5, M12 and M2c's spike contact. |
