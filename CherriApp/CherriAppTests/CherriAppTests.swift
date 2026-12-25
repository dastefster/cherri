//
//  CherriAppTests.swift
//  CherriAppTests
//
//  Created by Stefan Hottel on 10/15/26.
//

import AppIntents
import Cherri
import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import CherriApp

struct CherriAppTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
    }

    // ===================================
    // GLYPH PREVIEWS
    // ===================================

    // The SF Symbol names in GlyphPreviews were checked on a Mac; this runs the same check on the iOS runtime the app ships on, so a name that doesn't exist here fails the build instead of showing a blank tile.
    @Test func glyphPreviewSymbolsExistOnIOS() {
        var missing: [String] = []

        for (glyph, preview) in GlyphPreviews.overrides {
            if case .symbol(let name) = preview, UIImage(systemName: name) == nil {
                missing.append("\(glyph) -> \(name)")
            }
        }

        for glyph in ShortcutGlyphs.all {
            if let name = glyph.symbol, UIImage(systemName: name) == nil {
                missing.append("\(glyph.name) -> \(name) (catalog)")
            }
        }

        #expect(missing.isEmpty, "Missing SF Symbols: \(missing.sorted())")
    }

    @Test func glyphPreviewKeysAreRealGlyphs() {
        let names = Set(ShortcutGlyphs.all.map(\.name))
        let unknown = GlyphPreviews.overrides.keys.filter { !names.contains($0) }

        #expect(unknown.isEmpty, "Overrides for glyphs that don't exist: \(unknown.sorted())")
    }

    // Every number in the generated index must have an image in GlyphArt.xcassets, so deleting or renaming an asset fails the build instead of showing a blank tile.
    @Test func glyphArtIndexMatchesAssets() {
        let bundle = Bundle(for: PremiumStore.self)
        let missing = GlyphArt.numbers.filter { UIImage(named: GlyphArt.assetName(for: $0), in: bundle, compatibleWith: nil) == nil }

        #expect(missing.isEmpty, "Indexed glyphs with no image: \(missing.sorted())")
    }

    // ===================================
    // UNSUPPORTED ACTION NOTICE
    // ===================================

    private static let sampleCatalog = ThirdPartyActionCatalog(actions: [
        "com.sindresorhus.Actions.CounterIntent": ThirdPartyAction(app: "Actions", title: "Counter", hasEntity: false, bundleID: "com.sindresorhus.Actions"),
        "io.tailscale.ipn.macsys.PingAppIntent": ThirdPartyAction(app: "Tailscale", title: "Ping Device", hasEntity: true, bundleID: "io.tailscale.ipn.macsys"),
    ])

    @Test func noticeForActionsAppOffersButtonAndRestartTip() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Count", identifiers: ["com.sindresorhus.Actions.CounterIntent"], catalog: Self.sampleCatalog)
        #expect(notice.offersOpenActions)
        #expect(notice.message.contains("Actions app"))
        #expect(notice.message.contains("restart your device"))
        #expect(notice.message.contains("• Counter"))
        #expect(!notice.message.contains("choose it again"))
    }

    @Test func noticeForOtherAppHidesButtonAndTipsEntity() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Ping", identifiers: ["io.tailscale.ipn.macsys.PingAppIntent"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("Tailscale"))
        #expect(notice.message.contains("choose it again"))
    }

    @Test func noticeForMixedAppsHidesButton() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Both", identifiers: ["com.sindresorhus.Actions.CounterIntent", "io.tailscale.ipn.macsys.PingAppIntent"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("other apps"))
    }

    @Test func noticeForUnknownKeepsIdentifierAndMakesNoAppClaim() {
        let notice = UnsupportedActionNotice.make(shortcutName: "Mystery", identifiers: ["is.workflow.actions.somethingnew"], catalog: Self.sampleCatalog)
        #expect(!notice.offersOpenActions)
        #expect(notice.message.contains("is.workflow.actions.somethingnew"))
        #expect(!notice.message.contains("Actions app"))
        #expect(!notice.message.contains("kept as written"))
    }

    @Test func noticeCapsLongLists() {
        let identifiers = (1...10).map { "unknown.app.Action\($0)" }
        let notice = UnsupportedActionNotice.make(shortcutName: "Long", identifiers: identifiers, catalog: Self.sampleCatalog)
        #expect(notice.message.contains("…and 4 more"))
        #expect(!notice.message.contains("Action7"))
    }

    @Test func bundledCatalogLoadsAndKnowsCounter() {
        let catalog = ThirdPartyActionCatalog.bundled
        let entry = catalog.action(for: "com.sindresorhus.Actions.CounterIntent")
        #expect(entry?.app == "Actions")
        #expect(entry?.bundleID == UnsupportedActionNotice.actionsAppBundleID)
        // All 718 rows should be readable, not just most of them.
        #expect(catalog.actions.count == 718)
    }

    // The Actions app keeps 141 of its intents in an extension, but a phone's shortcut names them with the APP's id. Filed under the extension's id, these were all treated as unknown.
    @Test func extensionIntentsAreKnownByTheAppsId() {
        let catalog = ThirdPartyActionCatalog.bundled
        let entry = catalog.action(for: "com.sindresorhus.Actions.IsBluetoothOnIntent")
        #expect(entry?.bundleID == UnsupportedActionNotice.actionsAppBundleID)
        #expect(catalog.action(for: "com.sindresorhus.Actions.Intents-Extension.IsBluetoothOnIntent") == nil)

        let notice = UnsupportedActionNotice.make(
            shortcutName: "Bluetooth",
            identifiers: ["com.sindresorhus.Actions.IsBluetoothOnIntent", "com.sindresorhus.Actions.DateToUnixTimeIntent"],
            catalog: catalog
        )
        #expect(notice.offersOpenActions)
        #expect(!notice.message.contains("com.sindresorhus.Actions.IsBluetoothOnIntent"))
    }

    @Test func catalogKeepsGoodRowsWhenOneRowIsBroken() {
        let json = #"{"a.Good":["App","Good",0,"a"],"a.Bad":["App",null,0,"a"]}"#
        let catalog = ThirdPartyActionCatalog.decode(Data(json.utf8))
        #expect(catalog.action(for: "a.Good")?.title == "Good")
        #expect(catalog.action(for: "a.Bad") == nil)
    }

    // ===================================
    // LOG IF CONDITIONS
    // ===================================

    @Test func logConditionsCompareText() {
        // Text conditions are exact unless case sensitivity is turned off.
        #expect(LogCondition.isEqual.matches(input: "Hello", comparison: "Hello", caseSensitive: true))
        #expect(!LogCondition.isEqual.matches(input: "Hello", comparison: "hello", caseSensitive: true))
        #expect(LogCondition.isEqual.matches(input: "Hello", comparison: "hello", caseSensitive: false))
        #expect(LogCondition.isNot.matches(input: "Hello", comparison: "hello", caseSensitive: true))
        #expect(!LogCondition.isNot.matches(input: "Hello", comparison: "hello", caseSensitive: false))

        #expect(LogCondition.contains.matches(input: "low battery now", comparison: "battery", caseSensitive: true))
        #expect(!LogCondition.contains.matches(input: "low Battery now", comparison: "battery", caseSensitive: true))
        #expect(LogCondition.contains.matches(input: "low Battery now", comparison: "battery", caseSensitive: false))
        #expect(LogCondition.doesNotContain.matches(input: "all good", comparison: "error", caseSensitive: true))
        #expect(!LogCondition.doesNotContain.matches(input: "an Error", comparison: "error", caseSensitive: false))

        #expect(LogCondition.beginsWith.matches(input: "Error: nope", comparison: "Error", caseSensitive: true))
        #expect(!LogCondition.beginsWith.matches(input: "An Error", comparison: "Error", caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "file.json", comparison: ".json", caseSensitive: true))
        #expect(!LogCondition.endsWith.matches(input: "file.json.bak", comparison: ".json", caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "FILE.JSON", comparison: ".json", caseSensitive: false))
    }

    @Test func logConditionsHandleEmptyAndMissingValues() {
        // Missing input reads as empty text.
        #expect(LogCondition.doesNotHaveAnyValue.matches(input: nil, comparison: nil, caseSensitive: true))
        #expect(LogCondition.doesNotHaveAnyValue.matches(input: "", comparison: nil, caseSensitive: true))
        #expect(!LogCondition.hasAnyValue.matches(input: nil, comparison: nil, caseSensitive: true))
        #expect(LogCondition.hasAnyValue.matches(input: "0", comparison: nil, caseSensitive: true))
        #expect(LogCondition.isNot.matches(input: nil, comparison: "x", caseSensitive: true))
        #expect(LogCondition.doesNotContain.matches(input: nil, comparison: "x", caseSensitive: true))

        // An empty comparison value behaves like an empty string in code.
        #expect(LogCondition.contains.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(LogCondition.beginsWith.matches(input: "abc", comparison: nil, caseSensitive: true))
        #expect(LogCondition.endsWith.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(!LogCondition.doesNotContain.matches(input: "abc", comparison: "", caseSensitive: true))
        #expect(LogCondition.isEqual.matches(input: nil, comparison: "", caseSensitive: true))
    }

    // ===================================
    // LOG MEDIA
    // ===================================

    // A store on its own temporary folder with tiny limits, so a test never touches the real log or needs a big file.
    private func makeMedia(perFile: Int = 1_000, total: Int = 3_000) -> (LogMedia, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("logmedia-\(UUID().uuidString)", isDirectory: true)
        return (LogMedia(root: root, limits: .init(perFile: perFile, total: total, thumbnailPixels: 64)), root)
    }

    private func textFile(_ name: String, bytes: Int) -> IntentFile {
        IntentFile(data: Data(repeating: 0x61, count: bytes), filename: name, type: .plainText)
    }

    private func pngFile(_ name: String, width: Int, height: Int) -> IntentFile {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }())
        let data = renderer.pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return IntentFile(data: data, filename: name, type: .png)
    }

    @Test func logMediaKeepsSmallFilesAndNamesThemByPosition() throws {
        let (media, root) = makeMedia()
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let result = media.store([textFile("Notes & ideas?.txt", bytes: 200)], entryID: id)

        #expect(result.count == 1)
        #expect(result[0].stored)
        #expect(result[0].name == "Notes & ideas?.txt")
        #expect(result[0].byteCount == 200)
        #expect(result[0].fileName == "0.txt")
        let url = try #require(media.fileURL(for: result[0], entryID: id))
        #expect(try Data(contentsOf: url).count == 200)
    }

    @Test func logMediaRecordsButDoesNotKeepAFileOverTheLimit() {
        let (media, root) = makeMedia()
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let result = media.store([textFile("big.bin", bytes: 5_000)], entryID: id)

        #expect(result.count == 1)
        #expect(!result[0].stored)
        #expect(result[0].fileName == nil)
        #expect(result[0].byteCount == 5_000)
        #expect(media.fileURL(for: result[0], entryID: id) == nil)
    }

    @Test func logMediaMakesAThumbnailAndKeepsOneEvenWhenTheImageIsTooBig() throws {
        let (media, root) = makeMedia(perFile: 600, total: 100_000)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()
        let image = pngFile("wide.png", width: 640, height: 320)

        let result = media.store([image], entryID: id)

        #expect(result.count == 1)
        // The file is far bigger than the limit, but its thumbnail is kept so the card can still show it.
        #expect(!result[0].stored)
        let thumbnailURL = try #require(media.thumbnailURL(for: result[0], entryID: id))
        let thumbnail = try #require(UIImage(contentsOfFile: thumbnailURL.path))
        #expect(max(thumbnail.size.width, thumbnail.size.height) <= 64)
        #expect(thumbnail.size.width > thumbnail.size.height)
    }

    @Test func logMediaStopsOneLineFromUsingMoreThanTheTotal() {
        let (media, root) = makeMedia(perFile: 1_000, total: 2_500)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let result = media.store([
            textFile("a.txt", bytes: 900),
            textFile("b.txt", bytes: 900),
            textFile("c.txt", bytes: 900),
        ], entryID: id)

        #expect(result.map(\.stored) == [true, true, false])
    }

    @Test func logMediaDropsTheOldestLinesFilesFirstWhenTheTotalIsPassed() throws {
        let (media, root) = makeMedia(perFile: 1_000, total: 2_500)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = UUID(), second = UUID(), third = UUID()

        let a = media.store([textFile("a.txt", bytes: 900)], entryID: first)
        // Folders are ordered by creation time, so give each one a distinct, increasing date.
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -30)], ofItemAtPath: try #require(media.folder(for: first)).path)
        let b = media.store([textFile("b.txt", bytes: 900)], entryID: second)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -20)], ofItemAtPath: try #require(media.folder(for: second)).path)
        let c = media.store([textFile("c.txt", bytes: 900)], entryID: third)

        // 2,700 bytes in total passed the 2,500 limit, so only the oldest line lost its file.
        #expect(media.fileURL(for: a[0], entryID: first) == nil)
        #expect(media.fileURL(for: b[0], entryID: second) != nil)
        #expect(media.fileURL(for: c[0], entryID: third) != nil)
    }

    @Test func logMediaRemovesAndSweepsFolders() throws {
        let (media, root) = makeMedia()
        defer { try? FileManager.default.removeItem(at: root) }
        let kept = UUID(), removed = UUID(), orphan = UUID(), fresh = UUID()
        for id in [kept, removed, orphan, fresh] {
            _ = media.store([textFile("x.txt", bytes: 10)], entryID: id)
        }

        media.remove(entryIDs: [removed])
        #expect(!FileManager.default.fileExists(atPath: try #require(media.folder(for: removed)).path))

        // A folder whose line isn't in the log goes, unless it is young enough that its line may still be on its way.
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: try #require(media.folder(for: orphan)).path)
        media.sweep(keeping: [kept])
        #expect(FileManager.default.fileExists(atPath: try #require(media.folder(for: kept)).path))
        #expect(!FileManager.default.fileExists(atPath: try #require(media.folder(for: orphan)).path))
        #expect(FileManager.default.fileExists(atPath: try #require(media.folder(for: fresh)).path))

        media.removeAll()
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test func logMediaGivesAFileWithoutAnExtensionOneFromItsType() throws {
        let (media, root) = makeMedia()
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let result = media.store([textFile("include code = true", bytes: 20)], entryID: id)

        // Quick Look decides how to show a file from its extension, so a plain text file needs one.
        #expect(result[0].fileName == "0.txt")
        let copy = try #require(media.previewCopy(of: result[0], entryID: id))
        #expect(copy.lastPathComponent == "include code = true.txt")
        #expect(try Data(contentsOf: copy).count == 20)
    }

    @Test func logMediaPreviewNamesAreSafeAndKeepTheOriginalExtension() {
        func attachment(_ name: String) -> LogAttachment {
            LogAttachment(name: name, typeIdentifier: nil, byteCount: 1, stored: true, fileName: "0", thumbnailName: nil)
        }
        #expect(LogMedia.displayFileName(for: attachment("report.pdf")) == "report.pdf")
        #expect(LogMedia.displayFileName(for: attachment("a/b: c.png")) == "a_b_ c.png")
        #expect(LogMedia.displayFileName(for: attachment("   ")) == "File")
    }

    private func pdfFile(_ name: String, type: UTType = .data) -> IntentFile {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            UIColor.black.setFill()
            context.fill(CGRect(x: 50, y: 50, width: 200, height: 100))
        }
        return IntentFile(data: data, filename: name, type: type)
    }

    @Test func logMediaRecognisesAPDFWhateverItIsCalled() throws {
        let (media, root) = makeMedia(perFile: 100_000, total: 300_000)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        // The name and type Shortcuts gave a real one: nothing that says PDF.
        let result = media.store([pdfFile("aut.2019.0059")], entryID: id)

        #expect(result[0].stored)
        #expect(result[0].fileName == "0.pdf")
        #expect(result[0].type?.conforms(to: .pdf) == true)

        let copy = try #require(media.previewCopy(of: result[0], entryID: id))
        #expect(copy.lastPathComponent == "aut.2019.0059.pdf")
    }

    @Test func logMediaGivesAPDFAThumbnailOfItsFirstPage() throws {
        let (media, root) = makeMedia(perFile: 100_000, total: 300_000)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let result = media.store([pdfFile("Report.pdf", type: .pdf)], entryID: id)

        #expect(result[0].thumbnailName != nil)
        let thumbnail = try #require(media.thumbnailURL(for: result[0], entryID: id))
        let image = try #require(UIImage(contentsOfFile: thumbnail.path))
        #expect(max(image.size.width, image.size.height) <= 64)
    }

    @Test func logMediaKeepsAnExtensionThatAlreadyFits() {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        #expect(LogMedia.resolvedType(name: "a.jpeg", declared: .jpeg, header: nil) == .jpeg)
        #expect(LogMedia.extensionToAdd(own: "jpeg", resolved: .jpeg) == nil)
        #expect(LogMedia.extensionToAdd(own: "txt", resolved: .plainText) == nil)
        #expect(LogMedia.extensionToAdd(own: "0059", resolved: .pdf) == "pdf")
        #expect(LogMedia.extensionToAdd(own: "", resolved: .plainText) == "txt")
        #expect(LogMedia.sniffedType(png) == .png)
        #expect(LogMedia.sniffedType(Data([1, 2, 3, 4])) == nil)
    }

    // Shortcuts hands over a file on disk, not bytes in memory, so this is the shape a real PDF arrives in.
    @Test func logMediaThumbnailsAPDFThatArrivesAsAFileOnDisk() throws {
        let (media, root) = makeMedia(perFile: 100_000, total: 300_000)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        let pdf = pdfFile("x")
        let incoming = FileManager.default.temporaryDirectory.appendingPathComponent("incoming-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: incoming) }
        let url = incoming.appendingPathComponent("Paper_and_Infographic")
        try pdf.data.write(to: url)

        let result = media.store([IntentFile(fileURL: url, filename: "Paper_and_Infographic", type: .pdf)], entryID: id)

        #expect(result[0].stored)
        #expect(result[0].fileName == "0.pdf")
        #expect(result[0].thumbnailName != nil)
        #expect(media.thumbnailURL(for: result[0], entryID: id) != nil)
    }

    @Test func logMediaThumbnailsAPDFWithAGenericTypeAndNoExtension() throws {
        let (media, root) = makeMedia(perFile: 100_000, total: 300_000)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()

        // Shortcuts hands over a file on disk, not its bytes, and this one has no extension and only a generic type.
        let onDisk = FileManager.default.temporaryDirectory.appendingPathComponent("handed-\(UUID().uuidString)")
        try pdfFile("x").data.write(to: onDisk)
        defer { try? FileManager.default.removeItem(at: onDisk) }
        let file = IntentFile(fileURL: onDisk, filename: "Erikson_Paper_and_Infographic_Hottel_PSY2314", type: .data)

        let result = media.store([file], entryID: id)

        #expect(result[0].stored)
        #expect(result[0].fileName == "0.pdf")
        #expect(result[0].thumbnailName != nil)
    }

    // ===================================
    // LOG EXPORT
    // ===================================

    private var utc: TimeZone { TimeZone(identifier: "UTC")! }

    // A fixed moment, so the expected text never depends on when the test runs.
    private func exportDate() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 7, minute: 19, second: 46, nanosecond: 750_000_000))!
    }

    private func exportEntries() -> [IntentLogEntry] {
        [
            IntentLogEntry(
                id: UUID(), date: exportDate(), kind: "step", message: "match", level: "error", title: "Upload",
                deviceDetails: [DeviceDetail(label: "iOS", value: "27.2.1"), DeviceDetail(label: "Battery", value: "20%")],
                attachments: [
                    LogAttachment(name: "IMG_8266.jpeg", typeIdentifier: UTType.jpeg.identifier, byteCount: 61_000, stored: true, fileName: "0.jpeg", thumbnailName: nil),
                    LogAttachment(name: "clip.mp4", typeIdentifier: UTType.mpeg4Movie.identifier, byteCount: 63_000_000, stored: false, fileName: nil, thumbnailName: nil),
                ]
            ),
            IntentLogEntry(id: UUID(), date: exportDate().addingTimeInterval(2), kind: "step", message: "two\nlines", level: nil, title: nil, deviceDetails: nil, attachments: nil),
        ]
    }

    @Test func logExportTextListsEveryPartOfALine() {
        let text = LogExporter.text(exportEntries(), exportedAt: exportDate(), timeZone: utc)

        #expect(text.hasPrefix("Shortcut Log\nExported 2026-12-19 07:19:46.750\nTimes are \(utc.identifier) (UTC+00:00)\n2 lines\n"))
        #expect(text.contains("2026-12-19 07:19:46.750 · Error\nUpload\nmatch\n"))
        // Name, type and size on one line, and a note on the one that wasn't kept.
        let jpegType = UTType.jpeg.localizedDescription ?? ""
        #expect(text.contains("\nAttachments\nIMG_8266.jpeg · \(jpegType) · \(ByteCountFormatter.string(fromByteCount: 61_000, countStyle: .file))\n"))
        #expect(text.contains("clip.mp4 · ") && text.contains(" · not kept\n"))
        #expect(text.contains("\nDevice Details\niOS: 27.2.1\nBattery: 20%\n"))
        // A line without a level reads as info, and a multi-line message stays as it was.
        #expect(text.contains("2026-12-19 07:19:48.750 · Info\ntwo\nlines\n"))
    }

    @Test func logExportJSONHasEveryFieldAndLeavesOutWhatIsMissing() throws {
        let data = try LogExporter.json(exportEntries(), exportedAt: exportDate(), timeZone: utc)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(root["count"] as? Int == 2)
        #expect(root["timeZone"] as? String == utc.identifier)
        #expect(root["exportedAt"] as? String == "2026-12-19T07:19:46.750Z")

        let entries = try #require(root["entries"] as? [[String: Any]])
        #expect(entries[0]["level"] as? String == "error")
        #expect(entries[0]["title"] as? String == "Upload")
        #expect(entries[0]["date"] as? String == "2026-12-19T07:19:46.750Z")
        #expect((entries[0]["deviceDetails"] as? [[String: String]])?.first?["label"] == "iOS")

        let attachments = try #require(entries[0]["attachments"] as? [[String: Any]])
        #expect(attachments[0]["name"] as? String == "IMG_8266.jpeg")
        #expect(attachments[0]["type"] as? String == UTType.jpeg.identifier)
        #expect(attachments[0]["bytes"] as? Int == 61_000)
        #expect(attachments[0]["kept"] as? Bool == true)
        #expect(attachments[1]["kept"] as? Bool == false)

        #expect(entries[1]["level"] as? String == "info")
        #expect(entries[1]["title"] == nil)
        #expect(entries[1]["attachments"] == nil)
        #expect(entries[1]["deviceDetails"] == nil)
    }

    @Test func logExportWritesAFileNamedForTheMoment() throws {
        let date = exportDate()
        #expect(LogExporter.fileName(.text, at: date, timeZone: utc) == "Shortcut Log 2026-12-19 0719.txt")
        #expect(LogExporter.fileName(.json, at: date, timeZone: utc) == "Shortcut Log 2026-12-19 0719.json")

        let url = try LogExporter.write(exportEntries(), as: .text, at: date)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(url.pathExtension == "txt")
        #expect(try String(contentsOf: url, encoding: .utf8).contains("match"))

        let jsonURL = try LogExporter.write(exportEntries(), as: .json, at: date)
        defer { try? FileManager.default.removeItem(at: jsonURL.deletingLastPathComponent()) }
        #expect(jsonURL.pathExtension == "json")
        #expect(jsonURL != url)
    }
}

