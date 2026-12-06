import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync
import OsaifuUI

/// App preferences: appearance, the display currency, plus developer-friendly
/// tools for populating and clearing sample data.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SyncMonitor.self) private var sync
    @Environment(SettingsWriter.self) private var writer
    @AppStorage("appearance") private var appearanceRaw = AppearanceMode.system.rawValue
    @Query private var expenses: [Expense]

    @State private var showingDeleteConfirmation = false

    /// The currency choices, always including the current selection so the
    /// picker can highlight it even if it isn't in the curated list.
    /// The currency every row on this screen is about.
    private var currencyCode: String { writer.homeCurrencyCode }

    private var currencies: [Currency] {
        if Currency.common.contains(where: { $0.code == currencyCode }) {
            return Currency.common
        }
        return Currency.common + [Currency(code: currencyCode, symbol: currencyCode)]
    }

    var body: some View {
        // The writer comes from the environment, so it is wrapped here to
        // project bindings from: `$writer.carriesRemainderOver` is a path
        // into its storage, where a hand-built binding would be a new pair
        // of closures on every evaluation of this screen.
        @Bindable var writer = writer

        return NavigationStack {
            // This Form runs across the fold on an iPhone Duo held open, and
            // we leave it there on purpose. Apple's guidance is that scrolling
            // content adapts by scrolling and need not be moved off the fold;
            // what has to stay clear is a fixed control the system will not
            // place for you, which is why the rate field in `ExchangeRateRow`
            // keeps to one side of it and these rows do not.
            //
            // The remedy an audit will suggest is a `NavigationSplitView`,
            // whose columns snap to the fold. It is the better answer on a Duo
            // and the wrong one here: this screen is the same screen on iPhone,
            // iPad and the Mac, so it would reshape Settings on two platforms
            // that have no fold. See docs/plans for the measurements.
            Form {
                Section("Appearance") {
                    // A menu, not a segmented control: a segmented control
                    // takes the width of the screen, so on a folding phone
                    // held open its middle segments sit on the fold, and
                    // the system does not move them off it. A Form puts a
                    // menu picker at the trailing edge, clear of it.
                    Picker("Theme", selection: $appearanceRaw) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title.localizedInApp).tag(mode.rawValue)
                        }
                    }
                }
                Section {
                    Picker("Home currency", selection: $writer.homeCurrencyCode) {
                        ForEach(currencies, id: \.id) { currency in
                            Text("\(currency.symbol)  \(currency.code) — \(currency.localizedName)")
                                .tag(currency.code)
                        }
                    }
                } header: {
                    Text("Currency")
                } footer: {
                    Text("Totals and budgets use the home currency. An expense keeps the currency you entered it in.")
                }
                Section {
                    LabeledContent("Sync") {
                        HStack(spacing: 6) {
                            SyncBadge(account: sync.account, isConnecting: sync.isConnecting)
                            Text(sync.title)
                                .foregroundStyle(sync.account.syncs ? Color.green : .secondary)
                                .accessibilityIdentifier("syncTitle")
                        }
                    }
                    LabeledContent("Last change") {
                        if let lastChange = sync.lastChange {
                            Text(lastChange, format: .relative(presentation: .named))
                        } else {
                            Text("No expenses yet")
                        }
                    }
                } header: {
                    Text("iCloud")
                } footer: {
                    Text("Osaifu keeps your expenses in your private iCloud database. iCloud decides when it sends them, so a change can take a moment to reach another device.")
                }
                Section {
                    Toggle("Carry what is left over", isOn: $writer.carriesRemainderOver)
                } header: {
                    Text("Budget")
                } footer: {
                    Text("Off, each month starts at the full limit. On, what was left of last month is added to this month.")
                }
                Section {
                    Toggle("Count other currencies", isOn: $writer.countsForeignSpend)
                    if writer.countsForeignSpend {
                        if foreignCurrencies.isEmpty {
                            Text("No expense is in another currency yet.")
                                .foregroundStyle(.secondary)
                        } else {
                            // Keyed on the code itself, which is the
                            // identity: a currency code is unique in this
                            // list and stable across every redraw, so there
                            // is nothing an id of its own would add.
                            ForEach(foreignCurrencies, id: \.self) { code in
                                ExchangeRateRow(currencyCode: code, homeCurrencyCode: currencyCode)
                            }
                        }
                    }
                } header: {
                    Text("FX Currency")
                } footer: {
                    Text("Off, an expense in another currency stays out of the totals and the budget. On, it is counted at the rate you give. Nothing is fetched.")
                }
                Section("Preview") {
                    LabeledContent("Example", value: Money(minorUnits: 123456, currencyCode: currencyCode).formatted())
                }
                Section {
                    // Randomized data is for trying the charts out while the
                    // app is built. It has no place in a build a person uses.
                    #if DEBUG
                    Button {
                        SampleData.insert(into: modelContext, currencyCode: currencyCode)
                        try? modelContext.save()
                        WidgetRefresh.afterChange()
                    } label: {
                        Label("Add Sample Data", systemImage: "wand.and.stars")
                    }
                    #endif
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete All Expenses", systemImage: "trash")
                    }
                    .disabled(expenses.isEmpty)
                } header: {
                    Text("Data")
                } footer: {
                    #if DEBUG
                    Text("Sample data adds randomized expenses across the last several months for trying out the charts.")
                    #else
                    Text("Deleting cannot be undone, and it reaches your other devices.")
                    #endif
                }
            }
            .moodBackground()
            .navigationTitle("Settings")
            .confirmationDialog(
                "Delete all expenses?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete All (\(expenses.count))", role: .destructive, action: deleteAll)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes every expense and can't be undone.")
            }
        }
    }

    /// The currencies the expenses are in, other than the home one.
    ///
    /// Codes, not `Currency` values. The row below takes a code, and building
    /// a `Currency` here would look up a symbol nothing reads — a scan of the
    /// common currencies, per code, on every evaluation of this screen.
    private var foreignCurrencies: [String] {
        Set(expenses.map(\.currencyCode))
            .subtracting([currencyCode, ""])
            .sorted()
    }

    private func deleteAll() {
        for expense in expenses {
            modelContext.delete(expense)
        }
        try? modelContext.save()
        WidgetRefresh.afterChange()
    }
}
