# FreeVolleyball: strategy controls and court feedback

Written 2026-12-22. How a manager sets strategy (serve, receive, set, attack, block, defend), what
the court shows while they do, and what the simulation needs before each control can work. Read it
before building chunks M16–M22, A2b or G4.2.1. `docs/ui-design.md` still governs how screens and
components look and behave.

- **Decisions** 99–120 (`docs/decisions.md`) settle the direction, and are cited here by number.
- **Controls** (S1, R1 and so on) are the agreed direction. Their details, defaults and limits are
  proposals until built and tested.
- **Engine facts** (section 6) describe commit `3b85b23` (2026-12-20). Check names and numbers
  against the code before relying on them.
- **The user's copy** is a shared doc, https://claude.ai/artifact/S62wt9JsaF3Fja21zFykAo. It has the
  two drawings that section 5 describes, and calls decisions 99–120 D1–D22 (D1 is 99). Where the two
  differ, this file is right.

## 1. Earlier decisions that apply

In-match control is between rallies first (decision 10), and roles carry no conditions (2026-12-01, `docs/role-model.md`). Rules therefore belong to the team's plan, never to a role.

## 2. The model

The manager is a coach. They set intentions before the rally, watch players carry them out imperfectly, then adjust.

### Layers

| Layer | What the manager does | Who it serves |
| --- | --- | --- |
| Plan | Picks a named approach per phase from a dropdown | Newcomers, phone players, quick changes |
| Player settings | Selects a player and changes how they carry out the plan | Coaches who care about match-ups |
| Rules | Adds exceptions: "when this happens, do that" | Analysts |

The dropdowns alone make a complete strategy. Anything changed from the plan shows a dot and a *Reset to plan* button.

### Which setting wins

The first of these that has an answer is used:

1. The first rule in the phase's list that matches
2. The player's own card
3. The card for the lineup slot they fill
4. The team plan for the phase

This order also covers liberos, substitutes and injuries, so a plan never has an empty place.

### Saved plans

- **Phase plan:** everything set for one phase, including its cards and rules.
- **Game plan:** a named set of phase plans, which can leave phases alone. *Defending match point* might change only the serve, block, defence and digs.
- **Switching:** one choice between rallies, or automatic, with a clear notice on screen, from a *Use when* condition. The usual plan returns when the condition ends. If two qualify, the higher one in the list wins.
- **Editing:** a changed plan shows as *(edited)*, with *Save* and *Save as…*. Changes in a match stay in that match unless saved.
- **Players:** plans refer to roles and match-ups, such as "our middle" or "their top scorer". One that names a player warns when that player isn't on court.
- **Where they live:** in the manager's playbook, beside their custom systems.

### Rules

A rule is one line built from menus: **when** up to three conditions hold, **do** one thing. Rules sit in an ordered list per phase, the first match wins, and the last line, *Otherwise*, is the plan.

| Order | When | Do |
| --- | --- | --- |
| 1 | Float serve, and the libero passes | Pass to the setter spot, high |
| 2 | Easy free ball that lands in front of 5 m | Pass to 1 m off the net, low and fast |
| 3 | Our 2nd dig of the rally, or later | Dig to the centre, high |
| Otherwise | Any other first contact | Pass to the setter spot, medium |

- **Plain data.** The simulation can check, save and send every rule, and AI managers use the same ones.
- **Limit:** eight rules per phase, as a starting value.
- **Dead rules:** one that an earlier rule always catches is flagged on its row.
- **Record:** each row counts how often it fired and how it went, for example "6 times: 4 perfect, 2 playable".
- **Starter rules** are offered, so nobody begins with an empty list.

### Conditions

| Group | Facts, always known | Judgements, read through `game_read` |
| --- | --- | --- |
| Ball | Serve, spike, tip, off the block, cover or free ball; serve type | Easy, medium or hard; where it will land |
| Rally | Which dig of ours this is | Quality of our pass and of theirs |
| People | Who plays it; setter front or back row; who is opposite them | None |
| Match | Rotation, score, score gap, points needed, sets needed, first rally after a timeout | None |

Players always obey the rule they believe applies. A poor reader may take a hard ball for an easy one, and so follow the wrong rule.

### Named conditions

Managers join facts with *and* and *or*, then name the result. It counts as one of a rule's three conditions. For example, *they have match point*:

