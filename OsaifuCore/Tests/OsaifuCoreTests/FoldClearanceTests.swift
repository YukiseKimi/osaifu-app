import Testing
import CoreGraphics
import OsaifuUI

/// The numbers below were read off an iPhone Duo. A settings row measures 807
/// points across on the inner screen, and the hinge is reported in that row's
/// own coordinates at x 415.5, 40 points wide. The arithmetic does not care,
/// but a failure is easier to picture in real numbers.
private let rowWidth: CGFloat = 807

/// The hinge where a Duo actually reports it.
private let hinge = CGRect(x: 415.5, y: 0, width: 40, height: 100)

/// Deciding how much room a control has beside the fold.
@Suite("Room beside the fold")
struct FoldClearanceTests {

    @Test(
        "The room is what is left of the row beyond the fold",
        arguments: [
            ([hinge], CGFloat(351.5)),
            ([CGRect(x: 200, y: 0, width: 40, height: 100)], CGFloat(567)),
            // Right of centre leaves less, and less is still an answer.
            ([CGRect(x: 600, y: 0, width: 40, height: 100)], CGFloat(167)),
            // Exactly the narrowest field we accept is accepted, rather than
            // being the first case we give up on. Written against the floor
            // rather than against 44, so raising the floor moves the boundary
            // instead of breaking this.
            (
                [
                    CGRect(
                        x: rowWidth - FoldClearance.minimumUsableWidth - 40,
                        y: 0,
                        width: 40,
                        height: 100
                    )
                ],
                FoldClearance.minimumUsableWidth
            )
        ]
    )
    func roomIsWhatIsLeftBeyondTheFold(divisions: [CGRect], expected: CGFloat) {
        #expect(
            FoldClearance.trailingWidth(containerWidth: rowWidth, divisions: divisions) == expected
        )
    }

    // Every case below returns nil, and each has its own reason. They are
    // together because the regression they guard is the same one: a device
    // with no fold, or a fold that narrowing cannot dodge, must keep the
    // layout it has. Answering with a width here would narrow a field on every
    // iPhone that ever reported a region.
    @Test(
        "A control is left alone when narrowing it would not help",
        arguments: [
            // What a screen without a hinge hands over, which is every screen
            // but a Duo's inner one.
            ("no regions came back at all", [CGRect]()),
            ("the band runs across the row, not through it",
             [CGRect(x: 0, y: 0, width: rowWidth, height: 12)]),
            ("the band is wider than the row",
             [CGRect(x: -20, y: 0, width: 900, height: 12)]),
            ("the fold is off the trailing side of the row",
             [CGRect(x: 900, y: 0, width: 40, height: 100)]),
            ("the fold is off the leading side of the row",
             [CGRect(x: -60, y: 0, width: 40, height: 100)]),
            ("the fold leaves too little room to type in",
             [CGRect(x: 780, y: 0, width: 20, height: 100)]),
            ("the fold has no width",
             [CGRect(x: 415.5, y: 0, width: 0, height: 100)])
        ]
    )
    func noUsefulAnswer(reason: String, divisions: [CGRect]) {
        #expect(
            FoldClearance.trailingWidth(containerWidth: rowWidth, divisions: divisions) == nil,
            "Expected no answer because \(reason)"
        )
    }

    /// A device with two hinges must leave the control clear of both. Taking
    /// the first region, or the last, would clear one and lay the field across
    /// the other.
    @Test("Two folds are both cleared, in either order")
    func twoFoldsAreBothCleared() {
        let earlier = CGRect(x: 200, y: 0, width: 40, height: 100)
        let room = rowWidth - hinge.maxX

        #expect(
            FoldClearance.trailingWidth(containerWidth: rowWidth, divisions: [earlier, hinge])
                == room
        )
        // The far band decides the answer whether it arrives first or second,
        // which is what distinguishes a union from "whichever came back
        // first".
        #expect(
            FoldClearance.trailingWidth(containerWidth: rowWidth, divisions: [hinge, earlier])
                == room
        )
    }

    /// A row is measured before it has a width. Asking then must not hand back
    /// a negative width, which SwiftUI would take literally.
    @Test("Nothing is laid out yet")
    func zeroWidthRowHasNoAnswer() {
        #expect(FoldClearance.trailingWidth(containerWidth: 0, divisions: [hinge]) == nil)
        #expect(FoldClearance.trailingWidth(containerWidth: 0, divisions: []) == nil)
    }
}
