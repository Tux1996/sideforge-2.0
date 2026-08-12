import Foundation
import Observation

/// Central, in-process log every long-running operation posts progress into. `SideforgeUI`'s
/// Activity screen observes this directly; nothing else renders progress UI of its own, which
/// is what lets a user navigate away from a screen without losing progress (spec item 33).
///
/// Phase 1 keeps this in-memory only. Persisting history across relaunches is added once
/// DownloadKit/SigningKit have real operations to persist.
@MainActor
@Observable
public final class ActivityStore {
    public private(set) var records: [ActivityRecord] = []

    public init() {}

    /// Starts tracking a new operation. Returns the record's id so the caller can post updates.
    @discardableResult
    public func begin(_ record: ActivityRecord) -> ActivityRecord.ID {
        records.insert(record, at: 0)
        return record.id
    }

    /// Applies an in-place update to an existing record (e.g. progress, state transition).
    /// No-op if the record no longer exists.
    public func update(id: ActivityRecord.ID, _ transform: (inout ActivityRecord) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        transform(&records[index])
        records[index].updatedAt = .now
    }

    public func records(ofKind kind: ActivityKind) -> [ActivityRecord] {
        records.filter { $0.kind == kind }
    }

    public func clearCompleted() {
        records.removeAll { $0.state.isTerminal }
    }
}
