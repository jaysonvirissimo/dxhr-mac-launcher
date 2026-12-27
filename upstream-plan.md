# M6 plan: the fork's commits, grouped for upstream pull requests

Written 2026-12-13 from fork `master` at `8d8f136`, 85 commits after
`upstream/master` (`dcfed5b`, tag `v0.1`). M6 started on
2026-12-15 with group 1 (branch `test-harness`), which went out as
[pull request 2](https://github.com/Shagulka/mac32/pull/2) and was merged on 2026-12-26. `8255e3c` of group 3 is
open as [pull request 22](https://github.com/Shagulka/mac32/pull/22). The maintainer is active again, but ask how
the other groups are wanted before preparing them. **Since 2026-12-27 new groups wait until after the playthrough**
(design document, M8).

The fork has upstream's `af4ba86` merged in (`4973fc4`). Make topic branches from the present `upstream/master`.
Upstream now has its own versions of the wide number and character functions (part of `b63f401`, group 2) and of
`FSGetCatalogInfo` (part of `1091936`, group 9): leave those parts out, and take the files as they are after the merge.

## What the list shows

- **Layers.** All 85 commits are generic macOS behaviour in `src/`,
  `guest/` and `tests/`. Some comments and commit messages name the
  game as an example, but no code depends on it. `patches/` has no `dxhr_*` file. The
  game-specific layer of the design (section 6.2) is empty.
- **Tests.** Each commit has a test in `tests/` except: `ce8be55`, `f06e5b6` and
  `f185c83` (build and test harness), `3253bc6` (`HIGetMousePosition`) and `9f1f43e`
  (Steamworks layouts). Add tests for the last two before their pull requests.
- **DiRT 3 credit.** "DiRT 3" means the DiRT 3 launcher by PipeKnight (GPL-3.0). The
  commits marked **D** below come from it, and **d** commits come partly from it.
  PipeKnight agreed on 2026-12-15 that the work goes upstream. Keep the credit in the
  commit messages.
- **Contributors.** One pull request adds PipeKnight and Jayson Virissimo to the
  contributors. Use group 2, the first group with code from both. Upstream has no
  contributors file: change the "Made by Boris Khesin, with Claude as a contributor"
  line in `README.md` ("Credits and license") and the same line in `docs/index.html`.
- **Order.** Each group below is one proposed pull request, in a workable order:
  harness first, then groups that other groups depend on. For each group, make a
  topic branch from `upstream/master` and cherry-pick its commits in fork order. A
  group whose commits touch the shared `Makefile`, `src/thunks.c` or `src/thunks.h`
  (new source files) can conflict with another group; resolve that in the later PR.
- **No Feral question.** mac32 gets only generic changes, so the pull requests do not
  ask where Feral changes belong. Comments can name a game as the example that needs a
  call, as upstream's do.

## Groups

| # | Pull request | Commits (fork order) | Credit |
|---|---|---|---|
| 1 | Test harness: `make test`, test programs, signed `make app` | `ce8be55` `f06e5b6` `f185c83` | |
| 2 | C library and POSIX | `801db7d` (D) `79af632` (D) `c30c3e2` `b63f401` `87b0f43` `5be70e1` `fa8158e` `293a6ba` | D, partly |
| 3 | Guest C++ runtime | `8255e3c` `0362917` | |
| 4 | CoreFoundation | `3282078` (D) `5c69f33` (D) `dcdd9a2` (D) `6eda2f9` (D) `63c2dd4` (d) `d8c9ab7` `5c32403` `f66bb7c` (D) | D, partly |
| 5 | Objective-C, AppKit and libdispatch | `640fcd6` (d) `3fdf71f` `418fb22` `280be23` `1c6aac5` `36880c8` `5019f32` `18851ed` `5dcf399` `eb66515` | partly |
| 6 | Carbon events, HIObject and the event loop | `2797b78` (D) `4e47a0e` (D) `9294ced` `b3fb0c5` | D, partly |
| 7 | Carbon windows, views and input | `081cd92` (d) `d12c106` `23dddb8` `7fcae1d` `3253bc6` `c57d42e` `9cd5e98` `201ca4d` `648e554` `8779f77` `4facff8` `c066d7c` `dd0489a` `54a6fc1` `b01b28a` `8d8f136` | partly |
| 8 | Carbon menus, alerts and Apple Events | `19d994c` `91d17cd` `c7c949f` `0fb530c` `a83dc3d` (d) | partly |
| 9 | Other Carbon and Core Services | `1091936` (D) `5afae5e` (D) `dfc2e2c` `3fe67e7` `4e910be` `253012a` `90883c2` `45aa5a2` (D) `a4616ae` | D, partly |
| 10 | Graphics: OpenGL 3.2 core, CGL, CG | `247c68c` (d) `4d41dd6` `38136de` (D) `a36a4e3` | D, partly |
| 11 | Input devices and text input | `619982c` `ec3b76e` `38b1e69` `2b671c6` `939dd35` `8b00f61` | |
| 12 | Audio and video | `834effd` `9eea4a2` `c484ea3` `66f6693` `453e3f4` | |
| 13 | Security, legacy crypto, compression, OpenCL | `6abe74f` (D) `32f878f` `4b17d35` (D) `1161c24` `4288de0` | D |
| 14 | Steamworks 1.2x interface layouts | `9f1f43e` | |

## Points for review before the pull requests

- Group 7, cursor (`dd0489a`, `b01b28a`, `8d8f136`): only `-set` is kept, and a `-set` from a
  worker thread is taken as handled whenever a Carbon window exists. See the limits
  under problem 6 in `findings.md`. Describe them in the pull request, or narrow the
  change first.
- Group 12, `453e3f4`: the guest rows are rounded to 16 bytes for every single-plane
  pixel buffer. That is the i386-era layout. A program that reads the true host stride
  through some other call would not see it, but none of the bridged calls gives it.
- Group 14 has no test, and it is the least generic group. It could stay in the fork.
- Added 2026-12-14: `eb66515` (CGFloat arguments are floats in 32-bit code) is in
  group 5, the 86th commit. It adds a generated file (`src/objc_doubles.c`, from
  `tools/gen_objc_doubles.py`) and a source line in the shared `Makefile`. Its test is
  `tests/objc_font_metrics.c`. It changes every guest-to-host message with a `d`
  argument, so it is worth a note in the pull request for the other programs upstream
  runs.
- Added 2026-12-20: 14 later commits (one from 2026-12-22), all performance work, are in no group yet. Fork order: `0fa85a3` `2e30c1a` `0d75a23`
  `d3f2083` `391c703` `1e67a89` `cfbe460` `25de864` `d6c6470` `3205155` `3cf5fb5` `0a38bb2` `89de5a0` `79bb82b`. All are generic, and each
  behaviour has a test. Send corrections together with what they correct (`1e67a89` with `391c703`, `d6c6470` with `cfbe460`,
  `3cf5fb5` with `3205155`). `399359c` (2026-12-22) is not performance work: mouse movement reaches the program while a
  notification covers its window. It belongs with the Carbon input group, and its test is `carbon_mouse_covered`.
  The performance commits would be groups 15 and later: host calls and thread keys, OpenGL waits, signature checks,
  sorting and strings. `0a38bb2` helps every program that sorts,
  but needs `0d75a23`, which binds the 32-bit versions.
