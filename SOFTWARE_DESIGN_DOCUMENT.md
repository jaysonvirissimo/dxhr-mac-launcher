# Software Design Document: Deus Ex: Human Revolution on Apple Silicon

| Item | Value |
|---|---|
| Document status | Draft |
| Document owner | Jayson Virissimo |
| Target release | Launcher v0.6.6 |
| Target machine | Mac Mini M1, macOS 26.7.3 (25G342), Rosetta 2 installed |
| Target game | Deus Ex: Human Revolution – Director's Cut, Steam app 238010, build 235963 |
| Repositories | Refer to section 6.1 |
| Last updated | 2026-12-27 |

## 1. Overview

The Mac version of the game is a 32-bit Intel program. macOS 26 cannot start it.
mac32 is a compatibility layer that runs 32-bit Mac programs in a 64-bit process under Rosetta 2.
Stock mac32 cannot run this game.

This project does two things:

1. It extends a fork of mac32 (`jaysonvirissimo/mac32`) until the game is playable on the target machine.
2. It supplies a small launcher application (`jaysonvirissimo/dxhr-mac-launcher`) that starts the game with that runtime.

This document is in the launcher repository. It is the design for the two repositories.

**Priority, decided 2026-12-27:** the launcher works as well as possible on the target machine for the owner's playthrough of the
game in January 2027 (milestone M8). Work that does not help the playthrough waits until after it. The move of all the
corrections for this game into PipeKnight's general launcher is a long-term stretch goal (section 14).

## 2. Context

- The game is a Feral Interactive port. The main program is `i386` only.
- The game imports 1,843 symbols. `mac32 check --all` shows that upstream mac32 has no bridge for 479 of them (refer to `findings.md`).
- Some necessary libraries are fully absent from mac32: Carbon HIView controls, OpenSSL 0.9.8 `libcrypto`, `libbz2`, AVFoundation, GameKit, StoreKit, OpenCL, and asynchronous file I/O.
- A source review of mac32 found no malicious code. mac32 has one author, one self-test, and no commits after 2026-10-12.
- The DiRT 3 launcher runs a different Feral port on the same mac32 commit. It adds approximately 6,000 lines to mac32 as patch files, 16 small 32-bit test programs, and a Swift launcher. Its `PORTING-GUIDE.md` gives a procedure for this type of work.
- Xcode 27.2 and Command Line Tools 27.0 on the target machine cannot link 32-bit code (`ld: linking for i386 is no longer supported`). The mac32 guest libraries and the test programs are 32-bit code. The 64-bit host engine builds with Xcode 27.2.

## 3. Goals and non-goals

### Goals

- **First:** the owner can play the full game on the target machine in January 2027, without faults that stop play or lose progress, and with as few slow frames as possible (M8).
- The game starts from the launcher on the target machine.
- v0.1.0 gameplay acceptance requires completing the first mission, saving, quitting, and loading that save after relaunch.
- Steam continues to do the ownership check. The game files on disk do not change.
- The fork stays in a condition that upstream can merge.
- Each bridge correction has an automated test that runs without the game.

### Non-goals

- Before the playthrough: work for other Macs, upstream or the general launcher, and measurements that do not lead to a change in play here.
- Support for other Macs, other macOS versions, or other game builds before M7.
- Game controllers, Game Center, in-app purchases, and force feedback.
- A notarized release with a Developer ID. M7 decides whether it is worth the cost.
- A guarantee that upstream merges the work. The upstream maintainer is not active at this time.

## 4. Milestones

