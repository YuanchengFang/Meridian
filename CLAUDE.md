# CLAUDE.md — Meridian engineering guide

This file is the contract for anyone (human or agent) writing code in this repo. Read it before touching a
file. It is deliberately strict: Meridian is a small app that should feel hand-built and coherent.

## Golden rules

1. **The `.xcodeproj` is generated.** Never edit it. Change `project.yml`, then `xcodegen generate`.
2. **`MeridianModels` is the contract.** All cross-module data are `Sendable` value types defined there.
   Other packages depend on it; it depends on nothing. Do not duplicate domain types elsewhere.
3. **No ViewModels.** Views are pure functions of state. Shared state lives in `@Observable` services
   injected through the SwiftUI `Environment`. View-local state uses `@State`. (IceCubes convention.)
4. **The engine is pure.** `MeridianEngine` contains only deterministic, side-effect-free functions over
   `MeridianModels` types. No I/O, no `Date()` reads inside formulas (pass dates in). This is what makes
   the recommendation reproducible and unit-testable — the whole point of the product.
5. **Swift 6, strict concurrency, clean build.** Every package is `.swiftLanguageMode(.v6)`. UI/service
   packages add `.defaultIsolation(MainActor.self)`. Warnings are bugs.
6. **2-space indentation.** Run `./scripts/format.sh` before you finish. Config in `.swiftformat`.

## Layering (dependencies point downward only)

```
MeridianModels                      ← pure types, the contract (no deps)
  ├─ MeridianEngine                 ← pure valuation + change math
  ├─ MeridianMarketData             ← fetch + bundled seed JSON
  ├─ MeridianStore                  ← SwiftData persistence (@MainActor)
  └─ MeridianDesignSystem           ← warm editorial tokens + components
       MeridianServices             ← orchestration (deps: Models, MarketData, Engine, Store)
         MeridianFeatures           ← SwiftUI screens (deps: Models, DesignSystem, Services, Engine)
           Meridian (app) + MeridianWidgets (extension)
```

Never introduce an upward or sideways dependency that isn't in this graph. If two leaf packages need to
share something, it belongs in `MeridianModels`.

## Concurrency

- `swift-tools-version: 6.2`; `swiftSettings: [.swiftLanguageMode(.v6)]` everywhere.
- UI + service + design packages also set `.defaultIsolation(MainActor.self)` so types are main-actor by
  default — opt *out* with `nonisolated` for pure helpers.
- Pure packages (`Models`, `Engine`, `MarketData`) are **not** main-actor-isolated. Their types are
  `Sendable`; their functions are free.
- Networking is `async/await` with `URLSession`. No completion handlers, no Combine.

## Design system

`MeridianDesignSystem` ports the project's warm editorial aesthetic — cream paper, serif display type, soft
rounded cards, amber + dusty-teal accents. Use the tokens; never hard-code colors or fonts in features.
Core surface: `Color.appBackground/appCard/appAccent/appTeal/appInk`, `Font.serifTitle(_:weight:)`,
`.softCard()`, `.appScreenBackground()`, `SerifPageHeader`, pill button styles. Components like `FactorBar`,
`ConvictionBadge`, and `IndexRow` live here too.

## Persistence & sharing

- `MeridianStore` owns the SwiftData `ModelContainer`. Models: cached `IndexSnapshot`s, `RunSession`s,
  `Recommendation`s. The container uses the **App Group** `group.com.fyc.meridian` so the widget reads the
  same store.
- The app writes a small `WidgetSnapshot` (Codable) into the App Group container on each refresh; widgets
  read it. Keep that payload tiny.

## Scheduling

- Two local notifications per day via `UNCalendarNotificationTrigger` at 10:00 and 14:30 local.
- `BGAppRefreshTask` (id `com.fyc.meridian.refresh`) refreshes data in the background; the run is also
  triggered on foreground. All declared in `Info.plist` (already wired in `project.yml`).

## Testing

- Pure logic (`Models`, `Engine`, `MarketData`, `Services`) is tested with **Swift Testing** (`import
  Testing`, `@Test`, `#expect`) and runnable via `swift test` — no simulator needed. Run `./scripts/test.sh`.
- The engine deserves the most tests: golden cases for scoring, ranking ties, missing-factor
  renormalization, and change attribution between two runs.

## The recommendation model

The full, authoritative specification of the valuation formula, factor weights, change-attribution, risk
flags, and conviction thresholds lives in **`docs/CONTRACTS.md`**. The seed dataset schema is documented
there too. If you implement engine or data code, that document — not your intuition — is the source of
truth.
