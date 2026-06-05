import Foundation

/// Slowly-changing fundamental data (PE, CAPE estimate, dividend yield, local 10-year sovereign yield)
/// for each tracked index. These values are updated at app-release cadence (monthly is sufficient — they
/// move gradually). The engine uses them alongside live prices from Sina/East Money to produce a
/// meaningful score even without a real-time PE/yield API.
///
/// Sources: Bloomberg, MSCI, Siblis Research, central bank publications (as of mid-2026).
enum FundamentalsReference {
  /// The date these reference values were last updated. UI can display this for transparency.
  static let lastUpdated = "2026-05"
  struct Entry {
    let trailingPE: Double?
    let cape: Double?
    let dividendYield: Double?
    let tenYearYield: Double
    let tenYearYieldPrior: Double
  }

  static func lookup(_ indexID: String) -> Entry {
    table[indexID] ?? fallback
  }

  /// Values as of ~May 2026 (illustrative; update at each release)
  private static let table: [String: Entry] = [
    "spx": Entry(
      trailingPE: 24.5, cape: 33.0, dividendYield: 0.013,
      tenYearYield: 0.043, tenYearYieldPrior: 0.044
    ),
    "ndx": Entry(
      trailingPE: 30.0, cape: 36.0, dividendYield: 0.007,
      tenYearYield: 0.043, tenYearYieldPrior: 0.044
    ),
    "dji": Entry(
      trailingPE: 20.0, cape: 25.0, dividendYield: 0.019,
      tenYearYield: 0.043, tenYearYieldPrior: 0.044
    ),
    "csi300": Entry(
      trailingPE: 12.5, cape: 11.5, dividendYield: 0.027,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "hsi": Entry(
      trailingPE: 10.0, cape: 10.0, dividendYield: 0.037,
      tenYearYield: 0.037, tenYearYieldPrior: 0.039
    ),
    "n225": Entry(
      trailingPE: 17.5, cape: 23.0, dividendYield: 0.019,
      tenYearYield: 0.011, tenYearYieldPrior: 0.012
    ),
    "ftse": Entry(
      trailingPE: 13.5, cape: 14.5, dividendYield: 0.037,
      tenYearYield: 0.040, tenYearYieldPrior: 0.041
    ),
    "dax": Entry(
      trailingPE: 15.5, cape: 17.5, dividendYield: 0.027,
      tenYearYield: 0.024, tenYearYieldPrior: 0.025
    ),
    "nifty": Entry(
      trailingPE: 22.0, cape: 25.0, dividendYield: 0.012,
      tenYearYield: 0.068, tenYearYieldPrior: 0.069
    ),
    "stoxx": Entry(
      trailingPE: 15.0, cape: 17.5, dividendYield: 0.030,
      tenYearYield: 0.024, tenYearYieldPrior: 0.025
    ),
    "sse": Entry(
      trailingPE: 14.0, cape: 13.0, dividendYield: 0.025,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "szse": Entry(
      trailingPE: 25.0, cape: 22.0, dividendYield: 0.012,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "chinext": Entry(
      trailingPE: 35.0, cape: 30.0, dividendYield: 0.005,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "sse50": Entry(
      trailingPE: 10.5, cape: 10.0, dividendYield: 0.035,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "csi500": Entry(
      trailingPE: 24.0, cape: 20.0, dividendYield: 0.015,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "cni2000": Entry(
      trailingPE: 32.0, cape: 28.0, dividendYield: 0.008,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "csinewenergy": Entry(
      trailingPE: 20.0, cape: 18.0, dividendYield: 0.012,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    ),
    "goldetf": Entry(
      trailingPE: nil, cape: nil, dividendYield: nil,
      tenYearYield: 0.022, tenYearYieldPrior: 0.024
    )
  ]

  private static let fallback = Entry(
    trailingPE: 15.0, cape: nil, dividendYield: 0.020,
    tenYearYield: 0.035, tenYearYieldPrior: 0.036
  )
}