// ===================================
// EMPTY SHORTCUT CHECK
// ===================================

struct EmptyShortcutCheckTests {

    @Test func countsActionsInACompiledPlist() {
        let none = Data("<plist><dict><key>WFWorkflowActions</key><array></array></dict></plist>".utf8)
        let two = Data("<array><dict><key>WFWorkflowActionIdentifier</key><string>a</string></dict><dict><key>WFWorkflowActionIdentifier</key><string>b</string></dict></array>".utf8)
        #expect(EmptyShortcutCheck.actionCount(inPlist: none) == 0)
        #expect(EmptyShortcutCheck.actionCount(inPlist: two) == 2)
    }

    // The exact output a tester got when the request needed actions Cherri doesn't have.
    @Test func readsTheMissingNotesTheModelWrote() {
        let code = "// MISSING: there is no action to search or find calendar events\n// MISSING: there is no action to create a note in the Craft app"
        #expect(EmptyShortcutCheck.missingNotes(in: code) == [
            "there is no action to search or find calendar events",
            "there is no action to create a note in the Craft app",
        ])
        let message = EmptyShortcutCheck.message(for: code)
        #expect(message.contains("find calendar events"))
        #expect(message.contains("Craft"))
    }

    @Test func countsAutomationTriggersInACompiledPlist() {
        let none = Data("<array></array>".utf8)
        let two = Data("<key>WFTriggerIdentifier</key><string>a</string><key>WFTriggerIdentifier</key><string>b</string>".utf8)
        #expect(EmptyShortcutCheck.triggerCount(inPlist: none) == 0)
        #expect(EmptyShortcutCheck.triggerCount(inPlist: two) == 2)
    }

    @Test func plainCommentsAreNotMissingNotes() {
        #expect(EmptyShortcutCheck.missingNotes(in: "// just a note\nalert(\"hi\")").isEmpty)
        #expect(EmptyShortcutCheck.message(for: "// just a note").contains("no actions"))
    }

    @Test func aLoneTriggerSaysToAddAnAction() {
        #expect(EmptyShortcutCheck.message(for: "#trigger charging both\n").contains("at least one action"))
    }
}

