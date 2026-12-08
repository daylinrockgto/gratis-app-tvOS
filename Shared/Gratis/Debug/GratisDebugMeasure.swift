//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import AVFoundation
import FactoryKit
import Foundation
import MediaPlayer
import UIKit

/// Numbers for the checks that used to ask a person for a judgment.
///
/// The debug `status` command writes a `measure` part: memory, what tvOS says about
/// the sound route, the app's own Now Playing entry and how many frames the main
/// thread missed. `gratis.debug.framesReset` starts the frame count again.
///
/// `gratis.debug.traceOn` samples the player ten times a second, `gratis.debug.traceOff`
/// stops, and `gratis.debug.trace` writes the samples to `trace.json` next to
/// `status.json`. A launch with `-GratisDebugTrace YES` starts sampling at once.
/// Each sample carries the device clock, so a start wait or the moment frames were
/// dropped can be timed without the delay of fetching a status.
@MainActor
enum GratisDebugMeasure {

    static let commands = ["framesReset", "traceOn", "traceOff", "trace", "bodiesReset"]

    private static let frames = FrameMonitor()
    private static var traceTimer: Timer?
    private static var samples: [[Any]] = []
    private static let sampleLimit = 3000

    static func start() {
        frames.start()

        if UserDefaults.standard.bool(forKey: "GratisDebugTrace") {
            traceOn()
        }
    }

    static func handle(_ command: String) {
        switch command {
        case "framesReset":
            frames.reset()

        case "bodiesReset":
            GratisDebugBodyCount.reset()

        case "traceOn":
            traceOn()

        case "traceOff":
            traceTimer?.invalidate()
            traceTimer = nil

        case "trace":
            GratisDebugRequest.write(
                [
                    "time": Date().timeIntervalSince1970,
                    "isSampling": traceTimer != nil,
                    "columns": columns,
                    "samples": samples,
                ],
                to: "trace.json"
            )

        default:
            break
        }
    }

    static func describe() -> [String: Any] {
        [
            "process": describeProcess(),
            "audioSession": describeAudioSession(),
            "nowPlaying": describeNowPlaying(),
            "frames": frames.describe(),
            "focus": describeFocus(),
            "isSampling": traceTimer != nil,
            "sampleCount": samples.count,
            "bodies": GratisDebugBodyCount.counts,
            "events": GratisDebugBodyCount.events,
        ]
    }

    // MARK: - Focus

    /// What the tvOS focus engine says has focus, read inside the app. Reading it here
    /// costs nothing. Reading the accessibility tree from a UI test slows the player down.
    private static func describeFocus() -> [String: Any] {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first,
              let system = UIFocusSystem.focusSystem(for: window)
        else {
            return ["item": "no focus system"]
        }
        guard let item = system.focusedItem else { return ["item": "none"] }

        var value: [String: Any] = ["item": "\(type(of: item))"]

        // Only there while a player is up. `false` means focus is on the page behind it.
        if let isInsidePlayer = GratisPlayerFocusGuard.isInsidePlayer(item) {
            value["isInsidePlayer"] = isInsidePlayer
            value["isPlayerRest"] = GratisPlayerFocusGuard.isRest(item)
        }

        if let space = item.parentFocusEnvironment?.focusItemContainer?.coordinateSpace {
            let frame = space.convert(item.frame, to: window)

            value["frame"] = [frame.minX, frame.minY, frame.width, frame.height].map { Double($0).rounded() }
        }

        if let view = item as? UIView {
            var ancestors: [String] = []
            var parent = view.superview

            while let current = parent, ancestors.count < 8 {
                ancestors.append("\(type(of: current))")
                parent = current.superview
            }

            value["ancestors"] = ancestors
        }

        return value
    }

    // MARK: - Process

    private static func describeProcess() -> [String: Any] {
        var value: [String: Any] = [
            "thermalState": ProcessInfo.processInfo.thermalState.rawValue,
            "systemUptime": ProcessInfo.processInfo.systemUptime,
        ]

        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }

