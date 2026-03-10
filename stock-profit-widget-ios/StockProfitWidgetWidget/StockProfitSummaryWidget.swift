import SwiftUI
import WidgetKit

struct StockProfitEntry: TimelineEntry {
    var date: Date
    var summary: PortfolioSummary
    var errorMessage: String?
}

struct StockProfitProvider: TimelineProvider {
    private let loader = PortfolioSnapshotLoader()

    func placeholder(in context: Context) -> StockProfitEntry {
        sampleEntry
    }

    func getSnapshot(in context: Context, completion: @escaping (StockProfitEntry) -> Void) {
        if context.isPreview {
            completion(sampleEntry)
            return
        }
        Task {
            completion(await liveEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StockProfitEntry>) -> Void) {
        Task {
            let entry = await liveEntry()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func liveEntry() async -> StockProfitEntry {
        let stored = SharedPortfolioStore.load()
        let result = await loader.load(positions: stored.positions, baseCurrency: stored.baseCurrency)
        return StockProfitEntry(date: Date(), summary: result.summary, errorMessage: result.errorMessage)
    }

    private var sampleEntry: StockProfitEntry {
        let samplePosition = StockPosition(
            ticker: "AAPL",
            shareCount: 5,
            purchaseAmount: 900,
            purchaseCurrency: "USD"
        )
        let sampleQuote = MarketQuote(
            ticker: "AAPL.US",
            price: 215,
            currency: "USD",
            fetchedAt: Date()
        )
        let summary = PortfolioMath.summary(
            for: [samplePosition],
            quotesByTicker: ["AAPL.US": sampleQuote],
            baseCurrency: "USD",
            baseToTargetRates: [:],
            refreshedAt: Date()
        )
        return StockProfitEntry(date: Date(), summary: summary, errorMessage: nil)
    }
}

struct StockProfitSummaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedConstants.widgetKind, provider: StockProfitProvider()) { entry in
            StockProfitWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Aktiengewinn")
        .description("Zeigt den gesamten Gewinn deiner Aktienkäufe an.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .systemExtraLarge,
            .accessoryInline,
            .accessoryCircular,
            .accessoryRectangular,
        ])
    }
}

private struct StockProfitWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family

    let entry: StockProfitEntry

    var body: some View {
        content
            .foregroundStyle(entry.summary.profit >= 0 ? .green : .red)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            amountText(fontSize: 14, weight: .semibold)
        case .accessoryCircular:
            amountText(fontSize: 11, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(6)
        case .accessoryRectangular:
            amountText(fontSize: 18, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .systemSmall:
            amountText(fontSize: 24, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .systemMedium:
            amountText(fontSize: 30, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .systemLarge:
            amountText(fontSize: 38, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .systemExtraLarge:
            amountText(fontSize: 46, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        @unknown default:
            amountText(fontSize: 30, weight: .bold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func amountText(fontSize: CGFloat, weight: Font.Weight) -> some View {
        Text(widgetAmount)
            .font(.system(size: fontSize, weight: weight, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.2)
    }

    private var widgetAmount: String {
        let sign = entry.summary.profit > 0 ? "+" : entry.summary.profit < 0 ? "-" : ""
        let amount = CurrencyFormatting.number(abs(entry.summary.profit), minFractionDigits: 2, maxFractionDigits: 2)
        return "\(sign)\(amount)\(entry.summary.baseCurrency.uppercased())"
    }
}
