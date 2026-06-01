export const meta = {
  name: 'meridian-l10n-ui',
  description: 'Localize the UI layer (Features, DesignSystem, Widgets) to zh-Hans',
  phases: [{ title: 'Localize' }],
}

const ROOT = '/Users/fyc/Desktop/Work/apps/Meridian'

const GLOSSARY = `Shared zh-Hans glossary — use these EXACT translations for consistency:
- Today → 今日 | Today's pick → 今日精选 | Afternoon → 午盘 | Morning → 早盘
- Settings → 设置 | Methodology → 方法论 | History → 历史 | Full ranking → 完整排名 | Why → 原因
- Why it changed this afternoon → 为何下午发生变化 | Leading drivers → 主要驱动因素 | Risks to weigh → 需要权衡的风险
- Buy attractiveness → 买入吸引力 | conviction → 信心 | Valuation 估值 | Risk Premium 风险溢价 | Trend 趋势 | Income 股息 | Macro 宏观
- Inputs → 输入数据 | Rank → 排名 | Price → 价格 | Dividend yield → 股息率 | Risk premium → 风险溢价
- Daily reminders → 每日提醒 | Data source → 数据来源 | not financial advice → 非投资建议
Tone: natural, finance-literate Simplified Chinese; warm and calm, not robotic. Keep product name "Meridian" untranslated. Keep numbers/percentve placeholders intact.`

const PATTERN = `THE LOCKED LOCALIZATION PATTERN (already applied to MeridianModels and MeridianEngine — read those as reference):
- For code-produced Strings: String(localized: "English source", bundle: .module).
- For SwiftUI: Text("English", bundle: .module), Label("English", systemImage:..) → use Text+bundle, .navigationTitle(Text("X", bundle:.module)), .accessibilityLabel(Text("X", bundle:.module)) or String(localized:bundle:.module). Button titles: use Text("X", bundle:.module) as the label.
- Each module gets ONE String Catalog at Sources/<Module>/Localizable.xcstrings. Format EXACTLY like ${ROOT}/Packages/MeridianModels/Sources/MeridianModels/Localizable.xcstrings (sourceLanguage "en"; each key = the English source string; provide a "zh-Hans" stringUnit with state "translated"). For strings with interpolation, the KEY uses %@ placeholders in source order; the zh-Hans value may reorder with %1$@, %2$@, etc.
- Update the module's Package.swift target to add: resources: [.process("Localizable.xcstrings")]. Do NOT add a macOS platform (these are iOS-only, not host-tested).
- IMPORTANT: keep the English source strings byte-identical to what's in the code today (only wrap them), so nothing else breaks.`

const VERIFY = `VERIFY (for SPM packages) from the package directory:
  SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
  swift build --sdk "$SDK" -Xswiftc -target -Xswiftc arm64-apple-ios18.0-simulator
Fix until it builds clean.`

const SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['module', 'filesChanged', 'stringCount', 'compiles', 'summary'],
  properties: {
    module: { type: 'string' },
    filesChanged: { type: 'array', items: { type: 'string' } },
    stringCount: { type: 'integer' },
    compiles: { type: 'boolean' },
    summary: { type: 'string' },
    issues: { type: 'string' },
  },
}

phase('Localize')
const agents = [
  {
    key: 'designsystem',
    body: `YOUR MODULE: MeridianDesignSystem (${ROOT}/Packages/MeridianDesignSystem). It is shared by BOTH the app and the widget extension, so it MUST localize against its own bundle — use bundle: .module on every user-facing Text/accessibility string. Find all user-facing literals (e.g. AttractivenessGauge "/ 100" and its accessibility "Buy attractiveness" / value; any other visible text). Components that only render data passed in (FactorBar, IndexRow, ConvictionBadge, RiskCallout, Sparkline) likely have NO literal copy — leave them. Create the catalog, update Package.swift, verify build.`,
  },
  {
    key: 'features',
    body: `YOUR MODULE: MeridianFeatures (${ROOT}/Packages/MeridianFeatures). This is the bulk: TodayView, IndexDetailView, HistoryView, MethodologyView, SettingsView, FeatureSupport, Router. Use bundle: .module everywhere (Text, .navigationTitle, .accessibilityLabel, Button labels, and String(localized:) for FeatureSupport's String helpers like runLabel/directionWord/rationale-fallback). Localize the substantial Methodology and Settings prose. Do NOT re-localize strings that come from MeridianModels/MeridianEngine (FactorKind.title, RiskFlag.title, factor detail, change summary) — those are already localized at their source. Translate the disclaimer ("not financial advice") and data-source notes. Create the catalog, update Package.swift, verify build.`,
  },
  {
    key: 'widgets',
    body: `YOUR MODULE: the widget extension at ${ROOT}/MeridianWidgets/ (NOT an SPM package — it is an Xcode target, so you canNOT standalone swift-build it; set compiles=false with a note). Because the extension is its own main bundle, widget SwiftUI Text("…") resolves against the extension bundle by default — so DO NOT pass bundle: here; keep Text("English") and instead add a String Catalog file at ${ROOT}/MeridianWidgets/Localizable.xcstrings (same JSON format as the reference). Find all literal widget copy (widget display name, any labels like "Today's pick", "changed" mark text, configuration display name/description in MeridianWidget). Author en+zh-Hans entries. List the catalog path so the orchestrator can confirm project.yml includes it.`,
  },
]

const results = await parallel(agents.map(a => () =>
  agent(PATTERN + '\n\n' + GLOSSARY + '\n\n' + a.body + '\n\n' + VERIFY, {
    label: a.key, phase: 'Localize', model: 'opus', schema: SCHEMA,
  })))

return results.filter(Boolean)