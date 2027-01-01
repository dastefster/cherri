// ===================================
// Gingerella
// v0.0.2 BUILD 2027-01-01 06:01
// An Easter egg: entering the code of Gingerella's fur, in the hex box or on Apple's color screen, shows her photo for a few seconds.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI
import UIKit

// ===================================
// POP-UP
// ===================================

private struct GingerellaPopUp: ViewModifier {
    @Binding var isShowing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if isShowing {
                    card
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                        .onTapGesture { isShowing = false }
                        // Ends with the card, so a tap or leaving the screen can't leave an old timer behind to close the next one early.
                        .task {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            AccessibilityNotification.Announcement("Gingerella Orange. A photo of Gingerella, an orange cat.").post()
                            try? await Task.sleep(for: .seconds(3.5))
                            if !Task.isCancelled { isShowing = false }
                        }
                }
            }
            .animation(.easeInOut(duration: 0.45), value: isShowing)
    }

    private var card: some View {
        VStack(spacing: 12) {
            Image("Gingerella")
                .resizable()
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text("Gingerella Orange")
                .font(.headline)
                .foregroundStyle(Color.primary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color(uiColor: UIColor(hex: AccentChoice.gingerella)), lineWidth: 3)
        }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
        .frame(maxWidth: 290)
        .padding()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gingerella, an orange cat")
        .accessibilityAddTraits(.isImage)
    }
}

// ===================================
// MODIFIER
// ===================================

extension View {
    func gingerella(isShowing: Binding<Bool>) -> some View { modifier(GingerellaPopUp(isShowing: isShowing)) }
}
