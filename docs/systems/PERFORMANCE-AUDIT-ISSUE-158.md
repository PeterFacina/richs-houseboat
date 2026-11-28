# Performance audit follow-up — issue #158

Date: 2026-11-28
Baseline: `6d5df9df9d644ee425c463c6d9f9d108d5ba6b20` (`origin/main`)
Engine: Godot 4.7.2 stable, GL Compatibility / OpenGL 3.3
Measurement machine: NVIDIA GeForce RTX 5070 Ti, driver 610.88
Graphics: Performance, VSync off, 2× MSAA, 2,400 m camera far plane, 72 m directional-shadow range

## Findings

This issue is a broad performance audit, not one isolated gameplay defect. The reported roughly 21-second synchronous stall is reproducible in the direct-world profiling fixture: attaching `game_world.tscn` took **23.1–23.7 seconds** in four fresh runs with the default `show_loading_screen=false`. During that interval the fixture cannot render or respond.

The normal title-screen path behaves differently. `title_screen.gd::finish_loading()` requests the scene resource on a loader thread, then sets `show_loading_screen=true` before changing scenes. `game_world.gd::_ready()` passes a loading checkpoint into `DeepRiverMap.build()`, which yields between construction batches so the loading screen can draw. In a title-loading fixture, `add_child()` took **0.524 ms**, and the loading layer was removed after **65.8 seconds**. Thus the long world build is confirmed, but the 23-second no-yield stall belongs to the direct fixture; it is not an accurate description of the normal title-screen experience. The actual title flow keeps the UI responsive but still has a long startup wait.

`DeepRiverMap.build()` reads the full terrain and shoreline data, builds terrain tiles with triangle-mesh collision, scatters regional trees, sets up water and then constructs roads, buildings, properties and waterfront vegetation. The direct fixture's coarse terrain loop does not yield to a loading checkpoint because its checkpoint callable is empty. The timings confirm the total cost of that path, not a measured per-stage split.

At the end of the stationary sample the current-main world contained **26,794 nodes** and about **3,008–3,011 draw calls**. The graphics setting named Performance changes camera far distance, geometry visibility ranges, directional-shadow distance, water-grid density and Riverside detail distances. It does not unload the far terrain, its collision, remote forest batches, or other resident world systems. Visibility range controls rendering only. The Riverside grass streamer has its own nearby chunk lifecycle; it is opt-in and was not active in this baseline.

## Resolution samples

The included harness ran 300 rendered frames per sample, after 120 warm-up frames. It set and verified the physical window size. Values below are single-run results; two fresh runs were made at each requested output resolution.

| Output size | Run | Average FPS | Median ms | p95 ms | p99 ms | 1% low FPS | Max ms | Draws | Nodes | Active physics | RAM MiB | VRAM MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1920×1080 | 1 | 76.7 | 13.176 | 15.262 | 16.947 | 57.3 | 17.612 | 3,010 | 26,794 | 3 | 1,014.5 | 501.9 |
| 1920×1080 | 2 | 74.1 | 13.574 | 15.866 | 16.728 | 59.0 | 17.264 | 3,011 | 26,794 | 3 | 1,014.5 | 501.9 |
| 2560×1440 | 1 | 58.1 | 13.394 | 17.802 | 22.017 | 2.7 | 1,037.733 | 3,039 | 26,794 | 3 | 1,017.1 | 543.5 |
| 2560×1440 | 2 | 73.4 | 13.732 | 15.689 | 16.584 | 59.0 | 17.279 | 3,008 | 26,794 | 3 | 1,014.7 | 539.0 |

One 1440p sample contains a single 1.04-second frame; its repeat does not. The harness does not capture a timestamped event trace, so the cause is unknown. Do not treat its average FPS or 1% low as a stable 1440p estimate. The repeatable medians are similar across the two resolutions on this RTX 5070 Ti; this does not establish performance on the target GTX 1050 Ti or isolate GPU time.

For context, a title-loading 1280×720 run (one sample) kept the title flow's loading screen enabled: startup-to-loading-layer-removal was 65.8 seconds; the subsequent 300-frame stationary sample measured 13.164 ms median, 15.179 ms p95, 17.897 ms p99, 53.7 FPS worst-1%-average, and 19.174 ms maximum.

Godot's process and physics monitors reported 12.2–13.7 ms process medians and 3.9–4.1 ms physics medians in the 1080p/1440p samples. These aggregate monitor values do not identify which per-frame work caused a spike. Compatibility did not expose a reliable independent GPU-frame timer. Draws, node counts, RAM and VRAM are Godot monitor values.

## Supporting evidence and interpretation

