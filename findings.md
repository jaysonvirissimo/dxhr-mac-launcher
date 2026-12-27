# Findings log

Results of each step, newest section last. Raw launch logs are not kept in this
repository; excerpts here have home paths shortened to `~`.

## Environment (2026-12-10)

| Item | Value |
|---|---|
| Machine | Mac Mini M1, macOS 26.7.3 (25G342), Rosetta 2 |
| Game bundle | `com.feralinteractive.deusexhrdc`, version 1.0 (1.0), Steam build 235963 |
| Game executable | `Contents/MacOS/Deus Ex Human Revolution - Directors Cut`, i386 only |
| Executable SHA-256 | `629e708756a66e0964ca988dcf587d3eafe02452743eb39d41f28fa24dfe6eca` |
| Bundled libraries | `Contents/Resources/libfmodex.dylib`, `Contents/Resources/libsteam_api.dylib`, `Contents/Frameworks/QuincyKit.framework` |
| mac32 | fork `master`; the baseline is `dcfed5b` (equal to upstream `v0.1`) |
| Build | Xcode 26.2 (17C52), macOS 26.2 SDK, linker `ld-1230.1`, for the host engine, the guest libraries and the tests. No warnings. |

## Toolchain

- Xcode 27.2 (`ld-27106.1`) and Command Line Tools 27.0 (`ld-27037.1`) refuse to link
  32-bit code: `ld: linking for i386 is no longer supported`. `-ld_classic` gives the
  same result. The compiler still makes i386 object files.
- The x86_64 host engine builds and links with Xcode 27.2.
- The guest libraries and the test programs need an older Xcode. Xcode 26.2 is the
  version the DiRT 3 launcher used. It is installed side by side as
  `/Applications/Xcode-26.2.app` and used only through `DEVELOPER_DIR`.
- Build command: `DEVELOPER_DIR=/Applications/Xcode-26.2.app/Contents/Developer make test`.
  The system default (`xcode-select`) stays on Xcode 27.2.
- Do not set `MACOSX_DEPLOYMENT_TARGET=15.0` as the DiRT 3 instructions do. It causes
  availability warnings in the generated CoreGraphics bridges. The default target
  (macOS 26.0) is sufficient for the target machine.
- Before Xcode 26.2 was installed, the baseline used a host engine built by Xcode 27.2
  and the guest libraries from the upstream `v0.1` release zip (checksum verified).

## M1 baseline

### Imports

- The executable imports 1,843 symbols.
- Upstream mac32 has no bridge for 479 of them: [`baseline/check-all-upstream.txt`](baseline/check-all-upstream.txt).
- With the DiRT 3 launcher `v0.8.0` patches `mac32-feral-entrypoint` and
  `mac32-startup-memory` applied to a throwaway copy, 301 remain:
  [`baseline/check-all-with-dirt3-patches.txt`](baseline/check-all-with-dirt3-patches.txt).

Largest groups in the upstream gap (approximate, by name prefix): Carbon controls,
windows and events (about 150), CoreFoundation (45), HIView (43), IOKit HID (18),
File Manager (18), Apple Events (15), libdispatch (12), CoreMedia (12), OpenSSL
`libcrypto` (5), `aio_*` (5), `libbz2` (3).

### First launch, upstream mac32

Command: `SteamAppId=238010 SteamGameId=238010 mac32 run -v --log <file> <game .app>`.
Steam was not in operation. The run stopped before the Steam check.

- All libraries load. Static initializers of the main executable start.
- Stop: an initializer calls a function that has no bridge.

```
[mac32] guest called unimplemented function _CFAllocatorCreate
  called from 00b1930e Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xb1830e
  #0 00b1adb3 Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xb19db3
  #1 00b2053c Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xb1f53c
  #2 00a8404b Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xa8304b
  #3 00a83ab3 Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xa82ab3
  #4 0005e1e6 Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0x5d1e6
  #5 0005e3a2 Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0x5d3a2
[mac32] fatal: unimplemented: _CFAllocatorCreate
```

- The log shows no CPU feature that Rosetta rejects. The decision point in SDD
  section 11 does not apply at this stage.

### First launch, with the DiRT 3 patches (experiment, not committed)

- All static initializers complete. The Objective-C classes of the game are registered.
  `NSApp` exists. The game reaches its own startup code.
- GameKit, StoreKit and ScriptingBridge classes are reported "not found". The game
  continues.
- Stop:

```
[mac32] guest called unimplemented function _alcIsExtensionPresent
  called from 00b0d66e Deus Ex Human Revolution - Directors Cut`__mh_execute_header+0xb0c66e
