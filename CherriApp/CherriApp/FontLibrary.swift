// ===================================
// Font Library
// v0.0.1 BUILD 2027-01-01 04:15
// Font files people add themselves (.ttf, .otf, .ttc). Each one is copied into the app and handed to iOS every time the app opens, so it works in the editor without being installed on the phone.
// dev by @dastefster 🍒🔨
// ===================================

import CoreText
import UIKit

// ===================================
// LIBRARY
// ===================================

enum FontLibrary {
    struct Entry: Identifiable, Equatable {
        // The PostScript name, which is what the editor saves.
        let id: String
        let title: String
        let file: URL
    }

    enum Problem: LocalizedError {
        case notAFont
        case alreadyAdded

        var errorDescription: String? {
            switch self {
            case .notAFont: "That file isn't a font the iPhone can use. Try a TTF or OTF file. If it's inside a ZIP, tap the ZIP in Files first to open it."
            case .alreadyAdded: "You already added that font."
            }
        }
    }

    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Fonts", directoryHint: .isDirectory)
    }

    private static var files: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    // Read from disk once, then kept up to date by add and remove.
    private static var known: [Entry]?

    static var entries: [Entry] {
        if let known { return known }
        let found = files.flatMap(faces)
        known = found
        return found
    }

    static func contains(_ name: String) -> Bool {
        entries.contains { $0.id == name }
    }

    // Has to run before the editor first asks for a font.
    static func registerAll() {
        for file in files {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
        requestInstalledFont()
    }

    // Counts up when a font from another app becomes available, so the editor knows to look again.
    static let arrivalKey = "installedFontArrivals"

    // A font that another app installed on the phone has to be asked for again every time this app opens.
    private static func requestInstalledFont() {
        guard let name = UserDefaults.standard.string(forKey: EditorSettings.fontKey), name != EditorSettings.systemFontID, UIFont(name: name, size: 12) == nil else { return }

        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: name] as CFDictionary)
        CTFontManagerRequestFonts([descriptor] as CFArray) { _ in
            DispatchQueue.main.async {
                guard UIFont(name: name, size: 12) != nil else { return }
                let arrivals = UserDefaults.standard.integer(forKey: arrivalKey)
                UserDefaults.standard.set(arrivals + 1, forKey: arrivalKey)
            }
        }
    }

    // ===================================
    // ADDING AND REMOVING
    // ===================================

    @discardableResult
    static func add(_ source: URL) throws -> [Entry] {
        let isGranted = source.startAccessingSecurityScopedResource()
        defer { if isGranted { source.stopAccessingSecurityScopedResource() } }

        let found = faces(in: source)
        guard !found.isEmpty else { throw Problem.notAFont }
        guard !found.contains(where: { contains($0.id) }) else { throw Problem.alreadyAdded }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var copy = folder.appending(path: source.lastPathComponent)
        if FileManager.default.fileExists(atPath: copy.path) {
            copy = folder.appending(path: UUID().uuidString + "." + source.pathExtension)
        }
        try FileManager.default.copyItem(at: source, to: copy)

        // A font that's already on the phone can't be registered again, but then it works anyway.
        CTFontManagerRegisterFontsForURL(copy as CFURL, .process, nil)
        let added = faces(in: copy)
        guard added.contains(where: { UIFont(name: $0.id, size: 12) != nil }) else {
            try? FileManager.default.removeItem(at: copy)
            throw Problem.notAFont
        }
        known = nil
        return added
    }

    // A file can hold several styles, and they go together.
    static func remove(_ entry: Entry) {
        CTFontManagerUnregisterFontsForURL(entry.file as CFURL, .process, nil)
        try? FileManager.default.removeItem(at: entry.file)
        known = nil
    }

    private static func faces(in file: URL) -> [Entry] {
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor] ?? []
        return descriptors.compactMap { descriptor in
            guard let name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String else { return nil }
            let title = CTFontDescriptorCopyAttribute(descriptor, kCTFontDisplayNameAttribute) as? String
            return Entry(id: name, title: title ?? name, file: file)
        }
    }
}
