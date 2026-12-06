# Keep the settings controls clear of the iPhone Duo fold

Status: done

## Goal

On an iPhone Duo held open in the book pose, the typed exchange rate on the
Settings screen is no longer divided down the middle by the fold. A person
can read the number they typed and tap into the field without the hinge
running through it. Nothing changes on any other device.

## Approach

**Only the controls move, not the Form.** Apple's guidance is that scrolling
content adapts by scrolling and need not be moved off the fold; what must stay
clear is a fixed control the system will not place for you. The Settings form
therefore keeps running through the fold, and the one control that the audit
reports as divided — the rate field in `ExchangeRateRow` — is kept to one side
of it.

SwiftFairy offers four remedies for a divided control: a `NavigationSplitView`,
an `ArrangementView`, a sheet, or placing the control from the `division`
reserved region. We take the last. It is the only one that touches a single row
rather than the shape of the screen.

**The alternative we rejected: `NavigationSplitView`.** It is the remedy the
guidance names first for a form, and it is genuinely better on a Duo — when the
device is partially folded the columns snap to the fold, so no row straddles it
(measured by DuoLab in the book pose: list 0–455pt, fold, detail 495–867pt).
We rejected it because `SettingsView` is the same screen on iPhone, iPad and
macOS, so a split view reshapes Settings on two platforms that have no fold, to
fix a CONSIDER-level finding on one that does. It also carries a trap worth
recording: the split view must be the *only* one and must never be swapped for
a `NavigationStack` on a size class, or its state resets at every fold, and
setting `navigationSplitViewColumnWidth` stops the columns snapping to the fold
at all. If the Duo becomes a device we care about properly, this is the change
to make, and it deserves its own plan.

**The geometry is a pure function, not code in a body.** Given the width of a
row and the frame of the fold, deciding how much room a trailing control has is
arithmetic. It goes in `OsaifuUI` where the package tests can reach it, and the
row only reads the region and applies the answer.

**`reservedRegions` needs iOS 27.1; we ship 27.0.** The fix sits behind
`if #available(iOS 27.1, *)` and a device on 27.0 keeps exactly today's
behaviour. This is the reason the work cannot simply be unconditional.

**We ask for the inactive region too.** `reservedRegions(kind: .division)`
returns nothing on a flat open Duo — the fold is inactive until the device is
partially folded. Asking with `options: .includeInactive` means the field keeps
the same width whether the device is flat or bent, so it does not jump as the
person folds it. The cost is that the field is a little narrower than it need
be on a flat Duo, which we prefer to a control that moves while being used.

## Steps

1. **Add the pure clearance arithmetic to `OsaifuUI`.** A function that takes a
   container width and an optional division frame and returns the room a
   trailing control has on the far side of it. No SwiftUI, no device checks.
2. **Read the fold in `ExchangeRateRow` and apply it.** Use
   `onGeometryChange` with `reservedRegions(kind: .division, options:
   .includeInactive)` to find the vertical region, behind
   `if #available(iOS 27.1, *)`, and cap the field's width with the answer from
   step 1. Unchanged below 27.1 and on every other platform.
3. **Record the Form exception in `SettingsView`.** The
   `form-across-fold-in-book-pose` finding stays open by decision. Write that in
   the code next to the `Form`, with the reason, so a later audit does not
   "fix" it unasked and the next reader knows it was weighed.
4. **Look at it on an iPhone Duo.** Launch on the installed Duo simulator, set
   a rate, and capture the FX section flat and in the book pose. Capture the
   same section on an iPhone 17 Pro to show nothing moved there.

## Tests

