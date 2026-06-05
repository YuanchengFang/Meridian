import Foundation
import MeridianEngine
import MeridianModels

/// Small, view-agnostic helpers shared across the feature screens. Kept free of SwiftUI so they read like
/// plain presentation logic. Nothing here duplicates engine math — conviction thresholds are sourced from
/// `EngineConstants` so the UI and the engine never disagree.
enum FeatureSupport {
  /// Display name + region flag for an index id, falling back gracefully when the id is unknown.
  static func display(for indexID: String) -> (name: String, shortName: String, flag: String) {
    guard let index = MarketIndex.named(indexID) else {
      return (indexID.uppercased(), indexID.uppercased(), "🏳️")
    }
    return (index.name, index.shortName, index.region.flag)
  }

  /// The conviction to show in the hero. Afternoon runs carry one in their change explanation; for any run
  /// without one we derive it from the winner margin using the same thresholds the engine uses.
  static func conviction(for recommendation: Recommendation) -> Conviction {
    if let conviction = recommendation.changeExplanation?.conviction {
      return conviction
    }
    let margin = recommendation.winnerMargin
    if margin >= EngineConstants.convictionHighMargin { return .high }
    if margin >= EngineConstants.convictionModerateMargin { return .moderate }
    return .low
  }

  /// A calm one-line rationale for the pick, taken from the strongest factor's self-documenting detail.
  static func rationale(for result: IndexResult?) -> String {
    result?.leadingFactor?.detail
      ?? String(localized: "A balanced read across the five factors.", bundle: .module)
  }

  /// "Morning · 10:00" style label for a run.
  static func runLabel(for recommendation: Recommendation) -> String {
    String(
      localized: "\(recommendation.session.label) · \(recommendation.session.timeLabel)",
      bundle: .module
    )
  }

  /// A human direction word for a factor delta.
  static func directionWord(for delta: FactorDelta) -> String {
    if delta.delta > 0.0001 { return String(localized: "strengthened", bundle: .module) }
    if delta.delta < -0.0001 { return String(localized: "weakened", bundle: .module) }
    return String(localized: "held steady", bundle: .module)
  }

  /// Margin rendered as percentage points, one decimal — e.g. `0.041` → `"4.1"`.
  static func marginPoints(_ margin: Double) -> String {
    (margin * 100).formatted(.number.precision(.fractionLength(1)))
  }

  /// A fraction rendered as a percentage, one decimal — e.g. `0.066` → `"6.6%"`.
  static func percent(_ fraction: Double) -> String {
    fraction.formatted(.percent.precision(.fractionLength(1)))
  }

  /// An index price level with thousands grouping and no decimals — e.g. `3672.0` → `"3,672"`.
  static func price(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0)).grouping(.automatic))
  }

  /// Attractiveness score as an integer (0...100) — e.g. `0.72` → `72`.
  static func scoreInt(_ attractiveness: Double) -> Int {
    Int((attractiveness * 100).rounded())
  }
}

extension Date {
  /// A medium editorial date, e.g. "30 May 2026" / "2026年5月30日".
  var editorialDay: String {
    formatted(.dateTime.year().month(.wide).day())
  }
}

extension FeatureSupport {
  /// A warm editorial greeting that reflects the current field mood.
  static func marketMoodGreeting(for recommendation: Recommendation, now: Date) -> String {
    let avg = recommendation.fieldAverage
    let margin = recommendation.winnerMargin
    let hour = Calendar.current.component(.hour, from: now)
    let isMorning = hour < 12

    if avg > 0.65, margin > 0.08 {
      return isMorning
        ? String(localized: "A bright morning for value hunters.", bundle: .module)
        : String(localized: "The field is generous today — one index stands tall.", bundle: .module)
    } else if avg > 0.55 {
      return isMorning
        ? String(
          localized: "A measured morning. Pockets of value, if you know where to look.",
          bundle: .module
        )
        : String(localized: "Quiet conviction. The numbers tilt gently in one direction.", bundle: .module)
    } else if avg < 0.40 {
      return String(localized: "The field is priced for optimism. Tread carefully.", bundle: .module)
    } else if margin < 0.02 {
      return String(localized: "A coin-toss kind of day — the pack is tightly bunched.", bundle: .module)
    } else {
      return isMorning
        ? String(localized: "Good morning. Here is where the numbers lead.", bundle: .module)
        : String(localized: "Afternoon check-in. The picture has updated.", bundle: .module)
    }
  }

  /// How many consecutive runs the current winner has been #1.
  static func winnerStreak(history: [Recommendation], currentWinnerID: String) -> Int {
    var streak = 0
    for run in history {
      if run.winnerID == currentWinnerID {
        streak += 1
      } else {
        break
      }
    }
    return streak
  }

  /// Identifies indices whose rank has improved over recent runs.
  static func trendingUp(in history: [Recommendation], limit: Int = 3) -> [(
    indexID: String,
    improvement: Int
  )] {
    guard history.count >= 2 else { return [] }
    let latest = history[0]
    let previous = history[min(history.count - 1, 3)]
    var deltas: [(String, Int)] = []
    for result in latest.ranked {
      if let prevRank = previous.ranked.first(where: { $0.indexID == result.indexID })?.rank {
        let improvement = prevRank - result.rank
        if improvement > 0 { deltas.append((result.indexID, improvement)) }
      }
    }
    return Array(deltas.sorted { $0.1 > $1.1 }.prefix(limit))
  }

  static func dailySummary(for recommendation: Recommendation) -> String {
    guard let winner = recommendation.winner else { return "" }
    let info = display(for: winner.indexID)
    let score = Int((winner.attractiveness * 100).rounded())
    let date = recommendation.date.editorialDay
    let session = recommendation.session.label
    var text = "Meridian · \(date) \(session)\n"
    text += "\(info.flag) \(info.name) — \(score)/100\n"
    if let factor = winner.leadingFactor {
      text += factor.detail
    }
    if let change = recommendation.changeExplanation, change.changed {
      text += "\nPick changed from \(display(for: change.fromIndexID).name)"
    }
    return text
  }

  /// A short contextual insight about the current field state.
  static func fieldInsight(for recommendation: Recommendation) -> String? {
    guard recommendation.ranked.count >= 2 else { return nil }
    let avg = recommendation.fieldAverage
    let margin = recommendation.winnerMargin

    if avg > 0.65 {
      return String(
        localized: "The overall field looks attractive — most indices score above average.",
        bundle: .module
      )
    } else if avg < 0.40 {
      return String(
        localized: "The overall field looks stretched — few indices offer compelling value.",
        bundle: .module
      )
    } else if margin > 0.12 {
      return String(
        localized: "Today's pick stands out clearly — a wide lead over the runner-up.",
        bundle: .module
      )
    } else if margin < 0.02 {
      return String(
        localized: "The field is tightly packed — several indices are nearly tied.",
        bundle: .module
      )
    }
    return nil
  }
}
