# Niblit Hunt â€” Phase 1 Vertical Slice Design

Working title: **Niblit Hunt** (Riyaad picks the real title). This is an original
hunting-action game. It uses no Capcom names, monsters, weapons, music, maps or
assets. Genre mechanics (hunt, carve, craft, stamina, sharpness, combos) are
built from scratch.

## 1. Before state

- There is no Niblit hunt game yet. `D:\NiblitAIOS\repositories\niblit-hunt` is a
  new folder, separate from the Niblit git repos. Nothing is committed or pushed.
- Installed tools: Godot 4.8 stable and Blender 4.5.17 LTS. The PC has an AMD
  Radeon RX 580 and an Xbox controller.
- The existing sky-city world runs at 1280x720 on the RX 580 with MSAA off and
  directional shadows disabled. This slice starts from the same low-cost profile.
- Godot export templates are not installed on this PC. The slice runs as a Godot
  project through `Play Game.bat`; it is not an exported `.exe`.

## 2. Wanted state (phase 1 slice)

One seamless open map with the village hub **Brindlewatch** and the hunt zone
**Mossfang Glade**, joined by a trail with no loading screens. A third-person
hunter with modern movement, two original weapons, and one large original
monster, **Brambletusk**, with a full hunt loop:

1. Take *The Brambletusk Menace* from the quest board.
2. Take provisional supplies from the supply box.
3. Walk or vault along the trail into the glade.
4. Fight Brambletusk: dodge telegraphed attacks, chain combos, break its tail,
   push it into rage, then kill it or trap and capture it when it limps.
5. Carve the carcass (or collect the capture bonus).
6. Return to the village, claim the reward, and forge the **Tempered
   Mirecleaver** and **Bramblehide Mail** at the smithy.
7. Save, reload, and keep the new gear, items, marks, and quest state.

Performance target: 60 fps at 1280x720 on Vulkan with the RX 580 using the
high-quality preset (MSAA 4x, TAA, 4096 sun shadows, SSAO, SSR, volumetric fog,
HDRI sky, ACES). Proof: a Godot FPS probe with screenshots and a scripted
end-to-end playthrough log.

## 3. Method

### Engine and rendering profile

- Godot 4.8, Forward+ (Vulkan), Jolt Physics (`physics/3d/physics_engine`).
- 1280x720 viewport, MSAA 4x, TAA on, debanding on, 8x anisotropic texture
  filtering. The sun casts 4096 4-split soft shadows. HDRI sky (`sky_day_1k.hdr`)
  drives ambient light and reflections. ACES tonemap, SSAO, SSR, glow, depth fog
  and volumetric fog are on. SDFGI stays off for stable 60 fps on the RX 580.
- Set materials use normal maps, tuned roughness and a light clearcoat on damp
  stone, wood and mud. Distant lights stay unshadowed to save GPU time.
- The world is authored in Blender and exported to GLB. It uses CC0 textures and
  CC0 prop models from Poly Haven. The GLB is loaded at runtime with
  `GLTFDocument`, so no editor import step is needed.
- World geometry, props, and colliders are built once at load. No loading
  screens: the village and glade live in the same scene tree.
- The hunter and monster use detailed Blender-built GLB models with PBR albedo
  and normal textures. Their rigs, skinning, animation, and hit zones remain
  real systems.
- Character art source is `blender/build_characters.py`. It generates 26 tileable
  albedo/normal textures under `assets/characters/textures/` (leather, cloth,
  brushed metal/brass, hide, moss, bark, ivory, claw) and exports
  `hunter.glb` and `brambletusk.glb`.
- The hunter is 12 named parts (Torso, Belt, ShoulderL/R, Cape, Head, ArmL/R,
  LegL/R, BootL/R) attached to the procedural hunter skeleton. Detail includes
  layered leather/cloth, riveted steel pauldrons, a ragged teal cape with orange
  trim, hood and face mask, glowing eyes, satchel, brass buckles and a glowing
  chest gem.
- Brambletusk is 19 bone-local parts (hips, spine, chest, neck, head, jaw, crest,
  four legs upper/lower, tail 1-4) mapped to the 19-bone rig. Detail includes
  moss-backed hide, bark plates, ivory tusks and claws, bramble antlers, glowing
  eyes, a separate jaw and a four-part tail with a spiked club. Every part
  follows its own bone in all animation clips.

