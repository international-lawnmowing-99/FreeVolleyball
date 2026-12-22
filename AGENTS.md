# FreeVolleyball: working notes for agents (and humans)

A volleyball manager game in **Godot 4.7, GDScript**. Read `ROADMAP.md` first: it holds the
game's scope, the architecture rules, what to do next and every open chunk (F1, M2, R1, …).

- **Design decisions** are numbered in `docs/decisions.md`. Don't reopen one without asking.
- **Screens and UI:** `docs/ui-design.md` is the guide for every screen, component and
  interaction; read its sections 1–3 once, then the entries for what you are building, and check
  the result against its section 12 checklist.
- **Finding code:** start with `docs/code-map.md` ("Where to look", then grep its list of every
  script) instead of searching widely.
- **What has landed** is in `CHANGELOG.md`, the index: one summary row per chunk, linking to its
  entry in `docs/changelog/phase-N-*.md`. Read only the rows you need, then only the entries you
  need (`grep -n '^### M3 ' docs/changelog/*.md` and read to the next `### `). Never read an
  entry file whole.
- **Design documents** for later phases and background are in `docs/` (strategy controls,
  multiplayer, animation, replay viewer, timeouts, technical notes, legacy
  inventory); `ROADMAP.md` section 9 lists them.

## Layout

| Path | What it is |
|---|---|
| `_newhierarchy/simulation/` | The new simulation. All new game logic goes here. |
| `_newhierarchy/presentation/` | Anything that draws or prints a replay from a `MatchTimeline`: the playback clock (R3), the text printer (R1b) and the 2D timeline player (R2); the career screens (`career/`, G2+), which read the world and only ask the career loop to act; the head-to-head client (`multiplayer/`, N4), which holds only what a server sends; and the sim's debug harness (`debug/`, R3). |
| `_newhierarchy/server/` | The dedicated server (N1+): message layer, rooms, loopback clients. Drives the sim through commands and decision answers only. |
| `_newhierarchy/tools/` | Headless dev tools that drive the sim and print (e.g. the M10 calibration harness, A1 ageing curves). Not sim code. |
| `_newhierarchy/tests/` | Headless tests and the runner. |
| `Scripts/`, `Scenes/` | **Legacy** code: the 3D match scene with its own state machines, old world model, management UI. Reuse assets from it; don't add sim logic to it. |
| `Data/` | Name lists and `nationsAndPop.txt` (nations, population, codes). |
| `_archive/` | Local only (gitignored, ignored by Godot): retired legacy files, kept at their old paths. |

## Simulation rules

1. **No scene tree, nodes or UI autoloads in `_newhierarchy/simulation/`** (outside its `ui/`
   debug folder). No `Console`, `GlobalVariables`, `PlayerChoiceState`, `Maths`, `get_tree()`,
   `get_node()`, and no `Enums` autoload: use `SimEnums` (`simulation/SimEnums.gd`), whose
   values match the legacy `Enums` while the legacy scenes remain. No `AthleteStats` either: the
   sim's athlete is `AthleteData` (F4), which the legacy `AthleteStats` extends.
   `tests/match/sim_boundary_test.gd` enforces this.
2. **Every random roll goes through an injected `RandomNumberGenerator`.** Never call the global
   `randf()`/`randi()`/`randomize()` in sim code, and never derive IDs from `Time`. The same seed
   and inputs must give the same result; `tests/match/determinism_test.gd` checks this.
3. **The sim doesn't print.** Use `SimulationEventLog` for diagnostics, or the opt-in
   `echo_to_console` flag on `MatchSimulation`/`RallyEngine`. Use `push_error` only for real
   errors: the test runner counts it as a failure.
4. **Graphics only read records.** Presentation code consumes replay/timeline data and never
   decides outcomes.
5. **Players act through commands** at legal decision points (between rallies for now).
   Commands are plain serialisable data (IDs and keys, never object references), and UI code
   never writes to world objects directly. Multiplayer depends on this and on the other seams
   listed under "Multiplayer seams" in `ROADMAP.md`, so check that list when working on the
   chunks it names.
6. **Simulation work should be self-contained**: snapshot in, result out, with no writes to
   shared world objects. This keeps background or threaded simulation possible later
   (`docs/technical-notes.md` §1).

## Court geometry and coordinates

