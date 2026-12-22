# Niblit Hunt (working title)

Original hunting-action vertical slice. Godot 4.8, Forward+ Vulkan, Jolt Physics.
Runs as a Godot project on Windows with an AMD Radeon RX 580 profile.

## Run

Use `Play Game.bat`, or run:

```bat
Godot_v4.8-stable_win64.exe --path . --rendering-driver vulkan
```

## Proofs

- System checks: `proof/selftest_raw.log` (101 passed, 0 failed)
- Scripted playthrough: `proof/playthrough.log` (34 passed, 0 failed)
- FPS report: `proof/perf_report.json` (quality preset: avg 168.9 fps, 1% low 72.2 fps)
- Blender build log: `proof/blender_brindlewatch.log`

## Docs

- `docs/DESIGN.md`
- `docs/CONTROLS.md`
- `docs/PROOF.md`