### Structure (phase 2 can add content without rewrites)

| Area | Files | Purpose |
| --- | --- | --- |
| Data | `data/*.json` | Weapons and movesets, items, armour, monster stats and attacks, quests, recipes. |
| Autoloads | `autoload/game_data.gd`, `game_state.gd`, `input_setup.gd` | Data loading and inheritance, inventory/equipment/quest/craft/save state, input map. |
| Hunter | `scripts/player/hunter_controller.gd`, `hunter_camera.gd`, `hunter_visual.gd`, `blender/build_characters.py` | State machine, movement, combos, i-frames, camera, textured GLB body parts on the procedural skeleton, weapon poses. |
| Monster | `scripts/monster/monster.gd`, `brambletusk_rig.gd`, `blender/build_characters.py` | AI state machine and attack logic; 19-bone skeleton, textured bone-local GLB parts, animation clips, hit zones. |
| World | `scripts/world/*.gd`, `scripts/world/blender_set.gd` | Seamless village + glade builder, interactables, quest board, smithy, supply box, vault, climb, trap, carve points, Blender set loader. |
| UI | `scripts/ui/game_ui.gd` | HUD, boss bar, damage feedback, quest board, smithy, supply box, pause, controls screen. |
| Proof | `scripts/dev/*.gd`, `proof/` | Scripted playthrough, system checks, Vulkan FPS probe, logs and screenshots. |
| Assets | `blender/build_brindlewatch.py`, `assets/world/brindlewatch_set.glb`, `assets/kit/manifest.json` | Blender source, exported GLB, CC0 asset manifest. |

### Hunter controller

States: FREE, ATTACK, SPECIAL_CHARGE, DODGE, ITEM, STAGGER, CLIMB, VAULT, CARVE,
DEAD. Movement is camera-relative with acceleration. Sprint is hold Shift/LB or
double-tap forward; stamina drains while sprinting and regenerates after a short
delay. Dodge costs stamina, moves in the input direction (or backsteps with no
input), and has i-frames only in the early part of the roll. Attacks have
startup, active, and recovery windows. Light and heavy inputs buffer into
combo chains at each move's `chain_at` point. Dodge cancels attacks from late
startup onward. Items (heal, sharpen, trap, lull pod) use real channel times and
are interrupted by damage. Vault interpolates an arc over a low obstacle.
Climb moves on a marked ladder with stamina drain and mantles at the top.

### Weapons (data-driven movesets)

| Weapon | Class | Reach / speed | Light chain | Heavy chain | New finisher |
| --- | --- | --- | --- | --- | --- |
| Mirecleaver | Greataxe | 3.3 m, slower | Reed Cut -> Backswing -> Rootsplitter | High Guard -> Earthfall | **Ridgebreaker Charge**: hold, then long dash with super armour and up to 220 base damage. |
| Thornhook Pair | Dual blades | 2.2 m, fast | Hook Jab -> Cross Rake -> Rising Hook | Twin Cleave -> Whirlfang (360Â°) | **Riptalon Rush**: short charge, then a multi-hit dash flurry. |

Sharpness is per weapon: Keen (>=60%), Honed (>=30%), Dull (>0%), Blunt (0%).
Hits spend sharpness. Whetstones restore it after a 2.0 s channel. The Tempered
Mirecleaver is an upgrade entry that inherits the base moveset and changes only
data (damage, sharpness, trail colour).

### Monster

Brambletusk is a rigged beast built from Godot primitives. A `Skeleton3D` with
19 bones drives a skinned mesh. An `AnimationPlayer` holds clips for idle, walk,
limp, roar, lunge, slam, tail sweep, stagger, trapped, and dead. Attacks are
data-driven and telegraphed with ground warning shapes before their active
window.

AI state machine: ROAM -> NOTICE -> CHASE -> ATTACK -> (recovery) -> CHASE.
Cross-cutting states: STAGGER, RETREAT (limp at <=22% health), TRAPPED,
CAPTURED, DEAD. Rage starts at <=55% health: red eyes, faster movement, shorter
telegraphs and cooldowns, +25% damage. The tail is a breakable part with its own
HP; breaking it removes the tail hit zone and Tail Sweep, spawns a severed-tail
carve point, and staggers the monster. Capture: when limping, lure it into a
Snare Trap, then land two Lull Pods. Kill: carve the carcass three times.

