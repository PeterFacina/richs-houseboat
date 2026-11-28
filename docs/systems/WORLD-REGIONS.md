# World regions

Deep River is the default constructed region. The master height, shoreline, chart, metadata and detailed geographic inputs remain unchanged in `godot-cove/deep_river/`; regional ownership only decides which runtime nodes are created.

## Deep River ownership

`deep_river/regions/deep_river.json` keeps the 6,000 × 5,800 m construction envelope from `(14,500, 10,000)` to `(20,500, 15,800)`. An irregular playable polygon inside that envelope follows the requested forest, road and river outline while retaining the town, marina, residential districts, Lamure Beach, Riverbank Park, Brockhouse/golf-course area, McAnulty access, surrounding forest and broad Ottawa River boating corridors at their original metre coordinates. The coarse tile apron and full-map far-water/shoreline presentation remain as collision-backed edge support and inexpensive distant scenery; they do not make the apron playable.

`deep_river_map.gd` tests coarse tile footprints before creating meshes or triangle collision. Crossing terrain tiles remain whole so the edge cannot open a collision crack. Regional forest generation additionally tests each source position, so crossing tiles do not populate forest outside the playable envelope. The existing full-map far-water plane and shoreline texture remain as inexpensive geographic context; remote destination landmarks and detailed Swisha terrain are not built.

Two small coarse collision-backed islands remain around the existing Swisha and Chalk River landings. They are compatibility infrastructure, not destination regions. They keep existing ferry destinations, saves, buildings and regional contracts usable until true transfers exist. No regional forest or destination landmark scenery is built there.

Run with `--full-world` to restore the continuous source-world construction path for rollback and matched profiling.

## Containment and gateway contract

Walking, swimming, host-authoritative cars and the authoritative houseboat all query the same polygon. Movement attempting to leave it is rejected before an entity reaches unconstructed space. Legacy saved positions outside the polygon may move inward, compatibility landing islands remain owned, and `--full-world` bypasses containment and prompts.

The two Highway 17 gateways use surveyed road coordinates: northwest `(14962.357, 12021.003)` toward Swisha and southeast `(18383, 15800)` toward Chalk River. Navigable-channel scans place the upstream river gateway at `(16068, 10000)` and downstream gateway at `(20500, 13206)`. Their trigger radii cover at least two seconds of maximum tested approach speed. Entering once displays a Yes/No prompt. No and unavailable Yes responses use an approach latch/cooldown so remaining near the trigger does not reopen it; the player retains room to turn around. Destination regions remain unavailable, so acceptance never releases the source entity group.

Future gateway flow:

1. Detect the complete travelling group in a baked road or navigable-channel trigger and offer Yes/No. No changes state and starts a short prompt cooldown.
2. The multiplayer host freezes local controls and creates `WorldRegion.transfer_bundle()`: schema version, source/destination region IDs, gateway ID, persistent player IDs, vehicle/passenger state and the authoritative persistent-state revision.
3. Load the destination and wait for collision plus its named spawn gateway. The destination validates the bundle version and acknowledges readiness.
4. Move the vehicle, players and passengers as one authority group. Preserve existing ledger/profile data rather than copying or renaming save files.
5. Release the source only after all peers acknowledge the destination revision. On failure, restore the source safe pose and controls; never place a player in unloaded collision.

RPC node paths and current campaign/save identifiers must remain stable. A later implementation must add host/guest tests for acceptance, cancellation, disconnect, late join, rollback and return travel before removing the compatibility islands.

## Matched production profile

Godot 4.7.2 Compatibility, 1280 × 720, Performance preset, NVIDIA GTX 1050, warm imported cache; same branch/process settings and PR #151 profiler. These are single-run engineering samples, not hardware targets.

| Metric | `--full-world` | Deep River region | Change |
| --- | ---: | ---: | ---: |
| Ready time | 48.16 s | 42.94 s | -5.22 s (-10.8%) |
| Nodes | 26,596 | 20,018 | -6,578 (-24.7%) |
| Static RAM | 1,008.7 MiB | 737.8 MiB | -270.9 MiB (-26.9%) |
| Reported VRAM | 482.5 MiB | 471.3 MiB | -11.2 MiB (-2.3%) |
| Median draw calls | 1,047 | 1,043 | effectively unchanged |
| Median primitives | 1.714 M | 1.698 M | -0.9% |
| Frame median / p95 / p99 | 6.00 / 29.49 / 51.46 ms | 5.45 / 18.24 / 36.28 ms | one-run sample |

The tightened final route run reached ready in 43.92 s. Its inventory contained 133 inside/crossing region terrain tiles, three intentional compatibility tiles, and no regional crown/trunk batches wholly outside the playable envelope. Route medians/p95/p99 were 5.41/23.60/37.54 ms stationary, 17.07/51.91/78.24 ms walking, 16.80/59.41/97.41 ms driving and 3.43/10.20/35.60 ms boating. The synthetic routes include first-frame setup stalls and are regression evidence, not a stable-frame-rate claim.

### Post-containment comparison on integrated main

After merging `main` through PR #163, a warm-cache matched pair used Godot 4.7.2 Compatibility at 1280 × 720, Performance preset, the same 120-frame warm-up and 300-frame stationary sample. VSync reported mode `1` in both runs. This is one desktop pair; frame-tail differences are noisy and are not a performance claim.

| Metric | `--full-world` | Contained Deep River | Change |
| --- | ---: | ---: | ---: |
| Ready time | 49.59 s | 43.24 s | -6.35 s (-12.8%) |
| Nodes | 24,928 | 18,100 | -6,828 (-27.4%) |
| Static RAM | 983.0 MiB | 705.3 MiB | -277.7 MiB (-28.2%) |
| Reported VRAM | 526.0 MiB | 489.6 MiB | -36.3 MiB (-6.9%) |
| Draw calls / primitives / objects, median | 1,002 / 1.714 M / 1,340 | 1,000 / 1.698 M / 1,338 | -0.2% / -0.9% / -0.1% |
| Frame median / p95 / p99 | 5.61 / 27.75 / 51.05 ms | 5.18 / 9.14 / 43.15 ms | single-run sample |

Full-world startup repeated existing GL shader-initialization and source-image load diagnostics but completed with exit code 0 and a valid profile. Regional mode completed without script errors. Containment itself added no constructed world nodes.

The boating fixture completed but exposed an existing `fish_finder.gd` typed-array assignment error when its synthetic route activated the fish finder. This branch does not change that unrelated subsystem. Manual geographic, boundary, host/guest, save-resume and representative control playtests remain required before merge. Regionalization remains a construction/memory/scalability change, not a claim that local frame pacing is solved.