- **Units:** metres, seconds, metres per second. **Y is up.** Gravity is 9.8 m/s².
- **World space:** the net is the plane `x = 0`. One team plays on `x < 0`, the other on `x > 0`.
  `Z` runs across the court (sidelines at `z = ±4.5`, court width 9 m). End lines are at
  `x = ±9`, attack lines at `x = ±3` (`CourtGeometry.HALF_LENGTH`, `HALF_WIDTH`, `ATTACK_LINE`):
  the standard court. A match may play on a smaller one (F8.1): it holds a `CourtGeometry` value
  from its profile (`RulesProfile.court()`), so in a rally read `ctx.court()` (`.half_length`,
  `.half_width`, `.attack_line`) and pass it to `BallFlight`'s line calls, never the constants.
- **Side sign:** `RallyState.court_side_for(team)` returns `-1.0` or `+1.0`, meaning the half of
  the court that team is on. It handles the switch after each set and at 8 points in the fifth
  set.
- **Team-relative space** (tactics, roles, strategy): `+X` is distance from the net into the
  team's own half, and `+Z` is the team's **left** as its players face the net (position 4 is
  `+Z`, position 2 is `−Z`). `CourtCoordinateSystem.ROTATION_ANCHORS` gives rotation positions
  in this space.
- **Converting:** always use `CourtGeometry.to_world(p, side)` / `to_team_relative(p, side)`
  (also for velocities). The conversion is a 180° rotation about the net, so x **and** z flip
  together. Never flip only x, and never use `abs(x)`: that swaps a team's left and right when it
  changes ends. `TeamStrategy` works only in team-relative space; pass it the team's side when
  it needs to read a world position.
- **Symmetry is tested:** `tests/match/court_symmetry_test.gd` plays the same seeded rallies
  with the teams on opposite sides and requires every position to mirror exactly. If it fails,
  some code is using a world axis as if it were a team's left or right.
- **Attack lanes** (`"left"`, `"middle"`, `"right"`) are named from the attacking team's point of
  view. Blockers are grouped by the attacker's lanes, so the blockers covering `"left"` stand on
  the blocking team's right.
- **Rotations:** `TeamMatchData.court_players` is kept in position order. Index 0 is position 1,
  the server. `rotate_on_sideout()` moves P2 into P1, P3 into P2, … and P1 into P6.
- **Rules come from the match's `RulesProfile`** (F8): net height (2.43 m men's, 2.24 m
  women's, from the world's gender), match format, per-set limits, squad size and the court. In a rally read
  `ctx.rules`; in a match, `MatchSimulation.rules`. Never add a rulebook number as a constant.

### Known geometry issues (don't build on these; fix them deliberately)
- **Some depths still need a volleyball check.** Depths in strategy and role data were scaled up
  from a 4.5 m half-court, not chosen at real scale. Check the setter target (1.7 m off the net)
  and the pass target when the setter passes (3.13 m, which was not scaled). Attack contact depth
  is not one of these: it comes from `SpikeJump` (`docs/spike-contact.md`). The 5.5–5.9 m back-row
  depths in `TeamAttackStrategy.ATTACK_CONTACT_BY_ROLE` only give the hitter's phase position and
  lane.

## Code style

- New code: `snake_case` for functions and variables, `PascalCase` for `class_name` and file
  names of classes, `UPPER_SNAKE` for constants. Use static typing wherever the type is known.
- Everything under `_newhierarchy/` follows these conventions. Legacy-only code in `Scripts/` and
  `Scenes/` uses `PascalCase` methods and `camelCase` fields (`PopulateTeam`, `nationalPlayers`);
  keep those as they are when touching it, but a field the sim shares with a legacy class (for
  example through `AthleteData` or `TeamData`) takes the sim's snake_case name.
- **Australian spelling everywhere we choose the words**: identifiers, comments, UI text, docs,
  commit messages. Prefer **-ise** (`initialise`, `serialise`, `prioritise`, `localise`) and
  British/Australian forms: `colour`, `centre`, `behaviour`, `defence`, `offence`,
  `catalogue`, `programme` (a plan or scheme; "program" only for software), `metre`, `ageing`,
  `travelling`, `modelled`. The exception is names we don't own: Godot API and engine
  overrides (`Color`, `ColorRect`, `normalized()`, `randomize()`, `bg_color`,
  `add_theme_color_override`, `_initialize()`, `PRESET_CENTER`) and third-party files
  (`CameraController.gd`, `camera_control_gui.gd`, `fps_counter.gd`).
