import SwiftUI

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
        navigate: ((Field) -> Void)? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) -> some View {
        // The system's own keyboard buttons: they follow the keyboard's edges, so ‹ › lead and
        // Done trails on every device without sizing anything ourselves (#229).
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                // Keyboard items from every view on screen are merged: without this gate Home's
                // Done also showed up over the iPad inspector's form.
                if focus.wrappedValue != nil {
                    if !hideFocusButtons {
                        let index = focus.wrappedValue.flatMap { order.firstIndex(of: $0) }

                        Button {
                            if let index, index > 0 {
                                let target = order[index - 1]
                                if let navigate { navigate(target) } else { focus.wrappedValue = target }
                            }
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .accessibilityLabel("Previous field")
                        .disabled(index == nil || index == 0)

                        Button {
                            if let index, index < order.count - 1 {
                                let target = order[index + 1]
                                if let navigate { navigate(target) } else { focus.wrappedValue = target }
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .accessibilityLabel("Next field")
                        .disabled(index == nil || index == order.count - 1)
                    }

                    Spacer()
                    accessory()
                    Spacer()

                    if !hideDone {
                        Button("Done") { focus.wrappedValue = nil }
                            .fontWeight(.semibold)
                            // Tells it apart from the iPad keyboard's own "Done" keys in UI tests.
                            .accessibilityIdentifier("keyboardDone")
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
