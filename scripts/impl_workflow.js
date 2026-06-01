export const meta = {
  name: 'meridian-impl',
  description: 'Implement Meridian modules in parallel against the frozen API + contracts',
  phases: [
    { title: 'Core', detail: 'Engine, MarketData, Store (parallel)' },
    { title: 'Orchestration', detail: 'Services' },
    { title: 'Interface', detail: 'Features + App/Widgets (parallel)' },
  ],
}

const ROOT = '/Users/fyc/Desktop/Work/apps/Meridian'

const PREAMBLE = `You are implementing ONE module of "Meridian", an offline-first SwiftUI investment companion for iOS 18 (Swift 6, strict concurrency). Working directory: ${ROOT}.

BEFORE writing anything, read these files IN FULL:
- ${ROOT}/docs/API.md — the FROZEN public interface of every module. Implement your module's surface EXACTLY as written (names, signatures, access levels). Other modules are being built in parallel against this same contract, so deviating breaks integration.
- ${ROOT}/docs/CONTRACTS.md — the authoritative valuation/change methodology (formulas, constants, seed schema). Relevant to Engine, MarketData, Services.
- ${ROOT}/CLAUDE.md — house rules.
- ${ROOT}/Packages/MeridianModels/Sources/MeridianModels/*.swift — the domain types you build on (already implemented, do not modify).

HARD RULES:
- 2-space indentation everywhere. Swift 6, strict concurrency clean (no warnings).
- DO NOT edit any Package.swift (manifests already exist and are correct).
- Write ONLY Swift source files under your package's Sources/<Module>/ directory (and Tests/<Module>Tests/ where the API doc asks for tests).
- Use only public API of dependencies as documented in API.md. Do not duplicate domain types — import MeridianModels.
- Keep files small and focused; match the calm, documented style of the existing Models/DesignSystem sources.
`

const VERIFY = `
TO VERIFY COMPILATION, run from your package directory:
  SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
  swift build --sdk "$SDK" -Xswiftc -target -Xswiftc arm64-apple-ios18.0-simulator
If your package has tests, also run swift test with the same flags. Fix every error and warning until it builds clean. Report the real result — do not claim success if it did not build.`

const SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['module', 'filesCreated', 'compiles', 'summary'],
  properties: {
    module: { type: 'string' },
    filesCreated: { type: 'array', items: { type: 'string' } },
    compiles: { type: 'boolean' },
    testsPassed: { type: ['boolean', 'null'] },
    publicSymbols: { type: 'array', items: { type: 'string' } },
    summary: { type: 'string' },
    issues: { type: 'string' },
  },
}

function build(label, phaseName, body) {
  return agent(PREAMBLE + body + VERIFY, { label, phase: phaseName, model: 'opus', schema: SCHEMA })
}

// ---- Phase 1: Core (parallel, each depends only on Models) -----------------------------------------
phase('Core')
const core = await parallel([
  () => build('engine', 'Core', `
YOUR MODULE: MeridianEngine (Packages/MeridianEngine). Pure, deterministic, no I/O, no Date() inside formulas.
Implement EngineConstants and RecommendationEngine exactly per API.md §MeridianEngine, following CONTRACTS.md §2 (factor formulas), §3 (composite + deterministic ranking + renormalization over available factors), and §4 (change attribution, conviction with the trend/macro downgrade, the risk-flag table, and the template-based prose summary in §4.4 + the factor detail copy in §6).
Suggested files: EngineConstants.swift, Factors.swift (the five normalized factor computations + detail strings), RecommendationEngine.swift (score/recommend/explainChange), Prose.swift (summary + clause builders).
Write thorough golden tests in Tests/MeridianEngineTests covering: each factor at known inputs; missing-factor renormalization; tie-break determinism; a full-pipeline fixture; and explainChange for BOTH a changed case and an unchanged case (assert driver ordering, conviction value, and the exact set of RiskFlags). You may load ${ROOT}/Packages/MeridianMarketData/Sources/MeridianMarketData/Resources/seed.json values as fixture numbers, but the engine tests should hard-code inputs (no file I/O in Engine).`),

  () => build('marketdata', 'Core', `
YOUR MODULE: MeridianMarketData (Packages/MeridianMarketData). Implement SeedDataset, MarketDataProviding, SeedMarketDataProvider, LiveMarketDataProvider, MarketDataError exactly per API.md §MeridianMarketData.
The seed file ALREADY EXISTS at Sources/MeridianMarketData/Resources/seed.json (schema in CONTRACTS.md §5) and the manifest already does resources: [.process("Resources")] — load it via Bundle.module.
Map a SeedDataset into [IndexSnapshot] per run: combine the shared closeHistory with that run's fundamentals; asOf = the run's scheduled time (RunSession.scheduledHour/Minute) on the given date in the local calendar; provenance = .seed. LiveMarketDataProvider can be a thin stub that throws MarketDataError.unavailable for now (the protocol shape matters; live fetch is future work) — but write it cleanly with a documented intent.
Write tests in Tests/MeridianMarketDataTests: decode the bundled seed; assert 10 indices; both runs present; and that hsi morning vs afternoon price differ (the seed is engineered to flip).`),

  () => build('store', 'Core', `
YOUR MODULE: MeridianStore (Packages/MeridianStore, @MainActor by default). Implement MeridianStore exactly per API.md §MeridianStore using SwiftData.
Use an App Group ModelContainer (group.com.fyc.meridian) for the real store, and an in-memory configuration when inMemory==true (for previews/tests). Model the persistence with internal @Model classes — store each Recommendation as an encoded Data blob plus queryable fields (day as start-of-day Date, session raw string) so you can fetch by (date, session) and list recent. Cache snapshots similarly keyed by (date, session).
Provide a small static preview helper if useful. Note: building SwiftData via the CLI requires the iphonesimulator SDK flags above.`),
])

