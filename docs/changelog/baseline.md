# Changelog: Baseline

Changelog entries for this phase, moved from `CHANGELOG.md` (which is now the index: one summary row per chunk, linking here). Entries are history: see "How to read this file" there.

<a id="baseline"></a>
### Baseline · The repo on 2026-11-29
*the audit the roadmap was first written from, at commit `b1cffbd`*

**Summary.** Two codebases side by side; the new sim was stubs plus a one-attack rally engine that could not compile headless; tests were thin and one hung. Since then: gap 1 was closed by M2, gap 2 by F3 and F4, gap 3 by M1, gap 4 by F2, gap 5 by R1's versioned timeline, gap 6 by M4 and gap 8 by F1; gap 7 led to W2–W3, P2 and decision 39. The first sessions ran F1 → F2 → F3 → F7 → F4 → F6 → R1 → R1b → M1 → M2, with F9 before M2.

#### Two codebases live side by side

|  | Legacy (`Scripts/`, `Scenes/`, ~11.5k lines) | New (`_newhierarchy/`, ~7.9k lines) |
| - | :-: | :-: |
| Match logic | Inside 3D nodes: `TeamNode`, `Athlete`, per-athlete/per-team state machines (`AthleteSpikeState` alone is 1,180 lines). Sim and rendering are fused. | `MatchSimulation` → `RallyEngine` → `*Attempt` → `*Outcome`. Pure `RefCounted`, seedable RNG. This is the right direction. |
| World | `GameWorld` → `Continent` → `Nation` → league of `TeamData`, built from `Data/nationsAndPop.txt`. Works, but it's tied to UI state (`PlayerChoiceState`). | `SimulationWorldState`, `SimulationDirector` and the stage classes (`WorldBootstrap`, `NationalProgram`, `SeasonPlanning`, `Training`, …) are **all stubs**: they log and leave TODOs. |
| Calendar/competitions | `Tournament` (round robin), `ScheduledMatch`, calendar UIs. | Nothing yet. |
| Graphics | 3D court, MakeHuman models, animations, camera, match UI panels. | `CourtMiniMap` 2D view and `simulation_scene.gd` debug harness (it's the current main scene). `presentation/{adapters,athlete,match}` are **empty folders**. |
| Tactics | Serve/receive/block option UIs. | `TeamSystem` with 36 `PlayerRoleDefinition`s (6 rotations × 6 players), `SystemValidator`, `SystemLibrary`, and the role/system editor in `Scenes/ManagementScene/Roles`. |


#### What the new match engine does

- Serve → receive → set → attack → block, with skill-vs-skill rolls, serve plans (target, type, aggression), set-option analysis (`SetPlayAnalysis`), reachable-blocker analysis, and player movement tracking (`PlayerMovementPlanner`).

- It produces step messages, per-phase court snapshots and a replay dictionary (`RallyReplayBuilder`) per rally, and `Score` handles sets, the fifth set and side switches.

#### Gaps and problems I found (with evidence)

1. **Rallies can't go past one attack.** `AttackAttempt` either errors or goes "in play". Then `BlockAttempt` resolves as *kill*, *stuff* or *soft touch*. A soft touch swaps teams but leaves `next_phase = Block` (`RallyEngine.gd:126`, `_resolve_defence_phase`), so the next loop blocks again with an empty set option and ends the rally as "no reachable blocker". There's no dig, transition attack, free ball, overpass, cover or tip.

2. **The sim still depends on the legacy layer.** The new code refers to `AthleteStats` 188 times. `AthleteData` is an empty `Resource`. `TeamData.Populate` calls the `Console` autoload (a UI scene) and takes `PlayerChoiceState`. Because of this a headless script **can't compile the match sim**: `godot --headless -s probe.gd` fails with *"Identifier not* *found: Console"*. I couldn't run a full match outside the editor to measure balance.

3. **Naming makes the rally hard to follow.** In `RallyState`, `attacker`/`defender` mean "team that last sent the ball over" and "team that has it now". `defender` is the side that sets and spikes.

4. **Tests are thin and one fails.** `SystemValidatorSmokeTest.gd:20` fails an assertion, and because `quit()` is never reached the process hangs. There's no test runner and nothing tests the match engine.

5. **Payloads are untyped.** Replays, snapshots and set options are nested `Dictionary`s with string keys, so the contract between sim and graphics isn't written down anywhere.

6. **`TeamStrategy.gd` is 1,242 lines**, and the commit message says it's "still junk". The folder `team/strategy/` already holds split-out stubs (`TeamServeStrategy`, `TeamBlockStrategy`, …) of 10–19 lines each.

7. **World scale.** The legacy rule `clamp(pop / 700000, 2, 30)` gives 223 nations, about 2,970 clubs and about 35,650 players. Every nation gets at least 2 clubs of 12, so the Vatican (pop. 900) fields 24 professionals. Whether full rally simulation of ~3k clubs' fixtures each week is fast enough in GDScript hasn't been measured.

8. **Repo hygiene.** `save_test.tres` (34 MB) and six `.zip` snapshot backups are tracked in git even though `.gitignore` lists `save_test.tres`. There's also a stray root `ServingStrategyIndividual.gd` and an empty `.codex` file.



#### Removing the zips and saves (old section 8.3)


I measured what they cost. In git history `save_test.tres` and the six zips take only **about** **0.3 MB** of the 290 MB `.git` folder (the 34 MB save compresses very well). Almost all of the repo size is `Models/` (the biggest are `Models/new…` at about 66 MB, `default` about 45 MB and `floor.material` about 45 MB). So:

1. **Stop tracking them (recommended, safe, no history rewrite).** This keeps the local files.

```
git rm --cached save_test.tres Scenes.zip Scripts.zip _newhierarchy.zip _newhierarchy26.02.2026.zip _newhierarchy15.04.2026.zip _newhierarchy11.09.2026.zip
```

`*.zip` is already in your working-copy `.gitignore`, and `save_test.tres` already was. Then commit. Move the files themselves out of the project (e.g. `~/backups/FreeVolleyball/`) or delete them. Git history already holds the code they snapshot. Point saves at `user://` so new ones never land in the repo.

2. **Purging them from history isn't worth it.** It would save about 0.3 MB, but it rewrites every commit hash and needs a force-push to GitHub. If you ever want to shrink the repo, the target is `Models/`, using `git filter-repo` (not installed here) or moving the models to Git LFS. Treat that as a separate, deliberate step with a backup clone first.
