# Night City Quick Travel

A Cyber Engine Tweaks (CET) Lua mod for Cyberpunk 2077.

Teleport V to the currently tracked world-map waypoint or to one of your saved custom waypoints. The mod uses the game's mappin system and teleportation facility; it does not replace game files.

## Requirements

- Cyberpunk 2077 2.51
- Cyber Engine Tweaks 1.39.2 or newer

No additional framework is required. CET provides the Lua JSON library used by the waypoint store.

## Install

1. Copy the `NightCityQuickTravel` folder into:
   `Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/`
2. Start the game.
3. Open the CET Overlay. The **Night City Quick Travel** window appears alongside CET's built-in pages.
4. Use **REQUEST TELEPORT** for the tracked world-map marker, or create a saved waypoint in the **SAVED WAYPOINTS** section.

You can also use a hotkey: open **Bindings** in the CET Overlay, find **NightCityQuickTravel — Teleport to map waypoint**, and assign a key. CET does not allow mods to ship a default key binding, so the hotkey must be assigned manually.

## Saved waypoints (0.3.0)

The waypoint manager can:

- Save V's current position.
- Save the currently tracked map marker.
- Teleport to a saved waypoint.
- Rename or delete saved waypoints.

Enter a name before saving. Each waypoint stores its world coordinates and the direction V was facing when it was created. Up to 100 waypoints are supported.

The mod creates `waypoints.json` beside `init.lua` the first time a waypoint is saved. This is a local mod data file, so the same waypoint library is available across save games on the same game installation. Back up this file before reinstalling or removing the mod.

**Important:** in 0.3.0, saved custom waypoints appear in the CET panel and can be used for teleportation. They are not yet added as visible pins to the game's native world map. Native map-marker integration is planned for a later release.

## Travel options

The CET panel has four configurable options:

- **Transport mounted vehicle with V** — moves the vehicle V is currently driving instead of moving V on foot. Disabled by default. Vehicle landing is experimental; use open, level areas.
- **Require confirmation before teleport** — first activation requests confirmation. Confirm in the panel or press the hotkey again within 8 seconds.
- **Block during cutscenes / restricted scenes** — blocks teleportation while the player's scene tier is restricted.
- **Block during V animations / workspots** — blocks teleportation during lore animations, workspot interactions and takedowns.

Settings are saved automatically to `settings.cfg` beside the mod's `init.lua`. The shipped config contains the safe defaults; changing an option in the CET panel updates the file.

## CET panel

The mod draws a native ImGui window inside the CET overlay. It includes a teleport request button, live travel status, destination coordinates while travelling, a cancel-and-return button, travel settings, and the saved waypoint manager. It uses CET's built-in UI API and does not require Native Settings or another UI framework.

The panel is rendered only while the CET Overlay is visible. The mod tracks CET’s `onOverlayOpen` and `onOverlayClose` events, so the panel disappears with the overlay instead of remaining on screen during gameplay.

## Safety behaviour

- Confirmation is enabled by default to reduce accidental activation.
- Scene and animation locks are enabled by default.
- If a restricted scene or animation begins while the destination is streaming in, the travel operation is aborted and V / the moved vehicle is returned to the starting position.
- If no suitable landing surface is found, the moved object is returned to the starting position.
- Vehicle teleportation checks nearby ground and overhead clearance, but unusual geometry can still cause problems. Test it in open areas first.

## Notes

The mod prefers the currently tracked map marker when using **REQUEST TELEPORT**. If there is no tracked marker, it looks for a manually placed map pin. Saved waypoints can be used independently of the currently tracked marker.

The 0.3.0 waypoint manager is a new feature and needs in-game testing, including checking that `waypoints.json` survives a full game restart. See [CHANGELOG.md](CHANGELOG.md) for changes.
