//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import AVKit
import FactoryKit
import Foundation
import JellyfinAPI
import UIKit

/// Stands in for the remote in a Simulator that has no window.
///
/// A debug build listens for Darwin notifications named `gratis.debug.<command>`.
/// Post one from the Mac with
/// `xcrun simctl spawn booted notifyutil -p gratis.debug.<command>`.
///
/// Commands: `select`, `playPause`, `menu`, `up`, `down`, `left`, `right`, `touch`,
/// `subtitleNext`, `subtitleOff` and `status`, plus the home page commands listed in
/// `GratisDebugHome`. A press runs the handler a real press
/// reaches. It does not go through the focus engine, so it is not proof of how a real
/// remote behaves. The two subtitle commands call what the subtitle menu calls.
/// `status` writes what the player is doing to
/// `Library/Caches/GratisDebug/status.json` in the app's data container.
@MainActor
enum GratisDebugRemote {

    private static let commands = [
        "select",
        "playPause",
        "menu",
        "up",
        "down",
        "left",
        "right",
        "touch",
        "subtitleNext",
        "subtitleOff",
        "status",
    ] + GratisDebugMeasure.commands + GratisDebugHome.commands + GratisDebugFocusLog.commands + GratisDebugSubtitleLog.commands
        + GratisDebugDisplayTry.commands + GratisDebugLibrary.commands + GratisDebugPlayerBuild.commands
        + GratisDebugDisplayLog.commands
    private static var isListening = false

