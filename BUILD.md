# Build from source

## Requirements

Use Windows x64, PowerShell, and LLVM-MinGW. The verified toolchain is **LLVM-MinGW 20261020 UCRT x86-64**, which uses Clang 23.1.4. Download `llvm-mingw-20261020-ucrt-x86_64.zip` from the [official LLVM-MinGW release](https://github.com/mstorsjo/llvm-mingw/releases/tag/20261020).

The official toolchain ZIP has this SHA-256 digest.

```text
fd5462b7f5d93b2ff981fcd3f9c7e427e47f3203c64ea91c27bcc444eebd74cd
```

## Compile the patch

```powershell
git clone https://github.com/XssentialPilar/TWD-TDSeries-Screen-Patch-.git
Set-Location TWD-TDSeries-Screen-Patch-
$compiler = 'C:\toolchains\llvm-mingw-20261020-ucrt-x86_64\bin\x86_64-w64-mingw32-clang++.exe'
.\build.ps1 -CompilerPath $compiler
```

Use the path to the extracted compiler on your system. If the compiler is on your PATH, run `.\build.ps1` directly.

| File | Purpose |
| --- | --- |
| `screen_patch.cpp` | Windows DLL entry points and the native display changes |
| `adaptive_ui.lua` | Interface layout rules embedded in the DLL |
| `build.ps1` | Generates `dist/adaptive_ui.inc` from the Lua source and compiles `dist/dinput8.dll` |
| `package.ps1` | Builds the install ZIP and generates its SHA-256 file |

To verify the compiled DLL, run the following with the tools bundled in LLVM-MinGW.

```powershell
$readobj = Join-Path (Split-Path -Parent $compiler) 'llvm-readobj.exe'
& $readobj --file-headers --coff-exports .\dist\dinput8.dll
```

The headers should show `IMAGE_FILE_MACHINE_AMD64` and `IMAGE_FILE_DLL`. The export table should include `DirectInput8Create`. For installation, follow the instructions in the [README](README.md).

## Build the install ZIP

```powershell
.\package.ps1 -Version 0.3.18 -CompilerPath $compiler
```

The script writes the Windows x64 ZIP and `SHA256SUMS.txt` to `release/v0.3.18/`. Use the generated checksum to verify that ZIP. Linker and archive timestamps can cause the hash to differ from the GitHub release download.
