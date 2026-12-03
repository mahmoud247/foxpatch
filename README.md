# foxpatch

In-memory simulation-step cap patcher for GTA VI (Xbox Series build v1.0.2.1) running through foxhound / Victory layer.

## What it does

The title clamps its simulation step to **1/15 s (0.06666667 s)**. Below 15 rendered fps the world runs in slow motion — steering feels laggy, cars are nearly undrivable.

This patcher raises the cap to **150 ms** so the world advances at **real time** down to ~7 fps instead of grinding to a halt at 15 fps.

**Verified:** frame delta 34 ms → sim step 33.7 ms (99% real time). Window title reports steady fps and the car actually turns when you turn the stick.

## Pair with Lossless Scaling

Since RTX 20-series cards can't do DLSS Frame Generation, use **Lossless Scaling** with **LSFG 3** at **2× multiplier** for display-only smoothness:

- **FrameGeneration = LSFG3**
- **LSFG3Mode = X2**
- **Scaling: Off**
- **Capture: DXGI**

This takes base ~11–14 fps and outputs ~22–28 fps to the monitor. Generated frames are display-only — input latency stays the same as base fps.

## Usage

1. Start the game through Foxhound (`Foxhound.exe` → Play) and wait until you're in-game.
2. Open PowerShell and run:

   ```powershell
   & '.\fox-patch.ps1' -CapMs 150 -Rate 0



Or double-click `play-patched.cmd` — it launches Foxhound, waits for the game, and applies the patch automatically.

3. You should see `cap set to 150 ms` and `read back 150`.

## Important caveats

* **RAM-only:** nothing on disk is changed. The patch lives in memory and is gone when the game exits — re-apply every launch.
* **Build-specific:** tested on **GTA VI Xbox Series v1.0.2.1** with **foxhound v0.8.2**. Offsets change with game updates or different builds.
* **Not a fps fix:** this fixes *world speed*, not frame rate. If you're at 8 fps, the game still renders at 8 fps — it just moves at real speed instead of slow motion.
* **Tested on RTX 2070 SUPER:** your mileage may vary on other hardware.
* **Do not upload:** game files, `.rpf` archives, shader caches, logs, saves, or NVIDIA Streamline SDK folders.

## Options

| Switch | Default | What it does |
| --- | --- | --- |
| `-CapMs 150` | 150 | Max simulation step in ms |
| `-Rate 0` | 0 | Pin title frame rate (fps); 0 = off |
| `-Status` | — | Read state back, change nothing |
| `-Restore` | — | Put cap and rate reads back to stock |
| `-WaitSec 900` | 0 | Wait up to N seconds for the title to map |

## Release

**v1.0** — Initial release

Files:

* `fox-patch.ps1` — the sim-step cap patcher
* `play-patched.cmd` — portable launcher (auto-detects Foxhound on any drive)

Download from the [Releases page](https://github.com/mahmoud247/foxpatch/releases) or clone the repo.

## Support

If this project helps you out and you want to support ongoing work, you can send a small one-time tip via Patreon:

* **One-Time Tip ($3):** [Buy Me a Coffee on Patreon](https://www.google.com/search?q=https://www.patreon.com/SolidSnake247/posts/buy-me-coffee-177088353)


## Disclaimer

This patcher was **written with AI assistance** (PowerShell + Win32 API calls via `Add-Type`). The code is rough around the edges — feel free to clean it up, add a GUI, or port it to other builds. Not affiliated with Rockstar, foxhound, or NVIDIA. Use at your own risk.

