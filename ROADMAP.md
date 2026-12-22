# FreeVolleyball — Roadmap

The plan of record: what the game is, the rules every change follows, and the work still to do.
What has landed is in `CHANGELOG.md`; answered design questions are in `docs/decisions.md`.

## How to use this file

- **Start at "Next up" (section 5),** then find the chunk on the board (section 7) and read its spec.
- **Statuses:** `todo` · `partial` (some of it landed: `CHANGELOG.md` has what landed, the spec
  here has what is left) · `ask-first` (ask the user many questions before designing anything) ·
  `blocked:user` (waits on data or a decision only the user can give; listed in section 6) ·
  `idea` (not scheduled) · `late` (deliberately near the end).
- **Release:** each board row says whether the first release needs it (**needed**) or can do without
  it (nice). The first release is a single-player club career that plays seasons sensibly;
  competitions may be a little off their real-world bases, and rarely seen mechanics (screening,
  suspensions, tournament-specific squad rules) can wait. Section 5 is ordered by this.
- **IDs:** the letter is the phase (V, animation, is Phase 2; U, the UI and UX work of
  `docs/ui-design.md`, is Phase 8). A letter suffix (M2b) is a sibling chunk planned with the
  original; a `.N` suffix (M3.1) is a follow-up split off a chunk that has landed.
- **Earlier work:** read the summary rows in `CHANGELOG.md` (the index), then only the entry you
  need (`grep -n '^### M3 ' docs/changelog/*.md`). Don't read an entry file whole.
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
  competitions (tables, brackets, rankings, champions), a full-screen live match day on the 2D
  court (scorebug, ticker, pre-match, set break, full time) with between-rally calls from lineup, substitution and tactics panels (the next set's six between
  sets, double substitutions in one call), season goals and sackings, saves and autosave.
