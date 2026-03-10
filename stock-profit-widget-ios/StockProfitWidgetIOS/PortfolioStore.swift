import Combine
import Foundation
import WidgetKit

@MainActor
final class PortfolioStore: ObservableObject {
    @Published private(set) var positions: [StockPosition]
    @Published private(set) var baseCurrency: String
    @Published private(set) var summary: PortfolioSummary
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?

    private let loader = PortfolioSnapshotLoader()

    init() {
        let stored = SharedPortfolioStore.load()
        positions = stored.positions
        baseCurrency = stored.baseCurrency
        summary = PortfolioSummary.empty(baseCurrency: stored.baseCurrency, positions: stored.positions)
    }

    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        let result = await loader.load(positions: positions, baseCurrency: baseCurrency)
        summary = result.summary
        errorMessage = result.errorMessage
    }

    func setBaseCurrency(_ code: String) {
        let normalized = MarketDataService.normalizeCurrency(code)
        guard normalized.count == 3 else { return }
        baseCurrency = normalized
        persistAndReloadWidget()
    }

    func upsert(_ position: StockPosition) {
        if let index = positions.firstIndex(where: { $0.id == position.id }) {
            positions[index] = position
        } else {
            positions.append(position)
        }
        positions.sort { $0.normalizedTicker < $1.normalizedTicker }
        persistAndReloadWidget()
    }

    func delete(_ position: StockPosition) {
        positions.removeAll { $0.id == position.id }
        persistAndReloadWidget()
    }

    private func persistAndReloadWidget() {
        SharedPortfolioStore.save(positions: positions, baseCurrency: baseCurrency)
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await refresh()
        }
    }
}
