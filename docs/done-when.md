# "Done when" for every open item (proposal)

Written 2026-12-09. **A proposal: nothing here is agreed or built.** It covers all 83 open items on `ROADMAP.md`'s board, the R8–R16, V0–V9 and N5-on chunks included. Once an item is agreed, its text replaces the "Done when" in its spec and this file's copy goes.

## How to read it

- **Done when** is what you can observe. Each row below it is one piece: it lands as its own commit with its own test, in the order listed.

- **Tests** are named `file::what it checks`, under `_newhierarchy/tests/`. They are new unless marked *(exists)*. *By eye* means no headless test can prove it: I show you a screenshot or you run it, and your yes is the proof.

- **Out** is what the item does not include, even if it would be easy to add.

- **Q1, Q2 …** are questions for you, collected in the next section with the answer I'd pick. Where an item has one, its criterion assumes that answer.

**These hold for every piece, so they aren't repeated:**

1. The new test is run before the change and fails, then passes after it. You see both outputs.

2. The quick suite passes, plus the slow tests of whatever was touched. You see the actual output, failures included.

3. New saved data survives a save and load, and a save from before the piece still loads.

4. Anything a human does is a command as plain data, with a round-trip test and a refusal reason.

5. The same seed gives the same result. A refactor leaves both fingerprint probes unchanged.

6. Numbers are first guesses until P3 (decision 64). Tests check direction and rules, not balance.

## Questions that change a criterion

|  | Item | Question | I'd pick |
| - | - | - | - |
| Q1 | P6.1 | How many matches does a disqualification cost? | 1, or 3 for aggression by default, but vary slightly in different club leagues around the world, if competitions have published real-world rules, defer to those. |
| Q2 | M11b.1 | Does a club have an interest in a national-team match when one of its own players, or a scouted club's, is in either squad? | Yes |
| Q3 | W1.3 | In a career saved before this, do Great Britain's clubs and players stay? | Yes, only its competitions change |
| Q4 | C5.1 | The Commonwealth Games have had only beach volleyball (docs/nation-data.md), and beach is out (decision 12). Drop them? | They appear after 2034. Add a message to the player at the start of that year saying that indoor volleyball has been included in the Commonwealth Games |
| Q5 | C5.2 | Which qualifiers? The game's Olympic places already come from champions, the World Championship and the ranking, with none left over for one. | I don’t understand the question, please clarify |
| Q6 | P2 | Does the 1 s budget hold when the manager clicks straight on, or after 2 s of reading? On which machine? | Straight on, on this machine |
| Q7 | E4 | Do owners have stylistic goals? | No, only results, money and youth minutes |
| Q8 | E6 | Are managers sacked mid-season? | Yes, at any time |
| Q9 | A3 | Can a player play on with a niggle, and at what cost? | Yes: lower jump and speed, higher effective brittleness |
| Q10 | A3 | Is form sine waves, recent results or both? | Suggest mathematical models that could be used, with a primary focus on verisimilitude |
| Q11 | A2 | How much does the manager set, does an assistant cover it, and are sessions daily? | There is a time budget for training. Training can be athletic or skills and teamwork based. Players move asymptotically towards their potential with more training in specific areas. If they don’t train in a particular area for a while they suffer a patch of bad form, interacting with A3. When making the UI around this, focus of user ease of distributing time. Training inside of a team-based block also builds familiarity with plays (attack timing), and accumulates familiarity bonuses between players. |
| Q12 | R16 | Does a replay file from another sim version play? | Yes, with a warning: the timeline is stored, not re-simulated.   This isn’t a concern until the first release, but if the engine is changed in a way that would affect the outcomes of rolls after release there should be a utility that exports full timelines so that they can be imported into the new version without losing any history. |
| Q13 | N8.1 | How long is a rating period? | 7 days, as a server setting – I don’t fully get this, please elaborate |
| Q14 | V3 | Where do new animation clips come from? | Openly licensed and GPL-compatible, or V3 waits. Can you build passable animations? |
| Q15 | V | Does handedness affect the sim from day one? | Yes |
| Q16 | P3 | What are the world-scale targets? | Don’t accept this yet. Elaborate on what is meant by: The table under P3 |
| Q17 | R11 | What frame rate must multi-view hold, and on what machine? | 60 fps with four panes, on this machine |


## Things I found that the roadmap has wrong

