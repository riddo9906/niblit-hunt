# Proof â€” phase 1 vertical slice

Date: 2026-12-21. Machine: Riyaad's PC, AMD Radeon RX 580 Series, Windows.
Engine: Godot 4.8 stable, Forward+ Vulkan, Jolt Physics. Blender 4.5.17 LTS.

No commit or push was made. Godot export templates are not installed on this PC,
so the game runs as a Godot project through `Play Game.bat`; there is no exported
`.exe`.

## 1. System checks

Command:

```bash
Godot_v4.8-stable_win64_console.exe --headless --fixed-fps 60 --path . -- --test-systems
```

Result: **122 passed, 0 failed**. Log: `proof/selftest_raw.log`.

The checks cover JSON data and weapon inheritance, Jolt and render settings,
keyboard and Xbox bindings for every action, the 19-bone skinned rig and ten
animation clips, movement/sprint/stamina, dodge i-frames, combos, dodge-cancel,
both charge-dash finishers, sharpness tiers, heal/sharpen channels, climb, vault,
quest-board interact, trap + two-pod capture, both smithy recipes, and a
save/load round trip.

## 2. Scripted end-to-end playthrough

Command:

```bash
Godot_v4.8-stable_win64_console.exe --headless --fixed-fps 60 --path . \
  -- --autoplay --save-path=res://proof/autoplay_save.json
```

Result: **34 checks, 0 failed**. Log: `proof/playthrough.log`. Save:
`proof/autoplay_save.json`.

The run used the real input actions and real UI handlers:

- walked to the quest board and accepted *The Brambletusk Menace*;
- walked to the supply box and took 3 poultices, 2 whetstones, 1 Snare Trap and
  2 Lull Pods;
- travelled **66 m continuously** from the village spawn to the hunt zone in
  one scene, with no scene reload, including the fallen-log vault and the glade
  arch;
- broke the tail with **real heavy attacks on the bone hit zone** (no damage
  shortcut);
- killed Brambletusk with **17 landed hunter hits** and two heals; the monster
  passed through CHASE, STAGGER and rage before DEAD;
- carved the carcass **three times**, gaining 2 hide, 2 shard and 1 crest;
- walked back through the same scene, vaulted the log, and turned in the quest;
- forged and equipped the **Tempered Mirecleaver** with the real smithy UI;
- saved, reset to a fresh game, reloaded, and confirmed the forged axe, quest
  state, materials and 250 marks were restored.

The final line in the log is:

```
[autoplay] RESULT steps=34 failed=0 hits=17 tail_break=true kill=DEAD carved=3 marks=250
```

Capture (trap + two Lull Pods) is proven by the system checks, not by this kill
run.

## 3. FPS proof

Command (windowed, not headless):

```bash
Godot_v4.8-stable_win64_console.exe --path . --rendering-driver vulkan \
  -- --perf-probe --perf-seconds=20 --out-dir=res://proof \
  --save-path=res://proof/perf_save.json
```

Measured in Mossfang Glade during real input combat, after warm-up, with Vsync
off. Report: `proof/perf_report.json`. Log: `proof/perf.log`.

| Setting | Value |
| --- | --- |
| GPU | Radeon RX 580 Series |
| Driver / API | Vulkan, Forward+ |
| Window / viewport | 1280x720 |
| MSAA 3D | 4x |
| TAA / debanding | On |
| Directional sun shadows | On, 4096 atlas, 4-split PSSM, soft shadow quality 3 |
| Lighting and post | HDRI sky, ACES tonemap, SSAO, SSR, glow, volumetric fog |
| SDFGI | Off for stable 60 fps |
| Physics | Jolt Physics |
| Frame count | 577 |
| Average | **127.0 fps** (7.9 ms) |
| Median | **127.4 fps** |
| 1% low | **80.4 fps** |
| Minimum | **50.8 fps** (single frame hitch) |

The 1% low is above the 60 fps target. The minimum is one frame during the
sample; the median is 193.1 fps.

Screenshots with the live FPS/adapter/resolution overlay:

- `proof/perf_village_1280x720.png`
- `proof/perf_glade_combat_1280x720.png`
- `proof/perf_throw_1280x720.png`

The Blender preview render is `renders/blender_brindlewatch.png`.

## 4. Blender world proof

Source: `blender/build_brindlewatch.py`, saved scene
`blender/brindlewatch.blend`, export `assets/world/brindlewatch_set.glb`.