[mac32] fatal: unimplemented: _alcIsExtensionPresent
```

Conclusion: the generic DiRT 3 changes (M2) move this game from "stops in an
initializer" to "stops in sound setup". The first DXHR-specific gap is in OpenAL.

## M2 and M3 progress (2026-12-10)

Twenty commits on the fork `master`, `ce8be55` to `6eda2f9`. Each bridge commit has a
test program in `tests/`. Where the code comes from the DiRT 3 launcher, the commit
message gives credit.

| Order | Stop in the game | Correction | Test |
|---|---|---|---|
| 1 | `_CFAllocatorCreate`, in a static initializer | Allocators with the callbacks of the program | `cf_allocator` |
| 2 | `_CFStringFindWithOptions` | Range result as two 4-byte words | `cf_string_find` |
| 3 | `_stat64` | The 10.5 names for the 64-bit-inode calls | `stat64` |
| 4 | Jump to address 0 from `_GetProcessInformation`, a weak import that was absent | Process Manager record with the i386 layout | `process_info` |
| 5 | `_alcIsExtensionPresent` | OpenAL queries, `alcGetProcAddress`, vector setters | `openal` |
| 6 | `_dispatch_semaphore_create` | libdispatch functions, queues, groups, semaphores | `dispatch` |
| 7 | `_CreateEvent` | Carbon events that the program makes are real | `carbon_events` |
| 8 | `_HIObjectCreate` | HIObject subclasses with handlers in the program | `hiobject` |
| 9 | `_FSGetCatalogInfo`, in `main` | File Manager record with the i386 layout | `fs_catalog` |
| 10 | `_SecRequirementCreateWithString` | Code signing queries sent to the host | `code_signing` |
| 11 | `_CRYPTO_set_mem_functions` | OpenSSL 0.9.8 `libcrypto` calls on the system `libcrypto` | `legacy_crypto` |
| 12 | `_FindFolder` | Sent to the host | `find_folder` |
| 13 | `_GetIndResource` | No resource fork: no resource found | `resources` |
| 14 | `_pthread_main_np` | Sent to the host | `pthread_main` |
| 15 | `_NSApplicationLoad` | Sent to the host, with `NSBeep` and `NSTemporaryDirectory` | `appkit_functions` |
| 16 | `_LSCopyDisplayNameForURL` | Name through a 4-byte pointer | `launch_services` |
| 17 | `_CFHTTPMessageCreateRequest` | CoreFoundation streams, timers and HTTP messages with program callbacks | `cf_streams` |
| 18 | `_CFBundleGetFunctionPointerForName` | The bridge for a system function, not its 64-bit address | `cf_bundle_function` |
| 19 | No stop. The main thread used 100% of a CPU core and showed no window. | `ReceiveNextEvent` runs the run loop while it waits | `receive_next_event` |
| 20 | `_CFXMLNodeGetInfoPtr` | CFXML node info with the i386 layout | `cf_xml` |

State after these commits:

- All static initializers complete. The game runs its `main` function, does its
  signature check, its start-up network request and its XML configuration.
- Current stop: `_GetNewMBar` (Carbon Menu Manager), called from `main`. This is the
  start of the Carbon user interface code. The next calls there are `SetMenuBar` and
  `DeleteMenu`.
- `mac32 check --all` now shows 398 imports that are not covered (479 at the baseline).
- From step 13, the work is past the point that the DiRT 3 startup patches reach with
  this game.
- `make test` is successful with a clean build from source (self-test and 21 test
  programs). Each of the first 10 bridge tests fails with the upstream `v0.1` engine at
  the function that it tests, and passes with the fork.

Notes on step 19: the game opens an HTTP stream on the main run loop, with a timer for
the timeout, and then waits in a loop of `ReceiveNextEvent`, `sched_yield` and
`GetCurrentEventTime`. The mac32 `ReceiveNextEvent` returned immediately and did not
run the run loop, thus the stream and the timer did not operate. The correction gives
no Carbon events to the program, but it runs the run loop for the time of the wait
(0.25 s maximum).

Answers to open questions in the design document:

- Question 3: yes. The game calls `SecRequirementCreateWithString`, `SecCodeCopySelf`
  and `SecCodeCheckValidity` in `main`. With the calls sent to the host (the answer is
  about the mac32 process), the game continues. The effect of a failed check later in
  the game is not known.
- The executable has 94 weak imports that mac32 does not have (OpenGL 3 functions,
  CoreText, OpenCL, printing). mac32 binds them to 0. `mac32 check` does not count
  them. A call to one of them is a jump to address 0.

## M3: from the menu bar to the main menu (2026-12-10)

42 commits on the fork `master`, `19d994c` to `5019f32` (pushed). Order 1 is the
first stop after step 20 of the table above.

| Order | Commit | Stop in the game | Correction | Test |
|---|---|---|---|---|
| 1 | `19d994c` | `_GetNewMBar` | Menu Manager sent to the host Carbon; `GetNewMBar` gives no menu bar, so the game makes its menus; the 32-bit-only calls on the root menu | `carbon_menus`, `resources` |
| 2 | `a83dc3d` | `_AEInstallEventHandler` | Apple Events with the i386 layout; `InstallStandardEventHandler` | `apple_events` |
| 3 | `5c32403` | `_CFURLWriteBookmarkDataToFile` | Sent to the host | `cf_bookmark` |
| 4 | `619982c` | `_IOHIDManagerRegisterInputValueCallback` | No devices, no values (first version) | `hid_manager` |
| 5 | `91d17cd` | `_CreateStandardAlert` | Carbon standard alerts as Cocoa alerts | `standard_alert` |
| 6 | `293a6ba` | Stack overflow in `main` | `main` starts on a fresh guest stack | `fresh_stack` |
| 7 | `247c68c` | OpenGL 3.2 core functions | Sent to the host; `glMapBufferRange` | `gl_core` |
| 8 | `4d41dd6` | `_CGLGetShareGroup` | With `CGLClearDrawable` | `gl_core` |
| 9 | `4288de0` | OpenCL | No OpenCL device | `opencl` |
| 10 | `63c2dd4` | `_CFDictionaryGetKeysAndValues` | CFDictionary and CFSet contents to the program | `cf_collections` |
| 11 | `2b671c6` | `_KLGetCurrentKeyboardLayout` | Keyboard Layout Services from Text Input Sources | `keyboard_layout` |
| 12 | `418fb22` | `_NSSetUncaughtExceptionHandler` | The program's handler is kept | `uncaught_handler` |
| 13 | `4e910be` | `_X2Fix` | Fixed-point conversion | `fixed_math` |
| 14 | `c30c3e2` | Wrong log text | `printf` `%p` keeps its flags and width | `printf_pointer` |
| 15 | `38136de` | `_CGDisplayRegisterReconfigurationCallback` | Register and remove | `display_reconfiguration` |
| 16 | `3fe67e7` | `_GetProcessBundleLocation` | The program's bundle, not mac32's | `process_bundle` |
| 17 | `38b1e69` | IOKit registry | Names, paths, iterators, single matches | `io_registry` |
| 18 | `9f1f43e` | Steam interfaces | Steamworks 1.2x interface layouts (from Open Steamworks) | game run |
| 19 | `b3fb0c5` | `_InstallEventLoopTimer` | Carbon event loop and its timers | `event_loop_timer` |
| 20 | `90883c2` | `_CSCopyUserName` | Sent to the host | `user_name` |
| 21 | `253012a` | `_UCConvertCFAbsoluteTimeToLongDateTime` | UC date conversions with `LongDateTime` | `long_date_time` |
| 22 | `d8c9ab7` | `_CFAbsoluteTimeGetGregorianDate` | CFGregorianDate by value, both ways | `gregorian_date` |
| 23 | `081cd92` | `_HIWindowCreate` | Carbon windows as Cocoa windows (design from the DiRT 3 launcher) | `carbon_windows` |
| 24 | `d12c106` | SIGBUS in `HIWindowCreate` | Input rectangles are read, never written (the game's are in read-only memory) | `carbon_windows` |
| 25 | `23dddb8` | `_SetWindowContentColor` | Content color, attributes, view geometry | `carbon_windows` |
| 26 | `7fcae1d` | `_SendBehind` | Ordering, window groups, app-modal state | `carbon_windows` |
| 27 | `3253bc6` | `_HIGetMousePosition` | Global, window and view spaces | `carbon_windows` (in `c57d42e`) |
| 28 | `c57d42e` | Crash in `HIWindowFindAtLocation` | Takes `kFirstWindowOfClass` (-1) | `carbon_windows` |
| 29 | `c7c949f` | Crash in `CreateStandardAlert` | The parameter block has mac68k alignment (28 bytes) | `standard_alert` |
| 30 | `9cd5e98` | `_HIViewFindByID` | Cocoa views as HIViews: IDs, frames, layout | `carbon_windows` |
| 31 | `201ca4d` | `_HICocoaViewGetView` | With `HICocoaViewSetView` | `carbon_windows` |
| 32 | `280be23` | SIGILL in `-[NSOpenGLContext update]` | View messages from other threads go to the main thread | `gl_context_thread` |
| 33 | `32f878f` | `_SecRequirementCreateWithData` | Code signing answers are about the program's bundle | `code_signing` |
| 34 | `9eea4a2` | `_AudioHardwareAddPropertyListener` (FMOD) | With `AudioHardwareGetPropertyInfo` | `audio_hardware` |
| 35 | `ec3b76e` | `_IOHIDManagerGetTypeID` | IOHID type ID, device, element and value calls | `hid_types` |
| 36 | `939dd35` | `_TISCopyCurrentASCIICapableKeyboardLayoutInputSource` | Text Input Sources and `GetKeys` | `input_sources` |
| 37 | `a36a4e3` | Jump to address 0: `_CGImageCreate` | With paths through a transform, line dashes, ImageIO names | `cg_image_create` |
| 38 | `1c6aac5` | `NSWindow` init from another thread | Runs on the main thread | `window_thread` |
| 39 | `5be70e1` | `_sem_open` | Named POSIX semaphores | `named_semaphore` |
| 40 | `36880c8` | NSArray nil in the movie player | Collections from counted lists of guest objects (`arrayWithObjects:count:`, ...) | `counted_objects` |
| 41 | `66f6693` | `_CMTimeRangeMake` (movie player) | CoreMedia and CoreVideo for `AVAssetReader`: CMTime by value, sample buffers, pixel buffers copied to guest memory | `avmedia` |
| 42 | `5019f32` | Objective-C return of `CMTimeRange` | Structs of fixed-width integers pass as they are | `objc_int_structs` |

State after these commits: **the game shows its main menu** in a 1920x1080 window
(seen on screen on 2026-12-10). `make test` passes (self-test and 51 test programs);
each new test fails with the upstream `v0.1` engine.

Checkpoints on the way, in order: menu bar made; options dialog skipped; Steam
interfaces initialize; game timer running; window and OpenGL view made, rendering
running; audio output started (FMOD on Core Audio); intro movies decoded through
`AVAssetReader`; main menu.

Menu spike: the host 64-bit Carbon Menu Manager works in the mac32 process. The game
imports are sent to it, and only the 32-bit-only calls are written by hand.

Preferences (registry XML in
`~/Library/Application Support/Feral Interactive/Deus Ex Human Revolution - Directors Cut/Preferences Data`),
values for the launcher (it writes the first three, see the M5 section):

- `GameOptionsDialogShouldShow` = 0 and `GameOptionsDialogShown` = 1: no options dialog
  (answer to open question 2: the dialog shows at each start until it is turned off).
- `SpecificationAlerts\SeenSpecificationAlertUUIDDocsAndControls` = 1: no
  specification alert.
- `FullScreen` = 0 (needed now, see below), `ScreenW` = 1920, `ScreenH` = 1080,
  `ScreenD` = 32, `AntiAliasingMode` = 0.
- A malformed file is replaced by the game with its defaults. Back up before an edit.

Open problems and notes:

- Fullscreen: with `FullScreen` = 1 the game shows "Failed to initialize Direct3D with
  current settings" (text in `BIGFILE.008`). Not caused by the resolution, the
  anti-aliasing mode or the MSAA probes (framebuffers are complete). Windowed mode
  works. Not solved.
- OpenGL: the game makes two contexts. The first is a probe without double buffering;
  the second (attributes `5 8 24 11 8 73 72 84 1`) is double-buffered and draws from the
  game thread. A spike shows that a single-buffered context shows nothing in a window
  on this macOS.
- Window capture with `screencapture -l` showed the game window black while the menu
  was on screen. Use a look at the screen, not that capture, to check.
- Code signing self-check: the game asks for "anchor apple generic" and then the Feral
  leaf certificate hash (`e07adea9...`) of its own bundle; the answers come from the
  bundle on disk.
- `DeusExHRDC.dll` is a PE file that holds resources only.
- "CFBundle: no guest-callable function ptrace" shows in the log; the game continues.

## M4: gameplay (2026-12-10 to 2026-12-13, done)

19 commits on the fork `master`, `b63f401` to `8d8f136` (pushed). Rows 1 to 7 fill
gaps found in the import list before play (plan step 1); rows 8 to 19 are stops and
faults seen while playing.

| Order | Commit | Stop in the game | Correction | Test |
|---|---|---|---|---|
| 1 | `b63f401` | (import list) | Float class tests, `frexpf`, `nextafterf`, `localeconv_l`, `regfree`, `getprogname`, `ftime`, wide conversions and stdio, `sscanf_l`, `vfscanf`, `strftime_l`, `strnstr`, `_Exit` | `libc_m4` |
| 2 | `8255e3c` | (import list) | Guest libc++ built with the Ryu float-to-text sources | `cxx_to_chars` |
| 3 | `87b0f43` | (import list) | POSIX asynchronous I/O: i386 `aiocb` copied to a host one | `aio` |
| 4 | `a4616ae` | (import list) | File Manager: FSSpec, refnum calls (16-bit on i386), `FSExchangeObjects`, `FSGetVolumeParms`, `FSSetCatalogInfo`, `truncate`, `chown` | `fs_spec` |
| 5 | `c484ea3` | (import list) | AudioFile with the program's read callbacks (6 arguments, 64-bit position), ExtAudioFile, `AudioQueueGetPropertySize` | `ext_audio_file` |
| 6 | `1161c24` | (import list) | bzip2 decompression with the i386 `bz_stream` | `bzip2` |
| 7 | `fa8158e` | (import list) | Thread stack address and size, `TrackMouseLocationWithOptions`, TSM documents, `Delay`, CF notification observers, `CFPropertyListCreateWithData` | `runtime_m4` |
| 8 | `8b00f61` | SIGILL in `TISCopyCurrentASCIICapableKeyboardLayoutInputSource` from the game thread | Text Input Sources and KL calls run on the main thread | `tis_thread` |
| 9 | `648e554` | Menu highlights on hover but clicks do nothing | Cocoa mouse and key events are made into Carbon events and sent to the window target, then the application target; `GetEventParameter` gives `HIPoint` as floats and `WindowRef` | `carbon_input` |
| 10 | `0362917` | SIGSEGV in `fflush` on quit | Guest `ofstream` in GCC's layout (filebuf at offset 8) | `ofstream_layout` |
| 11 | `18851ed` | Crash switching to fullscreen (`convertRectToBacking:` to a freed `NSScreen`) | The screens shown to the program are kept alive across display changes | `screen_backing` |
| 12 | `8779f77` | Crash after the switch (property of a disposed window) | A disposed window stays allocated; calls with its handle fail | `disposed_window` |
| 13 | `5dcf399` | Display options offer only 800x600 | The printf family prints `%@` (the object's description); the game joins its mode names with it | `printf_object` |
| 14 | `4facff8` | Hover and clicks land beside the item | Cocoa move, resize and key-window notifications become `kEventWindowBoundsChanged`, `kEventWindowActivated` and `kEventWindowDeactivated` for the window's Carbon handlers | `carbon_window_events` |
| 15 | `c066d7c` | No keys or clicks when the game starts in fullscreen | The windows made for Carbon can become key and main without a title bar | `carbon_window_key` |
| 16 | `dd0489a` | System cursor shows after switching apps (problem 6) | The latest guest `-[NSCursor set]` is kept while Carbon windows exist and put back after Cocoa event handling | `carbon_cursor` |
| 17 | `54a6fc1` | Crash on quit from the launcher (see M5) | A window is marked disposed before it closes; the Carbon dispatcher drops events for disposed windows | `carbon_window_dispose` |
| 18 | `453e3f4` | Tutorial videos are green (problem 8) | Single-plane pixel buffers show the guest rows rounded to 16 bytes, repacked at lock and unlock | `pixel_buffer_rows` |
| 19 | `8d8f136` | System arrow in windowed play after an app switch (problem 6) | The program's cursor applies while it holds the pointer still, and is set again just after the application becomes active | `carbon_cursor_detached` |

`make test` passes (self-test and 69 test programs). Each new test fails with the
upstream engine. `carbon_input`, `ofstream_layout`, `disposed_window`, `printf_object`,
`carbon_window_events`, `carbon_window_key`, `carbon_cursor` and `carbon_window_dispose` also fail on the commit before their fix. `tis_thread` and `screen_backing` pass before their fix
too, because the crash needs the game (a game thread under load, or a display mode
change).

Results of play on 2026-12-10, on the M1 Mac with a 1920x1080 144 Hz display:

- New game: **Yes**. The tutorial in the Sarif lab with Megan plays well, with some
  frame drops. The in-game menu opens and closes.
- Save: **Yes**, a manual save from the in-game menu.
- Quit: **Yes** from `0362917` on (exit status 0). Before it the game crashed on quit.
  A second crash on quit was found on 2026-12-11 and corrected by `54a6fc1` (see M5).
- Load after relaunch: **Yes**, the save loads in a new process.
- First mission complete: **Yes**, on 2026-12-13 with the launcher on `f185c83`
  (prologue in session 2026-12-12 224839, the first mission in session 2026-12-13
  103418, both ended cleanly). The only fault that was not about performance: the
  tutorial videos are green (problem 8).
- Fullscreen: switching to fullscreen and back works from `8779f77` on. The
  "Failed to initialize Direct3D" message of M3 did not come back.

Results on 2026-12-11, on a 2560x1440 144 Hz display (main menu only, no new play):

- Resolution: the Display options list the display's modes from `5dcf399` on.
  Fullscreen at 1920x1080 looks right (not stretched).
- Pointer: from `4facff8` on, the item under the pointer highlights and takes the
  click, in windowed mode and in fullscreen. The keyboard works in both.
- Fullscreen start: from `c066d7c` on, keys and clicks work when the game starts in
  fullscreen, and a game can be started from there.
- Save and load were not tried again with these three commits.

Save files: in Steam Cloud's folder for the game,
`~/Library/Application Support/Steam/userdata/<account id>/238010/remote/`
(`saveindex`, `GAMER1_4`, `GAMEA1_4`). They are written before the quit.

Input path: the game installs Carbon event handlers on its window (mouse, keyboard
and text events) and on the application (application, window and mouse-wheel
events). It reads the mouse position with `HIGetMousePosition` in screen-pixel space
and window space, and then scales it with the display mode's point and pixel sizes
(function at `0xb38da0`). Its IOHID matching (generic desktop pages 2 and 6) gets no
devices from mac32; the game works without them. Its Win32 layer keeps its own copy
of the window's rectangle and refreshes it on `kEventWindowBoundsChanged`; it turns
pointer positions into window positions with that copy (see problem 2).

Problems found in M4. 1, 2, 3, 5, 6, 8 and 9 are solved; 4 and 7 are open:

1. **Resolution list holds only 800x600.** Solved by `5dcf399` (see the end of this item). The Display options offer 800x600 and
   nothing else, and a saved `ScreenW`/`ScreenH` of 1600x900 or 1920x1080 is replaced
   by 800x600 at start. The game builds its list at `0xae5a80`: every mode from
   `CGDisplayCopyAllDisplayModes`, kept when the encoding is 16 or 32 bits, the
   refresh rate is within 0.4 Hz of the current mode's, and the size is at most the
   current size times `backingScaleFactor` (at least 1024x768); mode details are
   read at `0xae63b0`. A logging build shows the game reads all 71 modes, with
   correct sizes, rates and the 32-bit encoding, and an i386 test of the same calls
   keeps 1920x1080 at 144 Hz. So the cut is later: next, check the scale from
   `[NSScreen backingScaleFactor]` through `objc_msgSend_fpret` (function
   `0xaea6b0`) and the menu's use of the list (aspect ratio and refresh rate rows
   show no value). The probe test is kept outside the repository.
   Static analysis on 2026-12-11 (no game run). What the builder does, in order:
   - The size cap is the current mode's size times a scale from `0xaea6b0`, at least
     1024x768. `0xaea6b0` finds the `NSScreen` whose `NSScreenNumber` matches the
     display, asks `respondsToSelector:` for `backingScaleFactor`, then calls it
     through `objc_msgSend_fpret`. If either step fails, it returns 1.0, which still
     gives a 1920x1080 cap. A scale of 0 or NaN would give a cap of 1024x768.
   - Each kept mode gets a name. `0xae6b90` formats the localized string
     `Startup:ResCaptionWidthHeight` (`"%d x %d"`) and appends
     `Startup:ResCaptionRefreshRate` (`"%SHz"`). The value comes from
     `X2Fix(rate) >> 8` and `Fix2X`. The lookup is
     `CFBundleCopyLocalizedString(main bundle, key, "notfound", "Localizable")`.
     The names go into a `std::set` that drops duplicates. Its comparator calls
     `CFStringCompareWithOptions` with a `CFRange` passed by value. **If every name
     came out the same ("notfound", empty, or the key itself), only the first mode
     to pass the filter would be kept.** This would also explain the empty aspect
     ratio and refresh rate rows.
   - The string table is installed (`0xae5640`, from `0x5d38aa`) before the list is
     first built (`0xae5680`, from `0x5d39d8`). Both happen at startup, before the
     main menu.
   - The consumers (`0x9c5180`, a D3D `EnumAdapterModes` equivalent, and
     `0xae6ac0`) only filter by bits per pixel. The count at `+0x2c` is the vector's
     length.
   - An i386 probe of the host side (kept outside the repository), run under the
     current engine, gets `"%d x %d"`, `"%SHz"` and `"Millions"` from the game
     bundle, and correct ranged compares (1, -1, 0). The bridges for `X2Fix` and
     `backingScaleFactor` already have passing tests.
   - So each host call works on its own. The cut is in what the game gets at run
     time: the scale, the names, or the current mode.

   Logging run on 2026-12-11 (to the main menu, no play), on a different monitor:
   2560x1440 at 144 Hz. The engine was a scratch build of `8779f77`; with `-t`, it
   also logs the results and CFString arguments of traced calls.
   - Current mode 2560x1440 at 144 Hz. `respondsToSelector:` YES,
     `backingScaleFactor` 1.0. The scale is not the cause.
   - All 69 modes are read correctly. 13 pass the game's filter (640x480 up to
     2560x1440 at 144 Hz).
   - `CFBundleCopyLocalizedString` gives `"%d x %d"` and `"%SHz"` (after
     "notfound" from the `Localizable_Game` and `Game` tables, as designed).
   - **No two mode names are ever compared through `CFStringCompareWithOptions`.**
     The game's compare helper (`0xb1d120`) skips the call and returns "equal" when
     both strings are empty or null. So the names are empty, and the
     de-duplication set keeps one mode. **This is the cut.**
   - Where a name is made: `0xb1f3e0` copies the format and calls Feral's formatter
     `0xb1e570`. That formatter converts the format to UTF-8 (`0xb1dd40`, which uses
     `CFStringGetBytes` with a NULL buffer to measure), calls `vsnprintf(NULL, 0)`
     to size the output, then `vsnprintf` again. It makes the result with
     `CFStringCreateWithBytes` (`0xb1ad40`). If the first `vsnprintf` returns a
     negative count, the result is left empty.
   - Checked and correct on their own (i386 probes): `CFStringGetBytes` with a NULL
     buffer and a maximum of -1 (used = 7 for `"%d x %d"`, as on the host).
     `gvformat` has no negative return for `%d`.

   Second logging run on 2026-12-11 (`MAC32_FMTLOG=1`, which also logs each result):
   the cause. Each name is made in parts: `"%d x %d"` gives `"800 x 600"` and
   `"%SHz"` gives the refresh part. Both are correct. The parts are then joined with
   `vsnprintf("%@%@", a, b)`, and mac32 gave `""` (count 0). mac32 printed `%@` only
   for `NSLog` and `stringWithFormat:`. In the printf family it printed nothing, and
   it did not take the argument. The game depends on `%@` there, so the 32-bit
   macOS libc must print the object's description.

   Correction (`5dcf399`): the printf family prints `%@`
   as `[object description]` (`(null)` for nil), made in an autorelease pool of its
   own (`describe_obj_printf` in `objc.m`). `gvformat_objc` with no object printer
   now still takes the argument. Test `printf_object`: fails with the engine before
   the change (status 2), passes after. `make test` passes (self-test and 65 test
   programs).

   Result in the game (2026-12-11, 2560x1440 144 Hz monitor, started windowed): the
   Display options let the player choose 1920x1080, and fullscreen at 1920x1080 works
   and looks right (not stretched). The game saved `ScreenW`/`ScreenH` and
   `FullscreenWidth`/`FullscreenHeight` of 1920x1080. The keyboard works. Quit was
   clean (exit status 0).
2. **Clicks land a little off.** Solved by `4facff8` (see the end of this item). Better in windowed mode at 1600x900, off again in
   fullscreen at 800x600 (the game draws 800x600 stretched to the screen). The display is
   not Retina, so it is not a 2x pixel factor. Still there after `5dcf399`, so not the
   same cause as 1: in fullscreen at 1920x1080 on the 2560x1440 monitor, the item
   highlighted is always the one *above* the pointer, so the game reads the pointer
   too high (a vertical offset). Next, check the scaling at `0xb38da0` and the
   window-space position from `HIGetMousePosition`.
   Cause found on 2026-12-11 (static analysis, an AppKit probe and one logging run).
   mac32 never sent Carbon window events. The game's Win32 layer keeps its own copy of
   the window's rectangle (window object `+0x158`..`+0x164`), written only at `0xaa3a60`:
   from the handler for `kEventWindowBoundsChanged` (`0xaa403c`) and from one call of
   its own. So the copy went stale whenever the window moved or changed size by any
   other route, and pointer positions were turned into window positions with the old
   origin. In the logging run the windowed window was centred at x = 320 after the game
   had placed it at x = 0, and hover registered far to the left of each button; in
   fullscreen it registered just below.
   Ruled out by the log: in fullscreen the window frame, the content rectangle mac32
   reports and the game's drawing view are all the full screen (2560x1440), the stored
   render size is 1920x1080, and the window found under the pointer is the game's.
   Correction (`4facff8`): Cocoa move and resize
   notifications become `kEventWindowBoundsChanged`, and key-window changes become
   `kEventWindowActivated` / `kEventWindowDeactivated`, sent to the window's Carbon
   target after the causing call returns. Test `carbon_window_events`: fails with the
   engine before the change (status 4), passes after. `make test` passes (self-test and
   66 test programs).
   Result in the game (2026-12-11, 2560x1440 monitor, started windowed): the item under
   the pointer highlights and takes the click in windowed mode and in fullscreen at
   1920x1080. The keyboard works in both. Quit was clean (exit status 0).
3. **Window returns small** when going back from fullscreen to windowed: a result of 1.
   **Solved** with problem 1: on 2026-12-13 (session 225439, launcher on `8d8f136` and
   `305c0b0`, 1920x1080 display) a switch from fullscreen to windowed gave a window
   that fills the screen below the menu bar, the size of the 1920x1080 mode.
4. **One hang during the intro movies** (first play run): `WinMain` waited in a
   movie-timing loop (`CMTimeCompare`, `CMTimeGetSeconds`). Not seen again.
5. **No input when the game starts in fullscreen.** Solved by `c066d7c` (see the end of this item). With `Fullscreen` = 1 saved, the
   game starts in fullscreen: the pointer highlights menu items, but clicks and keys do
   nothing (two runs on 2026-12-11, with and without `5dcf399`). Starting windowed and
   switching to fullscreen in the game works. The game is idle (0% CPU), not hung.
   Workaround: set `Fullscreen` and `FullScreen` to 0 in the preferences before the
   launch. Still there with `4facff8` (third run, 2026-12-11): the pointer highlights the
   right item, but clicks and keys do nothing. So the window events that commit sends
   (`kEventWindowActivated` among them) do not cure it.
   Cause found on 2026-12-11 (two logging runs, one started windowed, one fullscreen).
   At a fullscreen start the game removes the window's title bar before it selects the
   window, and a borderless `NSWindow` refuses key and main status. The log of the
   fullscreen start shows no key window and no main window for the whole run: key events
   come with no window and are dropped, no `kEventWindowActivated` is sent, and the
   game's handler answers `eventNotHandledErr` (-9874) to every mouse-button event. At a
   windowed start every key and button event goes to the game's window and is taken
   (status 0). A switch to fullscreen inside the game works because the window is
   already key when it loses its title bar.
   Correction (`c066d7c`): the windows mac32 makes for Carbon are an `NSWindow`
   subclass that can become key and main without a title bar. Test `carbon_window_key`:
   fails with the engine before the change (status 2), passes after. `make test` passes
   (self-test and 67 test programs).
   Result in the game (2026-12-11, started in fullscreen at 1920x1080): keys and clicks
   work at the main menu, and a game could be started. Quit was clean (exit status 0).
6. **System cursor after switching apps** (2026-12-11, mac32 `dd0489a`). Solved
   (`8d8f136`, 2026-12-13).
   Mouse input still worked. A trace reproduced the problem without a hardware
   switch. DXHR set a custom `NSCursor` while a temporary window had focus.
   When the game window became key, AppKit replaced the cursor with the arrow.
   A later cursor request sometimes put it back. The cursor stayed visible to
   Core Graphics throughout, so counting calls to hide or show it would miss this.

   The Objective-C bridge now remembers the latest guest cursor request while
   Carbon windows exist. DXHR sends requests from both the main thread and a
   worker. The main thread checks the latest request after Cocoa event handling
   and restores it inside the active Carbon window's content area. Outside it
   the arrow applies. The last window's disposal releases the saved cursor.

   `tests/carbon_cursor.c` failed at the first handoff on `c066d7c` (status 4).
   It covers both request orders, repeated handoffs, moving a window off and
   back under the pointer, and a queued worker update followed by a newer
   main-thread request. The self-test and all 68 mac32 programs passed, as
   did `launcher/test.sh`. The signed launcher passed signature verification and
   `--check`. Its bundled engine passed the cursor test directly.

   Diagnostic launcher runs showed the custom cursor returning after focus
   switches in fullscreen (1920x1080) and windowed mode (1280x720). The player
   confirmed the fullscreen improvement. The final revision also protects
   against stale queued requests. The standalone test covered edge crossings.
   A complete menu and gameplay pass in both modes and a hardware switch
   reconnect remain unverified. See M5 for the separate quit fix.

   Limits of the correction, from a reading of the code (2026-12-11), not seen in
   the game:
   - Only `-set` is kept. `push`, `pop`, cursor rectangles and the resize cursors
     at a window edge lose to the kept request: inside the content area of the key
     Carbon window it is put back after each Cocoa event, and outside it the arrow
     is. A program that sets a cursor once and then depends on those would see a
     difference. This matters for the upstream pull request (M6).
   - A `-set` from a worker thread is always taken as handled when a Carbon window
     exists, also when the key window is not a Carbon one. The same call from the
     main thread goes on to AppKit in that case.
   - The kept cursor is dropped when the last Carbon window is disposed. The game
     makes a new window for each display mode. If it disposes the old one first
     and does not set its cursor again, the arrow could come back after a switch
     between windowed and fullscreen in the options. Not tried.
     Work on 2026-12-12 (no game run). The order the game uses is not settled by
     reading: its window is made with `HIWindowCreate` (`0xaf3a40`, called from
     `0xaa05f0`) and destroyed at `0xaf41d0` (called from `0xaa24b0`), and the code
     that calls these two for a mode switch was not traced. Test
     `carbon_cursor_mode_switch` covers both orders with no new `-set`: the new
     window first and then the old one disposed (passes on `54a6fc1`), and the only
     window disposed before the new one is made (fails on `54a6fc1`, status 5: the
     arrow). Correction: the request is kept until the next one, also while no
     Carbon window exists, and a `-set` with no window is saved too. With it the
     self-test and 70 test programs pass. Test and correction were commit `0fdf461`
     on the fork branch `cursor-mode-switch`. On 2026-12-13 they went to `master`
     as `b01b28a` (the branch is deleted), before the mode switch in the game, so
     that one play session can check all the waiting corrections. If the switch
     fails in the game, revert `b01b28a`.
   - Seen on 2026-12-13 (session 161359, launcher on `0fb530c`): after a switch from
     fullscreen to windowed mode in the options, a switch to another application and
     back left the system arrow on screen during play. After a switch back to
     fullscreen, the same app switch gave a clean image with no system cursor. So
     the cursor that the game asked for survives the mode switch (`b01b28a` holds).
     The failure is in windowed play after an app switch. The log has no line about
     it.
     Two possible causes, from the engine code and the game code (not yet traced):
     1. `update_cursor` (`src/carbon_windows.m`) shows the arrow when the pointer is
        outside the window's content. In play the game freezes the pointer for
        mouse-look (`CGAssociateMouseAndMouseCursorPosition`, through its wrapper at
        `0xb39280`, which keeps the state). A pointer frozen outside the window
        after the app switch never moves back in, so the arrow stays. In
        fullscreen the content covers the screen, which fits what was seen.
     2. `update_cursor` sets a cursor only when `NSCursor.currentCursor` differs.
        If the window server shows the arrow without AppKit knowing it, the game's
        cursor is never set again.
     The game also moves the pointer itself (`CGWarpMouseCursorPosition` through
     `0xb390c0`). If it moves the pointer into the window after the switch, cause 1
     would not apply.
   - Correction `8d8f136` on `master`, for both causes: while the program holds the
     pointer still, its cursor applies wherever the pointer stands; for half a second
     after the application becomes active again, its cursor is set again even when
     AppKit takes it for the current one. Each activation logs one line
     (`cursor: active again; pointer in/outside the content, held/free; ...`) that
     tells the two causes apart if the arrow comes back. Test `carbon_cursor_detached`
     (pointer held, window moved away from it) fails on `0fb530c` (status 4: the arrow)
     and passes after. Cause 2 has no test: it needs the window server.
   - **Solved** on 2026-12-13 (session 194552, launcher on `8d8f136`): in windowed
     play and then in fullscreen, Command-Tab away and back left no system arrow.
     The log has 20 `cursor: active again` lines. Most say the pointer is in the
     content and held by the game. Some of them say the game's cursor is not
     AppKit's current one, so AppKit had lost it during the switch. The fix sets the
     cursor again in both cases.
7. **Crash at start, seen once** (2026-12-11, launcher session 223933, mac32
   `c066d7c`). Signal 11 soon after the entry point: a call through a null pointer
   (fault address `0x1e`), game frames `0xab5fa3`, `0xb924b2`, `0xb97787`. The
   sessions before and after it started normally with the same runtime.
   Static analysis on 2026-12-12 (the session log and the game's code, no game run):
   - The fault is in host code, not in a call through a null pointer. The fault
     address in the log, placed by its distance from `_sigtramp`, is
     `objc_opt_isKindOfClass + 27` in `libobjc`: `cmpw $0, 0x1e(%rax)`, with `rax`
     the class pointer of the object. So the engine asked `isKindOfClass:` of an
     object that is not nil and whose class pointer is 0. That gives the fault
     address `0x1e`. The `0` of frame #0 is the host position, not a jump to 0.
   - The engine makes that check on the receiver of each message it bridges
     (`src/objc.m`). The last five host calls of the thread are `objc_msgSend`, so
     the receiver of the fifth message was the bad object.
   - The game code: `0xab5e90` looks up the display in a map, makes a new object on
     a miss (`0xb89ef0`, vtable `0x10b5598`) and calls its slot 4, `0xb8a1c0`, with
     24 colour bits and 8 alpha bits. That function sets up OpenGL: it frees an
     earlier context (`0xb8a010`), then sends `alloc` and `initWithAttributes:`
     (pixel format), `alloc` and `initWithFormat:shareContext:` (context, a second
     try when the first gives nil), `release` and `CGLContextObj`. Which of these was
     the fifth message is not known: the autorelease pool helper (`0xb481d0`) also
     sends two, and the log keeps names of functions only, not selectors.
   - It came before Steam was loaded: the log stops directly after
     `entering 0xb050`, where a good start prints its crash-reporter and Steam lines.
   - The engine of that session was a diagnostic build in `build/cursor/` from the
     cursor work in progress, labelled `c066d7c`. That build is gone. The cursor
     code acts only on a `set` message, and none of the messages above is `set`,
     but the engine cannot be examined now.
   - Not found: why the object had no class pointer (an object freed too early, a
     handle from the engine's object table read while another thread changed it,
     or a fault of that build). No correction is made. If it comes back with the
     pinned runtime, keep the log. The next step then is a logging build that
     prints the selector and receiver of each message sent from `0xb8a1c0`.
8. **Tutorial videos are green** (2026-12-12 and 2026-12-13, launcher on `f185c83`,
   in the prologue and the first mission). The tutorial windows (STEALTH, SECURITY
   SYSTEMS, ...) show their title and text, but the video area is one flat green
   (`#008800`). Cutscenes and the intro movies play. The session logs show no fault.
   Found on 2026-12-13 from the game's code and the movie files, with no game run:
   - All movies in `DeusExHRDCData/Movies` are H.264 (yuv420p) with AAC. The
     tutorials (`dx3_*tutorial_pc.mov`) are 720x480. The cutscenes and intros are
     1280x720.
   - The game asks its `AVAssetReaderTrackOutput` for `'2vuy'` frames (2 bytes a
     pixel; the constant `0x32767579` at `0xb4dfe2`).
   - Its frame copy (`0xb4caa6` to `0xb4cb3f`) locks the pixel buffer, takes
     `CVPixelBufferGetBytesPerRow` x `CVPixelBufferGetHeight`, and skips the frame
     when that is larger than its buffer (`ja 0xb4cb2c`). Otherwise it copies it as
     one block. It does not call `CVPixelBufferGetWidth`.
   - The decoder on this Mac pads `'2vuy'` rows to 64 bytes, also in an x86_64
     process under Rosetta: 720 pixels give 1472 bytes a row, not 1440. That is
     706,560 bytes against a buffer of 691,200, so every frame is skipped. 1280
     pixels give 2560 bytes, with no padding, so the cutscenes are not touched.
   - With no frame, the buffer stays zero. Y = U = V = 0 through the game's YUV
     shader is RGB (0, 0.53, 0), the green on screen.
   Correction `453e3f4` on `master`: the guest sees single-plane pixel buffers with
   rows of width x bytes a pixel rounded up to 16, the i386-era layout. The guest copy
   is repacked row by row at lock and unlock. Planar buffers keep the host rows. Test
   `pixel_buffer_rows` (a 720x480 `'2vuy'` buffer with 64-byte alignment asked for)
   fails on `f185c83` (status 3, the game's own size check) and passes after.
   **Solved**: on 2026-12-13 (session 155950, launcher on `0fb530c`) the player saw the
   tutorial videos play, and in session 161359 the cutscenes too. The session ended cleanly, and its log has no line that the
   earlier sessions do not have. The OpenGL message `unit 11 GLD_TEXTURE_INDEX_2D is
   unloadable` is still printed once, so it has no connection with this problem.
9. **First start: "Failed to initialize Direct3D with current settings"**
   (2026-12-13, sessions 221817, 222128 and 222326, launcher on `8d8f136`, with
   `Preferences Data` moved away). The `GetDialogWindow` correction (`0fb530c`) holds:
   the game reaches its own error alert and ends when it is answered. The launcher
   turns off the options dialog, which is where a player picks the screen mode on a
   first start, so the game takes its defaults: `FullScreen` = 1, `ScreenW` x
   `ScreenH` = 2048x1152 (the pixel size of the display's HiDPI 1024x576 mode),
   `ScreenD` = 16, `ScreenR` = 0, `AntiAliasingMode` = 4. Found one value at a time
   in the game's file between starts:
   - 1920x1080 and 32 bits, rate still 0: the same alert (222128).
   - Then `ScreenR` = 36864 (144 Hz x 256), anti-aliasing still 4: the game starts
     and plays; Command-Q ends it cleanly (222326).
   So the refresh rate 0 is the cause: in fullscreen the game finds no mode with that
   rate (the display gives 144). Whether 2048x1152 or 16 bits also fail is not known.
   Correction in the launcher (not in mac32, because a first start with the options
   dialog would set these values): before each start, when `ScreenW`, `ScreenH`,
   `ScreenR` and `ScreenD` are not a mode of the main display (rate within 0.4 Hz,
   as the game's own list, and 32 bits), the launcher sets them to the display's
   current mode. A file that has a mode of the display is not changed. Tests in
   `launcher/tests/preferences_test.swift`; the edit of the real file changes
   nothing, and the file of session 221817 gets all four values.
   **Solved** on 2026-12-13 (session 223640, launcher commit `305c0b0`): the file that
   the game had written with its defaults (session 223525, which still ran the
   launcher from before the change) got the four values (`preferences set: ScreenD,
   ScreenH, ScreenR, ScreenW`), and the game started in fullscreen with no alert.
   The start with no file at all takes the same values in the new file; that path
   has a test but no run in the game.
   The rebuilt launcher made macOS ask "Allow DXHR Launcher to find devices on local
   networks?" (each build has a new ad hoc signature, so macOS asks again). Most
   likely the Steam library in the game looks for other Steam computers. The player
   chose Allow. Whether Don't Allow changes anything is not tested. The README for
   other users (M7) must explain this question.
10. **A notification takes the mouse for a while** (reported by the player on 2026-12-22, launcher on `79bb82b`). When a
   notification comes during play, moving the mouse no longer turns the view. **It is not new: the published 0.5.0 (`3cf5fb5`) has it too.**
   **Cause proved and corrected on 2026-12-22 (mac32 `399359c`), for launcher 0.6.1.**
   - Session 154348, fullscreen, from the macOS log (times and process names only): Slack notifications at 15:58:41, 15:59:00, 16:01:16,
     16:01:22 and 16:01:40. The player did not note which of them took the mouse.
   - From 15:58:30 on, the window server made no other application the front one until 15:59:14, when it was the launcher, and mac32
     again a second later. So at the first two notifications the game stayed the front application: the notification did not simply take
     the focus, as Command-Tab does. The `cursor: active again` lines have no time, so they do not help here.
   - **Reproduced on 0.5.0** (17:12:29 and 17:12:59, two test notifications sent with `osascript`, slot 01): aiming stopped both times. A left
     click fired the weapon and gave the aiming back, both times. mac32 stayed the front application throughout (checked every 0.5 s).
   - So clicks reach the game and movement does not. In the engine both go through `event_to_carbon` (`src/carbon_windows.m`): a click as
     `NSEventTypeLeftMouseDown`, movement as `NSEventTypeMouseMoved`, whose delta becomes `kEventParamMouseDelta`. Two possible causes:
     1. The movement events still come, but without the game's window (`ev.window` nil), and `event_to_carbon` drops them.
     2. The window server sends no movement events to the game after the banner, until a click.
   - **It is the first.** A logging engine (each mouse event with its window number) and three test notifications in the game, 22:07:15,
     22:07:46 and 22:08:16. When a notification comes, Notification Center puts a window over the pointer (layer 21; it seems to cover the
     whole screen), and movement comes with that window's number. mac32 stays active and its window stays the key window. After a click, movement has
     the game's window number again.

     | Notification | Engine | Movement events until the click | Dropped | Aiming |
     |---|---|---|---|---|
     | 1 | as published | 1,112 | 978 | stopped |
     | 2 | as published | 1,762 | 1,762 | stopped |
     | 3 | trial correction, only while the game holds the pointer | 1,686 | 160, all in the menu afterwards | worked |

   - So the fault is in mac32, not in the game.
   - The correction (`399359c`): movement without a window of the program goes to the key window while the program holds the pointer, or while
     the pointer is over that window (menus). Clicks are handled as before. Test: `carbon_mouse_covered` (fails with `79bb82b`); all 96 tests pass.
   - Checked in the game with `399359c` (about 3 minutes, 22:22 to 22:26, two test notifications): aiming went on without a click. No crash report and
     no new faults in the log. The pause menu after a notification is not checked in the game, only by the test.


Preferences at the end of the session (2026-12-11): `Fullscreen` = 1, `FullScreen` = 1,
`ScreenW`/`ScreenH` and `FullscreenWidth`/`FullscreenHeight` = 1920x1080. A fullscreen
start works with the correction for problem 5.

Where the project stands (2026-12-13): M1 to M4 are done. The game
starts, shows its menus at the display's resolutions, takes mouse and keyboard input,
starts a new game, saves, quits and loads. Problems 4 and 7 above
are still open. M5 now starts the game (see below). M6
(upstream pull requests) is not started.

## M5: launcher (2026-12-11)

What is in the repository:

- `launcher/Launcher.swift`: the application (Swift, AppKit). A window with the game's
  path, a status line, **Show Logs**, **Choose Game…** and **Play**.
- `launcher/Preferences.swift`: the edit of the game's `Preferences Data`.
- `launcher/build.sh`: builds `build/DXHR Launcher.app` with the runtime at
  `Contents/Helpers/Mac32.app` (the engine and the four guest libraries).
- `launcher/runtime.conf`: the fork commit the launcher is built with (`f185c83`:
  `54a6fc1` with the two build corrections of 2026-12-12, the same engine code).
- `launcher/test.sh` and `launcher/tests/preferences_test.swift`: 20 checks of the
  preferences edit, on a made-up registry and on temporary files.

What **Play** does, in order: refuses if a mac32 session is running; opens Steam if it
is not running and stops there ("click Play again"); sets the three preference
switches; starts `mac32 -v <game .app>` in the game's folder with `SteamAppId` and
`SteamGameId` = 238010 for that process only; sends the output to a new log in
`~/Library/Logs/DXHR Launcher/`. If the game stops with a signal or a status that is
not 0, it shows the last 60 lines of that log.

Findings:

- **No submodule.** `git submodule add` fails with "cannot add a submodule of a
  different hash algorithm": this repository uses SHA-256 object names and the fork
  uses SHA-1. `launcher/runtime.conf` records the fork commit as an alternative, and
  the build script makes a checkout of it in `mac32/` (not tracked) when there is no
  clone at `../mac32`.
- **The fork's `Mac32.app` has no signature.** `make app` runs
  `codesign -s - --force Mac32.app 2>/dev/null || true`, and the command fails on the
  test libraries in `guest/` ("code object is not signed at all, in subcomponent
  `extest.dylib`"). So all play to this point was with an engine and guest libraries
  that have no signature. The launcher's copy has ad hoc signatures (each guest
  library, then the helper, then the application; no hardened runtime), as the DiRT 3
  launcher has. With the signatures removed again, the engine differs from the fork's
  in 2 bytes and each library in 1 or 2 (the load command of the signature).
- The signed runtime passes the fork's self-test and all the test programs (67 at
  `c066d7c`; all 69 at `54a6fc1`, run again on 2026-12-11) with
  `make -C tests run ENGINE=<the signed engine>`. The Makefile does not quote
  `ENGINE`: the path in `DXHR Launcher.app` has a space and each test then fails with
  status 127. Give it a symbolic link with no space in its path. The signed launcher
  also starts the game.
- Both faults are corrected in the fork on 2026-12-12 (no engine code is changed).
  `f06e5b6` quotes `ENGINE` in `tests/Makefile`: all 69 test programs pass with the
  engine in `DXHR Launcher.app`, through its path with a space, with no symbolic link.
  `f185c83` makes `make app` sign the guest libraries and then the bundle, and a
  failure now stops the build: `codesign --verify --deep --strict Mac32.app` passes,
  and `make test` passes with that signed bundle (self-test and 69 test programs).
  So an engine started by hand from the fork is now signed, as the launcher's copy is.
- The preferences file: values are in name order without regard to case
  (`CardVendorID` before `CGScreenshotName`), and the keys of a key come after its
  values. The edit keeps that order and each other line as it is. On a copy of the real
  file with the three values changed by hand, the edit gives back the real file byte
  for byte.

Checked on 2026-12-11, without a start of the game:

- `launcher/test.sh`: all 20 checks pass.
- `launcher/build.sh` builds the application; `codesign --verify --deep --strict` passes.
- `DXHRLauncher --check`: finds the Steam copy, the SHA-256 of the executable agrees,
  the runtime is complete, Steam is running, the three switches are set already. The
  real preferences file was not written.
- The window shows the path, the status "Ready to play" and the three buttons.
- A project copy without `../mac32`: the build script clones the fork and checks out
  `c066d7c` (the pin at that time; not done again for `54a6fc1`). The build of the runtime from that checkout was not done.

Checked on 2026-12-12 with the pin `f185c83`, without a start of the game:

- A fresh copy of this repository with no `../mac32` and no `MAC32_DIR`:
  `launcher/build.sh` clones the fork, checks out the pin, builds the runtime (Xcode
  26.2 and the LLVM source, as the mac32 README gives) and builds the application.
  No change to the script was necessary.
- In that copy: `codesign --verify --deep --strict` passes; `--check` finds the game,
  the SHA-256 agrees and the runtime is complete; `make test` in the checkout passes
  (self-test and 69 test programs); the 69 test programs also pass with the engine
  inside the application.
- The application in `build/` is built again with the pin: `launcher/test.sh` (20
  checks), `--check` and the signature check pass. It was not started with the game.

### Crash on quit

The launcher showed its failure report after both signal 10 and signal 11.
The trace on `dd0489a` (session 230233) showed why. Closing the key window in
`DisposeWindow` queued a Carbon deactivation (window event 6). By delivery time
the window was disposed, but its event target still existed. The game handler at
`0xaa1370` looked up the `DOZE/cflt` window property. The lookup returned
`paramErr` (-50). At `0xaae11f` the game read the output without checking the
result and at `0xaa1400` it called through that value. A second property lookup
then passed `0x4a424f48` as a window reference, crashing in the object bridge.

mac32 `54a6fc1` marks a window disposed on the main queue before closing it. The
Carbon dispatcher skips events for disposed windows. This preserves delivery
to live windows and leaves the game's quit commands and launcher failure
reporting alone. The test `carbon_window_dispose` moves a window and disposes
it before dispatch, then checks that only the other window gets its event.
It failed on `dd0489a` (exit 6) and passed with the change.

With tracing enabled, fullscreen in-game Quit (session 230402) dropped event 6,
returned status 0 and left Play enabled. Play immediately started another session.
Command-Q (session 230457) reached the game's command handlers. The player
confirmed with the arrow keys and Enter. The runtime again dropped the late
event and the launcher returned to Ready to play (exit 0).

The runtime self-test, all 69 test programs and the launcher preference tests
passed. The signed launcher passed strict signature verification and `--check`.
Its bundled engine passed `carbon_window_dispose`, `carbon_window_events`,
`carbon_window_key`, `carbon_cursor` and `carbon_input`. The temporary tracing
was confined to a separate diagnostic build.

In windowed mode (1280x720), the signed launcher returned to Ready to play
after Quit (session 230647). The log had no disposed-window warning or crash.
No mac32 process remained. Play started session 230802 immediately.
The player loaded a saved checkpoint and used Command-Q during play. That
session also exited with status 0. All preferences except the launch count
matched the backup after restoring fullscreen. Cancellation and every
combination of app switching, display mode and game state were not verified.

Checked on 2026-12-12 (launcher on `f185c83`, Steam closed, no game start): **Play**
opens Steam and stops with "Steam is starting. Sign in, then click Play again." No
`mac32` process starts and no session log is made.

Checked on 2026-12-12 with a start of the game (launcher on `f185c83`, fullscreen at
1920x1080, main menu only, driven by screen control):

- The cancel choice: **EXIT GAME**, then **CANCEL** in the quit question, goes back to
  the main menu and the game runs on.
- Quit while the game is not the active application: with the launcher in front, a
  quit request to the game (the Apple event that the Dock's Quit sends) brings the
  game to the front with its quit question. **ACCEPT** ends it: no signal in the log,
  no `mac32` process left, and the launcher goes back to "Ready to play".
- Play was clicked while another application was active. The game then started
  behind that application and showed the system arrow until it was made active;
  after that the game's cursor was there (seen by the player). The engine applies the
  game's cursor only while the game is the active application.
- For screen control: a synthetic click must hold the button for a moment (0.3 s) or
  the game does not take it. Synthetic keys were not delivered, so Command-Q was not
  sent this way.

- Command-Q followed by the cancel choice: the game goes on (2026-12-13, session
  195525, launcher on `8d8f136`, checked by the player).

### Cases tried later (all checked by 2026-12-13)

- A game that has never run (no preferences file): tried again on 2026-12-13 with
  `0fb530c`: the alert shows and is answered, and the next fault was problem 9,
  solved in the launcher (`305c0b0`).
  First try, 2026-12-12: **fails**
  (launcher on `f185c83`; the real file was moved away and put back after). The
  launcher wrote its file with the three switches, the game added its defaults (90
  values against 222 in the used file), then it put up a Carbon standard alert
  (`0xaaab60`: `CreateStandardAlert`, `GetDialogWindow`, `RunStandardAlert`) and the
  engine stopped: `fatal: unimplemented: _GetDialogWindow`, status 1. The launcher
  showed "The game stopped with status 1". The alert's text is not known: the engine
  prints it only in `RunStandardAlert`. Correction written the same day, not tried in the
  game: `GetDialogWindow` returns the window of the Cocoa alert, which is now made by
  the first call that needs it. Test `standard_alert_window` (the window, a group
  with a level, `BringToFront`, then the run) stops with the same fatal error on
  `f185c83` (status 1) and passes after; the self-test and 70 test programs pass.
  It was commit `32efdb6` on the fork branch `alert-dialog-window`. On 2026-12-13 it
  went to `master` as `0fb530c` (the branch is deleted), and the launcher pins it.
  The run with a shown alert, answered by a click, is not covered by a test.
  Checked in the game on 2026-12-13 (see the first lines of this item).
- The mode switch (problem 6), with the correction now on `master` as `b01b28a`: a
  launcher with engine `0fdf461` started the game on 2026-12-12 (session 102650),
  but the player ended it with Command-Q before the switch (status 0, clean).
  Checked on 2026-12-13 on `0fb530c` and `8d8f136`: the game's cursor stays after
  the switch (problem 6).

## M7: a release for other users (started 2026-12-15)

- **Logs hold personal data.** All 30 session logs on this Mac contain the home folder path
  and 29 contain the player's Steam ID. The engine also prints paths in the old form with
  colons (`Macintosh HD:Users:name:`). The launcher's new Help menu has **Save Log for Bug
  Report…**, which saves a cleaned copy (`launcher/LogReport.swift`), and **Report a
  Problem…**, which opens the page for a new issue. The failure report and its **Copy** are
  cleaned too. The logs themselves do not change.
- Checked on the 30 real logs (`build/tests/log_report_test <logs>`, which prints counts
  only): 57,895 personal items before, 0 after, and the same number of lines.
- `launcher/release.sh` makes the zip and its SHA-256, only from a repository without
  changes and the pinned runtime. Then it unpacks the zip and checks the signature, the
  files, and that no file contains a home folder path.
- That check found the build folder in the engine: 45 object file paths in its debug map.
  `launcher/build.sh` now runs `strip -S` on the launcher's copy of the engine. Function
  names stay.
- The 74 test programs pass with the stripped engine of the launcher. The zip of 0.1.0,
  unpacked in a folder with a space in its name and with the quarantine mark of a browser
  download: the signature is valid, and Gatekeeper rejects it, as expected for an ad hoc
  signature.
- **The download works on this Mac** (2026-12-15, session 205941, zip built from `ff7c22b`).
  The local launcher was deleted first. The player downloaded the zip from the draft
  release with Safari, followed the README (Applications, **Open Anyway**, **Play**), played
  from it and quit, saved a cleaned log and opened the page for a new issue, all without a
  problem. So the quarantine mark does not stop the runtime inside the application. This
  Mac already had Rosetta, the game's preferences and the launcher's settings.
- Published as the pre-release `v0.1.0` on 2026-12-15. M7 is done when a person with another Mac
  reaches the main menu with the README alone.
- The engine and the launcher are built for macOS 26.0 or later. Only 26.7.3 is tested.

**Version 0.2.0 (2026-12-18).**

- It pins mac32 `391c703`: stages 1 to 3 of "Fewer host calls" and the thread key fix.
- **The play session before it passed** (2026-12-18, session 162819, a test build with `391c703`,
  about 20 minutes, 1920x1080, with shadows, SSAO and anti-aliasing off). The player saw the frame
  rate go below 30 only rarely. The Pause menu had normal colours, a save loaded, and the game quit
  cleanly from its menu. No crash report. Switching to another app was not confirmed.
- The speed since 0.1.0: Detroit, standing still, 33.0 fps on `eb66515` (settings test, run 9) and
  44.7 on `391c703`, with the same save, resolution and those three settings. The two direct
  comparisons, 19.9% and 12.9%, give the same 35% together.
- The zip: the 81 engine checks (self-test and 80 programs) pass on the application unpacked from it,
  and its engine is the same, byte for byte, as in the play session.
- **The download works on this Mac** (2026-12-18, session 165730, zip built from `9f1b652`). The player
  downloaded it from the draft release with Safari, replaced 0.1.0 in Applications, and played and
  quit without a problem. The session was short (about 76 seconds) and wrote no save; saving and
  loading were done in session 162819 with the same engine.
- Published as the pre-release `v0.2.0` on 2026-12-18. Still not tested on another Mac.

**Version 0.3.0 (2026-12-19).**

- It pins mac32 `1e67a89`, which corrects the lock fault of 0.2.0 (section "Fewer host calls"), and adds the
  **Faster drawing (experimental)** checkbox, off by default.
- Played before it: sessions 193310 and 201303, about 10 minutes together, with the same engine and the option on, in a
  build that still called itself 0.2.0. No play with the option off on this engine, except the measurement runs.
- The zip, built from `f0ac69f`: the self-test and all 82 test programs pass with the engine unpacked from it, and that engine is
  the same, byte for byte, as the one played.
- The fps of the Detroit runs of 2026-12-19 are from another save than those of 0.2.0: do not compare them.
- Published as the pre-release `v0.3.0` on 2026-12-19. The public zip has the checksum of the local one. The trial of a draft
  download was left out: it passed for 0.1.0 and 0.2.0, and the packaging is the same. Do it again when the packaging,
  the signature or the minimum macOS changes. Still not tested on another Mac.

**Version 0.4.0 (2026-12-20).**

- It pins mac32 `d6c6470`: no freeze once a minute, remembered buffer sizes with both faults corrected. The checkbox is now
  **Show frame rate (slows the game)**.
- Played before it: 50 minutes on `cfbe460` and 10 minutes 40 s on `25de864`, with Faster drawing on. `d6c6470` itself had
  only the four measurement runs in Detroit, standing still.
- The zip, built from `ef4385c`: all 89 test results pass with the engine unpacked from it. Published as the pre-release `v0.4.0` on
  2026-12-20; the public zip has the checksum of the local one. Still not tested on another Mac.

**Version 0.5.0 (2026-12-20).**

- It pins mac32 `3cf5fb5`: texture uploads that do not wait for GL (section "The wait in `glTexSubImage2D` is gone").
- Played before it: 33 minutes with the same engine (session 125603), with Faster drawing on and the frame rate display off.
- The zip, built from `a365bc7`: `launcher/release.sh` checked the files and the signature in it. The 92 test results are from the fork's
  own build of `3cf5fb5`, not from the engine in the zip. Published as the pre-release `v0.5.0` on 2026-12-20. Still not tested on another Mac.

**Version 0.6.0 (2026-12-22).**

- It pins mac32 `79bb82b`: sorting, string lengths and string comparisons in 32-bit code (section "The slowdown bursts").
- Played before it: 44 minutes with `89de5a0` (session 222819), then an 11 minute walk test and 18 minutes (session 154348) with `79bb82b`.
- The zip, built from `9620a4f`: all 95 test results pass with the engine unpacked from it. Published as the pre-release `v0.6.0` on
  2026-12-22; the public zip has the checksum of the local one. Still not tested on another Mac.

**Version 0.6.1 (2026-12-22).**

- It pins mac32 `399359c`: mouse movement goes on after a notification (problem 10). That is the only change in the engine since 0.6.0.
- Played before it: about 3 minutes with the same engine.
- The zip, built from `6b98b28`: all 96 test results pass with the engine unpacked from it. Published as the pre-release `v0.6.1` on
  2026-12-22; the public zip is the same as the local one. Still not tested on another Mac.

**Version 0.6.2 (2026-12-24).**

- It pins mac32 `dc952d3`: two corrections for texture uploads and the result of `HIGetMousePosition` (section "Safer texture uploads").
  No change in speed.
- Run before it: two timed runs in slot 03 with these corrections, standing still.
- Played with the 0.6.2 app itself: about 20 minutes on 2026-12-24 (session 215426). No crash report, and no kind of log message that the
  12 sessions before it did not have.
- The zip, built from `9cd8c69`: all 96 test results pass with the engine unpacked from it. Published as the pre-release `v0.6.2` on
  2026-12-24; the public zip is the same as the local one. Still not tested on another Mac.

**Version 0.6.3 (2026-12-26).**

- It pins mac32 `67a77b9`: each thread has its own `errno` (section "Each thread has its own errno"). That is the only change in the engine since 0.6.2.
- Run before it: two timed runs in slot 03 with this change, standing still, driven by screen control.
- Played with the 0.6.3 app itself, started from the launcher: about 10 minutes with menus on 2026-12-26 (session 182711). The voices sound
  right. No crash report, and no kind of log message that the 12 sessions before it did not have.
- The zip, built from `012eadc`: all 97 test results pass with the engine unpacked from it. Published as the pre-release `v0.6.3` on
  2026-12-26, before the play session. Still not tested on another Mac.

**Version 0.6.4 (2026-12-26).**

- It pins mac32 `4973fc4`: upstream's `master` (`af4ba86`) merged in, and the errno of a callback kept (section "Upstream merged into the fork").
  No change that a player can see is known.
- Run before it: two timed runs in slot 03 with this engine, standing still, driven by screen control.
- Played with the 0.6.4 app itself: about 14 minutes on 2026-12-26 (session 222024). The player reports that it works fine. No crash report, and no kind of
  log message that earlier sessions did not have.
- The zip, built from `8d587d6`: all 99 test results pass with the engine unpacked from it. The app itself was started once with **Play**, loaded slot 03 and
  quit cleanly. Published as the pre-release `v0.6.4` on 2026-12-26. Still not tested on another Mac.

**Version 0.6.5 (2026-12-26).**

- It pins mac32 `3b0d84a`: small OpenGL calls wait for the next host call, and only the changed local parameters go to OpenGL (section "The call queue and the
  changed parameters together"). About 6% more frames per second in the street.
- Run before it: two timed runs in slot 03 with both on, and one that compared the values with OpenGL's, standing still, driven by screen control.
- Played with the 0.6.5 app itself: about 5 minutes with menus on 2026-12-26 (session 234201), with a save. The player reports that everything looked good. No crash
  report, and no new kind of log message except the two of the change itself. This is a short session for a change to nearly all drawing: keep looking for faults.
- The zip, built from `983be93`: all 106 test results pass with the engine unpacked from it. Published as the pre-release
  `v0.6.5` on 2026-12-26. Still not tested on another Mac.

**Version 0.6.6 (2026-12-27).**

- It pins mac32 `ddc8582`: the comparison of four vectors without a loop, and errno first used in a callback (sections of those names). Meant as the version for the
  playthrough in January 2027.
- Run before it: two timed runs in slot 03 with the first change, standing still, driven by screen control. The errno change has not run in the game.
- Played with the 0.6.6 app itself: about 35 minutes with menus on 2026-12-27 (session 132153), with saves. The player noticed no issues. A clean exit, no crash
  report, and no new kind of log message. This is also the first session of more than a few minutes with the drawing change of 0.6.5.
- The zip, built from `f1b465b`: all 107 test results pass with the engine unpacked from it, and its app is the same, file by file, as the one that was played.
  Published as the pre-release `v0.6.6` on 2026-12-27. Still not tested on another Mac.

## Checkpoints

Record one row for each fork commit that changes behavior.

| mac32 commit | Options window | Main menu | New game | First mission complete | Save | Quit | Load after relaunch |
|---|---|---|---|---|---|---|---|
| `dcfed5b` (upstream) | No. Stops in a static initializer (`_CFAllocatorCreate`). | No | No | No | No | No | No |
| `6abe74f` | No. All initializers complete; stops in `main` at OpenSSL `libcrypto` (`_CRYPTO_set_mem_functions`). | No | No | No | No | No | No |
| `6eda2f9` | No. Stops in `main` at the Carbon menu bar (`_GetNewMBar`), before a window. | No | No | No | No | No | No |
| `5019f32` | Skipped (preference) | **Yes** (windowed) | No | No | No | No | No |
| `0362917` | Skipped (preference) | Yes (windowed) | **Yes** | No | **Yes** | **Yes** | **Yes** |
| `8779f77` | Skipped (preference) | Yes (windowed and fullscreen, 800x600 only) | Yes | No | Yes | Yes | Yes |
| `5dcf399` | Skipped (preference) | Yes (windowed and fullscreen, 1920x1080 chosen) | Not tested | No | Not tested | Yes | Not tested |
| `4facff8` | Skipped (preference) | Yes (windowed and fullscreen at 1920x1080; hover and clicks land on the item) | Not tested | No | Not tested | Yes | Not tested |
| `c066d7c` | Skipped (preference) | Yes (also when started in fullscreen: keys and clicks work) | Play started from a fullscreen start (new game or a saved one: not noted) | No | Not tested | Yes | Not tested |
| `dd0489a` | Skipped (preference) | Yes, cursor restored after app switches | Not tested | No | Not tested | Crash on quit | Not tested |
| `54a6fc1` | Skipped (preference) | Yes | Not tested | No | Not tested | Clean exit in fullscreen and windowed mode | Yes (windowed, then Command-Q) |
| `f185c83` (engine of `54a6fc1`) | Skipped (preference) | Yes | Yes | **Yes** (2026-12-13; tutorial videos green, problem 8) | Not noted | Yes | Not tested on this pin |
| `0fb530c` (`453e3f4` videos, `b01b28a` cursor, `0fb530c` alert) | Skipped (preference) | Yes | Play (tutorial videos and cutscenes play, 2026-12-13) | Not tested | Not tested | Yes (clean exit) | Not tested |
| `8d8f136` (`0fb530c` and the held-pointer cursor) | Skipped (preference) | Yes | Play (no system arrow after Command-Tab, windowed and fullscreen, 2026-12-13) | Done on `f185c83` | Yes (the save made on `f185c83`) | Yes (in-game Quit; Command-Q then cancel goes on) | **Yes** (the save after the first mission, 2026-12-13) |
| `eb66515` (`8d8f136` and CGFloat arguments) | Skipped (preference) | Yes | Play (prologue, 2026-12-14; the frame rate overlay works) | Done on `f185c83` | Not tested | Yes | Not tested |

## Performance (noted, not planned)

The prologue and the first mission were playable on 2026-12-12 and 2026-12-13, with
some performance problems (see also the frame drops of 2026-12-10 under M4).

- The player's note (2026-12-13): the frame rate seemed to drop when some effects
  were on screen, for example the fire in the prologue. The sessions ran fullscreen
  at 1920x1080 on a 1920x1080 144 Hz display, with `AntiAliasingMode` = 0 in the
  real preferences (4 in the first-run file of problem 9).
- The logs record no frame rate. The game has its own overlay for it (below).

### The frame rate overlay (2026-12-14)

Feral's IndirectX layer has a performance overlay, off by default. When it makes its
renderer (`0xa796f0`), the game reads these values from
`HKEY_CURRENT_USER\Software\IndirectX\Direct3D\Config` in `Preferences Data` (the key
that holds `UseMTGL`):

| Value | Effect |
|---|---|
| `ShowPerformanceStats` (integer) | Not 0: the overlay is on (`0xb72bb0`) |
| `PerformanceStatsCorner` (integer 0 to 5) | Where it is drawn; 0 is the top left |
| `PerformanceStatsColor`, `PerformanceStatsFont`, `PerformanceStatsFontSize` | How it is drawn (default font Monaco) |
| `Removed_FullPerformanceStats` | A second flag; by its name, without effect in this build |

Each frame (`0xb72f60`, from `0x9a5a36` and `0xa56f07`) it counts frames and, at a
fixed interval, sets new averages. It draws `FPS: %.2f`, `Time: %.1f ms` and named
counters (`fps`, `ftime`, `ohead`) (`0xb73110`). It is on screen only; nothing goes to
a log. The launcher's **Show frame rate** checkbox sets `ShowPerformanceStats`.

The first run with the value set showed nothing. A run with the engine's call trace
(`--trace CGContextSelectFont,CGContextShowTextAtPoint,CGBitmapContextCreate`) showed
the overlay working, but it built its glyph texture again on almost every frame (8,714
`CGContextSelectFont` and 3.3 million `CGContextShowTextAtPoint` calls in about two
minutes at the main menu). The cause:

- Each text line (`0xb9ae20`) builds the glyph texture (`0xb99f00`) when the line
  height is 0, and skips the line when it is still 0.
- The line height is `ceil(ascender - descender + leading)` from `NSFont`
  (`0xc6c0d0`: `fontWithName:size:`, then `xHeight`, `ascender`, `descender` and
  `leading` through `objc_msgSend_fpret`).
- mac32 read every `d` argument of a host method as 8 bytes. On the host, CGFloat is
  `d`; in 32-bit code it is a 4-byte float. So `fontWithName:size:` got a size of
  about 0, and the metrics were 0. The float results came back correctly.

Fork `eb66515` takes a `d` argument as a CGFloat unless the SDK declares a double there
(`src/objc_doubles.c`, 483 selectors, generated by `tools/gen_objc_doubles.py`). The
test is `tests/objc_font_metrics.c`; it fails on `8d8f136` and passes on `eb66515`.
The overlay then works in the game (2026-12-14). Four other selectors that the game
sends take a CGFloat and also had wrong values before: `colorWithSRGBRed:green:blue:alpha:`,
`drawInRect:fromRect:operation:fraction:`, `appendBezierPathWithRoundedRect:xRadius:yRadius:`
and `drawInBezierPath:angle:`. Its real doubles
(`performSelector:withObject:afterDelay:`, `dateWithTimeIntervalSince1970:`) are in the
table and do not change.

### Measurements with the overlay (2026-12-14, mac32 `eb66515`)

The preferences file in use was the first-run file of problem 9, not the player's: it
has `AntiAliasingMode` = 4 (the player's file has 0). VSync on (`EnableVSync` = 1),
`SSAO` = 2, `ShadowMode` = 1, `EnableTessellation` = 1, fullscreen, on a 144 Hz display.

| Resolution | Prologue | Notes |
|---|---|---|
| 1920x1080 | 30 to 40 fps for the most part; some deeper dips | The fire makes little difference. Over 60 fps in the elevator. |
| 1280x720 | 50 to 60 fps for the most part | Less even: often down to 20, sometimes in the 70s. The player moved faster on this run. |

How this reads (not yet checked):

- The effects are not the cost, but resolution is: at 1080p the GPU side has a large
  share. Anti-aliasing 4 (probably multisampling, whose cost grows with resolution) was
  on in both runs and not in the player's earlier sessions. That can explain part of
  "more sluggish than on the PS3" (the PS3 version ran at about 30 fps).
- With VSync on at 144 Hz, a frame that misses a refresh waits for the next one, so
  the rate falls in steps: 72, 48, 36, 28.8, 20.6 fps. The values the player saw (the
  70s, 50 to 60, 30 to 40, 20) are near these steps; the overlay averages over an
  interval, so it also shows values between them.
- The two runs are not the same path or pace, so the dips are not compared yet.

Next, by the player, at one place in the prologue: the player's own file (anti-aliasing
0, 1920x1080), then VSync off, then one setting at a time (SSAO, shadows,
tessellation). With VSync off the overlay shows the real cost of a frame. Dips that come
back at the same place on a second pass are hitches (loading or shader compilation),
not VSync steps. If 1080p without anti-aliasing is still slow, profile a play session
(design document, section 13).

No engine work is planned on performance before M6.

### Settings test in Detroit (2026-12-16, mac32 `eb66515`)

Eleven runs of one saved game (Detroit - City Streets, standing still), driven by screen
control, after one trial run. Each run starts the game, loads the save, waits about 95
seconds and reads the overlay six times, 5 seconds apart. One setting changes at a time from the player's
settings: 1920x1080, VSync off, `AntiAliasingMode` 1, `SSAO` 1, `ShadowMode` 1, `DOF` 1,
`EnablePostProcess` 1, `BestTextureFilter` 3. All numbers are in
`baseline/performance-2026-12-16.csv`.

| Run | Change | fps | GPU busy |
|---|---|---|---|
| 0 | Original settings (trial run) | 24.6 | 51% |
| 1 | Anti-aliasing off | 26.4 | 38% |
| 2 | SSAO off | 26.1 | 44% |
| 3 | Shadows off | 29.1 | 50% |
| 4 | Depth of field off | 24.8 | 49% |
| 5 | Post-processing off | 24.3 | 49% |
| 6 | No texture filtering (value 0) | 24.8 | 50% |
| 7 | 1280x720 | 28.3 | 24% |
| 8 | Shadows and SSAO off | 31.0 | 44% |
| 9 | Shadows SSAO and anti-aliasing off | 33.0 | 37% |
| 10 | Run 9 with 16x anisotropic filtering | 32.5 | 38% |
| 11 | Original settings (repeat) | 25.0 | 50% |

- The trial run and the repeat at the end are 0.4 fps apart. Smaller differences mean
  nothing.
- The GPU is not the limit in this scene. 1280x720 has 56% fewer pixels and halves
  the GPU load, but a frame takes only about 5 ms less (35 instead of 40). The main cost
  is probably on the CPU side (the game, the OpenGL layer, Rosetta); which part is not
  known.
- Shadows cost most (about 6 ms per frame), then anti-aliasing and SSAO (about 2 ms
  each). Depth of field, post-processing and texture filtering cost about nothing.
- Run 3 loaded more slowly, so it has three readings. Runs 1 to 3 waited 85 seconds. In
  run 10 the filter was set in the game's menu.
- `ShadowMode` 0 is "Off" in the game's menu. `BestTextureFilter` 3 is "1x Anisotropic"
  and 18 is "16x Anisotropic"; 0 and 7 give blocky textures without filtering.
- Not measured: movement, fights, stutter while areas load, other places.
- Screen control: clicks held for 0.3 s work in the menus. The quit Apple event and then
  **ACCEPT** ends a run. `screencapture -x` of the whole screen shows the fullscreen game.
- A 5-second `sample` of the game has almost no symbol names (translated code), so it does
  not show where the time goes. An engine-side profile is the next step for that.

### Shader cache, stutter and CPU profile (2026-12-17, mac32 `eb66515`)

The question: can a fix like [dxhrfix](https://github.com/Yok4ai/dxhrfix) work on the Mac
version? dxhrfix patches the Windows exe in memory to remove stutter. Its fixes target six
problems:

- pixel shaders created at their first draw;
- a render thread that waits for a single worker thread in `Sleep(1)` steps;
- a race in that worker's queue;
- cursor calls every frame;
- a dead advertising SDK (`DFEngine.dll`);
- a frame latency of 1.

The Mac game is Feral's separate OpenGL build, so dxhrfix itself cannot run on it. This
section checks whether the same problems are in the Mac build and whether they cost time.

Settings in all runs: the player's current file (1920x1080 fullscreen, VSync off,
anti-aliasing, SSAO and shadows off, 16x anisotropic filtering, frame rate overlay on).
Place: the saved game "Detroit - City Streets". All runs were driven by screen control.

#### Step 1: the shader cache and precompile

Read in the game's code (offsets are in the Mac executable):

- **Feral's settings.** The game reads them from
  `HKEY_CURRENT_USER\Software\IndirectX\Direct3D\Config` in `Preferences Data`, where
  `UseMTGL` is, in 0x9a2ea0:
  - `UseShaderCache` (global 0x2286d8f), with `ShaderCacheCapacity` and
    `ShaderCachePurgeDelay`;
  - `PrecompileShaders` (0x2286d85), with `BeepOnAddToPrecompile` and
    `PrecompileGameFlagsCompareMask`.

  Each global is in zero-filled memory and is written only when the key is in the file.
  Neither key is in the player's file or in `specifications.xml`, so both are **off**.
  With `UseShaderCache` set, the render device setup (0x9a1e20) makes a cache object
  (0xa3b760). That was not tested.
- **The prewarm lists.** The game ships them in `DeusExHRDCData/prewarm`: 95 files, of
  which 75 are per-level lists of shader names (`det_city_detroit2.log`, for example) and
  the rest are `prewarm0.bin.txt` to `prewarm9.bin.txt` and `prewarmLogArea0.txt` to
  `prewarmLogArea9.txt`. No `prewarm*.bin` file exists. The game keeps copies in
  `~/Library/Application Support/Feral Interactive/<game>/prewarm` and adds the shaders it
  meets: files there grew after play, so writing works under mac32. In
  `cache/prewarm/`, `sitemap.xml` (downloaded from `a%d.feralinteractive.com`) lists no
  files.
- **The engine's own switches.** `DontDeferShaderCreation` (1 in the player's file) and
  `UseShaderUsageData` (0) are under `Software\Eidos\Deus Ex: HRDC\Graphics`. They are
  read in 0x10c930 and 0x10d6f0 into the display settings at +0x24 and +0x25, the offsets
  dxhrfix documents for Windows. On Windows, dxhrfix found that the first only fills a
  list that nothing reads. The `ShaderUsageDX11.bin` and `ShaderUsageDX9.bin` names are
  also in the Mac build (0x2259b0).
- **How shaders are made.** The game's shaders are **ARB assembly programs**
  (`glProgramStringARB`), not GLSL. GLSL is used once at start (2 shaders, 1 program).
  The game does not import `glProgramBinary`. `GL_ARB_get_program_binary` is one of the
  names in a GL feature check (0xb8fc00), not examined further.

Measured (run A without the precompile, run B with `PrecompileShaders` = 1 added to the
file, then the backup put back):

| | Run A | Run B (`PrecompileShaders` 1) |
|---|---|---|
| ARB programs made by the main menu (26 s) | 512 | 512 |
| ARB programs made by the end of loading Detroit | 2,851 | 2,851 |
| ARB programs made in the first camera sweep | 10 | 10 |
| ARB programs made in the second camera sweep | 0 | not run |

Result: the game already makes nearly all of a level's shader programs while it loads.
`PrecompileShaders` changes nothing that was measured. The program cache
(`UseShaderCache`) was not tested. Apple's OpenGL can still compile a program for the GPU
at its first draw; that would show up as a slow draw call, and none was seen (step 2).

#### Step 2: stutter

Tools (in this repository):

- **`tools/log-frame-times.rb`** patches a scratch clone of the fork. `MAC32_FRAMELOG`
  writes one line per `CGLFlushDrawable` with:
  - the frame time;
  - ARB programs and GLSL compiles made in the frame;
  - time in host calls on the presenting thread;
  - the slowest single host call in the frame, leaving out calls that wait by design.

  `MAC32_HOSTPROF` writes host time by function every 300 frames.
- **`tools/frame-stats.rb`** prints dxhrfix's measures from that log.

The patched engine builds, and `make test` passes in the scratch clone (74 programs).
`frame-stats.rb` gives the expected values on a hand-made log.

How the runs went:

1. Start the game, load the save, stand still for about 65 s.
2. Turn the camera back and forth for about 60 s (first sweep).
3. Repeat the sweep (second sweep).

Limits:

- Moving the player was not possible. The screen control tool refuses keystrokes to the
  game: its Carbon window reports no keyboard focus. Mouse-look works.
- Moves to one point repeated do not turn the camera (no movement in the event), so a
  sweep steps across the screen: x = 130 to 1330 in steps of 150 pixels, every 0.25 s,
  4 times each way.
- The logging costs time: standing still, a frame takes 30.5 ms (32.8 fps on the overlay,
  6 readings) with logging off on the same engine, and a median of 38 ms with logging on.
  So the logged frame times are about 25% too long. Differences between runs and the
  matching of slow frames to programs are still valid.

Results, all in `baseline/frametimes-2026-12-17.csv`:

| Run, part | Median | Frames over 50 ms per minute | Over 100 ms | Worst | Programs made | Slow frames with a program made in them |
|---|---|---|---|---|---|---|
| A, standing | 37.9 ms | 0 | 0 | 47 ms | 0 | - |
| A, first sweep | 19.2 ms | 42.6 | 0 | 62 ms | 10 | 2 of 40 |
| A, second sweep | 20.4 ms | 43.6 | 0 | 53 ms | 0 | 0 of 44 |
| B, standing | 38.4 ms | 0 | 0 | 44 ms | 0 | - |
| B, first sweep | 19.9 ms | 77.0 | 0 | 65 ms | 10 | 2 of 81 |
| 1, first sweep (first logger version) | 20.5 ms | 39.1 | 5 | 1018 ms | not counted | - |

- The frames over 50 ms in the sweeps are not freezes. They come in runs of 4 or 5 frames
  of about 51 ms while the camera faces the street, which has more to draw than the wall.
  This is the frame rate of that view, and about 40 ms without the logging. They occur as
  often in the second sweep as in the first.
- No slow frame in runs A and B waited on one host call: the slowest single call in any
  of them was under 8 ms (`glMapBuffer`, `glTexSubImage2D`, `glBindBuffer`).
- Run 1, a fresh start like run A, had 5 frames over 100 ms (261, 1018, 331, 135 and
  287 ms), between 321 and 358 s. The one 8-second profile window with new programs in that
  part of the run (314.7 to 323.0 s, 8 programs) holds the three longest; the 135 and
  287 ms frames came 34 s later, when no programs were made. The first logger did not
  count ARB programs, so one cause is not proven. Runs A and B made 10 programs at the
  same point with no frame over 65 ms. So a freeze when shaders are made can happen, but
  not each time.
- Frames are presented by 7 threads in turn, not by one render thread.
- Compared with dxhrfix's stock numbers on Linux (worst frame 155 to 4337 ms; 2 to 64
  frames over 100 ms), this place shows little stutter. Not measured: walking, fights,
  loading new areas, other levels.

#### Step 3: where the processor time goes

From run A's host profile, standing still (`baseline/hostprof-2026-12-17.csv`; 1800 frames,
all threads):

- **The call count.** The game makes about **132,000 host calls per frame**:
  - 42% are trivial C library and pthread calls: `pthread_self` 24,300,
    `pthread_setspecific` 8,300, `memcmp` 8,900, `memcpy` 6,400, `pthread_getspecific`
    4,100 and `bzero` 2,500;
  - 19% are `CGLLockContext` and `CGLUnlockContext` (12,500 each);
  - also `glProgramEnvParameter4fvARB` 15,300, `CGLSetCurrentContext` 4,100 and
    `glProgramLocalParameters4fvEXT` 3,000.
- **The work in those calls is small.** Leaving out the calls that wait (threads idle in
  `pthread_cond_wait`, `usleep`, `sem_wait` and `ReceiveNextEvent`), host functions spend
  about 13 ms per frame, over all threads.
- **The cost of a call.** `tools/callcost.c`, a 32-bit test program, measures it: one
  host call takes 112 to 140 ns (`pthread_self`, `pthread_setspecific`, `memcmp`). One step
  of a guest loop takes 2.2 ns. Each call switches modes twice under Rosetta (`src/tramp.s`:
  a far return to 64-bit code, then `iretq` back), and the call's own work is a few
  nanoseconds. The profile switch adds 73 ns per call.
- **What that adds up to.** 132,000 calls at about 115 ns each is about 15 ms per frame,
  over all threads, against a 30.5 ms frame. How much of it is on the path that sets the
  frame time is not known: frames come from 7 threads, and the waits show that threads wait
  for each other.
- **Sleeps.** The game makes 77 `usleep` calls per frame, of 1.07 ms each on average.
  They go through one sleep function (0xc36340, `usleep` or `sched_yield` for 0).
  macOS rounds a 1 ms sleep to about 1.07 ms, not to 15.6 ms as Windows does.
- **Cursor calls.** One `HIGetMousePosition` per frame (0.02 ms).

Not done:

- The Instruments profile.
- The guest sampler (reading the game threads' x86 instruction pointers), which would
  find the Mac counterpart of `awaitResource`. Step 2 found no slow frame that waits on a
  host call, so it would not change the verdict below.

#### A dxhrfix-like fix: verdict

| dxhrfix fix | On the Mac | Verdict |
|---|---|---|
| Make pixel shaders before their first draw | The game makes nearly all programs while loading. Feral's `PrecompileShaders` changes nothing. About 10 programs are made the first time the camera turns. One of three fresh sessions had a freeze of up to 1 s around that time; two had none over 65 ms. | **Not worth it now.** The gain is at most an occasional freeze in one place. Look again if players report freezes in new areas. |
| Make the queued resource on the waiting thread, not in `Sleep(1)` steps | Probable 1 ms sleep polling, but a sleep costs 1.07 ms on macOS, not 15.6 ms. dxhrfix reports that HRDCfix's patch of the same poll has no measurable effect under Wine, where `Sleep(1)` takes about 1 ms. | **Not worth it.** |
| Fix the race in the creation queue | A correctness fix, not a performance one. No crash has been traced to it. It would need the queue code found in the Mac build. | **Unknown, not worth it now.** |
| Pass only real cursor changes | One cursor call per frame, 0.02 ms. | **Not applicable.** |
| Replace the dead ad SDK | The Mac game has no `DFEngine.dll` (only a `DFEngineModule` string), and the Windows DLL in its `Resources` has no network strings. | **Not applicable.** |
| Frame latency 2 | `SetMaximumFrameLatency` is Direct3D 11; the Mac game draws with OpenGL. | **Not applicable.** |

So **a dxhrfix-like fix is not a live option** for the Mac version at this place. The cost
on the Mac is the steady frame time, not stutter. The measured lever is the number of host
calls: about 61% of them are trivial calls or context lock pairs, each paying two mode
switches. See section 13 of the design document.

### Fewer host calls (started 2026-12-17, fork branch `perf/host-calls`)

The plan is in design document section 13, item 2: stage 1 a cheaper dispatch path,
stage 2 trivial calls in guest code, stage 3 the context lock pairs, stage 4 the GL
parameter calls. Each stage is kept only if `make test` passes and the frame rate in
Detroit is no lower.

**Stage 0, the measuring setup (2026-12-17).**

- `tools/frame-stats.rb` now uses PipeKnight's definition of the 1% low (1000 divided by
  the mean of the slowest 1% of frames), and adds p95, p99 and the frames over 16.7 and
  33.3 ms, so our numbers compare with his game catalogue. Checked on two made-up logs with
  known answers. `baseline/frametimes-2026-12-17.csv` is recomputed with it. Only the 1% low
  changed, by less than 1 fps, except in run 1, where the freeze brings it to 7.9 fps.
- `tools/callcost.c` measures each call DXHR makes most. Engine `eb66515`, median of 3 runs
  (`baseline/hostcalls-2026-12-17.csv`), in ns per call:

  | Call | ns |
  |---|---|
  | One step of a guest loop | 2.2 |
  | `pthread_self`, `pthread_getspecific`, `pthread_setspecific` | 109 to 113 |
  | `memcmp`, 16 to 256 bytes | 128 to 138 |
  | `memcpy` 16 / 256 / 4096 bytes | 132 / 137 / 217 |
  | `bzero` 64 bytes | 128 |
  | `glProgramEnvParameter4fvARB` | 137 |
  | `CGLGetCurrentContext`, `CGLSetCurrentContext` | 157, 163 |
  | `CGLLockContext` and `CGLUnlockContext`, the pair | 369 |

  The copy itself costs little: 4,096 bytes take 80 ns more than 16. Nearly all of each
  call is the way in and out.
- **Who takes the context lock.** In the game, `CGLLockContext` and `CGLUnlockContext` have
  one call site each, in Feral's context acquire and release functions (0xb8a0e0 and
  0xb8a150). Acquire always takes the lock, then adds 1 to a depth count in the device
  (+0x5654). Only when the depth becomes 1 does it call `CGLSetCurrentContext` and store
  the context for the thread (0xb925f0, `pthread_setspecific`). Release does the reverse.
  So the lock is taken again by a thread that already holds it: with 12,500 pairs and
  4,100 `CGLSetCurrentContext` calls (half of them to clear it) per frame, about 5 of 6
  acquires are nested. The host lock is recursive, or these would hang.
