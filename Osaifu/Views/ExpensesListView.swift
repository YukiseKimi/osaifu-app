import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync

/// A chronological list of every expense, grouped into month sections with the
/// newest month first. Tap a row to edit it; swipe to delete.
struct ExpensesListView: View {
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]

    @State private var expenseToEdit: Expense?

    /// Expenses grouped by the start of their month, newest month first.
    private var months: [(month: Date, expenses: [Expense])] {
        Dictionary(grouping: expenses) { ExpenseAnalytics.startOfMonth($0.date) }
            .map { (month: $0.key, expenses: $0.value) }
            .sorted { $0.month > $1.month }
    }

    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView(
                        "No Expenses Yet",
                        systemImage: "list.bullet.rectangle",
                        description: Text("Expenses you add will be listed here by month.")
                    )
                } else {
                    List {
                        ForEach(months, id: \.month) { group in
                            Section(group.month.formatted(.dateTime.month(.wide).year())) {
                                MonthExpenses(
                                    expenses: group.expenses,
                                    expenseToEdit: $expenseToEdit
                                )
                            }
                        }
                    }
                }
            }
            .moodBackground()
            .navigationTitle("Expenses")
            #if os(iOS)
            .toolbar { EditButton() }
            #endif
            .sheet(item: $expenseToEdit) { expense in
                ExpenseFormView(expense: expense)
            }
        }
    }

}

/// One month's expenses. A view of its own, so the loop over them is this
/// body rather than part of the list's, and the row that is being edited is
/// read here rather than in the loop over the months.
private struct MonthExpenses: View {
    let expenses: [Expense]
    @Binding var expenseToEdit: Expense?

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ForEach(expenses) { expense in
            Button {
                expenseToEdit = expense
            } label: {
                ExpenseRow(expense: expense)
            }
            .buttonStyle(.plain)
        }
        .onDelete(perform: delete)
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(expenses[index])
        }
        try? modelContext.save()
        WidgetRefresh.afterChange()
    }
}

/// A single expense row: category icon, title, optional note, amount, and date.
private struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.category.title.localizedInApp)
                if !expense.note.isEmpty {
                    Text(expense.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(expense.money.formatted())
                    .monospacedDigit()
                Text(expense.date, format: .dateTime.month(.abbreviated).day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
