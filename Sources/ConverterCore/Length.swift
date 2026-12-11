import Foundation

/// The units Converter Bar knows about. Add a case here (plus its millimeter
/// factor) to grow the converter later.
public enum LengthUnit: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case mm
    case cm
    case inch = "in"

    public var id: String { rawValue }
    public var symbol: String { rawValue }

    public var name: String {
        switch self {
        case .mm: return "Millimeters"
        case .cm: return "Centimeters"
        case .inch: return "Inches"
        }
    }

    /// How many millimeters make up one of this unit.
    public var millimeters: Double {
        switch self {
        case .mm: return 1
        case .cm: return 10
        case .inch: return 25.4
        }
    }

    /// Decimal places shown for a converted value (trailing zeros are trimmed).
    public var displayDecimals: Int {
        switch self {
        case .mm: return 2
        case .cm, .inch: return 3
        }
    }
}

public enum Length {
    public static func convert(_ value: Double, from: LengthUnit, to: LengthUnit) -> Double {
        if from == to { return value }
        return value * from.millimeters / to.millimeters
    }

    /// Formats a number with at most `decimals` places, rounding half up and
    /// trimming trailing zeros: 2.500 → "2.5", 25.00 → "25", 9.525 → "9.53".
    /// Always uses "." and no thousands separators, so it pastes cleanly into
    /// slicers and CAD tools.
    public static func format(_ value: Double, decimals: Int) -> String {
        guard value.isFinite else { return "" }
        // Doubles store 9.525 as 9.52499999…; go through a decimal string first
        // so the half-up rounding sees the number you actually meant.
        let posix = Locale(identifier: "en_US_POSIX")
        var cleaned = Decimal(string: String(format: "%.10f", value), locale: posix) ?? Decimal(value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cleaned, decimals, .plain)
        let text = NSDecimalNumber(decimal: rounded).stringValue
        return text == "-0" ? "0" : text
    }
}

/// Parses what you type into a field.
///
/// Accepts plain decimals ("25", "2.5", ".5", "5."), fractions ("3/8"),
/// mixed numbers ("1 3/8", "1-3/8"), a leading sign, a trailing inch mark
/// ("1 3/8\"") and a comma as the decimal separator ("2,5").
public enum InputParser {
    public static func parse(_ input: String) -> Double? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = s.last, "\"″”“".contains(last) { s.removeLast() }
        s = s.trimmingCharacters(in: .whitespaces)
        s = s.replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty else { return nil }

        var sign = 1.0
        if s.first == "-" || s.first == "−" {
            sign = -1
            s.removeFirst()
        } else if s.first == "+" {
            s.removeFirst()
        }
        s = s.trimmingCharacters(in: .whitespaces)

        // "3 / 8" → "3/8"
        while s.contains(" /") { s = s.replacingOccurrences(of: " /", with: "/") }
        while s.contains("/ ") { s = s.replacingOccurrences(of: "/ ", with: "/") }

        guard let magnitude = parseUnsigned(s) else { return nil }
        return sign * magnitude
    }

    private static func parseUnsigned(_ s: String) -> Double? {
        guard s.contains("/") else { return plainNumber(Substring(s)) }

        var whole = 0.0
        var fraction = Substring(s)
        if let separator = s.firstIndex(where: { $0 == " " || $0 == "-" }) {
            guard let w = plainNumber(s[..<separator]) else { return nil }
            whole = w
            fraction = s[s.index(after: separator)...].drop(while: { $0 == " " || $0 == "-" })
        }

        let parts = fraction.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let numerator = plainNumber(parts[0]),
              let denominator = plainNumber(parts[1]),
              denominator != 0
        else { return nil }
        return whole + numerator / denominator
    }

    /// Digits with at most one ".", nothing else (so no "inf", "nan", "1e5").
    private static func plainNumber(_ s: Substring) -> Double? {
        guard !s.isEmpty,
              s.allSatisfy({ ("0"..."9").contains($0) || $0 == "." }),
              s.filter({ $0 == "." }).count <= 1,
              s.contains(where: { ("0"..."9").contains($0) })
        else { return nil }
        if s == "." { return nil }
        if s.hasPrefix(".") { return Double("0" + s) }
        if s.hasSuffix(".") { return Double(s.dropLast()) }
        return Double(s)
    }
}

/// An inch value as a tape-measure style fraction, e.g. 1 3/8.
public struct InchFraction: Equatable, Sendable {
    public let isNegative: Bool
    public let whole: Int
    public let numerator: Int
    public let denominator: Int

    /// The fraction's value in inches.
    public var value: Double {
        let magnitude = Double(whole) + Double(numerator) / Double(denominator)
        return isNegative ? -magnitude : magnitude
    }

    /// "3/8", "1 3/8", "2", "-1 1/2", "0".
    public var display: String {
        let sign = isNegative && (whole != 0 || numerator != 0) ? "-" : ""
        if numerator == 0 { return sign + "\(whole)" }
        if whole == 0 { return sign + "\(numerator)/\(denominator)" }
        return sign + "\(whole) \(numerator)/\(denominator)"
    }

    /// The closest fraction whose denominator divides `maxDenominator`
    /// (16 → sixteenths, 64 → sixty-fourths), reduced to lowest terms.
    public static func nearest(to inches: Double, maxDenominator: Int) -> InchFraction? {
        guard inches.isFinite, abs(inches) < 1e9, maxDenominator > 0 else { return nil }
        let steps = Int((abs(inches) * Double(maxDenominator)).rounded())
        let whole = steps / maxDenominator
        var numerator = steps % maxDenominator
        var denominator = maxDenominator
        if numerator == 0 {
            denominator = 1
        } else {
            let divisor = gcd(numerator, denominator)
            numerator /= divisor
            denominator /= divisor
        }
        return InchFraction(isNegative: inches < 0, whole: whole, numerator: numerator, denominator: denominator)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var (a, b) = (a, b)
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }
}

/// One remembered conversion: what you typed, in which unit.
public struct HistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public let text: String
    public let value: Double
    public let unit: LengthUnit

    public init(id: UUID = UUID(), text: String, value: Double, unit: LengthUnit) {
        self.id = id
        self.text = text
        self.value = value
        self.unit = unit
    }
}
