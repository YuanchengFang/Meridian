# Meridian

> A twice-daily investment companion. Every trading day at **10:00** and **14:30** (local time),
> Meridian ranks the world's core stock indices and surfaces the **single one most worth buying right
> now** — with a short, transparent rationale that walks from valuation up to the macro picture.

Meridian is a small, opinionated, **offline-first** iOS app in the "niche premium" tradition. It has no
account, no backend, and no sign-in. It fetches anonymous, read-only public market data when it can, and
falls back to a bundled seed dataset so it always has something honest to say. Everything you do stays on
your device.

## What it does

- **Ranks ~8–10 global core indices** — S&P 500, Nasdaq 100, Dow Jones, CSI 300, Hang Seng, Nikkei 225,
  FTSE 100, DAX, Nifty 50, STOXX 600 — by a composite **Buy Attractiveness Score**.
- **Picks one winner** per run and explains *why*, factor by factor: valuation cheapness → equity risk
  premium → trend → income → macro overlay.
- **Explains changes.** If the 14:30 pick differs from the 10:00 pick, Meridian tells you exactly which
  factors moved, how convinced it is, and what the **risks** of acting on the change are.
- **Pure on-device model.** No AI, no black box. The score is a transparent, reproducible formula you can
  inspect in `docs/CONTRACTS.md`.
- **Widgets.** Home- and Lock-screen widgets show the current pick at a glance.

## Architecture

A modular Swift Package workspace, assembled into an app by [XcodeGen](https://github.com/yonaskolb/XcodeGen).

| Package | Responsibility |
|---|---|
| `MeridianModels` | Pure `Sendable` domain types — the contract every other module shares. No dependencies. |
| `MeridianEngine` | The valuation + change-attribution math. Pure functions, fully unit-tested. |
| `MeridianMarketData` | Fetching anonymous public market data + the bundled seed dataset. |
| `MeridianStore` | SwiftData persistence (snapshots, run sessions, recommendations). |
| `MeridianServices` | Orchestration: refresh pipeline, scheduling, notifications, App Group bridge. |
| `MeridianDesignSystem` | The warm editorial design system — tokens, type, components. |
| `MeridianFeatures` | SwiftUI feature screens (today, detail, history, methodology, settings). |

The app target (`Meridian`) and the widget extension (`MeridianWidgets`) are thin shells that compose these
packages. See `CLAUDE.md` for engineering conventions.

## Getting started

```sh
./scripts/bootstrap.sh   # installs tooling, generates Meridian.xcodeproj
./scripts/build.sh       # builds for an iPhone simulator
./scripts/test.sh        # runs the pure-logic package tests
./scripts/format.sh      # formats sources with SwiftFormat
```

Requirements: macOS with Xcode 26+, Homebrew. The `.xcodeproj` is **generated** — never hand-edit it; edit
`project.yml` and re-run `xcodegen generate`.

## Disclaimer

Meridian is an educational tool, not financial advice. It surfaces a transparent, rules-based read on
broad market indices. Do your own research; markets carry risk.
