# Roles as bundles of behaviours

**The idea.** A role isn't a position name. It's a set of independent volleyball behaviours that
a player performs, each of which can be switched on, off or changed. The standard setter
releases to the setting window on serve, takes the second ball unless they can't reach it,
blocks on the right and defends right-back. Nothing stops a team having its setter block the
middle and defend left-back, or not block at all. The human or AI manager should be able to
change any of these behaviours independently.

This document describes how the project handles roles today (as of `65f9b68`) and proposes how
to implement that idea. It expands chunk M5 (see CHANGELOG.md).

---

## 1. How roles work today

The project has **three overlapping ideas of "role"**. Only the oldest one drives the
simulation.

### 1.1 Position labels on the athlete (this drives the sim)

`Enums.Role` = `Setter | Outside | Opposite | Middle | Libero`, stored on the athlete
(`AthleteStats.role`). Lineup selection (`TeamStrategy._select_starting_lineup_impl`) scores
players for each label using `ROLE_ATTRIBUTE_WEIGHTS`, fills the counts in `ONE_SETTER_REQUIREMENTS`
or `TWO_SETTER_REQUIREMENTS`, and **writes the label onto the athlete**.

From then on, behaviour is hard-coded by label plus rotation position, in about 45 places:

| Behaviour | Where it is decided | How |
|---|---|---|
| Release to the setting window on serve receive | `PlayerMovementPlanner` 145, 193–223; `TeamStrategy` 394 | `role == Setter` |
| Who receives serve | `TeamMatchData` 54–99 | Outsides, opposites and liberos receive; middles are excluded |
| Who sets the second ball | `TeamStrategy.choose_setter` (573, 594) | First player labelled `Setter` |
| Transition and attack positions | `TeamStrategy._attack_role_bucket` → `ATTACK_TRANSITION_BY_ROLE` / `ATTACK_CONTACT_BY_ROLE` | Label + rotation position give `outside_left`, `middle`, `opposite_front`, … |
| Set distribution | `TeamStrategy._setting_preference_weight_for_attacker_impl`; `SetPlayAnalysis._role_bucket` | Weights by label (`prefer_middle_sets`, …) |
| Attack lane | `SetPlayAnalysis._attack_lane` | Middles are always `"middle"`, everyone else by position |
| Block | `SetPlayAnalysis.build_defensive_positioning_plan` | Every front-row player blocks; middles get a stronger "pull" (1.0 vs 0.72); lanes by position |
| Defence and cover | `TeamStrategy._backcourt_defence_local`, `_cover_role_bucket` | By rotation position only |
| Libero | `TeamMatchData`, `SetPlayAnalysis` 203 | Label check (no replacement rules yet) |

### 1.2 Rotation position

`athlete.rotation_position` (1–6) decides front or back row (`2 ≤ p ≤ 4`), which is checked about
20 times by hand. It's legitimate input (back-row players can't block), but there's no single
place where "what is this player allowed and asked to do here" gets resolved.

### 1.3 Behaviour definitions (`TeamSystem` / `PlayerRoleDefinition`): editor only

This is the newest work and already close to your idea:

- `PlayerRoleDefinition` is a set of flags:
  - **System responsibilities:** `receive`, `set_role`, `attack`, `block`, `defend`,
    `backup_setter`.
  - **Detailed instructions:** `designated_receiver`, `non_receiver_preparation`
    (none / set second ball / attack), `designated_setter_good_pass`,
    `backup_setter_if_primary_receives`, `emergency_setter`, `front_attack_lane` and
    `back_attack_lane`, `designated_front_blocker` and `block_lane`, `defend_in_back_court` and
    `defensive_slot`.
  - **`position_overrides`:** a complete instruction snapshot applied when the player stands
    in a given physical position in given rotations.
- `TeamSystem` holds **36 role objects** (6 rotations × 6 player slots A–F), plus
  `first_touch`, `second_touch` and `third_touch` goals and a `RoleTacticalSystem` of target
  positions per lane and slot.