| Milestone | Result | Estimate | Status (2026-12-13) |
|---|---|---|---|
| M0. Toolchain | The fork builds from source. The self-test is successful. The fork clone has an `upstream` remote. | 1 day | Done |
| M1. Baseline | `mac32 check --all` output and a first launch log are recorded. | 1 day | Done |
| M2. Shared Feral corrections | The generic DiRT 3 changes are in the fork, each with its test. | 2 to 3 days | Done |
| M3. Main menu | The game shows its main menu. | 3 to 7 days | Done |
| M4. Gameplay | The first mission is complete. A save loads after a restart. | 3 to 10 days | Done (2026-12-13): the first mission is complete, and its save loads after a relaunch on mac32 `8d8f136` |
| M5. Launcher | The launcher application starts the game. | 1 to 2 days | Done (2026-12-13): the launcher starts the game and reports a clean exit (in-game Quit and Command-Q; Command-Q then cancel goes on); a start without Steam opens Steam and stops; a first run without preferences starts in fullscreen at the display's mode |
| M6. Upstream | Pull requests are open from fork topic branches against `Shagulka/mac32`. | 3 to 5 days | In progress. Pull request 2, the test harness, was merged on 2026-12-26. Pull request 22, float-to-text in libc++, is open. Ask the maintainer how the other groups are wanted before they are prepared. No new groups before M8 is done |
| M7. Release for other users | A non-technical user downloads the launcher, opens it, and plays, with the README as the only help. | 3 to 5 days | In progress (started 2026-12-15). Waits for M8, except for reports from users |
| **M8. The playthrough (first priority)** | The owner plays the full game on the target machine. | January 2027 | Preparation started 2026-12-27 |

Total: 2 to 4 weeks of work up to M6, and about one more week for M7. M3 and M4 have the largest risk. The results of each step are in `findings.md`.

### M8. The playthrough

What is known: the first mission is complete, and the sessions after it were in Detroit, the Sarif building and the FEMA camp. Later areas have not been played here. So
faults in later areas are a larger risk than the frame rate, which is about 66 fps in a busy street.

1. **One last engine change before the playthrough.** Launcher 0.6.6 with mac32 `ddc8582`: `b48781b` (faster comparison) and `a7992e0` (errno first used in a callback).
   Done 2026-12-27: about 35 minutes of play, no issue noticed, clean log. If anything looks wrong later, go back to 0.6.5.
2. **Longer sessions before the start.** 0.6.5 changed nearly all drawing and was played for only about 5 minutes. Play at least one session of an hour or more, with
   saves, loads and a change of area. Look for the faults listed in `findings.md`, "What to do next".
3. **Slow frames.** Only what a player feels: stops while an area loads or while walking. The mean frame rate in one street is no longer a target.
4. **Freeze.** When the playthrough starts, keep one version of the launcher. Keep the version before it as the way back. Do not update macOS during the playthrough
   without a copy of the saves and a test of the start.
5. **Copies of the saves** before the start and after each session, outside the folder that Steam synchronizes.
6. **During the playthrough:** correct only faults that stop play, lose progress or spoil the picture or sound. After each session, look at the log for new kinds of
   messages and crash reports. Each correction passes the tests before it goes into the version in use. Other findings go on a list for later.

Done when the ending is reached. The areas played and the faults found are then recorded in `findings.md`.

### M7. Release for other users

M7 does not wait for M6 (changed 2026-12-15). The launcher pins a fork commit that is checked in the game, so a release does not depend on review upstream. If review changes the runtime, that goes in a later release. Steps:

1. **Prebuilt download.** `launcher/build.sh` makes `DXHR Launcher.app` as now. `launcher/release.sh` packs it in a zip with its version and the mac32 commit in the name, and attaches it to a GitHub release. A user does not need Xcode or the LLVM source.
2. **Gatekeeper.** The first release keeps the ad hoc signature. The README shows, with screenshots, how to open an application from an unidentified developer (System Settings, Privacy & Security, Open Anyway). A Developer ID signature with notarization (99 USD each year) makes this step unnecessary. Decide after the first release, from the reports of users.
3. **Tests on other machines.** At least one other Apple silicon Mac, and the oldest macOS version that the release says it supports. The launcher refuses or warns on game builds other than the tested one (`--check` reports this already). Record the results in `findings.md`.
4. **README for users.** Put the user section first, the build section after it. Contents: what the launcher does and does not do (no game files; Steam checks ownership), requirements (Apple silicon, Rosetta 2, the game installed with Steam), download and first open, the local network question that macOS asks at the first start, sign-in to Steam and **Play**, where the logs are and how to attach one to a bug report, known problems from `findings.md`, and how to remove the launcher and the preference backup.
5. **Bug reports.** An issue template that asks for the macOS version, the Mac model, the game build, and the session log. The launcher saves a copy of the log without the account name, the home folder and the Steam ID (`launcher/LogReport.swift`).

Done when a person who did not build the launcher installs it from the release with the README alone and reaches the main menu.

## 5. Existing solution

