import SwiftUI
import SwiftData
import OsaifuModel
import OsaifuSync
import OsaifuUI

/// One typed rate: how many units of the home currency one unit of another
/// currency is worth. The user types it, and nothing is fetched.
struct ExchangeRateRow: View {
    @Environment(\.modelContext) private var modelContext
    let currencyCode: String
    let homeCurrencyCode: String

    @State private var text = ""
    @State private var hasLoaded = false

    /// What is in the store, so a field the user opened and left alone
    /// writes nothing.
    @State private var saved = ""

    @FocusState private var isFocused: Bool

    /// The widest the field may be and still sit clear of the fold, or nil on
    /// a device without one — which is every device but an iPhone Duo, and a
    /// Duo too until it runs iOS 27.1.
    @State private var roomBesideTheFold: CGFloat?

    var body: some View {
        LabeledContent("1 \(currencyCode)") {
            HStack(spacing: 6) {
                TextField("rate", text: $text)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($isFocused)
                    .onSubmit(commit)
                #if os(iOS)
                    .keyboardType(.decimalPad)
                #endif
                Text(homeCurrencyCode)
                    .foregroundStyle(.secondary)
            }
            // Nil is no maximum, so on every other device this is the width it
            // always had.
            //
            // A width alone does not place anything: this leans on
            // `LabeledContent` putting its content at the trailing edge, which
            // is the side the room was measured on. That holds while the row
            // is laid out side by side. At accessibility text sizes
            // `LabeledContent` stacks the value under the label, and the
            // capped frame then sits where the stack puts it rather than flush
            // against the trailing edge — on a Duo it still misses the hinge,
            // but by arithmetic rather than by design, and it is unchecked at
            // those sizes.
            //
            // Right to left needs nothing: `reservedRegions` mirrors its
            // frames unless asked not to, so the rectangle is leading-relative
            // — and so is `.trailing`. The two agree in either direction.
            .frame(maxWidth: roomBesideTheFold, alignment: .trailing)
        }
        // Measured on the row, applied to the field inside it. Measuring the
        // field instead would mean measuring the thing we are about to resize,
        // and the two would chase each other.
        //
        // An audit reads a geometry reader that feeds a `frame` as a possible
        // feedback loop, and it is right to ask. The answer is that the width
        // read here is the row's, and a Form row fills its width whatever its
        // trailing content does, so narrowing the field cannot narrow what was
        // measured. That is not only reasoning: a probe on an iPhone Duo
        // logged this row at 807 points on every layout pass, flat and in the
        // book pose, with the field capped at 351.5 — the measured width never
        // moved. On the outer screen it read 322 and no region at all.
        //
        // Nor does it resize often. The closure runs on each layout pass, but
        // SwiftUI compares what it returns and only writes state when the
        // answer changes, and the answer changes when the hardware's fold
        // does — not while anyone is typing.
        .onGeometryChange(for: CGFloat?.self) { proxy in
            // Two gates, doing two different jobs, which is why neither is
            // redundant. The `#if` asks whether the SDK being compiled
            // against declares `reservedRegions` at all: it arrived in the
            // 27.1 SDK, where SwiftUI's module version is 8.1, and a build
            // against an older SDK cannot so much as name it. CI is such a
            // build — the runners' newest Xcode is a major version behind
            // what this project targets, which the workflow warns about —
            // and without this the job fails to compile where nothing else
            // does. The `#available` then asks whether the device running
            // the build has it, since we deploy to 27.0.
            #if canImport(SwiftUI, _version: 8.1)
            guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
            // Inactive as well as active, so the field keeps one width
            // while the device is being folded rather than resizing under
            // the thumb doing it. Apple gives the same reason for the
            // option. It turned out to cost nothing: a Duo reports the hinge
            // in the same place flat as in the book pose.
            return FoldClearance.trailingWidth(
                containerWidth: proxy.size.width,
                divisions: proxy
                    .reservedRegions(kind: .division, options: .includeInactive)
                    .map(\.frame)
            )
            #else
            // Built against an SDK that has never heard of a fold. The field
            // keeps the width it always had, which is what every device
            // without a hinge gets anyway.
            return nil
            #endif
        } action: { room in
            roomBesideTheFold = room
        }
        .onAppear(perform: loadOnce)
        // A rate is written when the user finishes with the field, not on
        // each key: every write is a row in the store and a push to iCloud,
        // and "155" is three of them.
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
        .onDisappear(perform: commit)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let rate = try? ExchangeRate.rate(from: currencyCode, to: homeCurrencyCode, in: modelContext) else { return }
        text = rate.formatted(.number.grouping(.never))
        saved = text
    }

    /// An empty field, or text that is not a number, means no rate, and the
    /// expenses in that currency stay out of the totals.
    private func commit() {
        guard hasLoaded, text != saved else { return }
        saved = text
        let rate = Money.decimal(fromTyped: text) ?? 0
        _ = try? ExchangeRate.setRate(rate, from: currencyCode, to: homeCurrencyCode, in: modelContext)
        WidgetRefresh.afterChange()
    }
}