- **Who asks `pthread_self`.** 16 call sites in 12 functions. The busiest (0xa97490,
  12 callers) compares the thread with one stored thread, a "which thread am I on" check.
  Another (0xc65900) reads the thread's stack bounds.

What this changes in the plan: stage 3 does not need to know which threads use a context.
A guest-side count of the nested depth, per context and thread, can skip the host for
nested pairs and keep the real lock for the outer one. That would save about 10,000 of
the 12,500 pairs per frame, about 3.8 ms over all threads. It needs the cheap thread
identity of stage 2.

**Stage 1, a direct path for simple signatures (2026-12-17, fork `0fa85a3`).**

- What changed: a generic host entry whose arguments are all 32-bit integers, pointers or
  host object handles (at most six), and whose result is one of those or nothing, is planned
  once when it is bound. Each call then goes straight to the host function, without reading
  the signature (`call_sig`) or the general call helper (`host_invoke`).
- Two planned items were dropped after reading the code. The trace filter is already outside
  the path when tracing is off. Skipping the context check for GL calls would save a few ns
  and could miss a context that was cleared through `NSOpenGLContext`.
- Per call, control and stage 1 engines alternated 4 times (`baseline/hostcalls-2026-12-17.csv`,
  session 2): `memcmp`, `memcpy` and `bzero` take 16 to 27 ns less, `CGLSetCurrentContext`
  13 ns, `glProgramEnvParameter4fvARB` 14 ns, a lock pair 17 ns. Calls not on the new
  path (`pthread_self`, keys, `CGLGetCurrentContext`, which returns a handle) are unchanged.
  That is about 10 to 15% of each call, and about 0.8 ms per frame over all threads in DXHR:
  likely too small to show on the overlay by itself.