// ===================================
// DIAGNOSTIC LOG DETAIL
// ===================================

struct DiagnosticLogDetailTests {

    private func entry(_ message: String, detail: String? = nil) -> DiagnosticEntry {
        DiagnosticEntry(id: UUID(), date: Date(timeIntervalSince1970: 1_000), category: "intent", message: message, level: "info", detail: detail)
    }

    @Test func aLineWithCodeKeepsItAsDetail() throws {
        let original = entry("started (2 lines)", detail: "alert(\"hi\")\nalert(\"there\")")
        let back = try JSONDecoder().decode(DiagnosticEntry.self, from: JSONEncoder().encode(original))
        #expect(back.detail == "alert(\"hi\")\nalert(\"there\")")
    }

    // The log file already on a phone has no detail key on any line.
    @Test func linesWrittenBeforeDetailExistedStillRead() throws {
        let old = #"{"id":"5F1C2B3A-0000-4000-8000-000000000001","date":1000000,"category":"compile","message":"Started (8 lines)","level":"info"}"#
        let decoded = try JSONDecoder().decode(DiagnosticEntry.self, from: Data(old.utf8))
        #expect(decoded.detail == nil)
        #expect(decoded.message == "Started (8 lines)")
    }

    @Test func textLeavesCodeOutUnlessAsked() {
        let line = entry("Make Shortcut: started (2 lines)", detail: "alert(\"hi\")\nalert(\"there\")")
        let plain = DiagnosticLog.text(of: [line])
        #expect(plain.contains("started (2 lines)"))
        #expect(!plain.contains("alert(\"hi\")"))
        let withCode = DiagnosticLog.text(of: [line], includeDetail: true)
        #expect(withCode.contains("    Code:\n    alert(\"hi\")\n    alert(\"there\")"))
    }

