# Gameplay polish and dynamic weather

## Camera, reticle, and characters

The camera blends small, collision-checked offsets after the on-foot, road vehicle, mower, or boat controller supplies its view. Mouse input still updates the heading directly. Camera offsets reset on large position changes and explicit recovery.

The center reticle uses the reach and aim checks from the existing interaction code. The project defines `interact` and `fish_interact` in Godot's InputMap. Prompts display the active binding. Some extended instructions and control reminders still show the default keys.

Players and Big Rich share procedural idle poses for breathing, weight shifts, glances, posture adjustments, stretching, scratching, pockets, and checking a phone. Shannon uses seated glances at her desk. Fishing, seated, helm, and equipped tool poses retain their activity-specific hand positions. Existing pose streams carry a gesture, elapsed time, and handedness.

## Weather and the world clock

**Disable Weather Effects** is available in F2 testing controls and in Pause **Settings**, including for multiplayer guests. The local preference removes the rain emitter, stops rain, wind and thunder audio, and passes clear-weather inputs to the sky, fog and weather material effects. It retains local graphics and audio levels for when effects are turned back on. The host's weather and calendar, physical river waves, and water audio continue to run. The current weather presets have no snow effect.

The host or solo campaign owns all nine weather presets, wetness, transition timing, and lightning. The shared save stores the weather record with the calendar. Existing saves initialize to clear. The reliable join message includes both transition endpoints. Existing ship updates carry the calendar. Reliable weather updates run at about 1 Hz and are also sent when a preset or lightning event changes.

[river_weather.gd](../../godot-cove/river_weather.gd) defines transition weights, preset duration ranges, and transition length in game minutes. Fog is more likely around dawn. The `gameplay_strength` field scales the effects on bite timing, waves, grip, mowing speed, and incidental patrol timing. A strength of zero gives clear-weather gameplay values.

Weather layers on top of existing solar, sky, and water lighting. Rain gradually wets roads, and wind accelerates drying. Puddles are fixed shader patches. Reflections use existing sky, shore, and material shading. The river shader and wave sampler share wind-dependent amplitudes for the directional swell. GPU rain stays near the camera and stops under cover. See [Boat and water](BOAT-WATER.md) for wake synchronization and local water settings.

## Environmental audio

The local high effect adds a small amount of reverb to the Water, Weather and Ambience buses while active. Pause **Settings** saves the high visual intensity and independent options for screen distortion, camera sway and FOV pulsation, chromatic aberration, and altered audio effects on the local PC. The intensity meter remains visible with these presentation options disabled.