- **Stock mac32.** It stops at the first function that has no bridge. For this game, that occurs during startup.
- **DiRT 3 launcher.** It keeps its mac32 changes as patch files in the launcher repository. Generic changes and game-specific changes are together in `src/`. This is quick to build, but upstream cannot merge it without rework.

## 6. Proposed solution

### 6.1 Repositories

The project uses six repositories. We write to two of them.

| Repository | Role | Local clone | State on 2026-12-13 |
|---|---|---|---|
| `jaysonvirissimo/mac32` | Runtime fork. All our runtime changes go here as commits, not patch files. | `~/Projects/mac32` | `master` at `8d8f136`, 85 commits after upstream |
| `jaysonvirissimo/dxhr-mac-launcher` | Launcher application, build script, findings log, and this document. | `~/Projects/dxhr-mac-launcher` | `main` has this document, the findings log and the launcher |
| `Shagulka/mac32` | Upstream. Read-only for us. It receives our pull requests. | None. It is the `upstream` remote of the fork clone. | `master` at `dcfed5b` (tag `v0.1`) |
| `PipeKnight/dirt3-apple-silicon-launcher` | Reference project. Read-only for us. | `~/Projects/dirt3-apple-silicon-launcher` | `v0.8.0` |
| `PipeKnight/mac32-game-launcher` | General launcher for many games. Public since 2026-12-15. Read-only for us until the later work in section 14. | None | Preview 25 is released. The Preview 26 development build has this game. |
| `PipeKnight/mac-game-compatibility` | Game profiles, runtime patches and test results for the general launcher. **Private**: its findings do not go into our public repositories. | None | Access since 2026-12-18. |

Relations between the repositories:

- The two repositories that we write to use GPL-3.0-or-later. This agrees with upstream.
- The fork clone has two remotes. `origin` is the fork. `upstream` is `Shagulka/mac32`. Add `upstream` during M0.
- The launcher repository records the fork commit that each launcher release uses in `launcher/runtime.conf`. When it is necessary, the build script makes a checkout of that commit at `mac32/` (not tracked).
- A git submodule was the first design. It is not possible: the launcher repository uses SHA-256 object names, the fork uses SHA-1, and git does not join the two as a submodule.
- During development, the launcher build script uses the adjacent clone at `../mac32` as an alternative to that checkout. Thus, a runtime change does not need a new commit in the launcher repository for each test.

### 6.2 Fork structure

The fork has two layers. Each layer is a separate group of commits.

| Layer | Location | Rule |
|---|---|---|
| Generic bridges | `src/` | macOS behavior that any program can use. A comment can name a game as an example. Each change has a test in `tests/`. |
| Game-specific patches | `patches/dxhr_*.c` | Applies only when the SHA-256 of the library agrees, as upstream does for Valve games. |

Rules for the fork:

- Obey upstream `CONTRIBUTING.md`. Regenerate generated files with `tools/gen_api.py`. Do not edit them manually.
- Keep each commit small and for one purpose.
- During development, commit directly to the fork `master` branch. `launcher/runtime.conf` in the launcher repository gives a commit of this branch.
- Before M6, divide the commits into topic branches from upstream `master` for the pull requests. Small, single-purpose commits make this possible.
- When a change comes from the DiRT 3 launcher, give credit to its author in the commit message. The two projects use GPL-3.0.

### 6.3 Toolchain

- Install Xcode 26.2 as `/Applications/Xcode-26.2.app`. The DiRT 3 launcher uses its macOS 26.2 SDK, and its linker can link `i386` code.
- Set `DEVELOPER_DIR` to that Xcode for each mac32 build. Do not change the system default with `xcode-select`. Do not open that Xcode in Finder.
- Record the Xcode version, the SDK version, and the game executable SHA-256 in the findings log.

### 6.4 Work sequence for missing functions

Use the procedure from the DiRT 3 porting guide:

1. Start the game with `mac32 run -v`.
2. Find the first failure in the log.
3. Write a small 32-bit test program that causes the same failure.
4. Correct the bridge.
5. Run the test program. Then run the game again to the same point.

Planned approach for the known gaps:

