# DXHR Mac Launcher

Play the Mac version of *Deus Ex: Human Revolution – Director's Cut* (Steam, app 238010)
on an Apple silicon Mac. That version is a 32-bit Intel program, which macOS no longer
starts. The launcher holds a [mac32](https://github.com/jaysonvirissimo/mac32) runtime,
which runs 32-bit Mac programs in a 64-bit process under Rosetta 2.

- It contains no game files. You need your own copy of the game on Steam.
- Steam checks that you own the game, as usual.
- It is an early version. The game has been played through the first mission, with saving
  and loading. Version 0.2.0 was played for about 20 minutes, in Detroit, that of
  0.3.0 for about 10 minutes, two builds leading up to 0.4.0 for about an hour, the
  runtime of 0.5.0 for about half an hour, and that of 0.6.0 for about 20 minutes.
  0.6.1 changes only how mouse movement is handled, and was played for a few minutes.
  0.6.2 makes texture uploads safer, and was played for about 20 minutes.
  0.6.3 corrects how errors are reported to the game, and was played for about 10 minutes; the voices sound fine.
  0.6.4 brings the runtime up to date with the main mac32 project. It was played for about 15 minutes.
  0.6.5 draws faster: about 6% more frames per second in a street in Detroit. It was played for about 5 minutes.
  0.6.6 corrects a rare error in how the game is told about failed calls, and compares shader values a little faster. It was played for about 35 minutes. Later parts of the game have not been tested.

## What you need

- An Apple silicon Mac with macOS 26.0 or later. Only one setup is tested: a Mac mini M1
  with macOS 26.7.3.
- Rosetta 2. If it is missing, open Terminal and run `softwareupdate --install-rosetta`.
- Steam, and the Mac version of the game installed with it. Steam build 235963 is the
  tested one. The launcher tells you when yours is different.

## Install and play

1. **[Download DXHR Launcher 0.6.6](https://github.com/jaysonvirissimo/dxhr-mac-launcher/releases/download/v0.6.6/DXHR-Launcher-0.6.6-mac32-ddc8582.zip)**
   and open the zip. Move **DXHR Launcher** to your Applications folder.
2. Open **DXHR Launcher**. macOS blocks it the first time, because the launcher is not
   registered with Apple. Click **Done**.
3. Open **System Settings > Privacy & Security**, scroll down to the message about DXHR
   Launcher, and click **Open Anyway**. You do this once for each version.
4. Click **Play**. If Steam is not open, the launcher opens it: sign in, then click
   **Play** again. Keep Steam open while you play.
5. macOS can ask whether DXHR Launcher may find devices on your local network. The question
   most likely comes from the Steam library in the game. The game is tested with **Allow**.

**Updating from an earlier version:** quit the game, download the new version, and replace the old
**DXHR Launcher** in your Applications folder. Then do steps 2 and 3 again. Your saved games
and settings stay.

If the launcher does not find the game, click **Choose Game…** and select its application.

**Show frame rate** turns on the game's own overlay, with frames per second in a corner of
the screen, from the next **Play**. It slows the game down: on the tested Mac, a busy street in Detroit
ran at about 61 frames per second without it and 49 with it. Leave it off unless you need it.

**Faster drawing (experimental)** turns on a setting of the game that skips drawing data it has
already sent. A street in Detroit ran about 7% faster with it on the tested Mac. It is off by
default and was played for about an hour, without a problem: if colors, light or effects look wrong, turn it off.

## Known problems

- The game can be slow in places. On the tested Mac at 1920x1080, with shadows, SSAO and
  anti-aliasing off, a busy street in Detroit runs at about 66 frames per second standing still,
  with **Faster drawing** on and **Show frame rate** off. If the game is slow, turn off
  **Show frame rate** first, then shadows, then anti-aliasing and SSAO.
- The game stopped once at start, and once hung in the intro movies. Neither came back. If
  it happens, quit the game (Option-Command-Escape if necessary) and click **Play** again.
- Game controllers are not supported.

## Report a problem

1. In the launcher, choose **Help > Save Log for Bug Report…**. The saved copy has your
   account name, home folder and Steam ID removed. Read it before you share it.
2. Choose **Help > Report a Problem…**, describe what happened, and attach the file.

**Show Logs** shows the original logs, in `~/Library/Logs/DXHR Launcher/`. Do not post
those: they contain your account name and Steam ID.

## What the launcher changes

Before each start, the launcher sets a few values in the game's preferences:

- It turns off the game's options window and its specification alert.
- If the screen mode in the file is not one that your display has, it sets the display's
  current mode.
- It turns the frame rate overlay on or off.
- It turns the game's `TrackSharedFragmentShaderConstState` setting on or off (**Faster drawing**).

When it changes the file, it keeps the text from before next to it, as
`Preferences Data.launcher-backup` in
`~/Library/Application Support/Feral Interactive/Deus Ex Human Revolution - Directors Cut/`.
It does not change the game's application or your saved games.

## Remove it

Move **DXHR Launcher** to the Trash. To remove everything, also delete the folder
`~/Library/Logs/DXHR Launcher` and the file `Preferences Data.launcher-backup` (see above),
and run `defaults delete io.github.jaysonvirissimo.dxhr-mac-launcher` in Terminal.

## Build it yourself

You need:

- Xcode 26.2 as `/Applications/Xcode-26.2.app`, next to the current Xcode. Newer versions
  do not link 32-bit code, and the runtime's guest libraries are 32-bit code. It is used
  only through `DEVELOPER_DIR`; the system default does not change.
- The LLVM source that the mac32 README asks for, to build the guest C++ libraries.

```
launcher/build.sh
```

The result is `build/DXHR Launcher.app`. The script builds the runtime and then the
launcher. It takes the runtime source from `$MAC32_DIR`, or from a clone at `../mac32`, or
from a checkout that it makes in `mac32/` of the commit in
[`launcher/runtime.conf`](launcher/runtime.conf). `launcher/build.sh --no-runtime-build`
uses the runtime that is built there already.

- `launcher/test.sh` runs the launcher's tests. They do not start the game.
- `launcher/release.sh` makes the zip for a release, in `build/release/`.
- `DXHR Launcher.app/Contents/MacOS/DXHRLauncher --check` prints what **Play** would find
  (the game, the runtime, Steam, the preferences) and starts nothing.

How it works and how it was made:

- [`SOFTWARE_DESIGN_DOCUMENT.md`](SOFTWARE_DESIGN_DOCUMENT.md): the design and the milestones.
- [`findings.md`](findings.md): what was found and what works, step by step.

## License

GPL-3.0-or-later, the same as mac32. The launcher follows the design of the
[DiRT 3 launcher](https://github.com/PipeKnight/dirt3-apple-silicon-launcher) by
PipeKnight, and the runtime includes work from it.

This project is not made or endorsed by the game's developers or publishers, by Feral
Interactive, by Valve or by Apple. Their names and trademarks belong to them.
