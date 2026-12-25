// ===================================
// Picker Icons
// v0.0.2 BUILD 2026-12-25 13:58
// The SF Symbols the action picker shows next to automation triggers and Find actions, in the colors Shortcuts uses for them. Anything not listed here has no icon yet.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// SYMBOL TABLES
// ===================================

struct PickerSymbol {
    let name: String
    let color: Color
    // Symbols with bars or waves need a value to be drawn in full.
    var layered = false
}

enum PickerIcons {
    static let automations = PickerSymbol(name: "deskclock", color: .blue)
    static let favorites = PickerSymbol(name: "star.fill", color: FavoritesStore.tint)

    // By the trigger's ID in the catalog. Bluetooth and CarPlay have no SF Symbol of their own.
    static let triggers: [String: PickerSymbol] = [
        "time": PickerSymbol(name: "clock.fill", color: .orange),
        "alarm": PickerSymbol(name: "alarm.fill", color: .orange),
        "sleep": PickerSymbol(name: "bed.double.fill", color: .indigo),
        "arrive": PickerSymbol(name: "figure.walk.arrival", color: .blue),
        "leave": PickerSymbol(name: "figure.walk.departure", color: .blue),
        "email": PickerSymbol(name: "envelope.fill", color: .cyan),
        "message": PickerSymbol(name: "message.fill", color: .green),
        "airplane": PickerSymbol(name: "airplane", color: .orange),
        "wifi": PickerSymbol(name: "wifi", color: .blue, layered: true),
        "bluetooth": PickerSymbol(name: "headphones", color: .blue),
        "nfc": PickerSymbol(name: "wave.3.right", color: .blue, layered: true),
        "carplay": PickerSymbol(name: "car.rear.waves.up.fill", color: .green, layered: true),
        "keyboard": PickerSymbol(name: "keyboard.fill", color: .blue),
        "app": PickerSymbol(name: "arrow.up.right.circle.fill", color: .secondary),
        "wallet": PickerSymbol(name: "wallet.bifold.fill", color: .blue),
        "screenshot": PickerSymbol(name: "camera.viewfinder", color: .blue),
        "notification": PickerSymbol(name: "bell.badge.fill", color: .red),
        "battery": PickerSymbol(name: "battery.50percent", color: .secondary),
        "charging": PickerSymbol(name: "battery.100percent.bolt", color: .green),
        "lowPower": PickerSymbol(name: "battery.25percent", color: .orange),
        "sound": PickerSymbol(name: "ear.badge.waveform", color: .blue, layered: true),
        "focus.Do Not Disturb": PickerSymbol(name: "moon.fill", color: .indigo),
        "focus.Personal": PickerSymbol(name: "person.fill", color: .red),
        "focus.Work": PickerSymbol(name: "lanyardcard.fill", color: Color(red: 0.45, green: 0.96, blue: 0.91)),
        "focus.Sleep": PickerSymbol(name: "bed.double.fill", color: .mint),
        "focus.Gaming": PickerSymbol(name: "gamecontroller.fill", color: .blue),
        "focus.Mindfulness": PickerSymbol(name: "brain.head.profile", color: .mint),
        "focus.Reading": PickerSymbol(name: "book.closed.fill", color: .orange),
        "focus.Reduce Interruptions": PickerSymbol(name: "circle.hexagonpath", color: .purple),
        "focus.Driving": PickerSymbol(name: "car.fill", color: .indigo),
        "focus.Fitness": PickerSymbol(name: "figure.run", color: .green),
        "focus.custom": PickerSymbol(name: "ellipsis.curlybraces", color: .red, layered: true),
    ]

    // By the action's name in Cherri.
    static let actions: [String: PickerSymbol] = [
        "findContacts": PickerSymbol(name: "person.crop.circle", color: .primary),
        "filterFiles": PickerSymbol(name: "text.below.folder.fill", color: .blue),
        "findCalendarEvents": PickerSymbol(name: "calendar", color: .red),
        "findReminders": PickerSymbol(name: "checklist", color: .orange),
        "findPhotos": PickerSymbol(name: "photo.badge.magnifyingglass.fill", color: .pink),
        "findNotes": PickerSymbol(name: "text.pad.header", color: .yellow),
        "findEmails": PickerSymbol(name: "mail.and.text.magnifyingglass", color: .blue),
        "findMessages": PickerSymbol(name: "message.badge.fill", color: .green),
    ]
}

// ===================================
// ICON
// ===================================

struct PickerIcon: View {
    let symbol: PickerSymbol
    var font: Font = .title3
    var width: CGFloat = 32

    var body: some View {
        Image(systemName: symbol.name, variableValue: symbol.layered ? 1 : nil)
            .symbolVariableValueMode(.color)
            .symbolColorRenderingMode(.flat)
            .foregroundStyle(symbol.color)
            .font(font.weight(.regular))
            .frame(width: width)
            .accessibilityHidden(true)
    }
}
