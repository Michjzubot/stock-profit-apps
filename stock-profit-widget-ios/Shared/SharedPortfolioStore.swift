import Foundation

struct StoredPortfolio: Sendable {
    var positions: [StockPosition]
    var baseCurrency: String
}

enum SharedPortfolioStore {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: SharedConstants.appGroupIdentifier) ?? .standard
    }

    static func load() -> StoredPortfolio {
        let defaults = defaults
        let positions: [StockPosition]
        if let data = defaults.data(forKey: SharedConstants.positionsDefaultsKey),
           let decoded = try? JSONDecoder().decode([StockPosition].self, from: data) {
            positions = decoded
        } else {
            positions = []
        }

        let baseCurrency = {
            if let stored = defaults.string(forKey: SharedConstants.baseCurrencyDefaultsKey) {
                let normalized = MarketDataService.normalizeCurrency(stored)
                if normalized.count == 3 {
                    return normalized
                }
            }
            if let localeCurrency = Locale.autoupdatingCurrent.currency?.identifier {
                let normalized = MarketDataService.normalizeCurrency(localeCurrency)
                if normalized.count == 3 {
                    return normalized
                }
            }
            return "USD"
        }()

        return StoredPortfolio(positions: positions, baseCurrency: baseCurrency)
    }

    static func save(positions: [StockPosition], baseCurrency: String) {
        let defaults = defaults
        if let data = try? JSONEncoder().encode(positions) {
            defaults.set(data, forKey: SharedConstants.positionsDefaultsKey)
        }
        defaults.set(baseCurrency, forKey: SharedConstants.baseCurrencyDefaultsKey)
    }
}
