# TWD Definitive Screen Patch

A Windows x64 display patch for *The Walking Dead: The Telltale Definitive Series*. It adapts the viewport and interface to the active display dimensions. The supported Steam build is **5952618**.

[Download the latest release](https://github.com/XssentialPilar/TWD-TDSeries-Screen-Patch-/releases/latest) · [Changelog](CHANGELOG.md)

## Features

- **Screen fit.** The 3D view fills the game window or fullscreen display at the aspect ratio you choose. At 1920 × 1200 (16:10), you see more of the scene above and below. At 3440 × 1440 (ultrawide), you see more on both sides.
- **Interface.** The HUD and menus adapt to the selected aspect ratio, including 16:9. The patch keeps cursor selection aligned with the controls you see. Supported menu backgrounds and overlays expand to fill the display.
- Keeps subtitles within safe margins while preserving their alignment. Aligns the season selector title and description with the selected card.
- **Season 1.** Adjusts the menu artwork and navigation margins. Mouse interaction follows the visible selection dot.
- **Season 2.** Adapts the menu backdrop and keeps the current chapter action on the selected card.
- **Season 3.** Fits interaction icons near screen edges and keeps the inventory icons, labels, and click targets together as the display format changes.
- **Season 4.** Fits the original UI canvas to the active viewport. Tutorials, item notices, and back controls adjust as groups, and dialogue and quick-time interfaces use the same projection as the cursor.

## Installation

1. Close the game and download `TWD-Definitive-Screen-Patch-v0.3.18-win-x64.zip` from the latest release.
2. In Steam, open the game's installed files and locate `WDC.exe`.
3. If that folder already contains `dinput8.dll`, save a backup before replacing it. The game loads one DLL under that filename.
4. Extract `dinput8.dll` from the ZIP and place it next to `WDC.exe`. Start the game through Steam.

The patch applies in memory. The game executable, asset archives, and save files stay in place. To uninstall, close the game, remove the patch DLL, and restore any DLL you backed up.

## Build from source

Use Windows x64, PowerShell, and LLVM-MinGW. From the repository root, run `.\build.ps1` if the compiler is on your PATH, or supply its path.

```powershell
.\build.ps1 -CompilerPath 'C:\path\to\x86_64-w64-mingw32-clang++.exe'
```

The build embeds `adaptive_ui.lua` and writes `dist/dinput8.dll`. The DLL forwards DirectInput calls to Windows and checks the game build before applying the patch.

See the [build guide](BUILD.md) for the verified compiler download, DLL checks, and instructions to rebuild the install ZIP.

## Verification and troubleshooting

- In-game checks covered 1920 × 1080, 1920 × 1200, and 1280 × 1024. Season 3's inventory correction was recorded in gameplay at 1920 × 1200.
- Season 4 projection and cursor tests covered 18 render sizes, including ultrawide and portrait. Simulated layout tests exercised nine consecutive aspect changes. Visual checks across Season 4 episodes are pending.
- The patch writes `TWD_Definitive_ScreenPatch.log` beside `WDC.exe`. If you report a layout issue, include the season, episode, display resolution, input method, and a screenshot or relevant lines from that log.