| Set | True when |
| --- | --- |
| 3 or 4 | They have won 2 sets, their score is above 23, and it is above ours |
| 5 | Their score is above 13, and it is above ours |

The shorter form is "sets they need = 1 and points they need = 1". It works for any match length and after 24–24, so offer both as ready-made facts.

- **Linked:** editing a named condition changes every rule and plan that uses it, and the editor lists them first.
- **Shared:** exported as a short code or file that holds only data. One that uses an unknown fact is refused, with the reason.
- **Copied on import:** later edits by its author don't change it.

## 3. The strategy board

One board serves both the office Tactics screen (`TacticsView`) and the live decision rail (`LiveTacticsPanel`). In the office it saves to the club, or to one opponent. In a match it changes that match only, from the next rally.

- **Phase strip:** Serve, Receive, Set, Attack, Block, Defend. Receive has three parts: serve, digs and free balls.
- **Rotation stepper:** 1 to 6. Each rotation shows the six expected on court, with a serving view and a receiving view because the libero plan can differ.
- **Planned substitutions:** marked on the rotation strip. Later rotations show the new players, with a warning if the substitution limit would be broken.
- **Applies to:** all rotations, this rotation only, or this opponent only.
- **Selecting:** a player opens their card for the current phase, and a setting on the card highlights its effect on the court.
- **Placing:** targets and starting spots are dragged on mouse and touch, and picked up and placed on a controller.
- **Test ball:** the manager drops a serve, pass, set or free ball on the board. Players move to their planned spots and the matching rule lights up. It must call the simulation's own decision functions, so the preview and the rally can't disagree.
- **Sentence:** each card ends with a generated line, such as "Rossi starts in the centre and commits to Silva when the pass is within 2 m of the net." It also serves screen readers and the match log.

## 4. Controls by phase

*Works today* means a rally decision already reads it. *To build* is what the simulation still needs.

### Serve

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| S1 | Target | Staff's mix (default), weakest passer, libero, strongest attacker who passes, strongest attacker, front-row middle, seams, short, deep middle, a named player, a spot, Mix… | Seven weighted targets, including strongest passer, which this drops | Both attacker targets, named player, spot |
| S2 | Serve type | Server's best (default), float, jump, underarm, Mix… | Weights | A single fixed choice |
| S3 | Risk | By server's skill (default), then a continuous setting with the expected error rate beside it | Three steps by weight | The continuous scale, with more risk buying a harder serve on every type (decision 115) |
| S4 | Per server | Follow the plan, or their own S1 to S3 | Nothing | Choices per server |

- *Mix…* shows shares that always total 100%. Raising one lowers the others, and any row can be locked.
- *Strongest attacker, wherever they stand* may be intercepted by another passer. It gains the most when the hitter passes: one who has just passed has their set weight cut to a fifth if the set takes under 1.2 s.

### Receive

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| R1 | Target | A disc on the court; presets *tight*, *standard*, *off the net*, *towards position 2* | A fixed point 1.0 m off the net | `PassAttempt` aims at the team's target; the setter's release, quick and pipe follow it |
| R2 | Flight time | Tenths of a second, with the peak height shown; low, medium and high are marks on the slider | Nothing; see Engine facts, Passing | Use the chosen time |
| R3 | Safe target | A second disc for hard balls | The aim moves to 3 m off the net | Let the manager place it |
| R4 | Formation | Two, three or four passers, with spots per rotation | System data; not editable in a match | An in-match command |
| R5 | Seams | Who takes the ball between each pair | The players judge it | The manager's instruction |
| R6 | Hide a passer | Move one out and shade the others across | Each player's part: none, secondary or primary | The shading |
| R7 | Slow serves | Forearms or overhand, per player, below a chosen speed | Nothing | An overhand first contact, played with the overhead sub-rating (decision 117) and its own handling faults |
| R8 | Dog shot | Never, sometimes or often, per player, on easy serves | One team rate | A rate per player |
| R9 | Digs and free balls | R1 and R2 again for each kind: hard-driven, tip or roll, off the block, cover, free ball | One model covers every first contact | A target per kind |
| R10 | By dig number | 1st, 2nd, 3rd and later; writes the matching rules | Nothing | A count of each team's digs in the rally |
| R11 | If the setter digs | Who sets, and where the ball goes | The second-ball fallback order | The manager's choice |
| R12 | Free ball plan | Who takes it; quick attack or reset | Nothing | All of it |

