// ===================================
// App Search
// v0.0.3 BUILD 2026-12-25 12:22
// Finds apps by name through Apple's App Store search and hands back their bundle IDs, which is how Shortcuts and Cherri name an app. An app can't see what else is installed on an iPhone, so this lists the whole store and says so.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// SEARCH
// ===================================

nonisolated struct StoreApp: Decodable, Hashable, Identifiable {
    let bundleId: String
    let trackName: String
    let sellerName: String?
    let artworkUrl60: String?

    var id: String { bundleId }
}

nonisolated enum AppSearch {
    private struct Response: Decodable {
        let results: [StoreApp]
    }

    static func iconName(_ bundleID: String) -> String {
        "AppleApp-" + bundleID.replacingOccurrences(of: ".", with: "-")
    }

    static func url(for term: String, country: String) -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "limit", value: "25"),
        ]
        return components?.url
    }

    static func decode(_ data: Data) throws -> [StoreApp] {
        var seen = Set<String>()
        return try JSONDecoder().decode(Response.self, from: data).results.filter { seen.insert($0.bundleId).inserted }
    }

    // Runs once per tap on Search, not on every letter, because Apple limits how often it can be asked.
    static func search(_ term: String) async throws -> [StoreApp] {
        guard let url = url(for: term, country: Locale.current.region?.identifier ?? "US") else { return [] }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        return try decode(data)
    }

    // Two parts at least, like md.obsidian, which is what the compiler asks for too.
    static func isBundleID(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= 2 && parts.allSatisfy { !$0.isEmpty } && !text.contains(where: { $0.isWhitespace || $0 == "\"" })
    }
}

// ===================================
// CHOOSER
// ===================================

struct AppPickerView: View {
    let apps: [CatalogApp]
    // One app at a time closes the sheet as soon as it's tapped.
    let allowsSeveral: Bool
    @Binding var chosen: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [StoreApp] = []
    @State private var searched = ""
    @State private var isSearching = false
    @State private var failure: String?

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var appleApps: [CatalogApp] {
        typed.isEmpty ? apps : apps.filter { $0.title.localizedCaseInsensitiveContains(typed) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("This searches the whole App Store. Cherri can't see which apps you have, and one that isn't installed shows up blank in Shortcuts and won't work.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(Color.helperText)
                }

                if AppSearch.isBundleID(typed) {
                    Section("Bundle ID") {
                        row(id: typed, title: typed, detail: "Use exactly what you typed") {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .foregroundStyle(.tint)
                        }
                    }
                }

                if !appleApps.isEmpty {
                    Section("Apple apps") {
                        ForEach(appleApps) { app in
                            row(id: app.name, title: app.title, detail: app.bundleID) {
                                appleIcon(app.bundleID)
                            }
                        }
                    }
                }

                storeSection
            }
            .navigationTitle(allowsSeveral ? "Choose Apps" : "Choose an App")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "App name")
            .autocorrectionDisabled()
            .onSubmit(of: .search) { runSearch() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(allowsSeveral ? "Done" : "Cancel") { dismiss() }
                }
            }
        }
    }

    // ===================================
    // RESULTS
    // ===================================

    @ViewBuilder
    private var storeSection: some View {
        if !typed.isEmpty, typed != searched {
            Section {
                Button {
                    runSearch()
                } label: {
                    Label("Search the App Store for \"\(typed)\"", systemImage: "magnifyingglass")
                }
            }
        }

        if isSearching {
            Section {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
        } else if let failure {
            Section {
                Text(failure)
                    .foregroundStyle(.red)
            }
        } else if !searched.isEmpty {
            Section("App Store") {
                if results.isEmpty {
                    Text("Nothing found for \"\(searched)\".")
                        .foregroundStyle(Color.helperText)
                }

                ForEach(results) { app in
                    row(id: app.bundleId, title: app.trackName, detail: app.sellerName ?? app.bundleId) {
                        AsyncImage(url: app.artworkUrl60.flatMap(URL.init(string:))) { image in
                            image.resizable()
                        } placeholder: {
                            Color.secondary.opacity(0.2)
                        }
                        .frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
        }
    }

    // Apple's own icons ship with the app: iOS won't hand over another app's icon. The gray square only shows for an app the compiler knows that has none yet. Dots become dashes because the asset compiler silently drops a name ending in ".AppStore".
    @ViewBuilder
    private func appleIcon(_ bundleID: String) -> some View {
        if let image = UIImage(named: AppSearch.iconName(bundleID)) {
            Image(uiImage: image)
                .resizable()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else {
            Image(systemName: "app.fill")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
        }
    }

    private func row(id: String, title: String, detail: String, @ViewBuilder icon: () -> some View) -> some View {
        Button {
            choose(id)
        } label: {
            HStack(spacing: 12) {
                icon()
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.helperText)
                        .lineLimit(1)
                }

                Spacer()

                if chosen.contains(id) {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func choose(_ id: String) {
        guard allowsSeveral else {
            chosen = [id]
            dismiss()
            return
        }

        if let index = chosen.firstIndex(of: id) {
            chosen.remove(at: index)
        } else {
            chosen.append(id)
        }
    }

    private func runSearch() {
        let term = typed
        guard !term.isEmpty, !isSearching else { return }

        isSearching = true
        failure = nil

        Task {
            do {
                results = try await AppSearch.search(term)
            } catch {
                results = []
                failure = "Couldn't reach the App Store. Check your connection and try again, or type the app's bundle ID."
            }
            searched = term
            isSearching = false
        }
    }
}
