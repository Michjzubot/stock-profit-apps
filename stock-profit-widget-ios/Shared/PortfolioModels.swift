import Foundation

struct StockPosition: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var ticker: String
    var shareCount: Double
    var purchaseAmount: Double
    var purchaseCurrency: String
    var marketCurrencyOverride: String?

    init(
        id: UUID = UUID(),
        ticker: String,
        shareCount: Double,
        purchaseAmount: Double,
        purchaseCurrency: String,
        marketCurrencyOverride: String? = nil
    ) {
        self.id = id
        self.ticker = ticker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.shareCount = shareCount
        self.purchaseAmount = purchaseAmount
        self.purchaseCurrency = MarketDataService.normalizeCurrency(purchaseCurrency)
        let normalizedOverride = MarketDataService.normalizeCurrency(marketCurrencyOverride ?? "")
        self.marketCurrencyOverride = normalizedOverride.isEmpty ? nil : normalizedOverride
    }

    var normalizedTicker: String {
        MarketDataService.normalizeTicker(ticker)
    }

    var normalizedPurchaseCurrency: String {
        MarketDataService.normalizeCurrency(purchaseCurrency)
    }

    var resolvedMarketCurrency: String {
        if let marketCurrencyOverride, !marketCurrencyOverride.isEmpty {
            return marketCurrencyOverride
        }
        return MarketDataService.inferredCurrency(for: normalizedTicker) ?? normalizedPurchaseCurrency
    }
}

struct MarketQuote: Codable, Hashable, Sendable {
    var ticker: String
    var price: Double
    var currency: String
    var fetchedAt: Date
}

struct PositionSnapshot: Identifiable, Hashable, Sendable {
    var position: StockPosition
    var quote: MarketQuote?
    var investedInBase: Double?
    var marketValueInBase: Double?
    var profitInBase: Double?
    var statusMessage: String?

    var id: UUID { position.id }
}

struct PortfolioSummary: Hashable, Sendable {
    var baseCurrency: String
    var invested: Double
    var marketValue: Double
    var profit: Double
    var refreshedAt: Date?
    var resolvedPositions: Int
    var totalPositions: Int
    var positions: [PositionSnapshot]

    static func empty(baseCurrency: String, positions: [StockPosition]) -> PortfolioSummary {
        PortfolioSummary(
            baseCurrency: baseCurrency,
            invested: 0,
            marketValue: 0,
            profit: 0,
            refreshedAt: nil,
            resolvedPositions: 0,
            totalPositions: positions.count,
            positions: positions.map {
                PositionSnapshot(
                    position: $0,
                    quote: nil,
                    investedInBase: nil,
                    marketValueInBase: nil,
                    profitInBase: nil,
                    statusMessage: "Noch keine Marktdaten geladen."
                )
            }
        )
    }
}

struct QuoteRequest: Sendable {
    var ticker: String
    var quoteCurrency: String
}

struct QuoteFetchOutcome: Sendable {
    var ticker: String
    var result: Result<MarketQuote, Error>
}

enum PortfolioMath {
    static func summary(
        for positions: [StockPosition],
        quotesByTicker: [String: MarketQuote],
        baseCurrency: String,
        baseToTargetRates: [String: Double],
        refreshedAt: Date?
    ) -> PortfolioSummary {
        let snapshots = positions.map { position in
            snapshot(
                for: position,
                baseCurrency: baseCurrency,
                quote: quotesByTicker[position.normalizedTicker],
                baseToTargetRates: baseToTargetRates
            )
        }

        return PortfolioSummary(
            baseCurrency: baseCurrency,
            invested: snapshots.compactMap(\.investedInBase).reduce(0, +),
            marketValue: snapshots.compactMap(\.marketValueInBase).reduce(0, +),
            profit: snapshots.compactMap(\.profitInBase).reduce(0, +),
            refreshedAt: refreshedAt,
            resolvedPositions: snapshots.filter { $0.profitInBase != nil }.count,
            totalPositions: positions.count,
            positions: snapshots
        )
    }

    static func snapshot(
        for position: StockPosition,
        baseCurrency: String,
        quote: MarketQuote?,
        baseToTargetRates: [String: Double]
    ) -> PositionSnapshot {
        let investedInBase = convert(
            position.purchaseAmount,
            from: position.normalizedPurchaseCurrency,
            toBaseCurrency: baseCurrency,
            baseToTargetRates: baseToTargetRates
        )

        guard let quote else {
            return PositionSnapshot(
                position: position,
                quote: nil,
                investedInBase: investedInBase,
                marketValueInBase: nil,
                profitInBase: nil,
                statusMessage: "Kein Kurs geladen."
            )
        }

        let marketValue = quote.price * position.shareCount
        let marketValueInBase = convert(
            marketValue,
            from: quote.currency,
            toBaseCurrency: baseCurrency,
            baseToTargetRates: baseToTargetRates
        )

        let profitInBase: Double? = {
            if let investedInBase, let marketValueInBase {
                return marketValueInBase - investedInBase
            }
            return nil
        }()

        let statusMessage: String?
        if investedInBase == nil {
            statusMessage = "Kaufwert nicht umrechenbar."
        } else if marketValueInBase == nil {
            statusMessage = "Marktwert nicht umrechenbar."
        } else {
            statusMessage = nil
        }

        return PositionSnapshot(
            position: position,
            quote: quote,
            investedInBase: investedInBase,
            marketValueInBase: marketValueInBase,
            profitInBase: profitInBase,
            statusMessage: statusMessage
        )
    }

    static func convert(
        _ amount: Double,
        from currency: String,
        toBaseCurrency baseCurrency: String,
        baseToTargetRates: [String: Double]
    ) -> Double? {
        let normalizedCurrency = MarketDataService.normalizeCurrency(currency)
        let normalizedBase = MarketDataService.normalizeCurrency(baseCurrency)

        guard !normalizedCurrency.isEmpty, !normalizedBase.isEmpty else {
            return nil
        }
        if normalizedCurrency == normalizedBase {
            return amount
        }
        guard let baseToTarget = baseToTargetRates[normalizedCurrency], baseToTarget != 0 else {
            return nil
        }
        return amount / baseToTarget
    }
}