A target the setter can't reach in time warns but is allowed. Show the margin, such as "setter arrives 0.4 s before the ball".

### Set

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| T1 | Shares | Hitters down the side; perfect, playable and poor pass across the top; presets such as *Balanced* and *Quick-first* | One weight per hitter | A weight per pass quality |
| T2 | Set library | Named sets, each a target and a time | One set per hitter, always the slowest that arrives | Several sets per hitter |
| T3 | Freedom | Follow the plan … Trust the setter | The setter weighs each option against the block | How far that may move them from T1 |
| T4 | Dump | Never, when open, often; from a pass within a set distance | A chance from the dump rating | The manager's choice |
| T5 | Second ball | Setter chases; the fallback order | Both, but only the first is on screen | Show the order |

**How a set is stored (T2).** Once the setter's contact point is known, a target and a time fix the whole path; `BallFlight.velocity_for_time` gives the velocity. Each target is either **fixed on the net** (pin sets) or **relative to the setter** (quicks, which move with the pass). Height and tempo are labels worked out from it, and the name is the manager's own.

**What has to change for T2:**

- The speed limit comes from the setter's `finger_strength` (decision 116), and drops when setting backwards or on the move.
- Difficulty splits in two: how hard the set is to deliver, and how hard it is to hit.
- Accuracy also worsens with set speed, movement and facing the wrong way.

### Attack

The team plan is a dropdown: *Hitter's choice* (default), *Hit hard*, *Work the block*, *Play safe*, *Attack a player*, *Attack a zone*, *Mix…*. Each hitter has a card.

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| A1 | Sets they hit | Chosen from T2 | One contact point | Needs T2 |
| A2 | Approach | Normal, early, late, fake then hit elsewhere | Nothing | Approach timing, and blockers who react to it |
| A3 | Shot mix | Line, cross, sharp cross, over the hands, off the hands, tip, roll | Five attack types by weight, for everyone | Weights per hitter |
| A4 | Against 1, 2 or 3 blockers | A shot preference for each | Whether a block is up | The number of blockers |
| A5 | On a bad set | Swing, controlled, tip, recycle, send it deep | Set difficulty shifts the weights | The manager's choice |
| A6 | Target | Open space (default), a named defender, a zone, the setter | Open space | The rest |
| A7 | Risk | Safe to aggressive | Nothing | Pace against error |
| A8 | Decoy | Always, sometimes, never | `decoy_lane` exists but isn't read | Blockers who react to a decoy |
| A9 | Cover | Tight, balanced, stay home | Cover spots from the role | The team choice |

Named plays, such as *quick in front, pipe behind*, come with the play designer (A2b).

### Block

The team shape is a dropdown: *Spread, Bunch, Shift left, Shift right, Stack on a hitter, Mix…*. Each of the three blockers has a card. The default is to read.

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| B1 | Start | A spot along the net, with the distance from the centre shown | Blockers shade halfway to the threat | The manager's spot |
| B2 | Watch | The setter, a named hitter, or the pass then the setter | Nothing | What the blocker reads, and when |
| B3 | Anticipate | Nobody, a named hitter or the setter's dump; slightly or strongly | Nothing | Faster to them, slower to everyone else |
| B4 | Response | Read, shade, front, commit | Read, or a commit by the middle | The other two, for every blocker |
| B5 | Commit when | See below | One team-wide threshold | Conditions per blocker, and an earlier jump |
| B6 | If wrong | Recover to the pin, stay and hold, drop for the tip | A 0.35 s delay | The choice |
| B7 | Take away | Balanced, line, cross | Nothing | Where the hands go |
| B8 | Hands | Press over, stay high, pull away from a hitter who tools | Nothing | Each effect on touches, tools and faults |
| B9 | No block | Drop off the net to defend | A role setting | A choice per match-up |

