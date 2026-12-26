//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import AVFoundation
import FactoryKit
import Get
import JellyfinAPI
import Logging
import SwiftUI
import UIKit

/// Plays a title's trailer inside its home banner card.
///
/// On iPhone and iPad there is no focus. There the card the banner rests on, while the banner is on
/// screen, is the card focus would be on. See `GratisPhoneBannerRow`.
///
/// The server keeps a trailer file beside each spotlight title. Three seconds after
/// focus rests on a banner card, that file plays once inside the card with no sound,
/// then the card goes back to its still picture. A title with no trailer file keeps
/// its still.
///
/// There is one player. It is made on first use and let go when the home page goes
/// away, when the main player opens and when the app leaves the foreground, so the
/// video decoder is free before a film starts.
///
/// What it never does:
/// - It makes no sound. Only the picture track is played. Even so a player that starts
///   makes the app's audio session active, so the session is set to mix with other
///   apps first and music from another app keeps playing.
/// - It does not ask the television to change its mode. It is a bare player layer.
/// - It is not a Now Playing item and does not answer the remote's Play/Pause.
/// - It does not keep the television awake.
///
/// Only `GET` is sent. Nothing here changes the server.
@MainActor
final class GratisBannerTrailer: ObservableObject {

    enum Phase: String {

        /// No banner card has focus.
        case idle
        /// Focus rests on a card and the three seconds are running.
        case waiting
        /// The trailer's address and its picture track are being fetched.
        case loading
        case playing
        /// The trailer played to its end. It does not start again while focus stays.
        case finished
        /// The title has no trailer file. The still stays.
        case noTrailer
        /// The trailer did not play. The still stays.
        case failed
        /// tvOS says not to play video previews. The still stays.
        case off
    }

    /// What is known about one title's trailer.
    private enum Known {

        case trailer(id: String, url: URL)
        case none
    }

    static let shared = GratisBannerTrailer()

    /// How long focus rests on a card before its trailer starts.
    static let startDelay: TimeInterval = 3
    /// The picture fades in over the still, and back out, in this long.
    static let fade: TimeInterval = 0.7

    @Published
    private(set) var phase: Phase = .idle
    /// The banner title focus rests on.
    @Published
    private(set) var selectedID: String?
    /// The card the player's picture is drawn in.
    @Published
    private(set) var hostID: String?
    /// True from the first frame drawn until the trailer ends or is stopped.
    @Published
    private(set) var isShowing = false
    @Published
    private(set) var player: AVPlayer?
    /// Goes up when a card that kept focus may play again: the main player closed
    /// or the app came back to the foreground.
    @Published
    private(set) var resumeCount = 0

    private var known: [String: Known] = [:]
    private var task: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var itemObservers: [NSObjectProtocol] = []
    private var appObservers: [NSObjectProtocol] = []

    #if DEBUG
    private(set) var selectedTitle: String?
    private(set) var selectedAt: Date?
    private(set) var firstFrameAt: Date?
    private(set) var lastError: String?
    private(set) var events: [(Date, String)] = []
    #endif

