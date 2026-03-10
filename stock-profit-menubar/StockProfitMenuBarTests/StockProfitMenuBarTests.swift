import Foundation
import Testing
@testable import StockProfitMenuBar

struct StockProfitMenuBarTests {
    @Test("Ticker ohne Suffix werden als US-Ticker behandelt")
    func normalizesTickerWithoutExchangeSuffix() {
        #expect(MarketDataService.normalizeTicker("aapl") == "AAPL.US")
        #expect(MarketDataService.inferredCurrency(for: "AAPL") == "USD")
    }

    @Test("Gewinn wird mit Basiswährung korrekt berechnet")
    func calculatesProfitInBaseCurrency() {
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

        #expect(snapshot.investedInBase == 900.0)
        #expect(snapshot.marketValueInBase == 1050.0)
        #expect(snapshot.profitInBase == 150.0)
    }

    @Test("USD Positionen werden per Wechselkurs in CHF aggregiert")
    func convertsUsdValuesIntoBaseCurrency() {
        let position = StockPosition(
            ticker: "AAPL",
            shareCount: 4,
            purchaseAmount: 720,
            purchaseCurrency: "USD"
        )
        let quote = MarketQuote(
            ticker: "AAPL.US",
            price: 210,
            currency: "USD",
            fetchedAt: Date(timeIntervalSince1970: 0)
        )

        let snapshot = PortfolioMath.snapshot(
            for: position,
            baseCurrency: "CHF",
            quote: quote,
            baseToTargetRates: ["USD": 1.2]
        )

        #expect(snapshot.investedInBase.map { abs($0 - 600) < 0.001 } == true)
        #expect(snapshot.marketValueInBase.map { abs($0 - 700) < 0.001 } == true)
        #expect(snapshot.profitInBase.map { abs($0 - 100) < 0.001 } == true)
    }
}