- `make test` passes: the 74 programs and a new one, `tests/fast_calls.c` (argument order,
  pointer results and `NULL`, object handles, the recursive context lock).
- Found on the way: each `o` argument (CGL contexts among them) is converted under one
  global mutex (`objc_unwrap`, `src/objc.m`). DXHR converts about 29,000 per frame from up
  to 7 threads. If the frame log shows contention there, that is a stage 3 item.
- Fit with PipeKnight's runtime: the change does not touch the lines of
  `mac32-cgl-context-ownership.patch`. His `mac32-guest-errno.patch` wraps the same
  `switch` in `hostcall_dispatch`, so the one changed line needs a textual rebase there; the
  two work together. A build of his runtime was not tried: that patch depends on DiRT 3's
  patches.
- Not measured in the game by itself. The stage 2 engine includes it, so the game result
  below counts both.

**Stage 2, trivial calls in guest code (2026-12-17, fork `2e30c1a` and `0d75a23`).**

- What changed:
  - **Thread blocks.** Each guest stack has one more page, a thread block: the thread's
    `pthread_self` record and 255 key slots. A stack map (one 4-byte entry per 4 KB page of
    guest space, 3.75 MB) gives the block of the stack an address is on, so 32-bit code
    finds its block from `%esp` with one load. Rosetta refuses a thread register (`%gs`),
    and guest stacks are only page-aligned, so these were the ways left.
  - **Keys.** Keys 1 to 255 are slots in the block; past those, host keys as before.
    A reused key is cleared in every thread. The host versions use the same slots, so the
    guest path and the host fallback always agree.
  - **Binding.** 13 names bind to 32-bit versions in `libmac32rt.dylib`
    (`guest/rtfast.c`) instead of host stubs: `pthread_self`, `pthread_equal`,
    `pthread_getspecific`, `pthread_setspecific`, `memcmp`, `memcpy`, `memmove`,
    `memset`, `bzero`, `__bzero` and the three `_chk` copies. A program's own definitions
    still come first. `MAC32_HOSTCALLS=1` binds them to the host as before.