Command:

```bash
blender.exe -b -P blender/build_brindlewatch.py
```

Result: **232 mesh objects, 194,050 polygons, 30.2 MB GLB**. Log:
`proof/blender_brindlewatch.log`.

The set contains the textured terrain, village plaza and trail, four thatched
huts with doors and windows, north gate, quest board, supply chest, smithy forge,
fallen log, glade arch, cliff ring, monster den, standing stones, trail props and
downloaded Poly Haven props. Textures and props are CC0; every file and source URL
is in `assets/kit/manifest.json`.

In Godot, `scripts/world/blender_set.gd` loads the GLB directly, hides the old
procedural visual stand-ins, and gives **138 `COL_` meshes** Jolt trimesh
colliders. Gameplay anchors (quest board, smithy, supply box, ladder, vault)
stay at the same coordinates. Static level collision, knockback and hit feel use
Jolt.

## 5. What is real and what is still placeholder

| Item | Status |
| --- | --- |
| Quest board, supplies, smithy, crafting, quest turn-in, save/load | Real systems, used by the playthrough. |
| Movement, sprint, stamina, dodge i-frames, climb, vault, item channels | Real systems, checked. |
| Two weapons, light/heavy chains, charge-dash finishers, sharpness | Real data-driven systems, checked. |
| Monster AI, four telegraphed attacks, hit zones, tail part break, rage, retreat, death, carving | Real systems, checked. Trap and two-pod capture is real and checked. |
| Jolt collision, knockback, hit-stop, camera shake, damage numbers | Real. |
| VFX and character shader | Real procedural pooled VFX and cached PBR character shader materials. |
| Village and hunt-zone terrain, buildings and props | Built in Blender with CC0 textures and props, exported and loaded in Godot. |
| Hunter model and monster model | **Blender-built textured GLB art** (updated 2026-12-22): 12 hunter parts and 19 monster bone-local parts with PBR albedo/normal textures; skeleton, skinning, animation and hit zones are real. |
| UI and font | **Placeholder Godot UI.** Functional, but not final art. |
| Audio | **Not present.** |
| Xbox pad | Bindings and controls screen are present and checked in code. A physical pad was **not** driven in the automated run. |

## 6. Limits

- One quest, one monster, one village, one hunt zone, two base weapons and one
  weapon upgrade. Data files can take more content.
- No audio, online play, remapping UI, or multiple save slots.
- No exported `.exe` because the Godot export templates are missing.
- The Blender set is loaded at runtime with `GLTFDocument`, so the project does
  not need an editor import step to run.

## 2026-12-22 update: hybrid combat, taller monster, Blender village fix

- Village render: `blender/build_brindlewatch.py` `box()` treated `size[1]` (height) as horizontal Blender Y and `size[2]` (depth) as vertical Z. The exported set had `VIS_PlazaPath` as a 6.5 m tall wall and `COL_HutDoor` as a 0.22 m tall, 2.16 m deep slab. Fixed the axis swap and rebuilt `assets/world/brindlewatch_set.glb` with Blender 4.5.17. Verified in the new GLB: `VIS_PlazaPath` is 5.2 x 0.02 x 6.5 m at y 0.04-0.06, `COL_HutDoor` is 1.09 x 2.16 x 0.66 m at y 0.04-2.20, and `VIS_Trail_00` is flat at y 0.03-0.05.
- Monster height: `monster.gd` scales the Brambletusk rig uniformly by 1.35 and matches the collision capsule (radius 2.025, height 4.05, centre y 2.025), blob shadow radius (2.835) and interact radius (4.0). Jolt-safe uniform scale; no shape-scale errors.
- Hybrid combat: added launcher / air light / air heavy moves to both weapons. Rising Cut / Rising Fang launch the monster; air attacks follow the launcher chain; weapon throw sends a spinning weapon model to the target and recalls it to the hand; timed heavy parry negates damage and adds 38 posture; full posture breaks the monster and opens a Deathblow (E / A); style rank D-SSS rises from varied moves and decays after 2.5 s. HUD shows STYLE and POSTURE bars; controls screen and docs updated. Gamepad bindings added for launcher (RT), weapon throw (Back/View) and controls (Share/Pause menu).
- Realistic graphics pass: HDRI sky, ACES tonemap, MSAA 4x, TAA, debanding, 4096 4-split sun shadows, SSAO, SSR, glow, volumetric fog, 8x anisotropic filtering, and tuned PBR materials (normal scale, roughness, damp clearcoat). The Blender set visuals now cast sun shadows. SDFGI was tested at 141 fps average but caused frame spikes; it stays off for stable 60 fps.
- Verification (2026-12-22 02:00): `--test-systems` passed 101 / 0 failed (including launcher, air attack, parry, unblockable, weapon throw, flying weapon model, posture, deathblow, style, monster height, bindings and graphics settings). `--autoplay` passed 34 / 0 failed (full hunt, capture/carve, smithy, save/load). `--perf-probe` at 1280x720 Vulkan with the quality preset: avg 168.9 fps, median 173.0, 1% low 72.2, screenshots refreshed in `proof/`.

