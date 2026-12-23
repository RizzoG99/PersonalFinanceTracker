import SwiftUI

struct ProfilePersonalInfoSection: View {
    @Binding var fullName: String

    var body: some View {
        // A short placeholder: the field is one line, and a longer one is cut at the largest
        // text sizes (#353).
        TextField("Your name", text: $fullName)
            .foregroundStyle(.textPrimary)
            .accessibilityLabel("Name")
    }
}
