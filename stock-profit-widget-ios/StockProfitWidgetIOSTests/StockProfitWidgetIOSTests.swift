import Foundation
import Testing
@testable import StockProfitWidgetIOS

struct StockProfitWidgetIOSTests {
    @Test("Ticker ohne Suffix werden als US-Ticker behandelt")
    func normalizesTickerWithoutExchangeSuffix() {
        #expect(MarketDataService.normalizeTicker("aapl") == "AAPL.US")
    }

    @Test("Gewinn wird in Basiswährung berechnet")
    func calculatesProfit() {
        let position = StockPosition(
            ticker: "NESN.SW",
            shareCount: 10,
            purchaseAmount: 900,
            purchaseCurrency: "CHF"
        )
        let quote = MarketQuote(
            ticker: "NESN.SW",
            price: 105,
            currency: "CHF",
            fetchedAt: Date(timeIntervalSince1970: 0)
        )

        let snapshot = PortfolioMath.snapshot(
            for: position,
            baseCurrency: "CHF",
            quote: quote,
            baseToTargetRates: [:]
        )

        #expect(snapshot.profitInBase == 150.0)
    }

    @Test("USD Werte werden nach CHF konvertiert")
    func convertsCurrencies() {
        let converted = PortfolioMath.convert(
            120,
            from: "USD",
            toBaseCurrency: "CHF",
            baseToTargetRates: ["USD": 1.2]
        )

        #expect(converted.map { abs($0 - 100) < 0.001 } == true)
    }
}