- The memory functions use 16-byte SSE2 loops. `rep movsb` was tried first: under Rosetta
  it costs about 0.4 ns a byte, which made a 4 KB copy 8 times slower than the host. The
  SSE2 loops are faster than the host versions at every size measured, from 16 bytes to
  8 MB (1 MB: 25 against 32 µs), so no size goes to the host.
- A bug found and fixed on the way: the thread block was first taken off the list
  through a `__thread` variable, which can already read 0 in a pthread key destructor.
  The selftest crashed when a new key was cleared in a freed block. The block is now found
  from its stack's address.
- Per call, the three engines alternated 4 times (`baseline/hostcalls-2026-12-17.csv`,
  session 3):

  | Call | Control | Stage 1 | Stage 2 |
  |---|---|---|---|
  | `pthread_self`, `get/setspecific` | 109 to 110 ns | 112 to 115 | 3.8 to 4.2 |
  | `memcmp` 16 / 256 / 1024 bytes | 134 / 142 / 185 | 125 / 131 / 175 | 5.0 / 22.8 / 76.4 |
  | `memcpy` 16 / 256 / 4096 / 65536 bytes | 134 / 139 / 221 / 1945 | 124 / 128 / 208 / 1837 | 5.8 / 8.0 / 57.4 / 917 |
  | `bzero` 64 / 1024 bytes | 137 / 152 | 126 / 138 | 5.6 / 16.0 |
  | GL and CGL calls | unchanged by stage 2 | | |

  The stage 1 thread calls read 3 to 5 ns above control here and 1 to 3 below it in
  session 2: noise of about 3%, since stage 1 does not touch them.
- With DXHR's counts (about 54,000 of these calls per frame), that is about 6 ms less host
  call time per frame over all threads, if the sizes are mostly small.
- `make test` passes, 77 programs, with the list on and with `MAC32_HOSTCALLS=1`. Two are
  new: `tests/guest_string.c` (every length 0 to 70 at 4 alignments, sizes up to 8 KB,
  overlap both ways, the sign of `memcmp`, the `_chk` copies) and
  `tests/guest_thread_identity.c` (identity across threads, per-thread values, a reused key
  reads NULL, 300 keys). A trace confirms that, with the list on, these names reach the host
  only for keys past 255 and the first `pthread_self` of the main thread.
- **In the game (2026-12-17).** Detroit save, standing still at the start, the settings in
  use (1280x720). The control engine (`eb66515`) and the stage 2 engine (`0d75a23`,
  with stage 1) alternated A B A B, logging off, the overlay read 6 times over 60 s after
  a 20 s warm-up:

  | Run | Engine | fps (mean of 6) | Range |
  |---|---|---|---|
  | A1 | control | 32.92 | 32.61 to 33.12 |
  | B1 | stage 2 | 39.37 | 39.07 to 39.65 |
  | A2 | control | 32.95 | 32.66 to 33.22 |
  | B2 | stage 2 | 39.58 | 39.24 to 39.84 |

  32.9 to 39.5 fps, **19.9% more**; the frame takes 25.3 ms instead of 30.4. The two runs
  of each engine agree within 0.2 fps, and the ranges do not overlap. The main menu shows
  it too: about 72 fps against 46 to 48.
- **Host calls.** One run on stage 2 with the frame log and host profile
  (`tools/log-frame-times.rb`, applied to a scratch clone of `0d75a23`), compared with the
  profile of run A (step 2, `eb66515`), over the steady standing-still part of each (1,500
  and 1,800 frames; step 3 used another window of run A and counted about 132,000). All
  threads, per frame:

  | Calls | Control | Stage 2 |
  |---|---|---|
  | All host calls | 136,396 | 78,711 |
  | `pthread_self` | 24,884 | 0 |
  | `pthread_setspecific`, `getspecific`, `equal` | 8,606, 4,303, 924 | 0 |
  | `memcmp`, `memcpy`, `memset`, `__bzero` | 9,064, 6,597, 553, 2,567 | 0 |
  | `CGLLockContext`, `CGLSetCurrentContext`, `glProgramEnvParameter4fvARB` | 13,008, 4,303, 15,936 | 12,991, 4,301, 15,911 |

  57,700 fewer calls a frame; the CGL and GL counts match, so both runs drew the same
  scene. With logging on, standing still went from 28.0 to 34.4 fps (rows "A stand" and
  "S2 stand" in `baseline/frametimes-2026-12-17.csv`). One frame
  in that minute took 138 ms, a single 149 ms `dispatch_sync` wait 15 s after the load,
  likely the end of level streaming; it was seen once.
- The gain, 5 ms a frame, is close to the 6 ms estimated over all threads, which suggests
  most of the saved time was on the threads the frame waits for. The patch tool needed one change:
  its anchor in `hostcall_dispatch` now matches only the start of the `switch`, since
  stage 1 changed the `G` line.

**Guest keys are real host key slots (2026-12-18, fork `d3f2083`).**

- **The fault, found by PipeKnight.** Stage 2 numbered guest keys from 1. Old i386 code can
  also access a key inline at `%gs:4*key`, and under mac32 `%gs` reaches the host's thread
  data. Key 1 is the upper half of the host's `pthread_self`. Kingdom: Classic (Unity) did not
  start because of it, also with `MAC32_HOSTCALLS=1`. DXHR showed no symptom. Fork `master`
  had the fault from `0d75a23` to `d3f2083`; the released launcher pins `eb66515`, which
  does not have it.
- **The change**, also PipeKnight's design: a guest key is twice a real host key, so inline
  code, `guest/rtfast.c` and the host versions use the low word of the same 8-byte slot. The
  stack map and the thread blocks are gone. The statement in stage 2 that `%gs` cannot be used is
  wrong: Rosetta refuses a new `%gs` selector, but 32-bit code can read and write through the
  one that is there. Checked on this M1 with macOS 26.
- **Tests:** PipeKnight's `inline_tsd` fails on `0d75a23` and passes now; `live_key_reuse`
  passes on both.

**Stage 3, nested context locks in guest code (2026-12-18, fork branch `perf/host-calls`,
`391c703`).**

- The host's `CGLLockContext` checks the context, then takes one recursive mutex (read in its
  machine code). A nested lock does nothing else, so it can stay in guest code.
- A host key slot of the thread holds the context and the nested depth. Only the outer lock
  and unlock go to the host. A second context held at the same time always uses the host.
  `MAC32_HOST_LOCKS=1` turns this off alone.
- Limits: a program must not undo a nested `CGLLockContext` with `-[NSOpenGLContext unlock]`,
  or destroy a context that it has locked.
- The self-test and the 80 test programs pass by default, with `MAC32_HOSTCALLS=1` and with
  `MAC32_HOST_LOCKS=1`. `cgl_nested_lock` is new. It, `live_key_reuse` and `inline_tsd` passed 20
  times each. PipeKnight's `cgl_thread_handoff` is not in the fork: it needs the context
  ownership patch.