- **Shade** is one step towards the hitter. **Front** is standing in front of them without jumping. **Commit** is jumping with them. [The user's middle-blocker research](https://claude.ai/artifact/Xk66sEMnypFWshqujyHa61) found playbooks treat these separately.
- **The setter's dump (B3)** is offered only when their setter is in the front row.

**Commit conditions (B5)**, which can be combined:

- the pass is within a set distance of the net (2 m to start, the legacy value)
- the hitter's estimated chance of being set is above a chosen percentage
- the hitter's scouted attack rating, or their kill rate this match, is above a chosen level
- the setter is front or back row
- it is their first attack after our serve, or a later one
- the score is in a chosen range
- at most a chosen number of times per set.

Committing must buy an earlier jump. Without it, a commit gains only a better starting spot and will rarely be right.

### Defend

| ID | Control | Values | Works today | To build |
| --- | --- | --- | --- | --- |
| F1 | System | Perimeter, Rotate to the line, Middle up, custom spots | Spots from the role's defensive slot | Named systems |
| F2 | Base spot | Ready for the quick, the dump and the overpass | One spot per defender, used throughout | A separate base |
| F3 | Read spots | One each for a set to the left, middle, right or back row | Nothing | Spots, and when each player leaves base |
| F4 | Adjust | How far each defender may shift for the actual set and block | Nothing | The shift |
| F5 | Tips | Who takes the short ball | Nearest player | The manager's choice |
| F6 | Match the block | On (default) or off | Nothing | Diggers cover what the block leaves open |

A player leaves base once they recognise a slower set, so better readers leave earlier. If the manager sets only the base, the system fills in the rest. With F6 off, warn when line and cross are both left open.

## 5. Court feedback

### Visual language

| Mark | Always means |
| --- | --- |
| Accent ring | What is being edited |
| Disc on the floor | A target we are aiming for |
| Arc | A ball path: taller is higher, thicker is more often |
| Cone | Attention |
| Band or shaded floor | What a player or the block can cover |
| Solid line | What we have decided |
| Dashed line | What we expect or predict |
| ≈ in the estimate colour | Based on scouting, so it may be wrong |

**Player markers** show the shirt number until portraits exist (U11), then the 24 to 32 px face from `docs/ui-design.md` §7.13, ringed in the kit colour. Keep the number, because faces are hard to tell apart at that size.

### What each phase shows

| Phase | Drawn while choosing | The question it answers |
| --- | --- | --- |
| Serve | An arc to the target and an ellipse holding 80% of landings, which grows with risk. The share lost at the net is printed beside it, and the targeted passer is ringed. *Mix…* draws one arc per target | How accurate is this, and who has to pass it? |
| Receive | The target disc, the arc, each passer's area and the seams. The setter's run, with their arrival time against the ball's | Can my setter get there, and where are the gaps? |
| Digs and free balls | A ghost ball of the kind being edited, and the arc to that rule's numbered disc | Which rule sends the ball where? |
| Set | Lines to each hitter, thicker for a larger share. Moving the pass off the net fades the options that disappear | What do I lose on a poor pass? |
| Attack | A fan of shots from the contact point, thicker for favoured shots, over the block's shadow | Does this hitter have an answer to that block? |
| Block | The cone, the net band, and the floor taken away by line or cross | What am I giving up? |
| Defend | Base, read and adjust spots as a path, each digger's reach, and uncovered floor hatched | Where is the hole? |

Only the selected blocker gets a cone. The other two get a thin dashed line, because three cones would cover the opponents they point at.

**Drawing 1, a blocker's card and its court feedback.** Our side is at the bottom. The middle
blocker, Rossi, starts in the centre and commits to Silva, the opposing quick hitter. A cone runs
from Rossi to Silva (where he is looking). A band along the net shows how far he still reaches if the
set goes elsewhere, inside a fainter band for how far he would reach by reading instead. Thin dashed
lines show what the other two blockers watch. The card beside it lists Start, Watch, Anticipate,
Response, Commit when, If wrong and Take away, and ends with the generated sentence.

Numbers tie each rule to its target on the court.

**Drawing 2, a rule list and its targets.** Rules 1 to 3 and *Otherwise* from section 2 sit in a
list. The court beside it has a numbered disc for each rule's target, and a test ball (an easy free
ball landing in front of 5 m) with an arc to disc 2, whose row is lit.

**Shape of a pass's spread.** Use an ellipse for serves only. A pass that misses towards the net is shortened to 35%, so draw its spread flattened on the net side.

### When it appears

