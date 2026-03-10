import Foundation

struct PortfolioSnapshotResult: Sendable {
    var summary: PortfolioSummary
    var errorMessage: String?
}

struct PortfolioSnapshotLoader: Sendable {
    private let marketDataService: MarketDataService

    init(marketDataService: MarketDataService = MarketDataService()) {
        self.marketDataService = marketDataService
    }

    func load(positions: [StockPosition], baseCurrency: String) async -> PortfolioSnapshotResult {
        guard !positions.isEmpty else {
            return PortfolioSnapshotResult(
                summary: PortfolioSummary.empty(baseCurrency: baseCurrency, positions: []),
                errorMessage: nil
            )
        }

        let quoteRequests = positions.map {
            QuoteRequest(ticker: $0.normalizedTicker, quoteCurrency: $0.resolvedMarketCurrency)
        }
        let targetCurrencies = Set(
            positions.flatMap { [$0.normalizedPurchaseCurrency, $0.resolvedMarketCurrency] }
        ).subtracting([baseCurrency])

        async let ratesTask = marketDataService.fetchBaseToTargetRates(
            baseCurrency: baseCurrency,
            targetCurrencies: targetCurrencies
        )
        let quoteOutcomes = await marketDataService.fetchQuotes(for: quoteRequests)

        var quotesByTicker: [String: MarketQuote] = [:]
        var refreshErrors: [String] = []
        var refreshedAt: Date?

        let baseToTargetRates: [String: Double]
        do {
            baseToTargetRates = try await ratesTask
        } catch {
            refreshErrors.append(error.localizedDescription)
            baseToTargetRates = [:]
        }

        for outcome in quoteOutcomes {
            switch outcome.result {
            case .success(let quote):
                quotesByTicker[outcome.ticker] = quote
                if refreshedAt == nil || quote.fetchedAt > refreshedAt! {
                    refreshedAt = quote.fetchedAt
                }
            case .failure(let error):
                refreshErrors.append("\(outcome.ticker): \(error.localizedDescription)")
            }
        }

        return PortfolioSnapshotResult(
            summary: PortfolioMath.summary(
                for: positions,
                quotesByTicker: quotesByTicker,
                baseCurrency: baseCurrency,
                baseToTargetRates: baseToTargetRates,
                refreshedAt: refreshedAt
            ),
            errorMessage: refreshErrors.isEmpty ? nil : refreshErrors.joined(separator: "\n")
        )
    }
}
