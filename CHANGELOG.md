# Changelog

## v1.1.0 (2026-06-05)

### New Screens
- **Market Overview** — visual heat-map grid of all 18 indices with region filtering, sort modes, and trending indicators
- **CompareView** — side-by-side factor comparison with radar chart overlay and verdict banner
- **FactorRadar** — spider chart visualization of factor profiles

### New Features
- Share recommendations from TodayView and IndexDetailView
- CSV export of recommendation history
- Core Spotlight search integration
- Home Screen Quick Actions (3D Touch)
- Deep linking via `meridian://` URL scheme
- 5 widget families: systemSmall, systemMedium, accessoryRectangular, accessoryInline, accessoryCircular
- Market status indicator (open/closed)
- Editorial mood greeting that changes with field conditions
- Winner streak counter
- Runner-up in margin display
- Factor deltas vs morning session
- "Held back by" weakness indicator
- "Similar scores" index discovery
- "Most picked" winner distribution
- "Trending up" momentum indicator
- Field average row with Market Overview link
- Contextual field insights
- Auto-refresh on foreground return
- Data quality provenance dots

### Engine & Data
- 18 indices fully scored (was 10-15 with gaps)
- Seed data covers all catalog indices with 200-day history
- Schema migration plan for safe updates
- Automatic 60-day data pruning
- Configurable refresh debounce
- OSLog diagnostics throughout

### Accessibility
- Full VoiceOver coverage with combined labels, hints, and header traits
- Reduce Motion support for all animations
- Haptic feedback on key interactions
- Dynamic Type scaling for numeric fonts

### Testing
- 101 automated tests (was 27)
- Full catalog regression guard
- Boundary invariant tests
- CI test count guard

### Infrastructure
- Simplified test.sh (all packages run on host)
- lint.sh for local format checks
- CI test baseline guard
- Xcode project regenerated from project.yml