- Per call, four engines alternated 4 times (`baseline/hostcalls-2026-12-18.csv`), median ns:

  | Call | `eb66515` | `0d75a23` | `d3f2083` | Stage 3 |
  |---|---|---|---|---|
  | `pthread_self` | 112.7 | 7.4 | 3.8 | 3.8 |
  | `pthread_getspecific`, `setspecific` | 113.1, 112.9 | 4.2, 3.8 | 4.4, 4.1 | 4.4, 4.1 |
  | Lock pair, outer | 388.5 | 375.6 | 368.6 | 379.1 |
  | Lock pair, nested | 382.2 | 369.2 | 361.0 | 11.5 |

- **In the game (2026-12-18).** Mac mini M1, macOS 26.7.3, 1920x1080 fullscreen, VSync off,
  `AntiAliasingMode` 0, `SSAO` 0, `ShadowMode` 0, `DOF` 1, `EnablePostProcess` 1,
  `EnableTessellation` 1, `BestTextureFilter` 18, `UseMTGL` 1, frame rate overlay on. A is
  `d3f2083`, B is stage 3 (`391c703`), both with `tools/log-frame-times.rb --light`, which notes
  only the time of each presented frame. A fresh start for each run, at least 20 s after loading,
  then 60 s standing still. Average fps / 1% low:

  | Scene | A1 | B1 | B2 | A2 | B3 | A | B |
  |---|---|---|---|---|---|---|---|
  | Detroit - City Streets | 39.6 / 36.2 | 44.7 / 37.9 | (44.3 / 28.9) | 39.6 / 35.2 | 44.7 / 40.2 | 39.6 / 35.7 | 44.7 / 39.0 |
  | Sarif Industries, office | 92.3 / 76.8 | 97.6 / 79.7 | 97.6 / 76.5 | 92.4 / 76.5 | | 92.4 / 76.7 | 97.6 / 78.1 |

  **Detroit: 12.9% more frames, and a better 1% low** (25.3 to 22.4 ms per frame). **Sarif
  office: 5.6% more**; its 1% low is the same within the spread of the runs.
- Two captures had other work on the Mac (Podcasts, at one to two processors, for a few
  seconds). Detroit B2 is in brackets and not in the means; B3 replaces it. With B2, Detroit
  B is 44.6 / 35.7. Sarif A1 was captured again in the same session. Both are in the files,
  marked "disturbed". All numbers: `baseline/frametimes-2026-12-18.csv`; each frame:
  `baseline/frameintervals-2026-12-18.csv`.
- **Host calls**, Detroit, one run of B with the full log, per frame: 2,147
  `CGLLockContext` calls instead of 12,991, as expected from the 4,293
  `CGLSetCurrentContext` calls (two for each outer lock). All host calls: 56,848, against
  78,711 at stage 2 and 136,396 at the start. `glProgramEnvParameter4fvARB` is unchanged (15,892).
- **The blue picture PipeKnight sees** (office and Pause menu after the whole opening movie, on an
  M4 with macOS 15.7.7) did not appear here: a new game on stage 3, the movie not skipped, then the
  opening office, all in normal colour. The Pause menu was not checked: screen control cannot
  send keys to the game. The opening office, standing still, one 60 s capture on stage 3: 58.8 fps,
  1% low 45.5. It has no run without stage 3 to compare with. The "Sarif office" scene in the table is
  another room, later in the prologue.
- **Stage 3 stays.** The gain in Detroit, 2.9 ms a frame, is most of the 3.8 ms estimated over
  all threads. What is left at the top: `glProgramEnvParameter4fvARB` 15,892,
  `CGLSetCurrentContext` 4,293, `__isnanf` and `__isfinitef` 3,710 each,
  `glVertexAttribPointer` 3,593, `glProgramLocalParameters4fvEXT` 3,098, `sinf` and `cosf` 2,596.
  The four math functions are as simple to move to guest code as those of stage 2.

**PipeKnight's tests of these stages, and what we checked (2026-12-19).**

PipeKnight tested the stages on an M4 and went on from them, in `PipeKnight/mac-game-compatibility` (pull
requests 2 to 11). **That repository is private and PipeKnight asked that its findings stay there**, so this file
gives only our own checks and decisions. A local note has the details (see "How to pick this up").

- **Stage 3 has a fault, confirmed on this M1 with `391c703`.** PipeKnight found it. Take a context lock
  twice, then release it once by a way that does not go through the guest's count: `-[NSOpenGLContext unlock]`
  (the known limit), or `CGLUnlockContext` from `dlsym`, which was not known. The host lock is then free, and
  another thread can take the context while the first still holds it. PipeKnight's test program fails in both
  cases, and passes both with `MAC32_HOST_LOCKS=1`. Launcher 0.2.0 ships this engine.
- **No sign that the game does this.** Its program file has `CGLLockContext` and `CGLUnlockContext` only as imports,
  which are counted, and no `unlock` method name. The runs and play sessions showed no symptom. This is from reading the
  file, not a trace. But the fault is in generic code, so it must be corrected before stage 3 goes to upstream mac32.
- A context destroyed while locked, whose address a new context gets, was checked later that day: next paragraph.
- **No regular stutter in our data.** In the 10 one-minute captures of
  `baseline/frameintervals-2026-12-18.csv`, frames at least 10 ms over the median are rare and not periodic: at most 3 in
  a capture, except the disturbed Detroit B2 (14, nearly all in its last 4 s).
