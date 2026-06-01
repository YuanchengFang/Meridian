# Meridian — Methodology & Data Contracts

This document is the **authoritative specification** for Meridian's recommendation engine and seed data.
Engine and data code must implement exactly what is written here — not approximations of it. Every number
the app shows must be reproducible from these formulas and the input snapshots. There is **no AI / no
black box** anywhere in the scoring path.

Types referenced here (`MarketIndex`, `IndexSnapshot`, `FactorScore`, `IndexResult`, `Recommendation`,
`ChangeExplanation`, …) are defined in `Packages/MeridianModels`. Read them alongside this doc.

---

## 1. Overview

Twice per trading day (10:00 and 14:30 local) Meridian:

1. Gathers one `IndexSnapshot` per index in `MarketIndex.catalog` (live → cached → seed).
2. Scores each index on five factors, each normalized to `[0, 1]` (1 = most attractive to buy now).
3. Combines factors into a composite **Buy Attractiveness Score** ∈ `[0, 1]`.
4. Ranks the field; the top index is the **pick**.
5. On the afternoon run, compares to the morning pick and produces a `ChangeExplanation` (drivers,
   conviction, risk flags, prose).

All math is `Double`. Helper `sigmoid(x) = 1 / (1 + e^(-x))`. Helper `clamp(x, lo, hi)` and the
`clamped(to:)` extension in `MeridianModels`.

---

## 2. Factor formulas

Each factor produces a `FactorScore(kind, value, weight, detail)`. `value` is the normalized score below
(pre-clamp; the `FactorScore` initializer clamps to `0...1`). `weight` is the renormalized weight from §3.
`detail` is a short human sentence (templates in §6).

Let `R = index.valuationReference`, `S = snapshot`.

### 2.1 Valuation (`.valuation`) — weight 0.35

Cheapness vs the index's own long-run average. Prefer CAPE; fall back to trailing PE.

```
if S.cape != nil:      z = (S.cape − R.capeMean) / R.capeStandardDeviation
else if S.trailingPE:  z = (S.trailingPE − R.peMean) / R.peStandardDeviation
else:                  factor unavailable (omit)

value_valuation = sigmoid(−z)
```

A cheaper-than-average index has `z < 0`, so `value > 0.5`. One standard deviation cheap → `sigmoid(1) ≈
0.73`; one σ expensive → `≈ 0.27`.

### 2.2 Risk Premium (`.riskPremium`) — weight 0.25

Equity earnings yield over the local 10-year sovereign yield.

```
ey = S.earningsYield            // 1/CAPE, else 1/PE; unavailable → omit factor
if S.tenYearYield == nil: omit factor
erp = ey − S.tenYearYield

value_riskPremium = clamp((erp − ERP_LOW) / (ERP_HIGH − ERP_LOW), 0, 1)
ERP_LOW  = −0.01   // −1%  → 0.0
ERP_HIGH =  0.06   //  6%  → 1.0
```

### 2.3 Trend (`.trend`) — weight 0.20

Health of the price trend. Rewards trading *just above* the 200-day moving average; penalizes both a
stretched, frothy extension and a falling knife below the average.

```
ma = S.movingAverage200          // nil (insufficient history) → omit factor
ext = S.price / ma − 1           // fractional distance from the 200-day MA
value_trend = exp( −((ext − TREND_PEAK) / TREND_WIDTH)^2 )
TREND_PEAK  = 0.02   // healthiest ~2% above the average
TREND_WIDTH = 0.12
```

At `ext = 0.02` → 1.0; at `ext = −0.10` or `+0.14` → ≈ 0.37.

### 2.4 Income (`.income`) — weight 0.10

Dividend cushion.

```
if S.dividendYield == nil: omit factor
value_income = clamp(S.dividendYield / INCOME_FULL, 0, 1)
INCOME_FULL = 0.05   // 5% yield → 1.0
```

### 2.5 Macro (`.macro`) — weight 0.10

Direction of local 10-year yields. Falling yields are a tailwind for equities.

