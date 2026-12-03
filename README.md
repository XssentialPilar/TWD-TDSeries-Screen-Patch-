# TWD Definitive Screen Patch

A Windows x64 display patch for *The Walking Dead: The Telltale Definitive Series*. It adapts the viewport and interface to the active display dimensions. The supported Steam build is **5952618**.

[Download the latest release](https://github.com/XssentialPilar/TWD-TDSeries-Screen-Patch-/releases/latest) · [Changelog](CHANGELOG.md)

## Features

- **3D camera.** At 16:9 (1920 × 1080), the game keeps its original field of view and framing. For scenes framed at 16:9, a wider display such as 3440 × 1440 shows more on the left and right. A taller display such as 1920 × 1200 shows more above and below. The 3D scene fills the viewport at each of these ratios.
- **Interface.** HUD and menu adjustments also apply at 16:9. The patch scales the interface uniformly and keeps cursor selection aligned with its graphics. Supported menu backgrounds and overlays expand to cover the display.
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

## Verification and troubleshooting

- In-game checks covered 1920 × 1080, 1920 × 1200, and 1280 × 1024. Season 3's inventory correction was recorded in gameplay at 1920 × 1200.
- Season 4 projection and cursor tests covered 18 render sizes, including ultrawide and portrait. Simulated layout tests exercised nine consecutive aspect changes. Visual checks across Season 4 episodes are pending.
- The patch writes `TWD_Definitive_ScreenPatch.log` beside `WDC.exe`. If you report a layout issue, include the season, episode, display resolution, input method, and a screenshot or relevant lines from that log.
