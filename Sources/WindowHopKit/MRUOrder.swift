import Foundation

/// Where a removed item was in an `MRUOrder`, and whether a focus event put it there.
public struct MRUPlace: Equatable, Sendable {
    let index: Int
    let wasUsed: Bool
}

/// Most-recently-used ordering. Index 0 is the currently focused item;
/// index 1 is the previously focused one (the switcher's initial selection).
/// New items enter at the end and move to the front when focused,
/// matching AltTab's lastFocusOrder semantics.
public struct MRUOrder<ID: Hashable> {
    public private(set) var ids: [ID] = []
    /// The items whose place comes from a focus event; the others were only found.
    private var used: Set<ID> = []

    public init() {}

    /// Appends an item at the end if unknown. Returns true if it was added.
    @discardableResult
    public mutating func add(_ id: ID) -> Bool {
        guard !ids.contains(id) else { return false }
        ids.append(id)
        return true
    }

    /// Moves an item to the front (most recently used). Unknown items are inserted at the front.
    public mutating func focused(_ id: ID) {
        used.insert(id)
        if let index = ids.firstIndex(of: id) {
            guard index != 0 else { return }
            ids.remove(at: index)
        }
        ids.insert(id, at: 0)
    }

    /// Corrects the order from the windows on screen, at a session's start
    /// (#198). The items with a focus event keep their order; those that were only
    /// found follow, front to back, and then the ones that are not on screen. The
    /// item really in front then comes first, also when its focus event was missed.
    public mutating func reconcile(with reading: FrontOrder.Reading<ID>) {
        let depth = Dictionary(uniqueKeysWithValues: reading.frontToBack.enumerated().map { ($1, $0) })
        let found = ids.filter { !used.contains($0) }
        let visible = found.filter { depth[$0] != nil }.sorted { depth[$0, default: 0] < depth[$1, default: 0] }
        ids = ids.filter(used.contains) + visible + found.filter { depth[$0] == nil }
        if let front = reading.front, ids.contains(front) { focused(front) }
    }

    /// Removes an item and returns the place it had, nil when it was unknown.
    @discardableResult
    public mutating func remove(_ id: ID) -> MRUPlace? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        ids.remove(at: index)
        return MRUPlace(index: index, wasUsed: used.remove(id) != nil)
    }

    /// Adds an unknown item where a removed one was.
    public mutating func add(_ id: ID, at place: MRUPlace) {
        guard !ids.contains(id) else { return }
        ids.insert(id, at: min(place.index, ids.count))
        if place.wasUsed { used.insert(id) }
    }

    public func contains(_ id: ID) -> Bool {
        ids.contains(id)
    }
}
