import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var baseCurrencyDraft = ""
    @State private var editingPosition: StockPosition?
    @State private var isPresentingNewPosition = false

    var body: some View {
        NavigationStack {
            List {
                summarySection
                baseCurrencySection
                positionsSection
            }
            .navigationTitle("Aktiengewinn")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        if store.isRefreshing {
                            ProgressView()
                        } else {
                            Label("Aktualisieren", systemImage: "arrow.clockwise")
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPresentingNewPosition = true
                    } label: {
                        Label("Neu", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $isPresentingNewPosition) {
                PositionEditorSheet(position: nil) { store.upsert($0) }
            }
            .sheet(item: $editingPosition) { position in
                PositionEditorSheet(position: position) { store.upsert($0) }
            }
            .onAppear {
                if baseCurrencyDraft.isEmpty {
                    baseCurrencyDraft = store.baseCurrency
                }
            }
        }
    }

    private var summarySection: some View {
        Section("Gesamt") {
            VStack(alignment: .leading, spacing: 10) {
                Text(CurrencyFormatting.signedAmount(store.summary.profit, code: store.baseCurrency))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(store.summary.profit >= 0 ? .green : .red)
                    .monospacedDigit()

                HStack {
                    metricBlock(title: "Investiert", value: CurrencyFormatting.unsignedAmount(store.summary.invested, code: store.baseCurrency))
                    Spacer()
                    metricBlock(title: "Marktwert", value: CurrencyFormatting.unsignedAmount(store.summary.marketValue, code: store.baseCurrency))
                }

                if let refreshedAt = store.summary.refreshedAt {
                    Text("Stand: \(CurrencyFormatting.dateTime(refreshedAt))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let errorMessage = store.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var baseCurrencySection: some View {
        Section("Basiswährung") {
            HStack {
                TextField("CHF", text: $baseCurrencyDraft)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button("Setzen") {
                    store.setBaseCurrency(baseCurrencyDraft)
                    baseCurrencyDraft = store.baseCurrency
                }
            }
        }
    }

    @ViewBuilder
    private var positionsSection: some View {
        Section("Positionen") {
            if store.summary.positions.isEmpty {
                Text("Noch keine Positionen erfasst.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.summary.positions) { snapshot in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(snapshot.position.normalizedTicker)
                                    .font(.headline)
                                Text("\(CurrencyFormatting.number(snapshot.position.shareCount, minFractionDigits: 0, maxFractionDigits: 4)) Aktien")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let profit = snapshot.profitInBase {
                                Text(CurrencyFormatting.signedAmount(profit, code: store.baseCurrency))
                                    .font(.headline)
                                    .foregroundStyle(profit >= 0 ? .green : .red)
                                    .monospacedDigit()
                            } else {
                                Text("-.-- \(store.baseCurrency)")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text("Kauf: \(CurrencyFormatting.unsignedAmount(snapshot.position.purchaseAmount, code: snapshot.position.normalizedPurchaseCurrency))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        if let quote = snapshot.quote {
                            Text("Kurs: \(CurrencyFormatting.unsignedAmount(quote.price, code: quote.currency))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        if let statusMessage = snapshot.statusMessage {
                            Text(statusMessage)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.delete(snapshot.position)
                        } label: {
                            Label("Löschen", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            editingPosition = snapshot.position
                        } label: {
                            Label("Bearbeiten", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
            }
        }
    }

    private func metricBlock(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
    }
}

private struct PositionEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let position: StockPosition?
    private let onSave: (StockPosition) -> Void

    @State private var ticker: String
    @State private var shareCount: String
    @State private var purchaseAmount: String
    @State private var purchaseCurrency: String
    @State private var marketCurrencyOverride: String
    @State private var validationMessage: String?

    init(position: StockPosition?, onSave: @escaping (StockPosition) -> Void) {
        self.position = position
        self.onSave = onSave
        _ticker = State(initialValue: position?.ticker ?? "")
        _shareCount = State(initialValue: position.map { CurrencyFormatting.number($0.shareCount, minFractionDigits: 0, maxFractionDigits: 4) } ?? "")
        _purchaseAmount = State(initialValue: position.map { CurrencyFormatting.number($0.purchaseAmount, minFractionDigits: 0, maxFractionDigits: 2) } ?? "")
        _purchaseCurrency = State(initialValue: position?.purchaseCurrency ?? "")
        _marketCurrencyOverride = State(initialValue: position?.marketCurrencyOverride ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Position") {
                    TextField("Ticker", text: $ticker)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("Anzahl Aktien", text: $shareCount)
                        .keyboardType(.decimalPad)
                    TextField("Kaufpreis total", text: $purchaseAmount)
                        .keyboardType(.decimalPad)
                    TextField("Kaufwährung", text: $purchaseCurrency)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("Marktwährung optional", text: $marketCurrencyOverride)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }

                Section {
                    Text("Ticker ohne Suffix werden als US-Titel interpretiert. Für Schweizer Titel z. B. `NESN.SW` verwenden.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(position == nil ? "Neue Position" : "Bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                }
            }
        }
    }

    private func save() {
        let normalizedTicker = ticker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalizedTicker.isEmpty else {
            validationMessage = "Bitte einen Ticker eingeben."
            return
        }
        guard let parsedShareCount = parseNumber(shareCount), parsedShareCount > 0 else {
            validationMessage = "Bitte eine gültige Aktienanzahl eingeben."
            return
        }
        guard let parsedPurchaseAmount = parseNumber(purchaseAmount), parsedPurchaseAmount > 0 else {
            validationMessage = "Bitte einen gültigen Kaufpreis eingeben."
            return
        }
        let normalizedPurchaseCurrency = MarketDataService.normalizeCurrency(purchaseCurrency)
        guard normalizedPurchaseCurrency.count == 3 else {
            validationMessage = "Bitte eine 3-stellige Kaufwährung eingeben."
            return
        }
        let normalizedMarketCurrencyOverride = MarketDataService.normalizeCurrency(marketCurrencyOverride)
        if !normalizedMarketCurrencyOverride.isEmpty && normalizedMarketCurrencyOverride.count != 3 {
            validationMessage = "Die Marktwährung muss leer oder 3-stellig sein."
            return
        }

        onSave(
            StockPosition(
                id: position?.id ?? UUID(),
                ticker: normalizedTicker,
                shareCount: parsedShareCount,
                purchaseAmount: parsedPurchaseAmount,
                purchaseCurrency: normalizedPurchaseCurrency,
                marketCurrencyOverride: normalizedMarketCurrencyOverride.isEmpty ? nil : normalizedMarketCurrencyOverride
            )
        )
        dismiss()
    }

    private func parseNumber(_ value: String) -> Double? {
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }
}
