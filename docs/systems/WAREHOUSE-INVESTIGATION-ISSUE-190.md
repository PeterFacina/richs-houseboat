# Issue #190 warehouse production investigation

Historical baseline from before this feature branch. See [Progression and economy](PROGRESSION-ECONOMY.md#warehouse-production-and-sales) for the implementation and controls.

## Verified baseline

Current GitHub main was `2801a2cc9e0bca306b400d786dfcea76702f2682` at task startup. The warehouse loop shipped in [PR #24](https://github.com/PeterFacina/richs-houseboat/pull/24).

- The campaign owns warehouse purchases. Buy a warehouse at its sale post, enter it and open Build Mode to place a cannabis planter. The host validates ownership, player location, available funds and placement. The four sites and purchase entry points are wired into the live map. [Property management](../../godot-cove/property_management.gd) · [Campaign dispatch](../../godot-cove/game_campaign.gd)
- Start Batch charges campaign funds and records one `ready_at` deadline per planter based on the saved campaign clock. The planter shows the same plant mesh from batch start through readiness. Harvest transfers a fixed yield into capacity-limited warehouse stock. Sell Stock clears the full quantity at a fixed unit price and pays the campaign wallet through the local wholesaler action. [Planter and catalog](../../godot-cove/warehouse_property.gd) · [Campaign ledger](../../godot-cove/game_ledger.gd)
- The requested multi-day stages, plant care, supply inventory, packaging, quality grades and customer prices have no paths in this state model. The sale handler routes directly to the ledger. It has no resident, dialogue, demand, relationship or order input and does not call the XP reward path. This explains the report as an expansion of the existing batch loop. The baseline fixtures did not reproduce a failure in the warehouse behavior they cover.

## Overlap and integration

PeterFacina owns the repository and authored the open, unassigned issue. The live issue and PR lists, including drafts, showed no active implementation covering the requested loop. The merged changes establish partial overlap.

- [PR #24](https://github.com/PeterFacina/richs-houseboat/pull/24) supplies Build Mode, placement, ownership, the production deadline and stock. A future change needs to preserve the ability to load existing properties and resolve their active batches and stock.
- [PR #189](https://github.com/PeterFacina/richs-houseboat/pull/189) supplies host-simulated Deep River residents and replicates their walking state. Partnering those residents with a transaction system would require durable customer identities and host-owned transaction records.
- [PR #182](https://github.com/PeterFacina/richs-houseboat/pull/182) supplies the smartphone and a Shannon Lapping mowing offer. The phone stores local presentation and history, while the campaign validates the live offer. Customer order status and payments would need an authoritative source before the phone can display them. [Smartphone](SMARTPHONE.md)
- The host campaign, ledger and Universal XP catalog are the existing integration points for funds, save state and player rewards. The retail storefront named Deep River Cannabis in the Esso plaza is scenery in the inspected source. [Progression and economy](PROGRESSION-ECONOMY.md) · [Multiplayer](MULTIPLAYER.md)

## Guarded brief

The [guarded brief](https://github.com/PeterFacina/richs-houseboat/issues/190#issuecomment-7250653632) identifies `35ebd4d8` as stale. Against the task checkout, Game Identity, `title_screen.tscn` and the Compatibility renderer match, with the renderer setting now on line 59. S1 points to the skill purchase check, S2 to the skill catalog and S3 to the ledger and save paths. S7 and S8 are the relevant subsystem guides. S9 points to connection status and local addresses, and S10 to avatar limb construction. The warehouse request and authority path is in the campaign and property manager. S4–S6 point to open issues about mooring, workflow verification and Big Rich’s houseboat exterior. S11–S13 provide no resolvable Studio record identifiers. The five shared ChatGPT URLs returned only the shared-page shell through web retrieval.

## Verification

- Godot 4.7.2 headless import completed on retry. The first import hit a Windows access violation during exit after asset import. Existing image-loading warnings appeared in the gameplay fixtures.
- `res://verify_warehouse_game.gd` exited 0 with isolated APPDATA. It exercised property ownership and purchase, build bounds and collision, a timed batch with a simulated clock advance, early-harvest rejection, warehouse stock and sale, active-planter moves, and save reload.
- `res://tests/verify_smartphone.gd` exited 0 with isolated APPDATA. It exercised phone preview, contact discovery, notifications, mowing acceptance and persistence.
- `res://tests/verify_town_residents.gd` exited 0 with isolated APPDATA. The resident fixture verified all 20 resident slots and models, route behavior and obstruction recovery. Its ENet loopback verified late-join snapshots and subsequent authoritative movement.
- A graphical playthrough, real-time wait through a production batch, and a two-client warehouse transaction and reconnect test were outside the checks run here. The requested expanded loop is pending implementation, so its visuals, packaging, sales, orders, balance, save migration and multiplayer sync could not be exercised.

Codex (GPT-6) read root AGENTS.md on the fetched main and in the separate task worktree created with `tools/Start-GameTask.ps1`. No nested AGENTS.md was present. Game Identity, Architecture, Progression and Economy, Multiplayer and Smartphone guided retrieval. The Python startup command was attempted, but Windows exposed only the Microsoft Store alias. Targeted `rg` queries and GitHub connector and CLI reads supplied the fallback, including changed files and source tied to the merged PRs. This draft records the investigation and leaves the feature scope for human review.