Hit zones are `Area3D` spheres on bones: head (x1.55), body (x1.0), tail (x0.8).
Player attacks query those areas with Godot's physics space, pick the nearest
zone in the weapon arc, and apply zone damage, knockback, hit-stop, camera
shake, stagger build-up, and a damage number.

### World and loop

- Blender set: terrain, village plaza and trail, four thatched huts, north gate,
  quest board, supply chest, smithy forge, fallen log, glade arch, cliff ring,
  monster den, standing stones, trail props, and downloaded CC0 props.
- Brindlewatch: plaza, huts, campfire, palisade gate, quest board, supply box,
  smithy with forge, and a scout ladder that demonstrates climbing and mantling.
- Trail: a fallen log blocks the path and is crossed with the vault action.
- Mossfang Glade: arena ringed by cliffs, ancient stones, pond, monster den, and
  a carved exit back to the trail. The monster roams here from game start.
- Loop state lives in `GameState`: quest status (`available` -> `active` ->
  `complete` -> `turned_in`), inventory, marks, owned gear, equipped gear,
  sharpness, supply claim, and save file.

### Controls and UI

Keyboard/mouse and Xbox gamepad bindings are registered at runtime by
`input_setup.gd`. The full list is in `docs/CONTROLS.md` and in the in-game
controls screen (F1 / Back). Menus pause the scene and support D-pad/stick
focus, A to confirm, and B/Esc to close.

### Proof plan

1. Headless system checks: data integrity, input bindings for both device types,
   combo/move math, sharpness tiers, save/load round trip, crafting costs.
2. Headless scripted playthrough (`--autoplay`) on the real main scene: it
   drives the real hunter controller through real input actions and the real UI
   handlers from spawn to save/reload, and writes `proof/playthrough.log`.
3. Real rendered Vulkan FPS probe at 1280x720 on the RX 580 (`--perf-probe`):
   records average, 1% low and minimum FPS during village and live combat, and
   saves screenshots with the FPS counter in `proof/`.
4. Capture path check: trap + two Lull Pods on a limping monster.

## 4. Scope limits for phase 1

- One village, one hunt zone, one monster, two base weapons, one weapon upgrade,
  one armour upgrade, one quest. Data files are ready for more of each.
- No audio, online play, multiple save slots, controller remapping UI, or
  crafted weapon models beyond data-driven Mirecleaver variants.
- Phase 2 can add monsters by adding rig scripts + JSON rows, zones by adding
  builders, and weapons by adding JSON movesets + a visual builder branch.

## 5. Real systems and placeholders

| Item | Status |
| --- | --- |
| Quest board, supplies, smithy, crafting, quest turn-in, save/load | Real systems, used by the playthrough. |
| Movement, sprint, stamina, dodge i-frames, climb, vault, item channels | Real systems, checked. |
| Two weapons, light/heavy chains, charge-dash finishers, sharpness | Real data-driven systems, checked. |
| Monster AI, four telegraphed attacks, hit zones, tail part break, rage, retreat, death, carving | Real systems, checked. Trap and two-pod capture is real and checked. |
| Jolt collision, knockback, hit-stop, camera shake, damage numbers | Real. |
| Village and hunt-zone terrain, buildings and props | Built in Blender with CC0 textures and props, exported and loaded in Godot. |
| Hunter model and monster model | **Blender-built textured GLB art.** 12 hunter parts and 19 monster bone-local parts with PBR albedo/normal textures; skeleton, skinning, animation and hit zones are real. |
| UI and font | **Placeholder Godot UI.** Functional, but not final art. |
| Audio | **Not present.** |
| Xbox pad | Bindings and controls screen are present and checked in code. A physical pad was **not** driven in the automated run. |

## 6. Proof summary

- System checks: `130 passed, 0 failed` (`proof/selftest_raw.log`).
- Scripted playthrough: `34 checks, 0 failed`, `14` landed hits, real tail
  break, `3` carves, one forge, save and reload, no scene change, seamless
  travel (`proof/playthrough.log`).
