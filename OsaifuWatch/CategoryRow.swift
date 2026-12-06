import OsaifuModel
import OsaifuUI
import SwiftUI

/// The four categories this user picks most, as symbols. One tap picks one.
///
/// The watch has no room for names in the row, so the name of the chosen
/// category sits above it.
struct CategoryRow: View {
    let categories: [ExpenseCategory]
    @Binding var chosen: ExpenseCategory?

    var body: some View {
        HStack(spacing: 4) {
            // Which one is chosen is read inside each button rather than
            // here: read in the loop, a new pick would build the whole row
            // again instead of the two buttons that changed.
            ForEach(categories, id: \.id) { category in
                CategoryButton(category: category, chosen: $chosen)
            }
        }
    }
}

/// One category, as a symbol. It reads the pick itself.
private struct CategoryButton: View {
    let category: ExpenseCategory
    @Binding var chosen: ExpenseCategory?

    private var isChosen: Bool { chosen == category }

    var body: some View {
        Button {
            chosen = category
        } label: {
            Image(systemName: category.systemImage)
                .font(.footnote)
                .frame(maxWidth: .infinity, minHeight: 18)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .tint(isChosen ? category.color : .secondary)
        .accessibilityLabel(category.title.localizedInApp)
        .accessibilityAddTraits(isChosen ? [.isSelected] : [])
    }
}

#Preview {
    @Previewable @State var chosen: ExpenseCategory?
    return CategoryRow(
        categories: Array(ExpenseCategory.allCases.prefix(4)),
        chosen: $chosen
    )
}
