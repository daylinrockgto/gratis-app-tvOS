//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// One library the app ships inside the player library, with the files that carry its licence or required notice.
///
/// `files` are text files in `Texts/` beside this file, which the build copies into the app bundle: the library's own
/// notice first, then the full text of each licence the notice points to.
struct GratisLicenceEntry: Hashable, Identifiable {

    let name: String
    let summary: String
    let files: [String]

    var id: String {
        name
    }
}

/// The player library (MPVUI 0.10.0, one `Libmpv` framework) and every library built into it, as listed by the licence
/// audit of 2026-12-13. Since 2026-12-16 Libmpv is Gratis's LGPL build (mpv `-Dgpl=false`, FFmpeg without `--enable-gpl`,
/// on Apple's TLS), so Samba, GnuTLS, Nettle, GNU MP and OpenSSL are no longer in it. Names, versions and licence names
/// are proper nouns, the same in every language. Each row whose licence asks for the source (LGPL, MPL, and MPVUI's
/// LGPL build recipe) names the release of the public fork that holds it, and its notice names the exact file.
enum GratisLicences {

    private static let lgpl21 = "GratisLicence-LGPL-2.1"
    private static let lgpl3 = "GratisLicence-LGPL-3.0"
    private static let apache2 = "GratisLicence-Apache-2.0"
    /// The public fork's release that holds the framework, the source of each LGPL library in it and its build recipe.
    private static let source = "gratis-mpvui 0.10.0-gratis-lgpl.1"

    static let entries: [GratisLicenceEntry] = [
        .init(name: "MPVUI", summary: "0.10.0 · MIT · \(source)", files: ["GratisNotice-MPVUI"]),
        .init(name: "mpv", summary: "0.41.0 · LGPL 2.1 or later · \(source)", files: ["GratisNotice-mpv", lgpl21]),
        .init(name: "FFmpeg", summary: "9.0.2 · LGPL 3.0 or later · \(source)", files: ["GratisNotice-FFmpeg", lgpl3]),
        .init(name: "libass", summary: "0.17.5 · ISC", files: ["GratisNotice-libass"]),
        .init(name: "FreeType", summary: "FreeType License", files: ["GratisNotice-FreeType", "GratisLicence-FTL"]),
        .init(name: "HarfBuzz", summary: "MIT", files: ["GratisNotice-HarfBuzz"]),
        .init(name: "libunibreak", summary: "zlib", files: ["GratisNotice-libunibreak"]),
        .init(name: "GNU FriBidi", summary: "1.0.16 · LGPL 2.1 or later · \(source)", files: ["GratisNotice-FriBidi", lgpl21]),
        .init(name: "libplacebo", summary: "7.360.1 · LGPL 2.1 or later · \(source)", files: ["GratisNotice-libplacebo", lgpl21]),
        .init(name: "dav1d", summary: "1.5.3 · BSD 2-Clause", files: ["GratisNotice-dav1d"]),
        .init(name: "libuavs3d", summary: "1.2.1 · BSD", files: ["GratisNotice-uavs3d"]),
        .init(name: "libdovi", summary: "3.3.2 · MIT", files: ["GratisNotice-libdovi"]),
        .init(name: "libbluray", summary: "1.4.0 · LGPL 2.1 or later · \(source)", files: ["GratisNotice-libbluray", lgpl21]),
        .init(name: "Little CMS", summary: "2.18 · MIT", files: ["GratisNotice-LittleCMS"]),
        .init(name: "uchardet", summary: "0.0.8 · MPL 1.1 · \(source)", files: ["GratisNotice-uchardet", "GratisLicence-MPL-1.1"]),
        .init(name: "MoltenVK", summary: "1.4.2 · Apache 2.0", files: ["GratisNotice-MoltenVK", apache2]),
        .init(name: "shaderc", summary: "2026.1.0 · Apache 2.0", files: ["GratisNotice-shaderc", apache2]),
    ]

    /// The entry's notice and licence texts, in order, split into paragraphs at blank lines.
    static func paragraphs(of entry: GratisLicenceEntry) -> [String] {
        entry.files
            .map(text(of:))
            .joined(separator: "\n\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .newlines) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private static func text(of file: String) -> String {
        guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return file }

        return text.replacing("\r\n", with: "\n")
    }
}

extension NavigationRoute {

    static var gratisLicences: NavigationRoute {
        NavigationRoute(id: "gratis-licences") {
            GratisLicencesView()
        }
    }

    static func gratisLicence(_ entry: GratisLicenceEntry) -> NavigationRoute {
        NavigationRoute(id: "gratis-licence") {
            GratisLicenceTextView(entry: entry)
        }
    }
}

/// The list of libraries, opened from About.
struct GratisLicencesView: View {

    @Router
    private var router

    @ContentBuilder
    var body: some View {
        GratisForm {
            Section {
                ForEach(GratisLicences.entries) { entry in
                    ChevronButton(entry.name, content: entry.summary) {
                        router.route(to: .gratisLicence(entry))
                    }
                }
            } footer: {
                Text(L10n.gratisLicensesFooter)
            }
        }
        .navigationTitle(L10n.gratisLicenses)
    }
}

/// One library's notice and licence texts. On Apple TV each paragraph takes focus in turn, so the remote scrolls the text.
struct GratisLicenceTextView: View {

    let entry: GratisLicenceEntry

    @ContentBuilder
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(Array(GratisLicences.paragraphs(of: entry).enumerated()), id: \.offset) { item in
                    GratisLicenceParagraph(text: item.element)
                }
            }
            .padding(.horizontal, 60)
            .padding(.vertical, 30)
        }
        .navigationTitle(entry.name)
    }
}

private struct GratisLicenceParagraph: View {

    let text: String

    #if os(tvOS)
    @FocusState
    private var isFocused: Bool
    #endif

    @ContentBuilder
    var body: some View {
        #if os(tvOS)
        Text(verbatim: text)
            .font(.caption)
            .foregroundStyle(isFocused ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(isFocused ? 0.1 : 0))
            }
            .focusable()
            .focused($isFocused)
        #else
        Text(verbatim: text)
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
    }
}