```
if S.tenYearYield == nil || S.tenYearYieldPrior == nil: omit factor
dRate = S.tenYearYield − S.tenYearYieldPrior     // negative = yields fell
value_macro = sigmoid(−dRate * MACRO_SLOPE)
MACRO_SLOPE = 200    // a 25bp drop (−0.0025) → sigmoid(0.5) ≈ 0.62
```

---

## 3. Composite score & ranking

**Weights** (defaults, from `FactorKind.defaultWeight`):

| Factor | Weight |
|---|---|
| valuation | 0.35 |
| riskPremium | 0.25 |
| trend | 0.20 |
| income | 0.10 |
| macro | 0.10 |

**Renormalization over available factors.** Let `A` be the set of factors with data for an index. Each
available factor's applied weight is `w_f = defaultWeight_f / Σ_{g∈A} defaultWeight_g`. (If `A` is empty —
should never happen with seed data — attractiveness is 0 and the index sorts last.)

**Composite:**

```
attractiveness = Σ_{f∈A} w_f · value_f          // ∈ [0, 1]
```

**Ranking** (deterministic):

1. `attractiveness` descending.
2. Tie-break: `value_valuation` descending.
3. Final tie-break: `indexID` ascending (lexicographic) — guarantees stable, reproducible order.

`rank` is 1-based after sorting. `IndexResult.provenance` = the worst provenance among the factors' source
snapshot (a single snapshot per index, so just `S.provenance`).

**Winner margin** = `attractiveness(rank 1) − attractiveness(rank 2)` (0 if only one index).

---

## 4. Change engine (afternoon vs morning)

Inputs: morning `Recommendation` (M) and afternoon `Recommendation` (A) for the same date, plus the
underlying morning/afternoon snapshots for the two indices involved. Produce `A.changeExplanation`.

Let `oldW = M.winnerID`, `newW = A.winnerID`. `changed = (oldW != newW)`.

### 4.1 Attribution (only when `changed`)

For each factor `f`, the **swing contribution** measures how much `f` pushed the ranking from `oldW`
toward `newW` between the two runs:

```
swing_f = w_f · [ (A.value_f(newW) − M.value_f(newW)) − (A.value_f(oldW) − M.value_f(oldW)) ]
```

Use the renormalized weight from the **afternoon** run for `newW`. If a factor is missing in either run for
either index, treat its missing `value` as unchanged (contributes 0 for that side). Build a `FactorDelta`
per factor where `before = M.value_f(newW)`, `after = A.value_f(newW)`, `swingContribution = swing_f`.
**Drivers** = factors sorted by `|swingContribution|` descending, keeping those with `|swing_f| > 1e-6`.

When **not** `changed`, `drivers = []`, `fromIndexID == toIndexID == newW`.

### 4.2 Conviction

Base on the afternoon winner margin `m = A.winnerMargin`:

```
high      if m ≥ 0.08
moderate  if 0.03 ≤ m < 0.08
low       if m < 0.03
```

**Downgrade one notch** (high→moderate, moderate→low) when `changed` and the leading driver's `kind` is
`.trend` or `.macro` (the more transient factors). Never downgrade below `low`.

### 4.3 Risk flags

Evaluate every flag; include those that fire. `nW` = afternoon snapshot of `newW`, `nWm` = morning
snapshot of `newW`.

| Flag | Condition |
|---|---|
| `.narrowMargin` | `m < 0.03` |
| `.intradayNoise` | `changed` and `max(0, swing_trend) / Σ_f max(0, swing_f) > 0.5` (trend dominates the positive swing) |
| `.trendBreak` | `nW.price < nW.movingAverage200` **and** `nWm.price ≥ nWm.movingAverage200` (crossed below between runs) |
| `.valuationUnchanged` | `changed` and `|A.value_valuation(newW) − M.value_valuation(newW)| < 0.005` and `|A.value_valuation(oldW) − M.value_valuation(oldW)| < 0.005` |
| `.staleData` | `A.winner.provenance != .live` |

Order in the array: as listed above (stable).

### 4.4 Prose summary (template, no AI)

When **not changed**:

> "Meridian still favours **{newW.name}** this afternoon — {leadingFactorClause}. {convictionClause}"