- FPS probe: Radeon RX 580, Vulkan, 1280x720, quality preset on (MSAA 4x, TAA,
  4096 sun shadows, SSAO, SSR, volumetric fog, HDRI sky, ACES), Jolt, average
  `127.0 fps`, 1% low `80.4 fps`, median `127.4 fps`, 577 frames
  (`proof/perf_report.json`, `proof/perf_village_1280x720.png`,
  `proof/perf_glade_combat_1280x720.png`, `proof/perf_throw_1280x720.png`).
- Blender set: 232 meshes, 194,050 polygons, 30.2 MB GLB, 138 Jolt trimesh
  colliders (`proof/blender_brindlewatch.log`).

## 2026-12-22 update: hybrid combat, taller monster, Blender village fix

- Village render: `blender/build_brindlewatch.py` `box()` treated `size[1]` (height) as horizontal Blender Y and `size[2]` (depth) as vertical Z. The exported set had `VIS_PlazaPath` as a 6.5 m tall wall and `COL_HutDoor` as a 0.22 m tall, 2.16 m deep slab. Fixed the axis swap and rebuilt `assets/world/brindlewatch_set.glb` with Blender 4.5.17. Verified in the new GLB: `VIS_PlazaPath` is 5.2 x 0.02 x 6.5 m at y 0.04-0.06, `COL_HutDoor` is 1.09 x 2.16 x 0.66 m at y 0.04-2.20, and `VIS_Trail_00` is flat at y 0.03-0.05.
- Monster height: `monster.gd` scales the Brambletusk rig uniformly by 1.35 and matches the collision capsule (radius 2.025, height 4.05, centre y 2.025), blob shadow radius (2.835) and interact radius (4.0). Jolt-safe uniform scale; no shape-scale errors.
- Hybrid combat: added launcher / air light / air heavy moves to both weapons. Rising Cut / Rising Fang launch the monster; air attacks follow the launcher chain; weapon throw sends a spinning weapon model to the target and recalls it to the hand; timed heavy parry negates damage and adds 38 posture; full posture breaks the monster and opens a Deathblow (E / A); style rank D-SSS rises from varied moves and decays after 2.5 s. HUD shows STYLE and POSTURE bars; controls screen and docs updated. Gamepad bindings added for launcher (RT), weapon throw (Back/View) and controls (Share/Pause menu).
- Realistic graphics pass: HDRI sky, ACES tonemap, MSAA 4x, TAA, debanding, 4096 4-split sun shadows, SSAO, SSR, glow, volumetric fog, 8x anisotropic filtering, and tuned PBR materials (normal scale, roughness, damp clearcoat). The Blender set visuals now cast sun shadows. SDFGI was tested at 141 fps average but caused frame spikes; it stays off for stable 60 fps.
- Verification (2026-12-22 02:00): `--test-systems` passed 101 / 0 failed (including launcher, air attack, parry, unblockable, weapon throw, flying weapon model, posture, deathblow, style, monster height, bindings and graphics settings). `--autoplay` passed 34 / 0 failed (full hunt, capture/carve, smithy, save/load). `--perf-probe` at 1280x720 Vulkan with the quality preset: avg 168.9 fps, median 173.0, 1% low 72.2, screenshots refreshed in `proof/`.


## 2026-12-22 update: VFX pass and character PBR shader

