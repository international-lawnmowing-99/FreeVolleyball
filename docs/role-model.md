# Roles as bundles of behaviours

**The idea.** A role isn't a position name. It's a set of independent volleyball behaviours that
a player performs, each of which can be switched on, off or changed. The standard setter
releases to the setting window on serve, takes the second ball unless they can't reach it,
blocks on the right and defends right-back. Nothing stops a team having its setter block the
middle and defend left-back, or not block at all. The human or AI manager should be able to
change any of these behaviours independently.

This document describes how the project handles roles today (as of `65f9b68`) and proposes how
to implement that idea. It expands ROADMAP chunk M5.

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

`athlete.rotationPosition` (1–6) decides front or back row (`2 ≤ p ≤ 4`), which is checked about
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
| **Archetype** | A descriptive label derived from an athlete's attributes and history ("usually a middle"). Used for scouting, AI suggestions and player happiness, never to drive rally behaviour. This is what `Enums.Role` becomes. |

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

### 2.3 Layering and how a player's instructions are resolved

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

### 2.4 One resolver, used everywhere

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

### 2.5 Assignment and the AI

- Roles are assigned to **lineup slots for a match**, not stored on the athlete.
  `AthleteStats.role` becomes the derived archetype.
- Athletes get **aptitudes**: suitability scores per behaviour family, derived from their
  attributes (blocking ability and height for `Block`, ball control for `SetSecondBall`, …).
  Lineup selection fills slots by matching aptitudes to the system's behaviours. This
  generalises the existing `ROLE_ATTRIBUTE_WEIGHTS`.
- AI managers (ROADMAP E4) pick and tweak templates from their preferences. In matches, AI and
  human make **between-rally behaviour changes** through the M7 command queue, such as moving the
  setter's block from right to middle against a strong opposite.
- The archetype also feeds player happiness: the process-flow notes say athletes have a position
  they want to play.

### 2.6 Validation

Keep the existing validators but split findings into three levels:
- **Illegal:** made impossible by the rules filter, e.g. a back-row `Block`, a libero attacking
  above the net.
- **Unworkable:** the rally can't resolve, e.g. no `SetSecondBall` at any priority in a
  rotation, nobody receiving.
- **Unusual:** allowed, but worth pointing out, e.g. a setter who also receives, nobody blocking
  middle.

`RoleLineupValidator`'s current "unusual but legal systems are allowed" stance fits this exactly.

---

## 3. Implementation plan (replaces ROADMAP M5)

Each step is roughly one session. The first steps are pure refactors that must keep the seeded
match fingerprint identical; behaviour changes only once the new model reproduces today's.

1. **M5a. Behaviour schema.** Consolidate `PlayerRoleDefinition` into the behaviour catalogue
   (2.2), with `schema_version` 2 and a migration from version 1 (the 36 copies become one
   template per slot plus exceptions). Update the validators and preview to read only the new
   fields. *Done:* existing system tests pass, and a v1 resource loads and validates identically.
2. **M5b. Built-in templates.** Create templates that reproduce today's hard-coded behaviour
   (standard 5-1 setter, outside, opposite, middle, libero), plus a default 5-1 system built
   from them.
3. **M5c. RoleResolver and the rules filter.** Implement 2.3/2.4 with unit tests per layer, but
   don't use it yet.
4. **M5d–M5g. Switch decision points one family at a time:** receive (d), second ball (e),
   attack options (f), block, defence and cover (g). Each step deletes the matching
   `Enums.Role` checks. *Done for each:* with the default system, the seeded match fingerprint
   is unchanged, and symmetry, determinism and the full suite all pass.
5. **M5h. Slot assignment.** Roles move to lineup slots, `AthleteStats.role` becomes a derived
   archetype, and aptitude-based lineup selection replaces the requirement counts.
6. **M5i. First real flexibility.** A test where the setter blocks middle and defends left must
   produce those positions and blocker choices. Add editor support for template + exceptions.

After M5i, the M7 command queue can carry behaviour changes between rallies with no further
model work.

## 4. Questions for you

1. **Templates plus exceptions, or per-rotation roles?** The current editor works per rotation
   (36 roles). The proposal is one role per slot with exceptions. Is that how you think about a
   system?
2. **Libero.** Is it a role (a behaviour bundle) or a substitution rule? The proposal treats it
   as both: a substitution rule (who it replaces, when) plus a role template, with the rules
   filter enforcing libero restrictions.
3. **How conditional can behaviours get?** For example, "set the second ball only if the pass is
   good, otherwise call for help", or "block middle only against quick attackers". More
   conditions mean more realism but a heavier editor.
4. **Archetype labels.** Keep the five classic labels for display and scouting, or let them
   emerge from aptitudes (e.g. "setter/opposite hybrid")?