        if result == KERN_SUCCESS {
            value["footprintMB"] = Double(info.phys_footprint) / 1_048_576
            value["peakFootprintMB"] = Double(info.ledger_phys_footprint_peak) / 1_048_576
        }

        var process = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]

        if sysctl(&name, 4, &process, &size, nil, 0) == 0 {
            let started = process.kp_proc.p_starttime

            // When tvOS made the process, on the device clock.
            value["startedAt"] = Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000
        }

        return value
    }

    // MARK: - Sound

    /// What tvOS says about where the sound goes. It is the Apple TV's side of the
    /// connection. What a receiver shows on its own display cannot be read from here.
    private static func describeAudioSession() -> [String: Any] {
        let session = AVAudioSession.sharedInstance()

        var value: [String: Any] = [
            "category": session.category.rawValue,
            "mode": session.mode.rawValue,
            "isOtherAudioPlaying": session.isOtherAudioPlaying,
            "secondaryAudioShouldBeSilencedHint": session.secondaryAudioShouldBeSilencedHint,
            "outputNumberOfChannels": session.outputNumberOfChannels,
            "maximumOutputNumberOfChannels": session.maximumOutputNumberOfChannels,
            "preferredOutputNumberOfChannels": session.preferredOutputNumberOfChannels,
            "sampleRate": session.sampleRate,
            "outputLatency": session.outputLatency,
            "supportsMultichannelContent": session.supportsMultichannelContent,
            "outputs": session.currentRoute.outputs.map { port in
                [
                    "type": port.portType.rawValue,
                    "name": port.portName,
                    "channels": port.channels?.count ?? 0,
                    "channelNames": port.channels?.map(\.channelName) ?? [],
                    "isSpatialAudioEnabled": port.isSpatialAudioEnabled,
                ] as [String: Any]
            },
        ]

        value["renderingMode"] = switch session.renderingMode {
        case .notApplicable: "notApplicable"
        case .monoStereo: "monoStereo"
        case .surround: "surround"
        case .spatialAudio: "spatialAudio"
        case .dolbyAudio: "dolbyAudio"
        case .dolbyAtmos: "dolbyAtmos"
        @unknown default: "unknown \(session.renderingMode.rawValue)"
        }

        // Not in every SDK, so these are read by name.
        for key in ["isDolbyAtmosAvailable", "isDolbyDigitalEncoderAvailable"] where session.responds(to: Selector(key)) {
            value[key] = (session.value(forKey: key) as? NSNumber)?.boolValue ?? false
        }

        return value
    }

    /// The app's own entry in the system's Now Playing. Another app's entry cannot be read from here.
    private static func describeNowPlaying() -> [String: Any] {
        guard let info = MPNowPlayingInfoCenter.default().nowPlayingInfo else {
            return ["hasInfo": false]
        }

        var value: [String: Any] = ["hasInfo": true, "keys": info.keys.sorted()]

        value["title"] = info[MPMediaItemPropertyTitle] as? String
        value["rate"] = (info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue
        value["elapsed"] = (info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? NSNumber)?.doubleValue

        return value
    }

    // MARK: - Trace

    private static let columns = [
        "time",
        "state",
        "seconds",
        "isPlaying",
        "isWaitingForDisplay",
        "enginePaused",
        "hasVideoFrame",
        "enginePosition",
        "droppedFrames",
        "decoderDroppedFrames",
        "delayedFrames",
        "audioVideoDrift",
        "isModeSwitchInProgress",
        "requestedRange",
        "presentation",
        "isBuffering",
        "requestedRate",
        "screenFrames",
        "playerFrames",
    ]

    private static func traceOn() {
        guard traceTimer == nil else { return }

        samples = []

        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in
            Task { @MainActor in
                sample()
            }
        }

        RunLoop.main.add(timer, forMode: .common)
        traceTimer = timer
    }

    private static func sample() {
        var row: [Any] = [Date().timeIntervalSince1970]

        if let session = Container.shared.mediaPlayerManager().currentSession {
            row += [
                "\(session.state)",
                session.seconds.seconds,
                session.playbackState.isPlaying,
                session.playbackState.isWaitingForDisplay,
            ]

            if let player = (session.player as? MPVMediaPlayer)?.player {
                player.setDiagnosticsEnabled(true)

                let diagnostics = player.playbackDiagnostics

                row += [
                    player.isPaused,
                    player.hasVideoFrame,
                    player.position.seconds,
                    diagnostics.outputDroppedFrames ?? -1,
                    diagnostics.decoderDroppedFrames ?? -1,
                    diagnostics.delayedFrames ?? -1,
                    diagnostics.audioVideoDriftSeconds ?? -99,
                ]
            } else {
                row += [false, false, -1.0, -1, -1, -1, -99.0]
            }
        } else {
            row += ["none", -1.0, false, false, false, false, -1.0, -1, -1, -1, -99.0]
        }

        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        let window = windows.first(where: \.isKeyWindow) ?? windows.first
        let manager = window?.avDisplayManager

        row.append(manager?.isDisplayModeSwitchInProgress ?? false)

        if let criteria = manager?.preferredDisplayCriteria, criteria.responds(to: Selector(("videoDynamicRange"))) {
            row.append((criteria.value(forKey: "videoDynamicRange") as? NSNumber)?.intValue ?? -1)
        } else {
            row.append(0)
        }

        let container = playerContainer(in: window?.rootViewController)

        row.append(container.map { "\($0.viewState.presentation)" } ?? "none")
        row.append(Container.shared.mediaPlayerManager().currentSession?.playbackState.isBuffering ?? false)

        if let criteria = manager?.preferredDisplayCriteria, criteria.responds(to: Selector(("refreshRate"))) {
            row.append((criteria.value(forKey: "refreshRate") as? NSNumber)?.doubleValue ?? -1)
        } else {
            row.append(0.0)
        }

        row.append(UIScreen.main.maximumFramesPerSecond)

        let mpv = (Container.shared.mediaPlayerManager().currentSession?.player as? MPVMediaPlayer)?.player
        row.append(mpv?.mediaInformation.framesPerSecond ?? -1.0)

        samples.append(row)

        if samples.count > sampleLimit {
            samples.removeFirst(samples.count - sampleLimit)
        }
    }

    private static func playerContainer(in controller: UIViewController?) -> VideoPlayer.UIContainerViewController? {
        guard let controller else { return nil }

        if let container = controller as? VideoPlayer.UIContainerViewController {
            return container
        }

        for child in controller.children {
            if let container = playerContainer(in: child) {
                return container
            }
        }

        return playerContainer(in: controller.presentedViewController)
    }
}

