import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync

/// Holds what an app can say about sync, and reads it again when the app
/// comes forward.
@MainActor
@Observable
final public class SyncMonitor {
    public init() {}

    public private(set) var account: CloudAccount = .unknown
    public private(set) var lastChange: Date?

    /// False until the first read finishes. Only then does `.unknown` mean
    /// that iCloud was asked and would not say, rather than "not asked yet".
    public private(set) var hasChecked = false

    /// True only while the first read is still out.
    public var isConnecting: Bool { !hasChecked }

    /// What the rows and the badge say about the account.
    public var title: LocalizedStringKey {
        if isConnecting { return "Connecting…" }
        switch account {
        case .available: return "Up to date"
        case .restricted: return "Not allowed"
        case .noAccount, .unknown: return "Not connected"
        }
    }

    /// An app says "this device only" once it knows, and never before.
    public var showsNotice: Bool { hasChecked && !account.syncs }

    /// Reads what the platform says about the account, and what the store says
    /// about the last change.
    ///
    /// A read the caller cancelled writes nothing. Cancelling is cooperative,
    /// so a read already waiting on iCloud carries on to its answer whatever
    /// the view does — and without this guard that answer could be stored
    /// after a newer one, leaving the badge saying what was true two phases
    /// ago. The newest answer wins here, as it does everywhere else in this
    /// app.
    public func refresh(context: ModelContext) async {
        let found = await SyncStatus.account()
        guard !Task.isCancelled else { return }
        account = found
        hasChecked = true
        lastChange = try? SyncStatus.lastChange(in: context)
    }
}
