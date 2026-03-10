import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var baseCurrencyDraft = ""
    @State private var editorPayload: PositionEditorPayload?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
            controlsSection
            positionSection
            footerSection
        }
        .padding(16)
        .frame(width: 460, height: 620)
        .onAppear {
            if baseCurrencyDraft.isEmpty {
                baseCurrencyDraft = store.baseCurrency
            }
        }
        .sheet(item: $editorPayload) { payload in
            PositionEditorSheet(position: payload.position) { savedPosition in
                store.upsert(savedPosition)
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Gesamtgewinn")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(CurrencyFormatting.signedAmount(store.summary.profit, code: store.baseCurrency))
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .monospacedDigit()

            HStack(spacing: 12) {
                SummaryCard(
                    title: "Investiert",
                    value: CurrencyFormatting.unsignedAmount(store.summary.invested, code: store.baseCurrency)
                )
                SummaryCard(
                    title: "Marktwert",
                    value: CurrencyFormatting.unsignedAmount(store.summary.marketValue, code: store.baseCurrency)
                )
            }

            HStack(spacing: 8) {
                Label(store.statusMessage, systemImage: store.isRefreshing ? "arrow.triangle.2.circlepath" : "chart.line.uptrend.xyaxis")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()

                if let refreshedAt = store.summary.refreshedAt {
                    Text("Stand: \(CurrencyFormatting.dateTime(refreshedAt))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let errorMessage = store.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .lineLimit(3)
            }
        }
    }

    private var controlsSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Basiswährung")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("CHF", text: $baseCurrencyDraft)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 72)
                        .onSubmit {
                            applyBaseCurrency()
                        }

                    Button("Setzen") {
                        applyBaseCurrency()
                    }
                }
            }

            Spacer()

            Button("Aktualisieren") {
                Task {
                    await store.refresh()
                }
            }
            .disabled(store.positions.isEmpty)

            Button("Neue Position") {
                editorPayload = PositionEditorPayload(position: nil)
            }
        }
    }

    @ViewBuilder
    private var positionSection: some View {
        if store.summary.positions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Noch keine Positionen")
                    .font(.headline)
                Text("Lege Käufe mit Anzahl, Ticker, Gesamtpreis und Kaufwährung an. Der Gewinn wird danach direkt in der Menubar angezeigt.")
                    .foregroundStyle(.secondary)
                Text("Ticker ohne Suffix werden als US-Aktien interpretiert, z. B. AAPL -> AAPL.US. Für andere Börsen direkt das Börsenkürzel verwenden, z. B. NESN.SW.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(store.summary.positions) { snapshot in
                        PositionCard(
                            snapshot: snapshot,
                            baseCurrency: store.baseCurrency,
                            onEdit: {
                                editorPayload = PositionEditorPayload(position: snapshot.position)
                            },
                            onDelete: {
                                store.deletePosition(snapshot.position)
                            }
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var footerSection: some View {
        HStack {
            Text("\(store.summary.resolvedPositions) / \(store.summary.totalPositions) Positionen im Gewinnwert enthalten")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Beenden") {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    private func applyBaseCurrency() {
        store.setBaseCurrency(baseCurrencyDraft)
        baseCurrencyDraft = store.baseCurrency
    }
}

private struct SummaryCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct PositionCard: View {
    let snapshot: PositionSnapshot
    let baseCurrency: String
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.position.displayTicker)
                        .font(.headline)

                    Text("\(CurrencyFormatting.number(snapshot.position.shareCount, minFractionDigits: 0, maxFractionDigits: 4)) Aktien")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text("Kauf: \(CurrencyFormatting.unsignedAmount(snapshot.position.purchaseAmount, code: snapshot.position.normalizedPurchaseCurrency))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    if let profit = snapshot.profitInBase {
                        Text(CurrencyFormatting.signedAmount(profit, code: baseCurrency))
                            .font(.headline)
                            .foregroundStyle(profit >= 0 ? .green : .red)
                            .monospacedDigit()
                    } else {
                        Text("-.-- \(baseCurrency)")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    Text("Gewinn")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let quote = snapshot.quote {
                HStack {
                    Text("Kurs: \(CurrencyFormatting.unsignedAmount(quote.price, code: quote.currency))")
                    Spacer()
                    if let marketValueInBase = snapshot.marketValueInBase {
                        Text("Marktwert: \(CurrencyFormatting.unsignedAmount(marketValueInBase, code: baseCurrency))")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            if let statusMessage = snapshot.statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            HStack {
                if let override = snapshot.position.marketCurrencyOverride {
                    Text("Marktwährung: \(override)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Marktwährung: \(snapshot.position.resolvedMarketCurrency)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Bearbeiten", action: onEdit)
                    .buttonStyle(.borderless)

                Button("Löschen", role: .destructive, action: onDelete)
                    .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct PositionEditorPayload: Identifiable {
    let id = UUID()
    let position: StockPosition?
}

private struct PositionEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let existingPosition: StockPosition?
    private let onSave: (StockPosition) -> Void

    @State private var ticker: String
    @State private var shareCount: String
    @State private var purchaseAmount: String
    @State private var purchaseCurrency: String
    @State private var marketCurrencyOverride: String
    @State private var validationMessage: String?

    init(position: StockPosition?, onSave: @escaping (StockPosition) -> Void) {
        self.existingPosition = position
        self.onSave = onSave
        _ticker = State(initialValue: position?.ticker ?? "")
        _shareCount = State(initialValue: position.map { CurrencyFormatting.number($0.shareCount, minFractionDigits: 0, maxFractionDigits: 4) } ?? "")
        _purchaseAmount = State(initialValue: position.map { CurrencyFormatting.number($0.purchaseAmount, minFractionDigits: 0, maxFractionDigits: 2) } ?? "")
        _purchaseCurrency = State(initialValue: position?.purchaseCurrency ?? "")
        _marketCurrencyOverride = State(initialValue: position?.marketCurrencyOverride ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(existingPosition == nil ? "Neue Position" : "Position bearbeiten")
                .font(.title2)
                .bold()

            Group {
                inputRow(title: "Ticker", text: $ticker, placeholder: "AAPL oder NESN.SW")
                inputRow(title: "Anzahl Aktien", text: $shareCount, placeholder: "10")
                inputRow(title: "Kaufpreis total", text: $purchaseAmount, placeholder: "1500")
                inputRow(title: "Kaufwährung", text: $purchaseCurrency, placeholder: "CHF")
                inputRow(title: "Marktwährung optional", text: $marketCurrencyOverride, placeholder: "USD")
            }

            Text("Ticker ohne Börsen-Suffix werden automatisch als US-Titel behandelt. Für Schweizer Titel z. B. `.SW` anhängen.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let validationMessage {
                Text(validationMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()

                Button("Abbrechen") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Speichern") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func inputRow(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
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

        let position = StockPosition(
            id: existingPosition?.id ?? UUID(),
            ticker: normalizedTicker,
            shareCount: parsedShareCount,
            purchaseAmount: parsedPurchaseAmount,
            purchaseCurrency: normalizedPurchaseCurrency,
            marketCurrencyOverride: normalizedMarketCurrencyOverride.isEmpty ? nil : normalizedMarketCurrencyOverride
        )

        onSave(position)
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
