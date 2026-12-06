import OsaifuModel
import SwiftUI

/// The amount, set by the Digital Crown.
///
/// Apple's guide asks for a touch control beside any crown action, so the two
/// buttons do the same job as the crown. There is no keyboard on the watch.
struct AmountView: View {
    let currencyCode: String
    @Binding var minorUnits: Int

    /// The crown reports a float. The view keeps it beside the amount and
    /// rounds it, so the amount stays a whole number of minor units.
    @State private var crown = 0.0

    private var money: Money { Money(minorUnits: minorUnits, currencyCode: currencyCode) }

    var body: some View {
        VStack(spacing: 4) {
            Text(money.formatted())
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.snappy, value: minorUnits)
                .focusable()
                .digitalCrownRotation(
                    $crown,
                    from: 0,
                    through: Double(AmountStep.maximum),
                    by: Double(AmountStep.of(minorUnits)),
                    sensitivity: .medium,
                    isContinuous: false
                )
                .accessibilityLabel("Amount")
                .accessibilityValue(money.formatted())

            HStack(spacing: 8) {
                StepButton(symbol: "minus", to: AmountStep.down(from: minorUnits),
                           minorUnits: $minorUnits, crown: $crown)
                StepButton(symbol: "plus", to: AmountStep.up(from: minorUnits),
                           minorUnits: $minorUnits, crown: $crown)
            }
        }
        .onAppear { crown = Double(minorUnits) }
        .onChange(of: crown) { _, turned in
            minorUnits = Int(turned.rounded())
        }
    }

}

/// One step of the amount, for the fingers rather than the crown.
private struct StepButton: View {
    let symbol: String
    let to: Int
    @Binding var minorUnits: Int
    @Binding var crown: Double

    var body: some View {
        Button {
            minorUnits = to
            // The crown holds its own position, so move it with the amount.
            crown = Double(to)
        } label: {
            Image(systemName: symbol)
                .font(.footnote)
                .frame(maxWidth: .infinity, minHeight: 18)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .accessibilityLabel(symbol == "plus" ? "More" : "Less")
    }
}

#Preview {
    @Previewable @State var minorUnits = 1_280
    return AmountView(currencyCode: "JPY", minorUnits: $minorUnits)
}
