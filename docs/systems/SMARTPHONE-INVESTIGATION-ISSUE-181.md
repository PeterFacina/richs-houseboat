# Smartphone investigation for issue #181

## Baseline

On main at `04a991afc7ce203bd71dee88fd27b763107c186e`, Rich's Houseboat has no smartphone overlay, phone design selector, contact store or phone messaging. The report describes a new gameplay system. PeterFacina opened the issue and posted the guarded brief. The issue was open and unassigned at review.

`P` is already bound. [World input](../../godot-cove/game_world.gd) forwards eligible events to [crew input](../../godot-cove/crew_play.gd). With the mouse captured and the cabin available, a fresh physical `P` press sets `snapshot_requested` and consumes the event. The crew update clears that flag and calls `take_picture()`. A Godot 4.7.2 probe exercising the actual crew input handler with a minimal world stub confirmed all three conditions: mouse captured, event consumed, snapshot queued. The probe stopped at the queued request.

## Integration points

| Area | Verified on main |
| --- | --- |
| Phone controls and previews | The existing F2 panel is wired through [river_cheats.gd](../../godot-cove/river_cheats.gd) and world input. A phone needs its own input binding and a shared overlay for the three designs. Previewing should leave the saved selection alone until the player applies it. |
| Contacts and messages | [Town residents](../../godot-cove/town_residents.gd) simulate pedestrian routes. [Shannon's mowing job](../../godot-cove/shannon_job.gd) and [campaign interactions](../../godot-cove/game_campaign.gd) provide concrete character interactions to evaluate for contact discovery. Persistent relationships, conversation history and autonomous messages require new state and behavior. |
| Maps, jobs and skills | The [river chart](../../godot-cove/river_chart.gd) has waypoint selection, the [notebook](../../godot-cove/player_notebook.gd) shows quests, Shannon offers mowing jobs, and [progression](../../godot-cove/progression.gd) supplies skill rules. A phone job offer should route through existing eligibility and reward handling. There is no verified generic phone-ready job catalog. |
| Banking and saves | The [ledger](../../godot-cove/game_ledger.gd) keeps shared campaign funds and per-player progression. Separate phone data needs a player identity and save ownership design. Existing campaign request handling is the starting point for host validation of job and economy actions. |
| Weather and camera | [River weather](../../godot-cove/river_weather.gd) provides current conditions and simulation state. A player-facing forecast needs its own presentation and rules. Crew photography already exists and its binding should be preserved. |

The first playable milestone should exercise three previewable phone designs in one overlay, keep the simulation running, and use an available binding. Then use a verified interaction such as talking to Shannon to exercise persistent contact and message state across restart and reconnect. Confirm solo, host and guest behavior before extending the phone to jobs or economy actions. Calendar, private messages, marketplace, notes, notification history and a replicated phone-holding pose remain feature work.

## Brief and overlap review

- The [guarded GPU brief](https://github.com/PeterFacina/richs-houseboat/issues/181#issuecomment-7249613764) uses revision `35ebd4d80b7502d7b0f8258ad3b1653703e1dc0b`. Its Godot title-scene and Compatibility renderer references still match the project settings. S1 points to a skill dependency check. S2 and S3 identify the progression catalog and ledger, and S7 and S8 identify the relevant guides. S9 points to fishing rod guide-ring placement and S10 now points to a view update. Neither line establishes a phone integration. S11–S13 lack a record identifier or source link.
- The cited issues [#114](https://github.com/PeterFacina/richs-houseboat/issues/114), [#141](https://github.com/PeterFacina/richs-houseboat/issues/141) and [#154](https://github.com/PeterFacina/richs-houseboat/issues/154) cover mooring and boarding, GPU workflow verification, and Big Rich's houseboat overhaul respectively.
- Live issue and PR searches found no separate smartphone implementation. Merged [#143](https://github.com/PeterFacina/richs-houseboat/pull/143) and [#175](https://github.com/PeterFacina/richs-houseboat/pull/175) cover residents and routes. Merged [#165](https://github.com/PeterFacina/richs-houseboat/pull/165) touches the existing cheat panel and weather preferences. Relevant patches were inspected.

## Verification and handoff

- Read root AGENTS.md in the source and task checkouts. Created the task worktree with `tools/Start-GameTask.ps1` from fetched `origin/main` and verified the two revisions matched. Fetch reported a permission warning while pruning stale metadata for another worktree. The task worktree was created successfully.
- The Python startup helper could not run with either `python` or `py` on this host. Used targeted `rg` and GitHub CLI queries and diffs. Consulted Game Identity, Architecture, Progression and Economy, and Build Checks.
- Godot 4.7.2 headless asset import and 60-iteration title startup both exited 0. Startup emitted resource-loading and shutdown warnings. The Compatibility renderer input probe exited 0 and reported a resource still in use at shutdown. Import-generated file changes were removed from the task worktree.
- The draft records the investigation requested by the issue's done condition. It contains no gameplay changes. Full-world input, camera capture, visual previews, phone persistence, multiplayer isolation and performance were not playtested. No screenshots were taken.