// ---- Phase 2: Orchestration (needs Core) -----------------------------------------------------------
phase('Orchestration')
const services = await build('services', 'Orchestration', `
YOUR MODULE: MeridianServices (Packages/MeridianServices, @MainActor). Implement RecommendationStore (@Observable), WidgetBridge, NotificationScheduler, BackgroundRefresh exactly per API.md §MeridianServices.
RecommendationStore orchestrates: on refresh(session:now:) infer the session from now if nil (before 14:30 local → .morning else .afternoon), get snapshots from the injected MarketDataProviding (catch errors → fall back to MeridianStore cache, then seed; set lastError on failure), call RecommendationEngine.recommend(...), persist via MeridianStore, and when both today's morning and afternoon runs exist call RecommendationEngine.explainChange(...) and attach it to the afternoon Recommendation. Then build a WidgetSnapshot (WidgetBridge.makeSnapshot) and WidgetBridge.write it. bootstrap(now:) loads persisted state and, if today has no run, computes one from seed so the UI is never empty. Expose .live() (seed provider + shared store) and .preview() (in-memory, seeded) factory helpers.
WidgetBridge uses a UserDefaults(suiteName: "group.com.fyc.meridian") (or a file in the App Group container) to store the Codable WidgetSnapshot. NotificationScheduler schedules two UNCalendarNotificationTriggers (10:00, 14:30 local). BackgroundRefresh wraps BGTaskScheduler with taskID com.fyc.meridian.refresh.
Tests in Tests/MeridianServicesTests using RecommendationStore.preview() and an injected fixed now: assert refresh yields non-nil today; and that an afternoon refresh following a morning run yields changeExplanation.changed == true (the seed flips hsi→csi300).`)

// ---- Phase 3: Interface (needs Services + DesignSystem) ---------------------------------------------
phase('Interface')
const ui = await parallel([
  () => build('features', 'Interface', `
YOUR MODULE: MeridianFeatures (Packages/MeridianFeatures, @MainActor). Implement Router, RouterDestination, RootView, and the five screens (TodayView, IndexDetailView, HistoryView, MethodologyView, SettingsView) exactly per API.md §MeridianFeatures.
NO ViewModels: views read @Environment(RecommendationStore.self) and own only @State. Use MeridianDesignSystem EXCLUSIVELY for color/type/components (see the available surface listed in API.md) — no hard-coded colors or fonts. Use the components AttractivenessGauge, FactorBar, ConvictionBadge, RiskCallout, IndexRow, Sparkline, SerifPageHeader, .softCard(), .appScreenBackground(), the pill button styles.
TodayView is the centerpiece: the hero pick with gauge + conviction badge + one-line rationale, the FactorBar breakdown, the ranked list (IndexRow), and — when today.changeExplanation?.changed == true — a prominent "Why it changed this afternoon" card showing the leading driver(s) and a RiskCallout for each risk. Pull-to-refresh calls store.refresh(session: nil, now: .now). Handle isRefreshing and lastError states gracefully.
For #Preview blocks use RecommendationStore.preview() injected via .environment(...). Verify the package compiles against the iphonesimulator SDK.`),

  () => build('appwidgets', 'Interface', `
YOUR MODULE: the app target sources in ${ROOT}/Meridian/ and the widget extension sources in ${ROOT}/MeridianWidgets/. These are NOT SPM packages — they are compiled only by the full Xcode project — so you CANNOT standalone swift-build them. Instead, write correct, careful code that matches API.md exactly, then set compiles=false and explain in 'issues' that standalone build is not applicable (the orchestrator will build the full app). Do read the other packages' API.md surface to get imports/signatures right.
App (${ROOT}/Meridian/MeridianApp.swift): the composition root per API.md §App target. @main App that builds MeridianStore + SeedMarketDataProvider + RecommendationStore.live(), injects the RecommendationStore into the environment, shows RootView() in a WindowGroup, and on a launch .task calls bootstrap(now:) then refresh(session:nil, now:). Register BackgroundRefresh (and schedule it), request notification authorization and call scheduleDailyRuns(). Keep it thin. (The entitlements file Meridian/Meridian.entitlements already exists.)
Widgets (${ROOT}/MeridianWidgets/): MeridianWidgetBundle.swift (@main WidgetBundle), MeridianWidget.swift (StaticConfiguration + TimelineProvider reading WidgetBridge.read() with WidgetSnapshot.placeholder fallback; supports .systemSmall, .systemMedium, .accessoryRectangular), and the widget views using MeridianDesignSystem tokens so they match the app (short name, region flag, compact score, headline, subtle "changed" mark). Keep the widget tiny — read the shared WidgetSnapshot payload via WidgetBridge; do not pull in Engine. (MeridianWidgets/MeridianWidgets.entitlements already exists.)
List every file you create with its full path.`),
])

return {
  core: core.filter(Boolean),
  services,
  ui: ui.filter(Boolean),
}
