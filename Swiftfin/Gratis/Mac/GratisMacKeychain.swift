//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import Foundation
import KeychainSwift

/// Where the Mac app keeps sign-in tokens.
///
/// macOS only opens the keychain to an app signed with a provisioning profile. A build from
/// TestFlight or with a Developer ID has one. A build made on this Mac to try something has
/// none, and every keychain call then fails with "missing entitlement". Debug builds, and a
/// Release build made with `GRATIS_LOCAL_COPY`, fall back to a file inside the app's own
/// sandbox container, readable by this user only. Other Release builds never do.
final class GratisMacKeychain: KeychainSwift {

    #if DEBUG || GRATIS_LOCAL_COPY
    private let isKeychainOpen: Bool = {
        let keychain = KeychainSwift()
        let probe = "gratis-keychain-probe"
        guard keychain.set("1", forKey: probe) else { return false }

        keychain.delete(probe)
        return true
    }()

    private static let file = URL.applicationSupportDirectory.appending(path: "GratisLocalStore.plist")

    private var values: [String: String] {
        get { (try? PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: Self.file))) ?? [:] }
        set {
            try? FileManager.default.createDirectory(
                at: Self.file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            guard let data = try? PropertyListEncoder().encode(newValue) else { return }

            FileManager.default.createFile(atPath: Self.file.path, contents: data, attributes: [.posixPermissions: 0o600])
        }
    }

    override func set(_ value: String, forKey key: String, withAccess access: KeychainSwiftAccessOptions? = nil) -> Bool {
        guard !isKeychainOpen else { return super.set(value, forKey: key, withAccess: access) }

        values[key] = value
        return true
    }

    override func get(_ key: String) -> String? {
        isKeychainOpen ? super.get(key) : values[key]
    }

    override func delete(_ key: String) -> Bool {
        guard !isKeychainOpen else { return super.delete(key) }

        return values.removeValue(forKey: key) != nil
    }
    #endif
}
#endif
