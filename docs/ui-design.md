# UI and UX design guide

*The reference for every screen, component and interaction in Free Volleyball. Written 2026-12-15
against commit 991a859; the identity, imagery, portrait and broadcast material was added on
2026-12-17 against commit dcbc91c (decisions 97, 98; section 13.3 lists what it changed). It
governs new presentation work from now on; where today's screens differ, section 13 lists the gap
and the chunk that closes it.*

**The visual target.** The style frames on the user's design canvas, *FreeVolleyball style
frames* (https://claude.ai/artifact/QS1v7L6PozSk3Q2EJtkkY7, private until the user shares it),
show the title screen, Home, a live point and the portrait system at 1920×1080. Section 7.11
describes them in words, so this guide stands without them. The frames set the look; this guide
sets the rules. Where the two disagree, the guide wins and the frames are updated.

**Scope.** The game's own screens on PC (mouse and keyboard), Steam Deck and other controllers,
and phones, single-player and multiplayer. Not in scope: the 3D replay viewer's cameras and
overlays (docs/replay-viewer.md), animation (docs/animation.md) and the server protocol
(docs/protocol.md), except where their screens meet this system.

**How to use it.** Read sections 1–3 once. Before building or changing a screen, read its entry
in section 6 and the components it uses in section 8, then build from the theme and components
(section 11) rather than styling by hand. Check the result against the checklist in section 12.
When this guide and a decision in docs/decisions.md disagree, the decision wins and this guide is
corrected.

**Contents**
1. Vision and pillars
2. Players and contexts
3. Design principles
4. Platforms, input and layout classes
5. Information architecture and navigation
6. Screens
7. Visual language
8. Components
9. Interaction patterns
10. Accessibility and localisation
11. Building it in Godot
12. Review checklist
13. Where we are now, and the path to the guide
14. Open questions

---

## 1. Vision and pillars

Free Volleyball is a manager's game: the player runs a club through seasons, and on match day
watches a rally-by-rally simulation and makes the calls a coach makes between rallies. The UI
has two jobs that pull in different directions, and the design holds both:

- **The office**: calm, fast, legible. Squad, tactics, transfers, finances, competitions. Hours
  are spent here; it must work as well as a well-made modern app (clear hierarchy, data that
  reads at a glance and rewards a closer look) and look like a sports game: the club's colours,
  crest and people are present on every screen, never a generic dashboard.
- **The match**: a broadcast. Scorebug, team colours, the rally on court, the moment between
  rallies when the manager acts. It must feel like sport on television, with the manager's
  controls laid over it like a coach's tablet.

**Pillars**

1. **Every number earns its place.** Show what the manager can act on; put the rest one step
   away. Depth is available, never imposed.
2. **The manager is never confused about what happens next.** One primary action, always in the
   same place, always saying what it will do.
3. **Honest information.** The UI shows exactly what the manager's club knows: scouted values are
   estimates and look like it; hidden values never appear (decision 51, seam 5).
4. **The match is the show.** Nothing on the match screen competes with the court and the score
   while a rally plays.
5. **One system, every device.** The same components and rules on a 27-inch monitor, a Steam
   Deck and a phone; layouts adapt, behaviour doesn't.
6. **Calm office, loud moments.** The office is quiet so that the moments land: a point won, a
   set won, a signing or a trophy gets the full broadcast treatment (motion, sound, portraits,
   the club's colours), and then the screen goes quiet again. Every view looks like volleyball
   and like this club (decision 97).

## 2. Players and contexts

| Who | Wants | Designs for them |
| - | - | - |
| **The analyst** (core) | Every stat, sortable tables, comparisons, long sessions at a desk | Dense tables on wide screens, column choice, keyboard shortcuts, nothing hidden that the club knows |
| **The coach** | Match days: watching, timeouts, substitutions, tactics | A broadcast match screen with a decision rail, quick calls, clear legality |
| **The commuter** (phone, Deck) | Ten minutes: clear the inbox, set a lineup, play a match day | Short paths to the weekly tasks, large targets, readable at arm's length, resumable at any point |
| **The newcomer** | To understand volleyball management without a manual | Plain words, explanations on demand, sensible defaults run by the assistant |
| **The rival** (multiplayer) | A fair, fast head-to-head against another manager | A visible decision clock, both sides' state clear, connection status always shown |

**Contexts of use.** Long desk sessions (mouse and keyboard, wide screen, sometimes a second
monitor); couch and handheld (controller, 800p, two metres or 40 cm away); phone (touch, portrait
for the office, landscape for the match, interrupted at any moment). The design assumes the
player can be interrupted anywhere and must be able to pick up exactly where they were.

## 3. Design principles

Each principle comes with the test a reviewer applies.

1. **One primary action per screen.** It is the most prominent control, in the same place on
   every screen (bottom right on wide layouts, the bottom bar on compact ones), and its label is
   a verb phrase that says what happens: *Continue to Saturday's match*, not *Next*.
   *Test: can you find it in a second, and does its label tell you the consequence?*
2. **Show state, not history.** Lead with what is true now (the next match, who is injured, how
   much money is left), then the record. The inbox is for events; screens show state.
   *Test: does the screen answer "where do I stand?" before "what happened?"*
3. **Explain refusals where they happen.** Every manager action is a command the sim validates;
   a refused command shows its reason next to the control, in the sim's own words, before the
   manager has to ask. Controls that would be refused say so (disabled with the reason on hover
   or focus) rather than failing after the click.
   *Test: is there any way to press something and get no visible response or reason?*
4. **Estimates look like estimates.** A scouted value is drawn as a range or with an estimate
   mark and its age; an exact value is drawn plainly; an unknown is drawn as unknown, never as a
   zero or a guess.
   *Test: could a player mistake an estimate for a fact?*
5. **Colour is never the only signal.** Every state carried by colour also has an icon, a shape,
   a word or a position.
   *Test: does the screen still work in greyscale?*
6. **Words over jargon, jargon over abbreviations.** Use volleyball's own terms (side-out, dig,
   rotation) and explain them on first sight in a tooltip; abbreviate only in table headers, and
   every abbreviation has a tooltip.
7. **Defaults that play well.** Anything the manager can set has a default that the assistant
   runs (training plans, tactics, lineups for unwatched matches). The game is playable by
   pressing the primary action; depth is opt-in.
8. **Reversible until confirmed, confirmed only when it matters.** Editing a lineup or a plan is
   free and undoable until applied. Irreversible or costly actions (releasing a player,
   accepting a bid, ending a career) take one explicit confirmation that states the cost.
   Nothing else asks "are you sure?".
9. **Respect time.** No screen blocks on work that can happen in the background; long work shows
   progress and can be left. In single-player nothing is timed; time pressure exists only where
   the rules put it (the multiplayer decision clock).
10. **Debug is not UI.** Engine coordinates, internal IDs, raw enums and log output never appear
    in player-facing views; they live in a developer overlay behind a debug setting.
11. **Every screen belongs to the club and the sport.** The club's colours and crest, and the
    faces of the people involved, are on the screen wherever the screen is about them; the
    identity layer (section 7.11) never costs legibility.
    *Test: with the words blurred, can you tell it is a volleyball game, and whose club it is?*

## 4. Platforms, input and layout classes

### 4.1 Targets

| Platform | Input | Reference resolution | Notes |
| - | - | - | - |
| PC (Windows, Linux, macOS) | Mouse and keyboard; controller optional | 1920×1080; 1280×720 to 3840×2160; 21:9 and 32:9 | Resizable window and full screen; the home of dense layouts |
| Steam Deck and other handhelds | Controller first; touch secondary | 1280×800 (16:10) | Must pass Steam Deck Verified: legible text, no mouse needed, on-screen keyboard for text fields |
| Phone (Android, iOS) | Touch | 390×844 pt portrait to 932×430 pt landscape | Office in portrait or landscape; the match screen in landscape |

A controller is a first-class input on every platform: anything a mouse can do, a controller can
do, without a virtual cursor.

### 4.2 Scaling

- The window is resizable and the UI is **not stretched** to a base resolution: Godot's stretch
  mode is `disabled`, and one number, the **UI scale**, sets `content_scale_factor`. So a base
  pixel is a physical pixel divided by the UI scale, and a bigger window shows more, not bigger.
  (U0 first tried `canvas_items` stretch on a 1280×720 base; that shrank phone windows to half
  size and made 1080p a mid-size layout, so it was replaced.)
- The **UI scale** setting runs from 75 % to 200 %. Its default is the platform's: the
  operating system's display scale on PC (100 % on a plain 1080p screen, 150 % or 200 % on
  high-DPI ones), 100 % on Steam Deck, and the system's scale on phones (about 300 %, which the
  setting then adjusts within 75–200 % of). A separate **text size** setting (90 % to 150 %)
  scales type only, for players who want bigger words without bigger panels.
- All sizes in this guide are in base pixels.

### 4.3 Layout classes

The layout class is chosen from the window's width in base pixels after scaling, not from the
device, so a small PC window and a phone in landscape get the same layout.

| Class | Width (base px) | Typical | Layout |
| - | - | - | - |
| **Compact** | under 600 | Phone portrait | One column; bottom navigation bar; tables become lists of cards or scroll sideways with the first column frozen; side panels become sheets |
| **Medium** | 600 to 1099 | Phone landscape, small windows | Two panes where it helps (list and detail); navigation rail on the left; side panels collapse to sheets |
| **Expanded** | 1100 to 1599 | Steam Deck (1280×800), 720p, 1080p at 125 % and above | Full layouts: navigation rail, content, optional detail pane |
| **Wide** | 1600 and over | 1080p and above at 100 %, ultrawide | Expanded plus a persistent third pane (detail or inbox); content width capped at 1600 and centred, with the extra space given to tables and the court, not stretched text |

