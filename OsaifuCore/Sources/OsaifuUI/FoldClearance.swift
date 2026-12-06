import CoreGraphics

/// How much room a trailing control has beside a fold.
///
/// An iPhone Duo held part-way open reports its hinge as a reserved region of
/// kind `.division`: a band the system would rather nothing important sat
/// under. A control that takes the full width of the screen lies across it, so
/// in the book pose the number a person typed is divided down the middle.
///
/// Deciding how much room is left is arithmetic, so it lives here rather than
/// in a view's body: the view reads the region and applies the answer, and
/// every edge case is settled by a test instead of by folding a simulator.
public enum FoldClearance {

    /// The narrowest a field may become before leaving it across the fold is
    /// the better of two bad answers.
    ///
    /// It is the smallest comfortable tap target. A field squeezed below it
    /// cannot be typed into, and a control nobody can use is worse than one
    /// the hinge runs through.
    public static let minimumUsableWidth: CGFloat = 44

    /// The width a trailing control may take to stay clear of the fold, or nil
    /// when it should keep the width it already had.
    ///
    /// Both the width and the frame are in the control's own coordinate space,
    /// which is what `onGeometryChange` hands over.
    ///
    /// Nil is the answer in more cases than the two guards below suggest,
    /// because the floor settles the rest of them. A band wider than the row,
    /// a hinge running across the row rather than through it, one off the
    /// trailing side, and a row that has not been laid out yet all leave
    /// nothing beyond the fold to work with, so each falls out as room that is
    /// zero or less. Guarding them separately would read as four more
    /// decisions when there is only one.
    public static func trailingWidth(containerWidth: CGFloat, divisions: [CGRect]) -> CGFloat? {
        // Every band at once, not the first of them: a device with two folds
        // should leave the control clear of both, whatever order they arrive
        // in. `.null` is the identity for union, so no regions at all stays
        // null and falls out at the guard below.
        let division = divisions.reduce(CGRect.null) { $0.union($1) }

        // A band with no width is no band. This one needs saying, because such
        // a region sits in the middle of the row and would otherwise look like
        // a fold worth dodging. `isEmpty` covers `.null` as well.
        guard !division.isEmpty else { return nil }

        // A band that ends before the row starts is a hinge elsewhere on
        // screen. Without this, the room beyond it would come out wider than
        // the row itself.
        guard division.maxX > 0 else { return nil }

        let room = containerWidth - division.maxX
        return room >= minimumUsableWidth ? room : nil
    }
}