    // The compiler's terminal colors showed up in the log as a stray "[0m".
    @Test func cleanStripsTerminalColorCodes() {
        let cleaned = DiagnosticLog.clean("Failed\n\n\u{1B}[0mAvailable triggers:\n- bluetooth\n[0m (1:17)")
        #expect(!cleaned.contains("[0m"))
        #expect(cleaned.contains("Available triggers:"))
    }

    @Test func codeKeepsItsOwnBracketTextButLosesRealEscapes() {
        #expect(DiagnosticLog.cleanDetail("@x = \"[0m\"").contains("[0m"))
        #expect(!DiagnosticLog.cleanDetail("\u{1B}[0mhello").contains("[0m"))
    }

    @Test func aDetailIsCappedAndShortcutLinksAreRedacted() {
        let cut = DiagnosticLog.cleanDetail(String(repeating: "a", count: 25_000))
        #expect(cut.count < 25_000)
        #expect(cut.contains("cut at 20000 characters"))
        let linked = DiagnosticLog.cleanDetail("url(\"https://www.icloud.com/shortcuts/abc123\")")
        #expect(linked.contains("<iCloud link>"))
        #expect(!linked.contains("abc123"))
    }

    @Test func importErrorAddressesLoseTheShortcutID() {
        let record = DiagnosticLog.cleanDetail("HTTP 500 fetching from https://www.icloud.com/shortcuts/api/records/abc123def.")
        #expect(!record.contains("abc123def"))
        let download = DiagnosticLog.cleanDetail("from https://cvws.icloud-content.com/B/secretpart?x=1 failed")
        #expect(!download.contains("secretpart"))
        #expect(download.hasSuffix(" failed"))
    }

