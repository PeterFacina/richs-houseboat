# World regions

Deep River is the default constructed region. The master height, shoreline, chart, metadata and detailed geographic inputs remain unchanged in `godot-cove/deep_river/`; regional ownership only decides which runtime nodes are created.

## Deep River ownership

`deep_river/regions/deep_river.json` keeps the 6,000 × 5,800 m construction envelope from `(14,500, 10,000)` to `(20,500, 15,800)`. An irregular playable polygon inside that envelope follows the requested forest, road and river outline while retaining the town, marina, residential districts, Lamure Beach, Riverbank Park, Brockhouse/golf-course area, McAnulty access, surrounding forest and broad Ottawa River boating corridors at their original metre coordinates. The coarse tile apron and full-map far-water/shoreline presentation remain as collision-backed edge support and inexpensive distant scenery; they do not make the apron playable.

`deep_river_map.gd` tests coarse tile footprints before creating meshes or triangle collision. Crossing terrain tiles remain whole so the edge cannot open a collision crack. Regional forest generation additionally tests each source position, so crossing tiles do not populate forest outside the playable envelope. The existing full-map far-water plane and shoreline texture remain as inexpensive geographic context; destination detail is built only while that region is active.

Separate Swisha and Chalk River Laboratories manifests define independent destination construction and containment envelopes in the same source-world metre grid. Swisha retains its detailed tailwater terrain, dam, landing and access route. Chalk River retains its landing, lookout, laboratory landmark and surrounding river/terrain. Only the local player's active region is constructed; a remote multiplayer peer can occupy another region without requiring this client to construct it.

Run with `--full-world` to restore the continuous source-world construction path for rollback and matched profiling.

## Containment and gateway contract

Walking, swimming, host-authoritative cars and the authoritative houseboat all query the same polygon. Movement attempting to leave it is rejected before an entity reaches unconstructed space. Legacy saved positions outside the polygon may move inward, compatibility landing islands remain owned, and `--full-world` bypasses containment and prompts.

The two Highway 17 gateways use surveyed road coordinates: northwest `(14962.357, 12021.003)` toward Swisha and southeast `(18383, 15800)` toward Chalk River. Navigable-channel scans place the upstream river gateway at `(16068, 10000)` and downstream gateway at `(20500, 13206)`. Their trigger radii cover at least two seconds of maximum tested approach speed. Entering once displays a Yes/No prompt. No uses an approach latch/cooldown so remaining near the trigger does not reopen it; the player retains room to turn around. Yes sends an authority-validated schema-v2 transfer, replaces the local scene with the destination region, and restores the travelling group at the destination road or landing gateway.

Implemented gateway flow:

1. Detect the complete travelling group in a baked road or navigable-channel trigger and offer Yes/No. No changes state and starts a short prompt cooldown.
2. The multiplayer host freezes local controls and creates `WorldRegion.transfer_bundle()`: schema version, source/destination region IDs, gateway ID, persistent player IDs, vehicle/passenger state and the authoritative persistent-state revision.
3. Preserve the live campaign ledger, inventory, progression, quest state and ENet session while loading destination terrain and collision.
4. Restore the vehicle, players and nearby passengers as one authority group. Boats berth at the destination landing; cars and walkers arrive inward of the matching gateway.
5. Persist the active region in the existing save. A later load resumes that region; full-world mode remains the rollback/debug bypass.

RPC node paths and current campaign/save identifiers remain stable. Host authority chooses the travelling party: individual walkers can change region independently, while an authoritative car or boat also moves the host plus its occupants so vehicle simulation remains authoritative. Automated ENet coverage exercises prompts, passenger state, independent guest region ownership, save/resume, disconnect and reconnect.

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

### Completed-transfer comparison

After destination construction and schema-v2 transfers were added, the same profiler was rerun on November 28, 2026 with Godot 4.7.2 Compatibility, 1280 × 720, Performance preset and VSync mode 1. This is one warm-cache desktop pair.

| Metric | Full world | Deep River region | Change |
| --- | ---: | ---: | ---: |
| Ready time | 52.08 s | 46.49 s | -5.59 s (-10.7%) |
| Nodes | 24,928 | 18,100 | -6,828 (-27.4%) |
| Static RAM | 982.7 MiB | 705.3 MiB | -277.4 MiB (-28.2%) |
| Reported VRAM | 476.3 MiB | 505.0 MiB | +28.7 MiB (+6.0%; noisy single-run counter) |
| Draw calls / primitives / objects, median | 1,028 / 1.711 M / 1,402 | 1,024 / 1.696 M / 1,398 | effectively unchanged |
| Frame median / p95 / p99 | 9.23 / 13.81 / 19.73 ms | 9.03 / 12.46 / 50.80 ms | median/p95 similar; regional p99 outlier |

The memory, node and startup improvements remain after containment and working transfers. As expected, regionalization does not eliminate frame-time tails.

The boating fixture completed but exposed an existing `fish_finder.gd` typed-array assignment error when its synthetic route activated the fish finder. This branch does not change that unrelated subsystem. Automated destination construction, one-way scene transfer, containment, save state and ENet host/guest checks pass; final visual/control feel remains for human review. Regionalization remains a construction/memory/scalability change, not a claim that local frame pacing is solved.
