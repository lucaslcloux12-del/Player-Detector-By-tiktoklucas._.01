# Player Detector By @tiktoklucas._.01

A standalone Roblox client-side player scanner and ESP. This repository is independent from the ESP Props project.

## Current version

- **Version:** 1.0.0
- **Main script:** PlayerDetector.lua

## Features

- **Player Scanner:** lists the other players currently present in the session.
- **Behavior Detection:** assigns a suspicion score using observable character movement and humanoid properties.
- **Color-coded ESP:**
  - **White:** no unusual signal observed.
  - **Yellow:** a signal worth observing.
  - **Orange:** multiple or stronger unusual signals.
  - **Red:** a high behavior score.
  - **Black:** reserved for a trusted server confirmation. The score alone never produces a black label.
- **Tracers:** draws a line from the bottom-center of the screen to each visible player.
- **Log Monitor:** displays messages exposed by this client's LogService.
- **Memory Monitor:** displays memory metrics exposed for this local client, plus a local FPS estimate.
- **Suspicion Report:** creates a text report and copies it when the runtime provides a clipboard function.
- **Draggable and minimizable UI:** drag the header to move the panel; minimize it to a small restore chip.

## Running

1. Open PlayerDetector.lua.
2. Copy the complete file into your Roblox client-side Luau execution environment.
3. Execute it while inside a Roblox experience.
4. Use the top controls to toggle ESP and tracers, and use the tabs to view players, logs, and local monitoring.

The script uses Roblox client APIs and optionally uses gethui or setclipboard when those functions are provided by the execution environment. If they are unavailable, the UI falls back to PlayerGui and report copying is skipped.

## Detection limits

This is a **client-side heuristic tool**, not proof that another player is cheating.

A client-side script cannot reliably identify another player's executor, enumerate their private running scripts, read their console, or inspect their process memory. The memory and log panels refer only to data exposed to this local client.

Movement and humanoid properties can be changed legitimately by a game's mechanics, vehicles, latency, respawns, or teleports. The score can therefore produce false positives. It should be treated as an indicator for review, never as a definitive accusation.

### Color black / trusted confirmation

Black is only used when the experience's server sends a confirmation through a RemoteEvent named PlayerDetectorServerConfirmed in ReplicatedStorage. The server should fire that event with the confirmed player's UserId and an explanation only after its own authoritative verification.

Brookhaven does not provide this custom server integration, so the black state is normally unavailable there. No client-only movement heuristic is treated as confirmation.

## Project separation

This repository contains only **Player Detector By @tiktoklucas._.01**. It is not the ESP Props repository and does not include or modify its code.

## License

No license has been added yet. All rights remain with the repository owner unless a license is added.
