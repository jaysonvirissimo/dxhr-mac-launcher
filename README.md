# DXHR Mac Launcher

Starts *Deus Ex: Human Revolution – Director's Cut* (the Mac version from Steam, app
238010) on Apple silicon. The Mac version is a 32-bit Intel program that macOS no longer
starts. The launcher holds a [mac32](https://github.com/jaysonvirissimo/mac32) runtime,
which runs 32-bit Mac programs in a 64-bit process under Rosetta 2.

This is a personal project for one machine (Mac Mini M1, macOS 26.7.3, Steam build
235963 of the game). It contains no game files. Steam does the ownership check as usual.

- [`SOFTWARE_DESIGN_DOCUMENT.md`](SOFTWARE_DESIGN_DOCUMENT.md): the design and the milestones.
- [`findings.md`](findings.md): what was found and what works, step by step.

## Requirements

- An Apple silicon Mac with Rosetta 2.
- The game, installed with Steam.
- Xcode 26.2 as `/Applications/Xcode-26.2.app`, next to the current Xcode. Newer versions
  do not link 32-bit code, and the runtime's guest libraries are 32-bit code. It is used
  only through `DEVELOPER_DIR`; the system default does not change.
- The LLVM source that the mac32 README asks for, to build the guest C++ libraries.

## Build

```
launcher/build.sh
```

The result is `build/DXHR Launcher.app`.

The script builds the runtime and then the launcher. It takes the runtime source from
`$MAC32_DIR`, or from a clone at `../mac32`, or from a checkout that it makes in `mac32/`
of the commit in [`launcher/runtime.conf`](launcher/runtime.conf).
`launcher/build.sh --no-runtime-build` uses the runtime that is built there already.

`launcher/test.sh` runs the launcher's tests. They do not start the game.

## Use

Open `DXHR Launcher.app` and click **Play**.

- If Steam is not open, the launcher opens it. Sign in, then click **Play** again.
- Before each start, the launcher sets three values in the game's preferences so that the
  game's options dialog and its specification alert do not show. That dialog is where the
  game asks for a screen mode on its first start, so when the screen mode in the file is not
  one of the display's, the launcher sets it to the display's current mode. If it changes the file,
  the text from before is kept next to it as `Preferences Data.launcher-backup`.
- **Show frame rate** turns on the game's own performance overlay (frames per second and
  frame time, in a corner of the screen) at the next **Play**. The launcher sets
  `ShowPerformanceStats` in the game's preferences to 1, and back to 0 when the box is
  cleared.
- Each session writes a log in `~/Library/Logs/DXHR Launcher/`. **Show Logs** shows the
  newest one. If the game stops with an error, the launcher shows the last 60 lines.
- `DXHR Launcher.app/Contents/MacOS/DXHRLauncher --check` prints what **Play** would find
  (the game, the runtime, Steam, the preferences) and starts nothing.

## License

GPL-3.0-or-later, the same as mac32. The launcher follows the design of the
[DiRT 3 launcher](https://github.com/PipeKnight/dirt3-apple-silicon-launcher).
