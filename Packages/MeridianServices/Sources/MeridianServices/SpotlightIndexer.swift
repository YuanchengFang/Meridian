import CoreSpotlight
import MeridianModels

/// Indexes all tracked market indices into Core Spotlight so users can find them via system search.
/// Each index is searchable by name, symbol, and region — tapping a result opens the app to its detail.
@MainActor
public enum SpotlightIndexer {
  private static let domainID = "com.fyc.meridian.indices"

  /// Index all catalog entries into Spotlight. Safe to call on every launch — existing items are updated.
  public static func indexCatalog() {
    let items = MarketIndex.catalog.map { index in
      let attributes = CSSearchableItemAttributeSet(contentType: .text)
      attributes.title = index.name
      attributes.contentDescription = "\(index.symbol) · \(index.region.displayName) · \(index.currency)"
      attributes.keywords = [index.name, index.symbol, index.shortName, index.region.displayName]

      return CSSearchableItem(
        uniqueIdentifier: "meridian://index/\(index.id)",
        domainIdentifier: domainID,
        attributeSet: attributes
      )
    }

    CSSearchableIndex.default().indexSearchableItems(items)
  }

  /// Remove all indexed items (e.g. on data reset).
  public static func removeAll() {
    CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [domainID])
  }
}