- `scripts/vfx/vfx_director.gd`: combat VFX for hit sparks, part breaks, enrage flame streaks, attack telegraphs, slam dust/stones, parry flash/sparks, hurt, dodge trail/dust and death; ambient pollen and drifting leaves.
- Character graphics: `scripts/vfx/character_materials.gd` upgrades textured GLB materials to `scripts/vfx/character_pbr.gdshader` with albedo, normal, generated detail normal, rim fresnel and emission. Shader materials are cached and shared across identical surfaces (13 shared shader materials in system checks).
- Pooled VFX: all effect bursts reuse pre-created GPUParticles3D pools (6 pool types, 19 burst nodes), plus 6 pooled ring sprites and 4 pooled flash sprites. Effects set parameters and restart; no per-hit node, mesh, material or timer creation. Dynamic OmniLight flashes were removed because they caused RX 580 frame hitches.
- Verification (2026-12-22 02:40): `--test-systems` passed **107 / 0 failed** (vfx presence, pool sizes, no new nodes per hit, shared character shader cache); `--autoplay` passed **34 steps / 0 failed**; `--perf-probe` at 1280x720 Vulkan with the quality preset: average **193.0 fps**, median **193.1 fps**, 1% low **114.8 fps**, minimum **59.3 fps**, 877 frames. Logs: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`; report: `proof/perf_report.json`; screenshots refreshed in `proof/`.

## 2026-12-22 update: immersive attack camera, tackle/struggle, attack transitions and geometry detail

- Geometry detail: `blender/build_characters.py` now runs a curve/edge bevel pass (0.006 m, 2 segments, 30 degree angle limit) and triangulates the new faces before export. Polygon counts grew from 13,568 to 44,804 on the hunter and from 18,280 to 63,896 on Brambletusk. New GLBs: `hunter.glb` 10,717,484 bytes, `brambletusk.glb` 8,077,608 bytes. Log: `proof/characters_build.log`; reimported with Godot `--headless --path . --import`.
- Live action camera: `hunter_camera.gd` blends between third person (5.5 m spring arm) and first person (0.10 m, raised eye, wider pitch, +9 degree FOV) while attacking or struggling. In first person, mouse/right stick aim drives `aim_probe` so the strike can choose head, body or tail hit zones; lock-on auto-yaw pauses so the player keeps aim control. The hunter visual hides head, torso and legs in first person to prevent clipping.
- Attack transitions: `hunter_controller.gd` gates new attacks, dodges, jumps, charge finishers and tackles until the current attack finishes startup, active frames and a short transition window. Buffered combos still chain at each move's chain point, and late recovery remains cancellable so combos stay fluid.
- Tackle and struggle: Z triggers a forward tackle with a short clash guard (0.05 s to 0.34 s). Incoming charge, dash, heavy, grapple, aerial, lunge or slam hits during the guard start a timed struggle instead of dealing damage. Heavy/parry input during the struggle wins immediately, adds monster posture and grants a 1.2 s counter buff (x1.65 damage) into a counter attack; light input wins with a light counter. A timeout costs 40 percent damage and staggers the hunter. Monster attacks now carry `kind` fields, and Brambletusk and Thornback gained an `aerial_pounce` attack with a real hop arc in `monster.gd`.
- Boss HUD: boss panel widened to 760 px, health bar to 740 x 18 px, posture bar filled in the wider panel, and a live struggle prompt shows the remaining struggle time and the parry/attack inputs.
- Verification (2026-12-22 02:50): `--test-systems` passed **122 / 0 failed** (new camera, transition gate, tackle/struggle/counter/timeout, aerial data and boss bar width checks); `--autoplay` passed **34 steps / 0 failed** with 17 hits; `--perf-probe` at 1280x720 Vulkan: average **160.2 fps**, median **169.1 fps**, 1% low **76.4 fps**, minimum **52.7 fps**, 575 frames. Logs: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`; report `proof/perf_report.json`; screenshots refreshed in `proof/`.





## 2026-12-22 update: higher texture data and layered edge detail

