// ===================================
// Third-Party Licenses
// v0.0.1 BUILD 2027-01-01 06:36
// The open-source libraries compiled into the app with the Cherri compiler, each with its full license. Tools/third_party_licenses.py writes the list.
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
// SCREENS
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
