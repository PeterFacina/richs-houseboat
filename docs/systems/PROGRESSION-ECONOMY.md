# Progression and economy

Read [Universal XP and skill tree](../UNIVERSAL-XP.md) for the existing detailed integration and verification contract; do not duplicate its rules here.

- [progression.gd](../../godot-cove/progression.gd) references [progression_catalog.gd](../../godot-cove/progression_catalog.gd); skill data lives in [progression_skills.json](../../godot-cove/progression_skills.json).
- [game_ledger.gd](../../godot-cove/game_ledger.gd) exposes load/save, wallet, affordability, spend, route/network and award methods; it references campaign data. Inspect [game_campaign.gd](../../godot-cove/game_campaign.gd) for callers and reward integration.
- [rich_story.gd](../../godot-cove/rich_story.gd) defines the eight restoration quests, loan milestones and ownership transfer. A fresh trip starts at the Pier Road yard. The shared ledger saves the quest, repaired components, launch, ownership and upgrades. Existing saves retain their established start and owned equipment.

Activities route eligible events through the campaign to the host. The ledger keeps campaign cash, property, equipment and quest state. The progression module defines reward events, and the catalog defines skill ranks and effects. Purchases and XP persist in each player's profile within the host campaign. The event IDs guard rewards across reload and reconnect. New activities should use those integration points. Future research may unlock knowledge or capabilities independently of skill ranks.

## Warehouse production and sales

Buy a warehouse at its sale post. Inside, look away from planters and packaging stations and press **E** (controller **X**) for Build Mode. Use **Tab** (controller **Y**) for the equipment catalog, floor grid, and supply shop. Buy seeds, potting soil, a watering can and fertilizer there. The crew shares supplies and harvested and packaged stock. Equip supplies from the backpack or their assigned hotbar slots. Controller shoulder buttons cycle equipped gear. Removing equipment requires confirmation and gives no refund.

Each planter stores its own condition and growth against the host campaign clock. Full care and a nearby grow light support a three-day cycle. Outside Build Mode, aim at a planter to see the current growth stage, water, and nutrients. Use **E** (controller **X**) with the can or fertilizer equipped to care for the plant. Fertilizing uses one bag. Equip fertilizer to prepare an empty planter. Then equip seeds and interact with the prepared planter to plant, using one seed and one potting soil. A mature plant can be harvested with warehouse tools stowed. The pot stays prepared after harvest. Aim at a packaging station with tools stowed and interact to package one harvested unit, starting with the highest available grade. Saved batches from the previous system still harvest into legacy warehouse stock and retain the wholesaler sale action.

Approach a walking resident on foot and press **E** to talk. Residents pause briefly for dialogue. Interested residents have an individual preference, daily quantity and budget limits, and a maximum price. The host checks the resident's position and the quoted day and revision before it atomically consumes the selected packages, credits campaign funds, and saves the sale. A confirmed sale or harvest grants Universal XP to the acting player's profile. The Warehouse skill branch improves grade and customer offers.

The crew shares customer history and accepted delivery orders. A live order can be accepted in the phone's Orders app and fulfilled by selling the requested grade and quantity to that resident before the deadline. See [Smartphone](SMARTPHONE.md) and [Multiplayer](MULTIPLAYER.md).

Run `res://tests/verify_warehouse_production.gd` with isolated APPDATA containing `houseboat-production-`. Run the legacy `res://verify_warehouse_game.gd` fixture with isolated APPDATA containing `houseboat-warehouse-`. With a display, set HOUSEBOAT_PRODUCTION_CAPTURES to an existing directory to capture the plant, sales and order screens.

## Desktop save compatibility

The project displays Rich's Houseboat — Deep River and explicitly selects its existing Godot data directory. Windows and macOS use `Godot/app_userdata/Rich's Houseboat — Ottawa River`. Linux and BSD use the lowercase `godot` base folder. See [Godot user data paths](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html).

The ledger and solo slot code still open `ottawa_river_campaign.json`, `ottawa_river_campaign_2.json`, `ottawa_river_multiplayer.json`, `ottawa_crew_id.txt`, `ottawa_progression_id.txt`, `ottawa_catches.json`, `ottawa_catches_2.json` and `ottawa_multiplayer_catches.json`. Preferences, backups and player profiles use the same directory and identifiers. There is no file move or copy step at startup. Save recovery and existing schema upgrades continue through the ledger.

Preserve host validation, persistent identities, reward deduplication and save compatibility. Check solo and multiplayer behavior, reload/reconnect, and avoid real player saves in automated tests. Existing progression verification commands are documented in Universal XP. Update that detailed guide when its contract changes.
