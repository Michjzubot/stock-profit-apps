import Foundation

struct QuoteFetchOutcome: Sendable {
    var ticker: String
    var result: Result<MarketQuote, Error>
}

struct QuoteRequest: Sendable {
    var ticker: String
    var quoteCurrency: String
}

enum MarketDataError: LocalizedError {
    case invalidTicker
    case invalidResponse
    case symbolNotFound(String)
    case invalidQuotePayload(String)
    case invalidExchangeRates(String)

    var errorDescription: String? {
        switch self {
        case .invalidTicker:
            return "Der Ticker ist ungültig."
        case .invalidResponse:
            return "Der Marktdienst hat keine lesbare Antwort geliefert."
        case .symbolNotFound(let ticker):
            return "Für \(ticker) wurden keine Kurse gefunden."
        case .invalidQuotePayload(let ticker):
            return "Die Kursdaten für \(ticker) konnten nicht gelesen werden."
        case .invalidExchangeRates(let currency):
            return "Wechselkurse für \(currency) konnten nicht geladen werden."
        }
    }
}

struct MarketDataService: Sendable {
    nonisolated private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.httpAdditionalHeaders = [
            "User-Agent": "StockProfitMenuBar/1.0",
            "Accept": "application/json, text/plain;q=0.9, */*;q=0.8",
        ]
        return URLSession(configuration: configuration)
    }()

    nonisolated private let session: URLSession

    nonisolated init(session: URLSession = defaultSession) {
        self.session = session
    }

    nonisolated func fetchQuotes(for requests: [QuoteRequest]) async -> [QuoteFetchOutcome] {
        var seenTickers = Set<String>()
        let uniqueRequests = requests.filter { request in
            let ticker = request.ticker
            guard !ticker.isEmpty else { return false }
            return seenTickers.insert(ticker).inserted
        }

        return await withTaskGroup(of: QuoteFetchOutcome.self, returning: [QuoteFetchOutcome].self) { group in
            for request in uniqueRequests {
                group.addTask {
                    do {
                        let quote = try await fetchQuote(for: request)
                        return QuoteFetchOutcome(ticker: request.ticker, result: .success(quote))
                    } catch {
                        return QuoteFetchOutcome(ticker: request.ticker, result: .failure(error))
                    }
                }
            }

            var outcomes: [QuoteFetchOutcome] = []
            for await outcome in group {
                outcomes.append(outcome)
            }
            return outcomes.sorted { $0.ticker < $1.ticker }
        }
    }

    nonisolated func fetchBaseToTargetRates(
        baseCurrency: String,
        targetCurrencies: Set<String>
    ) async throws -> [String: Double] {
        let normalizedBase = Self.normalizeCurrency(baseCurrency)
        let normalizedTargets = targetCurrencies
            .map(Self.normalizeCurrency(_:))
            .filter { $0.count == 3 && $0 != normalizedBase }
            .sorted()

        guard normalizedBase.count == 3 else {
            throw MarketDataError.invalidExchangeRates(baseCurrency)
        }
        guard !normalizedTargets.isEmpty else {
            return [:]
        }

        var components = URLComponents(string: "https://api.frankfurter.app/latest")
        components?.queryItems = [
            URLQueryItem(name: "from", value: normalizedBase),
            URLQueryItem(name: "to", value: normalizedTargets.joined(separator: ",")),
        ]

        guard let url = components?.url else {
            throw MarketDataError.invalidExchangeRates(normalizedBase)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 15

        let (data, response) = try await session.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw MarketDataError.invalidExchangeRates(normalizedBase)
        }

        let rawObject = try JSONSerialization.jsonObject(with: data)
        guard
            let json = rawObject as? [String: Any],
            let rates = json["rates"] as? [String: Double]
        else {
            throw MarketDataError.invalidExchangeRates(normalizedBase)
        }

        return rates
    }

    nonisolated private func fetchQuote(for request: QuoteRequest) async throws -> MarketQuote {
        let ticker = request.ticker
        guard !ticker.isEmpty else {
            throw MarketDataError.invalidTicker
        }

        var components = URLComponents(string: "https://stooq.com/q/l/")
        components?.queryItems = [
            URLQueryItem(name: "s", value: ticker.lowercased()),
            URLQueryItem(name: "i", value: "d"),
        ]

        guard let url = components?.url else {
            throw MarketDataError.invalidTicker
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 15

        let (data, response) = try await session.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw MarketDataError.invalidResponse
        }

        return try parseQuotePayload(
            data,
            ticker: ticker,
            quoteCurrency: request.quoteCurrency
        )
    }

    nonisolated private func parseQuotePayload(
        _ data: Data,
        ticker: String,
        quoteCurrency: String
    ) throws -> MarketQuote {
        let content = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let line = content.split(whereSeparator: \.isNewline).first else {
            throw MarketDataError.invalidQuotePayload(ticker)
        }

        let fields = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 7 else {
            throw MarketDataError.invalidQuotePayload(ticker)
        }

        let closeValue = fields[6].trimmingCharacters(in: .whitespacesAndNewlines)
        guard closeValue != "N/D" else {
            throw MarketDataError.symbolNotFound(ticker)
        }
        guard let price = Double(closeValue) else {
            throw MarketDataError.invalidQuotePayload(ticker)
        }

        return MarketQuote(
            ticker: ticker,
            price: price,
            currency: Self.normalizeCurrency(quoteCurrency),
            fetchedAt: Date()
        )
    }

    nonisolated static func normalizeTicker(_ ticker: String) -> String {
        let trimmed = ticker
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        guard !trimmed.isEmpty else {
            return ""
        }
        guard !trimmed.contains(".") else {
            return trimmed
        }
        return "\(trimmed).US"
    }

    nonisolated static func normalizeCurrency(_ code: String) -> String {
        let filteredScalars = code.uppercased().unicodeScalars.filter { CharacterSet.letters.contains($0) }
        return String(String.UnicodeScalarView(filteredScalars.prefix(3)))
    }

    nonisolated static func inferredCurrency(for ticker: String) -> String? {
        let suffix = normalizeTicker(ticker).split(separator: ".").last.map(String.init) ?? ""
        return suffixCurrencyMap[suffix]
    }

    nonisolated private static let suffixCurrencyMap: [String: String] = [
        "US": "USD",
        "SW": "CHF",
        "VX": "CHF",
        "L": "GBP",
        "DE": "EUR",
        "DU": "EUR",
        "F": "EUR",
        "HM": "EUR",
        "MU": "EUR",
        "BE": "EUR",
        "PA": "EUR",
        "AS": "EUR",
        "MC": "EUR",
        "MI": "EUR",
        "BR": "EUR",
        "LS": "EUR",
        "VI": "EUR",
        "TO": "CAD",
        "V": "CAD",
        "OL": "NOK",
        "ST": "SEK",
        "CO": "DKK",
        "HE": "EUR",
        "IR": "EUR",
        "HK": "HKD",
        "AX": "AUD",
        "NZ": "NZD",
        "T": "JPY",
        "K": "KRW",
    ]
}
