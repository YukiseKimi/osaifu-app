# Animate the charts in on arrival

Status: draft

## Goal

As each chart scrolls up into view on Overview, History or Dashboard, it draws
itself in — bars rising from nothing, the donut sweeping round — instead of
appearing fully formed. A new **Animations** switch in Settings turns off every
animation in the app, and the system's Reduce Motion setting always wins.

## Approach

### What animates, and when

**Six places, not five.** The five Swift Charts views — `CategoryDonut`
(Overview), `HistoryChart` (History), and `CategoryPie`, `MonthBars`,
`YearBars` (Dashboard) — plus the budget `ProgressView` at
`BudgetsView.swift:182`. That last one is not a `Chart`, but it is a bar that
fills in proportion to data, so it reads as a diagram to anyone looking at it.
`BudgetLine` turns out to be text only and is not a candidate.

**As it scrolls into view.** Each chart animates when it comes into the
viewport, and again whenever it comes back. *Reversed 2026-12-06:* this was
first settled the other way round — everything visible animating once on
arrival, and nothing on scroll. What the reversal costs is under "When a chart
animates" below.

**Marks grow. The donut sweeps.** The donut uses one progress value scaling
every sector's angle together, so the ring fills round like a clock hand.
*Rejected:* sectors arriving one after another — `chartForegroundStyleScale`
builds its `domain` and `range` from `totals`, so keeping every sector present
and scaling the angles leaves the colour mapping fixed, where sectors arriving
one by one risk colours shifting mid-animation.

**`.easeOut`, about 0.5s.** *Rejected:* the house `.snappy`, and every other
spring. Springs overshoot, and a bar whose height is the number briefly shows a
value that is not the data. Also rejected: anything past ~0.7s, because it is
paid on every single tab switch.

**Dashboard staggers, 0.08s apart in grid order**, through an explicit `order:`
parameter defaulting to 0. *Rejected:* deriving position — it cannot be done
across sibling views. Overview and History omit the parameter, which is honest
about where staggering applies.

**It replays on every arrival.** *Rejected:* once per launch — it needs
per-chart state that survives tab switches, and a chart that animates sometimes
reads as broken rather than restrained.

**Data changing while you watch interpolates, old value to new.** It must not
replay the sweep from zero: the **+** button lives on Overview, so re-sweeping
would make adding an expense feel like the screen reloading.

**A touch on `MonthBars` cancels the animation and snaps to final.** A touch
means "show me the number now". *Rejected:* ignoring input until it settles (a
control that ignores you for half a second feels broken) and doing nothing (the
scrub readout would report a value mid-animation, which is a lie).

### When a chart animates

Every chart sits in a lazy container — `List` on Overview and History,
`LazyVGrid` on Dashboard — and those realise a row as it is about to be needed.
So `.onAppear` **on the chart itself** is the trigger, and nothing has to be
threaded down from the view's root.

This is much the simpler of the two designs. What it costs: a chart scrolled
past repeatedly animates again each time it returns, because Q4 settled replay
on every time. If that reads as fidgety in daily use, the answer is a
per-visit guard, not a redesign.

*The design this replaced:* each view's root owning a `hasArrived` flag in the
Environment so that only the first screenful animated. It is dropped because
the behaviour it existed to protect is no longer the behaviour wanted — and
with it goes its dependency on `onAppear`/`onDisappear` firing on tab switch,
which was this plan's largest unverified assumption.

### The switch

`@AppStorage("showsAnimations")`, default `true`, device-local — the same
storage as `Theme`, in the same Appearance section, labelled **Animations** /
「アニメーション」.

*Rejected:* a stored property on `Preferences`. It would reach the watch, but
only over CloudKit — so only with an iCloud account, and only eventually. The
price is a schema **V5**, a migration stage, an `AppSettings` field, a setter
and a `SettingsWriter` projection, to control one `.snappy` counter on another
device. Migrations are this app's riskiest change; `MigrationTests.swift`
exists because that is where real damage happens. Motion tolerance is also
reasonably a per-device choice, which is why `Theme` is device-local already.

*Rejected:* the negative name `reducesMotion`. It produces
`!reducesMotion && !systemReduceMotion` at the call site, which is where
double-negative bugs live.

**A footer when Reduce Motion is on**, naming the system setting: *"Turned off
by Reduce Motion in System Settings."* /
「システム設定の『視差効果を減らす』によりオフになっています。」 The Japanese term is
the user's, taken on the explicit understanding that it can change later:
Apple's own wording for Reduce Motion on iOS 27 was not confirmed here.