Open draft PR [#151, World architecture audit and deterministic performance profiling](https://github.com/PeterFacina/richs-houseboat/pull/151) is the direct overlap. It contains a broader 720p/GTX 1050 audit and route/physics experiments. Its branch was based on `c9f523b`; the audited performance-sensitive files (`deep_river_map.gd`, `river_graphics.gd`, `river_crew.gd`, `river_regions.gd`, and `riverbank_park.gd`) are unchanged between that base and this issue's `6d5df9d` baseline. The only change in `game_world.gd` is the debug-only quest debugger. Treat PR #151's measurements as strong supporting evidence, not as a replacement for the current-main resolution samples above.

PR #151's repeated stationary GTX 1050 runs recorded 56.7–66.5 ms p95 and 91.4–115.4 ms p99, with recurring spikes around every 59–64 frames. Its physics-loop isolation reduced p95 from 63.6 ms to 35.4 ms and p99 from 91.4 ms to 44.3 ms; its opt-in section trace attributed several slow ticks to resident path/physics work and general gameplay. This makes resident simulation scheduling the strongest already-measured candidate for the reported recurring stutter. A new matching route and event trace on the target GTX 1050 Ti is still needed before assigning that cause to current-main spikes.

Current source confirms the scale and lifetime mismatch: `deep_river_map.gd` creates terrain tile triangle-mesh collision and forest batches across the coarse source map; `river_graphics.gd` applies camera and per-group visibility ranges without a world residency boundary. The renderer already culls distant visuals, but the node, collision and resource costs remain resident. The map uses MultiMesh scatter for regional forest; nearby town vegetation and other individually built geometry still contribute many visible submissions. The Performance preset's main `Camera3D.far` value is 2,400 m, while scenic presets reach 8,700 m; shadow distance is 72/125/230 m. The preset is therefore not a general simulation or collision draw-distance control.

## Prioritized optimization work

| Priority | Confirmed system and impact | Proposed next step | Difficulty |
| --- | --- | --- | --- |
| 1 | World preparation is the dominant startup wait: 23 s synchronous in the no-loading fixture, 65.8 s to complete with the normal yielding/loading path on this machine. | Add stage-level timing, then move deterministic terrain/map preparation into baked data and budget remaining main-thread scene creation. Keep the title loading screen and checkpoint yields. | Medium to large |
| 2 | Resident physics/gameplay work is the strongest measured recurring-stutter candidate in PR #151's GTX 1050 trace; disabling the physics loop improved the tail, with resident path/query work prominent in slow ticks. | On current main and the GTX 1050 Ti, correlate per-frame spikes with resident route/path planning and physics queries; then cap/schedule that work while preserving near-player responsiveness. | Medium |
| 3 | The Deep River scene retains remote terrain collision and forest, while distant geometry visibility does not remove resident nodes or resource memory. The earlier removal A/B saved about 260 MiB and 6,618 nodes without a marina FPS gain. | Build a non-destructive region manifest and compare constructing only Deep River against the full map. Do not promise stationary FPS improvement from regionalization. | Large |
| 4 | Local vegetation, directional shadows and many visible geometry submissions are supported render-cost candidates by the prior controlled hide tests; they do not explain the entire frame-time tail. | Use fresh-process matched render captures and moving routes for spatial vegetation/shadow LOD and bounded static geometry experiments. Keep each production experiment separate. | Medium |
| 5 | Water uses a camera-following near grid and inexpensive full-map far surface; graphics presets change near-grid density. The current resolution runs did not isolate water cost. | Hide near-water and vary grid density in separate fresh processes, with a boat route and fixed weather/time. | Small to medium |

No optimization is made in this audit. Tasks 2–5 require target-hardware or controlled moving/render comparisons before selecting production changes.

## Scope, overlap and open checks

- Issue #158 is authored by PeterFacina and currently has no assignee. Open issue #119 is a Mario character/story design brief; issue #154 is the houseboat overhaul. Neither duplicates this audit.
- PRs #146 and #147 are open grass-streaming experiments, related to preparation and arrival stutters but narrower than the world audit. Keep their results separate from the base-world benchmark.
- The issue's guarded GPU brief citations were checked against this checkout at `6d5df9d`: the profiling and render-audit harness, map build, capture harness, title-screen loading path, water builder, and Riverside POC document exist at the cited locations. The named issue and PR references resolve. The brief's source scope is accurate; its proposed measurements are requests, not prior results.
- The profile used the direct `game_world.tscn` runtime fixture, not a manual launch from the title screen. The 1080p/1440p samples each have only two stationary repetitions and do not characterize moving play.
- The separate title-loading fixture verifies the normal loading-screen path, but it is still an automated direct scene launch rather than a manual menu interaction.
- Startup frame times between loading checkpoints were not captured, so responsiveness within each construction batch is not established.
- The sandbox denied Godot's standard `user://` log and shader-cache directory. The benchmark completed after importing assets, but shader-cache behavior and any cache-related frame spikes were not controlled.
- Not verified here: gameplay on the GTX 1050 Ti, moving/walking/driving/boating frame pacing on current main, host/guest simulation, cold-cache versus warm-cache load time, Compatibility GPU time, per-stage build attribution, or 1440p behavior without the one-second desktop/runtime outlier.
- No production gameplay optimization is proposed. Preserve this audit as evidence and keep changes to world construction, simulation scheduling, streaming, or rendering in separately benchmarked review work.

## Reproduction

The diagnostic script has no effect on normal gameplay. From the task worktree, run one fresh process per resolution:

```powershell
& '..\..\build\godot\Godot_v4.7.2-stable_win64_console.exe' --path godot-cove --rendering-method gl_compatibility --script res://tests/audit_performance_issue_158.gd -- --profile-resolution=1920x1080
& '..\..\build\godot\Godot_v4.7.2-stable_win64_console.exe' --path godot-cove --rendering-method gl_compatibility --script res://tests/audit_performance_issue_158.gd -- --profile-resolution=2560x1440
```

Each invocation reports synchronous scene attachment time, window size, frame average/median/p95/p99, worst-1% FPS, maximum frame, draw calls, node/physics counts and memory. Add `--title-loading` after `--` to use the game's loading checkpoints and report time until the loading layer is removed. Imported project data is required. The window-size check rejects a run if Godot does not honor the requested output size.
