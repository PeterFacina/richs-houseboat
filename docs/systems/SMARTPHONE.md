# Smartphone

Press **U** during play to open the phone. Choose **O** in phone Settings to change the binding. Close it with the selected key or Escape. **P** still takes crew snapshots. In Solo or a debug host session, use **F2 → Preview smartphone designs**. Choose Field, Modern or Minimalist, preview the home screen, and apply the design to keep it. The overlay releases the mouse and blocks local gameplay input while the world keeps running.

Talk to Shannon Lapping at Public Works to add her as a contact. When she offers a mowing route, her message brings up **Accept route** and **Decline**. Accepting starts the existing route and guidance. The job remains a host or Solo activity. The host checks that the offer is current and belongs to the active campaign before it can start. Rewards still use the existing mowing completion path. The same route offer produces at most one incoming message per in-game day and route type.

[The phone scene](../../godot-cove/smartphone.tscn) is owned by the world HUD. [Phone state](../../godot-cove/smartphone.gd) is local to the installation and saved under a hash of the existing player identity. The file stores appearance, controls, contact discovery, conversation and unread state, notes and Do Not Disturb. It is independent of campaign saves. [Shannon's job](../../godot-cove/shannon_job.gd) owns the live offer and validates the response. Phone history is informational and cannot restore an expired offer.

The first release includes the existing chart and Skills screens, campaign balance, current weather, the in-game calendar, crew roster, camera and personal notes. General NPC dialogue and relationships, unsolicited offers from other characters, private messaging, marketplace, banking transactions and forecasting remain future work.

Run `res://tests/verify_smartphone.gd` with isolated APPDATA containing `houseboat-phone-`. The fixture loads the actual world and exercises preview, contact discovery, notifications, mowing response and profile persistence. Use a graphical playtest to review the three designs, keyboard and mouse behavior, and capture.
