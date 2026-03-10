import Foundation

enum CurrencyFormatting {
    static func menuBarAmount(_ amount: Double, code: String) -> String {
        let sign = amount > 0 ? "+" : amount < 0 ? "-" : ""
        let absoluteAmount = abs(amount)

        if absoluteAmount >= 1_000_000 {
            return "\(sign)\(number(absoluteAmount / 1_000_000, minFractionDigits: 0, maxFractionDigits: 1))M \(code)"
        }
        if absoluteAmount >= 10_000 {
            return "\(sign)\(number(absoluteAmount / 1_000, minFractionDigits: 0, maxFractionDigits: 1))K \(code)"
        }
        return "\(sign)\(number(absoluteAmount, minFractionDigits: 2, maxFractionDigits: 2)) \(code)"
    }

    static func signedAmount(_ amount: Double, code: String) -> String {
        let sign = amount > 0 ? "+" : amount < 0 ? "-" : ""
        return "\(sign)\(number(abs(amount), minFractionDigits: 2, maxFractionDigits: 2)) \(code)"
    }

    static func unsignedAmount(_ amount: Double, code: String) -> String {
        "\(number(amount, minFractionDigits: 2, maxFractionDigits: 2)) \(code)"
    }

    static func number(
        _ value: Double,
        minFractionDigits: Int = 0,
        maxFractionDigits: Int = 2
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = minFractionDigits
        formatter.maximumFractionDigits = maxFractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(maxFractionDigits)f", value)
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
