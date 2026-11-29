# Deep River Road plaza and post office verification

Both sites use the game's existing Deep River world coordinates and terrain sampling. The map replaces four generic building footprints with the detailed exteriors. The plaza and postal parking surfaces use the road and world collision layers. Parking paint is a separate visual surface. The site footprint also clears surveyed trees and excludes optional Riverside grass from the paved areas.

## Godot 4.7.2 Compatibility captures

- [Overhead view of both sites and the surrounding streets](overhead.png)
- [Street-level view across the plaza lot](plaza.png)
- [Street-level view of both Canada Post elevations](post-office.png)

The cameras were placed in the built Deep River map using a temporary verification script. A baseline build using the map script from main confirmed the dedicated site was absent. Vertical physics probes sampled each route about one metre apart. The largest change in height between adjacent samples was 0.21 m on the Glendale access. These checks cover surface continuity along the sample paths. A drive and walk using player controls and a multiplayer playtest remain outstanding.

| Route | Samples | Misses |
| --- | ---: | ---: |
| Eastern plaza entrance | 14 | 0 |
| Western plaza entrance | 17 | 0 |
| Glendale access | 17 | 0 |
| Plaza parking aisle | 107 | 0 |
| Storefront walkway | 124 | 0 |
| Post office vehicle access | 7 | 0 |
| Post office sidewalk | 22 | 0 |
| Post office entrance approach | 6 | 0 |

Storefront bay widths, roof and canopy depths, lamp and furniture dimensions, the postal setback and curb grades, and individual stall positions are estimates from the supplied views and the existing map. Unreadable storefront names are represented by their sign panels.
