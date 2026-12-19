// ===================================
// Log Media
// v0.0.4 BUILD 2026-12-19 06:45
// Keeps the files and images a Log action is given, next to the log: each line's files in their own folder in the shared App Group, with a small thumbnail for images and the first page of PDFs, and a copy under the file's own name for opening or sharing it. A file over the per-file limit is only recorded by name and size, and when everything together passes the total limit the oldest lines' files are removed first.
// dev by @dastefster 🍒🔨
// ===================================

import AppIntents
import Foundation
import ImageIO
import PDFKit
import UIKit
import UniformTypeIdentifiers

// ===================================
// MODEL
// ===================================

// What a log line remembers about one attached file. Optional parts stay optional so a line written by a newer build can still be read by an older one.
nonisolated struct LogAttachment: Codable, Hashable, Sendable {
    let name: String
    let typeIdentifier: String?
    let byteCount: Int
    // The whole file was kept. False when it was too big, so only its name and size are known.
    let stored: Bool
    // File names inside the line's own folder. Nil for a part that was not kept.
    let fileName: String?
    let thumbnailName: String?

    var type: UTType? {
        typeIdentifier.flatMap { UTType($0) }
    }

    var isImage: Bool {
        type?.conforms(to: .image) ?? false
    }
}

// ===================================
// STORE
// ===================================

