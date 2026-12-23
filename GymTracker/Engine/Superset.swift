import Foundation

/// Supersets (DESIGN.md §2.7): exercises done back to back, one set of each, with the rest
/// after the round rather than after every set. A day or session keeps them as links: the
/// ids of exercises joined to the one after them, so the order alone says who pairs with whom
/// and an exercise dropped from the middle simply closes the gap.
nonisolated enum Superset {
    /// The exercises in order, cut into runs joined by links. An exercise on its own is a group of one.
    static func groups<ID: Hashable>(order: [ID], links: Set<ID>) -> [[ID]] {
        var groups: [[ID]] = []
        var current: [ID] = []
        for id in order {
            current.append(id)
            if !links.contains(id) {
                groups.append(current)
                current = []
            }
        }
        // A link on the last exercise joins it to nothing.
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    /// "A1", "A2", "B1"… for exercises in a superset; none for those on their own. The letters
    /// count supersets only, so the first superset is A wherever it falls in the day.
    static func labels<ID: Hashable>(order: [ID], links: Set<ID>) -> [ID: String] {
        var labels: [ID: String] = [:]
        var letter = 0
        for group in groups(order: order, links: links) where group.count > 1 {
            let name = letterName(letter)
            for (index, id) in group.enumerated() { labels[id] = "\(name)\(index + 1)" }
            letter += 1
        }
        return labels
    }

    /// The group `id` is in, or just `id` when it is on its own.
    static func group<ID: Hashable>(of id: ID, order: [ID], links: Set<ID>) -> [ID] {
        groups(order: order, links: links).first { $0.contains(id) } ?? [id]
    }

    /// Whether a set of `id` ends a round: only the group's last exercise starts the rest.
    static func restsAfter<ID: Hashable>(_ id: ID, order: [ID], links: Set<ID>) -> Bool {
        group(of: id, order: order, links: links).last == id
    }

    /// The exercise to go to after a set of `id`: the next one in its superset, back to the
    /// first after the last. Nil on its own.
    static func next<ID: Hashable>(after id: ID, order: [ID], links: Set<ID>) -> ID? {
        let members = group(of: id, order: order, links: links)
        guard members.count > 1, let index = members.firstIndex(of: id) else { return nil }
        return members[(index + 1) % members.count]
    }

    /// The rest after a round: the longest of its exercises', since the round loads all of them.
    static func restSeconds(_ restByExercise: [Int]) -> Int {
        restByExercise.max() ?? 0
    }

    /// Joins `id` to the exercise after it, or splits it from that one. Splitting the middle
    /// of a three-way superset leaves the first two together and the third on its own.
    static func toggledLink<ID: Hashable>(_ id: ID, in links: [ID]) -> [ID] {
        links.contains(id) ? links.filter { $0 != id } : links + [id]
    }

    /// Takes `id` out of its superset altogether: its own link and the one into it from before.
    static func removing<ID: Hashable>(_ id: ID, order: [ID], links: [ID]) -> [ID] {
        var drop: Set<ID> = [id]
        if let index = order.firstIndex(of: id), index > 0 { drop.insert(order[index - 1]) }
        return links.filter { !drop.contains($0) }
    }

    private static func letterName(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return index < letters.count ? String(letters[index]) : "S\(index + 1)"
    }
}
