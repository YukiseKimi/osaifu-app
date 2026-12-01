import Testing
import Foundation
@testable import OsaifuModel

private func row(_ code: String, carries: Bool = false, foreign: Bool = false, updated: Date) -> Preferences {
    let made = Preferences(homeCurrencyCode: code)
    made.carriesRemainderOver = carries
    made.countsForeignSpend = foreign
    made.updatedAt = updated
    return made
}

/// The one place the settings are worked out. It used to be eleven.
@Suite("The settings, as one value")
struct AppSettingsTests {

    @Test("The row that changed last wins")
    func newestRowWins() {
        let settings = AppSettings.from(preferences: [
            row("JPY", updated: day(2026, 1, 1)),
            row("USD", carries: true, foreign: true, updated: day(2026, 6, 1))
        ])
        #expect(settings.homeCurrencyCode == "USD")
        #expect(settings.carriesRemainderOver)
        #expect(settings.countsForeignSpend)
    }

    @Test("A row with no currency falls through to the one given")
    func emptyCodeFallsThrough() {
        let settings = AppSettings.from(
            preferences: [row("", updated: day(2026, 6, 1))],
            fallbackCurrencyCode: "GBP"
        )
        #expect(settings.homeCurrencyCode == "GBP")
    }

    @Test("With no row at all the fallback stands")
    func noRowsUseTheFallback() {
        #expect(AppSettings.from(preferences: [], fallbackCurrencyCode: "EUR").homeCurrencyCode == "EUR")
    }

    @Test("The switches are off until a row says otherwise")
    func switchesStartOff() {
        let settings = AppSettings.from(preferences: [], fallbackCurrencyCode: "EUR")
        #expect(!settings.carriesRemainderOver)
        #expect(!settings.countsForeignSpend)
        #expect(settings.rates.isEmpty)
    }

    @Test("Only the rates for this home currency, and only the filled ones")
    func ratesAreFiltered() {
        let settings = AppSettings.from(
            preferences: [row("JPY", updated: day(2026, 1, 1))],
            rates: [
                ExchangeRate(currencyCode: "USD", homeCurrencyCode: "JPY", rate: 150),
                ExchangeRate(currencyCode: "EUR", homeCurrencyCode: "JPY", rate: 0),
                ExchangeRate(currencyCode: "USD", homeCurrencyCode: "EUR", rate: 1.1)
            ]
        )
        #expect(settings.rates == ["USD": 150])
    }

    @Test("The rates follow the currency the newest row names")
    func ratesFollowTheNewestRow() {
        let settings = AppSettings.from(
            preferences: [
                row("JPY", updated: day(2026, 1, 1)),
                row("EUR", updated: day(2026, 6, 1))
            ],
            rates: [
                ExchangeRate(currencyCode: "USD", homeCurrencyCode: "JPY", rate: 150),
                ExchangeRate(currencyCode: "USD", homeCurrencyCode: "EUR", rate: 1.1)
            ]
        )
        #expect(settings.homeCurrencyCode == "EUR")
        #expect(settings.rates == ["USD": Decimal(string: "1.1")!])
    }

    // The stamp stands in for the settings wherever a view has to notice a
    // change. If an input `from` reads could move while the stamp sat still,
    // the app would hold stale settings and nothing would say so, which is
    // why each of those inputs gets a test here.
    //
    // The three switches on a row are only ever reached through setters that
    // move `updatedAt` — "Every setter moves the timestamp", in the
    // Preferences suite — so what is left to prove is that a moved
    // `updatedAt`, and a row arriving or leaving, each move the stamp.

    @Test("A row that changed moves the stamp")
    func changedPreferenceMovesTheStamp() {
        let before = AppSettings.stamp(preferences: [row("JPY", updated: day(2026, 1, 1))])
        let after = AppSettings.stamp(preferences: [row("JPY", updated: day(2026, 6, 1))])
        #expect(before != after)
    }

    @Test("A row arriving or leaving moves the stamp")
    func preferenceCountMovesTheStamp() {
        let one = row("JPY", updated: day(2026, 1, 1))
        let two = row("USD", updated: day(2026, 1, 1))
        #expect(AppSettings.stamp(preferences: [one]) != AppSettings.stamp(preferences: [one, two]))
        #expect(AppSettings.stamp(preferences: [one]) != AppSettings.stamp(preferences: []))
    }

    @Test("A rate that changed moves the stamp")
    func changedRateMovesTheStamp() {
        let preferences = [row("JPY", updated: day(2026, 1, 1))]
        let rate = ExchangeRate(currencyCode: "USD", homeCurrencyCode: "JPY", rate: 150)
        rate.updatedAt = day(2026, 1, 1)
        let before = AppSettings.stamp(preferences: preferences, rates: [rate])

        rate.rate = 160
        rate.updatedAt = day(2026, 6, 1)
        let after = AppSettings.stamp(preferences: preferences, rates: [rate])

        #expect(before != after)
    }

    @Test("A rate arriving or leaving moves the stamp")
    func rateCountMovesTheStamp() {
        let preferences = [row("JPY", updated: day(2026, 1, 1))]
        let dollars = ExchangeRate(currencyCode: "USD", homeCurrencyCode: "JPY", rate: 150)
        let euros = ExchangeRate(currencyCode: "EUR", homeCurrencyCode: "JPY", rate: 160)
        euros.updatedAt = dollars.updatedAt

        #expect(
            AppSettings.stamp(preferences: preferences, rates: [dollars])
                != AppSettings.stamp(preferences: preferences, rates: [dollars, euros])
        )
    }

    /// The point of the stamp is to sit still when nothing moved. A stamp
    /// that differed every time would rebuild the settings on every
    /// evaluation, which is what it was written to stop.
    @Test("Unchanged rows give the same stamp")
    func unchangedRowsGiveTheSameStamp() {
        let preferences = [row("JPY", updated: day(2026, 1, 1))]
        let rate = ExchangeRate(currencyCode: "USD", homeCurrencyCode: "JPY", rate: 150)
        rate.updatedAt = day(2026, 1, 1)

        #expect(
            AppSettings.stamp(preferences: preferences, rates: [rate])
                == AppSettings.stamp(preferences: preferences, rates: [rate])
        )
    }

    @Test("What one expense is worth here follows the switch and the rate")
    func amountFollowsTheRules() {
        let dollars = Expense(
            money: Money(minorUnits: 1_000, currencyCode: "USD"),
            category: .food,
            date: .now
        )
        let off = AppSettings(homeCurrencyCode: "JPY")
        let on = AppSettings(homeCurrencyCode: "JPY", countsForeignSpend: true, rates: ["USD": 150])
        #expect(off.amount(of: dollars) == nil)
        #expect(on.amount(of: dollars)?.minorUnits == 1_500)
    }
}
