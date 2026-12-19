// ===================================
// Log Card View
// v0.0.6 BUILD 2026-12-19 06:45
// One line of the Shortcut Log: a header with the level, the gap and the time, and the message in its own card, under the line's title if it has one, folded to a few lines until you ask for the rest, with its attached files and images under the message (a thumbnail for an image, an icon, name and size for anything else) and a collapsible Device Details section when the line carries them. Tapping a kept attachment opens it in Quick Look, which has the share button.
// dev by @dastefster 🍒🔨
// ===================================

import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// ===================================
// SHARE TEXT
// ===================================

extension IntentLogEntry {
    // What Share sends: when and at what level, then the message. Copy sends the message alone, since that's usually what gets pasted.
    var shareText: String {
        let when = date.formatted(.dateTime.month(.abbreviated).day().hour().minute().second())
        var text = "\(when) · \(logLevel.title)"
        if let title, !title.isEmpty { text += "\n\(title)" }
        text += "\n\(message)"
        if let attachments, !attachments.isEmpty {
            text += "\n\nAttachments\n" + attachments.map { "\($0.name) (\(LogAttachmentView.sizeText($0.byteCount)))" }.joined(separator: "\n")
        }
        if let deviceDetails, !deviceDetails.isEmpty {
            text += "\n\nDevice Details\n" + deviceDetails.map { "\($0.label): \($0.value)" }.joined(separator: "\n")
        }
        return text
    }
}

// ===================================
// LEVEL COLOR
// ===================================

extension LogLevel {
    // Display only, so it can change freely.
    var tint: Color {
        switch self {
        case .info: .blue
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

// ===================================
// CARD
// ===================================

// The header sits on the page and the message gets its own card, so a long message reads as a block of its own.
struct LogCard: View {
    let entry: IntentLogEntry
    // How long after the line before it this one was written. Nil for the first line of a run.
    let gap: TimeInterval?

    // Messages longer than this fold up, so one big dump doesn't push the rest of the run off the screen.
    private static let foldedLines = 6

    @State private var expanded = false
    @State private var lineCount = 0
    @State private var showingDetails = false

    private var isFoldable: Bool {
        lineCount > Self.foldedLines
    }

    var body: some View {
        let level = entry.logLevel

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: level.symbolName)
                    .foregroundStyle(level.tint)
                Text(level.title)
                    .fontWeight(.semibold)
                    .foregroundStyle(level.tint)
                Spacer(minLength: 8)
                Group {
                    if let gap {
                        Text("+\(gap.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                    Text(entry.date.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3))))
                }
                .foregroundStyle(.secondary)
            }
            .font(.caption.monospacedDigit())

            VStack(alignment: .leading, spacing: 10) {
                if let title = entry.title, !title.isEmpty {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                LogMessageText(
                    text: entry.message,
                    lineLimit: expanded ? nil : Self.foldedLines,
                    lineCount: $lineCount
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                if isFoldable {
                    // Borderless, or the whole list row would take the tap.
                    Button {
                        expanded.toggle()
                    } label: {
                        Text(expanded ? "Show less" : "Show all \(lineCount) lines")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                }

                if let attachments = entry.attachments, !attachments.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(attachments.enumerated()), id: \.offset) { _, attachment in
                            LogAttachmentView(attachment: attachment, entryID: entry.id)
                        }
                    }
                }

                if let details = entry.deviceDetails, !details.isEmpty {
                    // Not a DisclosureGroup: inside a list row that toggles on a tap anywhere in the row, so tapping an attachment or the title opened it too. This only opens from its own button.
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showingDetails.toggle() }
                        } label: {
                            HStack {
                                Text("Device Details")
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .rotationEffect(.degrees(showingDetails ? 90 : 0))
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityValue(showingDetails ? "Expanded" : "Collapsed")

                        if showingDetails {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(details, id: \.label) { detail in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(detail.label)
                                            .foregroundStyle(Color.secondary)
                                        Spacer(minLength: 8)
                                        Text(detail.value)
                                            .multilineTextAlignment(.trailing)
                                    }
                                    .font(.caption.monospacedDigit())
                                }
                            }
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

// ===================================
// ATTACHMENT
// ===================================

// One attached file under a message: a thumbnail for an image, then an icon, the file's name and what became of it.
struct LogAttachmentView: View {
    let attachment: LogAttachment
    let entryID: UUID

    @State private var thumbnail: UIImage?
    // Worked out once the card appears, because it asks the file system.
    @State private var isStored = true
    // Set to open Quick Look, which has its own share button.
    @State private var previewURL: URL?

    static func sizeText(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    // Three states: kept, kept but since removed to make room, or never kept because it was too big.
    private var detail: String {
        let size = Self.sizeText(attachment.byteCount)
        if !attachment.stored { return "\(size) · Not stored, too big to keep" }
        if !isStored { return "\(size) · Removed to save space" }
        return size
    }

    private var symbol: String {
        guard let type = attachment.type else { return "doc" }
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "film" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .pdf) { return "doc.richtext" }
        if type.conforms(to: .archive) { return "doc.zipper" }
        if type.conforms(to: .text) { return "doc.text" }
        return "doc"
    }

    // A kept file opens on a tap. One that was never kept, or has been removed since, has nothing to open.
    private var canOpen: Bool {
        attachment.stored && isStored
    }

    var body: some View {
        Group {
            if canOpen {
                // Borderless, or the whole list row would take the tap.
                Button {
                    previewURL = LogMedia.shared.previewCopy(of: attachment, entryID: entryID)
                } label: {
                    content
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Opens a preview with a share button")
            } else {
                content
            }
        }
        .quickLookPreview($previewURL)
        .task {
            let media = LogMedia.shared
            isStored = media.fileURL(for: attachment, entryID: entryID) != nil
            if let url = media.thumbnailURL(for: attachment, entryID: entryID) {
                thumbnail = UIImage(contentsOfFile: url.path)
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityLabel("Image \(attachment.name)")
            }

            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(Color.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(attachment.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
