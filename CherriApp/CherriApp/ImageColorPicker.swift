// ===================================
// Image Color Picker
// v0.0.2 BUILD 2027-01-01 03:16
// Picks a button and link color out of a picture, like a logo saved in Photos or Files: opens the picture, shows a magnifier that follows the finger, and hands back the exact color under it. Apple's own eyedropper only reads what's on the screen, and its button can't be given a menu.
// dev by @dastefster 🍒🔨
// ===================================

import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// ===================================
// PICTURE
// ===================================

// A picture with its colors laid out to be read one pixel at a time. What's shown and what's read are the same pixels, so the color under the magnifier is always the one that's picked.
nonisolated struct PickableImage: Identifiable, @unchecked Sendable {
    let id = UUID()
    let picture: CGImage
    private let pixels: [UInt8]

    var width: Int { picture.width }
    var height: Int { picture.height }

    // Large photos are brought down to this, which is still more than a phone screen can show.
    private static let longestSide = 2048

    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }

        // Turned the right way up, because a phone photo is often stored sideways with a note saying so.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.longestSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        self.init(image: image)
    }

    init?(image: CGImage) {
        let (width, height) = (image.width, image.height)
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        let picture = pixels.withUnsafeMutableBytes { bytes -> CGImage? in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }

            // See-through logos get a white page behind them.
            let page = CGRect(x: 0, y: 0, width: width, height: height)
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(page)
            context.draw(image, in: page)
            return context.makeImage()
        }
        guard let picture else { return nil }

        self.picture = picture
        self.pixels = pixels
    }

    // Nil outside the picture.
    func color(x: Int, y: Int) -> UInt32? {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return nil }

        let start = (y * width + x) * 4
        return UInt32(pixels[start]) << 16 | UInt32(pixels[start + 1]) << 8 | UInt32(pixels[start + 2])
    }
}

// ===================================
// SCREEN
// ===================================

struct ImageColorView: View {
    let image: PickableImage
    let onPick: (UInt32) -> Void

    @Environment(\.dismiss) private var dismiss
    // The pixel being looked at. Starts in the middle, where a logo usually is.
    @State private var x: Int
    @State private var y: Int

    private static let loupeSize: CGFloat = 126

    init(image: PickableImage, onPick: @escaping (UInt32) -> Void) {
        self.image = image
        self.onPick = onPick
        _x = State(initialValue: image.width / 2)
        _y = State(initialValue: image.height / 2)
    }

    private var hex: UInt32 { image.color(x: x, y: y) ?? 0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                picture
                bar
            }
            .navigationTitle("Pick a Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        // Dragging down on the picture moves the magnifier, and must never close the screen.
        .interactiveDismissDisabled()
    }

    // ===================================
    // PICTURE AND MAGNIFIER
    // ===================================

