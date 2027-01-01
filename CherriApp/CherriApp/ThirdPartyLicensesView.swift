// ===================================
// License Texts
// v0.0.2 BUILD 2027-01-01 08:19
// The full text of the GPL, which covers the app and the Cherri compiler, and the license of every open-source library compiled in with them. Tools/third_party_licenses.py writes the library list, and GPL-2.0.txt is a copy of the LICENSE file.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// LIST
// ===================================

struct ThirdPartyLicense: Decodable, Identifiable {
    let name: String
    let text: String
    var id: String { name }

    static let all: [ThirdPartyLicense] = {
        guard let url = Bundle.main.url(forResource: "ThirdPartyLicenses", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ThirdPartyLicense].self, from: data)) ?? []
    }()
}

// ===================================
// GPL
// ===================================

enum GPLText {
    static let full = Bundle.main.url(forResource: "GPL-2.0", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    // The file breaks its lines for an 80-column screen. On a phone every one of them would wrap again, so each paragraph is joined back together. The words stay exactly the same.
    static let paragraphs = full.components(separatedBy: "\n\n")
        .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        .filter { !$0.isEmpty }
}

struct GPLView: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(GPLText.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("GNU GPL, Version 2")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// ===================================
// LIBRARY SCREENS
// ===================================

struct ThirdPartyLicensesView: View {
    var body: some View {
        List(ThirdPartyLicense.all) { license in
            NavigationLink(license.name) {
                ScrollView {
                    Text(license.text)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle(license.name)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .navigationTitle("Open-Source Libraries")
        .navigationBarTitleDisplayMode(.inline)
    }
}