- Texture data: `blender/build_characters.py` raised generated texture size from 512 to 1024 and expanded the surface synthesis: 6-octave base fbm, extra mid and micro octaves at 16, 64 and 128 grids, double-layer cloth weave, finer leather pores, 72 metal scratches with micro grain, two-scale bark cracks, hide scales, moss tufts and layered ivory rings. 26 textures now total 53,643,857 bytes (up from 13.24 MB). GLBs: `hunter.glb` 36,069,972 bytes and `brambletusk.glb` 24,220,332 bytes.
- Godot character shader: `character_materials.gd` now generates a 256 px micro-normal texture with two extra high-frequency waves, and raises the normal and detail normal strengths by 10 and 15 percent while keeping the shared material cache.
- Edge and roundness detail: default sphere segments/rings rose from 16x10 to 22x14, cylinder segments from 16 to 22, torus from 20x8 to 28x12, and taper segments from 10 to 14. The Bevel pass now uses 0.008 m width and 3 segments before triangulation. Polygons rose from 44,804 to 76,772 on the hunter and from 63,896 to 79,658 on Brambletusk while preserving smooth curved surfaces.
- Verification (2026-12-22 03:25): `--test-systems` passed **122 / 0 failed** (new 256 px micro-normal check); `--autoplay` passed **34 steps / 0 failed** with 17 hits; `--perf-probe` at 1280x720 Vulkan: average **132.9 fps**, median **159.1 fps**, 1% low **65.3 fps**, minimum **52.2 fps**, 520 frames. Logs: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`; report `proof/perf_report.json`; screenshots refreshed in `proof/`.


## 2026-12-22 update: muscle groups and movement animation best practices

- Muscle shaping in `blender/build_characters.py`: the hunter now has pectorals, abdominal rows, obliques/lats, trapezius, deltoids, biceps, triceps, brachioradialis, forearm extensors, quadriceps (three heads), hamstrings, glutes and gastrocnemius/calf groups. Brambletusk now has haunch, flank, back, shoulder, pectoral, neck, jaw masseter, foreleg biceps/triceps, lower-leg and tail muscle groups. These add layered forms over the existing rounded shapes and textures.
- Meshes rebuilt with Blender 4.5.17: hunter 97,636 polygons, `hunter.glb` 36,800,348 bytes; Brambletusk 111,596 polygons, `brambletusk.glb` 25,332,312 bytes. Log: `proof/characters_build.log`; Godot cache refreshed with `--headless --path . --import`.
- Hunter movement: `hunter_visual.gd` now adds walk weight shift, vertical stride bounce, torso counter-rotation and head stabilisation, delayed arm/weapon follow-through, breathing at idle, attack weight shift into the strike, head counter-rotation during swings, coiled tremble during charge, lower centre of mass and torso tilt during tackle, and head tuck on dodge.
- Monster movement: `brambletusk_rig.gd` switches animation tracks from linear to cubic interpolation for smoother arcs and overlapping follow-through while keeping the existing anticipation and lag in each clip.
- Verification (2026-12-22 03:35): `--test-systems` passed **122 / 0 failed** (new cubic animation track check and hunter muscle triangle count 99,672); `--autoplay` passed **34 steps / 0 failed** with tail break, kill, 3 carves and 250 marks; `--perf-probe` at 1280x720 Vulkan quality preset: average **183.5 fps**, median **188.4 fps**, 1% low **86.8 fps**, minimum **51.4 fps**, 833 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.


## 2026-12-22 update: 2048 textures, deeper body detail and fuller muscle groups

- Textures doubled to 2048 px in `blender/build_characters.py`. Added a fifth 256-grid fbm octave, a global fine-grain layer, skin pores and vein relief, hide wrinkles, finer leather pores and metal scratches, and skin now uses its own surface branch. The 26 texture files total 211,991,067 bytes. GLBs: `hunter.glb` 134,879,824 bytes and `brambletusk.glb` 86,924,804 bytes. Polygons: hunter 110,220, Brambletusk 137,156. Log: `proof/characters_build.log`.
- Muscle detail extended: hunter adds serratus, erector spinae, glute medius, rear deltoid/rotator cuff, brachialis, wrist flexors, adductors, soleus and tibialis. Brambletusk adds deeper haunches, hamstrings, adductors, erector rows, ribs, obliques, lower pectorals, serratus, deltoid caps, neck muscles, jaw muscles, limb flexors and more tail bands.
- Movement detail: `hunter_visual.gd` now adds torso breathing scale, stride body roll, head idle look, arm muscle flex on strike/tackle/charge and strain swell in struggle. `brambletusk_rig.gd` keeps cubic interpolation for smoother motion arcs. Scaling skeleton bones that carry hit zones was rejected after Jolt reported body-scale errors, so no scale tracks are used on the monster skeleton.
- Verification (2026-12-22 03:48): `--test-systems` passed **122 / 0 failed** (new 2048 px albedo texture check; hunter muscle geometry now 112,256 triangles); `--autoplay` passed **34 steps / 0 failed** with tail break, kill, 3 carves and 250 marks; `--perf-probe` at 1280x720 Vulkan quality preset: average **109.6 fps**, median **99.3 fps**, 1% low **58.6 fps**, minimum **49.6 fps**, 426 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.


## 2026-12-22 update: square and rectangular panel geometry and texture seams

- Texture panels: `blender/build_characters.py` now lays rectangular panel grids into the surface generator for leather (5x4), cloth (8x6), metal (4x3), bark (5x4) and hide (6x4). Each panel has a thin recessed seam, a darker border and a beveled raised edge in albedo and normal height maps.
- Geometry plates: hunter received rectangular chest plates, belt pouches and brass side plates, shoulder armor strips, bracer and elbow plates, thigh/knee/shin plates, boot toe caps and heel plates, and face/visor blocks. Brambletusk received rectangular bark plates on the haunches, back, shoulders, chest, head, cheeks, hips and tail segments.
- Rebuilt with Blender 4.5.17 at 2048 px textures: hunter 124,772 polygons, `hunter.glb` 138,129,360 bytes; Brambletusk 146,296 polygons, `brambletusk.glb` 88,526,696 bytes. Log: `proof/characters_build.log`; Godot cache refreshed with `--headless --path . --import`.
- Verification (2026-12-22 04:00): `--test-systems` passed **122 / 0 failed** (hunter muscle/edge triangles now 126,808 and 2048 px textures confirmed); `--autoplay` passed **34 steps / 0 failed** with tail break, kill, 3 carves and 250 marks; `--perf-probe` at 1280x720 Vulkan quality preset: average **130.7 fps**, median **154.2 fps**, 1% low **58.5 fps**, minimum **49.1 fps**, 594 frames. Logs refreshed: `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.


