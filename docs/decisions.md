# FreeVolleyball — Design decisions

Every answered design question, numbered and dated. Numbers are never reused or renumbered: code,
docs and commits cite them as "decision N". Don't reopen a decision without asking the user. When a
later decision changes an earlier one, both say so.

Open questions are listed under "Waiting on the user" in `ROADMAP.md`.

## Answered 2026-11-29

1. **The Vatican stays.** Every nation gets clubs and a national team, however unrealistic. Later, long-term societal factors will drive the number and average strength of youth players (W2, A5).

2. **Visuals are placeholders.** The single female model is a stand-in, and tidying the visuals is last on the list.

3. **Use real names** for nations and competitions for now.

4. **Simulate every match in detail.** Scale down (M11) only when profiling shows it's too slow. *(Revised 2026-12-02, see decision 39: profiling showed it, so only human managers' leagues are simulated in detail.)*

5. **Managers are entities** with tactical and strategic preferences. They can move between jobs or be sacked. Depending on game mode, a manager can run a club and a national team at once. The national job can be offered on performance, assigned automatically, or turned off (E4–E6, G1). This replaces the process flow's "separate coaches, maybe for the sequel".

6. **The replay is a timeline of key events** with every player's position and reaction: to a block, a substitution, even the fifth-set coin toss. A text printout comes first, then the 2D helper, then 3D (R1, R1b, R2, R5).

7. **Reuse the legacy 3D assets** in a new replay-only renderer.

8. **Men's and women's both exist.** Net height and other rules follow the game's gender setting (F8).

9. **Daily ticks**, coarsened only if performance requires it.

10. **In-match control is between rallies first.** An in-rally "arcade" input mode stays possible via the `DecisionProvider` seam (M7b), depending on user testing.

11. **Stay in GDScript for now.** No C\#. A native Rust/C++ sim core is something to explore later (P2b; see docs/technical-notes.md).

12. **No beach volleyball.**

13. **Gender is chosen at new game**, one gender per save (F8, G1).

14. **The Antarctica bias in random team selection is a bug** (G0). *(Fixed 2026-12-03.)*

15. **Timeouts get a hidden effect drawn at random for each new game**, based on the research in docs/timeouts.md (M7c).

16. **Youth/development teams are deferred to a later release.** They are not in the current scope. Youth intake (A4) still exists so the population renews; there's just no separate development squad to manage.

## Answered 2026-12-01: reusing legacy code (docs/legacy-inventory.md)

17. **`Score` lives in the sim.** It moved from `Scenes/Score.gd` to `simulation/match/Score.gd` unchanged, with a rules test (`tests/match/score_test.gd`).

18. **Keep the legacy serve solver as a function.** `Maths.CalculateBallOverNetVelocity` is kept as `BallFlight.legacy_velocity_over_net()`, even though `velocity_through()` supersedes it. The legacy serve inaccuracy, `(100 − serve) / 25` metres of target spread, was a starting value only; decision 42 settled it (an angle, not a margin).

19. **Blocking.** A **snick** is a block touch that changes the ball's flight imperceptibly: the kind a video challenge would query. It matters mainly when the ball then lands out, because the blockers touched it last and the attacking team wins the point. A **deflection** stays the name for a touch that changes the flight substantially (`AttemptResults.BLOCK_DEFLECTION`). The sim had no snick then (M3 added it), and legacy's `SnickBlock` doesn't match this definition: it sends the ball off on a new random flight, which is really a deflection. Whether a hitter can go over the block matters a lot: both offence and defence weigh it (M3b).

20. **Setting.** The legacy dump was a random 1-in-30 roll with no strategy; M3 makes it a decision. Other `TeamSet.gd` rules are listed in docs/legacy-inventory.md §3 for a choice of what to bring over (decision 40). The legacy serve states stay as reference for the M7b `DecisionProvider` until R7.

21. **Athletes.** Copy `AthleteStats` fields into `AthleteData` as needed (F4). Don't port the position evaluations; they will be rebuilt more completely.

22. **Stats.** Use the new box score (M9); the legacy stats screens are layouts only. The one thing they had that the new one doesn't is a per-set breakdown.

