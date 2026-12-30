import Foundation

/// Decides when a folder whose members have all vanished may be removed.
///
/// An app that is replacing itself during an update is briefly absent from disk.
/// A scan in that window looks exactly like an uninstall, so a folder is removed
/// only when it is still empty after `confirmationInterval`.
struct EmptiedFolderGate {
    struct Decision: Equatable {
        /// Folders to keep unchanged until a later scan.
        var held: Set<String> = []
        /// Seconds until the earliest held folder can be confirmed.
        var nextCheck: TimeInterval?
    }

    let confirmationInterval: TimeInterval
    private var firstSeenEmpty: [String: Date] = [:]

    init(confirmationInterval: TimeInterval) {
        self.confirmationInterval = confirmationInterval
    }

    /// `emptied` lists every folder this scan found without any remaining member.
    /// Folders not listed have recovered or are gone, so their record is dropped.
    mutating func evaluate(emptied: Set<String>, now: Date) -> Decision {
        firstSeenEmpty = firstSeenEmpty.filter { emptied.contains($0.key) }
        var decision = Decision()
        for id in emptied {
            let firstSeen = firstSeenEmpty[id] ?? now
            // A clock set backwards must not hold a folder indefinitely.
            let elapsed = max(0, now.timeIntervalSince(firstSeen))
            if elapsed >= confirmationInterval {
                firstSeenEmpty.removeValue(forKey: id)
                continue
            }
            firstSeenEmpty[id] = min(firstSeen, now)
            decision.held.insert(id)
            let remaining = confirmationInterval - elapsed
            decision.nextCheck = min(decision.nextCheck ?? remaining, remaining)
        }
        return decision
    }
}
