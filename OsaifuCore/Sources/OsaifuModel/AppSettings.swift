import Foundation

/// Everything the app's own settings decide, as one value.
///
/// It is `AppSettings` rather than `Settings` because SwiftUI already has a
/// `Settings` scene on the Mac, and the two names collide there.
///
/// It exists because the same three questions — which currency are the
/// totals in, does a remainder carry over, does another currency count —
/// were answered in eleven places across the app, the widgets and the
/// watch, each with its own copy of the rules. Two of those copies had
/// already drifted apart. One type answers them once.
public struct AppSettings: Sendable, Equatable {

    /// The currency that totals and budgets are in. An expense keeps the
    /// currency it was entered in, which can differ from this one.
    public let homeCurrencyCode: String

    /// Off: each month starts at the full limit.
    public let carriesRemainderOver: Bool

    /// Off: an expense in another currency stays out of the totals.
    public let countsForeignSpend: Bool

    /// The rates the user filled in for this home currency, by the currency
    /// they convert from.
    public let rates: [String: Decimal]

    public init(
        homeCurrencyCode: String,
        carriesRemainderOver: Bool = false,
        countsForeignSpend: Bool = false,
        rates: [String: Decimal] = [:]
    ) {
        self.homeCurrencyCode = homeCurrencyCode
        self.carriesRemainderOver = carriesRemainderOver
        self.countsForeignSpend = countsForeignSpend
        self.rates = rates
    }
}

public extension AppSettings {

    /// Reads the rows that every screen already queries.
    ///
    /// Two devices with no network can each make their own settings row, and
    /// CloudKit then delivers both. The row that changed last wins, which is
    /// the same answer on every device.
    static func from(
        preferences: [Preferences],
        rates: [ExchangeRate] = [],
        fallbackCurrencyCode: String = Preferences.legacyCurrencyCode()
    ) -> AppSettings {
        let newest = preferences.max { $0.updatedAt < $1.updatedAt }
        let code = newest.map(\.homeCurrencyCode).flatMap { $0.isEmpty ? nil : $0 }
            ?? fallbackCurrencyCode

        return AppSettings(
            homeCurrencyCode: code,
            carriesRemainderOver: newest?.carriesRemainderOver ?? false,
            countsForeignSpend: newest?.countsForeignSpend ?? false,
            rates: ratesByCurrency(rates, homeCurrencyCode: code)
        )
    }

    /// A cheap stand-in for the question "would `from` answer differently
    /// now?".
    ///
    /// A view that has to notice a change must compare something on every
    /// evaluation. Comparing the settings themselves means building them
    /// first — which filters the rates and allocates a dictionary — and then
    /// walking that dictionary key by key. Comparing this is four fixed-size
    /// fields and no allocation at all, and the rows already keep every one
    /// of them: each model moves its own `updatedAt` on every change, and a
    /// row that arrives or leaves moves a count.
    ///
    /// Making the stamp still reads the rows, so that part is O(n), and the
    /// ideal would be one number the store bumps on every write. SwiftData
    /// offers none: a `@Query` hands over an array whose identity does not
    /// move when a row is edited in place, so there is nothing to read but
    /// the rows. Owning them instead — a store that holds them and bumps a
    /// version — would mean taking `@Query` out of every screen, which buys
    /// less than it costs while n is one settings row and a rate per foreign
    /// currency the user has spent in.
    ///
    /// It is deliberately coarse in the safe direction. A rate for some other
    /// home currency moves the stamp although the answer would not change,
    /// which costs one rebuild and nothing else. The opposite — an answer
    /// that changed while the stamp sat still — would strand the whole app on
    /// stale settings, so this lives next to `from`, and `AppSettingsTests`
    /// holds it to every input `from` reads.
    struct Stamp: Equatable, Sendable {
        let preferenceCount: Int
        let newestPreference: Date?
        let rateCount: Int
        let newestRate: Date?
    }

    /// The stamp of the rows as they stand.
    static func stamp(preferences: [Preferences], rates: [ExchangeRate] = []) -> Stamp {
        // `lazy` so finding the newest walks the rows without building an
        // array of dates to throw away.
        Stamp(
            preferenceCount: preferences.count,
            newestPreference: preferences.lazy.map(\.updatedAt).max(),
            rateCount: rates.count,
            newestRate: rates.lazy.map(\.updatedAt).max()
        )
    }

    /// The rates for one home currency that the user actually filled in.
    static func ratesByCurrency(
        _ rates: [ExchangeRate],
        homeCurrencyCode: String
    ) -> [String: Decimal] {
        Dictionary(
            rates.filter { $0.homeCurrencyCode == homeCurrencyCode && $0.isSet }
                .map { ($0.currencyCode, $0.rate) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// What one expense is worth here, or nil when no rate carries it.
    func amount(of expense: Expense) -> Money? {
        ExpenseAnalytics.homeAmount(
            of: expense,
            homeCurrencyCode: homeCurrencyCode,
            countsForeignSpend: countsForeignSpend,
            rates: rates
        )
    }
}
