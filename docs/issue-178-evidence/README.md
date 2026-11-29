# Deep River Road plaza and Canada Post verification

Both sites use the existing Deep River street alignments and terrain sampler. The detailed exteriors replace four generic building footprints. The plaza and postal parking use road and world collision layers, with separate parking paint.

## Godot 4.7.2 Compatibility captures

- [Overhead view of both sites](overhead.png)
- [Street-level storefronts and shared Esso glazing](plaza.png)
- [Western vehicle entrance and Glendale verge](west-driveway.png)
- [Eastern vehicle entrance and relocated ramp](east-driveway.png)
- [Canada Post parking and foundation](post-markings.png)
- [Street-level view of both Canada Post elevations](post-office.png)

Issue #180 was reproduced in the reported preview screenshots. Source inspection located the standalone asphalt and grass strips, road-spanning ramp, crossed parking paint and coincident foundation and brick faces. The corrected map was rendered with temporary cameras at daylight. The paint audit also found overlapping geometry at Esso's stall end lines and at Riverbank Park's hatch borders. Civic parking, Brockhouse Way, the marina, and the Champlain plaza's shader-drawn bays were reviewed in source. A full visual sweep of every parking lot in the playable region was not performed.

Vehicle and pedestrian route probes sample the built physics surfaces. A drive and walk with player controls and a multiplayer playtest remain outstanding.

Storefront bay widths, roof depths, fixture dimensions, driveway mouths and landing dimensions are estimates from the supplied views and the existing map. Unreadable shop signs use plain panels.
