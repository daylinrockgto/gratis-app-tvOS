//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import Darwin
import Foundation

/// What the player's library says about itself, read while the app runs.
///
/// `gratis.debug.playerBuild` writes `playerbuild.json` next to `status.json`.
/// FFmpeg's licence and configure line come from FFmpeg's own functions, which the
/// Libmpv framework exports for this. mpv's version, configuration and FFmpeg version
/// come from a short lived mpv handle with no video or audio output. The file also
/// names the image those functions live in, so a read shows the library is a framework
/// inside the app and not linked into its binary.
@MainActor
enum GratisDebugPlayerBuild {

    static let commands = ["playerBuild"]

    static func handle(_ command: String) {
        GratisDebugRequest.write(describe(), to: "playerbuild.json")
    }

    private typealias StringFunction = @convention(c) () -> UnsafePointer<CChar>?
    private typealias VersionFunction = @convention(c) () -> UInt32
    private typealias Create = @convention(c) () -> OpaquePointer?
    private typealias SetOption = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Int32
    private typealias Initialize = @convention(c) (OpaquePointer?) -> Int32
    private typealias GetString = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
    private typealias Free = @convention(c) (UnsafeMutableRawPointer?) -> Void
    private typealias Destroy = @convention(c) (OpaquePointer?) -> Void

    static func describe() -> [String: Any] {
        var result: [String: Any] = [:]

        for name in [
            "avcodec_license",
            "avcodec_configuration",
            "avformat_license",
            "avformat_configuration",
            "avutil_license",
            "avutil_configuration",
        ] {
            let function: StringFunction? = symbol(name)
            result[name] = function?().map { String(cString: $0) } ?? NSNull()
        }

        let version: VersionFunction? = symbol("avcodec_version")
        result["avcodec_version"] = version.map { value -> String in
            let number = value()
            return "\(number >> 16).\((number >> 8) & 0xFF).\(number & 0xFF)"
        } ?? NSNull()

        result["image"] = image(of: "avcodec_license") ?? NSNull()
        result["mpv"] = mpvProperties(["mpv-version", "mpv-configuration", "ffmpeg-version"])

        return result
    }

    private static func symbol<T>(_ name: String) -> T? {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }

        return unsafeBitCast(pointer, to: T.self)
    }

    /// The file the symbol was loaded from, with the app's own path cut to its last parts.
    private static func image(of name: String) -> String? {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }

        var info = Dl_info()
        guard dladdr(pointer, &info) != 0, let file = info.dli_fname else { return nil }

        return String(cString: file).split(separator: "/").suffix(3).joined(separator: "/")
    }

    private static func mpvProperties(_ names: [String]) -> [String: Any] {
        guard let create: Create = symbol("mpv_create"),
              let setOption: SetOption = symbol("mpv_set_option_string"),
              let initialize: Initialize = symbol("mpv_initialize"),
              let getString: GetString = symbol("mpv_get_property_string"),
              let free: Free = symbol("mpv_free"),
              let destroy: Destroy = symbol("mpv_terminate_destroy")
        else {
            return ["error": "mpv functions not found"]
        }
        guard let handle = create() else { return ["error": "mpv_create failed"] }

        defer { destroy(handle) }

        for (key, value) in [
            ("vo", "null"),
            ("ao", "null"),
            ("config", "no"),
            ("terminal", "no"),
            ("load-scripts", "no"),
            ("input-default-bindings", "no"),
            ("idle", "yes"),
        ] {
            _ = setOption(handle, key, value)
        }

        let status = initialize(handle)
        guard status >= 0 else { return ["error": "mpv_initialize returned \(status)"] }

        var result: [String: Any] = [:]

        for name in names {
            if let value = getString(handle, name) {
                result[name] = String(cString: value)
                free(value)
            } else {
                result[name] = NSNull()
            }
        }

        return result
    }
}
#endif
