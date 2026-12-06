import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuUI

@main
struct OsaifuApp: App {
    /// The store, or the migration failure that stopped it from opening.
    private let store: Result<ModelContainer, any Error>

    init() {
        // StoreSetup copies the store before a migration runs, and mirrors it
        // to iCloud through the CloudKit capability in the entitlements.
        store = Result { try HermeticLaunch.container() }
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView()
                    .modelContainer(container)
            case .failure(let error):
                StoreFailureView(error: error)
            }
        }
    }
}

/// The top-level tab interface, shared across iOS and macOS.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [Preferences]
    @Query private var rates: [ExchangeRate]
    @Environment(\.scenePhase) private var scenePhase
    @State private var sync = SyncMonitor()
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var widthClass
    #endif
    @AppStorage("appearance") private var appearanceRaw = AppearanceMode.system.rawValue

    /// Whether the two first-run questions have been put, ever.
    @AppStorage("hasWelcomed") private var hasWelcomed = false
    @State private var isWelcoming = false

    private var appearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    /// A wide screen has room for the charts. A phone does not, so it keeps
    /// the tabs it had. The Mac is always wide.
    private var isWide: Bool {
        #if os(macOS)
        true
        #else
        widthClass == .regular
        #endif
    }

    /// Holds the settings as they stand, and is the one place they are
    /// written.
    ///
    /// Every screen below reads the value from the environment, and the
    /// rates in it are a dictionary. A value built while this body runs is a
    /// new dictionary every time, so it never compares equal to the last one
    /// by its storage: each screen that reads the settings would compare it
    /// key by key and draw again, for a scene phase or a sync badge that has
    /// nothing to do with it. Held here, the same dictionary goes down until
    /// the rows themselves change.
    @State private var writer = SettingsWriter()

    /// A stamp of the settings rows, which moves whenever they do.
    ///
    /// This is what the body compares on every evaluation, rather than the
    /// settings themselves: building those allocates a dictionary of rates,
    /// and comparing two of them walks it key by key, for a scene phase or a
    /// sync badge that has nothing to do with the settings. Reading it here
    /// also keeps the two queries as this view's dependencies.
    private var settingsStamp: AppSettings.Stamp {
        AppSettings.stamp(preferences: preferences, rates: rates)
    }

    var body: some View {
        TabView {
            if isWide {
                Tab("Dashboard", systemImage: "square.grid.2x2") {
                    DashboardView()
                }
            }
            Tab("Overview", systemImage: "chart.pie.fill") {
                OverviewView()
            }
            Tab("Budget", systemImage: "target") {
                BudgetsView()
            }
            Tab("Expenses", systemImage: "list.bullet") {
                ExpensesListView()
            }
            Tab("History", systemImage: "chart.bar.fill") {
                HistoryView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
        // On an iPad and a Mac this becomes a sidebar; on a phone it stays
        // the tab bar it was.
        .tabViewStyle(.sidebarAdaptable)
        .tint(.appAccent)
        // System follows the device; Light/Dark force a scheme app-wide.
        .preferredColorScheme(appearance.colorScheme)
        .environment(\.settings, writer.settings)
        .environment(writer)
        .environment(sync)
        .refreshesWidgetsOnRemoteChange()
        // The stamp is read on every evaluation, but it only moves when the
        // rows do — and only then are the settings built and handed over, so
        // the screens below are left alone. The context goes with them: the
        // settings screen writes through the writer, and this is where the
        // writer learns where to write.
        .onChange(of: settingsStamp, initial: true) { _, _ in
            writer.adopt(
                AppSettings.from(preferences: preferences, rates: rates),
                context: modelContext
            )
        }
        .task {
            // Makes the one settings row, and drops any duplicate that iCloud
            // delivered from another device.
            _ = try? Preferences.current(
                in: modelContext,
                fallbackCurrencyCode: Preferences.legacyCurrencyCode()
            )
            // Asked once, and never in front of a journey — except the one
            // journey that is about them, which asks for them by name.
            isWelcoming = HermeticLaunch.isSealed()
                ? HermeticLaunch.showsWelcome()
                : !hasWelcomed
        }
        // Asks iCloud on the way in, and again on every return to the front.
        // Keyed on the phase rather than started from an onChange, so SwiftUI
        // owns the lifetime: it cancels a read still in flight when the phase
        // moves again or the view goes away, rather than leaving an older
        // answer to land after a newer one.
        .task(id: scenePhase) {
            // Anything but the background, rather than the front only: the
            // read this replaced ran as the view appeared whatever the phase
            // was, and a Mac window can appear without being the focused one.
            // Asking while on the way out is the only pointless case.
            guard scenePhase != .background else { return }
            await sync.refresh(context: modelContext)
        }
        .sheet(isPresented: $isWelcoming, onDismiss: { hasWelcomed = true }) {
            WelcomeView()
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: Expense.self, inMemory: true)
}