- The `SystemEditor` / `PlayerRoleEditor` scenes edit it. `SystemValidator` and
  `RoleLineupValidator` check it (one setter per rotation, at least one receiver, no two
  players on the same spot), and `RolePreviewResolver` draws where each player would go.

**The simulation never reads any of it.** `TeamData.active_system` is passed to
`TeamStrategy.configure_system()`, which stores it and does nothing else. Nothing in the rally
engine calls `instructions_for`, and nothing reads `first_touch`/`second_touch`/`third_touch`.

### 1.4 Problems with the current state

1. **The label is the behaviour.** To make a setter block middle you'd have to edit code. The
   flexible definitions exist but are disconnected.
2. **The role lives on the athlete, not the lineup.** `AthleteStats.role` is overwritten every
   time a lineup is picked, so a player who's a middle for their club and an opposite for their
   national team can't keep both, and the label says nothing about what they're doing *this*
   match.
3. **Duplicate flags.** `receive` vs `designated_receiver`, `set_role` vs
   `designated_setter_good_pass`, `block` vs `designated_front_blocker`, and `backup_setter` vs
   `backup_setter_if_primary_receives` describe nearly the same thing at two levels. The
   validators check one set; the preview reads the other.
4. **Two ways to vary by rotation.** There are 36 independent role copies *and*
   per-position overrides. Changing "the setter blocks middle" means editing six objects, and
   it's unclear which mechanism wins.
5. **Legality and choice are mixed.** "Back-row players can't block" is a rule; "our setter
   doesn't block" is a choice. Today both are an `is_front_row` check in strategy code.

---

## 2. Proposed model

### 2.1 Vocabulary

| Term | Meaning |
|---|---|
| **Behaviour** | One independent thing a player does in one phase, with parameters, e.g. `Block(lane = RIGHT, mode = READ)` or `SetSecondBall(priority = PRIMARY)`. |
| **Role** | A named bundle of behaviours, such as the "Standard setter (5-1)" template. Bundles are not mutually exclusive: any combination is allowed. |
| **System** | Six role slots, plus rotation and physical-position exceptions, plus tactical target positions (the existing `RoleTacticalSystem`). |
| **Lineup** | Which athlete fills which slot *for this match*, and the starting rotation. |
| **Rules** | What the laws of the game forbid (back-row blocking and attacking above the net, libero restrictions, overlap at service). Applied *after* choices; never editable. |
| **Role fit** | How well an athlete's attributes suit a particular role *in this team's system*, computed from the behaviours the role contains. There are no fixed position labels: the five classic ones (`Enums.Role`) are removed, see 2.6. |

### 2.2 Behaviour catalogue

These are grouped by phase. Every one is optional, and a player can have any number of them.

| Phase | Behaviours (parameters) |
|---|---|
| Serve receive | `ReceiveServe(zone, priority)`, `AvoidReception`, `ReleaseToSettingWindow`, `PrepareAttack(lane, tempo)` |
| Second ball | `SetSecondBall(priority: PRIMARY / BACKUP_IF_PRIMARY_RECEIVES / EMERGENCY, reach_condition)`, `CanDump` |
| Attack | `AttackOption(front_lane, back_lane, requestable_set_types, run_up_start)`, `Decoy(lane)` (for plays, A2b) |
| Block | `Block(lane: LEFT / MIDDLE / RIGHT, mode: READ / COMMIT / SWING, can_shift_to: lanes)`, `DropOffNet` |
| Defence | `Defend(slot)`, `CoverHitter(slot)`, `FreeBallPosition(slot)` |
| Serve | Implicit from rotation, plus `ServePlan` overrides per server (existing serve strategy) |

This keeps everything in the current `PlayerRoleDefinition`, but each concept appears once.
`designated_receiver` becomes `ReceiveServe`, `designated_setter_good_pass` becomes
`SetSecondBall(PRIMARY)`, and so on. The coarse `receive/set_role/attack/block/defend` flags go:
having at least one behaviour of a kind *is* the responsibility.

### 2.3 Conditions

