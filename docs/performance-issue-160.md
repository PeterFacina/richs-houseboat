# World rendering optimization benchmark (issue 160)

## Method

`tools/Benchmark-WorldRendering.ps1` runs the PR #159 performance harness twice per mode. Each standalone Godot 4.7.2 Compatibility launch builds the current game world, moves the player camera to the same downtown view, disables player physics so it remains stationary, warms up for 130 frames, and records 300 frames. The harness disables VSync and rejects runs unless both the physical window and 3D viewport match the requested resolution. The PowerShell runner isolates `APPDATA` and `LOCALAPPDATA` under `.runtime` so these diagnostics do not change the user's Godot settings.

Environment: Windows, Godot 4.7.2 Compatibility renderer, NVIDIA GeForce RTX 5070 Ti, 1920×1080. The baseline skips only static BoxMesh batching; the graphics Performance preset and all other scene and render settings are identical.

## Results

| Run | Mode | Median frame time | p95 frame time | Median draw calls | Scene nodes |
|---|---|---:|---:|---:|---:|
| 1 | Baseline | 13.89 ms | 15.60 ms | 4,009 | 26,617 |
| 1 | Optimized | 13.36 ms | 15.72 ms | 3,610 | 24,919 |
| 2 | Baseline | 15.34 ms | 20.01 ms | 4,009 | 26,617 |
| 2 | Optimized | 13.32 ms | 14.72 ms | 3,610 | 24,919 |

Across the two runs, the mean of the per-run median frame times fell from 14.62 ms to 13.34 ms (8.8%). Median draw calls fell 10.0%, scene node count fell 6.4%, and process RAM fell from about 962 MB to 946 MB. The p95 frame time was 14.5% lower across the two-run means. The first run's p95 did not improve, so the result is reported as two paired runs rather than a claim about every frame.

The scene contained 3,429 BoxMesh nodes among 6,166 MeshInstance3D nodes. The batcher converted 1,864 eligible opaque static boxes into 166 spatial MultiMesh batches. It reuses each source material and preserves per-instance transforms, shadow settings, material overlays, and graphics groups. Batches are limited to 24 m spatial cells so view culling and the graphics distance controls keep a local origin. Unclassified batches use the `static_prop` graphics group and the existing props distance settings; boxes with scripts, owners, children, custom bounds, transparency, or non-generated names remain untouched.

A second single-pair check at 2560×1440 measured 14.95→13.77 ms median frame time (7.9% lower), with draw calls and node counts unchanged at 4,009→3,610 and 26,617→24,919.

## Checks and limitations

- The requested window and 3D viewport both measured 1920×1080, with VSync disabled, for every accepted run.
- The benchmark scene loaded and completed 300-frame samples with batching enabled and disabled.
- The standalone game launcher points at this task worktree and the shared Godot 4.7.2 build.
- Godot prints Compatibility shader initialization `err != OK` messages from `shader_gles3.cpp:802` on launch in this Windows environment. They persisted through successful runs; no script parse/runtime error or rejected audit was recorded. GPU driver/shader-cache internals were not changed.
- The benchmark captures a fixed downtown rendering view. Other positions and lower-end GPUs may show different frame-time gains; no multiplayer performance test was needed for this static world-rendering change.
