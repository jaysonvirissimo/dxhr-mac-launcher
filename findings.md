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

## Checkpoints

Record one row for each fork commit that changes behavior.

| mac32 commit | Options window | Main menu | New game | First mission complete | Save | Quit | Load after relaunch |
|---|---|---|---|---|---|---|---|
| `dcfed5b` (upstream) | No. Stops in a static initializer (`_CFAllocatorCreate`). | No | No | No | No | No | No |
| `6abe74f` | No. All initializers complete; stops in `main` at OpenSSL `libcrypto` (`_CRYPTO_set_mem_functions`). | No | No | No | No | No | No |
| `6eda2f9` | No. Stops in `main` at the Carbon menu bar (`_GetNewMBar`), before a window. | No | No | No | No | No | No |
