import MeridianModels
import SwiftUI

/// A row in the ranked field: rank numeral, region flag, index name, and its attractiveness as a compact
/// trailing figure with a thin progress track. Designed to sit inside a `softCard` list.
public struct IndexRow: View, Equatable {
  let rank: Int
  let name: String
  let regionFlag: String
  let attractiveness: Double
  let isWinner: Bool

  public init(rank: Int, name: String, regionFlag: String, attractiveness: Double, isWinner: Bool = false) {
    self.rank = rank
    self.name = name
    self.regionFlag = regionFlag
    self.attractiveness = max(0, min(1, attractiveness))
    self.isWinner = isWinner
  }

  public var body: some View {
    HStack(spacing: 12) {
      Text("\(rank)")
        .font(.appNumber(15, weight: .semibold))
        .foregroundStyle(isWinner ? Color.appAccent : Color.appInk.opacity(0.45))
        .frame(width: 22, alignment: .center)

      Text(regionFlag)
        .font(.system(size: 18))

      VStack(alignment: .leading, spacing: 4) {
        Text(name)
          .font(.system(.body, design: .serif).weight(isWinner ? .semibold : .regular))
          .foregroundStyle(Color.appInk)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        Capsule()
          .fill(Color.appInk.opacity(0.06))
          .frame(height: 4)
          .overlay(alignment: .leading) {
            GeometryReader { geo in
              Capsule()
                .fill(isWinner ? Color.appAccent : Color.appTeal)
                .frame(width: geo.size.width * attractiveness)
            }
          }
      }

      Text("\(Int((attractiveness * 100).rounded()))")
        .font(.appNumber(16, weight: .semibold))
        .foregroundStyle(Color.appInk)
        .frame(width: 34, alignment: .trailing)
    }
    .padding(.vertical, 6)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(name), rank \(rank), score \(Int((attractiveness * 100).rounded()))")
    .accessibilityHint(Text("Opens index detail", bundle: .module))
  }
}
