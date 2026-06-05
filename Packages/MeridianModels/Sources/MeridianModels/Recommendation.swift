import Foundation

/// Which of the two daily runs produced a recommendation. Meridian wakes twice a trading day.
public enum RunSession: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  case morning
  case afternoon

  public var id: String {
    rawValue
  }

  /// Local scheduled hour (24h) for the run.
  public var scheduledHour: Int {
    switch self {
    case .morning: 10
    case .afternoon: 14
    }
  }

  /// Local scheduled minute for the run.
  public var scheduledMinute: Int {
    switch self {
    case .morning: 0
    case .afternoon: 30
    }
  }

  public var label: String {
    switch self {
    case .morning: String(localized: "Morning", bundle: .module)
    case .afternoon: String(localized: "Afternoon", bundle: .module)
    }
  }

  /// "10:00" / "14:30" — the headline time the user associates with the run.
  public var timeLabel: String {
    String(format: "%02d:%02d", scheduledHour, scheduledMinute)
  }
}

/// A complete recommendation for one run: the full ranked field plus the winner. The `changeExplanation`
/// is present on the afternoon run when it can be compared to the morning run; it is what powers the
/// "why did the pick change?" + risk-analysis requirement.
public struct Recommendation: Codable, Sendable, Hashable, Identifiable {
  public let id: UUID
  /// The calendar day (start-of-day, local) this recommendation belongs to.
  public let date: Date
  public let session: RunSession
  /// The instant the run was computed.
  public let generatedAt: Date
  /// All indices, ranked most → least attractive.
  public let ranked: [IndexResult]
  /// The winning index id (== `ranked.first?.indexID`), stored explicitly for convenience and stability.
  public let winnerID: String
  /// Present on afternoon runs (and any run compared to a prior one): explains a change and its risks.
  public let changeExplanation: ChangeExplanation?

  public init(
    id: UUID,
    date: Date,
    session: RunSession,
    generatedAt: Date,
    ranked: [IndexResult],
    winnerID: String,
    changeExplanation: ChangeExplanation? = nil
  ) {
    self.id = id
    self.date = date
    self.session = session
    self.generatedAt = generatedAt
    self.ranked = ranked
    self.winnerID = winnerID
    self.changeExplanation = changeExplanation
  }

  /// The winning result.
  public var winner: IndexResult? {
    ranked.first { $0.indexID == winnerID } ?? ranked.first
  }

  /// The runner-up, used for the conviction margin.
  public var runnerUp: IndexResult? {
    ranked.count > 1 ? ranked[1] : nil
  }

  /// Margin between the winner and runner-up attractiveness — the basis for conviction.
  public var winnerMargin: Double {
    guard let w = winner, let r = runnerUp else { return 0 }
    return w.attractiveness - r.attractiveness
  }

  /// The spread between the highest and lowest attractiveness in the field.
  public var fieldSpread: Double {
    guard let best = ranked.first?.attractiveness,
          let worst = ranked.last?.attractiveness
    else { return 0 }
    return best - worst
  }

  /// The average attractiveness across all scored indices.
  public var fieldAverage: Double {
    guard !ranked.isEmpty else { return 0 }
    return ranked.reduce(0.0) { $0 + $1.attractiveness } / Double(ranked.count)
  }
}