    // Go thinks an iPhone is on UTC, so a typed date in a where filter once landed hours off.
    @Test func typedFilterDatesUseThePhonesTimeZone() throws {
        var error: NSError?
        let data = try #require(CherriCompile("#include 'actions/contacts'\nfindContacts() where \"Birthday\" > \"2026-12-01\"\n", "Shortcut", &error), "\(error?.localizedDescription ?? "")")

        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let actions = try #require(plist["WFWorkflowActions"] as? [[String: Any]])
        let filter = actions.compactMap { ($0["WFWorkflowActionParameters"] as? [String: Any])?["WFContentItemFilter"] as? [String: Any] }.first
        let rows = (filter?["Value"] as? [String: Any])?["WFActionParameterFilterTemplates"] as? [[String: Any]]
        let stored = (rows?.first?["Values"] as? [String: Any])?["Date"] as? Date

        let midnight = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 1))
        #expect(stored == midnight)

        let imported = CherriDecompile(data, "Shortcut", &error)
        #expect(imported.contains("> \"2026-12-01\""), "\(imported)")
    }

    @Test func headlineAndBodySplitForTheScreen() {
        let plain = entry("Compiled OK: 3723 bytes of Shortcut plist. (0.03 s)")
        #expect(plain.body == nil)
        #expect(plain.headline == plain.message)

        let code = entry("started (1 lines)", detail: "alert(\"hi\")")
        #expect(code.headline == "started (1 lines)")
        #expect(code.body == "alert(\"hi\")")

        let error = entry("Failed in 0.03 s: Error: Invalid trigger identifier 'carplay'\n\nAvailable triggers:\n- screenshot\n- battery")
        #expect(error.headline == "Failed in 0.03 s: Error: Invalid trigger identifier 'carplay'")
        #expect(error.body == "Available triggers:\n- screenshot\n- battery")

        let long = entry(String(repeating: "x", count: 500))
        #expect(long.headline.count < 200)
        #expect(long.body == long.message)
    }

    // The promise on the report sheet: code never goes unless Include my code is on.
    @MainActor @Test func aReportCarriesLoggedCodeOnlyWhenIncludeMyCodeIsOn() {
        let snapshot = ReportSnapshot(app: "1", compiler: "c", ios: "27", device: "d", signing: "s", log: "LOG-PLAIN", logWithCode: "LOG-WITH-CODE", logEntries: 1)
        let off = ReportBuilder.payload(snapshot: snapshot, error: nil, note: "", email: "", link: "", code: nil)
        #expect(off.log == "LOG-PLAIN")
        let on = ReportBuilder.payload(snapshot: snapshot, error: nil, note: "", email: "", link: "", code: "alert(1)")
        #expect(on.log == "LOG-WITH-CODE")
    }
}