| Gap | Approach |
|---|---|
| Carbon HIView options window | Show the same choices with a standard Cocoa alert, or go directly to the game. GRID 2 in the DiRT 3 guide used this approach. |
| OpenSSL 0.9.8 `libcrypto` | Supply the small set of functions that the game calls. Use CommonCrypto and the Security framework. |
| `libbz2` | Send the calls to the system library. |
| Asynchronous file I/O, Apple Events, CoreFoundation streams | Adapt the DiRT 3 changes. |
| AVFoundation video | First, skip the startup videos. Add playback only if gameplay needs it. |
| GameKit, StoreKit, OpenCL, ForceFeedback | Return "not available". Do not bridge them. |
| Newer OpenGL calls | Add generic entries with `tools/gen_gl.py`. |

### 6.5 Launcher

The launcher follows the DiRT 3 launcher design, with fewer functions:

- A Swift AppKit application with a **Play** button, a **Choose Game** button, and a **Show Logs** button.
- It finds the game in the default Steam library.
- It makes sure that Steam is in operation before it starts the game.
- It sets `SteamAppId` and `SteamGameId` to `238010` for the game process only.
- Before each start, it sets three values in the game's preferences: `GameOptionsDialogShouldShow` = 0, `GameOptionsDialogShown` = 1, and `SpecificationAlerts\SeenSpecificationAlertUUIDDocsAndControls` = 1. When `ScreenW`, `ScreenH`, `ScreenR` and `ScreenD` are not a mode of the main display, it sets them to the current mode, because the dialog that it turns off would set them on a first start (problem 9 in `findings.md`). It changes no other value, except the overlay below. Before a change, it makes a copy of the file (`Preferences Data.launcher-backup`).
- A **Show frame rate** checkbox (added 2026-12-14) sets `Software\IndirectX\Direct3D\Config\ShowPerformanceStats` to 1 at the next start, and a value that is there back to 0 when it is cleared. The game then draws Feral's performance overlay (frames per second and frame time). The session log and `--check` give the choice.
- A **Faster drawing (experimental)** checkbox (added 2026-12-19, off by default) does the same with `TrackSharedFragmentShaderConstState` in that key: 1 when it is on, and a value that is there back to 0 when it is off. Measurements are in `findings.md`.
- It writes one log file for each session in `~/Library/Logs/DXHR Launcher/`. If the game stops with an error, it shows the last 60 lines.
- It contains the mac32 runtime at `Contents/Helpers/Mac32.app`. The build script (`launcher/build.sh`) makes the runtime from the fork (refer to section 6.1).
- `DXHRLauncher --check` prints what **Play** would find. It starts nothing and changes no file.
- The application and the runtime have ad hoc signatures, without the hardened runtime. A Developer ID signature is a decision for M7.

## 7. Alternative solutions

| Alternative | Decision | Reason |
|---|---|---|
| Run the Windows version with CrossOver or a Wine tool | Not selected for this project | It is the quickest way to play. But it does not use the Mac version, and it adds nothing to mac32. Use it as the fallback if M3 fails. |
| Keep changes as patch files, as the DiRT 3 launcher does | Rejected | Upstream cannot merge patch files easily. |
| Use the prebuilt upstream release | Rejected | The release has no bridges for this game. |
| Wait for upstream | Rejected | Upstream has had no commits after 2026-10-12. |

## 8. Testability

More tests decrease the total project time, but only tests of one type.
A full launch of the game is slow, and the game is large. A small test program runs in less than one second.
Thus, each bridge correction gets a test program. General coverage of all bridges is not a goal.

- **Test programs.** Add a `tests/` directory to the fork (`~/Projects/mac32/tests/`). Each file is a small 32-bit program that calls one API and examines the result. The DiRT 3 launcher has 16 examples of this type.
- **One command.** Add `make test`. It runs the upstream self-test and then all test programs.
- **Game checkpoints.** Keep a manual list in the findings log of the launcher repository: options window, main menu, new game, first mission completion, save, quit, and load that save after relaunch. Record the result for each fork commit that changes behavior.
- **Logs.** The launcher keeps each session log. A failure report includes the last 60 lines.

No monitoring or alerting is necessary. The software runs on one machine.

## 9. Cross-team impact

| Party | Impact |
|---|---|
| Upstream maintainer (Boris Khesin) | Receives small pull requests. Each one has a test. |
| DiRT 3 launcher author (PipeKnight) | We use the generic parts of that work. PipeKnight agreed on 2026-12-15 that we send them upstream. One pull request adds both of us to the contributors (refer to `upstream-plan.md`). |
| Valve and Feral Interactive | None. The project does not distribute game files and does not change the ownership check. |