23. **Archive, don't delete.** Retired legacy files go to the gitignored `_archive/` at their old paths (AGENTS.md). Docs/legacy-inventory.md's **Delete** became **Archive**. Debug scenes still in use stay where they are.

24. **Finance and training scenes stay** until E3 and A2 start.

## Answered 2026-12-02: the FIVB rules 2025–2028

25. **Real time starts at the toss.** Outside the window from the server's toss to the end of the rally the game isn't real time: between-rally decisions wait for the player, and each rally's presentation starts at the toss. The one exception is an optional serve clock for a human serving (M7b).

26. **The referee is omniscient.** Every call is correct, so there is no video challenge, challenge referee or referee error. Snicks are still recorded (decision 19) for the stats and the replay.

27. **No simultaneous contacts for now.** Rule 9.1.2 is avoided by never resolving an action into one; P7 revisits it near the end.

28. **Temperament and sanctions come late** (P6), with delays bundled in. In-match injuries (A3b), forced removals and incomplete teams (M7d), every net fault (M6b), screening (M6c) and per-competition rules (F8, C2) are planned.

## Answered 2026-12-02: multiplayer (docs/multiplayer.md)

29. **Three modes:** head-to-head matches, a shared career world, and async leagues. No hotseat.

30. **Strangers can play**, so the server owns the world and every result; clients only send commands and receive views (docs/multiplayer.md §2).

31. **Hosting is both:** a community dedicated server anyone can run, and optionally an official server with a global ladder.

32. **Human against human is live**, with a decision clock between rallies and in-rally **coach shouts** that the opponent also hears. This is the use case for M7b's arcade seam (decision 10). Quicker speeds with fewer interjections are available (docs/multiplayer.md §4).

33. **Head-to-head teams** come from a shared world, a career club on the server, or a points budget built from any world (including a squad uploaded from a saved game), with separate options to clear injuries and form. Results can count for a ranked ladder.

34. **The calendar advances by ready-up or by the league's admin.** No server clock.

35. **An absent manager is covered by AI** with their standing orders, then sacked after an absence the league sets.

36. **Clients run on desktop, web and mobile**, so the transport is WebSocket over TLS.

37. **Communication is preset phrases;** free text only where a server's admin turns it on.

38. **Build late, keep the seams now** (multiplayer seams). *(In practice the server-side logic of N0–N4, N7, N8 and N14 was built early, on 2026-12-03; the clients and the shared career world still wait for Phase 7 and P1–P2.)*

39. **Only the human managers' leagues are simulated in detail** (2026-12-02). Every match in a league that has a human manager's club, and every match a human manager's club plays (cups), uses MatchSimulation; everything else uses the quick model (M11). Profiling: a detailed match is about 1.5 s in background mode, so a full world's season in detail would take about 26 hours; under this policy it took about 6.5 minutes (`SeasonRunner.policy_play`), and about 4.2 minutes on two cores since G2 plays each round's matches in parallel.

## Answered 2026-12-03: setting rules for M3 (docs/legacy-inventory.md §3)

