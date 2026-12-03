# Player Detector By @tiktoklucas._.01

A Roblox client-side player scanner and ESP. This project is independent from the ESP Props repository.

## Current version

- **Version:** 2.0.4
- **Main script:** PlayerDetector.lua

## Interface

- Premium ruby red, gold, and black visual theme.
- Left navigation rail with separate Players, Report, Monitor, Settings, and Credits pages.
- Animated centered loading screen.
- Custom in-script PD crest logo (no external image upload required).
- Creator avatar loaded from Roblox UserId `2219130160` and displayed with the Roblox username `LucaslcGamer12`.
- Creator TikTok displayed as `@tiktoklucas._.01`.
- Animated minimize-to-logo, restore, and close transitions.
- The original crown/shield/PD PNG logo is downloaded from this repository and used in the sidebar, footer and floating minimized button when the executor supports custom image assets.
- The logo loader checks getcustomasset, getsynasset, getcustomassetfromurl, writefile and available HTTP request helpers. Its versioned local filename avoids old image cache files.
- When the executor does not support custom image assets, a more detailed built-in ruby/gold shield crest is drawn instead of a plain PD box.
- The Credits page reports whether the PNG loaded or which executor capability is missing.
- The minimized logo button can be dragged around the screen; dragging does not trigger restore.
- Larger sidebar branding, clearer navigation typography, wider spacing, larger circular Roblox headshots and more readable player rows.
- Draggable main window.

## Player scanner and ESP

- Lists players currently present in the session.
- Uses Brookhaven-aware movement thresholds: ordinary skate speed around 50 is below the alert threshold.
- Skips behavior scoring while a player is seated in a car or aircraft, and resets movement history on exit.
- Does not score jump height or airborne movement, so trampoline launches and flying-vehicle movement are not treated as suspicious.
- Treats sudden position snaps as possible Brookhaven house/location teleports or lag corrections; it resets movement sampling and applies a short grace period instead of adding suspicion.
- Requires repeated high-speed, on-ground, unseated movement samples instead of flagging one sudden movement.
- Samples observable movement and Humanoid properties.
- Updates the player list automatically.
- Green: no unusual signal observed.
- Yellow: a signal worth observing.
- Orange: medium behavior suspicion.
- Red: high behavior suspicion.
- Black: reserved for trusted server confirmation; behavior score alone never turns a player black.
- ESP can be enabled or disabled in Settings.

## Reports

- Generate a snapshot of the current player analysis.
- Review the report in the Report tab.
- Unlock editing and modify the report text.
- Finish editing and copy the report separately.
- Copy is optional; the report is not automatically copied when generated.

## Monitor

- Displays LogService messages exposed to this local client.
- Displays local-client memory metrics and an FPS estimate.
- It does not read other players' private consoles or memory.

## Running

1. Open PlayerDetector.lua.
2. Copy the complete file into a compatible Roblox client-side Luau execution environment.
3. Execute it while inside a Roblox experience.
4. Use the left sidebar to navigate between pages.

The script may use `gethui`, `setclipboard`, `writefile`, `getcustomasset`, `getsynasset`, `getcustomassetfromurl`, and HTTP request helpers when the execution environment provides them. Roblox `ImageLabel` cannot display an arbitrary GitHub HTTP URL directly: the executor must convert the PNG into a local asset. When that is unavailable, the script displays its built-in shield crest and exposes the logo loading status on the Credits page. Player and creator profile images use Roblox `rbxthumb://` avatar thumbnail URIs.

## Detection limitations

This is a **client-side heuristic tool**, not proof that a player is using an executor.

A client-side script cannot reliably identify another player's executor, enumerate private running scripts, read their console, or inspect their process memory. The memory and log panels refer only to data exposed to this local client.

Vehicles, game-specific movement mechanics, latency, respawns, and legitimate teleports can produce unusual values. Scores can therefore produce false positives and should not be treated as definitive accusations. Vehicle filtering relies on the character Humanoid having a SeatPart, and airborne movement is intentionally not scored to avoid false positives from flying vehicles and trampoline launches. This reduces false positives but can also miss some airborne movement exploits. A custom vehicle system that does not seat the Humanoid and keeps the character grounded may need a game-specific adjustment.

Black / trusted confirmation is only available in a game that implements a server-side RemoteEvent named `PlayerDetectorServerConfirmed` and sends confirmations after authoritative server verification. Brookhaven does not provide this custom integration.

## Project separation

This repository contains only **Player Detector By @tiktoklucas._.01**. It is separate from the ESP Props project.
