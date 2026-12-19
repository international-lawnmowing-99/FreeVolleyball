# Athlete models for the player editor: options and recommendation

2026-12-08, for G7 (the player editor, decision 69). Nothing is built yet. **The user chose option A on
2026-12-09** (decision 77).

**Recommendation: stay with MakeHuman, but use its data rather than its exported characters.** Make
one base athlete with MPFB (MakeHuman's Blender add-on), keep about 15–25 body and face targets as
blend shapes, and let the editor's sliders drive those. Try that in a small prototype before building
the screen.

## Where the project is now

- The three character files are MakeHuman exports: `makehumanTest.glb`, `new new woman.glb` (the one
  the match scene uses) and `OptimisedBaseModel.glb`.
- **None has any blend shapes.** The targets were baked in on export, so these files can't be
  customised. The only variation is scaling the whole model by height (`Scripts/TeamNode.gd`).
- The skeletons differ (53, 158 and 61 bones), so animations don't move freely between them. The
  158-bone one carries the dig, strafe and walk clips.
- The local MakeHuman has 1,280 target files (127 MB as text) for body, limbs, hands, face and age.
- **Licence:** MakeHuman's targets, base mesh, textures and clothes are CC0, so they can ship in this
  GPL-3 game. Its program code is AGPL.

## Options

| | Option | For | Against |
| - | - | - | - |
| A | **MPFB, one base, chosen targets as blend shapes** | CC0 data; MPFB is actively developed (last change December 2026) and already installed for Blender 4.3–4.5; uses Godot's own blend shapes; small saves (a few numbers an athlete) | Kit and hair need the same shapes; joints must move with limb length; each shape costs memory |
| B | **Humanizer**, a Godot add-on that applies MakeHuman targets at runtime | Closest to a ready editor: all targets, clothes fitting, skin and hair colours, rigs | Made for Godot 4.3, last changed November 2025; a user reports 170 MB for one model; its repository says AGPL but the Godot asset library says CC0 |
| C | **MakeHuman targets applied by our own code**, baked into a mesh per athlete | Full range and a cheap mesh in matches | We write and maintain target loading, clothes fitting and joint placement: what B already does |
| D | **Bone scaling only** on one model | Cheapest; fits V9 (limb and shoulder proportions) | No faces, weight or muscle; scaled joints can look wrong |
| E | **Another base**: VRM/VRoid avatars, or a parametric model such as Anny (itself built on MakeHuman) | VRM has good Godot import | VRM is anime-styled; Anny is a research tool, with no clothes or game pipeline found; either means starting again |

## Why A

It gives the sliders an editor needs (height, build, muscle, limb length, shoulders, age, face) with
the least code of our own. The same numbers can be generated for every athlete, so the whole world
gets varied bodies and not just edited ones. B stays useful as a reference for clothes and joints. If
A's range proves too narrow, C can read the same target files, so the work isn't lost.

## Prototype first (about the size of one chunk)

1. Export one athlete from MPFB with kit, hair, one game skeleton and 6 targets. Its "export copy" can
   bake shapes in, so turn that off.
2. In Godot: sliders, the dig clip playing, and height from 1.60 m to 2.15 m.
3. Render the athlete in a portrait studio (a `SubViewport` with the camera and lights of
   docs/ui-design.md §7.13) at three different settings of the face targets.
4. **Go on if** kit follows the body, arms still reach the IK targets at both extremes, 14 athletes
   on court fit the memory and frame-time budget (to set), and the three portraits read as three
   different people at 64 px. If memory is the problem, bake each athlete's shapes into a plain
   mesh when the match loads.

**Two rules for the design.** The sim owns anything that affects play (height, reach), and the model
follows it. Appearance is separate saved data that the sim never reads.

## Portraits (2026-12-17)

The same base athlete makes every portrait in the game (decision 98, docs/ui-design.md §7.13). So
the appearance numbers are generated for every athlete in the world, not only for edited ones, and
the targets chosen for the editor should include the ones that tell faces apart (jaw, chin, cheeks,
brow, nose, eyes, ears) as well as the body's. A portrait is one render in a fixed studio scene:
framed on the head bone, a fixed key and fill, a rim light in the club's colour, a transparent
background, cached until the appearance, kit or club changes. Celebration and focus expressions
wait for animation (decision 87).

**Sources.** The files above; [MPFB targets](https://static.makehumancommunity.org/mpfb/docs/assets/concept_targets.html)
and [export copy](https://static.makehumancommunity.org/mpfb/docs/exporting/export_copy.html);
[Humanizer](https://github.com/NitroxNova/humanizer), its [asset page](https://www.godotengine.org/asset-library/asset/3699);
Godot forum on [blend-shape memory](https://forum.godotengine.org/t/extreme-vram-use-for-meshes-with-blendshapes/128808);
[godot-vrm](https://github.com/V-Sekai/godot-vrm); [Anny](https://arxiv.org/abs/2511.03589).
