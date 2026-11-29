# Building sites and street connections

Use the surveyed Deep River footprints and the map's terrain sampler to place exterior geometry. Follow existing road and sidewalk alignments, including corner transitions. Give vehicle entrances a curb cut and grade transition across the pedestrian path. Keep the sidewalk continuous and verify that the curb and ramp geometry stay clear of the travel lane. Use world collision for sidewalks and the road layer as well as world collision for drivable pavement.

Use the reflective storefront openings in [deep_river_storefront_glazing.gd](../../godot-cove/deep_river_storefront_glazing.gd) as the default for new exterior windows and glass doors. The Esso plaza and Deep River Road plaza use the same pane shader, trim construction and door hardware. Bind the glazing material to the map's day sky and update it with the world lighting so the reflections follow the active sky. Choose a trim colour appropriate to the building.

Give adjoining materials a clean joint. For example, use a single exposed foundation course below the brick rather than stacking two shells with coincident faces. Use existing scans and materials where they suit the finish. Keep parking markings separate from pavement collision. Give shared stall and hatch boundaries one owner, clip hatch strokes inside their borders and check their full widths for intersections.

Inspect the site from overhead and at eye level in Godot. Check curb cuts, walkways, ramps, entrances and collision transitions along the travel path and across it. Include the actual checks and any outstanding driving or walking acceptance in the review handoff.


## Home Hardware Building Centre

The Highway 17 site replaces map footprints `504846991`, `504846989`, and `ms-1271` for the store and two lumber sheds. The site has two terrain-following driveways and a pedestrian apron. The map destination places the player in customer parking. The yard uses the same surface and collision systems as existing commercial sites.

Use E or controller X while looking at a priced display in the central aisles to add one unit or bundle to your local cart. The prompt shows the price and quantity in the cart. At either cashier, the catalogue can add or remove quantities before confirmation. Stocking, sweeping and yard employees use separate short routes and yield to people within their route clearance. The two cashier stations stay staffed during opening hours. Checkout uses the host campaign clock and shared funds. The can, soil, and fertilizer go into the existing supply stock. Prepaid crates, racks, and worktables are consumed by warehouse placement before the catalog charges for another item. Timber and parts go into the existing construction ledger. The separate warehouse supply interface still carries fictional production stock.

Use the rendered `res://tests/verify_home_hardware.gd` fixture with isolated APPDATA containing `houseboat-hardware-`. Set `HOUSEBOAT_HARDWARE_CAPTURES` to an existing directory to capture the site and checkout.
