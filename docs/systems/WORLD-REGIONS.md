# World regions

Deep River is the default constructed region. The master height, shoreline, chart, metadata and detailed geographic inputs remain unchanged in `godot-cove/deep_river/`; regional ownership only decides which runtime nodes are created.

## Deep River ownership

`deep_river/regions/deep_river.json` owns the 6,000 × 5,800 m envelope from `(14,500, 10,000)` to `(20,500, 15,800)`. This retains the town, marina, residential districts, Lamure Beach, Riverbank Park, Brockhouse/golf-course area, McAnulty access, surrounding forest and a broad Ottawa River boating area at their original metre coordinates.

`deep_river_map.gd` tests coarse tile footprints before creating meshes or triangle collision. Crossing terrain tiles remain whole so the edge cannot open a collision crack. Regional forest generation additionally tests each source position, so crossing tiles do not populate forest outside the playable envelope. The existing full-map far-water plane and shoreline texture remain as inexpensive geographic context; remote destination landmarks and detailed Swisha terrain are not built.

Two small coarse collision-backed islands remain around the existing Swisha and Chalk River landings. They are compatibility infrastructure, not destination regions. They keep existing ferry destinations, saves, buildings and regional contracts usable until true transfers exist. No regional forest or destination landmark scenery is built there.

Run with `--full-world` to restore the continuous source-world construction path for rollback and matched profiling.

## Gateway and transfer contract

The manifest reserves west/east road gateways and upstream/downstream river gateways. This milestone does not place triggers or show a prompt, because neither destination region is ready.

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

The boating fixture completed but exposed an existing `fish_finder.gd` typed-array assignment error when its synthetic route activated the fish finder. This branch does not change that unrelated subsystem. Manual geographic, boundary, host/guest, save-resume and representative control playtests remain required before merge. Regionalization remains a construction/memory/scalability change, not a claim that local frame pacing is solved.
