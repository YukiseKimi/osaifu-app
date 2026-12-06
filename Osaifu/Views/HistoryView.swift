import SwiftUI
import SwiftData
import Charts
import OsaifuModel
import OsaifuUI

/// Month-by-month spending history: a stacked bar chart across months plus a
/// per-month, per-category breakdown below it.
struct HistoryView: View {
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]
    @Environment(\.settings) private var settings

    private var summaries: [MonthlySummary] {
        ExpenseAnalytics.monthlySummaries(
            for: allExpenses, in: settings.homeCurrencyCode,
            countsForeignSpend: settings.countsForeignSpend, rates: settings.rates
        )
    }

    private var chartRows: [MonthlyCategoryTotal] {
        ExpenseAnalytics.monthlyCategoryTotals(
            for: allExpenses, in: settings.homeCurrencyCode,
            countsForeignSpend: settings.countsForeignSpend, rates: settings.rates
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if summaries.isEmpty {
                    ContentUnavailableView(
                        "No History Yet",
                        systemImage: "calendar",
                        description: Text("Your monthly spending appears here once you add expenses.")
                    )
                } else {
                    List {
                        Section("Monthly Spending") {
                            HistoryChart(rows: chartRows)
                                .frame(height: 260)
                                .padding(.vertical, 8)
                                .listRowBackground(Color.clear)
                        }
                        ForEach(summaries.reversed()) { summary in
                            Section(summary.monthStart.formatted(.dateTime.month(.wide).year())) {
                                MonthSummaryRows(summary: summary)
                            }
                        }
                    }
                }
            }
            .moodBackground()
            .navigationTitle("History")
        }
    }

}

/// The stacked bars. A view of its own, so the month sections listed under
/// it are not what decides when the chart's marks and scales are worked out
/// again.
private struct HistoryChart: View {
    let rows: [MonthlyCategoryTotal]

    /// Categories that actually appear in the data, in a stable order, so the
    /// chart's colors and legend stay consistent. Worked out here, where it
    /// runs when the plotted rows change rather than on every evaluation of
    /// the screen around it.
    private var usedCategories: [ExpenseCategory] {
        ExpenseCategory.allCases.filter { category in
            rows.contains { $0.category == category }
        }
    }

    var body: some View {
        Chart(rows) { row in
            BarMark(
                x: .value("Month", row.monthStart, unit: .month),
                y: .value("Amount", row.total.plotValue)
            )
            .foregroundStyle(by: .value("Category", row.category.title.localizedInApp))
            .cornerRadius(4)
        }
        .chartForegroundStyleScale(
            domain: usedCategories.map(\.title.localizedInApp),
            range: usedCategories.map(\.color)
        )
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated))
            }
        }
    }
}

/// One month's categories and its total. A view of its own, so the loop over
/// those categories is this body rather than part of the list's.
private struct MonthSummaryRows: View {
    let summary: MonthlySummary

    var body: some View {
        ForEach(summary.categoryTotals) { item in
            HStack(spacing: 12) {
                CategoryIcon(category: item.category, size: 30)
                Text(item.category.title.localizedInApp)
                Spacer()
                Text(item.total.formatted())
                    .monospacedDigit()
            }
        }
        HStack {
            Text("Total").bold()
            Spacer()
            Text(summary.total.formatted())
                .bold()
                .monospacedDigit()
        }
    }
}