40. **Setting rules from `TeamSet.gd`.**
    - (a) *Setter reach* stays, but how much responsibility the setter takes is the manager's setting: from setting only balls they reach comfortably up to chasing balls they must dive for. A team-strategy value, open to in-match tactic changes like the others.
    - (b) *Fallback chain* is the manager's to specify: who takes the second ball when the setter can't, in what order. Default order: the libero (in by default), then the nearest player who can standing-set, then anyone who can play it, then a free ball over.
    - (c) *Libero in the front zone:* model the real rule (rule 19.3.1.4: an attack completed above the net off a libero's overhand finger set from the front zone is a fault), not the legacy ban on the libero setting there. Hitters' awareness of it is M6d.
    - (d) *Bad sets:* for now, a random error in speed and in 3D direction that grows with how bad the set is. Note for later (M3.1): it may be better to roll for the *type* of bad set (tight over the net, tight own side, short, long, low…) and then model its flight.
    - (e) *Hitter reaction to a bad set:* keep as listed.
    - (f) is already in M3b; (g) the dump becomes a decision (decision 20).
    - Attack-type frequencies (spike, controlled spike, tip, tooling, recycling) are left to calibration (M10b), not set now.

## Answered 2026-12-01 to 2026-12-04: from open questions and chunk work

These were answered in the old roadmap's "Still open" list or inside chunk notes, and are collected
here so they can be found.

41. **Serve reception and digs are one action** (2026-12-01, the M2 question). What differs is how hard the incoming ball is, and that is a continuum (a block deflection or a net-cord serve takes away the read in the same way), so difficulty comes from the ball, not from the action type. The box score still keeps reception and dig apart (M2d).

42. **Serve error is an angle** (2026-12-03). M2c's angular scatter stays and the legacy `(100 − serve) / 25` m margin isn't brought in; how wide the angle is gets tuned in M10b.

43. **Fields copied from legacy classes are snake_case** (2026-12-03): `AthleteData`, `TeamData`, `TeamStrategy`, `TeamLineupWeightProfile`, `SimulationWorldState`, and the legacy scenes that share those objects (AGENTS.md, code style).

44. **The default world is a tenth of the full one, and small nations play small leagues** (2026-12-03). `WorldGenerationSettings.DEFAULT_SCALE` is 0.1, to speed up testing; many small nations have only a two-club league (`TalentPoolModel.MIN_SIZE` 30, `min_teams_per_tier` 2). Scale 1.0 is still the full world (W3).

45. **Follow real-world data** for competition formats and calendars (2026-12-03): the international cycle (C5), the club competitions (C4) and the domestic dates (C3, modelled on the Italian SuperLega). Transfer windows (2026-12-04, E2): a league's published dates where it has them, otherwise one window after the season that closes early enough for new signings to play the first round.

46. **Libero usage follows the FIVB rules in full** (2026-12-02, M6), and how a team uses its liberos is a manager preference (`libero_style`, `libero_count_preference`; E4).

47. **The dog shot is a team tactic** (2026-12-03, M3): attacking an easy serve on the first contact (legal under 13.2.4), at a rate the manager sets. A player named Kevin Rudd, and no one else, has a gift for it.

48. **Player movement** (2026-12-03, M12, docs/movement-review.md): players arrive early and wait; a lunge or dive extends reach at a cost to the touch; the sim tells a shuffle from a run; the review's changes land in the order 3 and 4, then 1 and 5, then 2, then 6.

49. **Game read is experience** (2026-12-03, A1): a level from 0 to 1 that follows an athlete's training age (years of serious training) and never declines.

50. **The Penguins are the PEN nation itself** (12 million penguins, not humans), so they need nothing more; Vatican Jesus keeps his ratings (2026-12-03, W4b).

51. **Fog of war: scouted by default** (2026-12-04, G3), with an option to see everything. Scouts are exact because they only count touches; nobody reports a rating.

52. **Training (A2) and form and injuries (A3) wait** (2026-12-03). When they come up, ask the user many clarifying questions before designing anything. *(Decision 72 answers how injuries happen.)*

53. **The Club World Championship pauses the league** (2026-12-05, C3.2): a nation with a club in the Club World Championship plays no league round during it (16–21 December); everyone else plays on.

54. **The Pan American Games get second teams** (2026-12-05, C5.5): in the year before an Olympics, when the Games overlap the VNL, a VNL member sends a second team (its best players not in the national squad), as real federations do.

55. **Ranking points follow the FIVB** (2026-12-05, C6.2): multi-sport games (the Asian and Pan American Games) and friendlies give no world-ranking points.

56. **Other teams' replays are regenerated, not kept** (2026-12-05, P1.1): a save keeps the timelines of the human managers' own matches only; any other match is replayed from its seed and inputs when wanted, while the sim version that played it is current.

57. **Club competitions pause the domestic calendar** (2026-12-05, C3.3, extending decision 53): a nation with a club in the Club World Championship also plays no cup round during it, and a nation with a club in a continental club championship (South American, African, Asian, European) plays no league or play-off round during it.

58. **G0 is done** (2026-12-05) when the title screen offers both a one-off game (two teams chosen or random, random weighted by nation, with team evaluations, watched live) and a tournament mode (the Olympics, VNL or Champions League format, or a custom format, with world teams or a team from a save), each played to the end.

59. **E5 is done** (2026-12-05) when AI managers sign, keep and start players by their preferences (youth or stars, contract style), and a seeded run over several seasons shows it: youth-minded clubs end up younger, star-minded ones stronger now. *(Decision 73: star-minded clubs needn't end up stronger.)*

60. **E2 next: AI bids first** (2026-12-05): AI clubs bid for the human's players, as inbox decisions to accept or reject; loans come later.

61. **Loans** (2026-12-06): loans go every way: AI clubs ask to borrow the human's players (as inbox decisions, like bids), AI clubs lend to each other, and the human loans players in and out. The borrower pays the whole wage and a loan fee. A loan lasts to the season's end with no recall, and a loaned player may play against his parent club. A loan may carry an option to buy, a sweetener that makes the deal more attractive to the other side. (Real volleyball loans are at most one league season, by FIVB's transfer rules, and mostly send young players down a division.)

62. **No cap on a club's transfers** (2026-12-06): a club may release its whole roster and buy a new team in one summer; most won't, but nothing arbitrary stops it. Money, squad size, wage room, players' willingness and real league rules are the only limits. Real leagues' roster rules are to be noted and revisited (ROADMAP E2).

63. **P2's budget** (2026-12-06): "continue" through a match day takes at most 1 s on a default-size world, with the other matches simulated in the background while the human plays.

64. **Balance and calibration last** (2026-12-06): all balance and calibration work (P3, the M10b follow-ups, C6.1's coefficient points, every chunk's first-guess numbers, E5.1) moves to just before polish. Features come first.

65. **Season goals: how they are set** (2026-12-06): a club's goal comes from several criteria (expected finish from squad strength, last season, reputation, the manager's ambition and others), and different clubs weight them differently. Goals may be conditional, such as "finish better than last season OR two places above the expected finish". What the goals drive is still to ask (the user asked for more questions on 2026-12-07).

66. **National-team call-ups** (2026-12-06): a player called up for a national-team event during the club season misses his club's matches on those dates. Players may decline a call-up (an older star skipping a summer event, say).

## Answered 2026-12-08: the "Waiting on the user" list

67. **Nation data** (W1.1): GDP per capita is at purchasing power parity. Volleyball culture is a number for now, from Olympic and other tournament qualification and results, and player numbers and fan engagement where known. Formula and sources: docs/nation-data.md.

68. **The home nations and Great Britain both stay** (W1.3): England, Scotland, Wales and Northern Ireland play as themselves in some competitions and together as Great Britain in others, as in real life. In practice Great Britain plays the Olympics and the home nations everything else (docs/nation-data.md).

69. **Backers are shelved; a player editor is wanted** (W4b.1, G7): no backers in the game for now. The editor is a screen with the stats on one side and a 3D model with modifiable physical attributes on the other. Hold off building it until the model approach is chosen (docs/athlete-models.md).

70. **Managers run the club's sport; clubs sack them** (E4, E6): managers have stylistic preferences. The user leans towards managers controlling everything, signings included, with the club able to sack them if its stated goals aren't reached.

71. **Box scores wherever a club is interested** (M11b.1): statistics are generated for every match, national-team ones included, that at least one observing club has an interest in. If no rival is scouting, the data isn't generated.

72. **Injuries come from brittleness** (A3, A3b; answers part of decision 52): each athlete has a base number, "brittleness". Before each point (for each athlete on court) and each training session there is a roll, and an athlete who comes in under is injured during it. How far under sets how bad the injury is, from a day off to the end of the season. Major injuries can permanently lower physical attributes.

73. **Star-minded clubs needn't be stronger** (E5.1, refines decision 59): a manager's preference for stars isn't meant to make the team better. It affects how they choose between even and skewed squads, and between established players and talented newcomers; a rich club's manager can opt for bigger names or for more potential. No extra money and no bigger drops in reputation.

## Answered 2026-12-09: follow-ups to decisions 69–72

74. **Brittleness is a visible stat** (A3, refines decision 72): the manager can see it. It rises permanently with age and after major injuries, and temporarily with fatigue. The rate at which it rises with age stays hidden, but a summary is shown when stats are adjusted. Frequencies, severities and formulae come from research: docs/injuries.md.

75. **Managers decide, clubs hire and sack** (E4, settles decision 70): the manager decides signings, sales, contracts, lineups and style. The club sets the budget, the wage limit and one to three stated goals, and can only hire and sack. A club can't block a sale.

76. **Season goals drive only the manager's job for now** (E5, completes decision 65): no effect on squad building, young players' minutes or the owner's and fans' mood. Revisit after the first release.

77. **The player editor uses MakeHuman targets as blend shapes** (G7, settles decision 69): option A in docs/athlete-models.md. Players can be edited only before a game is started.

78. **A savefile editor comes after the first release** (G7.1).

## Answered 2026-12-09: the match log of a saved match

79. **Saved matches are played again for their notes** (R2c.1): a kept match stores its seed and starting state, not the match log's notes. The notes come back by playing the match again, and are shown only when every event comes out as recorded. After a change to the sim, an older match shows its log without the choices and rolls.

## Answered 2026-12-11: questions in docs/done-when.md

80. **Suspensions vary by league** (P6.1, Q1): a disqualification costs one match, or three for aggression, by default. A competition with published real-world rules uses those. For one without, world creation decides at random whether it has a fixed rule and how many matches it costs, or whether a slightly unpredictable disciplinary judge draws each penalty.

81. **Answers agreed as proposed** (Q2, Q3, Q6, Q7, Q9, Q17): a club is interested in a national-team match when one of its own players, or a scouted club's, is in either squad (M11b.1). Great Britain's clubs and players stay in older saves; only its competitions change (W1.3). P2's 1 s budget holds when the manager clicks straight on, on the user's machine. Owners have no stylistic goals, only results, money and youth minutes (E4). A player can play on with a niggle, at lower jump and speed and higher effective brittleness (A3). Multi-view holds 60 fps with four panes on the user's machine (R11).

82. **Indoor volleyball joins the Commonwealth Games in 2034** (C5.1, Q4): from 2034, every four years, with the home nations playing separately, a Pan American Games-sized field (pools then knockout) and no ranking points. On 1 January 2034 the manager gets a message that indoor volleyball is now in the Commonwealth Games. Membership comes from a sourced list in the nation data.

83. **Managers are sacked only at season end** (E6, Q8; refines decision 75): no mid-season sackings.

84. **Training** (A2, Q11; answers part of decision 52):
    - The training time budget is per player, split between athletic work and skills and team work.
    - Training and game time replace the yearly growth towards potential: players approach their potential asymptotically in the areas they train.
    - Athletic training raises physical attributes too, with random noise in when each player reaches their physical peak.
    - Neglect of an area for more than a year causes atrophy: exponential decay towards half the original level over a year, further limited by the age-related ceiling. Training again recovers it quickly, as the decay in reverse. What counts as neglect is still to define.
    - Each session rolls for injury (decision 72).
    - Team blocks build familiarity with plays (attack timing) and between players. National teams build it in their camps too.
    - Training is set by the manager and then runs automatically: there is no training scene to attend. Watching drills may come in a later release, without any input from the manager. The play designer is where players are seen bouncing balls.
    - The training UI needs testing and iteration and is deferred to a later phase; its aim is easy distribution of time.

85. **Timelines can be exported across engine changes** (R16, Q12): not before the first release. After it, a change to the engine that alters roll outcomes comes with a utility that exports full timelines, so the new version can import them without losing history.

86. **The ladder's rating period is 7 days** (N8.1, Q13), as a server setting. Revisit only if problems show.

87. **Animations wait until just before the first release** (V3, Q14).

88. **Handedness is in the sim from day one** (V, Q15): managers have a preference for a left-handed opposite, against it, or none. Setters' handedness gets a similar mix of manager preferences (some like a left-handed dump), though the game also means to show a right-handed setter dumping with the left hand by facing the other way. Blockers don't read left-handers worse, and serves don't mirror.

89. **Clubs keep unspent money, without interest; players choose between offers** (E1, E3, P3; Q16): unspent funds carry over to the next season and earn nothing. Players receive offers from several clubs and take the best, and can name their own asking price. P3's world-scale targets use real figures where they exist and guesses only where none do.

## Answered 2026-12-11: optimisation

90. **Optimisation waits until the end** (P2, P2b; extends decision 64): no more speed work, the native engine (P2b) included, until the features are in. P2's remaining work and P2b join balance and calibration in the last stretch before polish. Decision 63's budget still stands as the target then.

## Answered 2026-12-13: follow-ups to decisions 84 and 88

91. **Handedness changes effectiveness only through a left-hander's attack** (M13, Q15; refines decision 88): 13 % of athletes are left-handed. Players angle their body to hit with their strongest swing in any direction, so attack angles don't mirror and a hitter's side makes no difference. Managers' preferences for or against a left-handed opposite or setter stay as cosmetic choices that don't change a team's strength. Left-handed attackers do get a bonus, sized from Loffing, Schorer, Hagemann and Baker (2012, *Attention, Perception, & Psychophysics* 74:446–453). Skilled players predicted the direction of left-handed spikes less often: about 76 % against 81.5 % from cues 160 ms before contact, 78.5 % against 82 % at 80 ms, and equally at contact (read from their figure 3a). The bonus should leave more left-handers in top leagues than in the population, but still a minority.

92. **Form waits until after the first milestone release** (A3, Q10; decision 52): no form model until then. Nerves are a separate system, to be designed then. Raab, Gula and Gigerenzer (2012, *Journal of Experimental Psychology: Applied* 18:81–94) found streaks in half of 26 top first-division players, and that setters use them when choosing a hitter.

93. **Neglect and recovery** (A2, Q11; completes decision 84): each skill area keeps a running average of its practice (training hours plus touches in games, weighted towards the last couple of months). The area is neglected while that average is below about a quarter of a maintenance level, and a neglect clock runs until it climbs back. After a year on the clock the skill decays from its last level L₀ towards half of it, L(t) = ½L₀ + ½L₀·e^(−t/τ) with τ = 4 months, and is also capped by the age ceiling. The player remembers their peak: once training resumes the skill climbs back towards it along the same curve with τ = 3 months.

94. **Familiarity is a small bonus between team-mates** (A2, A2b, Q11e): any touch meant for a team-mate gets a bonus from how much the two have played and trained together, whoever is playing it. Examples: a pass to the setter, a set, or a hitter's release set off a bad pass. The bonus narrows the error of the ball's aim, so it matters more as the ball's flight lengthens. It is at most about 5 %. It grows with shared team training, matches and national-team camps, and fades while the two are apart.

## Answered 2026-12-14: qualification

95. **Qualifiers are for continental championships, not the Olympics** (C5.2, C5.6, Q5): the Olympics follow LA28's real route (host, the continental champions of two years before, the World Championship's top three, three by ranking), with no Olympic qualifiers. C5.2's January Olympic qualifiers are kept but switched off, and C5.4.1's club absences stay in the code, inactive, for a future qualification cycle that needs them. Players staying with their clubs is preferred. Qualifiers are played for the continental championships, as Europe's real one is.

## Answered 2026-12-14: off-ball movement

96. **Every hitter runs their approach, and movement has momentum** (M14): hitters the set isn't for start their attack runs anyway, each to their own target area. Turning round to cover isn't instant: a player has momentum to overcome, and one who has jumped stays on their trajectory until they land. The movement model covers this in general, for the replay and for the engine's predictions of what a player can reach in time.

## Answered 2026-12-17: the UI's look

97. **The UI has an art direction, "Night court"** (U7, U10–U14; docs/ui-design.md §7; refines the guide of 2026-12-15; decision 113 adds an overhead view while Tactics is open). The user approved style frames for the title screen, Home, a live point and the portrait system (the user's design canvas *FreeVolleyball style frames*, https://claude.ai/artifact/QS1v7L6PozSk3Q2EJtkkY7). The office stays as quick and legible as the guide asks, but looks like a sports game:
    - Ink-blue arena darks replace the neutral grey surfaces, and the club's colours are the light: the header band, hero cards, portrait backgrounds and rim light, the highlighted row.
    - Amber is for the primary action and selection only (and the game's own mark, the wordmark's slash). The human's club is marked by its own colours and a *You* tag, not by amber (this changes ui-design §7.2's accent rule).
    - Saira at a condensed width (SIL OFL), in capitals, for titles, labels and big numbers, and italic for headlines; Inter stays for reading and tables. Saira replaces Barlow Condensed (settles ui-design §14 Q5).
    - The net's diamond mesh is the signature texture and a slant of about 15° the signature shape. Gradients, glows and one large soft shadow are allowed on identity surfaces only, never behind tables or body text.
    - A motion language (the slant wipe, staggered entrances, count-ups, ambient motion on the title and in moments, never on office screens) and a sound identity (music, a UI sound family, a crowd that follows the rally).
    - Every club gets generated colours, a crest and kits; every athlete gets a portrait (decision 98).
    - Match day gets a broadcast package (intro, point graphics with portraits, set-point tags and banners, momentum, timeout cards, replay stingers), and the live screen draws the 2D court from a broadcast camera behind one end line. There is no video-challenge graphic (decision 26).
    - Signings, awards, trophies, promotion, the season review and the sack become full-screen moments, played when the manager presses the primary action.

    This doesn't change decision 2's ordering of the 3D work. Which of U7 and U10–U14 the first release needs is ui-design §14 Q1 (the board marks them nice until then).

98. **Portraits come from one studio render of the athlete model** (U11, G7; builds on decision 77; docs/ui-design.md §7.13). Every athlete, generated or edited, has appearance numbers: the MakeHuman targets kept as blend shapes, skin and hair. The world generator writes them for every athlete, and the player editor changes them. A portrait is that athlete in the club's kit, rendered in one fixed studio scene in Godot: framed on the head bone, a fixed key and fill light, and a rim light in the club's colour. One render (1024 × 1280, transparent) is cut into four crops (hero cutout, card, avatar, chip) and cached until the appearance, kit or club changes. The background is never baked in: the UI paints the club's colours behind the cutout. Appearance is saved data the sim never reads.

## Answered 2026-12-22: strategy controls

The design these settle is `docs/strategy-controls.md`, which holds the controls (S1, R1, …) they mention.

99. **Every strategy control changes play** (M16–M22): every choice that makes up a manager's strategy has a place on the strategy board, and none is shown before the simulation reads it.

100. **Work from the controls back to the engine** (M16–M22): decide what each control needs, build that, and prune the strategy fields nothing reads at the end.

101. **The receive target is built in the simulation** (M16): it is one of the main things the game teaches.

102. **Receive covers every first contact** (M16, M20): serve reception, digs and free balls. The dog shot lives there too.

103. **Pass height is a continuous setting** (M16), stored as time of flight, not only low, medium and high.

104. **Sets are defined by a target and a time of flight** (M18), within physical limits. This is built before the play designer (A2b).

105. **Players obey the plan fully for now** (M16–M22): `game_read` affects only how well they size up a situation and anticipate play. Wilfulness comes later (A6).

106. **Managers can save plans** (M20), **and define, name, save and share conditions** (sharing itself is G8).

107. **Rules during a match** (M20; builds on decision 10): in single-player they can be edited between rallies. In multiplayer, saved rules can only be switched on and off.

108. **Blocker cards follow the player** (M19), not the court position. A matching rule comes first, then the player's own card, the card for their lineup slot, and the team plan.

109. **The rotation view handles planned substitutions and libero changes** (M20).

110. **"Strongest attacker" is two serve targets** (M17): their strongest attacker who passes, and their strongest attacker wherever they stand.

111. **Commit conditions include the hitter's attack rating** (M19), and a blocker can anticipate the setter's dump.

112. **Defence has three stages** (M22): base, read and adjust. There is one read spot for each set direction, not for each tempo.

113. **The live court switches to an overhead view while the Tactics panel is open** (M17; refines decision 97's fixed broadcast camera, docs/ui-design.md §6.11).

114. **No strategy overlay shows during a rally by default** (M17). A *Coach's view* switch turns it on.

115. **Risk buys a harder serve, on floats and jump serves alike** (M21): the server and the receiver in effect roll off against each other, with the receiver's half delayed until the ball arrives.

116. **Setters get a new attribute, `finger_strength`** (M18), which limits how fast they can set.

117. **An overhand first contact uses the receive rating, with sub-ratings for overhead and dig** (M20), not the set rating. How closely the overhead one follows the set rating is still open (`ROADMAP.md` section 6).

118. **Saved plans can switch on automatically** (M20), with a clear notice on screen.

119. **The rule limits stay until tested** (M20): eight rules a phase and three conditions a rule.

120. ***Coach's view* shows the active target and the selected blocker's cone** (M17, M19; completes decision 114).