- **Public result:** PipeKnight's launcher will offer corrected nested locks for this game in Preview 35, off by default
  ([pull request 5](https://github.com/PipeKnight/mac32-game-launcher/pull/5), open on 2026-12-19). On the M4, opening office:
  117.0 to 125.3 fps.

**Stage 3 corrected (2026-12-19, fork `1e67a89`, branch `perf/host-calls`).** Our own change of about 50 lines; none of
PipeKnight's code is in it.

- **The second fault is real.** A thread locks a context twice and destroys it, and a new context gets the same address:
  the old count then matched the new context, and the thread's lock did not keep other threads out. On `391c703` this
  happened with contexts made by CGL, `NSOpenGLContext` and `NSOpenGLView`.
- **Unlocks that the guest does not count.** Before `CGLUnlockContext` from `dlsym`, `-[NSOpenGLContext unlock]` or
  `CGLDestroyContext`, the host gets the full depth: the missing locks are taken there, and the guest's count ends
  (`cgl_lock_to_host` in `src/pthread.c`). The AppKit method is replaced on the class, so `performSelector:` is covered.
- **Reused addresses.** A new context always gets a new handle (`hobj_renew` in `src/objc.m`), so an old count on any
  thread cannot match. This needs no list of threads.
- Limits: a thread that let a locked context be destroyed through AppKit sends all its later locks to the host (correct,
  but slow). Contexts that other system frameworks create are not covered.
- **Tests.** `cgl_mixed_unlock` and `cgl_context_reuse` are new. Both fail on `391c703`, and both pass there with
  `MAC32_HOST_LOCKS=1`. With the correction the self-test and all 82 programs pass, also with `MAC32_HOSTCALLS=1` and
  with `MAC32_HOST_LOCKS=1`; the three lock tests passed 20 times each. A trace showed that 55 of the 72 contexts of the
  reuse test had an address seen before.
- **Per call**, two engines alternated 4 times (`baseline/hostcalls-2026-12-19.csv`), median: an outer pair 378.9 ns
  before and 377.8 after, a nested pair 11.6 and 11.5. The guest code is the same.
- **In the game**, Detroit, A B B A, the settings of 2026-12-18, A is `391c703` and B is `1e67a89`. Average fps / 1% low:

  | A1 (disturbed) | B1 | B2 | A2 |
  |---|---|---|---|
  | 54.9 / 37.5 | 55.5 / 48.5 | 55.1 / 46.6 | 55.4 / 49.4 |

  **No loss that these runs can show.** The average is 55.3 for B, and 55.4 for the undisturbed A2. Two runs of one engine
  differed by 0.4 fps here, so a smaller change would not be seen. Podcasts took a processor for about 5 s in A1. The
  frame rate is higher than on 2026-12-18 because this is another save (slot 01, 2026-12-18 16:47:52), in a
  lighter place: do not compare the two days. Files: `baseline/frametimes-2026-12-19.csv` and
  `baseline/frameintervals-2026-12-19.csv`. The window starts 20 s after the last frame over 100 ms of the loading.
- Launcher 0.2.0 still has `391c703`. 0.3.0 has the correction (section M7).

#### The setting `TrackSharedFragmentShaderConstState` (2026-12-19, mac32 `1e67a89`)

The game has a setting that stops it from sending fragment constants again when they have not changed. PipeKnight found
it and offers it as an option (public: pull request 6 of `mac32-game-launcher`). It is an integer in
`HKEY_CURRENT_USER\Software\IndirectX\Direct3D\Config` of `Preferences Data`, and it is absent by default.

- **Detroit on this M1, off on on off**, same engine, slot 01 (2026-12-18 16:47:52), standing still, 60 s each.
  Average fps / 1% low:

  | off 1 | on 1 | on 2 | off 2 |
  |---|---|---|---|
  | 55.6 / 49.5 | 58.9 / 51.1 | 60.0 / 51.9 | 55.5 / 48.0 |

  **About 7% faster: 59.5 against 55.6 fps on average.** Runs with the same value differ by 0.1 and 1.1 fps. Both 1%
  lows are higher with it on, but they are too noisy for a number. Rows are in `baseline/frametimes-2026-12-19.csv`.
- **Calls**, one more run with it on: the game sent 8 fragment constants with `glProgramEnvParameter4fvARB` in the whole
  run, and none in the 1,500 frames counted. 952 calls per frame are left, all vertex constants. The earlier count of
  15,892 is from another save, so the two are not an exact pair. No run with it off was counted here.
- **Picture**: no difference seen in screenshots of the same view. Not checked: movement, other places, fights.
- The preferences were put back after these runs.
- **First play from the launcher with Faster drawing on** (2026-12-19, session 193310, under 2 minutes, mac32 `1e67a89`):
  the player saw nothing wrong. The log has no kind of fault line that the two sessions before it lack.
- **Second play, same engine and option** (session 201303, about 8 minutes): the player went further and reports no
  issues. The log has no new kind of line, and the game wrote three saves. Which places and whether there was a fight
  were not noted.

#### The setting `TrackSharedVertexShaderConstState` (2026-12-19, mac32 `1e67a89`): no useful gain

The same kind of setting for vertex constants, in the same key, also absent by default. The fragment setting was 1 in all
runs. Order off on on off. The street save was gone, so this is slot 01 of 2026-12-19 20:21:11, a room in the
Downtown Apartments: much lighter than the street, so do not compare the two. Average fps / 1% low:

| off 1 | on 1 | on 2 | off 2 |
|---|---|---|---|
| 89.7 / 79.5 | 90.0 / 78.9 | 90.5 / 79.5 | 90.0 / 79.0 |

- **90.3 against 89.8 fps, about 0.5%.** That is the size of the difference between two runs with the same value.
- The setting works: with it on, 3 vertex constants per frame are left for `glProgramEnvParameter4fvARB`. The count with it off
  was not taken in this room (952 in the street).
- The picture was the same in screenshots. Not tried in the street, where more calls could be saved.
- The window is the 60 s that end 8 s before the end of the log, for all four runs. The usual rule failed here: in two runs
  one frame of about 155 ms, 26 s after the loading, moved the window into the quit prompt.
- Decision: not offered in the launcher. `TrackVertexShaderConstState` was not tried.

## How to pick this up (written 2026-12-11, updated 2026-12-27)

**The aim is the player's playthrough on this Mac in January 2027** (design document, M8). Start at step 1 of
"What to do next". For news about faults in our code, look at PipeKnight's work; several results a day are normal:

    gh pr list -R PipeKnight/mac-game-compatibility --state all
    gh pr list -R PipeKnight/mac32-game-launcher --state all

The first repository is private (we have access). What we took from it on 2026-12-19 is in
`private-notes/mac-game-compatibility.md`, on this Mac only and ignored by git. Read it first. Do not copy its
results into this repository or the fork without PipeKnight's agreement.

### State

- M0 to M5 are done (2026-12-13). The first mission is complete (on `f185c83`), and
  on `8d8f136` its save loads after a relaunch (session 194552). The launcher starts
  the game, also with no preferences file (problem 9, launcher `305c0b0`), and reports
  clean exits for in-game Quit and Command-Q; Command-Q then cancel goes on. M6
  goes on: group 1, the test harness, was merged upstream on 2026-12-26 (pull request 2), and
  pull request 22 has the first part of group 3 (see `upstream-plan.md`).
  M7, a release for other users: 0.1.0 to 0.6.6 are published as pre-releases (section M7
  above). It stays open until a person with another Mac gets it running.
- `launcher/runtime.conf` pins mac32 `ddc8582` (2026-12-27), released in 0.6.6. The app in
  `build/` has it and calls itself 0.6.6. Release 0.6.5 has `3b0d84a`; 0.6.4 has `4973fc4`; 0.6.3 has `67a77b9`; 0.6.2 has `dc952d3`; 0.6.1 has `399359c`; 0.6.0 has `79bb82b`; 0.5.0 has `3cf5fb5`; 0.4.0 has `d6c6470`;
  0.3.0 has `1e67a89`; 0.2.0 has `391c703` and 0.1.0 has `eb66515`. The earlier
  corrections are checked in the game: `453e3f4` (tutorial videos, problem 8),
  `b01b28a` (the cursor survives a mode switch), `0fb530c` (`GetDialogWindow`, first
  run), `8d8f136` (no arrow in windowed play after an app switch, problem 6) and
  `eb66515` (CGFloat arguments; the frame rate overlay draws). Then came stages 1 to 3 of "Fewer host
  calls" and the thread key fix, and the work of 2026-12-19 and 2026-12-20 (sections below). `make test` passes, with 94 results. Stage 3 in 0.2.0 has a fault with no
  symptom in the game, corrected in `1e67a89`; `MAC32_HOST_LOCKS=1` avoids it. The fork also has the branch
  `test-harness` (group 1, pushed, pull request 2).
- The launcher has a **Show frame rate** checkbox (2026-12-14). It is off in the player's launcher since 2026-12-20, because the
  display costs about 12 fps in the street. **Faster drawing** is on.
- Saves used for measuring, not to be overwritten: slot 03 (busy Detroit street, standing still) and slot 04 (in the subway, near
  the exit). Backups are next to the one named below: `dxhr-backup-2026-12-20-subway` has both.
- Open problems: 4 (one hang during the intro movies) and 7 (one crash at start),
  each seen once. Performance is measured above.
- Preferences in use (2026-12-18): 1920x1080 fullscreen, VSync off, `AntiAliasingMode` 0, `SSAO` 0,
  `ShadowMode` 0, `UseMTGL` 1. Older copies are next to the file (`Preferences Data.real`,
  `Preferences Data.before-*`). A backup of the saves and preferences from before the runs of
  2026-12-18 is in `~/Library/Application Support/Feral Interactive/dxhr-backup-2026-12-18`.
- Each rebuild of the launcher has a new ad hoc signature, so macOS asks again about
  the local network at the first start (see problem 9).

**A profile of a busy street with the fragment setting on (2026-12-19, mac32 `1e67a89`).**

- The scene: the player's save in slot 03, "Detroit - City Streets", 22:12:26, on 2nd Street. A copy of the saves is in
  `~/Library/Application Support/Feral Interactive/dxhr-backup-2026-12-19-street`. Standing still: 44.7 fps, median 22.3 ms.
  This is a heavier view than the earlier street runs; do not compare the two.
- **The processor sets the frame rate, not the GPU:** the GPU is 48% busy. All threads of the game together use about 2.1 cores,
  and no thread is busy all the time; the main thread runs 46% of the time.
- **How:** a sampler inside a scratch engine (a thread that stops each other thread for a moment and reads its x86 registers).
  Apple's `sample` and Time Profiler cannot name the game's functions: for the running function they give addresses in
  Rosetta's translated code. The sampler gave 54, 18 and 27% for three loops that took 55, 18 and 27% of the processor time.
- **Processor time:** game code at least 36%, spread thin (no single address above 1%); OpenGL, Metal and the driver about 29%;
  the switch between 32 and 64 bits and the guest fast paths 9%; mac32's own host code 2%.
- **The largest single cost is a wait that mac32 causes.** For each `glMapBuffer` the engine asked GL for the size of the
  buffer (`glGetBufferParameteriv`). With `UseMTGL` 1, GL answers only after its own thread has worked through its queue. The main
  thread spends about 25% of its time there. In a counting run, 6 calls per frame took 5.4 ms of a 24.5 ms frame.
  `glMapBuffer` itself does not wait. A program on an old Mac did not make this query.
- **The change:** fork `master`, `cfbe460`. The engine remembers the size,
  the flush mode and the bound buffer (`src/gl_buffers.c`), and asks GL only when it is not certain.
  `MAC32_GL_BUFFERS=0` asks as before; `check` compares each answer with GL's and stops at a difference.
  Test `gl_buffer_state` passes on the old and the new engine; with `check` it finds all seven faults that were put in on
  purpose. All 84 test programs pass in the three modes.
- **Result in Detroit, about 8% more** (slot 03, `cfbe460`, 60 s each, the four runs at the same time after the start):

  | `MAC32_GL_BUFFERS` | Average fps | 1% low | Median |
  |---|---|---|---|
  | 0 | 44.9 | 40.8 | 22.31 ms |
  | 1 | 48.4 | 45.0 | 20.76 ms |
  | 1 | 48.4 | 45.1 | 20.75 ms |
  | 0 | 44.8 | 40.7 | 22.34 ms |

  Runs with the same value agree within 0.1 fps. The frame is 1.6 ms shorter, of the 5.4 ms that the calls took: something else
  then holds the frame up; what it is was not measured.
- **Check run:** with `check`, the start, the loading, the street and two turns of the camera (12,679 frames) gave no difference from
  GL's own answers. Same picture in the screenshots, no new kinds of log lines. Not tested: normal play, other levels.
- Data: `baseline/profile-street-2026-12-19.csv`. `baseline/frameintervals-gl-buffers-2026-12-19.csv` has the frame times of these
  four runs. `baseline/frameintervals-shared-fragment-2026-12-19.csv` has the single frame
  times of the four fragment setting runs.

**A freeze once a minute, found in a play session and removed (2026-12-20, mac32 `25de864`).**

- **Found** in the player's 50-minute session on `cfbe460`. macOS logs one line for each frame that mac32 shows
  (`SLSGetDisplaysWithOpenGLDisplayMask`, process `mac32`, in `/usr/bin/log show`; in zsh `log` alone is another command). The
  count agrees with our frame log within 0.05 fps in the timed runs, so any session of the last days can be measured afterwards.
- **The freeze:** from the fifth minute after the start, about 0.3 s every 60 s, and about 0.15 s just before it in every second
  minute: 17.5 s in that session. Older sessions (`391c703`, `1e67a89`) have it too. Our timed runs lasted about
  195 s and ended before it starts.
- **Cause:** the game checks its own code signature (`SecCodeCopySelf`, `SecCodeCheckValidity`) on its main thread, two times
  in a row each minute and a third time every second minute. Each check hashes the whole executable: about 50 ms in a run
  standing still, about 145 ms in the play session. Why play makes it slower is not known; starting it from an app does not.
- **The change:** `src/code_checks.m`. A check that passed is used again while no file of the game has changed (size,
  times and identity of each file). The real check runs on another thread; if it fails, the next call does it in full and returns that
  answer. Failures are never used again, so the three checks in `main`, which fail (`errSecCSReqFailed`), are as before.
  `MAC32_CODE_CHECKS=0` does every check in full.
- **Tests:** `code_check_reuse`, also in a signed bundle where it changes a signed file. It finds four faults put in on purpose.
  `make test` passes.
- **In the game**, 10 minutes 40 s of play: at each minute mark the checks take about 2 ms each, and the longest frame nearby is 7 to 24 ms,
  like its neighbours. Normal exit, no new kinds of log lines except the fix's own.
- The game also checks when the player comes back from another application; those stops of several seconds are the pause while away.
- Data: `baseline/signature-checks-2026-12-20.csv` (the rows with long frames in the first five minutes of the play run are those pauses).

**The game's frame rate display is expensive, and two faults in the buffer sizes are fixed (2026-12-20, mac32 `d6c6470`).**

- **The faults** (`cfbe460` and `25de864`), both found by PipeKnight: a remembered size stayed when the storage was replaced through a
  target that we do not follow, and a deleted buffer that was still bound somewhere was taken for the new buffer with its name. Neither
  was seen in the game. Test `gl_buffer_identity` fails on `cfbe460` and passes on `d6c6470`, also with `check`.
- **Detroit, slot 03, frame rate display off** (`ShowPerformanceStats` 0), 60 s each, same procedure as on 2026-12-19:

  | `MAC32_GL_BUFFERS` | Average fps | 1% low | Median |
  |---|---|---|---|
  | 0 | 56.4 | 50.0 | 17.68 ms |
  | 1 | 57.8 | 51.8 | 17.26 ms |
  | 1 | 57.7 | 51.8 | 17.30 ms |
  | 0 | 56.3 | 49.4 | 17.72 ms |

- With the display off, remembering the buffer sizes gives about 2.4%, not 8%: most of the waits came from the display itself.
- **With the display on, the same scene gave 48.4 fps** (2026-12-19, `cfbe460`, value 1), so turning it off gives about 19%. The two sets
  are from different days and commits; there was no run with the display on between these four.
- The runs of 2026-12-19 had the display on; for older runs it was not checked. Measure with it off from now on; the
  frame log and the macOS log line (section above) do not need it.
- Data: `baseline/frameintervals-display-off-2026-12-20.csv`.

**The same street again, frame rate display off (2026-12-20, mac32 `d6c6470`): the job threads set the frame rate.**

- Slot 03, standing still, same sampler as on 2026-12-19, plus a counting run. 57.5 fps before the sampling, 55.6 during it. The
  counting run is slower (20.2 ms a frame), so use its counts, and its times only to compare calls.
- **The frame is held up by one chain of work on the job threads**, the one that sends the drawing to OpenGL. In 89.6% of the samples
  a job thread runs, mostly exactly one. In almost all of the rest (71 of 76 samples) that chain is stopped inside `glTexSubImage2D`.
  The other stages have room: main thread 68%, OpenGL's threads 85%, GPU 58%.
- **The largest single wait is now one `glTexSubImage2D` call per frame:** 9.7% of the time, 1.3 to 1.7 ms a frame. OpenGL does not copy
  the pixels but waits for its own thread (`dispatch_sync`), and no other job runs meanwhile. Here the game makes the call; mac32 only passes it on.
- **The old wait is gone:** `glMapBuffer` takes 0.003 ms a frame, and is called 2 times, not 6 (the display made the other 4).
- **The switch between 32 and 64 bits** is 13.6% of the job threads' samples and 11.3% of the main thread's. On the job threads about a third of
  it is the acquire and release of the OpenGL context (lock, set, clear, unlock: 10,034 calls a frame); most of the rest is small OpenGL calls.
- On the main thread about a third of it is `__isnanf` and `__isfinitef`. The main thread waits 29% of the time, so moving them to guest code
  should give little.
- OpenGL's threads are at 85%, so the job chain cannot gain more than about 15% before they set the limit.
- Data: `baseline/profile-street-2026-12-20.csv`.

**The wait in `glTexSubImage2D` is gone: about 6.6% more in Detroit (2026-12-20, mac32 `3205155`).**

- **The change** (`src/gl_buffers.c`): the engine copies the pixels to a pixel buffer of its own and uploads from there, so OpenGL does not
  make the caller wait for its thread. It remembers the `glPixelStorei` values, because asking OpenGL for them waits too.
  `MAC32_GL_UPLOADS=0` passes the call on as before. It also does so without the multithreaded OpenGL engine, for formats it does not know,
  above 16 MB, and when the program uses its own pixel buffer, its own buffer names or (until `3cf5fb5`) client storage.
- The upload in the street is one of 256 x 128, BGRA, 8 bits a channel.
- **Slot 03, standing still, frame rate display off**, 60 s each, same engine, in this order:

  | `MAC32_GL_UPLOADS` | Average fps | 1% low | Median |
  |---|---|---|---|
  | 0 | 57.8 | 51.9 | 17.28 ms |
  | 1 | 61.6 | 54.9 | 16.19 ms |
  | 1 | 61.6 | 54.8 | 16.18 ms |
  | 0 | 57.9 | 51.6 | 17.24 ms |

  The frame is 1.1 ms shorter, of the 1.3 to 1.7 ms that the wait took.
- **Tests:** `gl_texture_upload` (layouts, formats, refused values, other contexts, memory next to pages that cannot be read); it finds
  eight faults put in on purpose. `make test` passes. In a separate program the pixels were the same as without the buffer in 21 formats.
- Same picture in the screenshots, no new kinds of log lines except the change's own. Not tested: normal play, other levels.
- Data: `baseline/frameintervals-gl-uploads-2026-12-20.csv`.
- **It was not active in the first play session with it** (session 100733, 22 minutes, frame rate display on): the log has no line about
  the pixel buffer. The session was clean, but it tests only the rest of the engine. One texture with client storage
  (`GL_UNPACK_CLIENT_STORAGE_APPLE`) turned the buffered uploads off for the whole run. That this was the reason follows from
  elimination: the timed runs had the display off, and in a run with it off the game never sets client storage.
- **Corrected in mac32 `3cf5fb5`**: that exception is gone. With client storage, an upload from a buffer gives the
  same texture and the same program memory. The log now says why an upload is not buffered; the test suite checks that these are.
- Two runs with `3cf5fb5`, slot 03, 60 s each: active in both. Display off 61.2 fps (1% low 54.6), as in the runs above; display on 49.5 (42.8).
  There was no run with the display on and the uploads off on this engine.
- Not buffered: the 1280 x 720 frames of the movies (format `GL_YCBCR_422_APPLE`).
- **First play session with it active** (session 125603, 33 minutes, `3cf5fb5`, frame rate display off): the log has the pixel buffer
  line. No crash reports, no new log kinds, no graphical faults seen. 10 s blocks after loading: median 86 fps, 10th percentile 63
  (session 100733, display on: 69 and 50; the display alone costs about 12 fps in the street, and the places differ, so this is not a measure
  of the change). 2.9 frames over 0.1 s a minute, as before. The "occasional slowdowns" are bursts of 20 frames of 150 to 530 ms over
  about 11 s; there were two here (13:07, 13:11) and two in session 100733 (10:18, 10:23), so they come from something else (next section).

**Small OpenGL calls in groups: no gain in the street, because OpenGL is now the limit (2026-12-22, fork branch `perf/call-queue`, not merged).**

- **The change** (`aaa60f0`, local branch): eight kinds of small calls (set and clear the context, vertex attribute pointers, program parameters,
  texture, buffer and program bindings) wait in 32-bit code, and the next call that needs the host runs them first, in order.
  `MAC32_GL_QUEUE=0` turns it off, 1 is for the context calls only. The commit before it, `3369014`, makes the crash history cheaper: about 11 ns (8%) less per host call.
- **By itself it works:** lock, set, seven calls, unlock and clear took 1,646 ns before and 841 after, about 89 ns less for each call that waits (`tools/callcost.c`).
- **Tests:** all 97 checks pass with the queue at 0, 1 and 2. The new `call_queue` finds the five faults put in on purpose that give wrong results.
  With `MAC32_HOSTCALLS=1`, `sort_order` fails, as it did before this change: that switch selects the old sort.
- **Slot 03, standing still, frame rate display off**, 60 s each, one engine, in this order:

  | `MAC32_GL_QUEUE` | Average fps | 1% low | Median |
  |---|---|---|---|
  | 0 | 62.4 | 57.4 | 16.01 ms |
  | 2 | 62.4 | 56.3 | 16.00 ms |
  | 2 | 60.9 | 54.5 | 16.39 ms |
  | 0 | 62.0 | 54.8 | 16.09 ms |

  In the third run the save was loaded twice, because the mouse had moved. The rule was: keep it if both runs with it are at least 1 fps faster. **Not kept.**
- **Why:** after the timed minute, 20 s of thread samples in runs 3 (queue on) and 4 (off):

  | | Queue on | Queue off |
  |---|---|---|
  | OpenGL's worker runs | 99.7% of the time | 99.1% |
  | At least one job thread runs | 86.7% | 98.8% |
  | Processor use of the job threads | 105% | 117% |
  | GPU | 57% | 58% |

  The job threads do about 1.7 ms less work a frame, close to the 1.6 ms expected. But OpenGL's worker (`gleCmdProcessor`, `UseMTGL` 1) has no time
  left, so nothing gets faster. On 2026-12-20 OpenGL's threads were at 85%. The faster texture upload since then probably used that room.
- So less work on the job threads or the main thread cannot raise the frame rate here. It could in a scene where they are the limit; that was not measured.
- What the worker does (run 3, share of its samples): draw calls about 36%, `glBlitFramebuffer` 11%, `glProgramLocalParameters4fvEXT` 6%.
  37% of the samples have no readable stack, so the true shares may be higher.
  **The cause was our sampler** (found by PipeKnight, pull requests 54 and 57; checked here 2026-12-23): it cut the frame pointer to 32 bits for all
  code below 4 GB, but OpenGL also runs 64-bit code between `0xf0000000` and 4 GB. Every unreadable sample of the workers is one address in
  that range: 2,766 of 2,766 in run 3, 3,024 of 3,024 in run 4. Corrected in `tools/sample-guest.c`: in a test program with such code, the
  caller is found in 981 of 981 samples (0 before). `tools/worker-shares.rb` prints the shares. These two recordings cannot be repaired.
- Data: `baseline/frameintervals-call-queue-2026-12-22.csv`, `baseline/threads-call-queue-2026-12-22.csv`.

### Safer texture uploads, and what a street frame asks of OpenGL (2026-12-23)

- **mac32 branch `fix/upload-bounds`** (local, `7e70e40`, `e119c01`, `dc952d3`; reported by PipeKnight, pull requests 27, 45 and 49):
  an upload whose row length is below its width goes to OpenGL as it is (before, the copy ran past our buffer and OpenGL refused the upload);
  OpenGL is asked once whether each upload buffer has its size, one buffer for each power of two; `HIGetMousePosition` returns its point.
  None of the three was seen as a fault in the game. All 96 test results pass.
- **No change in speed.** Slot 03, standing still, frame rate display off, 60 s each, in this order:

  | Engine | Average fps | 1% low | Median |
  |---|---|---|---|
  | `399359c` | 60.4 | 45.5 | 16.48 ms |
  | `dc952d3` | 60.7 | 46.2 | 16.39 ms |
  | `dc952d3` | 60.5 | 45.6 | 16.45 ms |
  | `399359c` | 60.6 | 50.6 | 16.41 ms |

- **What OpenGL's workers do**, with the corrected sampler (four runs, share of their samples; no unreadable stacks): draw calls 68 to 69%,
  `glBlitFramebuffer` 10%, `glProgramLocalParameters4fvEXT` 5 to 6%. A worker runs 93 to 96% of the time (99% on 2026-12-22).
- **A counting run** (`dc952d3` with counters, 1,310 frames, `MAC32_GL_BUFFERS=check` found no difference), per frame:
  - 2,122 draw calls. 575 have the arguments of the draw before, but only 2 follow it directly.
  - 7 framebuffer copies, all 1920 x 1080. None repeats the one before without a draw or another target between, so none can simply be left out.
  - 1,856 environment vectors, 1,853 of them with the value already there. The setting for shared vertex constants removes these (about 0.5%, see above).
  - **353,000 local parameter vectors (5.7 MB) in 2,802 calls, 126 a call. 93% have the value that the program already has.** Whole calls are
    rarely the same; most of each call is. Sending only the part that changed would leave the picture as it is. What it would save is not measured:
    the calls are only 5 to 6% of the workers' time, but the draw calls may also spend time on passing these values on.
- **Sending only the changed vectors makes OpenGL's worker cheaper, in a test program** (`tools/local-params.c`, M1, no game: the draws, binds and parameter
  calls of a street frame, 9 of 126 vectors new in each call, almost no work for the GPU). Two runs agree within 0.1 ms. First run, ms per frame:

  | Sent | Changed vectors together: whole frame, caller, worker | Changed vectors spread out: the same |
  |---|---|---|
  | All, as the game does | 4.60, 0.73, 4.76 | 4.60, 0.73, 4.76 |
  | First to last changed | 3.78, 0.98, 3.66 | 4.49, 1.13, 4.66 |
  | Each changed run | 3.80, 1.12, 3.66 | 4.00, 1.86, 4.04 |
  | Nothing (the limit) | 2.02, 1.01, 1.27 | 2.02, 1.01, 1.26 |

  The picture is the same in all modes that send. So the worker saves 0.7 to 1.1 ms a frame, and the calling threads do 0.3 to 1.1 ms more. In the street
  (16.4 ms a frame, worker 93 to 96% busy) that is at most 4 to 7%, and less if the job threads become the limit.
  A second counting run in slot 03 (1,451 frames): all writes to a program come from one context, although several threads take turns. The changed vectors
  lie close together: joined over gaps of up to 4, 36,000 vectors in 3,420 calls a frame would do, instead of 353,000 in 2,853.
- **In the fork: `4ecc0ec`** (local branch `perf/local-params`, on top of `fix/upload-bounds`). `src/gl_params.c` keeps the values of each program and sends
  only what changed; the first call after another context wrote goes out whole. `MAC32_GL_PARAMS=0` turns it off, `check` compares with OpenGL.
  `tests/gl_program_params.c` catches three faults put in on purpose. All 100 test results pass.
- **In the game it is slower, so it is not merged.** Slot 03, one engine, `MAC32_GL_PARAMS` 0/1/1/0:

  | Run | Setting | Mean fps | 1% low | Median frame | Worker active | Local parameters, share of the worker |
  |---|---|---|---|---|---|---|
  | 1 | off | 60.7 | 45.7 | 16.39 ms | 95.4% | 5.3% |
  | 2 | on | 59.5 | 51.3 | 16.75 ms | 88.0% | 1.6% |
  | 3 | on | 59.5 | 51.6 | 16.77 ms | 87.6% | 1.3% |
  | 4 | off | 60.7 | 52.4 | 16.42 ms | 95.0% | 5.5% |

  The worker does have less to do, but the frame takes 0.35 ms longer. Likely reason, not proven: the comparison runs on the threads that make
  the calls (2 to 3% of the samples of several of them), and these now set the frame rate. The 1% low differs as much between the two runs without
  it, so it says nothing. The pictures looked the same. The planned run with `check` was left out, since the change is dropped: its values were
  compared with OpenGL only in the test, not in the game.
- Data: `baseline/frameintervals-upload-checks-2026-12-23.csv`, `baseline/gl-counts-street-2026-12-23.csv`,
  `baseline/frameintervals-local-params-2026-12-23.csv` (`changed_only`: the value of `MAC32_GL_PARAMS`).

### The call queue and the changed parameters together: 6% more in the street (2026-12-26)

- **Each alone gave no gain** (sections above): the queue frees the job threads while OpenGL's worker is full, and the parameter change frees the worker
  but loads the job threads. Together both sides have less to do.
- **mac32 branch `perf/queue-and-params`** (`3b0d84a`, now in `master`, on `4973fc4`): the two changes, with
  - **the comparison four vectors at a time.** One at a time took 0.64 ms a street frame in a test program, four at a time 0.24 ms. The difference is about the
    0.35 ms that the parameter change lost in the game on 2026-12-23;
  - **errno left alone by calls that waited**, since the program may have written it after it made them.
- **Tests:** all 106 results pass. `call_queue` also checks errno, `gl_program_params` one changed number at each of the 256 places. Four faults put in on purpose are
  found (two in the comparison, two in errno).
- **Slot 03, standing still, frame rate display off**, 60 s each, one engine, in this order:

  | Run | `MAC32_GL_QUEUE`, `MAC32_GL_PARAMS` | Mean fps | 1% low | Median frame | Worker active | Local parameters, share of the worker | GPU |
  |---|---|---|---|---|---|---|---|
  | 1 | 0, 0 | 62.2 | 54.9 | 16.05 ms | 97.7% | 5.8% | 58% |
  | 2 | 2, 1 | 66.2 | 59.5 | 15.09 ms | 98.1% | 1.7% | 63% |
  | 3 | 2, 1 | 66.0 | 59.2 | 15.13 ms | 97.9% | 1.7% | 62% |
  | 4 | 0, 0 | 62.2 | 55.1 | 16.03 ms | 97.2% | 5.7% | 58% |

  3.9 fps more (6.3%), and 0.9 ms less a frame. Same picture and sound level, no crash report, no new kinds of log message except the changes' own.
- **A fifth run with `MAC32_GL_PARAMS=check`** in the same street: no difference from OpenGL's values, in all of the first 5,000 calls and one in 101 after that.
- **The worker is still the limit**, at 98%: draw calls are now 73% of its samples, `glBlitFramebuffer` 10%, local parameters 2%.
- **Not tested:** long play, the speed in other places, and which of the two parts does how much now.
- Data: `baseline/frameintervals-queue-and-params-2026-12-26.csv`.

### Each thread has its own errno (2026-12-26)

- **The fault, found by PipeKnight** (DiRT 3 launcher 0.8.1, `c6f10c78`): `__error()` gave all threads one word, and copied the host's errno over it at each call.
  A program that clears errno, reads 0 bytes and looks again could see an old error, and take the end of a file for a failed read. In DiRT 3 this silenced voices.
- **In this game:** `libfmodex.dylib` has the same Vorbis code (`0x97e8a`), but the sounds are FSB4 banks, and a 5.5 GB sample of the data had no
  "vorbis". Three threads ask for errno during the start. No symptom was known, and none was seen to change.
- **mac32 `67a77b9`:** the word is above each thread's guest stack, and each host call takes it from there and puts it back. `tests/thread_errno.c` fails on `dc952d3`
  (exit 3). All 97 test results pass.
- **Cost per host call** (`tools/callcost.c`, 8 alternated runs, M1): a first version, with its own thread-local variable, cost 15 ns more, or 31 ns on a thread that had
  used errno. With the address in one structure with the recent calls of the crash report, a call costs 9 ns less than before, or 4 ns more.
- **In the street** (slot 03, standing still, frame rate display off):

  | Run | Engine | fps | 1% low | Median frame |
  |---|---|---|---|---|
  | 1 | `dc952d3` | 61.5 | 54.0 | 16.24 ms |
  | 2 | `67a77b9` | 62.3 | 55.6 | 16.02 ms |
  | 3 | `67a77b9` | 62.3 | 56.1 | 16.02 ms |
  | 4 | `dc952d3` | 61.4 | 56.9 | 16.28 ms |

- **Sound**, measured in the callback that fills the output: the same level in all four runs (RMS 0.025, 0.025, 0.025, 0.025), no silent second in the street. This shows that
  the sound is there, not that each voice is.
- Known limit: a value that a callback writes to errno with no host call after it is lost. Corrected in mac32 `4f40f38`, next section.
- Data: `baseline/frameintervals-errno-2026-12-26.csv`.

### Upstream merged into the fork, and the errno of a callback (2026-12-26)

- **The errno of a callback, mac32 `4f40f38`:** when a host function calls back into the game, `gcallv` hands errno over on the way in and on the way
  back, so that the last write of the callback stays. Thanks to PipeKnight, who reproduced the case. `tests/callback_errno.c` fails on `67a77b9`. A host call costs
  the same; a callback costs 13 ns more, or 31 ns on a thread that has used errno. In the street, old, new, new, old: 61.8, 62.3, 62.3, 62.4 fps.
  What is left: when a thread calls `__error()` for the first time inside a callback, a later error of the outer host function is not seen. Corrected in
  `a7992e0`, section "errno first used in a callback".
- **The merge, mac32 `4973fc4`:** upstream was 33 commits ahead of the common base (`dcfed5b`), now none. 10 files had conflicts. Both sides had some of the same functions: the
  wide number and character functions, `localeconv`, the `_l` variants and `FSGetCatalogInfo` are now upstream's; `FSSetCatalogInfo` is ours, because upstream's
  accepts only the Finder info. FSSpec records are made and read in one place, `src/file_manager.c`.
- **What it brings:** more than 256 Objective-C classes, no `+initialize` while an image loads, the last OpenGL context stays valid, and a build with
  Xcode 27 (not tried here). **For this game** no effect is known: its log has 53 classes, and no saved log shows the use of the last context.
- **Tests:** all 99 results pass. `mac32 check --all` gives the same missing functions for the game as before.
- **Cost** (`tools/callcost.c`, OpenGL part, 8 alternated runs, M1): 144.3 ns for a single call, against 143.9 and 145.9 ns for the old engine measured twice.
  `CGLSetCurrentContext` costs about 5 ns more, because the context is now retained.
- **In the street** (slot 03, standing still, frame rate display off):

  | Run | Engine | fps | 1% low | Median frame |
  |---|---|---|---|---|
  | 1 | `67a77b9` | 61.8 | 55.2 | 16.15 ms |
  | 2 | `4973fc4` | 62.3 | 55.5 | 16.02 ms |
  | 3 | `4973fc4` | 61.8 | 49.6 | 16.13 ms |
  | 4 | `67a77b9` | 61.8 | 48.7 | 16.12 ms |

  The sound level is the same in all four (RMS 0.025), there is no new kind of log message, and the game quit cleanly each time.
- Data: `baseline/frameintervals-callback-errno-2026-12-26.csv` (the engine `3dbd52a` there is `4f40f38` with another commit message) and
  `baseline/frameintervals-upstream-merge-2026-12-26.csv`.

### The comparison of four vectors without a loop (2026-12-27)

- **mac32 `b48781b`** (local `master`, not in a release): clang at the Makefile's `-O1` kept the inner loop of `same4`, which compares the local parameters four
  vectors at a time. One `#pragma clang loop unroll(full)` removes it. Found by PipeKnight. Checked in the compiled code with Xcode 26.2 (the one for releases) and 27.3.
- **In the street** (slot 03, standing still, frame rate display off, queue and parameters on as in 0.6.5), 60 s each:

  | Run | Pragma | Mean fps | 1% low | Median frame | 99th percentile |
  |---|---|---|---|---|---|
  | 1 | off | 65.9 | 50.1 | 15.11 ms | 15.86 ms |
  | 2 | on | 66.3 | 50.2 | 15.03 ms | 15.62 ms |
  | 3 | on | 66.3 | 49.8 | 15.03 ms | 15.62 ms |
  | 4 | off | 65.8 | 51.0 | 15.16 ms | 15.70 ms |

  0.4 fps more (0.6%), about 0.1 ms a frame. Both runs with it are faster than both without, and the difference is larger than between two runs of one engine. Too small
  to notice in play; kept because it is one line.
- **One frame of 145 to 153 ms in each run**, 117.5 to 117.7 s after the start of the frame log, with both engines. It decides the 1% low, which is why that is lower than on
  2026-12-26. The cause was not traced. The runs were too short to show whether it comes again.
- **Tests:** all 106 results pass. The saves did not change.
- One more run is not counted: a click was lost and the game stayed in the menu. Hold the button for a moment.
- Data: `baseline/frameintervals-unroll-2026-12-27.csv` (`b48781b` has the code of the engine that ran).

### errno first used in a callback (2026-12-27)

- **The fault, found by PipeKnight:** a thread has no errno of the program until it calls `__error()`. If it does that for the first time inside a callback, the host function
  does not get what the callback wrote, so its next callback sees an old value, and the program does not see an error that the host function has after the callback.
  No symptom in this game is known.
- **mac32 `a7992e0`** (merged into `master` as `ddc8582`): `gcallv` and `dispatch` look again when the callback or the call returns. Calls that waited in the
  queue still leave errno alone. `tests/callback_errno_first.c` uses `scandir`; it fails on `3b0d84a` in both ways. All 107 test results pass.
- **Cost** (`tools/errnocost.c`, M1, no game, 20 rounds with the order changed, median of the differences in the same round). "Noise" is a second copy of the old engine:

  | Call | Thread has used errno | Before | Change | Noise |
  |---|---|---|---|---|
  | `getpid` | no | 99.7 ns | +0.7 ns | +0.1 ns |
  | `CGLGetCurrentContext` | no | 110.1 ns | +2.3 ns | 0.0 ns |
  | `pthread_once` with a callback | no | 260.1 ns | +2.8 ns | +0.5 ns |
  | `getpid` | yes | 112.4 ns | +0.5 ns | -0.3 ns |
  | `CGLGetCurrentContext` | yes | 121.7 ns | +1.6 ns | +0.1 ns |
  | `pthread_once` with a callback | yes | 283.5 ns | -2.1 ns | +0.7 ns |

  So 0.5 to 2.3 ns more for a host call, at most about 2%. That is small but real: 16 to 19 of the 20 rounds were slower. The callback that got faster does less new work than
  the others, but why it is faster is not known; the place of the code in memory can do that. Its effect on the frame rate was not measured.
- **Decision:** worth having, because a wrong errno is hard to find later and the cost is small. It is in 0.6.6 with `b48781b`, meant as the last version before the playthrough.
- Data: `baseline/hostcalls-errno-first-use-2026-12-27.csv`.

### The slowdown bursts: work of the main game thread (2026-12-20)

- **Not one-off work.** The two long bursts of session 125603 have the same frame times one by one (338, 336, 229, 534, 170 ms and 335, 336, 229,
  531, 172 ms), four minutes apart. So no shader compiling or first translation; the compiler and Rosetta's daemon also used almost no time.
- Session 220013 (0.5.0, display off): `sample`, 2 s at 5 ms, started by the slow frames themselves; six bursts. The player left the
  subway at 22:06:54: about 4 s, frames of 0.14 to 0.85 s. Disk reads differ (up to 24 MB/s, one burst without any), so the disk is not the main cause.
- In the three bursts looked at by thread, the game's `WinMain` thread runs in 79 to 90% of the samples. The job threads mostly wait.
- Share of that thread in our runtime, over the six bursts: `qsort` 1 to 25% (8% at the subway exit), host calls 8 to 22%, `glMapBuffer` 6 to 10%.
  Rosetta hides the game's own functions here, so the rest is not split up.
- `qsort` was a shell sort on the host, with two mode switches for each comparison. **mac32 `0a38bb2`** does it in
  32-bit code: 10,000 elements of 16 bytes in 1.3 ms instead of 35 ms, equal elements in the same order as the system's `qsort`. In use in the sessions of 22:17, 22:23 and 22:36, without a new kind of log message.
- **Sorting is not the cause at the subway exit.** Timed in the game (session at 22:17): 2 ms of `qsort` in an exit with frames of 0.2 s (new sort),
  14 ms in another (old sort). The 8% above came from `sample`, which gave too much. Not timed in one of the 11 s bursts.
- **The cause there: questions about strings.** A run that counts the host calls (22:23, five slow stretches in and out of the subway,
  0.7 to 2 s, longest frames 0.23 to 0.36 s): `CFStringGetLength` 1.6 to 2.1 million times a second (about 7,000 in the 5 s before), and
  `CFStringCompareWithOptions` 0.4 to 0.5 million. The game's comparison function at `0xb1d120` asks for four lengths, then compares; probably a
  search for file names. At 158 and 240 ns a call that is about 45% of the thread's time.
- **mac32 `89de5a0`**: 32-bit code reads the length from the string's handle, 3 ns.
- **In the game** (session at 22:36, in and out of the subway; a test engine changed between old and new after each slow stretch). The number
  of comparisons identifies the same work, so three stretches can be paired. Time lost is what frames over 50 ms took beyond 16.7 ms each:

  | Comparisons | Time lost, old | new | Longest frame, old | new |
  |---|---|---|---|---|
  | 0.91 million | 0.50 s | 0.15 s | 83 ms | 58 ms |
  | 0.92 million | 0.85 s | 0.38 s | 308 ms | 163 ms |
  | 1.56 million | 1.82 s | 0.66 s | 232 ms | 170 ms |

  Together 62% less time lost. One pair each, so the size is rough. With the new version about 2% of the requests still go to the host.
  No new log kinds, no crash report. Loading the save also makes about 6 million comparisons; its time was not compared.
- Data: `baseline/subway-string-lengths-2026-12-20.csv`.
- **First normal play session with `89de5a0`** (session 222819, 2026-12-21, 44 minutes with menus, Faster drawing on, frame rate display off): no
  crash report, no new kind of error message, and the player saw no fault and less stutter. Compared with session 125603 (`3cf5fb5`); time lost
  is what frames over 50 ms took beyond 16.7 ms each:

  | | 125603 | 222819, without the FEMA load |
  |---|---|---|
  | Play counted | 31.7 min | 18.0 min |
  | Median of 10 s blocks | 86 fps | 88 fps |
  | Frames over 100 ms, a minute | 3.0 | 1.4 |
  | Frames over 200 ms, a minute | 1.07 | 0.06 |
  | Time lost, a minute | 1.0 s | 0.4 s |
  | Bursts (4 or more frames over 140 ms) | 5 | 1 (about 3 s, worst frame 253 ms) |

  The routes differ, so this supports the paired result above but does not measure the change. Left out: 22:57:30 to 22:57:52, about 7 fps,
  worst frame 812 ms. The player was in the VTOL scene that goes to the FEMA camp, so this is most likely the load of that area.
- **mac32 `79bb82b`** (2026-12-22): `CFStringCompareWithOptions` in 32-bit code, for ASCII strings of at most 1,024 characters and the options 0
  and 1 (ignore case), the only ones that the function at `0xb1d120` uses. The host keeps a copy of the characters with the length when it first
  compares a string, and drops it with the length. 13 ns, or 33 ns with case ignored, instead of about 250. The test compares it with the
  system's answers: every pair of ASCII characters, random strings and ranges, edits, addresses used again, threads. `MAC32_HOST_STRINGS=1` turns
  it off, together with the lengths.
- **In the game** (2026-12-22, 12:39, in and out of the subway; the engine changed between old and new comparisons, lengths in 32-bit code in both).
  One slow stretch ran in both states with the same work, 1.35 million comparisons. The table counts its main part only. The data file
  also has the tail after a pause of about 0.7 s, so it says 1.57 million comparisons, and 3.2 to 3.4 s against 2.9 s (noticed by PipeKnight, pull request 46):

  | | Old, 3 times | New, once |
  |---|---|---|
  | Time lost | 0.70, 0.71, 0.71 s | 0.53 s |
  | Longest frame | 137 to 149 ms | 117 ms |
  | Length of the stretch | 2.1 to 2.2 s | 1.7 s |

  About 25% less time lost, from one run of the new version. The other stretches with slow frames ran in one state only, because the changes fell
  in step with the route, so they say nothing. 1 to 3% of the comparisons still go to the host. The player saw no fault; no new log kinds, no
  crash report. Data: `baseline/subway-string-comparisons-2026-12-22.csv`.
- **First normal play session with `79bb82b`** (session 154348, 2026-12-22, 18 minutes with menus, Faster drawing on, frame rate display off):
  the player saw nothing broken, apart from problem 10. No crash report, no new log kinds, and no burst of 4 or more frames over 140 ms.
  **But the frame rate was lower than in the sessions before:** 10 s blocks have a median of 62 fps and a 10th percentile of 40 (session 125603: 86 and 63), with
  whole minutes at 37 to 50 fps, and 6.3 frames over 0.1 s a minute (3.0). The place was not noted, so this can be the area.
  It is not the new comparison: in the walk test of the same day, seconds with few comparisons ran at 83 fps (median) with it and 85 without,
  10th percentile 68 and 55.
- **0.6.0 is not slower than 0.5.0** (2026-12-22, 16:48 to 17:09, the two released builds, standing still, no other heavy work on the Mac):

  | | 0.5.0 | 0.6.0 |
  |---|---|---|
  | Slot 03, Detroit street | 61.4 fps (1% low 56.3) | 61.7 fps (53.8) |
  | Slot 01, empty hallway in the FEMA camp | 85.8 fps (76.7) | 87.2 fps (71.9) |

  One run each. Session 154348 was in the FEMA camp, a new area, with open places and guards, so the area is the likely reason for its lower
  frame rate. That was not measured with both versions. Two runs before these are not used: tests in an iOS simulator were loading the Mac
  (0.5.0 fell to 36 fps). Look at `uptime` before a measurement.
- **Open:** the 11 s bursts were not seen on 2026-12-21 or 2026-12-22, but it is not known that they have the same cause. Frames of up to about 120 ms are left at
  the subway exit. String calls are now less than about 10% of the time there (an estimate from the counts and the cost of a call), so more
  work on strings is not worth it. The rest is probably the game's own code.
- **Method, for slow stretches that a player must walk through:** do not compare separate runs, because no two walks are the same. The test
  engine changes between old and new by itself (A B B A, first one at random) 3 s after each slow stretch, and logs a count of the
  work done, which pairs the same stretches. `sample` is only good for finding the thread: its shares were wrong here.

### What to do next, in order

The aim since 2026-12-27 is the playthrough in January 2027 (design document, M8). Steps 2 to 5 below are for later, unless the playthrough needs them.

1. **Start here: make the version for the playthrough, and play it.**
   - The version is 0.6.6. Its first session, about 35 minutes on 2026-12-27, was clean. If a later one is not, go back to 0.6.5 (`build/release-0.6.5/`).
   - Play at least one session of an hour or more, with saves, loads and a change of area, with it before the playthrough starts. 0.6.5 has had only a short one.
   - Copy the saves. Then keep that version for the whole playthrough, and correct only faults that stop play, lose progress, or spoil the picture or sound.
   - If a slow frame can be felt in play, note the place and the time: that is worth work. Candidates: the frame of about 150 ms near 117.6 s, and stops when entering an area.

   In each play session, look for:
   - wrong colours or light, flicker, objects in the wrong place or shape: signs of a fault in the queue or the parameters (0.6.5). `MAC32_GL_QUEUE=0` and
     `MAC32_GL_PARAMS=0` turn them off, to find which one;
   - missing voices or sounds, or files that do not load: signs of a fault in the new `errno` (0.6.3);
   - missing or cut text, odd names, another order in lists, missing textures or sounds: signs of a fault in the new `qsort`, string lengths or comparisons;
   - bursts of about 11 s: do they still happen, when, and where?
   - new kinds of log messages and crash reports, as after each session.

   Performance work, for later (OpenGL's worker thread sets the frame rate in the street):
   - Problem 10, a notification that takes the mouse: corrected in 0.6.1. Does the highlight in a menu follow the mouse after a notification, without a click?
   - OpenGL's worker, for the steady frame rate: first find out which calls cost it most (draw calls, `glBlitFramebuffer`, program parameters)
     and whether any of them are redundant and can be left out. How much there is to gain is not known.
     Leads:
     - Sending only the changed part of `glProgramLocalParameters4fvEXT`: done, 1.2 fps slower in the street, not merged (`4ecc0ec`, branch
       `perf/local-params`; section "Safer texture uploads"). It frees the worker but loads the calling threads.
     - That change together with the queue: **6% more in the street**, in 0.6.5.
     - `glBlitFramebuffer` (10%): 7 copies a frame, none of them a plain repeat. Whether a graphics setting removes some was not tried.
     - The queue (`perf/call-queue`) again, if the worker gets faster or in a scene where the job threads are the limit. It saves about 1.7 ms of
       their work a frame. The context lock and unlock (about 5,000 calls a frame) still go to the host; moving them is riskier, since AppKit takes the same lock.
     - The crash history change (`3369014`, 8% less per host call) is separate from the queue and could be merged alone. Its effect in the game was not measured.
     - For the thread samples: `tools/sample-guest.c`. Start it after the timed minute, so that it does not disturb the timing.
   - Fewer mode switches on the job threads: done, no gain in the street, not merged (branch `perf/call-queue`).

   Finished: `TrackSharedFragmentShaderConstState` (Faster drawing, about 7%; more than two hours of play without a fault), the vertex
   setting (about 0.5%, not used). Sending `glProgramEnvParameter4fvARB` in groups is not worth it with Faster drawing on: 952 calls per
   frame are left, of 15,892. The control engine is `399359c`. Runs are with the frame rate display off.
2. **Small, only if wanted:**
   - `__isnanf` and `__isfinitef` in guest code (7,420 calls per frame in Detroit, at most about 0.8 ms over all
     threads). Read pull request 7 first.
   - `sinf` and `cosf` stay on the host: the result must be the same to the last bit. Pull request 9 has the comparison.
   - `UseMTGL` 1 against 0 in Detroit. This was our next step until 2026-12-19. PipeKnight has answered the main
     question on the M4 (pull requests 8 and 9), so it is now only a check for the M1. Leave it at 1. The order is
     1 0 0 1; pull request 8 has the logging patch. Put the preference back afterwards.
   - The opening office with a control run. PipeKnight asked for it, to compare the M1 with the M4.

   A dxhrfix-like stutter fix is not a live option (section "Shader cache, stutter and CPU profile").
3. M7: wait for a report from another Mac. Problems 4 and 7, only if they come back.
4. M6, when the maintainer answers pull request 2: the groups of `upstream-plan.md`, in
   order. For the cursor change, see the limits under problem 6 first.
5. Stretch goal, long term: all corrections for this game in PipeKnight's general launcher (design document, section 14).

### Build and run

- Build and test the fork: `DEVELOPER_DIR=/Applications/Xcode-26.2.app/Contents/Developer make test`
  in `~/Projects/mac32` (`make app` for the engine only). Do not build the fork while
  the game runs from it.
- Build the launcher: `launcher/build.sh` in this repository (it also runs `make app`
  in `../mac32`; `--no-runtime-build` does not). To play, open
  `build/DXHR Launcher.app` and click **Play**. `DXHRLauncher --check` prints what Play
  would find and starts nothing. The session logs are in `~/Library/Logs/DXHR Launcher/`.
- When the fork `master` moves, put the new commit in `launcher/runtime.conf`.
- For a logging build or a scratch engine, start the game by hand, as below.
- Steam must be running (`open -a Steam`).
- Run by hand, from `~/Projects/mac32`:
  `MAC32_ENGINE="$PWD/Mac32.app/Contents/MacOS/mac32" SteamAppId=238010 SteamGameId=238010 bin/mac32 run -v --log <file> "<game .app>"`.
  The game is at
  `~/Library/Application Support/Steam/steamapps/common/Deus Ex Human Revolution Director's Cut/Deus Ex Human Revolution - Directors Cut.app`.
- Preferences (XML): `~/Library/Application Support/Feral Interactive/Deus Ex Human Revolution - Directors Cut/Preferences Data`.
  The start mode is the pair `Fullscreen` and `FullScreen`; the size is `ScreenW`/`ScreenH`
  and `FullscreenWidth`/`FullscreenHeight`.
- A run with dead input cannot be quit from the menu: stop the `mac32` processes that
  the launch started (the wrapper shell and the engine).

### Measure the frame rate in the game (the procedure of 2026-12-18)

Ask the player before a run, and quit the game after it.

1. Make a scratch clone of the fork for each engine. Apply `tools/log-frame-times.rb --light` to it,
   then `make app` there with Xcode 26.2. `--light` notes only the time of each frame. For call counts,
   use a separate clone with the full log (no `--light`) and `MAC32_HOSTPROF=<file>`; its frame
   times are not for comparison.
2. Start each run fresh, by hand as above, with `MAC32_ENGINE` set to the scratch engine and
   `MAC32_FRAMELOG=<file>`. Alternate the two versions: A B B A.
3. Load "Detroit - City Streets" (about 50 s) and do not move. After the loading ends, wait at least
   20 s, then take 60 s. Statistics: `tools/frame-stats.rb --from <s> --to <s> <file>`.
4. Watch other processes during the run. Repeat a run if something else takes a lot of processor time
   (Podcasts did on 2026-12-18); keep the bad run in the data, marked.
5. Reference, `391c703`: Detroit 44.7 fps, 1% low 39.0. **This needs the save from before 2026-12-18
   16:47.** The player has since saved over it (`GAMER1_4`). The old one is in the backup folder named
   under "State", in `steam-remote`. Comparing two engines works with any save, if both use the same
   one. Ask before you put the old save back: it replaces the player's progress. Two runs of one engine agree within 0.1 fps
   on average, but their 1% lows differ by 1 to 2 fps.
6. Screen control: request full-screen control before the game starts. Hold each click for 0.3 s.
   Keys do not reach the game. To quit, send the quit Apple event to `com.khesin.mac32`, then
   click **ACCEPT**.

### How the two input faults were found

The same method should work for the open problems.

1. Read the game's code first. `tools/disasm-function.rb` prints one function with the
   names of the system calls in it, from a saved disassembly of the game binary (i386
   only; `objdump -d --no-show-raw-insn` and `otool -Iv`). `otool -ov` lists the
   Objective-C classes and selectors.
2. When reading does not settle it, measure. Clone the fork to a scratch folder, apply
   `tools/log-window-geometry.rb` (and `tools/log-input-routing.rb` for input), build
   there, and run the game with `MAC32_ENGINE` set to the scratch engine and
   `MAC32_GEOMLOG=1`. The fork itself stays clean. Both scripts apply to `54a6fc1`
   (`log-input-routing.rb` was changed on 2026-12-11 for the new `DisposeWindow`; a
   build of the result was not done). Other switches of the engine: `--trace a,b` (prints traced calls)
   and `MAC32_FMTLOG=1` (prints `printf` formats and results).
3. Compare a run that works with a run that does not (windowed start against fullscreen
   start found problem 5).
4. `tools/fullscreen-probe.m` is a native Cocoa program that prints window geometry
   before and during native fullscreen (`clang -fobjc-arc -framework Cocoa`). It showed
   that a non-resizable window keeps its size in fullscreen on macOS 26.
5. Write the correction in the fork with a test in `tests/` that fails on the engine
   before the change. Try it in the game before the commit.

### The game's window and input code, as far as it is known

- Win32 layer ("DOZE"): window events at `0xaa3f80` (activated 5, deactivated 6, bounds
  changing 26, bounds changed 27), mouse events at `0xaa40f0`, keys at `0xaa4b60`. The
  window object holds its rectangle at `+0x158` and its active flag at `+0x2f0`.
- Pointer position: `0xb38f50` (`HIGetMousePosition`, then the scaling at `0xb38da0`).
  Client rectangle and screen conversions: `0xaae970`, `0xaf5cf0`, `0xaf5b80`.
- Fullscreen: `0xaf4930` (collection behavior, `toggleFullScreen:`, the `WbsW`/`WbsH`
  render size, `SelectWindow`). The render surface is stretched with
  `kCGLCPSurfaceBackingSize` at `0xb8ae10`. The drawing view is made at `0xb8c310`.
- Display mode list: `0xae5a80` (see problem 1).