Each screen in section 6 states what changes between classes. Text lines are capped at about 80
characters regardless of class.

### 4.4 Input models

**Mouse and keyboard.** Hover reveals tooltips and secondary actions; right-click opens a
context menu wherever a long-press or the controller's context button would. Keyboard shortcuts
for every frequent action (table below); Tab moves focus in reading order; Enter activates;
Escape goes back or closes the top layer.

**Controller.** A focus-based model: one control always has focus, drawn with the focus ring
(section 7.6). The D-pad and left stick move focus spatially; focus never gets lost or trapped,
and returning to a screen restores the last focus. Button roles are fixed across the game:

| Role | Xbox / Deck | PlayStation | Keyboard | Use |
| - | - | - | - | - |
| Confirm | A | Cross | Enter / Space | Activate the focused control |
| Back | B | Circle | Escape | Close the top layer, go back |
| Secondary | X | Square | Delete / context | The focused item's secondary action (e.g. compare a player) |
| Context | Y | Triangle | Right-click / Menu | The focused item's context menu |
| Previous / next tab | LB / RB | L1 / R1 | Ctrl+PgUp / Ctrl+PgDn | Move between tabs at the current level |
| Previous / next section | LT / RT | L2 / R2 | Ctrl+[ / Ctrl+] | Move between top-level destinations; on the match screen, speed down / up |
| Primary action | Menu (Start) held | Options held | Ctrl+Enter | The screen's primary action (section 3.1), held for 0.4 s so it is never pressed by accident |
| Inbox | View | Touchpad | I | Open the inbox from anywhere |
| Scroll | Right stick | Right stick | Wheel / PgUp / PgDn | Scroll the focused pane |

On-screen button prompts show the glyphs of the last device used (keyboard, Xbox, PlayStation,
Deck, Switch-style) and change the moment the player touches another device.

**Touch.** Targets at least 44×44 pt (48×48 dp on Android), with 8 pt between targets. Long-press
replaces hover and right-click. Swipe between tabs at the same level; pull a sheet down to close
it. No action depends on a hover, a double-tap, or a gesture with no visible equivalent.

**Shortcuts (keyboard)**

| Key | Action |
| - | - |
| Ctrl+Enter | Primary action (continue) |
| 1 to 9 | Top-level destinations in rail order |
| I | Inbox |
| F | Find (players, clubs, competitions) |
| Ctrl+S | Save |
| Space | Match: pause or play; between rallies: next rally |
| T / S | Match: call a timeout / open substitutions |
| [ / ] | Match: slower / faster |
| R | Match: replay the last rally |

All shortcuts and button bindings are remappable (section 10.1).

## 5. Information architecture and navigation

### 5.1 Structure

```
Title
├── Continue (latest save) · Load · New career · One-off match · Tournament · Head-to-head · Settings · Quit
│
Career (the office)
├── Home            next match, what needs the manager, league position, recent results
├── Inbox           events and decisions (bids, loans, board, injuries, results)
├── Squad           players, lineups, player profiles, injuries and availability
├── Tactics         systems, formations, standing orders, opponent plans
├── Training        plans for the club and players (A2)
├── Transfers       search, shortlists, bids, loans, contracts
├── Competitions    tables, fixtures, brackets, world browsing, rankings
├── Club            finances (ledger), stadium, sponsor, board, staff
└── Manager         reputation, job offers, history
│
Match day (full-screen mode, entered from the office)
├── Pre-match       opponent report, lineup and plan check
├── Live            the broadcast with the decision rail
├── Set break       next set's six, a summary of the set
└── Full time       result, box score, what it means (table, injuries, money)
│
Multiplayer
├── Connect · Account · Lobby (rooms, ranked, chat) · Room (waiting, ready) · Match · Result
```

Eight top-level destinations is the most the office may have; new features go inside one of
them, not beside them. Player and club profiles are reachable from anywhere a name appears.

### 5.2 Navigation model

- **Wide and Expanded:** a navigation rail on the left (icon and label), the content in the
  middle, and on Wide a persistent right pane (the inbox by default, or the detail of the
  selected item). A top bar carries the club, the date, the save state and the settings menu.
  A bottom bar carries the status line and the primary action.
- **Medium:** the rail collapses to icons; the right pane becomes a sheet.
- **Compact:** a bottom navigation bar with five destinations (Home, Inbox, Squad, Match,
  More); the rest under More. The primary action sits above the bottom bar.
- **Back** always returns to the previous view within the destination, and from a destination's
  root to Home. Breadcrumbs appear when a view is more than two levels deep (Competitions →
  Italy → Serie A → Round 7).
- **Names are links.** Every player, club, manager, nation and competition name opens its
  profile, as a layer over the current view (a side sheet on Wide, a full view on Compact),
  so the manager never loses their place.

### 5.3 The time loop

Time moves only when the manager presses the primary action. The bottom bar always says what
pressing it will do, and what stands in the way:

1. **Nothing pending:** *Continue to Saturday 24 October* (the next day with something in it).
2. **Something needs the manager:** the button reads *3 items need you* and takes them to the
   first; the items are listed in the status line (a bid to answer, a lineup with an injured
   starter). Items that only inform never block.
