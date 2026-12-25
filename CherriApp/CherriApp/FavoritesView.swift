// ===================================
// Favorites Screen
// v0.0.1 BUILD 2026-12-25 13:58
// What the action picker's Favorites card shows before anything is starred: a small looping demo of the swipe that adds a favorite, drawn with a real action row, and the steps in words. The list of favorites itself lives in the picker, because it shares the picker's rows.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// WHICH FAVORITES SHOW
// ===================================

extension ActionCatalog {
    // In the order they were starred or dragged into. Names the catalog no longer has stay saved but aren't listed.
    func starred(_ names: [String]) -> [CatalogAction] {
        names.compactMap { name in
            actions.first { $0.name == name && !$0.isRetired && !ActionVariants.isAlternate($0.name) }
        }
    }
}

// ===================================
// HOW TO ADD ONE
// ===================================

struct FavoritesHowTo: View {
    // The row the demo swipes. Without it only the steps show.
    let example: CatalogAction?

    static let exampleTitle = "Choose from Menu"

    var body: some View {
        List {
            if let example {
                Section {
                    SwipeDemo(action: example)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } header: {
                    Text("No favorites yet")
                        .font(.title3.bold())
                        // An explicit color, because a section header turns .primary into a muted gray.
                        .foregroundStyle(Color(UIColor.label))
                        .textCase(nil)
                }
            }

            Section {
                step(1, "Go back to the list and **swipe right** on any action.")
                step(2, "Tap the gold **Favorite** star.")
            } footer: {
                Text("You can also press and hold an action and choose Add to Favorites. Your favorites will show up here, where you can put them in your own order.")
                    .foregroundStyle(Color.helperText)
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "\(number).circle.fill")
                .foregroundStyle(FavoritesStore.tint)
        }
    }
}

// ===================================
// SWIPE DEMO
// ===================================

private struct SwipeDemo: View {
    let action: CatalogAction

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // How far the row slides, which is also the space the star sits in.
    private static let reveal: CGFloat = 96
    private static let starSize: CGFloat = 54
    private static let fingerSize: CGFloat = 36
    private static let fingerStart: CGFloat = 44

    // One loop. Each step says where everything is once that step is done.
    private enum Step: CaseIterable {
        case rest, touch, swiped, aim, tap, lift

        var isOpen: Bool { [.swiped, .aim, .tap, .lift].contains(self) }
        var isOnStar: Bool { [.aim, .tap, .lift].contains(self) }
        var showsFinger: Bool { [.touch, .swiped, .aim, .tap].contains(self) }

        // Played on the way into the step. The delays are the pauses that let the eye keep up.
        var animation: Animation {
            switch self {
            case .rest: .smooth(duration: 0.45).delay(0.15)
            case .touch: .easeOut(duration: 0.25).delay(1)
            case .swiped: .smooth(duration: 0.7).delay(0.15)
            case .aim: .easeInOut(duration: 0.5).delay(0.4)
            case .tap: .easeOut(duration: 0.15).delay(0.15)
            case .lift: .easeOut(duration: 0.2)
            }
        }
    }

    var body: some View {
        Group {
            if reduceMotion {
                frame(at: .swiped, finger: false)
            } else {
                PhaseAnimator(Step.allCases) { step in
                    frame(at: step, finger: step.showsFinger)
                } animation: { step in
                    step.animation
                }
            }
        }
        // The steps under it say the same thing in words.
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func frame(at step: Step, finger: Bool) -> some View {
        row
            .offset(x: step.isOpen ? Self.reveal : 0)
            .background(alignment: .leading) {
                star
                    .scaleEffect(step == .tap ? 0.88 : step.isOpen ? 1 : 0.4)
                    .opacity(step.isOpen ? 1 : 0)
                    .frame(width: Self.reveal)
            }
            .overlay(alignment: .leading) {
                Circle()
                    .fill(Color.primary.opacity(0.22))
                    .strokeBorder(Color.primary.opacity(0.45), lineWidth: 1.5)
                    .frame(width: Self.fingerSize, height: Self.fingerSize)
                    .scaleEffect(step == .tap ? 0.8 : 1)
                    .opacity(finger ? 1 : 0)
                    .offset(x: fingerX(at: step), y: step.isOnStar ? -10 : 0)
            }
            // The row slides out under the edge, like it does in the list.
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func fingerX(at step: Step) -> CGFloat {
        if step.isOnStar { return (Self.reveal - Self.fingerSize) / 2 }
        return step.isOpen ? Self.fingerStart + Self.reveal : Self.fingerStart
    }

    private var row: some View {
        HStack(spacing: 12) {
            ActionRowText(action: action)
            Image(systemName: "info.circle")
                .font(.title3)
                .foregroundStyle(.tint)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(UIColor.secondarySystemGroupedBackground)))
    }

    // Drawn like the round button iOS shows behind a swiped row.
    private var star: some View {
        VStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 22))
                .foregroundStyle(.white)
                .frame(width: Self.starSize, height: Self.starSize)
                .background(Circle().fill(FavoritesStore.tint))
            Text("Favorite")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}