- **P2 is further from its budget than written.** The roadmap says about 2 s of reading is enough. On this 12-thread machine today, `match_day_time.gd --stops=10` gave a mean of 4.4 s and a worst of 6.8 s straight through, and 2.3 s and 4.9 s after 2 s of reading. (One quiet run each. The checkout had another session's uncommitted changes in it.)

- **C5.3 won't put a national-team event in the club season.** The last domestic match is on 30 April and the VNL starts on 20 May or 10 June, however its weeks are split. C5.4.1 needs C5.2 or another event dated between October and April.

- **`TeamData.unavailable` can't carry suspensions as it is.** It maps a player to `true`, and a late registration's release erases the entry. A player both suspended and waiting would be freed early. P6.1's first piece gives each entry its reasons.

- **The animation chunks need data nobody records.** docs/animation.md §5 asks for handedness, the hand used and an attention target. The sim has none of them, and no board row covers it. I've put it first in the V group.

## Next up (the roadmap's order)

### P6.1 · Suspensions after a disqualification

**Done when:** a player disqualified in one match is missing from his club's next match in that competition, the manager is told, and he is back for the one after.

|  | Piece | Test |
| - | - | - |
| a | `unavailable` keeps a set of reasons, so ending one leaves the others | `economy/late_registration_test::a_released_player_stays_out_while_suspended`; that file's other tests *(exist)* |
| b | The match result names who was disqualified and for what conduct | `match/sanctions_test::the_result_names_the_disqualified` |
| c | The career suspends him for the competition's number of matches (Q1) | `world/suspension_test::he_misses_the_next_match_and_then_returns` |
| d | It counts down only in that competition, and follows him to a new club | `suspension_test::a_cup_ban_leaves_the_league_alone`, `::a_transfer_keeps_the_ban` |
| e | The human's lineup command refuses him with the reason; inbox and Squad tab show it | `suspension_test::the_lineup_refuses_him`; `presentation/career_hub_test::the_squad_shows_a_suspension` |


**Out:** coaches, expulsions, appeals, accumulated warnings, and matches played by the quick model, which gives no sanctions.

### C5.3 · The VNL's weekly pools

**Done when:** the VNL is three weeks of three six-team pools, then the Final Eight, on four separate dates, and each can be seen on the Competitions page as it is played.

|  | Piece | Test |
| - | - | - |
| a | The draw: each team is in one six-team pool a week and plays four of the other five, so twelve matches in all | `competition/vnl_pools_test::four_matches_a_week_for_everyone`; `international_circuit_test::test_the_vnl_plays_twelve_each` *(exists)* |
| b | No pair meets twice before the Final Eight | `vnl_pools_test::no_pair_meets_twice` |
| c | One table over the three weeks decides the Final Eight, with the host's place kept | `vnl_pools_test::the_top_eight_and_the_host_go_through` |
| d | Four calendar events; no result shows before its week | `vnl_pools_test::a_week_is_revealed_on_its_date` |
| e | A career saved between weeks plays on the same | `vnl_pools_test::a_save_between_weeks_changes_nothing` |


**Out:** travel and fatigue between weeks, squad changes between weeks, club absences (C5.4.1), worlds with fewer than 18 teams (they keep today's single stage).

### C5.1 · The other multi-sport games

**Done when:** the African, European, Pacific and Arab Games are played in their real years, with a podium in the news and history (Q4 drops the Commonwealth Games).

|  | Piece | Test |
| - | - | - |
| a | Each Games' dates, size and entrants, with the source of each beside the data; one with no indoor volleyball is left out and listed | `competition/multi_sport_test::each_games_falls_in_its_years` |
| b | Entry by confederation or by a list of nations (the Pacific and Arab Games cross confederations) | `multi_sport_test::only_eligible_nations_enter` |
| c | No ranking points, and second teams when they overlap the VNL (decisions 54, 55) | `multi_sport_test::no_points_and_second_teams` |
| d | The calendar stays free of clashes, or each new one is listed | `calendar/calendar_clashes_test::the_new_games_do_not_clash` |


**Out:** beach volleyball, opening ceremonies, medal tables across sports, Great Britain at the European Games.

### G4.3 · A system per opponent

**Done when:** the manager ties a system to an opponent once, and every later match against them uses it without being asked.

|  | Piece | Test |
| - | - | - |
| a | An `opponent_system` command stores it in the manager's standing orders; unknown clubs and systems are refused | `world/playbook_test::a_system_is_kept_for_an_opponent` |
| b | Order: this match's plan, then the opponent's system, then the usual one, which returns afterwards | `playbook_test::the_match_plan_beats_the_opponents_system` |
| c | Deleting a system clears its uses; the orders move with the manager to a new job | `playbook_test::deleting_a_system_clears_its_orders`, `::orders_follow_the_manager` |
| d | The Tactics tab lists and edits them; the match plan shows which system applies and why | `career_hub_test::opponent_systems_are_set_from_the_tactics_tab`; *by eye* |


**Out:** AI managers choosing per opponent (E5's match preparation), lineups or serve targets per opponent, national teams.

### P2 · Performance

**Done when:** `match_day_time.gd --stops=10` reports a worst match day of 1,000 ms or less with no reading time (Q6), three runs in a row with nothing else running.

|  | Piece | Test |
| - | - | - |
| a | Typed per-player state in the movement planner instead of string-keyed dictionaries | Both fingerprint probes unchanged; `determinism_test` *(exists)*; `bench_match.gd` before and after |
| b | Role resolution cached across rallies and dropped on rotation, substitution or a tactic change | `match/performance_test::the_cache_follows_rotation_subs_and_tactics`; probes unchanged |
| c | The condition tracker writes only ratings that changed | `match/condition_test` *(exists)*; probes unchanged |
| d | The human's own match and the week's others share the cores when the manager clicks straight on | `world/presimulation_test::test_playing_ahead_changes_nothing` *(exists)*; the timing above |
| e | A written verdict: budget met, or the measured gap and whether P2b is worth it | The three timing outputs |


**Out:** a native core (P2b), full-size worlds, the year end, loading times, playing fewer matches in detail. Timing is a tool's report, not a test: it would fail on a busy machine. The gap is 4 to 7 times, and the last pass gained 12 %, so a to d may not be enough.

### E5 · AI manager decisions

**Done when:** (decisions 59, 65, 76) every club starts the season with a league goal its own weighting produced, the manager is judged on it, and the hub shows it. Decision 59's signing and lineup part is met already (`manager_preferences_test`).

|  | Piece | Test |
| - | - | - |
| a | An expected finish from squad strength, last season, club reputation and the manager's ambition | `economy/season_goals_test::each_criterion_moves_the_goal_its_way` |
| b | Clubs weight the criteria differently, fixed by seed | `season_goals_test::two_clubs_weigh_the_same_facts_differently` |
| c | Conditional goals: "better than last season OR two places above expected" | `season_goals_test::either_half_meets_the_goal` |
| d | The board judges by the goal in place of today's target, and nothing else reads it | `season_goals_test::the_goal_judges_the_manager`, `::goals_change_no_transfer_or_lineup`; `board_test` *(exists)* |
| e | The hub and the news state the goal, and the verdict at the season's end | `career_hub_test::the_hub_shows_the_board_and_the_job_offers` extended |
| f | Match preparation: serve targets and starting rotation chosen per opponent | `strategy/match_preparation_test::a_weak_passer_is_served_more` |


**Out:** rest rotation (after A3), training focus (A2), morale, effects on squad building, minutes or fans (E5.2), cup, money and youth goals (E6).

### M11b.1 · Box scores for scouted national-team matches

**Done when:** after a national-team match that an observing club has an interest in (Q2), its players' scouting reports grow; when nobody is interested, no box score is made.

|  | Piece | Test |
| - | - | - |
| a | A rule for who is interested, from the watched clubs and both squads | `world/scouting_test::a_squad_player_makes_the_match_interesting` |
| b | The box score is drawn and recorded for those matches only | `scouting_test::national_matches_add_to_the_report`, `::nobody_watching_means_no_box_score` (counts the calls) |
| c | Results are the same with and without it, second teams included | `scouting_test::watching_changes_no_result` |


**Out:** AI clubs scouting, detailed national-team matches, choosing a nation to scout.

### W1.3 · Great Britain at the Olympics only

**Done when:** in a seeded Olympic year no home nation plays the Olympics, Great Britain plays there only if one of them qualified, and no other competition has Great Britain in it.

|  | Piece | Test |
| - | - | - |
| a | A new world has no GBR clubs, league, players or ranking | `world/world_generation_test::great_britain_has_no_clubs_or_players` |
| b | One or more home nations qualifying gives Great Britain one place; the next nation fills any spare | `competition/great_britain_test::two_qualifiers_take_one_place`, `::none_qualified_means_no_great_britain` |
| c | The squad is picked from all four nations' players | `great_britain_test::the_squad_comes_from_all_four` |
| d | Over a four-year cycle GBR appears in no other entrants list | `great_britain_test::only_the_olympics_has_great_britain` (slow) |
| e | An old save loads and follows the rule from its next Olympics (Q3) | `great_britain_test::an_older_save_follows_the_rule` |


**Out:** the European and World University Games, Great Britain in one-off games, other combined teams.

## Phase 0 and 1: foundations and match engine

### F8.1 · Court size per match

**Done when:** a match played under a profile with another court size keeps every line call, position and serve to that court, and a standard match is unchanged.

|  | Piece | Test |
| - | - | - |
| a | `CourtGeometry` becomes a value the match holds; the standard one gives today's play | Both fingerprint probes unchanged; `court_geometry_test`, `court_symmetry_test` *(exist)* |
| b | In, out, attack line, flight and planner read it | `match/court_size_test::a_ball_is_judged_on_this_court`, `::no_player_is_planned_off_court` |
| c | `validate()` accepts sensible sizes and refuses the rest; a seeded match plays to the end on a smaller court | `rules_profile_test::other_courts_are_accepted_in_range`; `court_size_test::a_small_court_match_finishes` |
| d | The 2D player draws the match's own lines | `replay/timeline_player_test::the_court_follows_the_profile` |


**Out:** beach volleyball, tactics retuned for other sizes, a screen to choose a size, player counts other than six.

### M3.1 · Bad sets by type *(idea)*

**Done when:** every bad set has a named type (tight over the net, tight own side, short, long, low), its flight matches the name, and short is the commonest.

|  | Piece | Test |
| - | - | - |
| a | A roll for the type; worse setting moves the odds from good to bad | `match/bad_set_test::short_is_the_commonest` (seeded sample) |
| b | Each type's flight | `bad_set_test::each_type_lands_where_its_name_says` |
| c | The timeline and text printer name it; hitters and rescues still react legally | `replay/timeline_test::bad_sets_carry_their_type`; `bad_set_test` *(exists)*; `calibration_bands_test` *(exists)* |


**Out:** new rescues, retuning the bands (P3), choosing to set badly.

### M9.1 · Box score by set

**Done when:** the box score has a set filter, and the sets add up to the match.

|  | Piece | Test |
| - | - | - |
| a | The recorder keeps lines per set | `match/match_stats_test::the_sets_add_up_to_the_match` |
| b | The quick model's box score does too | `match/quick_stats_test::the_sets_add_up` |
| c | `BoxScoreView` gets a set picker | `career_hub_test::the_box_score_filters_by_set` |


**Out:** season statistics by set, charts. Old results show the whole match only.

## Phase 2: replay and presentation

### R4 · 3D court replay, ball only

**Done when:** a seeded match plays on a 3D court with a ball that is where the record says at every moment, with pause, seek and speed.

|  | Piece | Test |
| - | - | - |
| a | Court and net in 3D at `CourtGeometry`'s dimensions and the profile's net height | `replay/court_3d_test::lines_and_net_are_to_size` |
| b | The ball placed from `MatchPlaybackController.state_at(t)` | `court_3d_test::the_ball_is_where_the_record_says` (every touch and points between, within 1 cm) |
| c | Seek, reverse and speed give the same ball as playing through | `court_3d_test::seeking_equals_playing` |
| d | The camera orbits, pans and zooms; `view_match.gd --3d` opens it | *By eye*, with screenshots of a serve, a set and a kill |


**Out:** athletes, crowd, stadium finish, sound, camera presets (R9), use on match day.

### R5 · 3D athletes *(late)*

**Done when:** twelve athletes play a seeded rally from the record, and the GDD's four bugs are gone.

|  | Piece | Test |
| - | - | - |
| a | `ReplayAthlete` takes its position and facing from the record | `replay/replay_athlete_test::each_stands_where_recorded` |
| b | Speed changes are bounded on direction changes | `replay_athlete_test::no_instant_turns` |
| c | No second block jump inside the cooldown, and none starts before a transition ends | `replay_athlete_test::block_jumps_are_spaced`, `::no_diagonal_jumps` |
| d | A clip per touch type, and the dig meets the ball's height | `replay_athlete_test::every_touch_type_has_a_clip`; *by eye* for the dig |


**Out:** exact hand contact (V2), varied motion (V7), new models, kits and faces.

### R6.1 · Legacy panel layouts on the live screen

**Done when:** lineups, substitutions and tactics are panels laid out like the legacy ones, and every call still goes through a `MatchCommand`.

|  | Piece | Test |
| - | - | - |
| a | Lineup panel | `career_hub_test::the_live_lineup_panel_shows_the_rotation` |
| b | Substitution panel, with illegal choices disabled and why | `career_hub_test::a_live_substitution_is_a_command` |
| c | Tactics panel | `career_hub_test::live_tactics_are_commands` |
| d | The layouts beside the legacy ones | *By eye*, with screenshots |


**Out:** new calls, legacy match logic, phone layouts.

### R7 · Retire legacy match logic *(late)*

**Done when:** no scene or script in the project references the state machines, `TeamNode` or `MatchManager`, and those files are in `_archive/`.

|  | Piece | Test |
| - | - | - |
| a | A checked list of old features against R5 and R6.1, each with its replacement or your "drop it" | Your sign-off on the list |
| b | The files archived (never deleted) | `match/legacy_reference_test::nothing_refers_to_retired_files` (paths and `uid://`) |
| c | The project imports and the game runs | `godot --headless --editor --quit` with no new errors; `presentation/game_test` *(exists)* |


**Out:** the management scenes, the system editor, moving `_newhierarchy/` (P4).

### R8–R16 · The replay viewer

| Item | Done when, piece by piece | Test | Out |
| - | - | - | - |
| **R8** Seekable playback | (a) reverse and 0.1×–4× never touch `Engine.time_scale`; (b) any moment reached by a jump has the same poses as by playing; (c) springs and foot locks settle by a 0.5 s pre-roll | `replay/seek_test::speed_leaves_the_engine_clock`, `::random_seeks_match_playing`, `::preroll_settles` | Controls on screen (R12). Until R5 exists (b) covers the ball only |
| **R9** Cameras | (a) broadcast, end line, net, overhead and follow presets; (b) the free camera saves custom angles; (c) changing camera never moves the clock | `replay/camera_test::the_ball_stays_in_frame` (broadcast and follow, a whole match), `::angles_are_kept`, `::cutting_keeps_the_time` | Player, coach and seat views (R10), automatic cuts (R15) |
| **R10** Points of view | (a) any athlete's eyes, horizon level; (b) the coach's bench; (c) a seat picked on a plan | `replay/pov_test::the_camera_sits_at_eye_height`, `::the_horizon_stays_level`, `::a_seat_has_its_view`; comfort *by eye* | Crowd heads blocking the view. (c) needs E3's stadiums |
| **R11** Multi-view | (a) two, four and picture-in-picture layouts; (b) all panes show one instant; (c) the frame-rate budget (Q17); (d) a cheaper tier | `replay/multi_view_test::panes_share_one_clock_and_world`, `::the_low_tier_drops_detail`; frame-time report for (c) | Views on separate monitors |
| **R12** Replay controls | (a) a scrubber with event markers; (b) step a touch, loop A–B; (c) jump by set and score, or from the box score; (d) instant replay and "back to live"; (e) bookmarks | `replay/replay_ui_test`, one check each: `::markers_match_events`, `::a_step_lands_on_a_contact`, `::set_3_22_21_is_found`, `::back_to_live_returns`, `::bookmarks_are_saved` | Overlays (R13), highlights (R15) |
| **R13** Overlays | (a) trajectory, speed and landing close-up; (b) names, rotation, contact heights; (c) block shadow; (d) heat maps; (e) drawing on a paused frame | `replay/overlay_test`, one check each, every number drawn equals the record's; readability *by eye* | Anything that reveals hidden ratings |
| **R14** What they saw | (a) the timeline keeps the options weighed and the choice; (b) they are drawn for one athlete; (c) the opponent's copy has none | `replay/timeline_test::decisions_carry_their_options`; `server/loopback_match_test::the_opponent_gets_no_options`; probes' match results unchanged | Explaining quick-model matches |
| **R15** Director and highlights | (a) cuts chosen from events; (b) a reel of a chosen length | `replay/director_test::no_cut_during_a_touch`, `::same_match_same_cuts`, `::the_reel_has_the_match_point_and_fits`; taste *by eye* | Commentary, music |
| **R16** Sharing | (a) export and import a replay file; (b) other versions warn (Q12), damaged files are refused; (c) photo mode; (d) offline video, late | `replay/replay_file_test::a_file_plays_the_same`, `::a_damaged_file_is_refused`, `::nothing_hidden_is_exported`; (c), (d) *by eye* | Uploading anywhere |


### V0–V9 · Animation

| Item | Done when, piece by piece | Test | Out |
| - | - | - | - |
| **V seams** (new, first) | (a) athletes have a handedness; (b) each touch records its technique and hands; (c) jump take-off and landing, which the planner works out, and an attention target reach the timeline | `replay/timeline_test::touches_carry_hands_and_technique`, `::jumps_carry_takeoff_and_landing`, `::players_watch_something`; match results unchanged (Q15) | Left-handed attack angles |
| **V0** Bench | Any touch of a seeded match loads, loops and scrubs, with the contact error in centimetres | `animation/bench_test::any_touch_loads`, `::the_error_is_measured` | Better poses |
| **V1** Modifier stack | No deprecated IK in presentation; influence never jumps; elbows never flip | `animation/ik_test::no_deprecated_api`, `::influence_is_continuous`, `::a_sweep_never_flips_an_elbow` | Legs and spine |
| **V2** Contact planner | The hand is within 3 cm of the ball's surface at every contact of a seeded match, or the touch is listed as out of reach | `animation/contact_planner_test::hands_meet_the_ball`, `::out_of_reach_is_reported`, `::seeking_gives_the_same_plan` | Changing the sim to hide an error |
| **V3** Clips | Each technique has a clip with a contact marker that lands on the contact time (Q14) | `animation/clips_test::every_technique_has_a_marked_clip`, `::markers_land_on_time`, `::every_clip_has_a_licence`; looks *by eye* | Celebrations |
| **V4** Dig and pass | The platform faces halfway between the ball's way in and out, at the ball's height; far balls give a lunge or sprawl | `animation/platform_test::the_plane_bisects`, `::the_hips_drop_to_the_ball`, `::far_balls_lunge` | One-handed saves beyond the sim's |
| **V5** Feet | Planted feet don't slide, strides match speed, turns take a step | `animation/feet_test::planted_feet_stay_within_2_cm`, `::acceleration_is_bounded` | Uneven floors |
| **V6** Gaze | Heads follow the recorded target within limits, after a delay that differs by athlete | `animation/gaze_test::limits_hold`, `::the_delay_is_the_athletes_own` | Facial expressions |
| **V7** Motion signature | The same athlete always moves alike and two differ, without touching the sim's RNG | `animation/signature_test::a_pure_function_of_the_athlete`, `::two_athletes_differ`, `::the_contact_plan_still_holds`; match hash unchanged | Saving the signature |
| **V8** Secondary motion | Hair, shirt, breathing and tired postures; the tired stand lower | `animation/secondary_test::fatigue_lowers_the_stance`, `::the_low_tier_turns_it_off`; looks *by eye* | Cloth simulation |
| **V9** Proportions | Limbs and shoulders vary, and V2's 3 cm still holds at the extremes | `animation/proportions_test::contact_holds_for_the_tallest_and_shortest` | Faces and weight (G7) |


## Phase 3: world model

### W1.2 · Regional name lists

**Done when:** new players' names come from their nation's list, and a nation without one uses a wider region's.

|  | Piece | Test |
| - | - | - |
| a | The list format, with a source and licence for each | `world/names_test::every_list_has_a_source` |
| b | Each nation maps to a list, women's and men's apart | `names_test::every_nation_finds_names` |
| c | Generation and youth intake use it | `names_test::an_italian_draws_from_the_italian_list`, `::intake_uses_it_too` |


**Needs:** the name data. **Out:** renaming players in old saves, family-name-first display, mixed heritage.

### W3.1 · Club names, cities and promotion places

**Done when:** clubs have a name and city from data where there is some, and each league promotes its own number.

|  | Piece | Test |
| - | - | - |
| a | Club data read at generation, placeholders where there is none | `world/world_generation_test::named_clubs_come_from_the_data`, `::names_are_unique` |
| b | Promotion places per league from data, default 2 | `world/season_test::a_league_promotes_its_own_number` |


**Needs:** the data. **Out:** logos, real rosters, club histories.

### W4b.1 · The backers *(shelved, decision 69)*

**Done when:** nothing; no criterion until you take it off the shelf. I'd remove the row.

### W4b.2 · The elephant stadium upgrade

**Done when:** a club that meets the condition is offered the upgrade, buys it, and its stadium shows it. Needs E3's stadiums, and the condition from your GDD.

|  | Piece | Test |
| - | - | - |
| a | The offer appears only when its condition holds | `economy/stadium_test::the_elephant_is_offered_only_then` |
| b | Buying costs money, has its effect and is saved | `stadium_test::the_elephant_is_bought_once` |


**Out:** a 3D elephant.

## Phase 4: calendar and competitions

### C2.2 · The Olympic injury 13th

**Done when:** an Olympic squad is 12 plus a named reserve, who can enter only in place of an injured player.

|  | Piece | Test |
| - | - | - |
| a | The squad rule, with the exact regulation quoted beside it | `competition/olympic_reserve_test::twelve_and_a_reserve_are_named` |
| b | The swap is allowed for an injury, refused otherwise, and is final if the rule says so | `olympic_reserve_test::only_an_injury_lets_him_in` |


**Out:** other competitions' reserves. Until A3 nobody is injured, so only a forced injury in a test can show it; I'd do it after A3.

### C5.2 · Qualification tournaments

**Done when:** places left open for a qualifier are filled by its result and not by ranking (Q5).

|  | Piece | Test |
| - | - | - |
| a | Which events have qualifiers, their dates, sizes and places, with sources | `competition/qualifiers_test::the_calendar_has_them` |
| b | The winners take the places; the already-qualified don't enter | `qualifiers_test::winners_go_through`, `::the_qualified_stay_home` |
| c | Any overlap with the club season is found | `calendar_clashes_test::qualifiers_show_as_national_team_clashes` |


**Out:** club absences (C5.4.1), zonal pre-qualifiers.

### C5.4.1 · Called-up players miss club matches

**Done when:** a player on national duty is missing from his club's matches on those dates, quick and detailed, and back on the next. Needs an event in the season (C5.2, not C5.3).

|  | Piece | Test |
| - | - | - |
| a | He is unavailable to the club for the event's span (uses P6.1a's reasons) | `world/call_up_absence_test::he_misses_the_club_match_and_returns` |
| b | A player who declines plays for his club | `call_up_absence_test::a_refusal_keeps_him_at_the_club` |
| c | A club short of six is handled: the latest call-ups stay | `call_up_absence_test::every_club_can_field_six` |
| d | The news and Squad tab say who is away and until when | `world/call_up_news_test::the_club_is_told_the_dates` |


**Out:** compensation, postponing matches, clubs refusing.

### C5.4.2 · Rest after national duty

**Done when:** a player with a full summer of national duty starts the season with a higher load than one without, and gets the agreed rest. Needs A3's load.

|  | Piece | Test |
| - | - | - |
| a | National matches count in the load | `athlete/load_test::national_matches_count` |
| b | AI clubs rest him first by `rest_policy`; the human is told | `load_test::a_cautious_manager_rests_him`, `::the_manager_is_told` |


**Out:** legally required holidays.

## Phase 5: athlete lifecycle

### A1.1 · Teenage growth and late bloomers

**Done when:** players under about 19 get taller, and a few players' potential rises after it looked settled.

|  | Piece | Test |
| - | - | - |
| a | Height grows to an adult height fixed at birth, taking the reaches with it | `world/ageing_test::teenagers_grow_and_adults_do_not`, `::reach_follows_height` |
| b | Adults' heights overall stay as generated now | `ageing_test::adult_heights_keep_their_spread` |
| c | A small share bloom late, their potential rising by seed | `ageing_test::late_bloomers_are_rare_and_seeded` |
| d | The population stays stable | `lifecycle_test::test_twenty_seasons_keep_population_and_pyramid_stable` *(exists)* |


**Out:** early burn-out, growth injuries, showing potential to the manager.

### A2 · Training *(ask first)*

You asked me to put many questions to you before any design, so this is a shape to argue with, not a criterion:

- **Provisional done when:** two identical squads with different training end a season measurably different, an untouched plan costs nothing (the assistant runs it), and national teams don't train.

- **Likely pieces, each testable alone:** the weekly plan as a command; the assistant; skill growth by focus; physical work slowing decline from 28; load feeding A3; setter–hitter connection.

- **Out, I'd suggest:** plays (A2b), youth squads (decision 16).

- **To settle first:** Q11, and: does training change how fast a player reaches his potential, or the potential itself? Does growth move from the year end to weekly? Do facilities and coaches scale it? What does over-training do besides injury? Is connection per pair, and does it fade when one leaves?

### A2b · Play designer and familiarity

**Done when:** a manager designs a play, the team runs it in a match, and a team that has trained it wins more points with it than one that hasn't. Needs A2.

|  | Piece | Test |
| - | - | - |
| a | A play as data (dummy runs and options), with illegal ones refused | `strategy/play_test::an_illegal_play_is_refused` |
| b | The setter calls it when the pass allows | `play_test::a_good_pass_runs_the_play` |
| c | Familiarity grows with training and fades without | `play_test::familiarity_rises_and_fades` |
| d | Familiarity raises its success, and feeds receiver calls | `play_test::a_known_play_scores_more` (seeded, slow); `match/receiver_call_test::familiar_receivers_collide_less` |
| e | The designer on the Tactics tab | `career_hub_test::a_play_is_designed_and_saved`; *by eye* |


**Out:** AI managers inventing plays (A2c), opponents adapting (A2c).

### A2c · Novel tactics and how the world adapts *(idea)*

**Done when:** a new tactic's edge shrinks with each meeting, more slowly through scouting, and spreads between managers.

|  | Piece | Test |
| - | - | - |
| a | Counter-familiarity per team and tactic, changed only between matches | `world/novelty_test::exposure_raises_it_and_time_fades_it`, `::a_match_never_writes_it` |
| b | Defenders who know it bite less | `novelty_test::the_tenth_meeting_scores_less_than_the_first` (seeded, slow) |
| c | Scouting teaches some of it | `novelty_test::scouting_teaches_less_than_playing` |
| d | Innovative managers copy first | `novelty_test::adoption_follows_the_manager` |


**Out:** AI inventing tactics nobody designed.

### A3 · Form and injuries *(injuries designed, form ask-first)*

**Done when, for injuries** (docs/injuries.md): players get hurt and miss matches at the documented rates, and the manager sees who, how long and why their brittleness changed.

|  | Piece | Test |
| - | - | - |
| a | Brittleness and the hidden ageing rate, generated, aged and saved; old saves draw them from the athlete's id | `athlete/brittleness_test::the_spread_and_ageing_match_the_document`, `::an_old_save_gets_the_same_numbers_twice` |
| b | The roll and the days-out curve as pure functions | `athlete/injury_test::depth_gives_the_documented_days`, `::brittle_means_oftener_not_worse` |
| c | Load and fatigue raise it for a while | `injury_test::three_matches_a_week_give_about_1_35` |
| d | Injured players miss matches in both engines and come back (uses P6.1a's reasons) | `world/injury_career_test::he_is_out_and_returns_on_the_day` |
| e | Major injuries lower physicals for good and raise brittleness | `injury_test::lasting_damage_stays_in_its_bands` |
| f | Squad tab, inbox and the year-end summary, with the ageing rate never in a view | `injury_career_test::the_summary_gives_reasons`, `::the_rate_is_in_no_view` |
| g | Whole-season rates | `injury_test::seasons_match_the_table` (slow; injuries per squad, severity split and days lost within 20 %) |


**Form:** no criterion until you answer Q10. Also: is form visible? Does it move ratings or only choices? Does a bench player lose it? **Niggles:** Q9, as a piece after (g). **Out:** injuries during a rally (A3b), physios (E3), training beyond five assumed sessions a week (A2).

### A3b · In-match injuries

**Done when:** seeded matches show injuries at 3.6 to 5.4 per 1,000 player hours (the model's 4.5, within 20 %), and one seeded case runs to an incomplete team. Needs A3.

|  | Piece | Test |
| - | - | - |
| a | A roll per athlete per point, on its own generator so uninjured matches are unchanged | `match/in_match_injury_test::no_injury_means_the_same_match` |
| b | Landings near the net and dives carry more of the risk, with the total unchanged | `in_match_injury_test::net_landings_are_riskier`, `::the_total_rate_holds` (slow) |
| c | A serious one stops the rally, which is replayed | `in_match_injury_test::the_rally_is_replayed` |
| d | He leaves through M7d's chain, down to an incomplete team | `in_match_injury_test::the_chain_ends_in_an_incomplete_team` |
| e | The length carries into the career | `injury_career_test::a_match_injury_keeps_him_out` |


**Out:** medical timeouts beyond the rules, an AI protecting a niggle until Q9 is settled.

### A5 · Long-term societal factors *(late)*

**Done when:** over 30 seeded years nations' intakes drift up and down slowly, and the world's total holds.

|  | Piece | Test |
| - | - | - |
| a | Drifting factors per nation, seeded and saved | `world/society_test::a_year_moves_little_and_decades_more` |
| b | They feed `pool_for()` | `society_test::popularity_raises_size_and_strength` |
| c | No nation vanishes or runs away | `society_test::thirty_years_stay_in_bounds` (slow) |


**Out:** events such as hosting an Olympics, politics, players affecting the factors.

## Phase 6: economy and AI clubs

### E1 · Contracts and free agency

**Done when:** a player can refuse a fair wage over a broken promise, accept less for a promised place, and tell the manager why.

|  | Piece | Test |
| - | - | - |
| a | Offers and counter-offers as commands (wage, length) | `economy/negotiation_test::a_low_offer_is_countered_then_refused` |
| b | Playing-time promises, checked at the season's end | `negotiation_test::a_promise_lowers_the_wage`, `::a_broken_promise_is_remembered` |
| c | Happiness from wage, minutes and promises, visible for your own players | `negotiation_test::happiness_moves_the_demand` |
| d | Retirement also by contract: an old free agent nobody signs stops | `lifecycle_test::an_unwanted_veteran_retires`; the 20-season test *(exists)* |


**Out:** agents (I'd make them E1.1), morale in matches, clauses, buy-outs.

### E2 · Transfers

**Done when:** the three remaining rules hold for human and AI clubs alike.

|  | Piece | Test |
| - | - | - |
| a | Foreign-player caps from league data (squad and on court), with the source of each | `economy/foreign_cap_test::the_lineup_and_signing_refuse_one_too_many`, `::every_ai_lineup_is_legal` |
| b | The cap holds through in-match substitutions and libero swaps | `foreign_cap_test::a_substitution_cannot_break_it` |
| c | AI clubs' late registrations | `late_registration_test::ai_clubs_wait_too` |
| d | Naturalisation: conditions, a wait, then eligibility for the new nation and not the old | `economy/naturalisation_test::he_changes_nation_once`, `::good_national_pay_stops_it` |


**Out:** Korea's fixed salaries and draft, agents' fees, work permits. Italy's minimum waits for its figures.

### E3 · Finances

**Done when:** a manager can see where every dollar of a season came from and went, and can change it by splitting the budget. It is five chunks' worth; I'd split the row to match.

|  | Piece | Test |
| - | - | - |
| a | A ledger: every change to a balance is an entry with a reason | `economy/ledger_test::the_entries_add_up_to_the_balance` |
| b | Stadiums and gate takings | `economy/stadium_test::form_stars_and_finals_fill_seats`, `::never_over_capacity` |
| c | Sponsors, with clauses; Venus Packaging by default | `economy/sponsor_test::a_clause_pays_only_when_met` |
| d | Club-competition prize money | `ledger_test::a_continental_run_pays` |
| e | Coach wages, overheads and stadium upgrades | `stadium_test::an_upgrade_costs_and_adds_seats` |
| f | Staff: physio, coaches, scouts (replacing G3's fixed two) | `economy/staff_test::scouts_set_how_many_clubs_are_followed`, `::a_physio_shortens_absence` (after A3) |
| g | The budget split as a command, and a Finances tab | `career_hub_test::the_budget_split_is_a_command` |
| h | The world stays solvent | `ledger_test::ten_seasons_without_mass_bankruptcy` (slow) |


**Out:** loans from banks, ownership changes, naming rights, concession prices per item, board goals (E6).

### E4 · Managers as entities

**Done when:** (decisions 70, 75) two managers with different systems sign and start visibly different players from the same market, inside a budget and wage limit the club set.

|  | Piece | Test |
| - | - | - |
| a | Signings and lineups lean to players who fit the system's roles | `world/managers_test::a_six_two_manager_signs_a_second_setter` (across seeds) |
| b | The club sets budget, wage limit and one to three goals; the manager's business stays inside | `managers_test::signings_respect_the_wage_limit` |
| c | No path lets a club block a sale | `managers_test::the_club_never_refuses_a_sale` |
| d | Names from the same lists as players (until real ones exist) | `managers_test::managers_have_names` |


**Out:** real managers' names (data and permission), owners' stylistic goals (Q7), manager personalities in the press.

### E6 · Manager job market

**Done when:** a human can apply for a job, hold a national team beside a club, and be sacked under the agreed rule (Q8).

|  | Piece | Test |
| - | - | - |
| a | Applying: a command, answered within days by reputation and vacancy | `economy/board_test::an_application_is_answered` |
| b | Sackings at the winter break, only when far below the goal | `board_test::a_bad_autumn_costs_the_job`, `::a_slow_start_does_not` |
| c | Goals for cups, money and youth minutes beside the league | `board_test::each_kind_of_goal_is_judged` |
| d | National-team jobs: offered, taken, declined, lost; with a club job if the mode allows | `economy/national_job_test::both_jobs_at_once`, `::the_mode_can_forbid_it` |
| e | Reputation fades out of work | `board_test::a_year_out_costs_reputation` |


**Out:** interviews, contracts and pay for managers, staff following a manager. (c)'s money goal needs E3's ledger.

## Phase 7: game loop and UI

### G1 · Career start

**Done when:** the new-career screen offers club only, club with a national team (offered or assigned), and national team only, and each can be played through a year.

|  | Piece | Test |
| - | - | - |
| a | National-team only: call-ups, lineup, tactics and live matches | `presentation/game_test::a_national_career_plays_a_year` (slow) |
| b | The human's national matches are played in detail, the rest with the quick model | `world/national_career_test::only_the_humans_matches_are_detailed` |
| c | The two combined modes (needs E6d) | `national_career_test::offered_waits_for_performance`, `::assigned_starts_with_both` |
| d | The start shows the stadium and budget and takes the first split (needs E3) | `game_test::the_start_shows_the_budget` |
| e | Difficulty, as settings that never touch a match's rolls | `game_test::difficulty_changes_money_and_patience_only` |


**Out:** training setup (A2), a tutorial, custom clubs.

### G4.2 · Positions and serving formations in the system editor

**Done when:** a manager moves a player in a formation, the match uses the new spot, and a screening formation warns before it costs a fault.

|  | Piece | Test |
| - | - | - |
| a | Positions are part of a system's plain data, checked for court and overlap faults | `world/playbook_test::positions_survive_plain_data`, `::an_overlap_is_refused` |
| b | The match reads them | `system/tactical_positions_test::players_stand_where_the_system_says` |
| c | Serving formations, and M6c's warning triggered by one | `system/system_validator_test::a_grouped_serve_formation_warns`; `match/screening_test` *(exists)* |
| d | Dragging in the editor, mirrored correctly on both ends | `system_editor_review_test::a_drag_saves_a_position`; `court_symmetry_test` with a custom system; *by eye* |
| e | Built-in systems play as before | Both fingerprint probes unchanged |


**Out:** AI managers editing positions, moves during a rally (A2b).

### G7 · Player editor

**Done when:** before starting a game, you pick an athlete, change stats and body, start, and meet the edited athlete in the career.

|  | Piece | Test |
| - | - | - |
| a | The prototype (docs/athlete-models.md): six targets, 1.60 to 2.15 m, dig clip, memory and frame time for 14. **It can end the approach.** | *By eye* at both extremes, plus a measured report; the budget is yours to set first |
| b | Stat edits as commands, refused out of range or once a game has started | `world/player_editor_test::edits_stay_in_range`, `::a_started_game_refuses` |
| c | Appearance saved apart, and never read by the sim | `player_editor_test::appearance_changes_no_match` |
| d | The screen: stats on one side, the model on the other | `presentation/player_editor_screen_test::a_slider_is_a_command`; *by eye* |


**Out:** editing during a game, the savefile editor (G7.1), kits and hair design, faces from photographs.

## Phase 8: performance and polish

### P2b · Native sim core *(idea)*

**Done when:** it matches the GDScript engine seed for seed on the M10 harness, and P2's budget is met with it.

|  | Piece | Test |
| - | - | - |
| a | The generator and float conversion alone | `native/rng_test::a_million_draws_agree` |
| b | Ball flight and movement | `native/physics_test::results_agree_exactly` |
| c | The rally engine behind the same interface | `native/parity_test::timeline_hashes_agree` (100 seeds) |
| d | Builds for each export target, falling back to GDScript | An exported build plays seed 7 the same on each |


**Out:** porting the career, dropping the GDScript engine. Stop after (a) if exact agreement fails.

### P4 · Remove legacy *(late)*

**Done when:** nothing in the game loads from `Scripts/` or `Scenes/`, and `_newhierarchy/` is the top level.

|  | Piece | Test |
| - | - | - |
| a | The system editor and kept assets moved out of legacy | `system_editor_review_test` *(exists)* |
| b | The rest archived | `match/legacy_reference_test::nothing_refers_to_legacy` |
| c | The move, alone in its commit; docs and paths follow | The **full** suite; saves from before still load; an export runs |


**Out:** renaming classes, refactoring on the way.

### P5 · Local calendars *(late)*

**Done when:** a setting shows dates in a nation's own calendar (Juche for the DPRK).

|  | Piece | Test |
| - | - | - |
| a | Conversion functions | `calendar/local_calendar_test::known_dates_convert` |
| b | The setting and the display | `presentation/settings_test::the_calendar_is_kept` |


**Out:** changing the calendar the sim runs on, holidays. I'd start with Juche and the Thai Buddhist year, which only change the year.

### P7 · Simultaneous contacts (rule 9.1.2) *(late)*

**Done when:** you have decided for or against, on a measured figure, as a numbered decision.

|  | Piece | Test |
| - | - | - |
| a | A tool counts how often a ball above the net is within both teams' reach at once | Its report |
| b | Only if you say yes: the joust, replayed or played on as the rule says | `match/joust_test::each_case_of_9_1_2` |


**Out:** changing anything before the decision.

### P8 · Watchable warm-up *(late)*

**Done when:** the warm-up plays for the profile's length and ends on time, and skipping goes straight to the match. Needs R5.

|  | Piece | Test |
| - | - | - |
| a | Its length comes from `RulesProfile` | `match/rules_profile_test::the_warm_up_length_is_read` |
| b | Skipping changes nothing in the match | `replay/warm_up_test::skipped_and_watched_play_the_same` |
| c | The animations | *By eye* |


**Out:** warm-up injuries or form, choosing drills.

## Balance and calibration *(late, decision 64)*

### P3 · Balance passes

**Done when:** a 20-year default world meets the agreed targets on three seeds. First guesses to argue with (Q16):

|  | Piece and target | Test |
| - | - | - |
| a | A report tool for everything below; no tuning before it exists | `tools/world/balance_report.gd`, output shown |
| b | Dynasties: no club wins more than 12 of 20 titles in the top ten leagues | `world/balance_test::dynasties` (slow) |
| c | Upsets: the lower-ranked team wins 20–35 % of league matches | `balance_test::upsets` |
| d | Talent: 8 of the real top 12 nations are in the game's top 16 in year 1 | `balance_test::nations` |
| e | Drift: national teams' mean overall moves at most 1.0, clubs' mean age stays 25.5–28.5 | `balance_test::drift` |
| f | Money: no league's median wage bill is under half its wage room | `balance_test::wage_room` |


**Out:** new features. Each tuned number is its own commit, with the report before and after.

### M10b.1 · Bands for women's and lower levels

**Done when:** each has sourced target bands, and the engine falls inside them.

|  | Piece | Test |
| - | - | - |
| a | Bands with a source for each number; no source, no band | `tools/calibration/` report beside them |
| b | Women's | `match/calibration_bands_test::the_womens_game` (slow) |
| c | One lower level | `calibration_bands_test::a_second_division` (slow) |


**Out:** youth levels. The elite men's bands must keep passing.

### M10b.2 · Side-out against transition

**Done when:** you decide, on a sourced real gap, whether 51 % against 43 % kills is right.

|  | Piece | Test |
| - | - | - |
| a | The sourced gap beside the engine's current one | The calibration output |
| b | Only if it is off: the change | `calibration_bands_test::the_transition_gap` (slow) |


**Out:** new transition tactics.

### C6.1 · Club-coefficient points

**Done when:** the points come from a published scheme, or from targets you set.

|  | Piece | Test |
| - | - | - |
| a | The scheme, with its source | `competition/club_circuit_test::points_follow_the_scheme` |
| b | Ten years on, strong leagues hold the most places and none is locked in | `club_circuit_test::coefficients_settle` (slow) |


**Out:** changing the competitions' formats.

## Phase 9: multiplayer

### N1.2 · A smaller server build

**Done when:** the exported server is under 150 MB (about 580 MB at N1.1) and plays seed 7 the same as the project.

|  | Piece | Test |
| - | - | - |
| a | The preset leaves out models, textures and client scenes | The export's size, shown |
| b | Nothing the server loads is missing | `server/server_files_test::the_server_needs_no_art`; the exported server's seed 7 result |


**Out:** a separate engine build, the client's size. The Godot binary alone sets a floor: I'd measure it before we fix 150 MB. `export_presets.cfg` is your local file, so I'd ask before changing it.

### N2.1 · TLS in practice

**Done when:** a client connects over `wss://` and plays, and a guide covers both routes.

|  | Piece | Test |
| - | - | - |
| a | `--cert=` and `--key=`; bad files stop the server with a clear message | `server/tls_test::a_bad_certificate_is_refused_at_start` |
| b | A match over `wss://` with a certificate made in the test | `tls_test::a_match_plays_over_wss`, `::plain_ws_is_refused` |
| c | The reverse-proxy route documented and tried once | The transcript of that try |


**Out:** getting certificates automatically, renewals without a restart.

### N4 · Head-to-head, client side

**Done when:** two clients on localhost play a full match from the lobby to the result screen.

|  | Piece | Test |
| - | - | - |
| a | Connect, log in, invite or accept on screen | `presentation/online_test::an_invite_is_accepted` |
| b | The match plays from the streamed timeline, with no sim on the client | `online_test::the_client_holds_the_servers_timeline`, `::no_simulation_runs` |
| c | Calls and the decision clock | `online_test::a_timeout_crosses_the_wire`, `::the_clock_runs_out` |
| d | A dropped client comes back to the same point | `online_test::a_reconnect_catches_up` |
| e | The result screen; then two real windows | `online_test::both_see_the_same_result`; *by eye* |


**Out:** shouts (N5), other speeds (N6), team building (N7.1), play across the internet.

### N7.1 · Team builder

**Done when:** a player builds a team within budget from a world or a save and takes it into a match. Needs N4.

|  | Piece | Test |
| - | - | - |
| a | The builder, with the price updating and over-budget squads blocked | `presentation/team_builder_test::the_budget_holds` |
| b | A team from the server's world, or an uploaded save | `server/lobby_test::an_uploaded_team_plays`; `team_upload_test` *(exists)* |
| c | The server's price wins when they differ | `team_builder_test::the_server_re_prices` |


**Out:** sharing teams, changing the price function.

### N8.1 · Rating periods

**Done when:** the ladder closes a period on its own every so many days (Q13), also after the server was down.

|  | Piece | Test |
| - | - | - |
| a | A server setting for the length | `server/ranked_ladder_test::the_period_is_a_setting` |
| b | Closing on time, once for each period missed | `ranked_ladder_test::a_restart_closes_missed_periods` |


**Out:** the official global ladder (N13), seasons and rewards.

### N14.1 · Lobby chat, word filter, reports

**Done when:** players chat in the lobby, filtered words don't get through, and an admin reads and closes reports.

|  | Piece | Test |
| - | - | - |
| a | Lobby chat with today's mute, block and rate limits | `server/chat_moderation_test::the_lobby_respects_blocks` |
| b | A filter from the admin's word list | `chat_moderation_test::a_listed_word_is_stopped`, `::innocent_words_pass` |
| c | Admins list and close reports; nobody else can | `chat_moderation_test::only_admins_read_reports` |


**Out:** private messages, automatic bans, supplied word lists for every language.

### N5, N6, N9–N13, N15, N16

| Item | Done when, piece by piece | Test | Out |
| - | - | - | - |
| **N5** Coach shouts | (a) a catalogue, refused outside it; (b) "use the pipe!" raises pipe sets; (c) the other side hears it, and "watch the pipe!" raises pipe blocks; (d) lag doesn't change where a shout lands; (e) cooldown and fading | `server/shouts_test::unknown_shouts_are_refused`, `::the_pipe_is_used_more`, `::the_pipe_is_blocked_more`, `::lag_changes_nothing`, `::repeating_fades` | Voice, free text, tuning (P3) |
| **N6** Speeds, standing orders | (a) quick; (b) instant, from standing orders alone; (c) both must agree; (d) editing orders on screen | `server/speeds_test::quick_takes_calls_at_breaks_only`, `::instant_follows_the_orders`, `::one_yes_is_not_enough`; `career_hub_test::standing_orders_are_commands` | Changing speed mid-match |
| **N9** Shared world | (a) seats and joining; (b) a view per manager with nothing hidden in it; (c) every career action over the wire; (d) ready-up and admin advance; (e) the server's save, restart included | `server/career_room_test::two_take_jobs`, `::no_hidden_field_leaves`, `::every_command_crosses`, `::all_ready_advances`, `::a_restart_continues_the_same` | Live matches (N10), absence (N11) |
| **N10** Live match days | (a) two humans play their match live; (b) several at once; (c) the day ends when the last does; (d) anyone offline plays by orders | `server/live_day_test`, one check each | Spectators |
| **N11** Absence | (a) the assistant covers; (b) the league's limit; (c) the sacking and vacancy | `server/absence_test::orders_are_followed`, `::the_limit_sacks`, `::a_human_can_take_the_job` | Holiday bookings |
| **N12** Async leagues | (a) orders left between advances count; (b) the admin advances a day or to a date; (c) "since you were last here" is complete and only yours | `server/async_test`, one check each | Email and push, automatic deadlines |
| **N13** List and guide | (a) opt-in registration, entries that expire; (b) joining by address, list or code; (c) a guide someone else follows to a running server | `server/server_list_test::off_by_default`, `::a_dead_server_drops_off`; (c) a tester who isn't me | The official server, until you decide it exists |
| **N15** Web and mobile | (a) a web build plays a match over `wss://`; (b) screens work at 375 px wide; (c) a slept phone resumes | Browser run with console output; `presentation/layout_test::nothing_is_cut_off_at_375`; `online_test::a_long_sleep_resumes` | App stores, offline careers on the web |
| **N16** Spectators | (a) read-only; (b) a delay the server enforces; (c) no hidden data | `server/spectator_test::commands_are_refused`, `::events_arrive_late`, `::nothing_hidden_is_sent` | Chat with players, casting tools |


## After the first release

### G7.1 · Savefile editor

**Done when:** you open a save, change a value, and it loads and plays on; a bad value is refused and the original kept.

|  | Piece | Test |
| - | - | - |
| a | Edits checked like G7's, with a backup first | `world/save_editor_test::a_backup_is_made`, `::bad_values_are_refused` |
| b | An edited save plays on and is marked as edited | `save_editor_test::it_plays_on`, `::it_is_marked` |


**Out:** editing a server's world, repairing damaged saves.

### E5.2 · What season goals drive

**Done when:** you have decided, as a numbered decision, which of squad building, young players' minutes and the owner's and fans' mood goals should move. Each yes becomes its own row with a "Done when". **Out:** any code under this ID.

