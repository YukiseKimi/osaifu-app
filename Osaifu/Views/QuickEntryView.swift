import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync
import OsaifuUI

/// The fast way in: an amount on a keypad, a category from four chips, Save.
/// The date, the note and any other currency live behind More.
struct QuickEntryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.settings) private var settings
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]

    @State private var typed = ""
    @State private var category: ExpenseCategory?
    @State private var isShowingForm = false

    /// This month's figures need this month and a little before it, not five
    /// years of rows. The window is fixed when the screen is made.
    init() {
        let since = ExpenseAnalytics.windowStart()
        _allExpenses = Query(
            filter: #Predicate<Expense> { $0.date >= since },
            sort: \Expense.date,
            order: .reverse
        )
    }

    /// The four the user picks most, so the common expense is one tap.
    private var chips: [ExpenseCategory] {
        ExpenseAnalytics.favouriteCategories(for: allExpenses)
    }

    private var chosen: ExpenseCategory? { category ?? chips.first }

    private var money: Money? { Money(typed: typed, currencyCode: settings.homeCurrencyCode) }

    private var isValid: Bool { (money?.minorUnits ?? 0) > 0 }

    private var separator: String { Locale.current.decimalSeparator ?? "." }

    var body: some View {
        NavigationStack {
            // The pad sits at the bottom, under the thumb, and takes the
            // room the sheet has rather than leaving it empty below the
            // keys. What is left over goes above the keys, as air around
            // the amount, which is the one thing worth looking at up there.
            VStack(spacing: 16) {
                // The amount takes the room above the pad and centres in it,
                // so the slack reads as air around the one thing worth
                // looking at up here rather than as a hole in the middle.
                AmountDisplay(typed: typed, currencyCode: settings.homeCurrencyCode)
                    .frame(maxHeight: .infinity)
                CategoryChips(options: chips, chosen: chosen, selection: $category)
                Keypad(typed: $typed, separator: separator)
                Button("Save", action: save)
                    .accessibilityIdentifier(A11yID.QuickEntry.save)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                    .disabled(!isValid)
            }
            .padding()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(A11yID.QuickEntry.pad)
            .moodBackground()
            .navigationTitle("New Expense")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // The system draws the label and the symbol from the
                    // role, and puts it where a cancel button goes.
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("More") { isShowingForm = true }
                }
            }
            .sheet(isPresented: $isShowingForm) {
                ExpenseFormView(initialAmountText: typed, initialCategory: chosen)
            }
        }
    }

    private func save() {
        guard let money, money.minorUnits > 0, let chosen else { return }
        modelContext.insert(Expense(money: money, category: chosen))
        // SwiftData writes on its own schedule. An expense the user has
        // just added must not wait for it: the app can be killed first.
        try? modelContext.save()
        WidgetRefresh.afterChange()
        dismiss()
    }
}

/// The amount being typed, with the home currency under it.
private struct AmountDisplay: View {
    let typed: String
    let currencyCode: String

    var body: some View {
        VStack(spacing: 2) {
            Text(typed.isEmpty ? "0" : typed)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: typed)
            Text(currencyCode)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11yID.QuickEntry.amount)
        .accessibilityLabel("Amount \(typed.isEmpty ? "0" : typed) \(currencyCode)")
    }
}

/// The four categories the user picks most, one tap each.
private struct CategoryChips: View {
    let options: [ExpenseCategory]
    let chosen: ExpenseCategory?
    @Binding var selection: ExpenseCategory?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.id) { option in
                    Button {
                        selection = option
                    } label: {
                        Label(option.title.localizedInApp, systemImage: option.systemImage)
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(chosen == option ? option.color : .secondary)
                    .accessibilityIdentifier(A11yID.QuickEntry.category(option.rawValue))
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }
}

/// One key of the pad, and what pressing it does.
///
/// A key carries its own job rather than a bare character the row has to
/// work out: the row then reads nothing but the key it is drawing, and each
/// key has a cheap identity of its own for the loops to track.
private struct Key: Identifiable, Hashable {
    enum Job: Hashable {
        case type(String)
        case separator(String)
        case delete
    }

    let id: Int
    let job: Job

    /// What the key shows, which for a typed key is what it types.
    var title: String {
        switch job {
        case .type(let character), .separator(let character): character
        case .delete: "\u{232B}"
        }
    }

    var spokenLabel: String {
        if case .delete = job { return "Delete" }
        return title
    }

    /// Rows of three, with the separator of the user's own locale.
    static func rows(separator: String) -> [KeyRow] {
        let jobs: [[Job]] = [
            [.type("1"), .type("2"), .type("3")],
            [.type("4"), .type("5"), .type("6")],
            [.type("7"), .type("8"), .type("9")],
            [.separator(separator), .type("0"), .delete]
        ]
        var next = 0
        return jobs.enumerated().map { index, row in
            let keys = row.map { job in
                defer { next += 1 }
                return Key(id: next, job: job)
            }
            return KeyRow(id: index, keys: keys)
        }
    }
}

/// A row of the pad, carrying a cheap identity of its own.
private struct KeyRow: Identifiable, Hashable {
    let id: Int
    let keys: [Key]
}

/// The digit pad: one key per digit, the separator and the delete key.
private struct Keypad: View {
    @Binding var typed: String
    let separator: String

    var body: some View {
        // Rows of equal keys, which an HStack of keys that each take the
        // width they are given lays out as a grid would. A Grid cannot be
        // used here: it aligns only the GridRows that are its own direct
        // children, so a row moved into a view of its own would stop
        // lining up.
        VStack(spacing: 8) {
            ForEach(Key.rows(separator: separator)) { row in
                KeypadRow(keys: row.keys, typed: $typed)
            }
        }
        // Four rows of roughly ninety points: large enough to hit without
        // looking, and capped so an iPad does not draw a keypad half a
        // metre tall.
        .frame(maxHeight: 380)
    }
}

/// One row of the pad. A row of its own means the loop over its keys is
/// this view's body rather than part of the pad's.
private struct KeypadRow: View {
    let keys: [Key]
    @Binding var typed: String

    var body: some View {
        HStack(spacing: 8) {
            // The loop reads only the key it is drawing: each key already
            // knows what it shows and what pressing it does.
            ForEach(keys) { key in
                Button { press(key) } label: {
                    Text(key.title)
                        .font(.title2)
                        // The keys grow into whatever the sheet has
                        // spare. 56 keeps them thumb-sized on the
                        // smallest phone, and the cap above stops an
                        // iPad from drawing a keypad half a metre tall.
                        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity)
                }
                .buttonStyle(.bordered)
                // A capsule stretched this tall is an ellipse, and a
                // keypad of ellipses does not read as keys.
                .buttonBorderShape(.roundedRectangle(radius: 18))
                .accessibilityIdentifier(A11yID.QuickEntry.key(key.title))
                .accessibilityLabel(key.spokenLabel)
            }
        }
    }

    private func press(_ key: Key) {
        switch key.job {
        case .delete:
            if !typed.isEmpty { typed.removeLast() }
        case .separator(let separator):
            guard !typed.contains(separator) else { return }
            typed += typed.isEmpty ? "0\(separator)" : separator
        case .type(let character):
            typed += character
        }
    }
}