When **changed**:

> "This afternoon Meridian switches from **{oldW.name}** to **{newW.name}**, driven mainly by
> {driverClause}. {convictionClause}{riskClause}"

Clause builders:

- `leadingFactorClause` — from the winner's `leadingFactor` (e.g. "its valuation remains the cheapest of
  the field").
- `driverClause` — from `leadingDriver`: name the factor and direction (e.g. "a stronger risk premium as
  its earnings yield widened over bonds").
- `convictionClause` — "Conviction is {high|moderate|low} ({margin in pts} ahead of the runner-up)." Margin
  rendered as percentage points: `m * 100`, one decimal.
- `riskClause` — if any risks: " Watch: {risk titles joined with '; '}." else "".

Keep copy calm and editorial. Never imply certainty or give direct financial advice.

---

## 5. Seed dataset (`MeridianMarketData/Resources/seed.json`)

The bundled seed lets the app work fully offline and exercises the change engine on first launch. Shape:

```jsonc
{
  "schemaVersion": 1,
  "asOfDate": "2026-05-29",                 // local trading day the seed represents
  "indices": [
    {
      "indexID": "spx",                      // must match MarketIndex.catalog
      "closeHistory": [ /* ~200 daily closes, oldest → newest, through the prior close */ ],
      "morning":   { "price": 0, "cape": 0, "trailingPE": 0, "dividendYield": 0,
                     "tenYearYield": 0, "tenYearYieldPrior": 0 },
      "afternoon": { "price": 0, "cape": 0, "trailingPE": 0, "dividendYield": 0,
                     "tenYearYield": 0, "tenYearYieldPrior": 0 }
    }
    // … one object per catalog index …
  ]
}
```

Loader rules (`MeridianMarketData`):

- Build an `IndexSnapshot` per run by combining the shared `closeHistory` with the run's fields. `asOf` =
  `asOfDate` at the run's scheduled time (`RunSession.scheduledHour/Minute`) in the device's local zone.
- `provenance = .seed`.
- `closeHistory` is shared by both runs (daily closes don't change intraday); the runs differ in `price`
  and the fundamental fields. The trend factor therefore moves intraday via `price` only.
- The seed **must** be authored so that at least one index's afternoon pick differs from the morning pick,
  so the change explanation is demonstrable offline. Keep values realistic and internally consistent
  (e.g. `price` near the last `closeHistory` value; `cape ≈ trailingPE × adjustment`).

Live fetching (when implemented) produces the same `IndexSnapshot` shape with `provenance = .live` and is
cached via `MeridianStore`; missing fields stay `nil` and the engine renormalizes. The seed is the
guaranteed floor.

---

## 6. Factor `detail` copy templates

Short, self-documenting sentences shown under each factor bar. One per factor; fill the bracketed values.

- valuation: "CAPE {cape} is {n.n}σ {below|above} its long-run average — {cheap|rich|fair}."
- riskPremium: "Earnings yield {x.x}% vs {y.y}% bonds → a {z.z}% risk premium."
- trend: "Trading {p.p}% {above|below} its 200-day average — {healthy|stretched|weak}."
- income: "Pays a {d.d}% dividend yield."
- macro: "Local 10-year yields {fell|rose} {b}bp — a {tailwind|headwind}."

---

## 7. Reproducibility & testing requirements

- The engine is **pure**: `func score(index:snapshot:) -> IndexResult-pieces` and
  `func rank([...]) -> [IndexResult]` and `func explainChange(morning:afternoon:snapshots:) ->
  ChangeExplanation`. No `Date()` reads inside formulas — pass any needed dates in.
- Golden unit tests (in `MeridianEngineTests`) must cover: each factor's formula at known inputs;
  missing-factor renormalization; deterministic tie-breaking; the full pipeline on a fixed fixture; and the
  change engine for both the changed and unchanged cases, asserting drivers/conviction/flags.
- Constants (`ERP_LOW/HIGH`, `TREND_PEAK/WIDTH`, `INCOME_FULL`, `MACRO_SLOPE`, conviction thresholds) live
  in one `EngineConstants` enum so tests and docs agree.