### Reduce Motion

The system setting always wins: the switch can only turn motion **off**, never
back on. When Reduce Motion is on, the switch shows as off and disabled.
*Rejected:* letting the in-app switch override it — an app should not overrule
an accessibility setting, however well meant.

**The watch** is covered through its own system Reduce Motion, not through this
switch: no storage, no sync, no schema change. Only `AmountView`'s existing
`.snappy` counter is affected. No arrival animation is added to the watch.

### Where the logic lives

"Should this animate right now?" combines three inputs — the stored switch, the
system Reduce Motion environment value, and the hermetic launch flag. That goes
in `OsaifuUI` as a pure function with unit tests, the same shape as
`FoldClearance`, and the SwiftUI modifier is a thin wrapper over it. Three-way
precedence is exactly the kind of thing that gets eyeballed and quietly broken.

A sealed launch pins animations off through a new `LaunchFlag` case. No journey
asserts on a chart today, so nothing is failing now — but arrival animation is
precisely what would make a future chart assertion flaky.

## Steps

1. **The decision function in `OsaifuUI`**, with its unit tests. Pure, no
   SwiftUI, no device checks.
2. **The `LaunchFlag` case and `HermeticLaunch` wiring**, so a sealed launch
   pins animations off.
3. **The shared modifier** in `OsaifuUI`, driven by the chart's own
   `.onAppear`, with the `order:` parameter defaulting to 0. No environment
   flag and no change to any view's root.
4. **Apply it to the six places**, passing `order:` 0, 1, 2 on Dashboard.
5. **The Settings switch**: `@AppStorage`, Appearance section under Theme,
   accessibility identifier, registry and mirror updated, English and Japanese
   strings in `Osaifu/Localizable.xcstrings`.
6. **`MonthBars`**: a touch cancels the animation and snaps to final.
7. **The watch**: `AmountView` honours the watch's own Reduce Motion.

## Tests

| Step | What proves it |
| --- | --- |
| 1 | Unit tests over every combination of switch x Reduce Motion x hermetic flag. Pure, so these are exact. |
| 2 | `script/test.sh journey` — the 3 journeys stay green with animations pinned off. |
| 3-4 | `script/test.sh build` — Release for iOS and macOS. |
| 5 | `script/test.sh ids` — registry and mirror agree after the new identifier. |
| 6-7 | `script/test.sh packages`, plus the build lane for the watch target. |
| All | Manual: arrive at each of the three views on iPhone and on the Mac; scroll each chart up into view and confirm it draws itself in rather than arriving already finished, then scroll it away and back and confirm it replays; add an expense on Overview and confirm the donut interpolates rather than re-sweeping; switch Animations off; turn system Reduce Motion on. |

## Risks & unknowns

- **Lazy containers realise rows early.** `List` and `LazyVGrid` can fire
  `onAppear` shortly before a row is really on screen, so a chart may have
  finished animating by the time you see it and look static. This is now the
  main risk to the feature doing anything at all, and it wants checking on a
  real scroll before step 4 is called done.
- **Repeated scrolling replays it.** Scrolling a chart out and back animates it
  again, every time. That follows from Q2 and Q4 together and is intended; it
  is listed here because it is the thing most likely to be reported as a bug.
- **Colour mapping on data change.** The sweep keeps the style scale's domain
  fixed on arrival, but a category appearing or disappearing while the chart is
  on screen could still shift colours. Not addressed here.
- **0.5s is paid on every tab switch.** If it drags in daily use, the duration
  is one constant.
- **No automated coverage of the animation itself.** The decision function's
  unit tests are the regression guard; nothing asserts that a bar actually
  grew.
- **Nothing exercises arrival on macOS.** The build lane compiles it; the
  journeys run on an iPhone 17 Pro only.

## Progress

- [ ] 1. Decision function in `OsaifuUI`, with unit tests
- [ ] 2. `LaunchFlag` case and `HermeticLaunch` wiring
- [ ] 3. Shared modifier, driven by each chart's own `onAppear`
- [ ] 4. Applied to the six charts, staggered on Dashboard
- [ ] 5. Settings switch, identifier, English and Japanese strings
- [ ] 6. `MonthBars` touch cancels and snaps
- [ ] 7. Watch honours its own Reduce Motion