The local camera hears the closest mapped riverbank through one reusable spatial emitter. Quiet lapping fades with distance and has an 80 m cutoff. The existing wave sampler advances a separate freshwater splash at local crests with enough height and rise. Calm water and sheltered banks keep the quiet lapping bed. Hull lapping takes priority alongside the boat, and prop wash follows thrust. The Swisha spillway remains a separate spatial source. See [asset credits](../../godot-cove/GAME%20GUIDE%20AND%20ASSET%20CREDITS.md#environmental-audio) for the field recordings.

Wind and rain levels follow the synchronized weather sample. The recorded wind bed fades to silence at calm wind levels. Heavy rain blends into a separate bed as precipitation grows. Recent host lightning events trigger one spatial thunder sound with a delay based on each camera's distance from the strike. Late-join snapshots establish the event counter without playing old strikes. Roof checks, vehicle occupancy, and houseboat cabin detection reduce and low-pass outdoor water and weather. Rain under cover uses its own quieter bed. A Master limiter caps combined peaks at -1 dBFS.

Home Hardware uses fixed door, scanner, terminal and ventilation emitters. The store ventilation fades at the entrance. Pine Reach birds and two Deep River street beds use fixed emitters on the Ambience bus, with gains that follow time, precipitation and shelter. On-foot sounds use the Footsteps bus and distinguish road or store flooring, the lumber yard, ground and the boat deck.

## Settings and developer controls

Pause **Settings** saves camera smoothing, head bob, weather effects, rain particles, reflection quality, fog quality, and water detail per machine. Each control ranges from zero to one. The same menu saves Master, Water, Weather, Ambience, Vehicles, NPC voices, Footsteps, Music, and UI levels on the local PC. Water and Weather volumes are independent of the graphics settings. Music and UI buses are available for future sound sources.

In a Godot debug build, the solo player or crew host can open **F2 → Environment and camera** to force a preset, set intensity and wind, advance the clock, trigger lightning, preview a Big Rich idle, toggle camera motion, or display the active reticle category.

## Deep River residents

Twenty residents start on connected sidewalks and trails across downtown, the waterfront, Pier Road and the residential districts. A resident chooses a destination by traversable path length, heading and recent stops, then follows the route to the end before pausing. Journeys target 100–300 m, with shorter walks on smaller connected sidewalks and longer ones up to 500 m where available.

[Town residents](../../godot-cove/town_residents.gd) keeps the destination, waypoint and remaining distance on the host. Walkers carry their speed through waypoints, slow for obstacles and sidestep on verified walking surfaces, including the mapped Town Hall driveway connection. They wait for players and vehicles to clear and try an alternate route when a static obstacle closes a link. Eight groups stagger route planning and distant simulation. The [MPFB avatars](../../godot-cove/pedestrians/pedestrian_avatar.gd) share locomotion clips and update skeletal poses less often with distance. Ship state carries positions, headings and velocities, including in the reliable initial packet.

[Pedestrian routes](../../godot-cove/pedestrian_routes.gd) joins occupied seams only where physics probes confirm continuous sidewalk, park paving or the Town Hall driveway apron. The marked Laurier and Deep River Road crossings still lack usable approaches on both sides. Downtown, the waterfront and isolated residential sidewalks therefore remain distinct where there is no verified connection.

In a debug build, press **Shift+F7** in Solo or as host to toggle the graph overlay. Graph colors distinguish connected components, labels identify mapped stops, brighter lines show active routes and red marks blocked links.

A customer meetup temporarily redirects the original resident along their connected sidewalk graph to a named stop. The host waits at the stop and restores routine planning after the sale, cancellation or expiry. The resident position and animation use the existing replication stream.

Run `res://tests/verify_town_residents.gd` with isolated APPDATA containing `houseboat-144`. The fixture runs twenty simulated minutes and reports journeys, waypoint movement, route recovery, graph connectivity and simulation cost. It also checks face-to-face passing, retargeted animation and late-join state over ENet.

## Implementation files

| Area | Main source files |
| --- | --- |
| Camera, controls, and HUD | `player_camera_motion.gd`, `context_reticle.gd`, `interaction_sight.gd`, `game_world.gd`, `cove.gd`, `project.godot`, `river_pause.gd` |
| Interactions and vehicles | `boat_amenities.gd`, `cabin_life.gd`, `marina_car.gd`, `marina_cars.gd`, `public_works.gd`, `river_helicopter.gd`, `river_landings.gd` |
| Idle poses and multiplayer | `character_idle.gd`, `crew_avatar.gd`, `rich_model.gd`, `rich_npc.gd`, `shannon_job.gd`, `multiplayer_session.gd` |
| Weather and persistence | `river_weather.gd`, `river_weather_fx.gd`, `deep_river_map.gd`, `game_campaign.gd`, `game_ledger.gd` |
| Weather rendering | `rain_streak.gdshader`, `weather_pavement.gdshaderinc`, `river_sky.gdshaderinc`, `water.gdshader`, `champlain_sidewalk.gdshader`, `deep_river_esso_asphalt.gdshader`, `deep_river_plaza_pavement.gdshader`, `regional_road.gdshader`, `town_street.gdshader`, `river_canopy.gdshader`, `river_reeds.gdshader` |
| Debug tools | `river_cheats.gd`, `environment_debug_controls.gd` |
| Documentation and verification | `docs/ARCHITECTURE.md`, this guide, and `tests/verify_gameplay_polish.gd` |

## Verification

Run `res://tests/verify_gameplay_polish.gd` with isolated APPDATA containing `houseboat-polish-`. It checks the nine presets, fade and wetness, save/reload, sight lines and shelter, camera mount/teleport, key rebinding, ENet late join, and host weather and idle updates. It also captures a local OpenGL weather sequence when run with a display.

Run `res://tests/verify_environment_audio.gd` with isolated APPDATA or XDG_DATA_HOME containing `houseboat-audio-148`. It checks the mapped waterfront and inland locations, hull and prop audio, all nine weather presets, cab muffling, lightning playback, and independent volume persistence. With a display and audio device it also measures the native mix at the waterfront and inland, and checks peak headroom with rain and thunder.

A 120-frame static marina comparison in Godot 4.7.2 OpenGL at 960 × 540 on a GTX 1060 recorded 13.34 ms median and 14.27 ms p95 on the base revision, versus 13.57 ms median and 14.46 ms p95 with the update. This is a renderer smoke check for one viewpoint. In the separate weather capture, clear weather averaged 13.76 ms per frame and heavy rain averaged 14.57 ms. The existing Dab pen and calendar regression also exercised a host, two guests, and reconnect. The New Legs quest verification passed.

Puddles approximate pooling in the road shader. Local rain suppression covers the player under roofs and in vehicle cabs. From an outdoor view, individual drops still use an approximate emission volume around nearby roofs. The Compatibility renderer uses existing sky reflections and baked shore data. Existing quest schedules remain in effect during bad weather.

## References

The visual research covered SCS Software's wet roads and nighttime storms, Rockstar's fog and reflective surfaces, and Mojang's paired weather and clock commands. The implementation uses the existing sky and town assets plus procedural effects and poses.

- [American Truck Simulator 1.49](https://blog.scssoft.com/2023/11/american-truck-simulator-149-update.html)
- [Red Dead Redemption 2 on PC](https://www.rockstargames.com/newswire/article/75o941131a99k5/Red-Dead-Redemption-2-Now-Available-for-PC)
- [Grand Theft Auto V](https://www.rockstargames.com/gta-v)
- [Minecraft weather and time controls](https://www.minecraft.net/en-us/article/minecraft-commands)