## 2026-12-22 update: character realism pass (soft skin, hands, face, cape, fur)

- Monster soft skin binding: `scripts/monster/brambletusk_rig.gd` now merges all 19 textured GLB parts into one skinned `ArrayMesh` with a real 19-bind `Skin`. Each part is transformed into model rest space by its bone rest transform. Vertices near a joint blend up to 45 percent toward the parent bone over a per-bone radius, so shoulders, elbows, hips, knees, neck, jaw and tail bend as soft flesh instead of rigid attached shells. A single material surface per shared shader material keeps 6 surfaces, 5 textured. The old rigid `BoneAttachment3D` GLB clones are no longer used.
- Monster fur: Blender `blender/build_characters.py` adds a mane of tapered hide/bark/moss tufts around the neck and back, cheek/head ruff tufts on both sides and tufts along every tail segment. Rebuild raised Brambletusk to 174,876 polygons and `brambletusk.glb` to 89,587,364 bytes; `hunter.glb` 138,131,376 bytes.
- Hunter hands: `scripts/player/hunter_visual.gd` adds wrist pivots with four fingers, a thumb and brass knuckle guards on each hand. Grip curl, wrist flex and thumb opposition change per state: relaxed grip in free move, tight squeeze on attacks, fists on tackle/dodge/deathblow, pinch on items, gripping strain in struggle, splay on stagger/death.
- Hunter face rig: eyelids are separate pivots over both eyes with a timed blink and state squint. A lower jaw/mask pivot opens for attacks, struggle, stagger and death, and returns to slow breathing in idle.
- Cloth physics: the rigid GLB cape is hidden and replaced by a five-segment cape chain with cloth texture, orange hem trim and brass clasps. Each segment is a damped spring targeting wind flutter, run speed, airtime and turn sway. The scarf tail remains animated.
- Fur collar: 28 tapered fur tufts in two rings around the neck and shoulders, with subtle wind sway tied to speed.
- Verification (2026-12-22 04:10): `--test-systems` passed **130 / 0 failed**, including 19-part soft-skinned mesh, five textured surfaces, all 19 bones and parent blend weights; hand rigs with 4 fingers and a thumb each; eyelids and jaw pivot; 5-segment cape chain; 28 fur tufts; live detail animation check for grip, squint, jaw and cape spring. `--autoplay` passed 34 steps / 0 failed (14 hits, tail break, kill, 3 carves, 250 marks). `--perf-probe` at 1280x720 Vulkan quality preset: average **127.0 fps**, median **127.4 fps**, 1% low **80.4 fps**, minimum **50.8 fps**, 577 frames. Logs refreshed: `proof/characters_build.log`, `proof/selftest_raw.log`, `proof/playthrough.log`, `proof/perf.log`, `proof/perf_report.json`; screenshots refreshed in `proof/`.
