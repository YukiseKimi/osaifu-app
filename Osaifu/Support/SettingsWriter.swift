import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync

/// The one place the app's settings are written, and the value every screen
/// reads.
///
/// The store is the truth, not this object: a write lands in the one synced
/// row, the root view's queries see the row, and the new value comes back
/// through `adopt`.
///
/// What this adds is a binding a control can hold. A row on the settings
/// screen needs something to read now and something to write to, and the
/// read is a value the store owns, which no view does — so without this the
/// binding has to be built by hand out of a getter and a setter. Swift
/// cannot compare closures, so a hand-built binding is a new value on every
/// evaluation of the screen, and every control holding one is drawn again
/// whether or not the value it shows has moved. A writable property here is
/// a projection into storage instead: `@Bindable` makes a binding whose
/// identity holds still, and the control is left alone when its own value is.
@MainActor
@Observable
final class SettingsWriter {

    /// The settings as the rows last said them, held rather than worked out
    /// again, so the value handed down the screens and the value a settings
    /// row reads are the same one.
    private(set) var settings = AppSettings(
        homeCurrencyCode: Preferences.legacyCurrencyCode()
    )

    /// Where a write goes. It arrives with the first `adopt`, which the root
    /// view makes as the app appears, long before a control can be touched.
    @ObservationIgnored private var context: ModelContext?

    /// Takes what the rows now say, and the context to write through.
    func adopt(_ settings: AppSettings, context: ModelContext) {
        self.context = context
        guard settings != self.settings else { return }
        self.settings = settings
    }

    /// The currency that totals and budgets are in.
    var homeCurrencyCode: String {
        get { settings.homeCurrencyCode }
        // The code being picked is its own fallback: it is what the row
        // should say even if there was no row to read before now.
        set { write(fallbackCurrencyCode: newValue) { $0.setHomeCurrencyCode(newValue) } }
    }

    /// Off: each month starts at the full limit.
    var carriesRemainderOver: Bool {
        get { settings.carriesRemainderOver }
        set { write { $0.setCarriesRemainderOver(newValue) } }
    }

    /// Off: an expense in another currency stays out of the totals.
    var countsForeignSpend: Bool {
        get { settings.countsForeignSpend }
        set { write { $0.setCountsForeignSpend(newValue) } }
    }

    /// Changes the one synced settings row, writes it to the store, and asks
    /// the widgets to read it again.
    ///
    /// The save is not optional. The widget, the complication and the intent
    /// are other processes: they read the store on disk, so a change that is
    /// still only in this context reaches none of them, and a force quit
    /// before SwiftData's own save loses it. Every setter above comes through
    /// here, so none of them can forget.
    ///
    /// Each change goes through `Preferences`' own setters, which bump
    /// `updatedAt`. That stamp is what decides the winner when two devices
    /// changed the same setting apart, so a write that skipped it would be
    /// silently outvoted by an older one.
    private func write(
        fallbackCurrencyCode: String? = nil,
        _ change: (Preferences) -> Void
    ) {
        guard let context else {
            // Nothing to write through yet, which can only mean the root view
            // never adopted. Silently dropping a setting the user just
            // changed is the worst way to find that out, so say so while the
            // app is being built.
            assertionFailure("A setting was written before the writer had a context.")
            return
        }
        guard let row = try? Preferences.current(
            in: context,
            fallbackCurrencyCode: fallbackCurrencyCode ?? settings.homeCurrencyCode
        ) else { return }
        change(row)
        try? context.save()
        WidgetRefresh.afterChange()
    }
}