// A value with its own folder and limits, so tests can point it at a temporary folder with tiny limits. The app uses `shared`.
nonisolated struct LogMedia: Sendable {
    struct Limits: Sendable {
        var perFile: Int
        var total: Int
        var thumbnailPixels: Int

        static let standard = Limits(perFile: 25 * 1024 * 1024, total: 150 * 1024 * 1024, thumbnailPixels: 600)
    }

    let root: URL?
    let limits: Limits

    static var shared: LogMedia {
        LogMedia(
            root: FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: IntentLogStore.groupID)?
                .appendingPathComponent("intent-log-media", isDirectory: true),
            limits: .standard
        )
    }

    // A line being written is in the folder before it is in the log, so a cleanup must leave anything this young alone.
    private static let orphanGrace: TimeInterval = 60

    // ===================================
    // LOCATIONS
    // ===================================

    func folder(for entryID: UUID) -> URL? {
        root?.appendingPathComponent(entryID.uuidString, isDirectory: true)
    }

    // Nil when the file isn't there, which is how the card knows it was removed to save space.
    func fileURL(for attachment: LogAttachment, entryID: UUID) -> URL? {
        existing(attachment.fileName, entryID: entryID)
    }

    func thumbnailURL(for attachment: LogAttachment, entryID: UUID) -> URL? {
        existing(attachment.thumbnailName, entryID: entryID)
    }

    private func existing(_ name: String?, entryID: UUID) -> URL? {
        guard let name, let url = folder(for: entryID)?.appendingPathComponent(name) else { return nil }
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // ===================================
    // STORE
    // ===================================

    // Never throws: a log must not break the shortcut writing to it, so a file that can't be kept comes back as a name and size.
    func store(_ files: [IntentFile], entryID: UUID) -> [LogAttachment] {
        guard !files.isEmpty else { return [] }

        let manager = FileManager.default
        let folder = folder(for: entryID)
        if let folder {
            try? manager.createDirectory(
                at: folder,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
            )
        }

        // One line can't use more than the whole allowance by itself, however many files it carries.
        var used = 0
        var attachments: [LogAttachment] = []
        for (index, file) in files.enumerated() {
            attachments.append(storeOne(file, index: index, folder: folder, used: &used))
        }

        prune(keeping: entryID)
        return attachments
    }

    private func storeOne(_ file: IntentFile, index: Int, folder: URL?, used: inout Int) -> LogAttachment {
        let manager = FileManager.default
        let source = file.fileURL

        // Asking the file system for the size means a huge file is never read into memory just to be refused.
        let size = source
            .flatMap { (try? manager.attributesOfItem(atPath: $0.path)[.size]) as? NSNumber }?
            .intValue ?? file.data.count

        let name = file.filename.isEmpty ? "File" : file.filename
        // Shortcuts often hands over a file with a generic type or a name like "report.2019.0059", so what it really is gets worked out from its first bytes too.
        let type = Self.resolvedType(name: name, declared: file.type, header: Self.header(of: source, orData: file.data))
        let isImage = type?.conforms(to: .image) ?? false
        let isPDF = type?.conforms(to: .pdf) ?? false

        let storedName = Self.storedName(index: index, filename: name, type: type)
        let thumbnailName = "\(index).thumb.jpg"
        let destination = folder?.appendingPathComponent(storedName)

        var kept = false
        if let destination, size <= limits.perFile, used + size <= limits.total {
            if let source, (try? manager.copyItem(at: source, to: destination)) != nil {
                kept = true
            } else if (try? file.data.write(to: destination, options: .completeFileProtectionUntilFirstUserAuthentication)) != nil {
                kept = true
            }
            if kept {
                used += size
                protect(destination)
            }
        }

        // An image too big to keep still gets its thumbnail, made by streaming the file through ImageIO without decoding the whole picture.
        var thumbnailKept = false
        if isPDF, let folder {
            let thumbnail = folder.appendingPathComponent(thumbnailName)
            // Read the copy kept in the log when there is one, since that is certain to be readable here. The file Shortcuts handed over may only be good for copying.
            let readable = kept ? destination : source
            if writePDFThumbnail(source: readable, data: readable == nil ? file.data : nil, to: thumbnail) {
                thumbnailKept = true
                used += (try? manager.attributesOfItem(atPath: thumbnail.path)[.size] as? NSNumber)?.intValue ?? 0
            }
        } else if isImage, let folder {
            let imageSource: CGImageSource?
            if kept, let destination {
                imageSource = CGImageSourceCreateWithURL(destination as CFURL, nil)
            } else if let source {
                imageSource = CGImageSourceCreateWithURL(source as CFURL, nil)
            } else {
                imageSource = CGImageSourceCreateWithData(file.data as CFData, nil)
            }

            let thumbnail = folder.appendingPathComponent(thumbnailName)
            if let imageSource, writeThumbnail(from: imageSource, to: thumbnail) {
                thumbnailKept = true
                used += (try? manager.attributesOfItem(atPath: thumbnail.path)[.size] as? NSNumber)?.intValue ?? 0
            }
        }

        return LogAttachment(
            name: name,
            typeIdentifier: type?.identifier,
            byteCount: size,
            stored: kept,
            fileName: kept ? storedName : nil,
            thumbnailName: thumbnailKept ? thumbnailName : nil
        )
    }

    // The original name can hold anything, so the file on disk is just its position and extension, and the original name lives in the log line.
    // A name with no extension borrows the one for its type, since Quick Look decides how to show a file from its extension.
    static func storedName(index: Int, filename: String, type: UTType? = nil) -> String {
        let own = (filename as NSString).pathExtension
        let ext = String((extensionToAdd(own: own, resolved: type) ?? own).lowercased().filter { $0.isLetter || $0.isNumber }.prefix(10))
        return ext.isEmpty ? "\(index)" : "\(index).\(ext)"
    }

    // ===================================
    // FILE TYPE
    // ===================================

    // What a file really is, from the strongest evidence to the weakest: its first bytes, the type it was handed over with (unless that is only "some data"), then its extension if the system knows it.
    static func resolvedType(name: String, declared: UTType?, header: Data?) -> UTType? {
        if let sniffed = sniffedType(header) { return sniffed }
        if let declared, !declared.isDynamic, declared != .data, declared != .item, declared != .content { return declared }
        let own = (name as NSString).pathExtension
        if !own.isEmpty, let known = UTType(filenameExtension: own), !known.isDynamic { return known }
        return nil
    }

    // Only the formats people really send to a log, and only by their fixed signatures.
    static func sniffedType(_ header: Data?) -> UTType? {
        guard let header, header.count >= 4 else { return nil }
        let bytes = [UInt8](header.prefix(8))
        if bytes.starts(with: Array("%PDF".utf8)) { return .pdf }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return .png }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if bytes.starts(with: Array("GIF8".utf8)) { return .gif }
        return nil
    }

    // The extension a file needs added so Quick Look can tell what it is: none when its own extension already fits, which is not the case for "report.2019.0059" or a name with no extension at all.
    static func extensionToAdd(own: String, resolved: UTType?) -> String? {
        guard let resolved, let ext = resolved.preferredFilenameExtension else { return nil }
        if !own.isEmpty, let ownType = UTType(filenameExtension: own), !ownType.isDynamic, ownType.conforms(to: resolved) { return nil }
        return ext
    }

    // The first bytes of a file, read without loading the rest of it.
    static func header(of url: URL?, orData data: @autoclosure () -> Data) -> Data? {
        guard let url else { return Data(data().prefix(16)) }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: 16)
    }

    // ===================================
    // OPEN
    // ===================================

    // What the person sees and shares is a copy in a temporary folder under the file's own name, because the one kept in the log is only called 0.pdf. Earlier copies are cleared first, so at most one is ever around.
    func previewCopy(of attachment: LogAttachment, entryID: UUID) -> URL? {
        guard let source = fileURL(for: attachment, entryID: entryID) else { return nil }

        let manager = FileManager.default
        let previews = manager.temporaryDirectory.appendingPathComponent("log-preview", isDirectory: true)
        try? manager.removeItem(at: previews)

        let folder = previews.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = folder.appendingPathComponent(Self.displayFileName(for: attachment, header: Self.header(of: source, orData: Data())))
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.copyItem(at: source, to: destination)
        } catch {
            return nil
        }
        return destination
    }

    // The original name, made safe to use as a file name, with the extension for its type if it had none or its own doesn't fit the file.
    static func displayFileName(for attachment: LogAttachment, header: Data? = nil) -> String {
        var name = attachment.name
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "File" }
        let resolved = resolvedType(name: name, declared: attachment.type, header: header)
        if let ext = extensionToAdd(own: (name as NSString).pathExtension, resolved: resolved) {
            name += ".\(ext)"
        }
        return name
    }

    // The first page, drawn by PDFKit, which reads the page it needs and not the whole document.
    private func writePDFThumbnail(source: URL?, data: Data?, to url: URL) -> Bool {
        let document = source.flatMap { PDFDocument(url: $0) } ?? data.flatMap { PDFDocument(data: $0) }
        guard let page = document?.page(at: 0) else { return false }

        let box = page.bounds(for: .mediaBox)
        guard box.width > 0, box.height > 0 else { return false }
        let scale = CGFloat(limits.thumbnailPixels) / max(box.width, box.height)
        let image = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)

        guard let jpeg = image.jpegData(compressionQuality: 0.7), (try? jpeg.write(to: url)) != nil else { return false }
        protect(url)
        return true
    }

    private func writeThumbnail(from source: CGImageSource, to url: URL) -> Bool {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: limits.thumbnailPixels,
        ]
        guard
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return false }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return false }
        protect(url)
        return true
    }

    // Until-first-unlock, like the log itself, because a Shortcuts automation can run while the phone is locked.
    private func protect(_ url: URL) {
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
    }

    // ===================================
    // REMOVE
    // ===================================

    func remove(entryIDs: Set<UUID>) {
        for id in entryIDs {
            if let folder = folder(for: id) {
                try? FileManager.default.removeItem(at: folder)
            }
        }
    }

    func removeAll() {
        guard let root else { return }
        try? FileManager.default.removeItem(at: root)
    }

    // Drops the oldest lines' files until everything fits the total limit again. The line stays in the log, and its card shows that the file was removed.
    func prune(keeping current: UUID?) {
        guard let root else { return }
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return }

        var items = folders.map { (url: $0, created: created($0), size: Self.size(of: $0)) }
        var total = items.reduce(0) { $0 + $1.size }
        guard total > limits.total else { return }

        items.sort { $0.created < $1.created }
        for item in items where item.url.lastPathComponent != current?.uuidString {
            guard total > limits.total else { break }
            try? manager.removeItem(at: item.url)
            total -= item.size
        }
    }

    // Removes folders whose line is no longer in the log, such as after the log trimmed its oldest half. Anything newer than a minute is left alone, since its line may be about to be written.
    func sweep(keeping ids: Set<UUID>) {
        guard let root else { return }
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return }

        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent), !ids.contains(id) else { continue }
            guard Date().timeIntervalSince(created(folder)) > Self.orphanGrace else { continue }
            try? manager.removeItem(at: folder)
        }
    }

    // ===================================
    // HELPERS
    // ===================================

    private func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
    }

    private static func size(of folder: URL) -> Int {
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total = 0
        for case let url as URL in files {
            total += (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        }
        return total
    }
}