- **Between rallies, while choosing:** the overlay for the selected phase only. A change animates once in about 300 ms, then holds still. With reduced motion on, it simply appears.
- **During a rally:** nothing. The active target and the selected blocker's cone show with *Coach's view* is on.
- **In the replay of the last rally:** the plan beside what happened, with a chip naming the rule that fired, such as "Rule 2: free ball, low". This is how a manager learns whether the plan, the read or the skill was at fault. `RallyTrace` already records most of it.

### Rules for honest feedback

- **Overhead while editing,** with our side always at the bottom, even after a change of ends.
- **Never show the opponent's orders.** Predictions come from scouting and this match's history, and carry the estimate mark. In multiplayer each manager sees only their own overlay.
- **Colour is never the only signal.** Rules use numbers, gaps use hatching, and every overlay has its sentence on the card.

## 6. Engine facts

These describe commit `3b85b23`. The rates were worked out with a copy of the game's formulas, not full matches, so use them for the shape of a trade and not as calibration targets.

### Serving

Error size = (1.2 − serve rating ÷ 100, kept between 0.25 and 1.2) × risk × type.

- Risk: safe 0.6, moderate 1.0, aggressive 1.5. Type: underarm 0.6, float 1.0, jump 1.3.
- That number scales three independent normal errors: height 0.013 rad, direction 0.042 rad, speed 4.2% (`ServeAttempt`).
- A fault is the part of the scatter past the net or the lines, so faults climb slowly at first and then quickly.

Server rated 70, aiming deep middle at three passers rated 70, with 200,000 serves a row. The last two columns are shares of serves that go in.

| Serve | Errors | Not reached | Passed within 1.5 m of the aim |
| --- | --- | --- | --- |
| Float, safe | 0% | 2% | 87% |
| Float, moderate | 0.4% | 2% | 82% |
| Float, aggressive | 11% | 2% | 78% |
| Jump, safe | 0% | 2% | 60% |
| Jump, moderate | 0.2% | 12% | 44% |
| Jump, aggressive | 10% | 20% | 37% |

**Problems to fix with S3:**

1. Safe serves have no errors, even at a rating of 50.
2. An aggressive float is only 4 km/h faster than a safe one, because its pace follows from how closely it clears the net.
3. At a rating of 90, an aggressive jump serve has 1.5% errors and 15% aren't reached, so there is no reason to do anything else.

**How decision 115 can work.** Half of the delayed roll-off exists: `PassAttempt` already rolls the receiver's skill against the ball's difficulty. What is missing is the server's half, because today the server rolls only for error.

1. The server rolls for the quality of the serve as well as its error. More risk raises the expected quality and widens the error.
2. The quality travels with the ball in `RallyState.incoming_flight`, as movement on a float, and pace and spin on a jump serve.
3. The receiver rolls against it when the ball arrives.

**Landing spread:** an 80% ellipse held 80% of these landings. It is longer along the serve's path; for a moderate float at 70, the standard deviation is 0.55 m deep and 0.36 m across.

### Passing

- **Aim:** `PassAttempt._perfect_pass_target` returns a point 1.0 m off the net in the centre, or 3.13 m if the setter is the passer. The system's setter target (1.7 m by default) moves the setter, the quick and the pipe, but not the ball.
- **Hard balls:** from difficulty 0.3 to 0.7 the aim slides to 3 m off the net.
- **Difficulty:** speed 20%, time 30%, unreadability 45%, spin 5%.
- **Height:** a perfect pass is timed to the setter's speed. Any other playable pass peaks at a random 0.5 to 3.5 m above its target.
- **Time and height:** from a 0.9 m contact to a 2.8 m target, 1.1 s peaks at about 3.5 m, 1.45 s at 4.5 m and 1.8 s at 6 m.

### Setting

- **Choice of ball:** `SetPlayAnalysis` always takes the slowest set that arrives.
- **Speed limit:** 10 m/s for every setter in `SetPlayAnalysis` and `SetAttempt`, but 10.5 in `ThreatModel`. Use one value.
- **Difficulty:** 58% flight time and 42% angle. A slow, high ball therefore counts as harder than a fast one, which is backwards for delivering it.
- **Accuracy:** depends on the set rating and whether the setter is lunging, not on set speed, movement or facing.

From a contact 2.7 m high to a hit at 3.2 m:

| Set | Distance | Fastest at 10 m/s | What the simulation plays |
| --- | --- | --- | --- |
| Quick | 1.2 m | 0.13 s | 0.52 s |
| Shoot | 3.0 m | 0.32 s | 0.79 s |
| To the pin | 4.2 m | 0.45 s | 0.93 s |
| Across the court | 8.0 m | 0.93 s | 1.28 s |

