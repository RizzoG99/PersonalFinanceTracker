import SwiftUI

/// The bar is one fixed strip: ‹ ›, the extras and Done together are almost as wide as an iPhone
/// at accessibility sizes, and when they don't fit the system moves Done into its "…" menu, whose
/// popup then fills the screen (#492). A fixed size, the one at the default text size, keeps them
/// from growing with the text.
private let barFont = Font.system(size: 17)

extension View {
    /// Adds the standard ‹ › / Done buttons above the keyboard for moving between a form's text fields.
    ///
    /// Apply it to the screen's scroll container, not to a view inside it: it also reserves space
    /// below the content, which anywhere else shows up as blank layout (#468).
    ///
    /// Without it the only way off a field is dismissing the keyboard and scrolling to the next one —
    /// which in landscape means scrolling a form that has almost no room to scroll. The amount fields
    /// make it worse: a `decimalPad` has no Return key at all, so `submitLabel` can't help there.
    ///
    /// - Parameters:
    ///   - order: the fields in tab order. Typed fields only — chaining into a picker would
    ///     make Next look like it dismissed the keyboard for nothing.
    ///   - showsAccessory: whether `accessory` has anything to show right now. Tells the bar to
    ///     lay ‹ ›, the extras and Done out as one evenly spaced bar; without it ‹ › lead and Done trails.
    ///   - accessory: extra controls between ‹ › and Done, for form-specific actions that only
    ///     make sense while this particular keyboard is up. Empty by default.
    ///   - navigate: called instead of assigning `focus.wrappedValue` directly when set. Lets a
    ///     caller with a ScrollViewReader scroll the target field into view first and only
    ///     request focus once it's actually on screen — setting FocusState for a field whose row
    ///     is currently scrolled out of a Form/List isn't guaranteed to move first responder.
    ///     nil (default) keeps the old direct-assignment behavior.
    func keyboardFieldNavigation<Field: Hashable, Accessory: View>(
        _ focus: FocusState<Field?>.Binding,
        order: [Field],
        hideDone: Bool = false,
        hideFocusButtons: Bool = false,
        showsAccessory: Bool = false,
        navigate: ((Field) -> Void)? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) -> some View {
        // The system's own keyboard buttons: they follow the keyboard's edges, so ‹ › lead and
        // Done trails on every device without sizing anything ourselves (#229).
        // Keyboard items from every view on screen are merged: without the focus gate Home's
        // Done also showed up over the iPad inspector's form.
        let index = focus.wrappedValue.flatMap { order.firstIndex(of: $0) }
        let previousNext = Group {
            Button {
                if let index, index > 0 {
                    let target = order[index - 1]
                    if let navigate { navigate(target) } else { focus.wrappedValue = target }
                }
            } label: {
                Image(systemName: "chevron.up").font(barFont)
            }
            .accessibilityLabel("Previous field")
            .disabled(index == nil || index == 0)

            Button {
                if let index, index < order.count - 1 {
                    let target = order[index + 1]
                    if let navigate { navigate(target) } else { focus.wrappedValue = target }
                }
            } label: {
                Image(systemName: "chevron.down").font(barFont)
            }
            .accessibilityLabel("Next field")
            .disabled(index == nil || index == order.count - 1)
        }
        let done = Button("Done") { focus.wrappedValue = nil }
            .font(barFont.weight(.semibold))
            // Tells it apart from the iPad keyboard's own "Done" keys in UI tests.
            .accessibilityIdentifier("keyboardDone")

        return toolbar {
            if focus.wrappedValue != nil {
                if showsAccessory, UIDevice.current.userInterfaceIdiom != .pad {
                    // One bar: flexible system spaces spread ‹ ›, the extras and Done with equal
                    // gaps. Two `Spacer()`s in one group didn't: the system centred the middle
                    // group between sides of different widths. Not on iPad, where this bar shrinks
                    // to its content and floats mid-screen instead of ‹ › leading and Done trailing.
                    if !hideFocusButtons {
                        ToolbarItemGroup(placement: .keyboard) { previousNext }
                    }
                    ToolbarSpacer(.flexible, placement: .keyboard)
                    ToolbarItem(placement: .keyboard) { accessory().font(barFont) }
                    ToolbarSpacer(.flexible, placement: .keyboard)
                    if !hideDone {
                        ToolbarItem(placement: .keyboard) { done }
                    }
                } else {
                    // ‹ › lead, Done trails, the extras (if any) between.
                    ToolbarItemGroup(placement: .keyboard) {
                        if !hideFocusButtons { previousNext }
                        Spacer()
                        if showsAccessory {
                            accessory().font(barFont)
                            Spacer()
                        }
                        if !hideDone { done }
                    }
                }
            }
        }
        // The buttons float over the content, and scroll avoidance (the system's, and a manual
        // `scrollTo`) only clears the keyboard itself: without this a focused field near the
        // bottom ends up behind them. Reserved only while they are showing.
        .safeAreaInset(edge: .bottom) {
            if focus.wrappedValue != nil {
                Color.clear.frame(height: 60)
            }
        }
    }
}