    static func listen() {
        guard !isListening else { return }

        isListening = true

        GratisDebugMeasure.start()
        GratisDebugFocusLog.start()
        GratisDebugDisplayLog.start()

        for command in commands {
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                nil,
                { _, _, name, _, _ in
                    guard let name = name?.rawValue as String? else { return }

                    Task { @MainActor in
                        GratisDebugRemote.handle(String(name.dropFirst("gratis.debug.".count)))
                    }
                },
                "gratis.debug.\(command)" as CFString,
                nil,
                .deliverImmediately
            )
        }
    }

    private static func handle(_ command: String) {
        let container = playerContainer()

        switch command {
        case "select":
            container?.gratisDebugPress(.select)
        case "playPause":
            container?.gratisDebugPress(.playPause)
        case "menu":
            container?.gratisDebugPress(.menu)
        case "up":
            container?.gratisDebugPress(.upArrow)
        case "down":
            container?.gratisDebugPress(.downArrow)
        case "left":
            container?.gratisDebugPress(.leftArrow)
        case "right":
            container?.gratisDebugPress(.rightArrow)
        case "touch":
            container?.gratisDebugTouch()
        case "subtitleNext":
            selectSubtitle(next: true)
        case "subtitleOff":
            selectSubtitle(next: false)
        case "status":
            writeStatus(container: container)
        case _ where GratisDebugHome.commands.contains(command):
            GratisDebugHome.move(command)
        case _ where GratisDebugFocusLog.commands.contains(command):
            GratisDebugFocusLog.handle(command)
        case _ where GratisDebugSubtitleLog.commands.contains(command):
            GratisDebugSubtitleLog.handle(command)
        case _ where GratisDebugDisplayTry.commands.contains(command):
            GratisDebugDisplayTry.handle(command)
        case _ where GratisDebugLibrary.commands.contains(command):
            GratisDebugLibrary.handle(command)
        case _ where GratisDebugDisplayLog.commands.contains(command):
            GratisDebugDisplayLog.handle(command)
        case _ where GratisDebugPlayerBuild.commands.contains(command):
            GratisDebugPlayerBuild.handle(command)
        default:
            GratisDebugMeasure.handle(command)
        }
    }

    // MARK: - Subtitles

    /// Picks the next subtitle track, or none, the way the subtitle menu does.
    private static func selectSubtitle(next: Bool) {
        guard let item = Container.shared.mediaPlayerManager().currentSession?.playbackItem else { return }
        guard next else {
            item.setSubtitleTrack(index: -1, secondary: false)
            return
        }

        let indexes = item.subtitleStreams.compactMap(\.index)

        guard indexes.isNotEmpty else { return }

        let current = indexes.firstIndex(of: item.selectedSubtitleStreamIndex ?? -1) ?? -1

        item.setSubtitleTrack(index: indexes[(current + 1) % indexes.count], secondary: false)
    }

    // MARK: - Status

    private static var statusCount = 0

    private static func writeStatus(container: VideoPlayer.UIContainerViewController?) {
        statusCount += 1

        var status: [String: Any] = [
            "count": statusCount,
            // The device's clock, so two reads can be compared without the delay of fetching them.
            "time": Date().timeIntervalSince1970,
            "hasPlayerScreen": container != nil,
            "display": describeDisplay(),
            "measure": GratisDebugMeasure.describe(),
            "home": GratisDebugHome.describe(),
        ]

        status["device"] = [
            "isHDRCapable": UIDevice.PlaybackCapabilities.isDeviceHDRCapable,
            "supportsDolbyVision": UIDevice.PlaybackCapabilities.supportsDolbyVision,
            "supportsHDR10": UIDevice.PlaybackCapabilities.supportsHDR10,
            "supportsHEVC": UIDevice.PlaybackCapabilities.supportsHEVC,
            "supportsAV1": UIDevice.PlaybackCapabilities.supportsAV1,
        ]

        if let session = Container.shared.mediaPlayerManager().currentSession {
            status["session"] = describe(session)
        }

        if let viewState = container?.viewState {
            status["controls"] = [
                "presentation": "\(viewState.presentation)",
                "overlayActions": viewState.overlayActions.map(\.button.title),
                "isOverlayActionFocused": viewState.isOverlayActionFocused,
                "focused": viewState.focusCoordinator.focusedIDs.sorted(),
            ]
        }

        GratisDebugRequest.write(status, to: "status.json")
    }

    private static func describe(_ session: MediaSession) -> [String: Any] {
        var value: [String: Any] = [
            "state": "\(session.state)",
            "seconds": session.seconds.seconds,
            "observedSeconds": session.observedSeconds.seconds,
            "isSeeking": session.isSeeking,
            "isEngineSeeking": session.playbackState.isSeeking,
            "isPlaying": session.playbackState.isPlaying,
            "isBuffering": session.playbackState.isBuffering,
            "item": session.item.displayTitle,
            "itemID": session.item.id ?? "",
            "type": session.item.type?.rawValue ?? "",
            "player": session.player.map { "\(type(of: $0))" } ?? "",
            "hasNextItem": session.queue?.hasNextItem ?? false,
            "gratisStepDowns": session.gratisSmartMaximum.stepDowns,
        ]

        if let duration = session.playbackState.duration {
            value["duration"] = duration.seconds
        }

        value["isReady"] = session.playbackState.isReady
        value["isWaitingForDisplay"] = session.playbackState.isWaitingForDisplay

        if let mpv = session.player as? MPVMediaPlayer {
            let player = mpv.player
            let buffer = player.bufferStatus

            // Decoder and frame figures are only collected once this is on.
            player.setDiagnosticsEnabled(true)

            value["engine"] = [
                "state": "\(player.state)",
                "isPaused": player.isPaused,
                "isPlaybackReady": player.isPlaybackReady,
                "position": player.position.seconds,
                "hasVideoFrame": player.hasVideoFrame,
                "subtitle": player.selectedSubtitle().map { "\($0)" } ?? "none",
                "subtitleHidden": GratisSubtitleHide.hidden.map(\.rawValue).sorted(),
                "dolbyVision": "\(player.dolbyVisionStatus)",
                "renderColor": "\(player.renderColorStatus)",
                "hdr": "\(player.mediaInformation.hdr)",
                "decoder": "\(player.playbackDiagnostics.decoder)",
                "audio": "\(player.playbackDiagnostics.audio)",
                "decodedFramesPerSecond": player.playbackDiagnostics.estimatedDecodedFramesPerSecond ?? -1,
                "displayFramesPerSecond": player.playbackDiagnostics.estimatedDisplayFramesPerSecond ?? -1,
                "droppedFrames": player.playbackDiagnostics.outputDroppedFrames ?? -1,
                "decoderDroppedFrames": player.playbackDiagnostics.decoderDroppedFrames ?? -1,
                "mistimedFrames": player.playbackDiagnostics.mistimedFrames ?? -1,
                "delayedFrames": player.playbackDiagnostics.delayedFrames ?? -1,
                "containerFramesPerSecond": player.playbackDiagnostics.containerFramesPerSecond ?? -1,
                "nominalDisplayFramesPerSecond": player.playbackDiagnostics.nominalDisplayFramesPerSecond ?? -1,
                "audioVideoDriftSeconds": player.playbackDiagnostics.audioVideoDriftSeconds ?? -1,
                "startLatencySeconds": player.playbackDiagnostics.startLatencySeconds ?? -1,
                "seekLatencySeconds": player.playbackDiagnostics.seekLatencySeconds ?? -1,
                "fallbackReasons": player.playbackDiagnostics.fallbackReasons,
                "lastError": player.lastError.map { "\($0)" } ?? "",
            ]

            value["buffer"] = [
                "isBuffering": buffer.isBuffering,
                "secondsAhead": buffer.bufferedDurationAhead.seconds,
                "ranges": buffer.seekableRanges.map { "\($0.lowerBound.seconds)-\($0.upperBound.seconds)" },
            ]
        }

        if let error = session.commandError {
            value["commandError"] = error
        }

        guard let item = session.playbackItem else { return value }

        let source = item.mediaSource

        func describe(_ stream: MediaStream?) -> String {
            guard let stream else { return "none" }

            return [
                stream.index.map { "#\($0)" },
                stream.codec,
                stream.profile,
                stream.language,
                stream.videoRangeType?.rawValue,
                stream.channels.map { "\($0)ch" },
                stream.isForced == true ? "forced" : nil,
                stream.isExternal == true ? "external" : nil,
                stream.deliveryMethod.map { "delivery:\($0.rawValue)" },
            ]
                .compactMap(\.self)
                .joined(separator: " ")
        }

        value["container"] = source.container ?? ""
        value["bitrate"] = source.bitrate ?? 0
        value["video"] = describe(item.videoStreams.first)
        value["audio"] = describe(item.audioStreams.first { $0.index == item.selectedAudioStreamIndex })
        value["subtitle"] = describe(item.subtitleStreams.first { $0.index == item.selectedSubtitleStreamIndex })
        value["audioTracks"] = item.audioStreams.map(describe)
        value["subtitleTracks"] = item.subtitleStreams.map(describe)
        value["serverDefaultSubtitle"] = item.configuration.automaticTrackDefaults?.subtitle ?? -99
        value["segments"] = item.segments?.segments.map {
            "\($0.type.rawValue) \($0.start.seconds)-\($0.end.seconds)"
        } ?? []

        if let transcodingURL = source.transcodingURL {
            let components = URLComponents(string: transcodingURL)
            let query = components?.queryItems ?? []

            func queryValue(_ name: String) -> String {
                query.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value ?? ""
            }

            value["method"] = "transcode"
            value["transcodeReasons"] = queryValue("TranscodeReasons")
            value["transcodeVideoCodec"] = queryValue("VideoCodec")
            value["transcodeAudioCodec"] = queryValue("AudioCodec")
            value["transcodePath"] = components?.path ?? ""
        } else {
            value["method"] = "direct play"
        }

        return value
    }

    // MARK: - Display

    /// What tvOS says about the TV connection. The player asks tvOS to match the
    /// display to the video, and pauses while tvOS reports a mode switch in progress.
    private static func describeDisplay() -> [String: Any] {
        var value: [String: Any] = ["eligibleForHDRPlayback": AVPlayer.eligibleForHDRPlayback]

        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return value }

        let manager = window.avDisplayManager
        let screen = window.screen

        value["isMatchingEnabled"] = manager.isDisplayCriteriaMatchingEnabled
        value["isModeSwitchInProgress"] = manager.isDisplayModeSwitchInProgress
        value["currentEDRHeadroom"] = Double(screen.currentEDRHeadroom)
        value["potentialEDRHeadroom"] = Double(screen.potentialEDRHeadroom)
        value["maximumFramesPerSecond"] = screen.maximumFramesPerSecond
        value["nativePixels"] = "\(Int(screen.nativeBounds.width))x\(Int(screen.nativeBounds.height))"

        if let criteria = manager.preferredDisplayCriteria {
            // The criteria has no public getters. These two are read by name, in debug builds only.
            var requested: [String: Any] = ["description": "\(criteria)"]

            for key in ["refreshRate", "videoDynamicRange"] where criteria.responds(to: Selector(key)) {
                requested[key] = (criteria.value(forKey: key) as? NSNumber)?.doubleValue ?? -1
            }

            value["requested"] = requested
        } else {
            value["requested"] = "none"
        }

        value["tried"] = GratisDebugDisplayTry.describe()
        value["again"] = GratisDisplayRequestAgain.notes
        value["first"] = GratisDisplayRequestFirst.notes

        return value
    }

    // MARK: - Player screen

    static func playerContainer() -> VideoPlayer.UIContainerViewController? {
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }

            for window in scene.windows {
                if let container = find(in: window.rootViewController) {
                    return container
                }
            }
        }

        return nil
    }

    private static func find(in controller: UIViewController?) -> VideoPlayer.UIContainerViewController? {
        guard let controller else { return nil }

        if let container = controller as? VideoPlayer.UIContainerViewController {
            return container
        }

        for child in controller.children {
            if let container = find(in: child) {
                return container
            }
        }

        return find(in: controller.presentedViewController)
    }
}
#endif
