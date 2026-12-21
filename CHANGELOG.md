# Changelog

## 0.2.1 — Overlay visibility fix

- Track CET overlay open / close events and render the mod panel only while the CET overlay is visible.
- Prevent the ImGui panel from remaining on screen after closing the CET overlay.

## 0.2.0 — Configurable travel and safety

- Added persistent CET panel settings.
- Added optional transport of V's currently mounted vehicle.
- Added confirmation flow with an 8-second expiry; a second hotkey press or panel confirmation starts the trip.
- Added cutscene / restricted-scene lock using the PlayerStateMachine SceneTier.
- Added animation lock for lore animation scenes, workspots and takedowns.
- Added a safety re-check during travel; a newly restricted state aborts the trip and returns the moved object.
- Added vehicle landing clearance checks around the landing footprint.

## 0.1.1 — Native CET overlay panel

- Added a native ImGui window inside the CET overlay.
- Added a direct teleport button, live travel status, destination coordinates, and cancel-and-return action.
- Updated installation instructions.

## 0.1.0 — Initial prototype

- CET hotkey for teleporting to the tracked map waypoint.
- Uses the native mappin and teleportation systems.
- Waits for world streaming and attempts to validate the landing surface.
- Returns V to the starting position if the landing area does not load safely.