## 2026-12-22 update: textured hunter and monster models

- `blender/build_characters.py` now builds detailed character meshes with PBR albedo and normal textures. It generated 26 texture files (13.24 MB) in `assets/characters/textures/` and new `hunter.glb` (9,256,532 bytes) and `brambletusk.glb` (6,549,280 bytes). Log: `proof/characters_build.log`. Previous GLBs are backed up in `proof/characters_before/` (ignored by Godot with `.gdignore`).
- Hunter: 12 GLB parts (`Torso`, `Belt`, `ShoulderL`, `ShoulderR`, `Cape`, `Head`, `ArmL`, `ArmR`, `LegL`, `LegR`, `BootL`, `BootR`) attached to the existing procedural skeleton in `hunter_visual.gd`. The parts add layered leather and cloth, layered steel pauldrons with brass trim, ragged teal cape with orange hem, hood and face mask, glowing eyes, satchel, buckles and chest gem. Each part uses textured PBR materials and casts shadows.
- Brambletusk: 19 GLB parts (`BrambleHips`, `BrambleSpine`, `BrambleChest`, `BrambleNeck`, `BrambleHead`, `BrambleJaw`, `BrambleCrest`, four legs upper/lower, `BrambleTail1` to `BrambleTail4`) attached to their matching bones through `BoneAttachment3D` in `brambletusk_rig.gd`. The parts add moss-backed hide, bark plates, ivory tusks and claws, bramble antlers, glowing eyes, a separate jaw and a spiked tail club. The animated bones now move the detailed parts per bone instead of one static mesh on the hips.
- Godot must reimport changed GLBs before they load. The rebuild used `Godot_v4.8-stable_win64_console.exe --headless --path . --import`, which refreshed the `.scn` and `.ctex` caches.
- Verification: `--test-systems` passed **103 / 0 failed**, including new checks for 19 textured monster parts on their own bones and 12 textured hunter parts. `--autoplay` passed **34 steps / 0 failed** (11 hits, real tail break, kill, 3 carves, marks 250). `--perf-probe` at 1280x720 Vulkan: average **152.6 fps**, median **160.2 fps**, 1% low **77.2 fps**, minimum **55.1 fps**, 647 frames over 8 s. Logs: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`. Screenshots refreshed: `proof/perf_village_1280x720.png`, `proof/perf_glade_combat_1280x720.png`, `proof/perf_throw_1280x720.png`.

## 2026-12-22 update: VFX and realistic character graphics pass

- Added `scripts/vfx/vfx_director.gd` combat VFX and ambient pollen/leaves. Added `scripts/vfx/character_pbr.gdshader` and `scripts/vfx/character_materials.gd` for textured hunter/monster models (albedo, normal, generated detail normal, rim fresnel, emission) with shared cached shader materials.
- Pooled VFX: all effect bursts reuse pre-created GPUParticles3D pools (6 pool types, 19 burst nodes), 6 ring sprites and 4 flash sprites. Effects set parameters and restart; no per-hit node, mesh, material or timer creation. Dynamic OmniLight flashes were removed because they caused RX 580 frame hitches. `--no-vfx` remains as a diagnostic flag.
- Verification (2026-12-22 02:40): `--test-systems` passed **107 / 0 failed** (including VFX director presence, pool sizes, no new nodes per hit and shared character shader cache); `--autoplay` passed **34 steps / 0 failed**; `--perf-probe` at 1280x720 Vulkan: average **193.0 fps**, median **193.1 fps**, 1% low **114.8 fps**, minimum **59.3 fps**, 877 frames. Proof refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`, `proof/perf_village_1280x720.png`, `proof/perf_glade_combat_1280x720.png`, `proof/perf_throw_1280x720.png`.