3. **Match day:** *Go to the match* (watch and coach) with a secondary *Let the assistant play
   it* (the result, as today's Continue).
4. **Work in progress:** world generation, simulation ahead: a progress bar in the bottom bar;
   the office stays usable.

Autosave happens on the rules in GameSettings and shows a small saving mark in the top bar,
never a dialog.

## 6. Screens

Each entry gives the screen's purpose, its content in priority order, its primary action and what
changes on Compact. Wireframes are indicative, at Wide.

### 6.1 Title

Purpose: start or resume in one press. The first item is *Continue* with the save's club, date
and last-played time; then the other modes. Settings and Quit at the bottom, with the version.
On first launch, *Continue* is replaced by *New career* with a one-line description of each mode.

Look (decision 97, the style frames' title screen):
- **Key art** fills the right of the screen: three athletes from the last save's club, rendered
  by the portrait studio's key-art camera (section 7.13) in their kit, lit by the club's colour,
  in front of the net's mesh and two beams of arena light. With no save, athletes in a neutral
  kit. Generated athletes only; never a real person.
- **The wordmark** top left (section 7.11), with one line beneath: *Run the club. Make the call
  between rallies.*
- **Continue** is a hero tile: the club's crest, *Continue* in the display face, the club,
  season and date, the next event in the club's light colour ("Match day: away at Castelmare
  VC, 20:30"), the time since last played, and an amber play mark (it is the primary action).
  It has the initial focus.
- The other modes are tiles in a two-by-two grid with an icon, a name and a one-line
  description, each with one corner cut on the slant. *Load career*, *Settings* and *Quit* are
  quiet buttons beneath. Controller prompts along the bottom.
- Ambient motion only (light drift, a slow parallax on the key art), stopped under reduced
  motion. The title theme plays (section 7.10).

### 6.2 New career and career start

A short wizard, one decision per step, each with a sensible default and a summary on the right:
gender (decision 13), world size, nation and club (with the club's league, budget, stadium and
board goal shown as the choice changes), difficulty (with exactly what it changes), fog of war
(scouted by default, decision 51), ratings shown or hidden. The last step is the career start
page (G1): the club's stadium, budget, wage room, sponsor and board goal, with *Go to the club*
as the primary action. World generation runs in the background from the first step, with
progress shown on the last.

### 6.3 Home

The answer to "where do I stand, and what should I do?".

```
┌ rail ┐┌──────────────────────────── content ───────────────────────────┐┌── inbox pane ──┐
│ Home ││ NEXT MATCH                                    │ NEEDS YOU        ││ Today           │
│ Inbox││ Sat 24 Oct · Serie A R7 · away                │ • Bid for Rossi  ││ • Rossi: bid…   │
│ Squad││ [crest] Trentino  2nd · W W L W W             │ • Starter injured││ • Balak back    │
│ Tact.││ Your six vs theirs · key matchup              │                  ││ Earlier         │
│ Train││ [Prepare]                                     │ LEAGUE (snippet) ││ …               │
│ Trans││──────────────────────────────────────────────│ 3  You  18 pts   ││                 │
│ Comps││ FORM  W W L W W        SQUAD  2 injured ✚    │ 4  Modena 17     ││                 │
│ Club ││ MONEY $419k · wage room $458k · board 60 %    │                  ││                 │
└──────┘└───────────────────────────────────────────────────────────────────┘└─────────────────┘
 status: Saturday is a match day.                                        [Continue to Saturday ▸]
```

Content, in priority order: the next match card (opponent, competition, venue, the opponent's
form and position, a *Prepare* link to the pre-match view); what needs the manager; the league
snippet around the club's position; form; squad availability; money and the board in one line
each, each linking to its destination. On Compact these stack in the same order.

Look (decision 97, the style frames' Home):
- **The top bar is the club's band**: a gradient from the club's deep colour to its primary,
  fading into `surface.0` by two-thirds of the width, with the mesh over its left half and a
  2 px line of `club.glow` along its foot. The crest, then the club's name in the Title role,
  then its league, position and points. The date in the display face on the right, with the
  day's kind under it ("Match day").
- **The next match is a poster**: the card is split on the slant, each half in its club's
  gradient with the mesh over both; a hero portrait of each club's key player at its outer edge;
  the crests large; *VS* in Display XL between them; names, positions and form pips beneath; the
  competition, round, venue and time across the top under a *Today* tag on match days. *Prepare*
  and *Opponent plan* sit at its foot.
- **Key matchup** (U3.2): a card with the two players' cutouts facing each other, the duel in a
  line ("Her line shot vs their block") and two or three paired numbers, the opponent's as
  scouted estimates (section 9.4).
- **Squad** is a strip of avatars (section 7.13) with their status badges, the injured greyed,
  then money and the board as three big numbers in the display face.
- The inbox pane's newest moment (section 6.14) shows as a card with its hero portrait.
- The human's row in the league snippet is marked with `club.primary` at low opacity, a
  `club.glow` edge and a *You* tag, not with amber (section 7.2).

### 6.4 Inbox

Events and decisions. Each item: an icon for its kind, a one-line title, the date, and, when the
item is a decision, its actions inline (*Accept*, *Reject*, *Counter*) with the deadline. Filters
by kind; unread and needs-action states; decisions stay pinned until answered or expired.
Opening an item shows its detail in the right pane (Wide) or a full view (Compact), with links to
everything it names. Items are never deleted, only archived.

### 6.5 Squad

The club's players as a table (section 8.4), with saved column sets: *Overview* (role, age,
overall, condition, status, contract), *Skills*, *Physical*, *Contract*, *Stats this season*.
Status badges (section 7.7) in a fixed column. Selecting a player opens the profile in the right
pane. A *Lineup* view shows the six on a court diagram with the bench, the libero choice and the
first server, editable by drag (mouse, touch) or pick-and-place (controller: select a player,
then select a spot). Refusals (an injured or suspended player) show their reason on the spot.

**Player profile.** Header: name, nationality, age, role, height, handedness, status badges.
Then tabs: *Ratings* (grouped bars, with scouted values as ranges, section 9.4), *Condition*
(brittleness, niggles, load, injuries history), *Training*, *Contract*, *Career*, *Stats*.
Comparison: pick a second player to overlay.

### 6.6 Tactics

Systems, formations and standing orders. The editor shows a court diagram per rotation with the
positions as draggable markers and the rule checks inline (overlap faults named with the rule
number, screening warnings), and a list of settings with plain-language explanations. Opponent
plans (G4.3) are a list of opponents with the system kept for each. Every change is a command;
the editor validates as the manager edits and never saves an illegal formation.

### 6.7 Training

Decision 84: the aim is easy distribution of time. One screen with the club plan as a single
stacked bar (athletic, the five skills, team), adjusted by dragging the dividers or with
steppers, the assistant's default marked, and the expected effect in words ("Serve: faster
growth; Block: slower"). Player overrides as a list below. Neglect warnings when an area falls
below the neglect line (decision 93). No training scene; results show in the player profiles.

### 6.8 Transfers

Search (filters with the fog of war respected), shortlists, the club's own players for sale or
loan, and active negotiations. A player row shows what the club knows: scouted or not, how
recently, and the estimate. Bids and loans are forms with the budget effect shown live (wage
room after, balance after), and the validation reason inline.

### 6.9 Competitions

Browse by nation and competition: tables (with promotion and relegation lines drawn), fixtures
and results by round, brackets (G6.1), the world ranking and club coefficients, and box scores
where the club has them (decision 71). The human club is always highlighted with its own
colours and a *You* marker (section 7.2), not only colour.

### 6.10 Club

Finances as a ledger (E3): this season's income and costs by reason with a bar per line, the
balance over time as a line chart, the budget and wage room. Stadium, sponsor and its clause
(met or not, with the reason), the board's goal and confidence. Later: staff and the budget split.

### 6.11 Match day

A full-screen mode, not a tab: entering it hides the office (rail and top bar), and leaving it
returns to Home. Four states share one frame.

```
┌───────────────────────────── scorebug ─────────────────────────────┐
│ [VAT1] 13  ● serve      SET 1   sets 0–0     16 [VAT2]   TO ▮▮  SUB 6 │
├──────────────────────────────────────────────────┬──────────────────┤
│                                                  │ DECISION RAIL    │
│                 the court (2D now, 3D later)     │ Timeout          │
│                                                  │ Substitution     │
│                                                  │ Tactics          │
│                                                  │ Lineup (set brk) │
│                                                  │ Stats            │
├──────────────────────────────────────────────────┴──────────────────┤
│ ticker: Barahona tips over the block — point Vatican VC 2           │
│ ◂ replay   ▮▮ pause   ▸ next rally   speed 1× 2× 4×   auto ○   [Finish] │
└──────────────────────────────────────────────────────────────────────┘
```

- **Pre-match.** The opponent report (what the club has scouted), both sixes, the plan for this
  opponent, and *Start the match*.
- **Live.** While a rally plays, the court and the scorebug are the screen: the decision rail
  dims and its controls are disabled (decision 10: control is between rallies). Between rallies
  the rail lights up and takes focus; *Next rally* is the primary action. Calls queued for the
  next rally show as chips on the rail ("Timeout called") and can be withdrawn until the rally
  starts. In multiplayer the decision clock (section 8.9) sits on the rail.
- **Set break.** The set's summary (score progression, key stats) and the next set's six
  (R6.2) on a court diagram; *Start set 2* is the primary action. Auto pauses here.
- **Full time.** The result, the box score with its set filter, and *what it means*: the table
  after the match, injuries and niggles, money (gate takings), and the board's view. *Back to
  the club* is the primary action.

**The score has one source.** The scorebug, the ticker and the court show the state of the
moment being played back, never the sim's state ahead of it, so the screen never shows a point
before the manager has seen it (the rule N4 already follows).

**The broadcast court** (decision 97). On the live screen the 2D court is drawn from a broadcast
camera high behind one end line, not from above: the floor plane is projected with a fixed
pinhole camera, so the court, the free zone, the lines, the players' floor marks and the ball's
flight all share one perspective, and the net is drawn standing at its rule height for the
save's gender. Players are a floor mark (an ellipse with a soft shadow), a column in the team's
colour and a numbered disc at head height; blockers in the air are drawn at their jump height,
above the tape. The camera is fixed (no cuts) until the 3D replay (R4, R5) replaces the drawing,
with one exception: while the Tactics panel is open the court turns to an overhead view, our side
at the bottom (decision 113, M17; docs/strategy-controls.md §5).
Diagrams for lineups, formations and tactics stay top-down (section 8.10).

**The broadcast package** (section 8.14) dresses the match: an intro before the first serve,
point graphics between rallies, set-point and match-point tags, a momentum chart, timeout
cards, a stinger into and out of replays, and sequenced set-break and full-time screens. None of
it covers the court while a rally plays (pillar 4).

**Speed and replay.** Speeds 1×, 2×, 4× and *skip to next decision*; *replay last rally* at any
time between rallies; *Finish* lets the assistant play the rest (with a confirmation that says
so). The seek bar belongs to the replay viewer (R8–R16), not the live screen.

**Compact.** Landscape only (a rotate prompt in portrait). The scorebug shrinks to one line;
the decision rail becomes a bottom sheet that rises between rallies; the ticker is one line
above it.

The live layout's default (broadcast view alone, or with a small coach's-view inset) is an open
question (docs/replay-viewer.md §8); this frame works for both: the inset sits in the court's
top-right corner and can be toggled.

### 6.12 One-off and tournament

The same match-day frame, entered from the title with a team picker (two teams, chosen or
random, with their evaluations side by side) and, for tournaments, a format picker and the
bracket as the hub between matches.

### 6.13 Multiplayer

- **Connect and account.** Server address (with recent servers), log in or register; the
  connection state is always visible in the top bar from here on (connected, reconnecting,
  offline), with the latency.
- **Lobby.** Rooms to join, *Create a match* (decision clock, format, private or public),
  *Ranked* (rating with its uncertainty shown as a range, the queue state), and lobby chat.
  Chat uses preset phrases by default (decision: no free text on public servers unless the admin
  enables it); every message has *mute*, *block* and *report* in its context menu.
- **Room.** The room code large, with *Copy*; both seats with their ready state; the host's
  settings read-only for the guest. *Ready* is the primary action.
- **Match.** The match-day frame with the decision clock on the rail, the opponent's ready
  state, coach shouts (N5) as a phrase wheel on the context button, and a banner when the
  opponent disconnects ("Their assistant is coaching until they return").
- **Result.** As full time, plus the rating change for ranked matches.

### 6.14 Moments

The events a manager will remember get a full-screen moment instead of only an inbox row
(pillar 6): a signing, an award (player of the month, of the season), a trophy, promotion or
relegation, the season review, a new job, and the sack.

- A moment is a sequence of two to four beats: the slant wipe in the club's colour (section
  7.9), the headline in Display XL ("Player of the month"), the people involved as hero
  portraits (a signing: the player in the new kit beside the crest), then the numbers that
  explain it, counting up. A stinger plays over it (section 7.10).
- Moments never open on their own (section 9.6): they come in the time loop. When the manager
  presses the primary action and a moment is due, the moment plays first, then time moves. Any
  input skips to the last beat; Back or the primary action closes it.
