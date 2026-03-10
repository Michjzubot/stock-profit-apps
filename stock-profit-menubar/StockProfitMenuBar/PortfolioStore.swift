import Combine
import Foundation

@MainActor
final class PortfolioStore: ObservableObject {
    @Published private(set) var positions: [StockPosition]
    @Published private(set) var summary: PortfolioSummary
    @Published private(set) var baseCurrency: String
    @Published private(set) var isRefreshing = false
    @Published private(set) var statusMessage: String
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let marketDataService: MarketDataService
    private var quoteCache: [String: MarketQuote] = [:]
    private var baseToTargetRates: [String: Double] = [:]
    private var refreshLoopTask: Task<Void, Never>?
    private var hasStarted = false

    private static let positionsDefaultsKey = "StockProfitMenuBar.positions"
    private static let baseCurrencyDefaultsKey = "StockProfitMenuBar.baseCurrency"

    init(
        defaults: UserDefaults = .standard,
        marketDataService: MarketDataService = MarketDataService()
    ) {
        let loadedPositions = Self.loadPositions(from: defaults)
        let loadedBaseCurrency = Self.loadBaseCurrency(from: defaults)

        self.defaults = defaults
        self.marketDataService = marketDataService
        self.positions = loadedPositions
        self.baseCurrency = loadedBaseCurrency
        self.summary = PortfolioSummary.empty(
            baseCurrency: loadedBaseCurrency,
            positions: loadedPositions
        )
        self.statusMessage = loadedPositions.isEmpty ? "Noch keine Positionen." : "Bereit"

        recomputeSummary(refreshedAt: nil)
        startRefreshLoop()
    }

    deinit {
        refreshLoopTask?.cancel()
    }

    var menuBarLabel: String {
        if positions.isEmpty {
            return "0.00 \(baseCurrency)"
        }
        if isRefreshing && summary.resolvedPositions == 0 {
            return "..."
        }
        return CurrencyFormatting.menuBarAmount(summary.profit, code: baseCurrency)
    }

    func startIfNeeded() async {
        guard !hasStarted else {
            return
        }
        hasStarted = true
        await refresh(manual: false)
    }

    func setBaseCurrency(_ code: String) {
        let normalizedCode = MarketDataService.normalizeCurrency(code)
        guard normalizedCode.count == 3 else {
            errorMessage = "Bitte eine 3-stellige ISO-Währung wie CHF, EUR oder USD eingeben."
            return
        }
        guard normalizedCode != baseCurrency else {
            return
        }

        baseCurrency = normalizedCode
        defaults.set(normalizedCode, forKey: Self.baseCurrencyDefaultsKey)
        statusMessage = "Basiswährung ist jetzt \(normalizedCode)."
        errorMessage = nil
        recomputeSummary(refreshedAt: summary.refreshedAt)

        Task {
            await refresh(manual: false)
        }
    }

    func upsert(_ position: StockPosition) {
        if let index = positions.firstIndex(where: { $0.id == position.id }) {
            positions[index] = position
        } else {
            positions.append(position)
        }

        positions.sort { $0.displayTicker < $1.displayTicker }
        persistPositions()
        pruneQuoteCache()
        errorMessage = nil
        statusMessage = "Position gespeichert."
        recomputeSummary(refreshedAt: summary.refreshedAt)

        Task {
            await refresh(manual: false)
        }
    }

    func deletePosition(_ position: StockPosition) {
        positions.removeAll { $0.id == position.id }
        persistPositions()
        pruneQuoteCache()
        recomputeSummary(refreshedAt: summary.refreshedAt)
        errorMessage = nil
        statusMessage = positions.isEmpty ? "Noch keine Positionen." : "Position gelöscht."
    }

    func refresh(manual: Bool = true) async {
        guard !isRefreshing else {
            return
        }

        let positionsSnapshot = positions
        guard !positionsSnapshot.isEmpty else {
            summary = PortfolioSummary.empty(baseCurrency: baseCurrency, positions: [])
            errorMessage = nil
            statusMessage = "Noch keine Positionen."
            return
        }

        isRefreshing = true
        if manual {
            statusMessage = "Aktualisiere Kurse..."
        }

        defer {
            isRefreshing = false
        }

        let targetCurrencies = Set(
            positionsSnapshot.flatMap { [$0.normalizedPurchaseCurrency, $0.resolvedMarketCurrency] }
        ).subtracting([baseCurrency])
        let quoteRequests = positionsSnapshot.map {
            QuoteRequest(ticker: $0.normalizedTicker, quoteCurrency: $0.resolvedMarketCurrency)
        }

        var refreshErrors: [String] = []
        var refreshedAt = summary.refreshedAt

        async let ratesTask = marketDataService.fetchBaseToTargetRates(
            baseCurrency: baseCurrency,
            targetCurrencies: targetCurrencies
        )
        let quoteOutcomes = await marketDataService.fetchQuotes(for: quoteRequests)

        do {
            baseToTargetRates = try await ratesTask
        } catch {
            refreshErrors.append(error.localizedDescription)
        }

        for outcome in quoteOutcomes {
            switch outcome.result {
            case .success(let quote):
                quoteCache[outcome.ticker] = quote
                if refreshedAt == nil || quote.fetchedAt > refreshedAt! {
                    refreshedAt = quote.fetchedAt
                }
            case .failure(let error):
                refreshErrors.append("\(outcome.ticker): \(error.localizedDescription)")
            }
        }

        recomputeSummary(refreshedAt: refreshedAt)

        if refreshErrors.isEmpty {
            errorMessage = nil
        } else {
            errorMessage = refreshErrors.joined(separator: "\n")
        }

        if summary.resolvedPositions == summary.totalPositions {
            statusMessage = "Alle Positionen aktuell."
        } else {
            statusMessage = "\(summary.resolvedPositions) von \(summary.totalPositions) Positionen berechnet."
        }
    }

    private func recomputeSummary(refreshedAt: Date?) {
        summary = PortfolioMath.summary(
            for: positions,
            quotesByTicker: quoteCache,
            baseCurrency: baseCurrency,
            baseToTargetRates: baseToTargetRates,
            refreshedAt: refreshedAt
        )
    }

    private func persistPositions() {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(positions) else {
            return
        }
        defaults.set(data, forKey: Self.positionsDefaultsKey)
    }

    private func pruneQuoteCache() {
        let validTickers = Set(positions.map(\.normalizedTicker))
        quoteCache = quoteCache.filter { validTickers.contains($0.key) }
    }

    private func startRefreshLoop() {
        refreshLoopTask?.cancel()
        refreshLoopTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                await self.refresh(manual: false)
            }
        }
    }

    private static func loadPositions(from defaults: UserDefaults) -> [StockPosition] {
        guard let data = defaults.data(forKey: positionsDefaultsKey) else {
            return []
        }
        let decoder = JSONDecoder()
        return (try? decoder.decode([StockPosition].self, from: data)) ?? []
    }

    private static func loadBaseCurrency(from defaults: UserDefaults) -> String {
        if let savedCode = defaults.string(forKey: baseCurrencyDefaultsKey) {
            let normalized = MarketDataService.normalizeCurrency(savedCode)
            if normalized.count == 3 {
                return normalized
            }
        }

        if let localeCurrency = Locale.autoupdatingCurrent.currency?.identifier {
            let normalizedLocaleCurrency = MarketDataService.normalizeCurrency(localeCurrency)
            if normalizedLocaleCurrency.count == 3 {
                return normalizedLocaleCurrency
            }
        }

        return "USD"
    }
}
