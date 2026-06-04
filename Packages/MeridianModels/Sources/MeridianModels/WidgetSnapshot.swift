import Foundation

/// A tiny, self-contained payload the app writes into the shared App Group container after each run, for
/// the Home- and Lock-screen widgets to read. Deliberately small and denormalized so the widget needs no
/// access to SwiftData or the engine — it just renders these fields.
public struct WidgetSnapshot: Codable, Sendable, Hashable {
  /// Schema version for forward-compatible decoding. Bump when adding/removing fields.
  public static let schemaVersion = 1

  public let winnerName: String
  public let winnerShortName: String
  public let regionFlag: String
  /// Composite attractiveness in `0...1`, for a compact gauge.
  public let attractiveness: Double
  public let session: RunSession
  public let asOf: Date
  /// One-line rationale, e.g. "Cheapest valuation of the field, with a healthy trend."
  public let headline: String
  /// True when the afternoon pick differs from the morning pick — lets the widget show a "changed" mark.
  public let changedFromMorning: Bool
  public let conviction: Conviction
  /// Version tag for schema evolution.
  public let version: Int

  public init(
    winnerName: String,
    winnerShortName: String,
    regionFlag: String,
    attractiveness: Double,
    session: RunSession,
    asOf: Date,
    headline: String,
    changedFromMorning: Bool,
    conviction: Conviction,
    version: Int = WidgetSnapshot.schemaVersion
  ) {
    self.winnerName = winnerName
    self.winnerShortName = winnerShortName
    self.regionFlag = regionFlag
    self.attractiveness = attractiveness
    self.session = session
    self.asOf = asOf
    self.headline = headline
    self.changedFromMorning = changedFromMorning
    self.conviction = conviction
    self.version = version
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    winnerName = try container.decode(String.self, forKey: .winnerName)
    winnerShortName = try container.decode(String.self, forKey: .winnerShortName)
    regionFlag = try container.decode(String.self, forKey: .regionFlag)
    attractiveness = try container.decode(Double.self, forKey: .attractiveness)
    session = try container.decode(RunSession.self, forKey: .session)
    asOf = try container.decode(Date.self, forKey: .asOf)
    headline = try container.decode(String.self, forKey: .headline)
    changedFromMorning = try container.decode(Bool.self, forKey: .changedFromMorning)
    conviction = try container.decode(Conviction.self, forKey: .conviction)
    version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
  }
}

public extension WidgetSnapshot {
  /// The shared App Group suite and the defaults key the app (writer) and widget (reader) use to exchange
  /// this payload. Defined once here so the two sides can never drift out of sync.
  static let appGroupSuite = "group.com.fyc.meridian"
  static let defaultsKey = "meridian.widget.snapshot"

  /// A neutral placeholder for widget galleries and first-launch, before any run has happened.
  static var placeholder: WidgetSnapshot {
    WidgetSnapshot(
      winnerName: "S&P 500",
      winnerShortName: "S&P 500",
      regionFlag: "🇺🇸",
      attractiveness: 0.62,
      session: .morning,
      asOf: .now,
      headline: "A balanced read across valuation and trend.",
      changedFromMorning: false,
      conviction: .moderate
    )
  }
}