/// Counts the display refreshes the main thread was late for.
///
/// A display link calls back once a refresh. When the gap between two calls is more
/// than one and a half refreshes, the main thread missed at least one. That is the
/// app's side of a dropped frame while scrolling. Frames lost inside the system's
/// renderer are not seen here.
@MainActor
private final class FrameMonitor: NSObject {

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var since = Date()
    private var frameCount = 0
    private var missedCount = 0
    private var lateCalls = 0
    private var lateSeconds = 0.0
    private var longest = 0.0
    private var refresh = 0.0

    func start() {
        guard link == nil else { return }

        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func reset() {
        last = 0
        since = Date()
        frameCount = 0
        missedCount = 0
        lateCalls = 0
        lateSeconds = 0
        longest = 0
    }

    @objc
    private func tick(_ link: CADisplayLink) {
        let expected = link.targetTimestamp - link.timestamp

        defer { last = link.timestamp }

        guard last > 0, expected > 0 else { return }

        let gap = link.timestamp - last

        refresh = expected
        frameCount += 1

        guard gap > expected * 1.5 else { return }

        lateCalls += 1
        missedCount += Int((gap / expected).rounded()) - 1
        lateSeconds += gap - expected
        longest = max(longest, gap)
    }

    func describe() -> [String: Any] {
        [
            "since": since.timeIntervalSince1970,
            "seconds": Date().timeIntervalSince(since),
            "refreshSeconds": refresh,
            "calls": frameCount,
            "lateCalls": lateCalls,
            "missedFrames": missedCount,
            "lateSeconds": lateSeconds,
            "longestGapSeconds": longest,
        ]
    }
}
#endif