    private var picture: some View {
        GeometryReader { proxy in
            let frame = Self.fit(CGSize(width: image.width, height: image.height), in: proxy.size)
            let point = CGPoint(
                x: frame.minX + (CGFloat(x) + 0.5) / CGFloat(image.width) * frame.width,
                y: frame.minY + (CGFloat(y) + 0.5) / CGFloat(image.height) * frame.height
            )

            ZStack(alignment: .topLeading) {
                Color(.systemGroupedBackground)

                Image(decorative: image.picture, scale: 1)
                    .resizable()
                    // A tiny icon stays sharp instead of turning into a blur of in-between colors.
                    .interpolation(frame.width > CGFloat(image.width) ? .none : .high)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)

                // Marks the exact spot, since the magnifier sits off to the side of it.
                Circle()
                    .strokeBorder(.white, lineWidth: 2)
                    .overlay(Circle().strokeBorder(.black.opacity(0.5), lineWidth: 0.5))
                    .frame(width: 14, height: 14)
                    .position(point)

                loupe
                    .position(Self.loupeCenter(for: point, in: proxy.size))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        // A finger that slides off the edge keeps reading the edge.
                        x = Self.pixel(at: drag.location.x - frame.minX, of: frame.width, count: image.width)
                        y = Self.pixel(at: drag.location.y - frame.minY, of: frame.height, count: image.height)
                    }
            )
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel("Picture")
        .accessibilityValue(HexCode.text(hex))
        .accessibilityHint("Drag to move the magnifier")
    }

    // Nine pixels across, like Apple's, with the picked one boxed in the middle and its color around the edge.
    private var loupe: some View {
        let reach = 4

        return Canvas { context, size in
            let cell = size.width / CGFloat(reach * 2 + 1)

            for row in -reach...reach {
                for column in -reach...reach {
                    let square = CGRect(x: CGFloat(column + reach) * cell, y: CGFloat(row + reach) * cell, width: cell, height: cell)
                    let color = image.color(x: x + column, y: y + row).map { Color(uiColor: UIColor(hex: $0)) } ?? Color(.systemGray4)
                    // A hair larger, so no seams show between the squares.
                    context.fill(Path(square.insetBy(dx: -0.3, dy: -0.3)), with: .color(color))
                    context.stroke(Path(square), with: .color(.gray.opacity(0.35)), lineWidth: 0.5)
                }
            }

            let middle = CGRect(x: CGFloat(reach) * cell, y: CGFloat(reach) * cell, width: cell, height: cell)
            context.stroke(Path(middle.insetBy(dx: -1.5, dy: -1.5)), with: .color(.black.opacity(0.6)), lineWidth: 1)
            context.stroke(Path(middle), with: .color(.white), lineWidth: 2)
        }
        .frame(width: Self.loupeSize - 20, height: Self.loupeSize - 20)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
        .padding(8)
        .background(Circle().fill(Color(uiColor: UIColor(hex: hex))))
        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
        .allowsHitTesting(false)
    }

    // ===================================
    // BOTTOM BAR
    // ===================================

    private var bar: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(uiColor: UIColor(hex: hex)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(.systemGray3), lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)

            Text(HexCode.text(hex))
                .font(.title3.monospaced())
                .accessibilityIdentifier("picked color")

            Spacer(minLength: 0)

            Button {
                onPick(hex)
                dismiss()
            } label: {
                Text("Use Color")
                    .font(.headline)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
            }
            .accentButton()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.bar)
    }

    // ===================================
    // MATH
    // ===================================

    static func fit(_ picture: CGSize, in space: CGSize) -> CGRect {
        let scale = min(space.width / picture.width, space.height / picture.height)
        let size = CGSize(width: picture.width * scale, height: picture.height * scale)
        return CGRect(x: (space.width - size.width) / 2, y: (space.height - size.height) / 2, width: size.width, height: size.height)
    }

    static func pixel(at position: CGFloat, of length: CGFloat, count: Int) -> Int {
        guard length > 0 else { return 0 }
        return min(max(Int((position / length * CGFloat(count)).rounded(.down)), 0), count - 1)
    }

    // Above the finger so the hand doesn't cover it, or below when there's no room on top, and never cut off at the sides.
    static func loupeCenter(for point: CGPoint, in space: CGSize) -> CGPoint {
        let half = loupeSize / 2
        let gap = half + 30
        let y = point.y - gap - half >= 0 ? point.y - gap : point.y + gap
        return CGPoint(x: min(max(point.x, half), max(half, space.width - half)), y: y)
    }
}

// ===================================
// WHERE THE PICTURE COMES FROM
// ===================================

enum ImageColorSource {
    case photos
    case files
}

// Goes on the whole screen, not on the row that starts it: a sheet on a list section is copied onto every row, and then none of them open.
private struct ImageColorPicking: ViewModifier {
    @Binding var source: ImageColorSource?
    let onPick: (UInt32) -> Void

    @State private var photo: PhotosPickerItem?
    @State private var image: PickableImage?
    @State private var picked: UInt32?
    @State private var isOpening = false
    @State private var failed = false

    private func isShowing(_ wanted: ImageColorSource) -> Binding<Bool> {
        Binding(get: { source == wanted }, set: { if !$0, source == wanted { source = nil } })
    }

    func body(content: Content) -> some View {
        content
            // Apple's picker runs outside the app and hands over only the chosen photo, so there's no permission to ask for.
            .photosPicker(isPresented: isShowing(.photos), selection: $photo, matching: .images)
            .onChange(of: photo) { _, chosen in
                guard let chosen else { return }
                photo = nil
                open { try await chosen.loadTransferable(type: Data.self) }
            }
            .background {
                // Two pickers on one view get in each other's way, so this one has a view of its own.
                Color.clear
                    .fileImporter(isPresented: isShowing(.files), allowedContentTypes: [.image]) { result in
                        guard case .success(let url) = result else { return }
                        open {
                            let isGranted = url.startAccessingSecurityScopedResource()
                            defer { if isGranted { url.stopAccessingSecurityScopedResource() } }
                            return try Data(contentsOf: url)
                        }
                    }
            }
            .overlay {
                // A photo that's only in iCloud has to download first.
                if isOpening {
                    ProgressView("Opening…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            // The color is used once the sheet is gone. Recoloring the app underneath an open one left some rows in the old color.
            .sheet(item: $image, onDismiss: {
                guard let picked else { return }
                self.picked = nil
                onPick(picked)
            }) { image in
                ImageColorView(image: image) { picked = $0 }
            }
            .alert("Couldn't Open That Image", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try a photo, a screenshot or a PNG or JPEG file.")
            }
    }

    private func open(_ load: @escaping @Sendable () async throws -> Data?) {
        isOpening = true
        Task {
            let opened = await Task.detached(priority: .userInitiated) { () -> PickableImage? in
                guard let data = try? await load() else { return nil }
                return PickableImage(data: data)
            }.value

            isOpening = false
            if let opened { image = opened } else { failed = true }
        }
    }
}

extension View {
    func picksImageColor(from source: Binding<ImageColorSource?>, onPick: @escaping (UInt32) -> Void) -> some View {
        modifier(ImageColorPicking(source: source, onPick: onPick))
    }
}