// ===================================
// AI ANSWERS
// ===================================

struct AIAnswerTests {
    private func compile(_ code: String) -> String? {
        var error: NSError?
        return CherriCompile(code, "Example", &error).map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func unwrapsAFencedAnswer() {
        let code = "const n = 1\nshow(\"{n}\")"
        #expect(AIAnswer.unfenced("```cherri\n\(code)\n```") == code)
        #expect(AIAnswer.unfenced("\n```\n\(code)\n```\n\nThis shortcut shows a number.") == code)
        #expect(AIAnswer.unfenced("```\n\(code)") == code)
        #expect(AIAnswer.unfenced(code) == code)
        let text = "show(\"```\")\n```"
        #expect(AIAnswer.unfenced(text) == text)
    }

    @Test func readsNotesOnTheirOwnLineAndAfterCode() {
        let code = "#trigger leave // TODO: pick the place in Shortcuts\n// MISSING: no action to order a pizza\nvibrate()\n// MISSING: no action to order a pizza\nshow(\"// TODO: not a note\")\n// just a comment"
        #expect(AIAnswer.notes(in: code) == .init(missing: ["no action to order a pizza"], toDo: ["pick the place in Shortcuts"]))
        #expect(AIAnswer.addingNotes(to: "// just a comment\nvibrate()") == nil)
    }

    // The quotes, braces, link and backslash are what could break the comment's own code.
    @Test func notesBecomeTheFirstActionAndCompile() throws {
        let sources = [
            "#define name Test\n#trigger leave\n// TODO: pick the place in Shortcuts\n// MISSING: can't open \"Bob's\" {app} at https://a.b/c \\\nvibrate()",
            "@l: array\n@l += \"a\"\nmenu \"Pick\" {\nitem \"A\":\n    // MISSING: no such action\n    vibrate()\n}",
            "function twice(number n): number {\n    const d = @n * 2\n    output(\"{d}\")\n}\n// TODO: check this\nconst x = twice(4)\nshow(\"{x}\")",
            "vibrate()\n// TODO: add Open App for Roblox in Shortcuts",
        ]
        for source in sources {
            let plain = try #require(compile(source), "\(source)")
            let noted = try #require(AIAnswer.addingNotes(to: source))
            let annotated = try #require(compile(noted), "\(noted)")
            #expect(EmptyShortcutCheck.actionCount(inPlist: Data(annotated.utf8)) == EmptyShortcutCheck.actionCount(inPlist: Data(plain.utf8)) + 1)
            #expect(EmptyShortcutCheck.triggerCount(inPlist: Data(annotated.utf8)) == EmptyShortcutCheck.triggerCount(inPlist: Data(plain.utf8)))
            let first = annotated.components(separatedBy: "<string>is.workflow.actions.").dropFirst().first
            #expect(source.hasPrefix("function") || first?.hasPrefix("comment") == true)
        }
        let noted = try #require(AIAnswer.addingNotes(to: sources[0]))
        let first = try #require(compile(noted))
        #expect(first.contains("Bob"))
        #expect(first.contains("{app}"))
        #expect(first.contains("https://a.b/c"))
    }
}