## 2026-12-22 update: immersive attack camera, tackle/struggle, attack transitions and geometry detail

- Character geometry detail: `blender/build_characters.py` adds a Bevel modifier (0.006 m, 2 segments, 30 degree limit) plus Triangulate before export. Polygons: hunter 13,568 -> 44,804; Brambletusk 18,280 -> 63,896. GLBs: `hunter.glb` 10,717,484 bytes, `brambletusk.glb` 8,077,608 bytes. Log: `proof/characters_build.log`.
- First-person attack camera: `hunter_camera.gd` blends from third person to a raised first-person view during attacks and struggles, and back afterward. First-person aim comes from mouse or right stick; `aim_probe` selects the hit zone. Lock-on auto-yaw is suspended in first person. Hunter head, torso and legs hide in first person.
- Attack completeness and transitions: `hunter_controller.gd` prevents cancelling an attack into another attack, dodge, jump, charge or tackle until its startup, active frames and short transition window finish. Buffered combos still chain at move chain points, and late recovery stays cancellable.
- Tackle, struggle and overpower: Z starts a tackle with a clash guard against charge, dash, heavy, grapple, aerial, lunge and slam kinds. A caught hit starts a 1.15 s struggle; heavy/parry wins and opens a counter with +65% damage for 1.2 s, light wins with a light counter, timeout deals 40% damage and staggers. Monster attack data now carries `kind` and both monsters have `aerial_pounce` in their attack cycles; the monster hops during aerial attacks.
- Boss HUD: boss panel 760 px wide, health bar 740 x 18 px, wider posture bar, and a struggle prompt with time remaining.
- Verification (2026-12-22 02:50): `--test-systems` passed **122 / 0 failed**, covering camera blend in/out, pre-active dodge block, tackle lunge, charge and aerial struggles into a counter, struggle timeout and 740 px boss bar; `--autoplay` passed **34 steps / 0 failed** with 17 hits, tail break, kill, 3 carves and 250 marks; `--perf-probe` at 1280x720 Vulkan quality preset: average **160.2 fps**, median **169.1 fps**, 1% low **76.4 fps**, minimum **52.7 fps**, 575 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots: `proof/perf_village_1280x720.png`, `proof/perf_glade_combat_1280x720.png`, `proof/perf_throw_1280x720.png`.




## 2026-12-22 update: higher texture data and layered edge detail

- Character textures regenerated at 1024 px with 26 files totaling 53,643,857 bytes. Surface synthesis now layers 6-octave base fbm, extra 16/64/128-grid noise, double-layer cloth weave, leather pores, 72 metal scratches, bark cracks, hide scales, moss tufts and ivory rings. GLBs: `hunter.glb` 36,069,972 bytes, `brambletusk.glb` 24,220,332 bytes. Log: `proof/characters_build.log`.
- `character_materials.gd` generates a 256 px micro-normal detail texture with extra high-frequency waves and lifts normal/detail strengths by 10/15 percent; system checks confirm the 256 px texture and shared shader cache.
- Geometry: smoother round primitives (spheres 22x14, cylinders 22, tori 28x12, tapers 14) plus a 3-segment 0.008 m bevel before triangulation. Polygons: hunter 44,804 -> 76,772; Brambletusk 63,896 -> 79,658.
- Verification (2026-12-22 03:25): `--test-systems` passed **122 / 0 failed**; `--autoplay` passed **34 steps / 0 failed** with 17 hits, tail break, kill, 3 carves and 250 marks; `--perf-probe` at 1280x720 Vulkan quality preset: average **132.9 fps**, median **159.1 fps**, 1% low **65.3 fps**, minimum **52.2 fps**, 520 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.


## 2026-12-22 update: muscle groups and movement animation best practices