- Every moment leaves its inbox item, with a *See the moment* action that replays it.
- Under reduced motion each beat is a cross-fade and the numbers appear at their final values.
- Moments use the portrait studio's neutral pose until expression renders exist (section 7.13,
  section 14 Q9).

## 7. Visual language

### 7.1 Direction

**Night court** (decision 97): an arena at night, lit by the club. Ink-blue darks, not neutral
greys; the club's colours are the light source (the rim light on portraits, glows behind key
art, the header band, the highlighted row); amber is kept for the one thing to press. A
condensed display face in capitals, slanted for headlines, carries the sport's energy; Inter
carries reading and data. The net's diamond mesh is the signature texture and a slant of about
15° the signature shape.

Two registers on one system. The **office** is calm: plain surfaces for reading and tables,
generous spacing, data in tabular figures, with the identity layer (section 7.11) on its
headers, hero cards and portraits. The **match** is loud: the broadcast package (section 8.14),
team colours in bold blocks, motion on every score change. Both share tokens; the broadcast layer
only adds to them.

The default theme is dark (long sessions, a court that reads well against it); a light theme is
supported by the token system from the start and shipped when it has been reviewed.

### 7.2 Colour tokens

All colour comes from named tokens. Components reference tokens, never literal colours.
Values below are the dark theme. The surfaces, lines and text were re-tinted from neutral greys to
ink blue on 2026-12-17 (decision 97); `ThemeTokens.gd` follows them since U10.

| Token | Value | Use |
| - | - | - |
| `surface.sunken` | #070C16 | The rail, the bottom bar, the match's transport bar |
| `surface.0` | #0B1220 | Window background |
| `surface.1` | #111A2C | Panels, cards |
| `surface.2` | #18243A | Raised: menus, sheets, focused rows, the decision rail's actions |
| `surface.3` | #22304A | Inputs, hover |
| `line` | #24324A | Dividers, table rules |
| `text.primary` | #EEF2F7 | Body and headings |
| `text.secondary` | #A9B4C4 | Labels, metadata |
| `text.disabled` | #6E7A8E | Disabled (with a reason nearby) |
| `accent` | #F2B544 | The primary action, selection, the wordmark's slash |
| `accent.text` | #1A1300 | Text on the accent |
| `positive` | #3FB97A | Good: won, met, legal, fit |
| `negative` | #E5534B | Bad: lost, refused, injured |
| `caution` | #E0A23B | Attention: niggle, warning, deadline |
| `info` | #4F9CF0 | Neutral highlights, links |
| `estimate` | #9C8CF2 | Scouted estimates (with the estimate mark); #B3A7F5 for estimate text in the display face on `surface.1` |
| `focus` | #FFFFFF | The focus ring (with a dark outer ring) |

**Club tokens** are set at runtime from the club's data, not from the theme: `club.primary`,
`club.secondary`, `club.deep` (the primary darkened to about 15 % lightness, the dark end of
every club gradient) and `club.glow` (the primary lightened to at least 3:1 against `surface.0`,
for rim light, glows, edges and the *You* tag). The human's club sets them for the office; on
match day each side has its own set.