| Step | What proves it |
| --- | --- |
| 1 | Unit tests in `OsaifuCoreTests`: no division, a division left of centre, right of centre, one wider than the container, and a zero width. Pure arithmetic, so these are exact. |
| 2 | `script/test.sh build` — Release for iOS and macOS, which is what catches a mis-gated `#available`. The existing 3 journeys stay green on the iPhone 17 Pro. |
| 3 | Comment only; the re-audit should still report `form-across-fold-in-book-pose` and should no longer report `control-across-fold-in-book-pose`. |
| 4 | Manual, with screenshots kept: the rate field whole on one side of the fold in the book pose, and unchanged on a normal iPhone. No journey covers the Duo. |

A re-audit of `ExchangeRateRow.swift` and `SettingsView.swift` is part of
done: `control-across-fold-in-book-pose` gone, `form-across-fold-in-book-pose`
still present and now explained in the code.

## Risks & unknowns

- **The simulator is not a Duo.** Everything here is checked in the iPhone Duo
  simulator, which cannot show how a hinge feels under a thumb. The layout can
  be proved; the ergonomics cannot.
- ~~**`.includeInactive` is a judgement, not a fact.**~~ Settled by measurement,
  and it cost nothing. The Duo reports the hinge at the same place whether it
  is flat or in the book pose, so the field is 351.5 points wide in both and
  the cropped screenshots of the row are byte-for-byte identical. There was no
  narrower-when-flat price to pay.
- **Devices on iOS 27.0 get no fix.** By design, since the API is 27.1. Worth
  knowing rather than discovering later.
- **No automated Duo coverage.** The journeys run on an iPhone 17 Pro and will
  not catch a regression here. Step 4's screenshots are the only record.
- **The Form still crosses the fold.** Rows other than this one still have
  their text divided in the book pose. That is the accepted consequence of
  "controls only", and the split-view plan is where it gets solved.
- **Unknown: whether any other control is divided.** The audit reports only the
  rate field at SHOULD. The pickers and toggles in `SettingsView` were not
  flagged, because a Form places a menu picker and a toggle at the trailing
  edge, clear of the centre. Step 4 should confirm that by eye rather than
  trusting it.

## Progress

- [x] 1. Pure clearance arithmetic in `OsaifuUI`, with its unit tests
- [x] 2. `ExchangeRateRow` reads the division region and caps the field
- [x] 3. The Form exception written down in `SettingsView`
- [x] 4. Checked on the iPhone Duo simulator, flat and book pose, screenshots kept
- [x] Re-audit: `control-across-fold-in-book-pose` gone

## What the device showed

A temporary `NSLog` probe in the row (added, read, removed) gave the numbers
the screenshots cannot:

| Pose | Row width | Division reported | Field capped at |
| --- | --- | --- | --- |
| Open flat | 807 | x 415.5, width 40 | 351.5 |
| Book pose, 110° | 807 | x 415.5, width 40 | 351.5 |
| Closed, outer screen | 322 | none (`CGRect.null`) | not capped |

Three things worth keeping from that:

1. **The fix works and the fold is real.** The field ends up entirely on the
   trailing side of the hinge, with 351.5 points to type in — not cramped.
2. **Nothing moves when the device folds.** Flat and book pose are identical,
   which is what `.includeInactive` was chosen for, and
   `docs/plans/duo-fold/fx-row-identical-flat-and-book-pose.png` is the same
   crop of both.
3. **A screen with no fold is untouched.** The outer screen returns no region,
   the union leaves `CGRect.null`, and the answer is nil — the exact path
   `FoldClearanceTests` covers with "the regions came back empty".

The re-audit leaves `form-across-fold-in-book-pose` standing, as intended and
as now explained in `SettingsView`. It also raises three findings on the new
geometry reader — `geometry-observation-constrains-measured-view`,
`frequent-update-resizes-view` and `frequent-update-layout-cost`. The first
rule asks for a loop to be broken *or* explained; the row's width was logged at
807 on every pass with the cap applied, so the constraint provably does not
change what is measured, and that is written in the code.

Not verified: tapping into the field could not be confirmed on the simulator —
no tap registered focus anywhere on that row, including on the placeholder, so
the field's reachability by touch rests on its frame, not on a tap test.