For comparison, [the middle-blocker research](https://claude.ai/artifact/Xk66sEMnypFWshqujyHa61) puts a real front quick at roughly 0.3 s.

### Attacking

Error size = (1.25 − spike rating ÷ 100, kept between 0.3 and 1.25) + 0.8 × set difficulty. A controlled swing multiplies it by 0.6 (`AttackAttempt`).

Hitter rated 70, before any block:

| Set difficulty | Full swing errors | Controlled swing errors |
| --- | --- | --- |
| 0.1 | 0.3% | under 0.1% |
| 0.5 | 2.0% | 0.1% |
| 0.9 | 4.8% | 0.7% |

Dig difficulty is about 0.63 for a full swing and 0.58 for a controlled one, whatever the set. A controlled swing therefore gives up little and removes most errors, which A5 and A7 need to balance.

### Blocking and defending

- **Commit** (`ThreatModel`): only the blocker who leads the middle, and only to the biggest quick threat. They start on that hitter's line, and react 0.35 s late to anyone else.
- **Predicting the set:** blockers blend their own read with where this setter has set so far in the match.
- **Defence:** each back-row defender has one spot, whatever the set.
- **Pressure:** lowers ratings by up to 8%, or 12% for serves. `PressureModel` uses `game_read` as composure, which decision 105 says it isn't.

## 7. Build order

Build the chunks in this order. It and the *Done when* tests are proposals. `ROADMAP.md`'s board has each chunk's status.

| Chunk | Controls | Done when |
| --- | --- | --- |
| M16. Receive target and time | R1 to R3 | Moving the target moves where passes go, and the setter, quick and pipe follow |
| M17. Serve dropdowns and the first overlays | S1, S2, S4 | One dropdown can serve the libero every time, and the arc and ellipse match the simulation's spread |
| M18. Sets by target and time | T1 to T5, A1 | Two sets to one hitter with different times play differently, and none breaks its setter's limit |
| M19. Blocker cards | B1 to B9 | Any blocker can commit, and each response wins against some attack and loses to another |
| M20. Rules, conditions and saved plans | R4 to R12, rules, named conditions | A rule fires in the rally, is named in the replay, and gives the same result from the test ball |
| M21. Shots, risk and approach | A2 to A9, S3 | No risk setting is best at every rating |
| M22. Defence stages | F1 to F6 | Defenders leave base when the quick is off, better readers sooner |
| A2b. Named plays | The play designer (A2b) | To agree |

Sets come before blocker cards because set times decide how long blockers have to react.

**True for every step:**

- **Commands:** `TACTIC_CHANGE` carries one key and one number. M16 needs a structured form, still plain data and checked the same way.
- **AI managers** use the same options, or each new one becomes an exploit.
- **Balance:** run the calibration report with each option at its extremes. Exact numbers wait for the calibration stage (decision 64), but each option must cost something visible.
- **Randomness:** new choices change the order of random draws, so seeded matches will change.

## 8. Fields to prune

No rally decision in the new simulation reads these. Remove each one when its replacement lands.

| Field | Replaced by |
| --- | --- |
| `free_ball_target`, `free_ball_slot` | R9, R12 |
| `preferred_reception_weights` | R4 to R6 |
| `preferred_setting_weights`, `set_option_weights` | T1 |
| `serving_targets` | S1 |
| `block_mode` | B4 |
| `max_commit_distance_from_net` | B5, once the legacy match that still reads it is gone |
| `scheduled_substitutions`, `substitution_tiredness_thresholds` | Planned substitutions |
| `player_to_libero_receive`, `player_to_libero_serve` | `libero_plan`, which already does this |

Keep `decoy_lane` for A8.

## 9. Open question

How closely does the overhead sub-rating (decision 117) follow the set rating, when players are
generated and as they train? It affects R7. Suggested: weakly. Overhead sits around the player's
reception, with a small pull from their set rating. Setters tend to have good hands, but a strong
passer doesn't need to be one.

`finger_strength` and both sub-ratings can be drawn from the athlete's own ID-seeded stream, as
`AthleteGenerator._add_f4_traits` does. Existing seeded worlds then keep every rating they have.