- Doc comments use `##`. Explain *why* rather than restating the code.
- Ratings (`serve`, `spike`, `block`, …) are currently on a roughly 0–100 scale; `height` and
  `vertical_jump` are in metres.

## Running things

In a fresh cloud session, `bash tools/cloud_setup.sh` installs the project's Godot version (from the
godot-builds GitHub releases) if it's missing, imports the project and runs the quick tests
(`--no-tests` to skip them).

```bash
# the quick tests, the usual check (~27 s on a 6-core, 12-thread machine; exit code 0 = pass,
# 1 = fail). Runs in parallel worker processes; --jobs=N sets how many at once
godot --headless -s res://_newhierarchy/tests/run_all.gd -- --quick

# every test, with the long seeded matches and seasons too (~75 s; optional, see "Which tests to run")
godot --headless -s res://_newhierarchy/tests/run_all.gd

# only tests whose file or name contains "match", slow ones included (add --quick to leave them out)
godot --headless -s res://_newhierarchy/tests/run_all.gd -- match

# one process, in file order (to see the output of a worker that crashed)
godot --headless -s res://_newhierarchy/tests/run_all.gd -- --serial match

# fingerprints of seeded matches and of a seeded career: run before and after a refactor of the
# rally engine or the career loop, and the output must be the same
godot --headless -s res://_newhierarchy/tests/framework/fingerprint_probe.gd
godot --headless -s res://_newhierarchy/tests/framework/career_fingerprint_probe.gd

# time seeded matches in detail and in background mode, before and after a speed change (P2)
godot --headless -s res://_newhierarchy/tools/perf/bench_match.gd

# how long "continue" takes through each stop of a default-world career (P2, budget 1 s a match
# day), straight through or after the manager reads for a while (the career plays ahead meanwhile)
godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=10
godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=10 --reading=2000

# M10 calibration report: seeded matches by strength gap (~110 s; report only, nothing fails)
godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd
# bigger run (60 matches per gap, ~10 min), or pick matches/gaps/seed
godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd -- --large
godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd -- --matches=20 --gaps=0,10,20 --seed=1
# with a hidden timeout effect (M7c) of +3 percentage points instead of the default 0
godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd -- --timeout-effect=3

# print a seeded match as a text timeline (R1b): every touch, point, set and decision
godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7 --rallies=20
godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7 --no-players
# the match log (R2c): every intention, roll, rule check and movement, as beside the 2D court
godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7 --rallies=2 --log

# how far each toucher is from the ball at contact, per touch type (M12's measure)
godot --headless -s res://_newhierarchy/tools/replay/touch_gaps.gd -- --matches=2 --seed=7

# how often two team-mates stand within 0.5 m of each other in the replay (R2b.1)
godot --headless -s res://_newhierarchy/tools/replay/teammate_gaps.gd -- --matches=2 --seed=7

# whether players move like people in the replay (M15): teleports, second jumps, hits and blocks
# off the floor, touches out of reach; it should find none
godot --headless -s res://_newhierarchy/tools/replay/movement_audit.gd -- --matches=2 --seed=7

# how bad sets come out and how they're rescued (M3, decision 40(e))
godot --headless -s res://_newhierarchy/tools/replay/bad_sets.gd -- --matches=4 --seed=7

# watch a seeded match in the 2D timeline player (R2; needs a display, so no --headless),
# or save a screenshot of one moment
godot -s res://_newhierarchy/tools/replay/view_match.gd -- --seed=7
godot -s res://_newhierarchy/tools/replay/view_match.gd -- --seed=7 --rallies=3 --at=21.6 --screenshot=/tmp/court.png

# generate a world and time it (W2–W5): the default world (scale 0.1, ~8,600 athletes) takes
# about 4 s; --scale=1 is the full world (~67k athletes, ~30 s)
godot --headless -s res://_newhierarchy/tools/world/generate_world.gd -- --scale=0.3 --nations=BRA,ITA,USA

# play a domestic season (C3): quick model by default; --detailed uses the full match sim
godot --headless -s res://_newhierarchy/tools/season/run_season.gd -- --scale=0.3
godot --headless -s res://_newhierarchy/tools/season/run_season.gd -- --human=ITA-C001   # the play policy, default world
# refit the quick match model (M11) to the detailed engine after balance changes
godot --headless -s res://_newhierarchy/tools/calibration/fit_quick_model.gd -- --matches=24
# compare the quick model's box scores (M11b) with the detailed engine's, by role and gap
godot --headless -s res://_newhierarchy/tools/calibration/quick_stats.gd -- --matches=16 --gaps=0,20
godot --headless -s res://_newhierarchy/tools/season/run_season.gd -- --nations=VAT --scale=0.3 --detailed

# play 20 athlete year ends on a small world (A4: ageing, retirement, intake, squads, national
# teams) and print population, age pyramid and strength each year; a full-world year takes ~23 s
godot --headless -s res://_newhierarchy/tools/world/run_years.gd -- --years=20 --scale=0.3 --nations=BRA,ITA,USA

# play international years (C5: VNL, continental championships, World Championship, Olympics) with
# the quick model and print podiums, VNL movements and the ranking
godot --headless -s res://_newhierarchy/tools/world/run_international.gd -- --years=4

# play domestic seasons and the next year's club competitions (C4: continental club
# competitions, Club World Championship) with the quick model and print the podiums
godot --headless -s res://_newhierarchy/tools/world/run_club_competitions.gd -- --years=2

# clashes between a season's domestic, club and international calendars (C3.1)
godot --headless -s res://_newhierarchy/tools/calendar/clash_report.gd -- --year=2026 --examples=5

# whether managers' youth or star preferences show in their squads over year ends (E5)
godot --headless -s res://_newhierarchy/tools/world/manager_preferences.gd -- --years=5

# generate a world, save it, load it back and print times and file size (P1)
godot --headless -s res://_newhierarchy/tools/world/save_world.gd -- --scale=0.1

# the dedicated server (N1, N2): serve rooms over WebSocket, or play a head-to-head match
# between two loopback clients
godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910
godot --headless -s res://_newhierarchy/server/server_main.gd -- --seed=7
# serve wss:// with a PEM certificate and key (N2.1; or a reverse proxy, docs/protocol.md §1)
godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910 --tls-cert=cert.pem --tls-key=key.pem
# rating periods of a week for the ranked ladder (N8.1; or --rating-period-hours=N; default: by hand)
godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910 --rating-period-days=7
# keep accounts, the ladder and bans in a folder of your choice (N8.2; default user://server/;
# a damaged file there stops the server rather than being overwritten, docs/protocol.md §6)
godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910 --data-dir=/srv/freevolleyball
# a word list for free text (N14.1): one word per line in wordfilter.txt in that folder, read at
# start; none means no filtering (docs/protocol.md §5)

# export the server and run it (N1.1; export_presets.cfg is local, with Data/*.txt in every preset)
godot --headless --export-release "Linux Server" ../FreeVolleyballServer.x86_64
../FreeVolleyballServer.x86_64 --headless -- --listen=8910
# the small server export (N1.2): only the files the server reaches, no models, textures or
# fonts (a 1.7 MB pack). It never changes export_presets.cfg (moves it aside and back). A .pck
# needs no export templates; any other name exports a binary, which needs the Linux templates
tools/server/build_server.sh ../FreeVolleyballServer.pck
godot --headless --main-pack ../FreeVolleyballServer.pck -- --listen=8910
tools/server/build_server.sh ../FreeVolleyballServer.x86_64
# the files it carries, and how each is reached (ServerFiles; a "Blender path" error while
# exporting comes from the editor's import scan and doesn't matter)
godot --headless -s res://_newhierarchy/tools/server/server_preset.gd -- --list

# rebuild GDP, ISO codes and culture in Data/nations.json from their inputs (W1.1, docs/nation-data.md)
python3 tools/nation_data/build_nations.py

# open the career hub (G2; needs a display: in the cloud, wrap it in xvfb-run -a), or save a
# screenshot of it after a few presses of "continue"
godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=ITA,VAT
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --stops=6 --screenshot=/tmp/hub.png
# the Tactics tab's system editor (G4)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --systems --screenshot=/tmp/systems.png
# the system editor's Positions tab: a serving formation that screens, a refused overlap, the warning (G4.2)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --systems --formation --screenshot=/tmp/formation.png
# the Tactics tab with a system kept for an opponent (G4.3)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --opponents --screenshot=/tmp/opponents.png
# the Transfers tab after loaning a player out (E2 loans)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --loan --screenshot=/tmp/loans.png
# the Squad tab with a suspended player (P6.2); with --stops=1 --live=8, the live lineup panel
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --suspend --screenshot=/tmp/suspended.png
# the Squad tab with two injured players and the brittleness column (A3)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=3 --injure --screenshot=/tmp/injured.png
# the match day watched live (R6), 8 rallies in
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --live=8 --screenshot=/tmp/live.png
# its side panels (R6.1): lineup, subs (a player picked to come off) or tactics (--page=N for its Nth page)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --live=8 --panel=subs --screenshot=/tmp/subs.png
# between sets (R6.2): play on to a set's end, then the next set's six rotated and called; or a
# double substitution with one pair held (mid-set)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --live=1 --set-break --panel=next --screenshot=/tmp/next.png
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --live=8 --panel=double --screenshot=/tmp/double.png

# the live screen's box score filtered to one set (M9.1; --stats-set=0 for All)
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --live=70 --stats-set=2 --screenshot=/tmp/stats.png

# the game's own screens (G1): the title screen, or the new-career screen after generating
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=title --screenshot=/tmp/title.png
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=new --nations=ITA,VAT --screenshot=/tmp/new.png
# the start page after it (G1): the stadium, money, budget, sponsor and board goal, on Hard
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=start --nations=ITA,VAT --screenshot=/tmp/start.png
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=settings --screenshot=/tmp/settings.png
# the game modes (G0): the one-off game's picker and its match live, a tournament set up and finished
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=one_off --screenshot=/tmp/one_off.png
xvfb-run -a godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=tournament_done --screenshot=/tmp/tournament_done.png

# the head-to-head client (N4) with a server and a bot opponent in the same process: the lobby,
# a made match's code, the match 6 rallies in, or the result screen
xvfb-run -a godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=lobby --screenshot=/tmp/h2h_lobby.png
xvfb-run -a godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=match --rallies=6 --screenshot=/tmp/h2h_match.png
xvfb-run -a godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=result --screenshot=/tmp/h2h_result.png
# two game windows against a local server: run the server with --listen=8910, then the game twice
# (Head-to-head, ws://127.0.0.1:8910; one makes a match, the other joins with its code)

# any of the screenshot tools above (hub.gd, screens.gd, head_to_head.gd) at another window size
# (U0): --size=1280x800 for a Steam Deck, --size=844x390 for a phone in landscape
xvfb-run -a godot -s res://_newhierarchy/tools/career/hub.gd -- --nations=VAT --stops=1 --size=1280x800 --screenshot=/tmp/hub.png
# the layout probe behind tests/presentation/layout_test.gd (U0): the main screens at the four
# window sizes, a PROBLEM line for each control outside its parent or overlapping a sibling
godot --headless -s res://_newhierarchy/tests/framework/layout_probe.gd | grep PROBLEM

# the component gallery (U2, ui-design §11.3): every component in every state, at a window size
xvfb-run -a godot -s res://_newhierarchy/tools/ui/gallery.gd -- --size=1920x1080 --screenshot=/tmp/gallery.png

# the sim's debug harness (R3) after a few points, for a screenshot
xvfb-run -a godot -s res://_newhierarchy/tools/debug/sim_scene.gd -- --points=4 --screenshot=/tmp/sim.png

# print how a cohort of 17-year-olds develops and declines to 37: weekly training on the default
# plan (A2), or A1's yearly growth with --yearly
godot --headless -s res://_newhierarchy/tools/athlete/ageing_curves.gd -- --cohort=500
godot --headless -s res://_newhierarchy/tools/athlete/ageing_curves.gd -- --cohort=500 --yearly

# refresh the global class cache after adding or renaming a class_name, then check for import errors
godot --headless --editor --quit

# regenerate docs/code-map.md's script list (-- --check: print what is stale, write nothing)
godot --headless -s res://_newhierarchy/tools/docs/code_map.gd
# check CHANGELOG.md's summary rows against docs/changelog/ (-- --fix rewrites the row links)
godot --headless -s res://_newhierarchy/tools/docs/changelog_index.gd
```

