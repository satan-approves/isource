# iSource

A focused macOS menu-bar system monitor — a lightweight iStat Menus alternative.
Native AppKit + SwiftUI, built with Swift Package Manager (no Xcode required),
zero external dependencies.

## Features

- **Menu-bar metrics** — CPU, GPU, RAM, SSD, and live network ↓/↑ speeds, each
  updating every second with an SF Symbol + value.
- **Show/hide each** — right-click any item → **Settings…** to toggle metrics on
  or off (persists across launches).
- **Click popovers** — left-click a metric for a native SwiftUI detail card:
  history sparkline (Swift Charts), breakdown, capacity bars.
- **SSD toggle** — show used capacity % or live read/write activity (Settings).
- **Unified Processes view** — a dedicated **R** menu-bar button opens a window
  ranking every process by combined **CPU + RAM + disk** "heaviness", with a
  sort-key picker and a heaviest↔lightest toggle. System-wide GPU is shown in the
  header (macOS exposes no per-process GPU).
- Runs as an agent (no Dock icon).

## Build & run

Requires the Xcode **Command Line Tools** (Swift 6 toolchain) on macOS 14+.

```sh
./build-app.sh            # debug build → build/iSource.app
open build/iSource.app
```

`./build-app.sh release` for an optimized build. The script compiles with
`swift build`, assembles a proper `.app` bundle (LSUIElement agent app), and
ad-hoc signs it. Quit from any item's right-click menu.

> Full Xcode is optional. If you install it, open `Package.swift` directly to
> develop with the IDE.

## Architecture

A thin, self-contained core rather than a vendored framework:

- `Core/MetricReader` — generic timer + thread-safe value + main-thread callback.
- `Core/StatModule` — wires a reader to a `MenuBarItem`, a history `ModuleStore`,
  a click popover, and a right-click menu.
- `Modules/<Metric>/*Reader` — the system calls (ported from
  [exelban/stats](https://github.com/exelban/stats), MIT — see
  `THIRD-PARTY-NOTICES.md`):
  - CPU — `host_statistics(HOST_CPU_LOAD_INFO)`
  - RAM — `host_statistics64(HOST_VM_INFO64)` + `hw.memsize`
  - GPU — IOAccelerator `PerformanceStatistics`
  - SSD — `statfs` (capacity) + IOBlockStorageDriver `Statistics` (activity)
  - Net — `getifaddrs` interface byte-counter deltas
- `Process/UnifiedProcessReader` — per-process CPU/RAM/disk via `libproc`
  (`proc_listpids`, `proc_pidinfo`, `proc_pid_rusage`); combined normalized score.
- `UI/*` — SwiftUI popovers, settings, and the Processes table.

## Known limitations

- **Per-process GPU** is not available from any public macOS API, so GPU is
  reported system-wide only (never per-process).
- The Processes view runs unprivileged: own-user processes resolve fully; some
  other-user/root processes may report no disk I/O. No privileged helper is used.

## Developer flags

Environment variables (run the binary directly to use):

- `ISOURCE_DEBUG=1` — log each reading + top processes to stderr.
- `ISOURCE_DISABLE=gpu,net` — start with those modules off.
- `ISOURCE_DISK_MODE=activity|capacity` — override the SSD display mode.

## Scoring

Process "heaviness" = `0.5 · cpuShare + 0.3 · ramShare + 0.2 · diskShare`, where
each share is normalized to system capacity (cores / physical RAM / a 1 GB/s disk
reference). Tune the weights in `UnifiedProcessReader`.