    private init() {
        let center = NotificationCenter.default

        appObservers.append(
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.release(because: "the app left the foreground")
                }
            }
        )
        appObservers.append(
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.resumeCount += 1
                }
            }
        )

        // The two switches under Accessibility, Motion can change while the app runs.
        for name in [
            UIAccessibility.videoAutoplayStatusDidChangeNotification,
            UIAccessibility.reduceMotionStatusDidChangeNotification,
        ] {
            appObservers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in
                        self?.settingsChanged()
                    }
                }
            )
        }

        watchMainPlayer()
    }

    /// The main player and a trailer must never hold the decoder together.
    private func watchMainPlayer() {
        withObservationTracking {
            _ = Container.shared.mediaPlayerManager().currentSession
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }

                if Container.shared.mediaPlayerManager().currentSession != nil {
                    self.release(because: "the main player opened")
                } else {
                    self.resumeCount += 1
                }

                self.watchMainPlayer()
            }
        }
    }

    // MARK: - Settings

    /// tvOS has a switch for this under Accessibility, Motion. Reduce Motion counts too.
    var isAutoplayAllowed: Bool {
        #if DEBUG
        if GratisHomeDebugSwitches.noAutoplay {
            return false
        }
        #endif

        #if os(iOS)
        // Low Data Mode is on for this network, so a trailer nobody asked for is not fetched.
        if GratisNetworkLink.isConstrained {
            return false
        }
        #endif

        return UIAccessibility.isVideoAutoplayEnabled && !UIAccessibility.isReduceMotionEnabled
    }

    /// tvOS says one of the two switches changed. A trailer that is playing stops at
    /// once, and a card that kept focus while previews were off starts its three seconds.
    private func settingsChanged() {
        if isAutoplayAllowed {
            note("tvOS says video previews are on now")

            guard phase == .off else { return }

            selectedID = nil
            phase = .idle
            resumeCount += 1
        } else {
            note("tvOS says video previews are off now")

            guard selectedID != nil, phase != .off else { return }

            halt()
            phase = .off
            note("video previews are off, the still stays")
        }
    }

    private var isMainPlayerOpen: Bool {
        Container.shared.mediaPlayerManager().currentSession != nil
    }

    // MARK: - Focus

    /// Focus rests on a banner card. Resting on the same title again changes nothing.
    func select(_ item: BaseItemDto) {
        guard let id = item.id, selectedID != id else { return }

        halt()

        // Nothing is marked while a film plays, so the card can start its three
        // seconds when the main player closes.
        guard !isMainPlayerOpen else {
            selectedID = nil
            phase = .idle
            return
        }

        selectedID = id

        #if DEBUG
        selectedTitle = item.displayTitle
        selectedAt = .now
        firstFrameAt = nil
        lastError = nil
        #endif

        note("selected \(item.displayTitle)")

        guard isAutoplayAllowed else {
            phase = .off
            note("video previews are off, the still stays")
            return
        }

        phase = .waiting

        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.startDelay))

            guard let self, !Task.isCancelled, self.selectedID == id else { return }

            await self.start(itemID: id)
        }
    }

    /// Focus landed on something outside the banner.
    func stop() {
        guard selectedID != nil else { return }

        note("stopped, focus left the banner")
        halt()

        selectedID = nil
        phase = .idle
    }

    /// The home page went away, the main player opened or the app left the foreground.
    func release(because reason: String) {
        guard selectedID != nil || player != nil else { return }

        note("released, \(reason)")
        halt()

        player = nil
        selectedID = nil
        phase = .idle
    }

    /// Ends whatever is running and hides the picture at once.
    private func halt() {
        task?.cancel()
        task = nil
        fadeTask?.cancel()
        fadeTask = nil

        removeItemObservers()

        player?.pause()
        player?.replaceCurrentItem(with: nil)

        isShowing = false
        hostID = nil
    }

    // MARK: - Playback

    private func start(itemID: String) async {
        phase = .loading
        note("three seconds passed, looking for the trailer")

        guard let userSession = Container.shared.currentUserSession() else {
            phase = .failed
            return
        }

        do {
            let found = try await trailer(for: itemID, userSession: userSession)

            guard !Task.isCancelled, selectedID == itemID else { return }
            guard case let .trailer(_, url) = found else {
                phase = .noTrailer
                note("no trailer file, the still stays")
                return
            }

            let playerItem = try await pictureOnlyItem(for: url)

            guard !Task.isCancelled, selectedID == itemID, !isMainPlayerOpen else { return }

            play(playerItem, in: itemID)
        } catch {
            guard !Task.isCancelled, selectedID == itemID else { return }

            fail("\(type(of: error))")
        }
    }

    /// The title's trailer, asked for once and remembered. So is having none.
    private func trailer(for itemID: String, userSession: UserSession) async throws -> Known {
        if let known = known[itemID] {
            return known
        }

        #if DEBUG
        if GratisHomeDebugSwitches.noTrailers {
            // Stands in for a title with no trailer file. Nothing is sent.
            return .none
        }
        #endif

        let request = Paths.getLocalTrailers(itemID: itemID, userID: userSession.user.id)
        let trailers = try await userSession.client.send(request).value

        var found = Known.none

        if let trailerID = trailers.compactMap(\.id).first {
            let stream = Paths.getVideoStream(
                itemID: trailerID,
                parameters: Paths.GetVideoStreamParameters(isStatic: true)
            )

            if let url = userSession.client.url(with: stream, queryAPIKey: true) {
                found = .trailer(id: trailerID, url: url)
            }
        }

        known[itemID] = found

        return found
    }

    /// The trailer with its picture track only. With no sound track in the item,
    /// nothing is decoded for sound and the audio session is never taken.
    private func pictureOnlyItem(for url: URL) async throws -> AVPlayerItem {
        let asset = AVURLAsset(url: url)

        guard let picture = try await asset.loadTracks(withMediaType: .video).first else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let duration = try await asset.load(.duration)
        let transform = try await picture.load(.preferredTransform)

        let composition = AVMutableComposition()

        guard let track = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw CocoaError(.fileReadUnknown)
        }

        try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: picture, at: .zero)
        track.preferredTransform = transform

        let playerItem = AVPlayerItem(asset: composition)

        #if DEBUG
        if GratisHomeDebugSwitches.shortTrailer {
            // Ends the trailer after ten seconds, so its end can be watched.
            playerItem.forwardPlaybackEndTime = CMTime(seconds: 10, preferredTimescale: 600)
        }
        #endif

        return playerItem
    }

    private func play(_ playerItem: AVPlayerItem, in itemID: String) {
        let player = player ?? makePlayer()
        let center = NotificationCenter.default

        removeItemObservers()

        itemObservers.append(
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: playerItem, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.finish(itemID: itemID)
                }
            }
        )
        itemObservers.append(
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: playerItem, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.selectedID == itemID else { return }

                    self.fail("the trailer stopped part way")
                }
            }
        )

        player.replaceCurrentItem(with: playerItem)

        hostID = itemID
        phase = .playing
        note("playing")

        leaveOtherSoundAlone()
        player.play()
    }

    /// Lets sound from another app carry on while a trailer plays.
    ///
    /// The trailer has no sound track, but on Apple TV a player that starts still makes
    /// the app's audio session active. The session an app is given stops every other
    /// app's sound when that happens. Found on the Apple TV on 2026-12-04: a test app
    /// playing a tone in the background was interrupted as the first trailer started.
    /// The Simulator never interrupts one app for another, so it did not show there.
    ///
    /// An ambient session mixes with other apps. A film sets its own session when it
    /// starts, in `NowPlayableObserver`, and leaves that kind behind when it ends, so
    /// this is looked at before every trailer.
    private func leaveOtherSoundAlone() {
        let session = AVAudioSession.sharedInstance()

        guard session.category != .ambient else { return }

        do {
            try session.setCategory(.ambient)
            note("audio session set to mix with other apps")
        } catch {
            note("the audio session could not be set to mix: \(error.localizedDescription)")
        }
    }

    private func makePlayer() -> AVPlayer {
        let player = AVPlayer()

        player.isMuted = true
        player.volume = 0
        player.actionAtItemEnd = .pause
        player.allowsExternalPlayback = false
        // The screensaver may start over a banner.
        player.preventsDisplaySleepDuringVideoPlayback = false

        self.player = player
        note("player made")

        return player
    }

    /// The card's player layer has drawn its first frame.
    func didDrawFirstFrame(in itemID: String) {
        guard hostID == itemID, phase == .playing, !isShowing else { return }

        #if DEBUG
        firstFrameAt = .now
        #endif

        note("first frame, the picture fades in")
        isShowing = true
    }

    /// Played to its end. The still comes back and the title stays marked as shown.
    private func finish(itemID: String) {
        guard selectedID == itemID, phase == .playing else { return }

        phase = .finished
        note("played to its end, the still comes back")
        fadeOut(itemID: itemID)
    }

    private func fail(_ reason: String) {
        #if DEBUG
        lastError = reason
        #endif

        Logger.swiftfin().warning("Gratis home: the banner trailer did not play, the still stays. \(reason)")

        phase = .failed
        note("failed, \(reason)")

        if let hostID {
            fadeOut(itemID: hostID)
        }
    }

    private func fadeOut(itemID: String) {
        isShowing = false
        removeItemObservers()

        fadeTask?.cancel()
        fadeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.fade))

            guard let self, !Task.isCancelled, self.hostID == itemID else { return }

            self.player?.replaceCurrentItem(with: nil)
            self.hostID = nil
        }
    }

    private func removeItemObservers() {
        itemObservers.forEach(NotificationCenter.default.removeObserver)
        itemObservers = []
    }

    // MARK: - Report

    private func note(_ event: String) {
        #if DEBUG
        events.append((.now, event))

        if events.count > 60 {
            events.removeFirst(events.count - 60)
        }
        #endif
    }

    #if DEBUG
    /// Which titles have been asked about, and the trailer's id or that there is none.
    /// The address is left out because it carries the account's token.
    var knownTrailers: [String: String] {
        known.mapValues { known in
            switch known {
            case let .trailer(id, _): id
            case .none: "none"
            }
        }
    }
    #endif
}

// MARK: - Layer

/// The player's picture, cropped to fill the card.
struct GratisBannerTrailerView: UIViewRepresentable {

    let player: AVPlayer?
    let onFirstFrame: () -> Void

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()

        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspectFill
        view.onFirstFrame = onFirstFrame
        view.playerLayer.player = player

        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.onFirstFrame = onFirstFrame

        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }

    static func dismantleUIView(_ view: LayerView, coordinator: ()) {
        view.playerLayer.player = nil
    }

    final class LayerView: UIView {

        override static var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        var onFirstFrame: (() -> Void)?

        private var readyObservation: NSKeyValueObservation?

        var playerLayer: AVPlayerLayer {
            // The layer class above makes this cast safe.
            layer as! AVPlayerLayer
        }

        override init(frame: CGRect) {
            super.init(frame: frame)

            readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
                guard layer.isReadyForDisplay else { return }

                DispatchQueue.main.async {
                    self?.onFirstFrame?()
                }
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}