- **Screenshots:** take few. Only when a screen's layout actually changes, one per changed
  screen, at deviceScaleFactor 1 (or the tool's default size). None for logic-only changes or to
  re-confirm.

- **Which tests to run:** the quick run is enough before a commit. Add the slow tests of what you
  changed by name (`-- career_loop`, `-- calibration_bands` after a balance change); you don't need
  the whole suite. It is there for a wide or risky change, or when the user asks. Docs-only changes
  need no tests.
- **Writing tests:** name files `*_test.gd` anywhere under `_newhierarchy/tests/`, extend
  `res://_newhierarchy/tests/framework/TestCase.gd`, and write `test_*` methods. Use `check`,
  `check_eq` and friends instead of `assert()`: a failed `assert` silently aborts the method in
  debug builds. Script errors and `push_error` during a test are reported as failures.
- **Keep tests quick.** A full detailed match takes about 4 s headless (about 23 ms a rally;
  10 ms in background mode), so:
  - set `sim.record_detail = false` unless the test reads per-touch player snapshots, replay
    payloads or step output (the timeline still records every touch, result and command);
  - play a short format (`tests/framework/MatchFixtures.gd`, `short_rules()`) when a test
    only needs a complete match, not 25-point sets;
  - share a seeded match between a file's tests by caching it in a member variable;
  - list a test that takes more than about 5 s in a full run in the file's
    `const SLOW_TESTS := ["test_…"]`, so quick runs leave it out. If tests share one long cached
    match, list all of them, or the next one just pays for it;
  - a file whose tests share nothing and each take seconds can declare
    `const PARALLEL_TESTS := true`, so its tests can run in different workers.
- The main scene is the game: `_newhierarchy/presentation/game/GameMain.tscn` (title screen, new
  career, load, then the career hub; G1, 2026-12-04). The sim's debug harness is still
  `_newhierarchy/presentation/debug/SimulationScene.tscn`: open it in the editor and run it with F6
  (its court is the 2D timeline player).

## Working in this repo

- Work in roadmap chunks. Prefix commit subjects with the chunk ID (`F3: …`). When a chunk (or a
  piece of a partial one) lands, follow "Landing a chunk" below.
- Run the quick tests before committing code ("Which tests to run" above), not the whole suite.
- Saves go to `user://`, never `res://`. Zip snapshots and saves are gitignored; git history is
  the backup.
- **Don't delete legacy files: archive them.** Move a retired file to the same path under
  `_archive/` (for example `_archive/Scenes/Lads.tscn`) and `git rm --cached` it. `_archive/` is
  gitignored and has a `.gdignore`, so Godot skips it. First check that no scene or script still
  references the file by path or `uid://`. `docs/legacy-inventory.md` marks these files
  **Archive**.
- The user's design documents (GDD and process flow) are `.odt` files outside the repo.
  `ROADMAP.md` section 8 maps their contents onto chunks.

### Landing a chunk

`ROADMAP.md` holds only open work; `CHANGELOG.md` (the index) and `docs/changelog/` hold what
landed. This is the default for every
chunk, follow-up and partial piece:

1. **Changelog entry.** Add (or, for a partial chunk, extend) the chunk's entry in its phase's
   `docs/changelog/phase-N-*.md` (the ID's letter is the phase): an `<a id="m2-1"></a>` line (the
   ID in lower case, dots as dashes), then a `### <ID> · <title>` heading, a status line (`*done · <date>*` or
   `*partial (what is left is in ROADMAP.md) · <date>*`), a one-line **Summary.**, then a
   **Landed.** paragraph (what changed and where, the tests, any numbers measured) and the
   **Plan as written.** (the spec it was built from). A later piece of a partial chunk adds its
   own dated **Landed.** paragraph to the same entry.
2. **Summary row.** Add or update the chunk's row in its phase's table in `CHANGELOG.md`, its ID
   linking to the entry. The summary line says what is true *now*; "Open:" names any follow-up
   IDs. Then run the changelog index command ("Running things"; `-- --fix` fixes the links).
   Run the code map command whenever scripts are added, renamed or moved, or a script's top doc
   line changes (the quick tests fail until both are in step).
3. **Roadmap.** Delete a finished chunk's board row and spec from `ROADMAP.md`. For a partial
   chunk, cut its spec down to what is left. Everything the work leaves undone becomes a follow-up
   row on the board (`<ID>.N`, the next free number) or stays on the partial spec's **Left** list:
   never leave "not done" only in the changelog. Update "Where things stand" and "Next up" if
   they changed.
4. **Older entries.** If the work makes an older changelog entry wrong, add a short *Since:* note
   to that entry and fix its summary line; don't rewrite its history.
5. **Decisions.** A design question the user answers goes into `docs/decisions.md` with the next
   number and the date, not into a chunk note.
6. **No history in the roadmap.** Measurements, "seen in passing" notes and landed details go in
   the changelog entry or the commit message, never in `ROADMAP.md`.
