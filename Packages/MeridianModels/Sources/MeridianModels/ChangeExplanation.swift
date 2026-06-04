import Foundation

/// How strongly Meridian stands behind the current pick. Derived from the winner's margin over the field
/// and which factors drove it (fundamental vs transient). See `docs/CONTRACTS.md`.
public enum Conviction: String, Codable, Sendable, Hashable, CaseIterable {
  case high
  case moderate
  case low

  public var label: String {
    switch self {
    case .high: String(localized: "High conviction", bundle: .module)
    case .moderate: String(localized: "Moderate conviction", bundle: .module)
    case .low: String(localized: "Low conviction", bundle: .module)
    }
  }

  public var systemImage: String {
    switch self {
    case .high: "checkmark.seal.fill"
    case .moderate: "equal.circle.fill"
    case .low: "exclamationmark.triangle.fill"
    }
  }
}

/// A risk worth flagging about acting on the (possibly changed) pick. Each flag is user-facing copy.
/// Case order matches the spec-mandated stable evaluation order (CONTRACTS.md §4.3).
public enum RiskFlag: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  /// The winner barely edges the runner-up — the field is nearly tied.
  case narrowMargin
  /// The swap was driven mainly by an intraday price/trend move — may be noise, not signal.
  case intradayNoise
  /// The new winner's price slipped below its 200-day average between runs.
  case trendBreak
  /// Valuation barely moved, yet the pick flipped — the flip rests on transient factors.
  case valuationUnchanged
  /// The run leaned on cached or seed data rather than a fresh fetch.
  case staleData

  public var id: String {
    rawValue
  }

  public var title: String {
    switch self {
    case .intradayNoise: String(localized: "Possible intraday noise", bundle: .module)
    case .narrowMargin: String(localized: "Narrow margin", bundle: .module)
    case .trendBreak: String(localized: "Trend turning down", bundle: .module)
    case .valuationUnchanged: String(localized: "Fundamentals unchanged", bundle: .module)
    case .staleData: String(localized: "Data not live", bundle: .module)
    }
  }

  public var detail: String {
    switch self {
    case .intradayNoise:
      String(
        localized: "Most of the change came from a short-term price move, which can reverse by the close.",
        bundle: .module
      )
    case .narrowMargin:
      String(
        localized: "The top two indices are nearly tied, so a small data update could swing the pick again.",
        bundle: .module
      )
    case .trendBreak:
      String(
        localized: "The new pick has dipped below its 200-day average — buying a falling trend carries extra risk.",
        bundle: .module
      )
    case .valuationUnchanged:
      String(
        localized: "Valuations barely moved since this morning; today's switch rests on shorter-term signals.",
        bundle: .module
      )
    case .staleData:
      String(
        localized: "This read used cached or bundled data, not a fresh quote, so treat it as indicative.",
        bundle: .module
      )
    }
  }

  public var systemImage: String {
    switch self {
    case .intradayNoise: "waveform.path.ecg"
    case .narrowMargin: "arrow.left.and.right"
    case .trendBreak: "chart.line.downtrend.xyaxis"
    case .valuationUnchanged: "tag.slash"
    case .staleData: "wifi.slash"
    }
  }
}

/// How one factor's score moved for a given index between two runs. Drives the change attribution.
public struct FactorDelta: Codable, Sendable, Hashable, Identifiable {
  public let kind: FactorKind
  /// Factor score at the earlier run.
  public let before: Double
  /// Factor score at the later run.
  public let after: Double
  /// Weighted contribution this factor made to the *swap* (new winner gained vs old winner). Positive
  /// means it pushed toward the new pick. The engine sorts drivers by this magnitude.
  public let swingContribution: Double

  public var id: FactorKind {
    kind
  }

  public var delta: Double {
    after - before
  }

  public init(kind: FactorKind, before: Double, after: Double, swingContribution: Double) {
    self.kind = kind
    self.before = before
    self.after = after
    self.swingContribution = swingContribution
  }
}

/// Explains how the afternoon pick relates to the morning pick. When `changed` is true, this carries the
/// driving factor deltas, the conviction, the risk flags, and a one-paragraph plain-language summary —
/// satisfying the product requirement: if the pick changes intraday, say *why* and analyze the *risk*.
public struct ChangeExplanation: Codable, Sendable, Hashable {
  public let changed: Bool
  /// The morning winner's index id.
  public let fromIndexID: String
  /// The afternoon winner's index id (== current winner).
  public let toIndexID: String
  /// Factor deltas that drove the swap, sorted by `swingContribution` descending. Empty if unchanged.
  public let drivers: [FactorDelta]
  public let conviction: Conviction
  public let risks: [RiskFlag]
  /// A generated, template-based paragraph (no AI) summarizing the change and its risks for the user.
  public let summary: String

  public init(
    changed: Bool,
    fromIndexID: String,
    toIndexID: String,
    drivers: [FactorDelta],
    conviction: Conviction,
    risks: [RiskFlag],
    summary: String
  ) {
    self.changed = changed
    self.fromIndexID = fromIndexID
    self.toIndexID = toIndexID
    self.drivers = drivers
    self.conviction = conviction
    self.risks = risks
    self.summary = summary
  }

  /// The single most important driver of the change, for headline copy.
  public var leadingDriver: FactorDelta? {
    drivers.max { abs($0.swingContribution) < abs($1.swingContribution) }
  }
}