- **Underneath:** the detailed match engine (the full rally loop and FIVB rules, fatigue, pressure,
  perception, calibrated to elite men's bands), a quick model for leagues without a human manager
  (decision 39), a generated world of 222 nations, domestic seasons, club and international
  competitions on real-world calendars, ageing, intake and retirement, first versions of
  contracts, transfers, finances, AI managers and the job market, and a headless server with
  head-to-head logic. The title screen also offers a one-off game and a tournament mode (G0).
- **Not yet:** the training screen (A2's sim side is in) and form (A3, ask first); national-team careers (G1); anything 3D (R4, R5, V0–V9); the replay viewer (R8–R16);
  shared worlds (N9 on). The title screen's Head-to-head plays a match against another manager on
  a server (N4), without R6.1's panels yet (N4.1).
- **Speed:** a background rally takes about 4.3 ms on a 2-core machine, and a match day meets the
  1 s budget (decision 63) only after the manager has spent a while on the hub. Further speed work
  waits until the end (decision 90).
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
| **5. Athlete lifecycle** | Ageing, training, form, injuries, intake, retirement | A1, A1.1, A4 done; A2 partial (sim side), A3 partial (injuries); A3 form ask first | 3, 4 |
| **6. Economy & AI clubs** | Contracts, transfers, finances, AI managers, job market | First versions of all six | 3, 5 |
| **7. Game loop & UI** | Career start, hub, squad, tactics, match day, browsing | Club career playable; G0 done; G1 partial | 1–6 |
| **8. Persistence, performance, polish** | Save/load, then performance, balance and calibration (last before polish, decisions 64, 90), retiring legacy, polish; the UI and UX work (U, docs/ui-design.md) | P1, P4.1, P4.2, P6, P6.1 done; P2, P6.2 partial, rest deferred to the end | all |
| **9. Multiplayer** | Server, head-to-head, ranked ladder, shared and async worlds | Server logic of N0–N4, N7, N8, N14; the head-to-head client (N4); team builder and other clients open | 7, 8 |

## 5. Next up

Ordered by what the first release needs (the **Release** column on the board): a single-player club
career whose seasons play sensibly. Competitions may be a little off their real-world bases, and
mechanics a manager rarely sees (screening, suspensions, tournament squad rules) can wait. Within
each tier, work that needs nothing from the user comes first; speed, balance and calibration stay
last (decisions 64, 90).

### Needed for the first release

*Now (nothing from the user, or only a "done when" to confirm in section 6):*
1. **N4.2** Private head-to-head rooms (today anyone connected can take a free seat), if
   head-to-head ships in the first release (section 6); the ranked queue is nice.

*Waiting on the user (section 6):*
2. **W3.1** Club names and cities (data); promotion places beyond 2 are nice.
3. **A2**'s neglect definition (a placeholder threshold today); the training screen comes later.

*Last, before release* (decisions 64, 90):
5. **P2** the 1 s match-day budget (decision 63); **P3** balance passes; **M10b.1** calibration
   bands for the women's game (offered at new game, decision 8) and lower levels.
6. **P9** The release build.

### Nice to have (after the first release, or sooner if there is time)

Roughly in order of value to a season's play:
1. **Strategy controls** (docs/strategy-controls.md): M16 first, then M17–M22 in order.
2. **The manager game, deeper:** E4 managers' stylistic preferences; E1 negotiation, promises and
   happiness; E2 naturalisation, AI late registrations and real roster rules; E3 club-competition
   prize money, staff, the budget split and Finances tab; E5 match preparation and season planning; E6 national-team jobs, then
   G1's national-team modes; G4.5 AI systems per opponent beyond the league.
3. **Multiplayer, more:** N4.1 the panels on the head-to-head client; N7.1 the team-builder; N4.2's
   ranked queue; N1.3 the small server binary; then N5, N6, N9–N13, N15, N16.
4. **Visuals** (decision 2): R4 3D ball replay, R5 3D athletes, then R7 and P4 retiring legacy,
   R8–R16 the replay viewer, V0–V9 animation, G7 the player editor, P8 the warm-up. The UI's
   identity (decision 97): U10 first (U7 landed), U11 once G7's prototype holds, then U12, U13, U14.
5. **Rarely seen mechanics:** G4.2.1 the rest of the tactical positions (screening and block or
   defence targets); P6.2 suspension rules; M3.1 bad sets by type; P7 simultaneous contacts; A2b
   play designer and familiarity; A2c novel tactics.
6. **Tournament and real-world detail:** C2.2 the Olympic injury 13th; C5.4.2 rest after national
   duty; C6.1 coefficient points; W1.2 regional name lists; real manager names (E4).
7. **World flavour:** A1.2 growth by gender and burn-out; A5 societal factors; W4b.1 backers;
   W4b.2 the elephant easter egg; P5 local calendars.
8. **Speed and balance beyond the release bar:** P2b native core; M10b.2 transition attacks;
   M10b.3 net errors.

## 6. Waiting on the user

Answered on 2026-12-11 and since: decisions 80–90 (owners' goals, niggles, training, sackings,
suspensions by league, the Commonwealth Games, the rating period, handedness, money carrying over).
Still open:

- **A3** How does form work: the sine waves in the spec, recent results, or both? (docs/done-when.md
  Q10: regimes favoured, options on skill execution proposed.) Injuries and niggles are decided
  (decisions 72, 74, 81), so they are built first.
- **A2** What counts as neglect for atrophy (decision 84), and the familiarity model (A2b). Until
  then neglect is a placeholder threshold (`TrainingModel.NEGLECT_SHARE`: under 5 % of a
  player's time, game time included), easy to change. Should a club's default plan differ by
  role (setters more set work), and do free agents train (today: the default plan)?
- **M20** How closely does reception's overhead sub-rating follow the set rating, at generation and
  in training (decision 117)? Suggested: weakly (docs/strategy-controls.md §9).
- **M16–M22** Does the first release need any of the strategy controls? The board marks them nice.
- **C5.2** Which Olympic qualifiers (docs/done-when.md Q5)?
- **E5** Season goals: should the human state one (a promise at the season's start), or keep it
  neutral? Which goals beyond the league come first (the cup, a continental place, finances), and
  does missing any one of them cost confidence, or only missing all?
- **P6.2** Does a suspension not served by the season's end carry into the next (today it lapses),
  and can coaches be disqualified? (Longer bans for aggression: decision 80.)
- **The first release's scope:** does it ship head-to-head multiplayer (playable now, from the
  title screen), and with the 2D court only, or does it wait for 3D (R4, R5)? Head-to-head would
  make N4.2's private rooms needed.
- **U** Which of U1–U14 the first release needs (docs/ui-design.md §14 Q1; the board marks
  everything after U4 nice until then, and the guide suggests U7 and U10 needed for the first
  impression), and the guide's other §14 questions: Q8 (where music and sounds come from, which
  U14 waits on) and Q9 (neutral portraits until animation exists) are new since decision 97.
- **"Done when" to confirm:** the proposals in docs/done-when.md for E2, E3, E4 and E6.
- **Data only the user can give:** regional name lists (W1.2), club names and cities (W3.1), real
  manager names (E4).
- **Design questions still open:** docs/multiplayer.md §8 (shouts, price function, official
  server, notifications), docs/animation.md §7 (how far variation goes; attack angles for
  left-handers, Q15), docs/replay-viewer.md §8 (live layout).

## 7. Open chunks

### Board

**Phase 1: Match engine**

M16–M22 are the strategy controls, screens included, in build order (specs and "done when":
docs/strategy-controls.md §4–§7; decisions 99–120).

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| M3.1 | Bad sets by type: roll for the kind of bad set (tight over the net, tight own side, short, long, low) and model its flight, with short the commonest (decision 40(d)). | idea | — | nice |
| M15.1 | Movement still missing: players stop dead on reaching a spot (no slowing down outside a change of direction), and a lunge or dive isn't recorded as one: the body stays up to a lunge short of the ball. | todo | — | nice |
| M15.2 | Cost of the movement plans: background matches take longer a rally than before M15 (changelog); look for feasibility sums repeated for the same player and ball. Part of P2 if not done before. | todo | — | nice |
| M13 | Handedness: 13 % of athletes left-handed, a left-handed attacker's bonus from Loffing et al. 2012, and managers' preferences for left-handed opposites and setters, which don't change strength (decision 91). Changes every seeded match. | todo | — | nice |
| M16 | Receive target and flight time (R1–R3): the manager places the pass target and chooses how long the pass is in the air; the setter, quick and pipe follow it. Needs a structured tactic command. | todo | — | nice |
| M17 | Serve dropdowns and the first court overlays (S1, S2, S4): both strongest-attacker targets, a named player or a spot, one fixed serve type, choices per server; the overhead court while Tactics is open; the *Coach's view* switch. | todo | — | nice |
| M18 | Sets by target and time (T1–T5, A1): several named sets per hitter, shares by pass quality, one speed limit from the new `finger_strength` attribute (generation, ageing, training, pricing, saves). | todo | M16 | nice |
| M19 | Blocker cards (B1–B9): where each blocker starts, whom they watch and anticipate, read, shade, front or commit, and when. | todo | M18 | nice |
| M20 | Rules, named conditions and saved plans (R4–R12): digs and free balls by kind and number, overhand first contact with reception's overhead and dig sub-ratings, planned substitutions, automatic plan switching with a notice. | todo | M16 | nice |
| M21 | Shots, risk and approach (A2–A9, S3): shot mix and risk per hitter, and riskier serves that are harder to receive (decision 115). | todo | M18, M19 | nice |
| M22 | Defence stages (F1–F6): base, read and adjust spots, named systems, tips, digging around the block. | todo | M18, M19 | nice |
| M23 | Historical serves: older styles such as the long-distance float and the windmill serve. | idea | M17 | nice |

**Phase 2: Replay and presentation**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| R4 | 3D court replay, ball only (spec below). | todo | — | nice |
| R5 | 3D athletes (spec below). | late | R4 | nice |
| R6.3 | Substitutions called during a set break are checked against the last set's ledger and court (before the libero leaves and the new six is in), though they apply at 0-0 of the next set; check them against the six the set will start with, or hold the Substitutions panel until the set starts. | todo | — | nice |
| R7 | Retire legacy match logic (spec below). | late | R5 | nice |
| R8–R16 | The replay viewer: seekable playback, cameras, POVs, multi-view, replay UI, overlays, "what they saw", auto director, sharing. | todo | R4 (specs: docs/replay-viewer.md §7) | nice |
| V0–V9 | Animation: bench, modifier stack, contact planner, clips, dig, locomotion, gaze, motion signature, secondary motion, body proportions. | todo | R5 (specs: docs/animation.md §6) | nice |

**Phase 3: World model**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| W1.2 | Regional name lists: `name_region` is the continent and names are one global list. | todo | name data | nice |
| W3.1 | Club names and cities (no data yet); promotion places beyond the default of 2. | todo | data | **needed** (names) |
| W4b.1 | The backers: shelved (decision 69). | idea | — | nice |
| W4b.2 | The elephant stadium upgrade easter egg. | todo | your condition (E3's stadiums are in) | nice |

**Phase 4: Calendar and competitions**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| C2.2 | The Olympic injury 13th (a squad rule). | todo | A3 | nice |
| C5.4.2 | Rest after a summer of national duty. | todo | A3 | nice |

**Phase 5: Athlete lifecycle**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| A1.2 | Teenage growth by gender (girls finish growing earlier); early burn-out (potential that falls). | idea | — | nice |
| A2 | Training: the UI, the neglect definition, familiarity (spec below; decision 84). | partial | — | **needed** |
| A2b | Play designer and familiarity (spec below). | todo | A2, M18 | nice |
| A2c | Novel tactics and how the world adapts to them (spec below). | idea | M3b, A2b, E4, E5 | nice |
| A3 | Form and injuries (spec below; injuries landed, form ask-first). | partial | — | **needed** |
| A3b.1 | The recent-load term (InjuryModel's `week`) in a detailed match's injury rolls: the match needs its day, and MatchRecipe must carry it to replay the same rolls. | todo | — | nice |
| A5 | Long-term societal factors (spec below). | late | W2 | nice |
| A6 | Wilfulness: a trait that sets a player's own preferences against the manager's plan. Until then players obey it (decision 105). | idea | M16–M22 | nice |
| A7 | Nerves and safe choices: under pressure, players and coaches choose safer options even when the aggressive one wins more points, for fear of looking foolish (today pressure only lowers ratings). Part of the nerves system decision 92 leaves for later, with composure as its own attribute rather than `game_read`. | idea | M21 | nice |

**Phase 6: Economy and AI clubs**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| E1 | Contracts and free agency (spec below). | partial | — | nice |
| E2 | Transfers (spec below). | partial | — | nice |
| E3 | Finances (spec below). | partial | — | nice (the first-release part is in) |
| E4 | Managers as entities (spec below). | partial | — | nice |
| E5 | AI manager decisions (spec below). | partial | — | nice |
| E6 | Manager job market (spec below). | partial | — | nice |

**Phase 7: Game loop and UI**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| G1 | Career start (spec below). | partial | E6 for national-team modes; E3 g for the first split | nice (national-team modes) |
| G4.2.1 | The rest of the tactical positions: edit the attack, block and defence targets per lane (and the receive formation per system), wired into the sim the way the setter target is, so the editor's preview and the rally agree; today only the preview reads them, so they stay uneditable. Overlaps M16, M18, M19, M20 and M22, whose controls replace most of it: do only what they leave. | todo | — | nice |
| G4.5 | AI systems per opponent beyond the league: orders for cup and club-competition opponents and for national teams, planned again after the winter window and injuries (today once a season, for league opponents, G4.4). | todo | — | nice |
| G7 | Player editor (spec below). | todo | — | nice |
| G8 | Sharing between managers: plans, conditions and named sets exported as a short code or file that holds only data, checked and copied on import (docs/strategy-controls.md §2). | idea | M18, M20 | nice |

**Phase 8: Persistence, performance, polish**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| P9 | Release build: export the game itself for Linux, Windows and macOS (presets kept in the repo the way `tools/server/` keeps the server's), check a fresh install starts a career, plays a season and saves, and keep the binary's size in view. | todo | export templates | **needed** |
| P4 | Remove legacy (spec below). | late | R7 | nice |
| P5 | Calendar display in local calendars (spec below). | late | — | nice |
| P6.2 | Suspensions, more. **Left:** whether an unserved one carries into next season (today it lapses); longer bans for aggression; coaches' disqualifications. | partial | the user (section 6) | nice |
| P7 | Revisit simultaneous contacts (spec below). | late | — | nice |
| P8 | Watchable warm-up (spec below). | late | R5 | nice |

**Phase 8, UI** (specs: docs/ui-design.md §13.2; the Release column is the guide's suggestion,
not yet confirmed by the user, ui-design §14 Q1)

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| U1.1 | After U1: the rest of the presentation strings through `tr()` (formatted sentences as whole sentences with placeholders, static helpers' text, `tr_n` plurals) and §11.5's check for bare literals passed to `text =` in `presentation/`, with an allowlist. | todo | — | nice |
| U2.1 | After U2: the remaining tables onto DataTable (Transfers' lists, the box score, Home's league table) and the overlays into screens (a toast for "Lineup saved" and the other trace-less confirmations, the player profile in a Sheet). | todo | U2 | nice |
| U2.2 | After U2: Squad's "Stats this season" column set once per-player season stats exist; DataTable column widths resizable and remembered in `settings.cfg` (sets, columns and sort are remembered for the session now). | todo | U2 | nice |
| U3.1 | After U3: the inbox's read state and the office's place (destination, selection, filters) kept in the save (§9.7; unread is per session now); a Counter action for bids (no counter command exists); news texts that name tabs ("in the Transfers tab", "(Home tab)") reworded in the sim (changes the career fingerprint's text). | todo | U3 | nice |
| U3.2 | After U3: the Training (A2's screen) and Manager (reputation, offers, history) destinations; names opening as a side sheet over the view rather than switching destination (§5.2); the office usable while the career plays on (pages ignore input now); Wide's content capped at 1600 and centred; Home's "your six vs theirs" and key matchup. | todo | U3 | nice |
| U4.1 | After U4: withdrawing a queued match call (§9.2: Back or a click on its chip until the rally starts); the command queue has no withdrawal, so it needs a serialisable "withdraw" command through the career and server with a round-trip test. | todo | U4 | nice |
| U4.2 | After U4: the head-to-head match view (N4) in the match-day frame: scorebug, ticker, decision rail with the decision clock (§8.9), debug overlay; it still has its own score line and the replay controls. | todo | U4 | nice |
| U4.3 | After U4: match day's rest: "the plan for this opponent" beyond the system and first server (the kept opponent system, key matchups); the set break's next six on a court diagram (§8.10) rather than the lineup panel's grid; Lineup in the rail only at set breaks once the libero swap has a home of its own; a coach's-view inset (replay-viewer §8); the set-won banner (U12). | todo | U4 | nice |
| U5 | Controller and focus: focus ring, spatial navigation, glyphs, button roles, pick-and-place on courts. *Done when:* every career task done with a controller alone (a scripted test drives focus). | todo | U3, U4 | nice (needed for a Steam Deck release) |
| U6 | Compact layouts and touch: bottom navigation, sheets, card lists, landscape match. *Done when:* a season's weekly tasks done at 390×844 and 844×390 by touch. | todo | U3, U4 | nice (needed for a phone release) |
| U7.1 | After U7: U8's colour-vision setting sets `ClubTokens.vision_mode` ("protan", "deutan", "tritan"; the swap itself is built and tested) and the match view re-reads `match_colours` when it changes. | todo | U8 | nice |
| U7.2 | After U7: club colours and crests beyond the match: crests beside club names in the office (Home's league snippet and next match, Competitions' tables and fixtures, Transfers), the libero's marker in the libero kit, the court's team-name labels legible on the floor (with U12's broadcast court), kits handed to the 3D athletes and portraits (U11). | todo | U7 | nice |
| U7.3 | After U7: real nation colours (flag pairs) in `Data/nations.json` in place of `ClubIdentity.nation_colours`' draw by id, and club colours, crests or kits from data where the user supplies them (ui-design §14 Q6, W3.1). | blocked:user | — | nice |
| U8 | Accessibility pass: colour-vision modes, reduced motion, remapping, screen-reader names. *Done when:* ui-design §10.1's targets checked on every screen. | todo | U5 | nice |
| U9 | Localisation pass: string keys (the strings table's keys are the source text since U1), a pseudo-locale (+35 % length, accents: a generated column of `translations/strings.csv`, `tools/ui/strings.gd`) for testing, RTL check, bundled Noto CJK and Arabic fallbacks where a locale needs them. *Done when:* the pseudo-locale shows no overflow and no untranslated strings. | todo | U1 | nice |
| U10 | The rest of decision 97's visual language (ui-design §6.1, 6.3, 7.9, 7.11; tokens, Saira, the slant, gradients, the shader, the wordmark, the title and Home's look have landed): `UiKit.club_colours` reads U7's club tokens instead of its fallback (one function; its `rival` flag gives way to §7.2's clash rule) and `CrestPlaceholder` gives way to `ClubCrest`; the poster's round, venue and time once fixtures carry them; the hero portraits on the poster's outer edges, the squad strip's avatars and the title's key-art athletes from U11; the moment card in the inbox pane (U13); DataTable's own-club row in the club's colours with a *You* tag (Squad, Competitions) instead of the accent edge; the primary button's label in capitals (a label inside the button: Button has no uppercase); the display roles' condensed Noto fallback for Greek and Cyrillic (§7.3); match day's motion: the wipe entering and leaving match day and around replays, count-ups at full time, the scorebug's pulse in `club.glow`. *Done when:* the title and Home at 1920×1080 match the style frames side by side with real crests, colours and portraits; match day enters and leaves with the wipe. | partial | U7, U11 | nice |
| U11 | Portraits (ui-design §7.13, §11.6, decision 98): `PortraitStudio`, `Portraits` (cache in `user://portraits/`, queue, ready signal), `PlayerPortrait` with its four crops and the pending silhouette, the key-art camera; appearance numbers written by the world generator for every athlete. *Done when:* every athlete shown in Squad, Home, the inbox and the match has a portrait from the one studio; a transfer re-renders with the new kit; the render-rate and memory budgets are set and met. | todo | G7's prototype, U7 | nice |
| U12 | The broadcast package (ui-design §8.14), the rest. **Left:** the match intro; the point graphic's hero portrait (U11); set-won and match-won banners on the slant (the set break and full time replace the court today, so a tag would never show; with the wipe of §7.9); the timeout card; the substitution graphic; the replay stinger; sequenced set break and full time with count-ups; shirt numbers for the broadcast court's discs (athletes have none: the discs number each team's line-up keys); the coach's-view inset or a setting to choose the top-down court live (U4.3). *Done when:* a match shows every graphic at its moment and never over a rally; reduced motion and the ticker carry the same information. | partial | U7, U10 (U11 for portraits) | nice |
| U13 | Moments (ui-design §6.14): the beat sequence, the hook in the time loop, *See the moment* on the inbox item; signing, award, trophy, promotion or relegation, season review, new job, sacked. *Done when:* each moment plays once when time moves past its event, skips on any input and replays from its inbox item. | todo | U10, U11 | nice |
| U14 | Sound (ui-design §7.10): title and office music, the UI sound family and stingers, the match atmosphere following the rally, separate music, UI and match volumes. *Done when:* every listed sound plays at its event with its visual equivalent; each source's licence is recorded beside its file. | blocked:user | U10 | nice |

**Speed, balance and calibration** (decisions 64, 90: all of it waits until just before polish;
first-guess numbers and today's speed stay as they are until then)

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| P2 | Performance (spec below). | late | the other phases' features | **needed** |
| P2b | Native sim core (spec below). | late | P2 | nice |
| P3 | Balance passes (spec below), including every chunk's first-guess numbers (nation culture, economy, loans, managers' leans, ageing). | late | the other phases' features | **needed** |
| M10b.1 | Calibration bands for the women's game and for lower levels; every world uses elite men's bands now. | late | P3 | **needed** |
| M10b.2 | Side-out and transition attacks differ only through the set (51 % against 43 % kills at M10b); decide whether transition play needs more. | late | P3 | nice |
| M10b.3 | Attack errors are almost all balls hit out: attacks into the net or outside the antennae are about 0.3 % of attacks, roughly 3 % of attack errors; find the real split and decide whether the attack's error model needs more net errors. | late | P3 | nice |
| C6.1 | Tune the club-coefficient points (first guesses; the national ranking was checked against the FIVB's documents). | late | targets | nice |

**Phase 9: Multiplayer**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| N1.3 | The small server as a binary: export it with the Linux export templates installed (`tools/server/build_server.sh ../FreeVolleyballServer.x86_64`), measure it against the 150 MB target (docs/done-when.md N1.2) and play seed 7 with it. | todo | export templates | nice |
| N4.1 | R6.1's panels on the head-to-head client: lineup cards, substitutions with their legality and the substitutions left, tactics. They read a `MatchSimulation`, which a client doesn't have, so the server sends each seat its own match state (its team only: tactics are hidden information, seam 5) and the panels read that. | todo | — | nice |
| N4.2 | Private head-to-head rooms and the ranked queue on the wire: `create_room`'s codes are sequential (`R0001`), so anyone connected can take a free seat; random codes or seats held for the invited player, and messages for `RankedLadder`'s matchmaking queue in the client's lobby. | todo | N7.1 for ranked teams | **needed** |
| N7.1 | The team-builder screen; choosing a team from a server's world or an uploaded save in the lobby (uploaded team and athlete names go through the server's word filter, `WordFilter`). | todo | N4 | nice |
| N5, N6, N9–N13, N15, N16 | Coach shouts, match speeds, shared career worlds, live career match days, absence, async leagues, server list, official server with its global ladder, and guide, web and mobile clients, spectators. | todo | Phase 7, P1, P2 (specs: docs/multiplayer.md §7) | nice |

**After the first release**

| ID | What | Status | Needs | Release |
| - | - | - | - | - |
| G7.1 | A savefile editor (decision 78). | late | G7 | nice |
| E5.2 | Revisit what season goals drive: squad building, young players' minutes, the owner's and fans' mood (decision 76). | late | E5 | nice |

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
`late` · needs R5
- **Scope:** once R5 and R6 match the old features, archive the `Scripts/State/*` state machines and
  the `TeamNode`/`MatchManager` logic (decision 23).
- **Done when:** to agree.

#### A2 · Training
`partial` (decision 84): the sim side landed (plans, weekly growth, game time, atrophy, the
physical peak, the plan command). **Left:**
- **The training UI** (deferred by decision 84: easy distribution of time; it sends
  `TrainingPlanCommand`). Today the squad tab shows the plan read only.
- **What counts as neglect** (a question for the user, section 6): a placeholder,
  `TrainingModel.NEGLECT_SHARE` (under 5 % of the time, game time included).
- **The team share's familiarity and connection** (A2b): reserved in every plan, no effect yet.
- Not in decision 84, open if wanted: physical work slowing decline after 28, facilities or
  coaches scaling growth, over-training beyond the injury roll.

#### A2b · Play designer and familiarity
`todo` · needs A2, M18
- **Scope:** teams design plays (dummy runs plus attack options meant to overload blockers), and
  players' familiarity with each play grows through training and raises its success in matches.
  Communication and familiarity also feed M3c's receiver calls, which treat both as neutral (0.5)
  until then.
- **Interface:** a magnetic board: drag the players and the ball, then play the move back. It belongs
  to training in the career and tournament modes. A play is built from M18's named sets
  (docs/strategy-controls.md §4).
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
`partial` · landed: injuries from brittleness (CHANGELOG A3) · form `ask-first` (decision 52)
- **Left:** form (Q10, section 6): stacked sine waves, a training/match-performance term, or both;
  whether it is visible, whether it moves ratings or only choices, whether a bench player loses it.
  A physio shortening recovery is E3's.
- **Done when:** to agree with the user (form).

#### A5 · Long-term societal factors
`late`
- **Scope:** slowly drifting per-nation factors (sport popularity, investment, demographics, …) that
  change the size and average strength of youth intake over decades, plugged into W2's
  `TalentPoolModel.pool_for()` interface (decision 1).
- **Done when:** to agree.

#### E1 · Contracts and free agency
`partial` · landed: wages, contract ends, AI renewals, the human's Renew and Release (CHANGELOG E1)
- **Left:** players weigh offers from several clubs and take the best, and name their own asking
  price (decision 89); negotiation beyond the player's demand, promises (playing time), happiness, agents.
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
`partial` · landed: club balances; a ledger of every balance change by reason; budget, sponsors
with clauses, league prize money and gate takings in; wages, coach salaries, stadium overheads and
seat upgrades out (CHANGELOG E3)
- **Left:**
  - *Income:* prize money for the club competitions (C4), and their home matches' gates; style of
    play in gate takings; concession prices.
  - *Costs:* facilities spending; an upgrade button (the `upgrade_stadium` command exists).
  - *Staff:* physio, assistant coaches, fitness coach, scouts (G3's two scouts are a placeholder).
  - The club's budget split between training, facilities, staff, scouting and operations, as a
    command, and a Finances tab.
  - Board expectations beyond E6's league target.
- **Done when** (proposed, docs/done-when.md E3, built rows a, b, c, e, h moved out):
  `ledger_test::a_continental_run_pays` (d); `staff_test::scouts_set_how_many_clubs_are_followed`,
  `::a_physio_shortens_absence` (f, after A3); `career_hub_test::the_budget_split_is_a_command` (g).

#### E4 · Managers as entities
`partial` · landed: `ManagerData` for every club and national team (CHANGELOG E4)
- **Left:** real manager names (data); acting on the strategic preferences (youth or stars, rest
  policy, contract style), which is E5; decision 70: managers' stylistic preferences in signings and
  lineups (players who fit the roles of the manager's system), with the manager in charge of signings
  and the club judging them by its stated goals (E6). Decision 75: the club sets the budget, the wage limit and
  one to three stated goals, can only hire and sack, and can't block a sale.
- **Done when:** to agree.

#### E5 · AI manager decisions
`partial` · landed: system choice by squad fit; signings, renewals and lineups by youth_vs_stars and contract style; season goals from decision 65's criteria, judging the manager; rest rotation by rest policy and match importance (CHANGELOG E5)
- **Left:** from the stubs removed in P4.2: *match preparation* per opponent
  (the squad from fatigue, injuries and fit; libero use; the starting rotation; serve targets such
  as a weak passer or the libero; receive plans and play calls); *season planning* (a goal such as
  a top-half finish or a semi-final, sponsor and fan expectations, depth and contingency lineups,
  minutes for young players, resting stars to peak for decisive matches); and *after each match*,
  the result against the goal, morale, and the next training focus (with A2).
- **Done when** (decision 59): AI managers sign, keep and start players by their preferences (youth
  or stars, contract style), and a seeded run over several seasons shows it (youth-minded clubs end
  up younger; star-minded ones needn't end up stronger, decision 73).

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
  policy must then cover national teams, decision 39); the first budget split at the start, on
  the start page (needs E3 g); setting up training at the start (A2).
- **Done when:** to agree.

#### G7 · Player editor
`todo` · decisions 69 and 77
- **Scope:** a screen with an athlete's stats on one side and a 3D model with modifiable physical
  attributes on the other, open only before a game is started (decision 77). MakeHuman targets as blend
  shapes on one base athlete. Edits go through commands, and appearance is saved data the sim never
  reads.
- **First:** the prototype in docs/athlete-models.md, which decides whether the approach holds.
- **Portraits:** the same base athlete is what the portrait studio renders (U11, decision 98), so
  the world generator writes appearance numbers for every athlete, not only edited ones, and the
  prototype checks that faces still read as different people at avatar size.
- **Done when:** to agree.
- **Read first:** docs/athlete-models.md.

#### P2 · Performance
`late` (decision 90) · partial · landed: three passes; playing ahead while the manager reads; typed planner state and role behaviours kept across rallies; cheaper role, setter, condition and planner lookups; cheaper movement planning, set assessment and decision point (CHANGELOG P2)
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
`late` (decision 90; exploratory) · decision 11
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
| `CHANGELOG.md` | Every chunk that has landed: a one-line summary each, linking to its full entry in `docs/changelog/` (one file per phase). |
| `docs/code-map.md` | Where the code is: an area guide, then every script with its class and first doc line (generated). |
| `docs/decisions.md` | Every answered design question, numbered (decisions 1–120). |
| `docs/nation-data.md` | Where GDP and volleyball culture come from, the formula, and when Great Britain plays. |
| `docs/athlete-models.md` | Options for customisable 3D athletes and the recommendation (G7). |
| `docs/injuries.md` | Brittleness and injuries: the research, the formulae and the numbers (A3, A3b). |
| `docs/technical-notes.md` | Background simulation threads; GDScript against C#, C++ or Rust. |
| `docs/timeouts.md` | The timeout research and the model M7c built. |
| `docs/legacy-inventory.md` | Every legacy file and what happens to it. |
| `docs/multiplayer.md` | Multiplayer design and the specs of chunks N5 on. |
| `docs/protocol.md` | The server's wire protocol as the code has it, and serving it over TLS (N2.1). |
| `docs/animation.md` | IK and procedural animation, and chunks V0–V9. |
| `docs/replay-viewer.md` | Rewind, slow motion and cameras, and chunks R8–R16. |
| `docs/strategy-controls.md` | Strategy controls and what the court shows for them: the model, every control, the engine facts behind them, and the build order (M16–M22). |
| `docs/role-model.md`, `docs/movement-review.md`, `docs/spike-contact.md` | Designs behind M5, M12 and M2c's spike contact. |