## 10. Open questions

1. Which Xcode version is the last one that can link `i386` code? Xcode 26.2 can. Xcode 27.2 cannot.
2. Answered: the game shows the Carbon options window at each start until its preferences turn it off. The launcher turns it off and sets the screen mode that the window would set (problem 9 in `findings.md`).
3. Answered: yes, in `main` (`SecRequirementCreateWithString`, `SecCodeCopySelf`, `SecCodeCheckValidity`). The calls go to the host and the game continues; it has played through the first mission this way (refer to `findings.md`).
4. Answered: the fork has no Feral-specific changes to place. All of them are generic macOS behavior, so they go in `src/`.

## 11. Detailed scoping and timeline

| Week | Work |
|---|---|
| 1 | M0, M1, M2. Decision point: if the baseline log shows a CPU feature that Rosetta rejects, stop and use the fallback. |
| 2 | M3. Start M4. |
| 3 | Complete M4. M5. |
| 4 | M6. Margin for M3 and M4. |
| 5 | M7. |

## 12. Risks

| Risk | Likelihood | Effect | Response |
|---|---|---|---|
| Rosetta 2 is reduced after macOS 27. At WWDC 2025 Apple said that macOS 27 is the last release with full Rosetta, and that later releases keep a subset for older unmaintained games that use Intel frameworks. | High that Rosetta changes; not known whether the subset runs mac32 | mac32 runs the game's Intel code under Rosetta. Without it the game does not start, and this project has no replacement: an own x86 translator is research work and would very likely be slower. | Watch the macOS 28 betas. Run the self-test, `make test` and a game start on each beta. Record the result in `findings.md`. If the subset does not run mac32, the fallback in section 7 (the Windows version with a Wine tool) is the way to play, and M7 states the supported macOS releases. |
| Apple removes OpenGL. It is deprecated since macOS 10.14 and runs on Metal on Apple silicon. | Low in the next releases | The game draws through OpenGL (Feral's Direct3D translation is in the game). | No action now. A replacement would need a Direct3D 9 to Metal path in place of the one in the game, which is game-specific binary work. |
| A Steam update changes the game build. | Low (the game has had no update for years) | The bridges and the launcher's checks are for build 235963. | The launcher reports an untested build (`--check`). |

## 13. Optional work: performance

Started 2026-12-17. Players get the results with each launcher release. All frame rates here are from Detroit, standing still, at 1920x1080, with shadows, SSAO and anti-aliasing off. 0.2.0 went from about 33 to 45 fps. A busier street, with **Faster drawing** on and the frame rate display off, went from 56.4 (before the buffer sizes) to about 61 fps in 0.5.0. Item 2.8 is in 0.6.0 (2026-12-22). The correction for problem 10 (a notification stopped mouse movement) is in 0.6.1. 0.6.5 has the call queue and the changed parameters (66 fps in the busy street). **Since 2026-12-27 performance work continues only where it helps the playthrough (M8): slow frames that a player feels, not the mean frame rate in one street.** How to measure is in `findings.md`, "How to pick this up".

Avoiding Rosetta or drawing with Metal directly is not in this list: refer to section 12 for the reasons.

State at the start, on 2026-12-17 ("Shader cache, stutter and CPU profile" in `findings.md`): items 1 and 4 are done. A fix in the manner of dxhrfix (the Windows stutter fix) is not a live option: the game makes nearly all its shader programs while loading, and freezes were rare. The cost is the steady frame time. Standing still in Detroit, the game makes about 132,000 host calls per frame, and each costs 112 to 140 ns, almost all of it the two mode switches. That is about 15 ms per frame over all threads, against a 30.5 ms frame. So item 2 comes next.

1. **Measure first.** Done, except the Instruments profile. The frame log and host profile (`tools/log-frame-times.rb`, `tools/frame-stats.rb`), the call cost benchmark (`tools/callcost.c`) and the results are in `findings.md` and `baseline/`.
2. **Fewer and cheaper host calls.** Stages 1 to 3 are done, with the correction of stage 3 in fork `1e67a89`; results in `findings.md`, "Fewer host calls". Measured per frame before stage 1, standing still: 42% of the calls are trivial C library and pthread functions (`pthread_self` 24,300, `memcmp` 8,900, `pthread_setspecific` 8,300, `memcpy` 6,400, `pthread_getspecific` 4,100, `bzero` 2,500), and 19% are `CGLLockContext` and `CGLUnlockContext` pairs (12,500 each). Each call costs 109 to 163 ns, a lock pair 369 ns (`tools/callcost.c`). Stages, each kept only if `make test` passes and the Detroit frame rate is no lower:
   1. *Stage 0, the measuring setup.* Done 2026-12-17: per-call baseline, PipeKnight's frame measures in `tools/frame-stats.rb`, and the callers of the hot calls in the game.
   2. *Stage 1, a cheaper dispatch path.* Done 2026-12-17 (fork `0fa85a3`); measured in the game together with stage 2: simple signatures are planned once and called directly, 13 to 27 ns less per call. Small gain, generic.
   3. *Stage 2, trivial calls in guest code.* Done 2026-12-17 (fork `2e30c1a`, `0d75a23`): 13 names (`pthread_self`, keys, `memcmp`, `memcpy`, `bzero` and others) run as 32-bit code, at first through a thread block per guest stack and a stack map (replaced, refer to stage 3). About 4 to 23 ns per call instead of 110 to 140. `MAC32_HOSTCALLS=1` turns it off. In the game, with stage 1: 57,700 fewer host calls per frame, and Detroit standing still went from 32.9 to 39.5 fps (19.9%), control and candidate alternated twice. Stages 1 to 3 are in launcher 0.2.0.
   4. *Stage 3, the lock pairs.* Done 2026-12-18 (fork `391c703`). Feral's acquire function takes the context lock again when the thread already holds it (5 of 6 times). The nested depth is now counted in guest code, and only the outer pair goes to the host: a nested pair costs 11.5 ns instead of 361. In the game: Detroit 39.6 to 44.7 fps (12.9%), the Sarif office 92.4 to 97.6 (5.6%), with no loss in the 1% low. `MAC32_HOST_LOCKS=1` turns it off. **Corrected 2026-12-19 (fork `1e67a89`):** an unlock through `-[NSOpenGLContext unlock]` or `dlsym` after a nested lock freed the context too early, and a new context at the address of one destroyed while locked took over its count. The game showed no sign of either. The cost per call and the frame rate in Detroit did not change. It uses the thread storage of fork `d3f2083`, which replaced stage 2's thread blocks: PipeKnight found that keys numbered from 1 overwrite part of the host's thread identity.
   5. *Buffer sizes.* Done 2026-12-19 (fork `cfbe460`). mac32 asked GL for the size of a buffer at each `glMapBuffer`, and the main thread waited for GL's own thread. The engine now remembers it, and asks only when it is not certain. A busy street in Detroit went from 44.8 to 48.4 fps with the game's frame rate display on, and from 56.4 to 57.8 with it off. `MAC32_GL_BUFFERS=0` asks as before. Two faults in it are corrected in `d6c6470`.
   6. *Signature checks.* Done 2026-12-20 (fork `25de864`). The game checks its own code signature every minute on its main thread, which froze it for about 0.3 s. A check that passed is used again while the game's files are unchanged, and the real check runs on another thread. `MAC32_CODE_CHECKS=0` does each check in full.
   7. *Texture uploads.* Done 2026-12-20 (fork `3205155`, corrected in `3cf5fb5`). `glTexSubImage2D` from the program's memory made the caller wait for GL's own thread. The engine copies the pixels to its own pixel buffer first. Detroit went from 57.8 to 61.6 fps with the frame rate display off. `MAC32_GL_UPLOADS=0` passes the call on as before.
   8. *Slow entry to new areas.* Done 2026-12-20 (fork `0a38bb2`, `89de5a0`). The game's main thread searches tables of strings there. `qsort` runs in 32-bit code, and so does `CFStringGetLength` for strings that the program made: the host keeps the length in the string's handle and drops it when a call could have changed the string. In three pairs of the same work at the subway exit, 62% less time was lost in slow frames. `MAC32_HOST_SORT=1` and `MAC32_HOST_STRINGS=1` turn the two off. A normal play session with these was clean (2026-12-21). `CFStringCompareWithOptions` followed on 2026-12-22 (fork `79bb82b`): about 25% less time lost in the one stretch that could be compared. One normal play session had no faults (2026-12-22).
   9. *Stage 4, the GL parameter calls.* `glProgramEnvParameter4fvARB` was the largest count (15,892 of 56,848 host calls per frame). Send several calls to the host in one mode switch, each still its own OpenGL call with its own copied values. Merging them into one OpenGL call is rejected. Not started, and on hold: the game's own setting `TrackSharedFragmentShaderConstState` removes the fragment part, which leaves 952 of these calls per frame, and gives about 7% in Detroit (2026-12-19). The math functions are no longer before it: `sinf` and `cosf` stay on the host, and `__isnanf` and `__isfinitef` are a small optional step.

   Measure each stage with `tools/callcost.c`, then in the game: control and candidate engines alternated after a warm-up, with the light frame log, then one full frame log run for the call counts. Stages 1 and 2 and the string functions are generic and can go upstream as a later group after M6; stage 3 only with its correction; the thread storage needs the maintainer's view.
3. **Apple's OpenGL options.** The game's preferences have `UseMTGL` = 1 (the multithreaded OpenGL engine). Leave it at 1. PipeKnight tested it on an M4 (`mac-game-compatibility`, pull requests 8 and 9; private). A comparison on our M1 is optional and no longer the next step.
4. **Shader cache.** Done. The game's shader logs (`prewarm`) are written under mac32. Feral's `PrecompileShaders` changed nothing measured, and `UseShaderCache` is off and was not tested.

Done when a measurement shows the gain at the place of the report, and `make test` passes.

## 14. Stretch goal: the general launcher

Long-term stretch goal (changed 2026-12-27): all the corrections for this game are in PipeKnight's general launcher, so that it plays there as well as here. It has no date, and starts after the playthrough (M8) at the earliest. Until then, we answer PipeKnight's questions when that costs little, and faults that PipeKnight finds in our code still count.

Decided 2026-12-15: we try to move our work into `PipeKnight/mac32-game-launcher`, a general launcher in the pattern of the DiRT 3 launcher and this one.

State on 2026-12-15, from its README and source:

- Its Preview 26 development build already lists this game (Steam build 235963) as "saves and loads", with one known problem: the pause menu appears blue.
- It includes selected corrections from our fork at `8d8f136`. It does not name `eb66515` (CGFloat arguments). We told PipeKnight about that commit in [issue 3](https://github.com/PipeKnight/mac32-game-launcher/issues/3), and that the pause menu is not blue on our machine.
- It keeps its mac32 changes as patch files. Changes that upstream accepts in M6 can make some of these patches unnecessary.
- Performance, checked 2026-12-17 (the launcher at Preview 33, `mac-game-compatibility`, which we can now read, and the DiRT 3 launcher's `PERFORMANCE.md`): no work on the cost of host calls. DiRT 3's work is on GPU waits and settings. We took its measuring method (alternate control and candidate runs; 1% low, p95, p99). Our section 13 item 2 must fit two of its runtime patches: `mac32-cgl-context-ownership.patch` changes the same context fallback as stage 1 and adds a mutex to each `CGLSetCurrentContext`, and `mac32-legacy-games.patch` wraps `hostcall_dispatch`. We asked PipeKnight on 2026-12-17 whether he has work on call overhead, and offered ours ([comment](https://github.com/PipeKnight/mac32-game-launcher/issues/3#issuecomment-7831046439)).
- Performance, checked 2026-12-19: PipeKnight wants these changes and adapts them from our fork's commits. Preview 34 (2026-12-18) has stages 1 and 2 and the thread key fix. Preview 35 ([pull request 5](https://github.com/PipeKnight/mac32-game-launcher/pull/5), open) adds corrected nested locks as an option for this game, off by default. The work is in pull requests 2 to 11 of `mac-game-compatibility`.

Questions for PipeKnight before we start:

1. Answered 2026-12-18: we have access to the private repository (`mac-game-compatibility`). Each release also has an archive of the runtime sources that builds on its own. PipeKnight can also take commits directly from our fork.
2. The repository has no license file at its top level (still so on 2026-12-19). Which license applies to contributions? Our launcher is GPL-3.0-or-later.
3. Which parts of our launcher are useful there (for example the preferences handling and the **Show frame rate** checkbox)?