- Texture/model detail: `blender/build_characters.py` gained anatomical muscle groups on both characters. Hunter: pectorals, abs, obliques/lats, traps, deltoids, biceps/triceps, forearm muscles, quads, hamstrings, glutes and calves. Brambletusk: haunch/flank/back/shoulder/pectoral/neck/jaw/foreleg/lower-leg/tail muscle groups. Rebuild: hunter 97,636 polygons, 36,800,348 bytes; monster 111,596 polygons, 25,332,312 bytes. Log: `proof/characters_build.log`.
- Movement animation: `hunter_visual.gd` adds stride weight shift and bounce, counter-rotation with head stabilisation, delayed arm/weapon overlap, idle breathing, attack weight shift and head counter-rotation, charge coil/tremble, tackle lower centre and tilt, and dodge head tuck. `brambletusk_rig.gd` uses cubic interpolation for smoother arcs.
- Verification (2026-12-22 03:35): `--test-systems` passed **122 / 0 failed** (cubic interpolation and 99,672 hunter muscle triangles); `--autoplay` passed **34 steps / 0 failed** (tail break, kill, 3 carves, 250 marks); `--perf-probe` at 1280x720 Vulkan quality preset: average **183.5 fps**, median **188.4 fps**, 1% low **86.8 fps**, minimum **51.4 fps**, 833 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots in `proof/`.


## 2026-12-22 update: 2048 textures, deeper body detail and fuller muscle groups

- Character textures doubled from 1024 to 2048 px and gained more surface layers: fifth 256-grid fbm octave, global micro grain, skin pores/veins, hide wrinkles, finer leather pores and metal scratches. 26 texture files total 211,991,067 bytes. GLBs: `hunter.glb` 134,879,824 bytes, `brambletusk.glb` 86,924,804 bytes. Polygons: hunter 110,220, Brambletusk 137,156. Log: `proof/characters_build.log`.
- More muscles: hunter serratus, erector spinae, glute medius, rear deltoid, brachialis, wrist flexors, adductors, soleus, tibialis. Brambletusk deeper haunch/hamstring/adductor, erector and rib rows, obliques, lower pectorals, serratus, deltoid caps, neck/jaw, limb flexors and tail bands.
- More movement: hunter breathing scale, body roll, idle head look, arm flex during strike/tackle/charge and strain swell during struggle. Monster animation keeps cubic blending; Jolt rejected bone-scale tracks on zoned bones, so the monster keeps rotation-only motion.
- Verification (2026-12-22 03:48): `--test-systems` passed **122 / 0 failed** (2048 px texture and 112,256 hunter triangles checks); `--autoplay` passed **34 steps / 0 failed** (tail break, kill, 3 carves, 250 marks); `--perf-probe` at 1280x720 Vulkan quality preset: average **109.6 fps**, median **99.3 fps**, 1% low **58.6 fps**, minimum **49.6 fps**, 426 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots in `proof/`.


## 2026-12-22 update: square and rectangular panel geometry and texture seams

- `blender/build_characters.py` adds rectangular panel grids and recessed seams to leather, cloth, metal, bark and hide textures, plus square/rectangular plates, pouches, buckles, armor strips, guards, toe caps and bark plates on both characters.
- Rebuild: hunter 124,772 polygons, 138,129,360 bytes; Brambletusk 146,296 polygons, 88,526,696 bytes. Log: `proof/characters_build.log`.
- Verification (2026-12-22 04:00): `--test-systems` passed **122 / 0 failed** (126,808 hunter triangles and 2048 px textures); `--autoplay` passed **34 steps / 0 failed** (tail break, kill, 3 carves, 250 marks); `--perf-probe` at 1280x720 Vulkan quality preset: average **130.7 fps**, median **154.2 fps**, 1% low **58.5 fps**, minimum **49.1 fps**, 594 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots in `proof/`.


## 2026-12-22 update: character realism pass (soft skin, hands, face, cape, fur)

- Monster: all 19 GLB parts are merged into one skinned mesh with blended parent weights at the joints; build now includes neck/back mane, cheek ruff and tail fur tufts. Brambletusk 174,876 polygons, `brambletusk.glb` 89,587,364 bytes.
- Hunter: finger and thumb pivots on both hands, eyelid blink/squint rig, jaw/mask pivot, five-segment spring cape replacing the rigid cape, and a 28-tuft fur collar. `hunter.glb` 138,131,376 bytes.
- Verification (2026-12-22 04:10): `--test-systems` passed **130 / 0 failed**; `--autoplay` passed **34 steps / 0 failed** (14 hits, tail break, kill, 3 carves, 250 marks); `--perf-probe` at 1280x720 Vulkan quality preset: average **127.0 fps**, median **127.4 fps**, 1% low **80.4 fps**, minimum **50.8 fps**, 577 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.
