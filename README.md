# Night City Quick Travel

A Cyber Engine Tweaks (CET) Lua mod for Cyberpunk 2077.

Set and track a waypoint on the world map, then use the native CET panel button or your own hotkey to move V to that location. The mod uses the game's mappin system and teleportation facility; it does not replace game files.

## Requirements

- Cyberpunk 2077 2.51
- Cyber Engine Tweaks 1.39.2 or newer

## Install

1. Copy the `NightCityQuickTravel` folder into:
   `Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/`
2. Start the game.
3. Open the CET Overlay. The **Night City Quick Travel** window appears alongside CET's built-in pages.
4. Set and track a waypoint on the world map, then use **REQUEST TELEPORT** in the panel.

You can also use a hotkey: open **Bindings** in the CET Overlay, find **NightCityQuickTravel — Teleport to map waypoint**, and assign a key. CET does not allow mods to ship a default key binding, so the hotkey must be assigned manually.

## Travel options

The CET panel has four configurable options:

- **Transport mounted vehicle with V** — moves the vehicle V is currently driving instead of moving V on foot. Disabled by default. Vehicle landing is experimental; use open, level areas.
- **Require confirmation before teleport** — first activation requests confirmation. Confirm in the panel or press the hotkey again within 8 seconds.
- **Block during cutscenes / restricted scenes** — blocks teleportation while the player's scene tier is restricted.
- **Block during V animations / workspots** — blocks teleportation during lore animations, workspot interactions and takedowns.

Settings are saved automatically to `settings.cfg` beside the mod's `init.lua`. The shipped config contains the safe defaults; changing an option in the CET panel updates the file.

## CET panel

The mod draws a native ImGui window inside the CET overlay. It includes a teleport request button, live travel status, destination coordinates while travelling, a cancel-and-return button, and the settings above. It uses CET's built-in UI API and does not require Native Settings or another UI framework.

The panel is rendered only while the CET Overlay is visible. The mod tracks CET’s `onOverlayOpen` and `onOverlayClose` events, so the panel disappears with the overlay instead of remaining on screen during gameplay.

## Safety behaviour

- Confirmation is enabled by default to reduce accidental activation.
- Scene and animation locks are enabled by default.
- If a restricted scene or animation begins while the destination is streaming in, the travel operation is aborted and V / the moved vehicle is returned to the starting position.
- If no suitable landing surface is found, the moved object is returned to the starting position.
- Vehicle teleportation checks nearby ground and overhead clearance, but unusual geometry can still cause problems. Test it in open areas first.

## Notes

The mod prefers the currently tracked map marker. If there is no tracked marker, it looks for a manually placed map pin.

This is an experimental build and has not yet been verified in a live game session. See [CHANGELOG.md](CHANGELOG.md) for changes.
