# Night City Quick Travel

A small Cyber Engine Tweaks (CET) Lua mod for Cyberpunk 2077.

Set a waypoint on the world map, close the map, then press your own hotkey to move V to that location. The mod uses the game's mappin system and teleportation facility; it does not replace game files.

## Requirements

- Cyberpunk 2077 2.51
- Cyber Engine Tweaks 1.39.2 or newer

## Install

1. Copy the `NightCityQuickTravel` folder into:
   `Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/`
2. Start the game.
3. Open CET Overlay → Bindings.
4. Find **NightCityQuickTravel — Teleport to map waypoint** and assign a key.
5. Set a waypoint on the map, close the map, and press the key.

CET does not permit mods to ship a default key binding, so the hotkey must be assigned once in the Bindings screen. The panel button works without assigning a hotkey.

## CET panel\n\nThe mod draws a native ImGui window inside the CET overlay. It has a direct teleport button, live status, destination coordinates while travelling, and a cancel-and-return button. It uses CET's built-in UI API and does not require Native Settings or another UI framework.\n\n## Safety behaviour

- The first version is intended for use on foot; it refuses to start while V is mounted in a vehicle.
- After teleporting, it waits for the destination to stream in and checks for a walkable surface.
- If no suitable surface is found, it sends V back to the original position.
- This is an experimental first build. It has not yet been verified in a live game session.

## Notes

The hotkey uses the currently tracked map marker. If there is no tracked marker, it looks for a manually placed map pin.

See [CHANGELOG.md](CHANGELOG.md) for changes.