A behaviour can carry a **condition**: it applies only when the condition holds, and otherwise
the next behaviour in priority order applies. Conditions come from a fixed vocabulary of
predicates chosen from menus, not free-form scripting, so the editor stays usable and the AI
can reason about them. There are four levels of increasing richness:

**Level 0: unconditional.** "Block right." "Defend left-back." This is all the current
editor can express.

**Level 1: what's happening in this rally.** The simulation already knows all of this:
- *Pass quality:* "If the pass is perfect, run a quick in the middle; otherwise come wide for a
  high ball."
- *Reach:* "Take the second ball unless you can't get there in time; then the backup sets."
  This is today's `designated_setter_good_pass` + `backup_setter_if_primary_receives`,
  written as one rule.
- *Who played the ball:* "If the setter dug the first ball, the opposite sets."
- *Ball type:* "On a free ball, transition to attack; on a down ball, stay and dig."
- *Where the setter is:* "When the setter is front row, the setter may dump on the second
  ball."

**Level 2: the opponent.** This needs scouting or in-match observation (M3b's threat model):
- "Commit-block their middle when they run a lot of quicks; otherwise read."
- "The setter blocks right, unless their opposite is their top scorer, then swing to cover them."
- "Defend line against hitters who mostly hit line."

**Level 3: score and match situation:**
- "At 20+ in a close set, serve safe."
- "When we're 5 or more points down, the libero's area shifts deeper to stop tips beating us."

Conditions are judged **as the player perceives them**, not as they really are. A player with
a low `game_read` may think a pass is perfect when it isn't, or miss that the middle is coming.
This is the same imperfect perception the process flow describes for setters and attackers,
so mistakes come from players misreading situations as well as from poor execution.

**Decided (2026-12-01, see section 4):** roles are Level 0 only, plus in-system and
out-of-system behaviour and positional exceptions. Levels 1–3 are kept below as background;
those behaviours will be expressed through other manager options, not role conditions.

*Original recommendation:* build Levels 0 and 1 first (M5a–M5g); the rally state already contains
everything they need. Add Level 2 together with M3b's threat model and scouting, and Level 3
with the AI manager's in-match decisions (E5). The vocabulary grows by adding predicate types,
so later levels don't change the data format.

### 2.4 Layering and how a player's instructions are resolved

Instructions are resolved from the most general layer to the most specific, so you define a
role once and list only the exceptions:

```
role template (e.g. "Standard setter")
  → system slot tweaks   ("our setter blocks MIDDLE")
  → rotation / physical-position exceptions   ("in rotation 1, release from position 1 early")
  → match tactics   (between-rally commands, AI or human: "setter now blocks their opposite")
  → rules filter    (back row: Block and front AttackOption are removed; libero restrictions)
  → rally situation (can the primary setter reach the ball? if not, BACKUP/EMERGENCY applies)
```

This replaces the 36 role copies with one template per slot plus a few exceptions.
`PlayerRolePositionOverride` survives as the exception layer, but it patches only the behaviours
it names; it is not a complete snapshot.

### 2.5 One resolver, used everywhere

Add a `RoleResolver` in the simulation:

```gdscript
# What is this player asked and allowed to do right now?
RoleResolver.behaviours_for(team_match_data, athlete, phase, rally_state) -> PlayerInstructions
```

Every decision point then asks the resolver instead of checking a label:
- **Passer choice:** weight by `ReceiveServe` zone and priority, and penalise `AvoidReception`.
- **Setter choice:** walk the `SetSecondBall` priorities, checking reach from the pass.
- **Attack options** (`SetPlayAnalysis.evaluate_attacking_options`): built from
  `AttackOption` lanes and requestable sets, not role buckets.
- **Blockers and lanes:** players with `Block` behaviours, their lanes and modes, and who may
  shift; middle "pull" comes from `can_shift_to`.
- **Defence and cover targets:** from `Defend` and `CoverHitter` slots via `RoleTacticalSystem`.
- **Movement targets:** `RoleTacticalSystem` positions instead of the hard-coded
  `*_BY_ROLE` tables.

The rules filter lives inside the resolver, so strategy code never checks `is_front_row` itself.

### 2.6 No fixed positions: roles are the manager's, fit comes from stats

**Decision (2026-11-30):** the game moves away from the five classic positions (setter,
outside, opposite, middle, libero) as built-in categories.

- **Roles are named and defined by the manager.** A human player can create a role called
  "Middle", "Setter" or anything else, and decide what it does by choosing its behaviours. The
  game ships starter templates with familiar names, but they're just editable examples, with no
  special status in the code. AI managers keep their own role libraries, shaped by their
  preferences (E4).
- **Athletes have no position, only attributes.** `AthleteStats.role` and `Enums.Role` are
  removed from the simulation (M5h). Athlete generation (W2) produces natural *clusters* of
  attributes, such as tall strong blockers or great ball controllers, without labelling them.
- **The game shows how well each athlete fits each of *your* roles.** Each behaviour states
  what it demands. `Block` needs height, block reach and blocking skill; a quick `AttackOption`
  needs speed and spiking; `SetSecondBall` needs setting and game read; `ReceiveServe` needs
  reception. A role's demands are the combination of its behaviours, so the fit score for a
  custom "setter who blocks middle" weighs blocking more than the standard setter does. Squad
  screens, scouting and transfers show fit against the roles in your current system ("fits
  your Middle 82%, your Opposite 64%"), and the manager decides who fills which gap. This
  generalises the existing `ROLE_ATTRIBUTE_WEIGHTS`.
- **Lineup selection** for AI teams (and the "suggest" button for humans) assigns athletes to
  slots by maximising total fit, subject to the rules (a libero must be eligible, and so on).
- **Athlete preferences are about behaviours, not labels.** The process flow says athletes want
  to play a particular position. That becomes preferences such as "wants to attack a lot",
  "wants to set", "doesn't want to receive", checked against the role they're given, which
  feeds happiness and contract talks (E1).
- **In matches,** AI and human managers make **between-rally behaviour changes** through the M7
  command queue, such as moving the setter's block from right to middle against a strong
  opposite.

### 2.7 The libero is both a role and a substitution rule

**Decision (2026-11-30).**
- **Role part:** an ordinary role made of behaviours (receive, defend, maybe set the second ball
  from behind the 3 m line), defined and named by the manager like any other.
- **Substitution part:** a libero replacement rule. It covers which back-row players the libero
  replaces and when (e.g. replaces whoever is in a given role when they rotate to the back row),
  whether a second libero is used, and when they swap. Replacements don't count as
  substitutions.
- **Rules filter:** whoever is the designated libero gets the libero restrictions, whatever their
  role says: no attacking above the net, no blocking, no serving (in most competitions), and an
  overhand set from in front of the 3 m line can't be attacked above the net. The resolver
  removes or flags those behaviours automatically.

### 2.8 Validation

Keep the existing validators but split findings into three levels:
- **Illegal:** made impossible by the rules filter, e.g. a back-row `Block`, a libero attacking
  above the net.
- **Unworkable:** the rally can't resolve, e.g. no `SetSecondBall` at any priority in a
  rotation, nobody receiving.
- **Unusual:** allowed, but worth pointing out, e.g. a setter who also receives, nobody blocking
  middle.

`RoleLineupValidator`'s current "unusual but legal systems are allowed" stance fits this exactly.

---

### 2.9 Schema version 2 (M5a, as built)

The 2026-12-01 decisions (section 4) shape this: roles are Level 0 only, a system is one role
per slot plus exceptions, and roles have in-system and out-of-system behaviour.

- **`PlayerRoleDefinition`** has one field per behaviour in 2.2, each concept once:
  `receive_priority` (NONE = AvoidReception) and `receive_zone`; `receive_preparation`
  (ReleaseToSettingWindow / PrepareAttack); `set_priority` (PRIMARY, BACKUP, EMERGENCY) and
  `can_dump`; `front_attack_lane`, `back_attack_lane` and `decoy_lane` (Decoy: an approach
  that draws blockers without being an option, legal from the back row too); `block_lane`, `block_mode`,
  `block_can_shift_to` and `drop_off_net`; `defensive_slot`, `cover_slot` and `free_ball_slot`.
  A lane or slot of `NONE` means no such job.
- **`CURRENT` means "play where you are":** the lane or slot of the court position the player
  is standing in (front row 4/3/2 and back row 5/6/1 are left/middle/right). It is how
  not switching is expressed everywhere. Cover and free-ball positions default to it.
- **`out_of_system`** (a `RoleBehaviourPatch` on the role) applies when the team is out of
  system. It can change named fields (who sets, who becomes the hitting option) and set
  `hold_position`, which turns every positional behaviour the player has into `CURRENT`.
- **`TeamSystem`** holds `slot_roles` (6) and `exceptions` (`PlayerRoleException`: a patch
  plus `slot`, `rotations` and `phases`, where phases are RECEIVE, TRANSITION and DEFENCE).
  `instructions_for(slot, rotation, phase, in_system)` resolves role → out-of-system patch →
  exceptions in order → `CURRENT` into a lane. The rules filter and the reach fallback are
  M5c's `RoleResolver`, on top of this.
- **The section 4 cases:**
  - *Outside hitter stays right in one receive rotation:* an exception with `hold_position`
    for that slot, rotation and RECEIVE (and one for the opposite, who then takes the left).
  - *Server late into defence:* emergent, from the reach fallback (M5c).
  - *Setter takes the first ball:* emergent. `set_priority` BACKUP is the designated backup;
    M5c/M5e choose them when the primary played the first ball. M2's
    `RallyEngine._stand_in_setter` is the interim version.
  - *Middle stays on the pin:* emergent (reach); a manager can also set a TRANSITION
    exception.
  - *Out-of-system rallies freeze switches:* `out_of_system.hold_position`.
  - *Back-row hitter who passed deep:* emergent (reach); they drop out of the options.
  - *Front-row setter on a poor pass:* `out_of_system.hold_position` keeps their front-row
    block and attack lanes where they are.
- **The fallback rule** ("switch only if you can reach the spot before your next contact
  there") is not data: the resolver replaces a lane with `CURRENT` when the player can't make
  it, and reports that in the instructions.
- **Coarse responsibilities** (receive, set, attack, block, defend, backup setter) are derived
  with `PlayerRoleDefinition.has_responsibility()`. The v1 system editor still edits per
  rotation; each change becomes an exception for that slot and rotation until M5i.
- **Migration from v1:** coarse and detailed flags for the same concept are merged (either
  switches the behaviour on); a coarse flag without a lane becomes `CURRENT`. Each slot's six
  rotation copies become the most common set of behaviours plus one exception per group of
  rotations that differ the same way, and position overrides fold into those exceptions. The
  v1 fields remain as storage-only properties so old saves load.

## 3. Implementation plan (replaces ROADMAP M5)

Each step is roughly one session. The first steps are pure refactors that must keep the seeded
match fingerprint identical; behaviour changes only once the new model reproduces today's.

1. **M5a. Behaviour schema.** Consolidate `PlayerRoleDefinition` into the behaviour catalogue
   (2.2), with `schema_version` 2 and a migration from version 1 (the 36 copies become one
   template per slot plus exceptions). Update the validators and preview to read only the new
   fields. *Done:* existing system tests pass, and a v1 resource loads and validates identically.
   *(Done.)* The schema is described in section 2.9. Version 1 systems migrate on first use
   (`TeamSystem.initialise_default_roles()`); the test fixture `tests/system/fixtures/` was saved
   by the v1 code and validates and previews as before.
2. **M5b. Built-in templates.** Create templates that reproduce today's hard-coded behaviour
   (standard 5-1 setter, outside, opposite, middle, libero), plus a default 5-1 system built
   from them. *(Done.)* `RoleTemplates` builds the five templates and the default 5-1
   (slots S, OH, MB, OPP, OH, MB), which new teams now get as `active_system`. Today's code
   has two positional quirks, and both are system exceptions: an outside in position 2 holds
   the right side, and a setter in position 3 attacks right. Nobody switches for block or
   defence today, so those are `CURRENT`. `tests/system/role_templates_test.gd` checks every
   player in every rotation against today's decisions. For M5d–M5g:
   - *Mapping:* until M5h, an athlete's slot comes from their label, and
     `TeamSystem.rotation_for(slot, position)` picks the rotation from their own court
     position, so exceptions work whatever order the lineup is in.
   - *Set preference:* the "middle" or "outside" kind used for `prefer_*_sets` follows the
     role's unresolved front attack lane.
   - *Back-row middles:* until M5f a back-row middle waited for the set at the front-row
     middle spot. The template attacks from the back-row middle lane, and M5f made the sim
     follow it. Managers can give a back-row middle any back-row lane, or a `decoy_lane` to
     dummy a quick from the front.
3. **M5c. RoleResolver and the rules filter.** Implement 2.4/2.5 with unit tests per layer, but
   don't use it yet. *(Done.)* `RoleResolver.behaviours_for(match_data, athlete, phase, situation)` stacks the
   layers in this order:
   1. the slot's role;
   2. the out-of-system patch;
   3. the system's exceptions;
   4. the match's own exceptions (`TeamMatchData.role_exceptions`, for M7 tactic changes);
   5. `CURRENT` turned into a lane;
   6. the rules filter (a back-row player has no block; a designated libero can't attack or
      block, can't serve, and their front-zone overhand set can't be attacked above the net);
   7. the reach fallback (`situation.can_reach`).

   `setter_for()` walks PRIMARY (back row first), BACKUP, then EMERGENCY by setting skill,
   skipping whoever played the first ball or can't reach it.
   - *Slots:* match-local (`TeamMatchData.role_slots`). Until M5h they are assigned by
     label, and a substitute takes the slot their role left free.
   - *Tests:* `tests/system/role_resolver_test.gd`.
   - *For M5d–M5g:* build `situation` from `RallyState` (`in_system`, `first_contact`, and
     reach callables from the movement model). Today's `choose_setter` and
     `RallyEngine._stand_in_setter` both match `setter_for()`.
4. **M5d–M5g. Switch decision points one family at a time:** receive (d), second ball (e),
   attack options (f), block, defence and cover (g). Each step deletes the matching
   `Enums.Role` checks. *Done for each:* with the default system, the seeded match fingerprint
   is unchanged, and the symmetry, determinism and quick tests all pass.
   - *M5d (Done.)* Serve receive reads roles through `RoleResolver`:
     - `TeamMatchData.get_serve_receive_candidates` uses `receive_priority`: primary
       receivers, else secondary, else everyone.
     - `TeamReceiveStrategy.choose_passer_for_ball` also honours `receive_zone`: a zoned
       receiver covers only their third of the width, unless nobody covers the landing
       third.
     - `receive_transition_local` and the movement planner's release and transition targets
       use `receive_preparation`.
     - Seven label checks are gone. The fingerprint is unchanged, and the resolver costs
       about 1% of match time.
     - Open: the movement planner passes no phase, so digs resolve receive-phase exceptions.
       That's identical for the default 5-1, but it should pass TRANSITION once the rally
       track wants that.
   - *M5e (Done.)* The second ball reads roles:
     - `TeamSettingStrategy.choose_setter(match_data, rng, first_contact)` asks
       `RoleResolver.setter_for`: PRIMARY with the back row first, then BACKUP, then the
       best hands among EMERGENCY, then anyone.
     - `RallyEngine._stand_in_setter` is gone; the rally passes the first-contact player
       instead.
     - A fixed-position setter hands over when they played the first ball.
     - The set-phase window target (`TeamStrategy.phase_local_target`, movement planner)
       goes to primary setters.
     - The fingerprint is unchanged.
     - Open: with no setter on court, the fallback is now the best raw `set` rating, not
       the lineup's setter score. That doesn't happen in seeded matches (substitutes keep
       the outgoing role).
   - *M5f (Done.)* Attack options read roles:
     - `SetPlayAnalysis._eligible_attackers` and the bail-out (`choose_attacker`) use
       `TeamAttackStrategy.can_attack` (resolved `attack_lane`, libero rules included).
     - Attack spots come from the resolved lane (`attack_role_bucket`).
     - `RoleResolver.attack_kind` (middle / outside / other, from the role's own front lane)
       groups attackers for `prefer_*_sets`, option stats, the "middle" attack lane and serve
       targeting.
     - Two commits. The first kept the fingerprint identical, using two marked legacy
       branches. The second removed them deliberately: a back-row middle now waits behind
       the 3 m line instead of at the front-row middle spot, and a front-row setter in
       position 3 uses the common right-side spot. Only player positions changed; rally
       counts and set scores in the probe matches are identical.
   - *M5g (Done.)* Block, defence and cover read roles (defence phase):
     - A player blocks when their resolved `block_lane` isn't NONE (`TeamBlockStrategy.blocks`).
       That drives the defensive plan's blockers, the fallback blocker and the block start.
     - A blocker with `block_can_shift_to` is the fallback blocker and pulls harder in the
       plan; this replaces the Middle label.
     - A front-row non-blocker stays at the net, or drops off to dig with `drop_off_net`.
     - The back row digs from `defensive_slot`, and the serving team's setup uses the block
       lane and defensive slot.
     - Cover offsets come from `cover_slot`; NONE means no cover job.
     - `get_libero_on_court` uses the libero designation.
     - The position-keyed spot tables are read through
       `PlayerRoleDefinition.position_for_lane`.
     - The fingerprint is unchanged. M2d's dig chooser still picks the nearest player, so it
       reads these positions.
     - Left for M5h: labels in lineup selection and M7's setter/opposite double-sub.
       `free_ball_slot` and `block_mode` have no consumer until M3/M3b.
5. **M5h. Slot assignment and role fit.** Roles move to lineup slots, `AthleteStats.role` and
   `Enums.Role` are removed, behaviours declare their attribute demands, and fit-based lineup
   selection replaces the setter/middle/outside requirement counts. Squad and scouting screens
   show fit against the team's own roles (with G3). Libero replacement rules arrive here or with
   M6.
   *(Done.)*
   - *Demands and fit:* `PlayerRoleDefinition.attribute_demands()` sums each behaviour's
     declared demands. `RoleFit.fit(athlete, role)` scores 0–100 from normalised stats,
     rebuilt from stats rather than ported (decision 21). `RoleFit.fits_for(athlete,
     system)` is the per-slot list for G3.
   - *Lineups:* lineup selection gives the system's six slots the best total fit (an
     exact, deterministic assignment) and returns the six in slot order, which is rotation
     order. `TeamStrategy.playing_system()` is the team's system; the debug UI's
     two-setter choice turns the built-in 5-1 into the built-in 6-2.
   - *Rotation:* the starting rotation (and a fixed-position setter's spot) uses the
     primary-setter role.
   - *Match-local slots:* `TeamMatchData` maps each starter to the slot they're listed in.
     Substitutions name a slot (`MatchCommand.slots_in`, `KEEP_OUTGOING_SLOT`). AI fatigue
     subs pick by fit for the tired player's role. The setter/opposite double sub finds the
     opposite as the slot across from the setter.
   - *Labels gone:* `SimEnums.Role` is gone, and the sim neither reads nor writes
     `AthleteStats.role`; the legacy field stays for the legacy UI until F4.
   - *Libero:* the libero is designation only (`TeamMatchData.liberos`); replacement rules
     are M6.
   - *Fingerprint:* it changes, because lineups change (see the commit).
6. **M5i. First real flexibility.** A test where the setter blocks middle and defends left must
   produce those positions and blocker choices. Add editor support for template + exceptions.
   *(Done.)*
   - *Setter flexibility:* `tests/system/role_flexibility_test.gd` gives the setter
     `block_lane` MIDDLE and `defensive_slot` LEFT, plus two rotation exceptions (whoever
     is in 3 swaps sides with the setter). In every rotation the setter starts at the middle
     of the net, is first in line for the middle lane, is the blocker chosen against a middle
     attack, and digs left back. A seeded match plays through with it.
   - *Systems:* `RoleTemplates.four_two_system()` (setters set only from the front row) joins
     the 5-1 and 6-2. `RoleTemplates.systems()` is the editor's list.
     `RoleLineupValidator` accepts two primary setters when exactly one is in the back row,
     and the preview draws only the setter who sets.
   - *Editing as roles plus exceptions:* `TeamSystem.set_role_changes`, `use_template`,
     `clear_rotation_changes` and `overridden_fields`. In the legacy system editor:
     - an "Edit roles (all rotations)" toggle edits each slot's role;
     - each card has a template picker and a "Reset this rotation" button;
     - a `*` marks a rotation that differs from the role.
   - *Editor rules relaxed:* the editor's old pre-role rules (Set excludes Receive and Attack,
     Block excludes Defend, one setter per system) are gone, and the validators advise
     instead (2.8). The only hard rule left is no back-row block when editing one rotation.
   - *Editor tests:* a separate Godot process drives the editor scene
     (`tests/framework/system_editor_probe.gd`).

After M5i, the M7 command queue can carry behaviour changes between rallies with no further
model work.

## 4. Questions for you

Answered on 2026-11-30: the libero is both (2.7); there are no fixed positions, and fit comes
from stats (2.6).

Answered on 2026-12-01 (these override the recommendations in 2.3 and section 3):

1. **Templates plus exceptions.** A system is one role per lineup slot, plus exceptions for
   the particular rotations and phases that differ. The editor moves to this model (M5i).
2. **Role conditions are Level 0 only.** Roles don't carry Level 1–3 conditions (rally state,
   opponent, score). The behaviours those levels describe will be expressed elsewhere, through
   other options the manager controls (team tactics and instructions), not in the role model.
   Drop the Level 1–3 predicate vocabulary from M5a–M5g. What a role *does* still need:
   - **In-system and out-of-system behaviour.** Each role can say what it does when the team
     is in system (a good pass or dig, the setter takes the second ball, players reach their
     specialised spots) and what it does out of system (a poor first contact, a scramble: who
     sets, who becomes the hitting option, whether players switch at all). This is a property
     of the rally state the sim already knows, not a manager-written condition.
   - **Positional exceptions that come from time and complexity.** Real teams don't always
     switch to their specialised positions. The model must handle these as rotation/phase
     exceptions (manager-set) or as a fallback when a player can't get there in time
     (emergent): "play where you are" instead of "go to your spot". Cases to cover:
     - **Outside hitter stays right in one receive rotation.** In one receiving rotation of a
       conventional system the outside hitter starts in position 2. Swapping to the left during
       the rally takes too long or is too confusing, so they stay and attack on the right for
       that reception, and the opposite takes the left.
     - **Server late into defence.** The server switches to their defensive spot after the
       serve, but on a quick return (an overpass, a fast free ball) they play the ball from where
       they are.
     - **Setter takes the first ball.** If the setter digs or passes, they can't also set, and
       the switch to the setting zone doesn't happen that rally. A designated backup sets
       instead, and the setter's attack/defence duties fall to whoever is nearest.
     - **Middle stays on the pin.** A middle who blocked on the pin in transition may not get
       back to the middle in time to run a quick, so they hit from where they are (or the slide
       becomes the option).
     - **Out-of-system rallies freeze switches.** In a scramble, players often defend and hit
       from their current positions until the next dead ball, rather than trying to switch.
     - **Libero and back-row hitters.** A back-row hitter who passed deep may not have time to
       get behind the 3 m line for a pipe, so they drop out of the attack options that rally.
     - **Front-row setter (when the setter is in 2–4).** On a poor pass the setter may not be at
       the net; switches to the front-row blocking spots may wait until the next serve.

   The fallback rule: a switch happens only if the player can reach the new position before
   the next contact they must make there; otherwise they keep their current spot and act
   according to the position they are in. Manager-set exceptions turn a switch off for
   particular rotations and phases (as in the first case above).