Rules:
- **The accent is for action**: the primary action and selection, plus the game's own mark
  (the wordmark's slash, section 7.11). Nothing else uses it, the human's club included
  (decision 97 changed this; the club is marked by its own colours and a *You* tag).
- Semantic colours always pair with an icon or word (principle 5).
- **Team colours** belong to clubs and nations (U7: a primary and a secondary colour per club,
  generated where none is given). They carry identity: the header band, hero cards and posters,
  crests, kits, portrait backgrounds and rim light, the court markers, the scorebug and match
  graphics, and the human's row in tables. They are never semantic colours. Where two teams'
  colours are too close (CIEDE2000 under 20), the away team uses its secondary colour.
- **Gradients** are for identity surfaces only (section 7.4): a club gradient runs from
  `club.deep` to `club.primary` at 100–120°. No gradient behind tables or body text.
- Every text and icon pair meets contrast rules (section 10.1); the token values above are chosen
  to pass on their intended surfaces and are checked by the theme test. Text over a gradient or
  over art is checked against both ends of what lies behind it.

### 7.3 Typography

Two faces: **Saira Condensed** for display, in capitals, and **Inter** for reading and data
(decision 97; Saira replaces Barlow Condensed in U10). Saira ships as one variable family with
weight and width axes and matching italics; "Saira Condensed" here means its width 75, set with
a `FontVariation`, so the italic of Display XL comes from the same family.

| Role | Face | Size / line (base px) | Use |
| - | - | - | - |
| Display XL | Saira Condensed ExtraBold Italic, capitals | 48–124 / 0.9 × size | The wordmark, title-screen and moment headlines, names in point graphics, *VS* on posters |
| Display | Saira Condensed Bold, capitals | 40 / 44 | Scorebug points, big numbers on cards and in the money line, the full-time result |
| Title | Saira Condensed Bold, capitals | 28 / 32 (38 / 40 in the club band) | Screen titles, the club's name in the top bar, card hero titles, the primary button's label |
| Section label | Saira Condensed SemiBold, capitals, +12 % letter spacing | 16 / 20 | Card and section labels (*Needs you*, *Key matchup*), tags (*Today*, *Kill*, *Set point*) |
| Heading | Inter SemiBold | 18 / 24 | Headings inside cards, list item titles |
| Body | Inter Regular | 15 / 22 | Text, table cells |
| Label | Inter Medium | 13 / 18 | Field labels, table headers, badges |
| Caption | Inter Regular | 12 / 16 | Metadata, timestamps (minimum size anywhere) |
| Numeric | Inter with tabular figures | as its role | Every column of numbers |

- Saira and Inter are under the SIL Open Font License, with their licences beside the files in
  `ui/fonts/`. Saira covers Latin (with Latin Extended and Vietnamese); the display roles fall
  back to Noto Sans at a condensed width for Greek and Cyrillic, and to the Noto families of
  section 10.2 for other scripts. Capitals and italics apply only to scripts that have them.
- **Capitals come from the label, not the string**: the display roles set the label's
  uppercase property, so translations stay in sentence case in the strings table. Inter is
  never set in capitals, except table headers' short labels, which get extra letter spacing.
- **Italic only in Display XL.** The slant of the italic echoes the slant motif (section 7.4);
  nothing else is italic.
- Minimum text size is 12 base px, and body text is never smaller than 15.
- Big single numbers (a score, a rating on a card, the balance) use Saira's figures; columns of
  numbers use Inter's tabular figures.
- Numbers align right in tables, use tabular figures, and carry units in the header, not in
  each cell.

### 7.4 Spacing and shape

- A 4 px grid. Spacing tokens: `space.1` 4, `space.2` 8, `space.3` 12, `space.4` 16,
  `space.5` 24, `space.6` 32, `space.7` 48.
- Panels have 16 padding (12 on Compact); groups within a panel are 24 apart; related items 8.
- Corner radius: 6 for controls, 10 for cards and sheets, full for badges and chips. The court,
  the scorebug and anything cut on the slant are square-cornered (broadcast).
- **The slant** (decision 97): edges cut at about 15° from vertical. Small parts cut one or both
  ends: tags, the primary button, the set-point tag, the corner of a mode tile. Large parts split
  or end on it: the next-match poster's split, the point graphic's panel, banners, the wipe
  (section 7.9). The wordmark's slash is the same angle. Built with `StyleBoxFlat`'s skew or a
  polygon clip (section 11.1), never with images.
- **Elevation**: ordinary panels and cards step up through the surfaces, with no shadow. Menus and
  sheets get one soft shadow. Identity surfaces that sit over art or the court (the Continue
  tile, posters, point graphics, moment cards, the scorebug) get one large soft shadow, about
  24 px down and 60 px blur at 45 % black.
- **Identity surfaces** are the only places for gradients, texture and light: the club band,
  hero cards and posters, portraits' backgrounds, the title screen, moments and match graphics.
  Tables, forms, lists and body text sit on plain surfaces.
- **The mesh**: the net's diamond mesh as two sets of 1 px lines at ±45°, white at 5–7 %
  opacity, 18–22 px apart, usually masked to fade out across the surface. On identity surfaces
  only, never under text smaller than the Title role.
- **Light**: radial glows in `club.glow` at 15–30 % opacity behind portraits and key art, and
  soft beams of warm white at 10 % on the title and match backgrounds, so the arena reads as lit
  from above.

### 7.5 Iconography

One icon set, outlined, 1.5 px stroke at 20 px: Lucide (ISC; Phosphor, MIT, was the alternative), imported as SVG
at 16, 20 and 24. Icons never stand alone except in the navigation rail's collapsed state and
the scorebug, and always have an accessible name and a tooltip. Volleyball-specific icons
(rotation, libero, timeout, serve) are drawn to the same grid and stroke.

### 7.6 States

Every interactive component defines: default, hover, pressed, focused, selected, disabled (with a
reason), and loading. The **focus ring** is 2 px `focus` with a 1 px dark outer ring, offset 2 px,
visible on every surface, and shown whenever the last input was a keyboard or controller.

### 7.7 Status badges

One badge system for player status, used everywhere a player appears. Each badge is an icon, a
colour and a word in its tooltip and in screen-reader output; in tables the icon alone, in
profiles icon and word.

| Status | Icon | Colour | Example tooltip |
| - | - | - | - |
| Injured | ✚ (medical cross) | negative | Injured (bruised hand) until Tue 6 Oct |
| Niggle | ◐ | caution | Niggle until Sat 10 Oct: −6 % jump, −5 % speed |
| Suspended | ⊘ | negative | Suspended for the league's next match |
| National duty | ✈ | info | With Italy until 30 Sep |
| On loan | ⇄ | info | On loan from Modena until 30 Jun |
| Transfer listed | $ | text.secondary | Listed for $120k |
| New signing | ★ | info | Joined 1 Sep |

Today's ad hoc marks (✚, ◐, ⊘, ✈) become this component.

### 7.8 Data visualisation

- Ratings: horizontal bars on a 0–100 track, grouped by area; the value as a number beside the
  bar. Scouted values: a range band in `estimate` with the midpoint marked and the estimate mark
  (≈) on the number. Unknown: an empty track with "Not scouted".
- Trends: sparklines for form and condition; line charts for balance and rating over time.
- Comparisons: two players' bars overlaid, the second as an outline.
- **Volleyball's own charts** (decision 97), drawn on the court where they are about the court:
  - *Point by point*: one bar per rally in a set, up in the side's colour for its points and
    down for the other's, about a centre line; runs read as blocks of one colour. On the
    decision rail, at set breaks and at full time.
  - *Attack and serve maps*: landing points on a top-down court, by zone (1 to 6), coloured by
    outcome (kill, in play, error, with a shape per outcome), filterable by player and set.
  - *Rotation by rotation*: side-out and break-point percentages for each of the six rotations,
    as paired bars.
  - *Matchup numbers*: two or three paired figures either side of a label, the opponent's as
    estimates when they are scouted.
- Every chart has a text equivalent (its values in a tooltip or table) and follows the dataviz
  rules: no 3D, no pie charts for more than three parts, labelled axes, one highlighted series.

### 7.9 Motion

- Durations: 100 ms for hover and press, 200 ms for panels and sheets, 300 ms for screen
  changes; ease-out entering, ease-in leaving.
- **The motion language** (decision 97), for the broadcast layer, moments and the title:
  - *The wipe*: a band in the club's colours sweeps across on the slant (section 7.4) in about
    350 ms, carrying the wordmark's slash; it covers the change underneath and leaves the way it
    came. Used entering and leaving match day, into and out of replays, before a moment, and
    between a set's end and the set break.
  - *Staggered entrances*: items of a group (cards on Home, a starting six, a moment's numbers)
    enter 40 ms apart, rising 12 px with a fade.
  - *Count-ups*: results, money and stats in moments and at full time count up over 600 ms,
    easing out, and land on the exact value.
  - *Score change*: the scorebug's points pulse for 400 ms on the side that scored (as U4
    built), flashing in that side's `club.glow` rather than the accent (U10); banners and tags
    slide in on the slant.
  - *Ambient motion*: slow light drift and a parallax of under 10 px, on loops of 6 to 12 s, on
    the title screen, in moments and behind the match's idle frames. Never on office screens and
    never behind text being read; paused while the window is out of focus.
- Nothing moves while the manager reads: office screens are still once they have entered.
- **Reduced motion** (setting, and the system's preference where the platform reports it)
  replaces movement with fades: the wipe becomes a 150 ms cross-fade, entrances appear at once,
  count-ups show the final number, pulses and ambient motion stop.

### 7.10 Sound

Sound is part of the identity (decision 97), in three layers, each with its own volume:

- **Music**: a title and office theme, looping, low in the mix, ducked under moments and match
  day, and silent while the window is out of focus.
- **UI sounds**: one designed family (the same instrument and texture throughout), each short
  (under 200 ms) and quiet: a tick for focus moves (controller only), confirm, back, refusal, a
  notification for decisions, and the primary action's "time moves" sound. Stingers for the
  wipe, set won, match won and each moment.
- **Match atmosphere**: a crowd that follows the rally, swelling with the rally's length and on
  set and match points, reacting to blocks, digs and aces, louder for the home side; the
  whistle, ball contacts and the floor. The crowd is quieter in small venues (the stadium's
  capacity and attendance).

Every sound has a visual equivalent. Sources must be licensed for a GPL-3 game (CC0 or CC BY,
credited), or made for it; where they come from is section 14 Q8.

### 7.11 Identity

The layer that makes the game look like itself and like the club (decision 97, principle 11).

- **The wordmark**: *Free* in Saira SemiBold capitals with wide letter spacing, after the slash,
  over *Volleyball* in Display XL. **The slash** is amber, at the slant's angle, and is the
  game's mark wherever the full wordmark doesn't fit (the rail's top: the slash and *FV*). Set
  in the font, never as an image (section 10.2).
- **The club is the light**: in the office the human's club sets the club tokens (section 7.2)
  and so tints the top bar's band, the hero cards, portrait backgrounds and the highlighted rows.
  On match day each side lights its own half of the screen: its half of the next-match poster,
  its scorebug block, its point graphics.
- **The style frames** (the visual target, see the head of this guide) show:
  - *Title*: key art of three athletes lit in the club's colour in front of the mesh, the
    wordmark, the Continue tile and four mode tiles (section 6.1).
  - *Home*: the club band, the next-match poster split on the slant with portraits and crests,
    *Needs you*, *Key matchup*, the league snippet, the squad strip of avatars, and the inbox
    with a moment card (section 6.3).
  - *A live point*: the broadcast court with the line shot's flight and landing, the scorebug
    with the set-point tag, the point graphic with the hitter's hero portrait and stats, the
    decision rail lit between rallies with the point-by-point chart, and the transport bar with
    *Next rally* (sections 6.11, 8.14).
  - *Portrait system*: the pipeline, the four crops and the rules (section 7.13).
- **What the identity layer may not do**: lower contrast below section 10.1, sit behind tables or
  body text, move while the manager reads, carry meaning by colour alone, or show a real person
  or a real club's crest.

### 7.12 Imagery

Pictures come from the game's own data and renderer; there are no photographs.

- **Portraits** of every athlete, from one studio (section 7.13).
- **Crests** are generated for every club (U7): a shape (shield, roundel, hexagon, diamond,
  badge), a division (chevron, pale, stripes, bend, chief, ring), two or three of the club's
  colours, an emblem from a small drawn set (ball, tower, star, wave, peak, bolt and more), and a
  light edge so the crest holds on dark surfaces. The recipe is club data saved with the world
  (the sim never reads it); the drawing is vector, so a crest is sharp from 16 to 160 px. Crests
  are never copied from real clubs.
- **Kits**: a home and an away kit per club (U7): base colour, a second colour on raglan
  shoulder panels, trim, and the number's colour; the libero's kit contrasts with both, as the
  rules require. The same kit dresses the 3D athlete, the portrait and the court markers.
- **Flags**: nation flags from one openly licensed vector set, drawn as small rectangles with a
  hairline edge, beside names where nationality matters (player cards, profiles, national
  teams).
- **Key art**: the title screen and moments use athletes rendered by the portrait studio's
  key-art camera (section 7.13), never stock images.

### 7.13 Portraits

Every athlete's portrait is the athlete's own model rendered in one fixed studio (decision 98),
so the whole world looks like one photo shoot and a portrait always matches the body on court.

**Pipeline**

1. **Appearance**: the athlete's appearance numbers: the MakeHuman targets kept as blend shapes
   (build, shoulders, neck, jaw, chin, face and the rest G7 settles), skin, hair style and
   colour. The world generator writes them for every athlete; the player editor (G7) changes
   them. Saved data the sim never reads (docs/athlete-models.md).
2. **Base athlete**: the one MPFB base with those targets as Godot blend shapes (decision 77),
   in the club's kit with its number; kit and hair carry the same shapes.
3. **Studio**: a `SubViewport` scene with its own world: a long-lens camera, front on, framed on
   the head bone so the eyes sit 40 % down a 4:5 frame whatever the athlete's height; a key
   light high on the left, a soft fill from the right, and a rim light behind on the right in the
   club's `club.glow`; a neutral pose and expression; a transparent background.
4. **Render and cache**: one image of 1024×1280 with alpha, saved to `user://portraits/` keyed
   by a hash of the appearance numbers, kit and club colours, with the head's box in the frame
   saved beside it. Re-rendered only when one of those changes (a transfer, a new season's
   kits, an edit), never during a match.
5. **Crops**: four cuts from the one image, placed by the head's box, so every crop centres the
   face the same way:

| Crop | Shape | Sizes (base px) | Used for |
| - | - | - | - |
| Hero cutout | 4:5, transparent | 240 to 950 tall | Title key art, point graphics, moments, posters, the matchup card |
| Card | 4:5 on the club gradient with the mesh | 250 × 330 (player card) | The player card (section 8.11): squad, transfers, the substitution rail |
| Avatar | Circle, face | 112, 64, 56, 40 | Tables, the inbox, Home's squad strip, lineups, *Needs you* |
| Chip | Circle, face, ringed in the kit's colour | 24 to 32 | Court markers, lists, the ticker, substitution graphics |

**Rules**

- **Frame from the head bone**, not the model's height.
- **Only the rim light changes** with the club (the away colour in away kit); the key and fill
  never change.
- **Never bake the background**: the UI paints the club's gradient or surface behind the
  cutout, so a crop can sit on any surface.
- **Every athlete has a face**, generated or edited. Portraits render on first view, a few per
  frame in the background, and the human's squad and the next opponent's six render when a
  career loads. How many a second, and the memory kept, are budgets to set in U11.
- **A fallback, never a blank**: while a render is pending, a silhouette in the kit's colours
  with the athlete's number.
- **Moments get their own pose** once animation exists (decision 87): celebration and focus
  renders for moments and point graphics, from the same studio. Until then, the neutral render
  (section 14 Q9).
- **No real people**: appearance is generated or chosen in the editor, never matched to a real
  player.
- **Key art** uses a second camera in the same studio: three athletes in a group, the centre one
  forward, with the same lights.
- Portraits are not hidden information: appearance is public, so fog of war (section 9.4) never
  hides a face.

## 8. Components

The component library lives in `presentation/ui/` (section 11). Each component below lists its
variants and rules; anything not listed is built from these.

### 8.1 Buttons

- **Primary**: accent fill, one per screen (principle 1). **Secondary**: outline. **Quiet**: text
  only, for low-emphasis actions. **Danger**: negative outline, for irreversible actions, always
  followed by a confirmation.
- Height 36 (44 on touch), horizontal padding 16; label is a verb phrase in sentence case.
- Disabled buttons keep their label and show why on hover, focus or long-press.
- An icon button has a tooltip and an accessible name.

### 8.2 Tabs and segmented controls

Tabs switch views within a destination (Squad: *Players*, *Lineup*, *Profile*); segmented
controls switch a mode within a view (column sets, speeds). Neither is used for top-level
navigation (that is the rail). LB/RB and swipes move between tabs.

### 8.3 Cards and panels

A card groups one subject (the next match, a player) with a heading, content and at most two
actions. Cards on a screen share a width grid; nothing inside a card scrolls sideways.

### 8.4 Data table

The workhorse. Rules:
- Sticky header; sortable by any column (click, or Confirm on a focused header); the sort shown
  with an arrow and announced.
- Column sets (saved per table) and a column chooser; widths remembered.
- First column (usually the name) frozen when the table scrolls sideways.
- Row height 32 (40 on Deck, 48 on touch); zebra striping off, row dividers on; the focused row
  on `surface.2` with an accent edge; the human's club's row tinted with `club.primary` at low
  opacity, with a `club.glow` edge and a *You* tag (section 7.2).
- Numbers right-aligned with tabular figures; text left; badges in a fixed narrow column.
- Selecting a row shows its detail in the right pane (Wide) or opens it (Compact).
- Virtualised beyond 200 rows (only visible rows are built).
- Empty state: a sentence saying why and what to do ("No free agents match these filters.
  Clear filters").
- Compact: either a list of cards with the three most important fields, or a sideways scroll
  with the first column frozen; each table states which.

### 8.5 Forms and inputs

Labels above fields; help text below; validation inline as the manager types, using the sim's
own reasons; money and dates through the formatter (section 10.2). Steppers for small integer
ranges, sliders only with a visible value and steppers beside them (sliders alone are poor on a
controller). Text entry opens the platform's on-screen keyboard on Deck and phones.

### 8.6 Dialogs and sheets

- **Confirmation dialog**: for irreversible or costly actions only (principle 8). Title states
  the action, body states the cost, buttons are the action's verb and *Cancel*; the safe choice
  has initial focus.
- **Sheet**: secondary content over the current view (a player profile, a filter panel). Side
  sheet on Wide and Expanded, bottom sheet on Compact and Medium.
- Back or Escape closes the top layer; focus returns to what opened it.

### 8.7 Toasts and the status line

Toasts confirm actions that leave no other trace ("Lineup saved"), for 4 s, never with an
action that must be taken. The status line in the bottom bar says what the next primary action
will do and what is pending. Errors are never toasts: they stay inline until resolved.

### 8.8 Scorebug and ticker

The scorebug: team codes and colour blocks, points in the display face, the serving team's
marker, sets, set number, timeouts and substitutions left as pips. The ticker: one line per
event in plain words ("Barahona tips over the block — point Vatican VC 2"), from the match log
(R2c), never with coordinates or enum names.

Its look (decision 97, the style frames' live point): two rows on `surface.sunken` at 90 %
opacity with one large soft shadow, top left of the court. Each row: the team's colour block
(8 px), its crest (30 px), its code in the Title role, the serve marker (a small ball) on the
serving side, timeout pips, a sets box, and a points box in the Display role; the serving side's
points box is light (`text.primary` fill, dark figures), the other's plain. A cell to the right
holds *Set* and the set number. Under the scorebug sit its tags: *Set point* or *Match point* in
the leading side's colour, cut on the slant, then the rally and the run ("Rally: 9 contacts ·
11.4 s · run 4–0"). The ticker sits in the transport bar, after a 4 px bar in the colour of the
side that won the point.

### 8.9 Decision clock

A ring that empties with the seconds left in the number at its centre; `caution` under 10 s,
`negative` under 5 s, with a tick sound and a pulse (or a number change only, under reduced
motion). It appears only in multiplayer and always on both seats.

### 8.10 Court diagram

The court as a component for lineups, formations and tactics: positions as markers with the
player's name and role, rotation numbers, the libero distinguished by shape (not only colour),
and overlap or screening problems drawn on the court with the rule named. Drag on mouse and
touch; pick-and-place on controller.

### 8.11 Player chip and card

The chip: the portrait chip (section 7.13), name, role abbreviation, number, status badges;
used in lists and on courts. The card: chip plus the four numbers the context needs (on the
substitution rail: overall, height, freshness, role fit). Legality on the card is a badge and a
word ("Can come on", "Can't: replaced by the libero"), not only a fill colour.

**The player card** is the game's signature object (decision 97): the card crop of the portrait
on the club's gradient and mesh, the overall rating large in the Display role top left with the
role under it, the crest and flag top right, and a dark fade at the foot holding the surname in
Display XL, the first name, age, height and handedness in Caption, and four ratings in the
Section label role. It is used in the squad's card view, transfers and the substitution rail
(where the four ratings become that context's four numbers). Scouted ratings on a card follow
section 9.4: a range or the estimate mark, never a plain number.

### 8.12 Empty, loading and error states

Every list and view defines all three. Loading longer than 300 ms shows a skeleton or progress;
longer than 2 s says what it is doing ("Generating 4,200 players…"). Errors say what happened
and what to do, never a stack trace.

### 8.13 Portraits and crests

- **`PlayerPortrait`**: one athlete's portrait in one crop (section 7.13: hero, card, avatar,
  chip) at a size, with an optional background (the club gradient, a plain surface or none) and
  an optional badge slot at the lower right for a status badge (section 7.7). States: pending
  (the kit-coloured silhouette with the number) and ready; it swaps without a layout change. Its
  accessible name is the athlete's name.
- **`ClubCrest`**: a club's crest drawn from its recipe at any size from 16 to 160 px, with an
  accessible name ("Valdora Volley crest") unless the club's name is beside it.

### 8.14 Broadcast graphics

The match's graphics package (decision 97). Each graphic is a component with its entrance and
exit (section 7.9), reads only the match log and box score at the moment being played back
(section 6.11's one source), shows only between rallies or in breaks, never over the court while
a rally plays (pillar 4), and puts the same words in the ticker, which is the live region.

- **Match intro**, before the first serve: the venue and competition, the two crests with *VS*,
  then each starting six revealed one by one in rotation order as player cards, then the first
  server. Any input skips to the end.
- **Point graphic**, between rallies after a kill, a block or an ace: a lower third with the player's
  hero portrait breaking out of its top edge, a panel in the side's gradient cut on the slant, a
  tag for how the point was won (*Kill*, *Ace*, *Block*, *Tip*), a line on how ("Line shot from
  zone 4 · past Carvalho's block · 68 km/h", the speed only where the timeline has the ball's
  flight), the name in Display XL, and three of the player's match numbers. Points won on the
  other side's error get only the tag and the ticker line. Shown for 3 s or until the manager
  acts, whichever is first.
- **Tags and banners**: *Set point* and *Match point* under the scorebug; a banner on the slant
  when a set or the match is won.
- **Momentum**: the point-by-point chart (section 7.8) on the decision rail, with the run and
  the rally length as chips.
- **Timeout card**: during either side's timeout, a card over the court with both sides'
  side-out and break-point percentages, attack efficiency and serve errors in the set, and the
  current run.
- **Substitution graphic**: the player going off and the player coming on as portrait chips
  with their numbers, on the side's colour, for 2 s.
- **Replay stinger**: the wipe (section 7.9) into and out of every replay.
- **Set break and full time**: sequenced: the score, then the set's or match's key numbers
  counting up, then the best player of the set or match with a hero portrait, then the view's
  content (sections 6.11, 6.14).
- No video-challenge graphic: the referee is always right (decision 26).

## 9. Interaction patterns

### 9.1 Commands and refusals

Every change the manager makes is a serialisable command validated by the sim (the multiplayer
seams). The UI's job:
- Validate as the manager edits, using the same validation the sim applies (as R6.1's panels
  do with the command queue's `validate()`), so the UI and the sim never disagree.
- Show a refusal inline, next to the control, in the sim's words; keep the manager's input so
  they can fix it.
- After sending, show the result: the change applied, a toast, or the queued chip (match calls).

### 9.2 Queued match calls

Calls made between rallies apply before the next rally. They appear as chips on the decision
rail ("Timeout", "Rossi for Balak") until applied, and can be withdrawn with Back or a click on
the chip until the rally starts.

### 9.3 Undo

Edits to lineups, plans, formations and filters can be undone (Ctrl+Z, or the Undo in the
toast) until the manager leaves the view or time advances. Actions with consequences in the
world (bids, releases, contract offers) cannot be undone, which is why they confirm.

### 9.4 Fog of war

- **Exact** (the club's own players, or "see everything" on): plain numbers.
- **Scouted**: a range or the estimate mark (≈), in `estimate`, with the scout's last look in the
  tooltip ("Scouted 12 Sep, 3 matches watched").
- **Unknown**: "Not scouted", with the action to scout if one exists.
- **Hidden** (the ageing rate, timeout effects, AI intentions, other managers' orders): never
  shown, never hinted, never present in tooltips, logs or exported data. The hidden-information
  markers in the sim (seam 5) are the source; a presentation test checks no view reads them.

### 9.5 Explanations

Every non-obvious number has a tooltip with what it means and, where it is derived, how
("Freshness: how much of his jump he has left in this match"). Terms get a one-line definition
the first time they appear in a session and then only on hover. A glossary is reachable from the
settings menu.

### 9.6 Notifications and interruptions

Decisions that need the manager (bids, loan requests, contract expiries, the board) go to the
inbox and the *needs you* list, and block the primary action only when they must be answered
before time moves (a bid expiring today). Nothing opens a dialog on its own except an
irreversible event the manager must see (sacked, the end of a career). Moments (section 6.14)
play only when the manager presses the primary action, before time moves.

### 9.7 Saving and resuming

Every screen restores exactly: the destination, tab, scroll position, selection and filters
survive a save and a restart. Leaving mid-match and returning resumes at the same rally
(mid-match saves exist, P1).

## 10. Accessibility and localisation

### 10.1 Accessibility targets

| Area | Target |
| - | - |
| Contrast | Text 4.5:1 (3:1 for 18 px and over); icons, focus rings and control borders 3:1 against their surface (WCAG 2.2 AA) |
| Colour vision | No information by colour alone; a colour-vision setting (protanopia, deuteranopia, tritanopia) that swaps semantic and team colours for distinguishable sets; every screen reviewed in a simulator for each |
| Size | UI scale 75–200 %, text size 90–150 %; layouts hold at the extremes (section 4.2) |
| Input | Every action reachable by keyboard alone, controller alone and touch alone; all bindings remappable; no simultaneous presses; holds (0.4 s) have a toggle alternative |
| Time | No timed input in single-player; multiplayer room hosts choose the decision clock (10 s to 120 s) |
| Motion | Reduced motion setting (section 7.9: no wipes, ambient motion, count-ups or pulses); no flashing above 3 Hz |
| Screen readers | Every control has an accessible name and role (Godot's accessibility support, where the platform has it); tables expose headers; the match ticker is a live region |
| Reading | Plain language; one idea per sentence in help text; no essential information only in a tooltip on touch |

### 10.2 Localisation

- **Strings.** Every player-facing string goes through `tr()` with a key; source strings in
  Australian English (the project's spelling). No string concatenation for sentences: whole
  sentences with placeholders, so translators can reorder words. Plurals through Godot's plural
  forms (`tr_n`).
- **Formats.** Numbers, money, dates, heights and weights through one formatter (`Fmt`), which
  follows the locale and the unit settings (cm or ft-in, kg or lb). Dates in the long form where
  space allows ("Sunday 25 October 2026"), short forms in tables.
- **Room to grow.** Layouts allow 35 % longer text (German, Finnish); labels wrap or truncate
  with a tooltip, never overlap; buttons grow with their labels.
- **Fonts.** Inter covers Latin, Greek and Cyrillic; Noto Sans CJK, Noto Sans Arabic and others
  are loaded as fallbacks when a locale needs them (and for player names from any nation). The
  display roles' fallbacks are in section 7.3. Their capitals come from the label's uppercase
  setting, so the pseudo-locale (U9) checks case-sensitive letters such as Turkish dotted and
  dotless i.
- **Right to left.** Layouts use Godot's layout direction so they mirror for Arabic and Hebrew.
  The court does not mirror: it is game space.
- **No text in images**, including the scorebug's graphics and icons.
- **Names.** Player names follow their nation's order and script where the data has it.

## 11. Building it in Godot

### 11.1 Theme from tokens

- One project theme, `res://ui/theme/game_theme.tres`, set as the project's default theme.
- It is generated, not hand-edited: `presentation/ui/ThemeTokens.gd` holds the tokens of
  section 7 (colours per theme, type roles, spacing, radii), and a tool
  (`tools/ui/build_theme.gd`) builds the `.tres` from them. Changing a token is a reviewable
  one-line diff.
- Variants are **theme type variations** (`ButtonPrimary`, `ButtonQuiet`, `ButtonDanger`,
  `LabelCaption`, `LabelNumeric`, `PanelCard`, `PanelSheet`, `TableHeader`), set with
  `theme_type_variation`, never with per-node overrides.
- **No `add_theme_*_override` in screens.** Only components in `presentation/ui/` may set
  overrides, and only from tokens. A test lists overrides outside `presentation/ui/` and fails
  on new ones (with an allowlist for today's, shrinking as screens move over), the same way the
  code-map test keeps the map honest.
- **The identity layer from the theme too** (U10): the display roles as `FontVariation`s of
  Saira (width 75; weight and italic per role, uppercase on the label); slanted tags and the
  primary button as `StyleBoxFlat` with `skew`; club gradients as `GradientTexture2D` in a
  `StyleBoxTexture` built from the club tokens at runtime; the mesh and arena light as one small
  canvas shader (`ui/shaders/identity.gdshader`, mesh pitch, opacity and fade as parameters)
  rather than tiled images. Components ask `UiKit` for these; screens never build them.

### 11.2 Components

- Components are classes in `presentation/ui/` (`UiButton`, `DataTable`, `StatusBadge`,
  `PlayerChip`, `CourtDiagram`, `Scorebug`, `DecisionClock`, `Sheet`, `ConfirmDialog`, `Toast`,
  `EmptyState`), each with a `##` doc line naming its section here.
- Screens compose components; they hold no styling and no sim logic. They read views of the sim
  and send commands, as today.
- A component is built in code or as a `.tscn` with a script, whichever is clearer; either way
  its states (section 7.6) are all reachable from a test.
- Layout classes (section 4.3) come from one place (`UiLayout.layout_class()`), with a signal
  when the class changes; screens switch layouts on it, not on raw sizes.
- Strings via `tr()`, formats via `Fmt`, icons via `Icons.icon("injured")`, glyphs via
  `InputGlyphs` (which tracks the last device).

### 11.3 The gallery

`tools/ui/gallery.gd` opens a screen with every component in every state, in both themes, at
each layout class. It is the review surface for component changes and the source of the
component screenshots in reviews. From U10 it also shows the identity components (the club band,
the poster, the player card, the point graphic) for two clubs with very different colours, so a
club's colours can't break contrast unseen.

### 11.4 Screenshots

Per AGENTS.md: take few. One per changed screen when its layout changes, at deviceScaleFactor 1;
the gallery only when components change; none for logic-only work. When a layout class matters
to the change, one shot at that class (the screenshot tools take `--size=1280x800` for Deck and
`--size=844x390` for phone landscape once the window is resizable).

### 11.5 Tests

- Theme: the token contrast pairs pass section 10.1 (computed, not eyeballed).
- No new per-node theme overrides outside `presentation/ui/`.
- No hidden-information fields read by presentation code (section 9.4).
- Every player-facing string goes through `tr()` (a check for bare string literals passed to
  `text =` in `presentation/`, with an allowlist).
- Focus: on each screen, every interactive control is reachable by focus navigation from the
  screen's initial focus, and no control traps focus.
- Layout: each screen builds without overlap at the four layout classes (control rects inside
  their parents, no two siblings overlapping).

### 11.6 Portraits, crests and appearance

- **Data, not drawing, in the world.** A club's crest recipe and kits, and an athlete's
  appearance numbers, are data the world generator writes and the save keeps; the sim never
  reads them (the same rule as docs/athlete-models.md). Drawing lives in `presentation/`.
- **`PortraitStudio`**: a scene with a `SubViewport` (`transparent_bg` on, its own `World3D`,
  updated once per request), the base athlete, the camera and the three lights. It renders one
  athlete at a time, reads the image back with `get_texture().get_image()`, and saves it with the
  head's box beside it.
- **`Portraits`**: the cache and the queue. Components ask for an athlete's crop; it answers at
  once from memory or disk, or queues a render and emits a signal when it is ready. A few renders
  a frame at most, so the office never stutters; the budgets are U11's.
- **`ClubCrest`** draws the recipe with polygons and the emblem set's vector shapes, at the size
  asked, with no images.
- The gallery shows every crop, the pending state and a dozen generated crests.

## 12. Review checklist

Before landing a screen or a change to one:

- [ ] Built from the theme and components; no new per-node style overrides.
- [ ] One primary action, labelled with what it does, in the standard place.
- [ ] Every refusal explained inline; no silent failure.
- [ ] Estimates, exact values, unknowns and hidden values handled per section 9.4.
- [ ] Works in greyscale; badges have icons and words.
- [ ] Reachable and usable by keyboard alone, controller alone and touch alone; focus visible and
      restored on return.
- [ ] Holds at Compact, Medium, Expanded and Wide, at 75 % and 200 % UI scale, with 35 % longer
      text.
- [ ] All strings through `tr()`; numbers, money and dates through `Fmt`.
- [ ] Empty, loading and error states defined.
- [ ] No debug text (coordinates, IDs, enums) in player views.
- [ ] Looks like the style frames: the club's colours, crest and faces wherever the screen is
      about them; display type for titles, labels and big numbers; the slant, mesh and light on
      identity surfaces only (sections 7.4, 7.11).
- [ ] The identity layer costs nothing in legibility: tables and body text on plain surfaces,
      text over gradients and art checked at both ends, and still right with a club whose
      colours are pale and one whose colours are dark.
- [ ] Motion follows section 7.9: signature transitions only where it lists them, nothing
      moving while the manager reads, and the reduced-motion version checked.
- [ ] Every portrait and crest has its pending or fallback state; no blank faces.
- [ ] One screenshot per changed screen, checked.

## 13. Where we are now, and the path to the guide

### 13.1 Audit (2026-12-15)

What works: the office's information is right and plain-worded; the live screen's panels
validate with the sim's own checks and explain refusals; the inbox uses full sentences with
dates; the 2D court reads clearly.

Gaps, most important first:

1. **Fixed 1920×1080 window** (`viewport` stretch, not resizable): blocks Steam Deck, phones,
   ultrawide and UI scaling. Every other platform target depends on fixing this first.
2. **No theme or components.** About 120 per-node style overrides in `presentation/`; the only
   font is Roboto; two stray theme resources (`new_theme.tres`, `Scenes/MatchScene/gridTheme.tres`)
   belong to legacy scenes.
3. **Match day is a tab inside the office.** The live view carries the office's money and board
   header and tab strip above the court; it should be a full-screen mode (section 6.11).
   *Done (U4).*
4. **Two scores on the live screen** that can disagree (14–16 in the header against 13–16
   above the court): the header shows the sim's state ahead of playback. One source only.
   *Done (U4).*
5. **Debug text in player views**: the live screen's event line shows ball coordinates and enum
   names; the transport controls (|< < > >|) are replay-viewer controls. *Done (U4): the
   event line and the match log are a developer overlay under "Show debug info".*
6. **Colour-only meaning**: substitution cards use brown, purple, green and red fills; court
   markers are blue against red with no shape difference; the libero is marked only by colour.
7. **Home doesn't answer "what next?"**: no next-match card, no *needs you* list; the club header
   is a paragraph of numbers; the inbox has no actions inline; large empty areas at 1080p.
8. **No controller or touch support**: no focus styling, no glyphs, mouse-sized targets.
9. **No localisation**: strings are literals; dates and money formatted ad hoc.
10. **No team colours** in the world data; the court hard-codes blue and red. *Done (U7): every
    club has colours, a crest and kits; the live court and scorebug use them.*

### 13.2 Plan

Proposed chunks, in order, each landing a usable improvement. IDs use a new **U** (UI) letter;
they are on the roadmap's board (Phase 8, UI) with section 14's suggested release placing,
which the user hasn't confirmed yet.

| ID | What | Done when |
| - | - | - |
| U0 | Resizable window, UI scale (no stretch) and text size settings, `UiLayout` classes | The office and the match run at 1280×800, 1920×1080, 2560×1080 and 844×390 without overlap (the layout test) |
| U1 | Tokens, generated theme, Inter and Barlow, icons, `Fmt`, `tr()` plumbing; the override and contrast tests | Every screen uses the theme; overrides outside `presentation/ui/` frozen at today's list |
| U2 | Core components (button variants, table, badge, chip, sheet, dialog, toast, empty states) and the gallery | The gallery shows every component in every state; Squad and Competitions use the table |
| U3 | Office shell: rail, top bar, bottom bar with the time loop (section 5.3), Home rebuilt (6.3), inbox actions (6.4) | Home answers "next match, what needs me, where we stand"; decisions answered from the inbox |
| U4 | Match day as a full-screen mode: scorebug, ticker from the match log, decision rail, set break, full time; one score source; debug text behind a setting | A match is played start to finish without the office visible; no coordinates in view |
| U5 | Controller and focus: focus ring, spatial navigation, glyphs, button roles, pick-and-place on courts | Every career task done with a controller alone (a scripted test drives focus) |
| U6 | Compact layouts and touch: bottom navigation, sheets, card lists, landscape match | A season's weekly tasks done at 390×844 and 844×390 by touch |
| U7 | Club identity in the world data: a primary and secondary colour, a crest recipe and home and away kits per club (section 7.12), generated where the data gives none; the club tokens (section 7.2) and `ClubCrest` (section 8.13); the court markers and scorebug in club colours | Every club has colours, a crest and kits; two clubs with close colours stay distinguishable; colour-vision modes swap them |
| U8 | Accessibility pass: colour-vision modes, reduced motion, remapping, screen-reader names | Section 10.1's targets checked on every screen |
| U9 | Localisation pass: string keys, a pseudo-locale (+35 % length, accents) for testing, RTL check | The pseudo-locale shows no overflow and no untranslated strings |
| U10 | The visual language of decision 97: re-tinted tokens, Saira for the display roles, the slant, gradients, mesh and light from the theme (section 11.1), the wordmark, the title screen (6.1), Home's look (6.3), the motion language's office parts (7.9) | Title and Home at 1920×1080 match the style frames side by side (placeholders for portraits until U11); the contrast test passes with a pale and a dark club |
| U11 | Portraits (section 7.13): `PortraitStudio`, `Portraits` (cache, queue, signal), `PlayerPortrait` and its four crops, the pending silhouette, the key-art camera; appearance numbers generated for every athlete | Every athlete shown in Squad, Home, the inbox and the match has a portrait from the one studio; a transfer re-renders with the new kit; the render rate and memory budgets are set and met |
| U12 | The broadcast package (section 8.14) and the broadcast court (6.11): intro, point graphics, tags and banners, momentum chart, timeout card, substitution graphic, replay stinger, sequenced set break and full time | A match shows every graphic at the right moment and never over a rally; reduced motion and the ticker carry the same information |
| U13 | Moments (section 6.14): the sequence, the time-loop hook, *See the moment* in the inbox, the first set (signing, award, trophy, promotion, season review, sacked) | Each moment plays once when time moves past its event, skips on any input, and replays from its inbox item |
| U14 | Sound (section 7.10): the music, the UI sound family and stingers, the match atmosphere, three volume settings | Every listed sound plays at its event, with its visual equivalent; the sources' licences are recorded beside the files |

U0 and U1 come first and are cheap; U3 and U4 are where players feel the difference. Training's
screen (A2), the player editor (G7) and the multiplayer client screens are built on U1–U2 when
their own chunks come. Of the identity work, U10 and U7 come first (they change every screen);
U11 needs G7's prototype (the base athlete with blend shapes); U12 needs U7, U10 and, for its
portraits, U11; U13 needs U10 and U11.

### 13.3 Identity review (2026-12-17)

A review of this guide and the screens against modern sports games found the usability rules
sound and the look missing: the guide described the office as an app, and nothing in it gave the
game an identity. Decisions 97 and 98 answer it; sections 7.1–7.4, 7.7–7.13, 6.1, 6.3, 6.11,
6.14, 8.8, 8.11, 8.13, 8.14 and 11.6 were written from it. The gaps it found:

1. **A generic palette and type**: the surfaces were neutral greys close to a common developer
   tool's dark theme, with Inter and Lucide alone; nothing said volleyball or this club. (U10)
2. **No imagery**: no portraits, crests, kits or key art; the title screen is a column of
   buttons over a flat background. (U7, U10, U11)
3. **Rules that held the look back**: no capitals outside the scorebug, no shadows, nothing
   that loops, and the accent doubling as the club's colour. (Sections 7.2–7.4, 7.9)
4. **Match day had a scorebug and a ticker but no broadcast package**, and a top-down court.
   (U12)
5. **Big events were inbox rows.** (U13)
6. **Sound was a few optional ticks.** (U14)

## 14. Open questions

1. **Placing the U chunks**: which of U0–U14 are needed for the first release? A suggestion: U0–U4
   needed (the PC experience), U5 needed if the first release targets Steam Deck, U6 needed only
   with a phone release, U7–U9 nice for the first release. For the identity work (U10–U14, and
   U7 with it), a suggestion: U7 and U10 needed, because the first impression is the title
   screen and Home; U11 as soon as G7's prototype holds; U12–U14 nice.
2. **Live layout default**: broadcast view alone, or with a coach's-view inset
   (docs/replay-viewer.md §8)? The frame in 6.11 supports both.
3. **Phone orientation**: portrait for the office and landscape for the match (proposed), or
   landscape throughout?
4. **Light theme**: at the first release, or later?
5. ~~**Typefaces**~~: answered by decision 97: Saira (condensed, in capitals) for display and
   Inter for reading and data.
6. **Team colours**: generated per club from the nation's colours with variation (proposed), or
   from data you supply? (U7 generates them as proposed; the nations' colours are drawn by id
   until flag colours are in the data, U7.3.) Crests and kits are generated the same way (proposed, section 7.12),
   unless the club data you supply (W3.1) brings them.
7. **Controller scope**: full controller support at the first release on PC as well as Deck, or
   Deck only?
8. **Music and sound sources**: commissioned, from CC0 and CC BY libraries, or a mix? And is
   music wanted at the first release, or the UI sounds and match atmosphere only?
9. **Portrait expressions**: celebration and focus renders need animation, which waits until
   just before the first release (decision 87). Are neutral portraits enough for moments and
   point graphics until then (proposed), or should a few static poses be made early?
