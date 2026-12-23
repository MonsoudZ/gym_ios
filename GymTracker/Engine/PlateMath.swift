import Foundation

/// What goes on each side of a barbell for a weight, from the plates the lifter owns. All in the
/// lifter's display unit: 45 lb plates are 45, not 20.41 kg, so nothing is rounded twice.
nonisolated enum PlateMath {
    static let poundPlates: [Double] = [45, 35, 25, 10, 5, 2.5]
    static let kilogramPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    static func standardPlates(metric: Bool) -> [Double] { metric ? kilogramPlates : poundPlates }
    /// The bar WarmupRule starts from: 20 kg, or 45 lb.
    static func barWeight(metric: Bool) -> Double { metric ? 20 : 45 }

    struct Loading: Equatable, Sendable {
        /// Heaviest first, one side.
        var perSide: [Double]
        var bar: Double
        /// What could not be loaded, both sides together: zero when the plates make the weight.
        var shortBy: Double
        var total: Double { bar + 2 * perSide.reduce(0, +) }
    }

    /// The fewest plates that make `total`, or the nearest weight under it they can make. Nil
    /// below the bar. Plates come in pairs, as many pairs of each as needed.
    static func loading(total: Double, bar: Double, plates: [Double]) -> Loading? {
        guard total >= bar else { return nil }
        // Quarter units, so 1.25 kg and 2.5 lb are whole numbers.
        func q(_ x: Double) -> Int { Int((x * 4).rounded()) }
        let sizes = Set(plates.map(q).filter { $0 > 0 }).sorted(by: >)
        let target = q((total - bar) / 2)
        guard target > 0 else { return Loading(perSide: [], bar: bar, shortBy: 0) }
        // fewest[a]: fewest plates making exactly a per side; Int.max where none can.
        var fewest = [Int](repeating: .max, count: target + 1)
        fewest[0] = 0
        for amount in 1...target {
            for size in sizes where size <= amount && fewest[amount - size] != .max {
                fewest[amount] = min(fewest[amount], fewest[amount - size] + 1)
            }
        }
        guard let reached = (0...target).reversed().first(where: { fewest[$0] != .max }) else { return nil }
        // Walk back heaviest first, so the bar is read as 45 + 25, not 25 + 45.
        var perSide: [Int] = []
        var left = reached
        while left > 0 {
            guard let size = sizes.first(where: { $0 <= left && fewest[left - $0] == fewest[left] - 1 }) else { break }
            perSide.append(size)
            left -= size
        }
        return Loading(perSide: perSide.map { Double($0) / 4 }, bar: bar, shortBy: Double(target - reached) / 2)
    }

    /// "45 + 25", "Empty bar".
    static func describe(_ loading: Loading) -> String {
        loading.perSide.isEmpty ? "Empty bar" : loading.perSide.map { Units.number($0, maxFraction: 2) }.joined(separator: " + ")
    }

    /// The plates the lifter owns: the standard set less the ones they switched off, stored as
    /// "2.5,35" in their unit.
    static func owned(metric: Bool, missing: String) -> [Double] {
        let off = Set(missing.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) })
        return standardPlates(metric: metric).filter { !off.contains($0) }
    }

    /// Written with a dot whatever the locale, since `owned` reads it back with Double().
    static func missingString(_ plates: Set<Double>) -> String {
        plates.sorted().map { String($0) }.joined(separator: ",")
    }
}
