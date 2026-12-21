import Foundation

nonisolated enum Units {
    static let lbPerKg = 2.20462
    static let cmPerInch = 2.54

    static func kg(fromLb lb: Double) -> Double { lb / lbPerKg }
    static func lb(fromKg kg: Double) -> Double { kg * lbPerKg }

    static func feetAndInches(fromCm cm: Double) -> (feet: Int, inches: Int) {
        let totalInches = Int((cm / cmPerInch).rounded())
        return (totalInches / 12, totalInches % 12)
    }

    static func cm(feet: Int, inches: Int) -> Double {
        Double(feet * 12 + inches) * cmPerInch
    }

    static func height(_ cm: Double, metric: Bool) -> String {
        if metric { return "\(number(cm, maxFraction: 0)) cm" }
        let (ft, inch) = feetAndInches(fromCm: cm)
        return "\(ft)′ \(inch)″"
    }

    /// Display-unit value of a stored kg weight.
    static func display(_ kg: Double, metric: Bool) -> Double { metric ? kg : lb(fromKg: kg) }
    /// The stored kg weight of a value typed in the display unit; the inverse of `display`.
    static func kg(fromDisplay value: Double, metric: Bool) -> Double { metric ? value : kg(fromLb: value) }

    static func weight(_ kg: Double, metric: Bool) -> String {
        metric ? "\(number(kg)) kg" : "\(number(kg * lbPerKg)) lb"
    }

    /// Tape measurements are stored in cm and shown in cm or inches.
    static func displayLength(_ cm: Double, metric: Bool) -> Double { metric ? cm : cm / cmPerInch }

    static func length(_ cm: Double, metric: Bool) -> String {
        metric ? "\(number(cm)) cm" : "\(number(cm / cmPerInch, maxFraction: 2)) in"
    }

    static func number(_ value: Double, maxFraction: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...maxFraction)))
    }

    /// "+0.25%", "−0.4%", "0%".
    static func percent(_ value: Double) -> String {
        signed(value) { number($0, maxFraction: 2) } + "%"
    }

    /// A change with its sign, the same on every screen: "+2.5 kg", "−1.2 cm" (a true minus, not
    /// a hyphen). A change that rounds to nothing in `format` has no sign, or reads `zero`.
    static func signed(_ value: Double, zero: String? = nil, _ format: (Double) -> String) -> String {
        let body = format(abs(value))
        if body == format(0) { return zero ?? body }
        return (value < 0 ? "−" : "+") + body
    }

    static func signedWeight(_ kg: Double, metric: Bool, zero: String? = nil) -> String {
        signed(kg, zero: zero) { weight($0, metric: metric) }
    }

    static func signedLength(_ cm: Double, metric: Bool, zero: String? = nil) -> String {
        signed(cm, zero: zero) { length($0, metric: metric) }
    }

    static func rpeLabel(_ rpe: Double) -> String {
        let left = max(0, 10 - rpe)
        let leftText = left == left.rounded() ? "\(Int(left))" : number(left)
        return "RPE \(number(rpe)) · \(leftText) left"
    }
}
