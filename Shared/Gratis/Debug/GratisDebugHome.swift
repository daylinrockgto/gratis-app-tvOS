//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import AVFoundation
import Foundation
import UIKit

/// The home page part of the debug remote, for a Simulator that cannot scroll and
/// an Apple TV driven from the Mac.
///
/// `status` gains a `home` part: the section list exactly as the server sent it,
/// when it was fetched, the rows handed to the home page in order with title, shape
/// and card count, the spotlight ids in the order received, what the banner trailer
/// is doing, where the page is scrolled to, and where focus is: what kind of
/// thing has it, its frame on screen, whether it is inside the home page, and
/// when row headings were switched on and off as focus came and went.
///
/// Commands, posted as `gratis.debug.<command>`:
/// - `homeTop` scrolls the home page to its top
/// - `homeDown` and `homeUp` scroll it by most of a screen
/// - `homeRow0` to `homeRow39` scroll it so that row is near the top
/// - `homeBannerNext` and `homeBannerPrev` move focus one card along the banner
///
/// The scroll commands set the scroll position directly. They do not move focus.
/// Nothing here can move focus off the banner, or off the side menu or the
/// tabs. tvOS only takes a focus request from where focus already is, so that
/// needs a remote.
@MainActor
enum GratisDebugHome {

    static let commands = ["homeTop", "homeDown", "homeUp", "homeBannerNext", "homeBannerPrev"]
        + (0 ..< 40).map { "homeRow\($0)" }

    // MARK: - Report

    static func describe() -> [String: Any] {
        let store = GratisHomeStore.shared

        var value: [String: Any] = [
            "source": store.source.rawValue,
            "holdSeconds": store.holdDuration,
            "buildCount": store.buildCount,
            "rowReadCount": store.rowReadCount,
            "staleRequestCount": store.staleRequestCount,
            "switches": [
                "pluginOff": GratisHomeDebugSwitches.pluginOff,
                "slow": GratisHomeDebugSwitches.slow,
                "late": GratisHomeDebugSwitches.late,
                "shortHold": GratisHomeDebugSwitches.shortHold,
                "spotlightOff": GratisHomeDebugSwitches.spotlightOff,
                "spotlightSlow": GratisHomeDebugSwitches.spotlightSlow,
                "spotlightLate": GratisHomeDebugSwitches.spotlightLate,
                "noAutoplay": GratisHomeDebugSwitches.noAutoplay,
                "noTrailers": GratisHomeDebugSwitches.noTrailers,
                "shortTrailer": GratisHomeDebugSwitches.shortTrailer,
                "firstRows": GratisHomeDebugSwitches.firstRows ?? 3,
            ],
            "groups": store.builtGroups.map(describe),
            "scroll": describeScroll(),
            "spotlight": describeSpotlight(),
            "trailer": describeTrailer(),
            "focus": describeFocus(),
        ]

        // What each library tile of the Media tab picked: item, image type and the picture's size.
        value["libraryTiles"] = GratisLibraryTile.debugPicks
        value["builtAt"] = store.builtAt?.timeIntervalSince1970
        value["lastAttempt"] = store.lastAttempt?.timeIntervalSince1970
        value["lastAttemptSeconds"] = store.lastAttemptSeconds
        value["lastFailure"] = store.lastFailure
        value["lastRowRead"] = store.lastRowRead?.timeIntervalSince1970

        if let snapshot = store.snapshot {
            value["fetchedAt"] = snapshot.fetchedAt.timeIntervalSince1970
            value["ageSeconds"] = Date.now.timeIntervalSince(snapshot.fetchedAt)
            value["isStale"] = store.isStale(snapshot)
            value["sections"] = snapshot.listed
            value["sectionKeys"] = snapshot.sections.map(\.key)
            value["failedSections"] = snapshot.failedKeys
            value["rows"] = snapshot.rows.map { row in
                [
                    "key": row.section.key,
                    "title": row.section.title,
                    "viewMode": row.section.viewMode ?? "",
                    "items": row.patches.count,
                    "types": Dictionary(
                        row.patches.map { ($0.value.type?.rawValue ?? "unknown", 1) },
                        uniquingKeysWith: +
                    ),
                ] as [String: Any]
            }
        }

        return value
    }

    private static func describeSpotlight() -> [String: Any] {
        let store = GratisSpotlightStore.shared

        var value: [String: Any] = ["found": store.spotlight != nil]

        // Whether the set of rows on screen was drawn with the banner.
        if let choice = GratisHomeStore.shared.bannerChoice {
            value["drawnWithRows"] = choice.spotlight != nil
            value["choiceMadeForRowsFetchedAt"] = choice.fetchedAt.timeIntervalSince1970
        }

        value["lastAttempt"] = store.lastAttempt?.timeIntervalSince1970
        value["lastAttemptSeconds"] = store.lastAttemptSeconds
        value["lastFailure"] = store.lastFailure

        if let spotlight = store.spotlight {
            value["fetchedAt"] = spotlight.fetchedAt.timeIntervalSince1970
            // In the order the server sent them.
            value["listedIDs"] = spotlight.listedIDs
            value["drawnIDs"] = spotlight.items.compactMap(\.id)
            value["drawn"] = spotlight.items.map { item in
                [
                    "id": item.id ?? "",
                    "title": item.displayTitle,
                    "type": item.type?.rawValue ?? "",
                    "hasLogo": item.imageTags?["Logo"] != nil,
                    "hasOverview": item.overview?.isEmpty == false,
                ] as [String: Any]
            }
        }

        return value
    }

    /// What the banner trailer is doing. The trailer's address is never written,
    /// because it carries the account's token.
    private static func describeTrailer() -> [String: Any] {
        let trailer = GratisBannerTrailer.shared
        let now = Date.now

        var value: [String: Any] = [
            "phase": trailer.phase.rawValue,
            "isShowing": trailer.isShowing,
            "hasPlayer": trailer.player != nil,
            "autoplayAllowed": trailer.isAutoplayAllowed,
            "videoAutoplayEnabled": UIAccessibility.isVideoAutoplayEnabled,
            "reduceMotion": UIAccessibility.isReduceMotionEnabled,
            "knownTrailers": trailer.knownTrailers,
            // Seconds before this report, oldest first.
            "events": trailer.events.map { "\(String(format: "%.1f", now.timeIntervalSince($0.0)))s ago: \($0.1)" },
        ]

        value["selectedID"] = trailer.selectedID
        value["selectedTitle"] = trailer.selectedID == nil ? nil : trailer.selectedTitle
        value["hostID"] = trailer.hostID
        value["lastError"] = trailer.lastError

        if let selectedAt = trailer.selectedAt, let firstFrameAt = trailer.firstFrameAt {
            value["secondsFromFocusToFirstFrame"] = firstFrameAt.timeIntervalSince(selectedAt)
        }

        if let player = trailer.player {
            var playerValue: [String: Any] = [
                "rate": player.rate,
                "isMuted": player.isMuted,
                "volume": player.volume,
                "preventsDisplaySleep": player.preventsDisplaySleepDuringVideoPlayback,
                "allowsExternalPlayback": player.allowsExternalPlayback,
                "hasItem": player.currentItem != nil,
            ]

            if let item = player.currentItem {
                playerValue["seconds"] = item.currentTime().seconds
                playerValue["duration"] = item.duration.seconds.isFinite ? item.duration.seconds : -1
                playerValue["status"] = item.status.rawValue
                playerValue["width"] = Double(item.presentationSize.width)
                playerValue["height"] = Double(item.presentationSize.height)
                playerValue["soundTracks"] = item.tracks.count(where: { $0.assetTrack?.mediaType == .audio })
                playerValue["pictureTracks"] = item.tracks.count(where: { $0.assetTrack?.mediaType == .video })
            }

            value["player"] = playerValue
        }

        return value
    }

    private static func describe(_ group: any ContentGroup) -> [String: Any] {
        var value: [String: Any] = [
            "id": group.id,
            "type": "\(type(of: group))",
            "resolved": group._shouldBeResolved,
        ]

        if let row = group as? any GratisDebugHomeRow {
            value.merge(row.gratisDebugDescription) { _, new in new }
        }

        return value
    }

    // MARK: - Focus

    /// Where focus is: the focused item's kind, its frame on screen, and whether
    /// it is inside the page or on the tab menu.
    private static func describeFocus() -> [String: Any] {
        let now = Date.now

        // Seconds before this report, oldest first.
        var value: [String: Any] = [
            "notes": GratisHomeStore.shared.focusNotes.map { "\(String(format: "%.1f", now.timeIntervalSince($0.0)))s ago: \($0.1)" },
            "cardReturn": GratisHomeFocusReturn.shared.report,
        ]

        guard let window = keyWindow(), let system = UIFocusSystem.focusSystem(for: window) else { return value }
        guard let item = system.focusedItem else {
            value["item"] = "none"
            return value
        }

        value["item"] = "\(type(of: item))"

        if let space = item.parentFocusEnvironment?.focusItemContainer?.coordinateSpace {
            let frame = space.convert(item.frame, to: window)

            value["frame"] = [Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height)].map { $0.rounded() }
        }

        // True when focus is inside the page, false when it is on the tab menu.
        if let page = pageScrollView() {
            value["onPage"] = page.contains(item)
        }

        if let view = item as? UIView {
            var ancestors: [String] = []
            var parent = view.superview

            while let current = parent, ancestors.count < 12 {
                ancestors.append("\(type(of: current))")
                parent = current.superview
            }

            value["ancestors"] = ancestors
        }

        return value
    }

    private static func keyWindow() -> UIWindow? {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    // MARK: - Scroll

    static func move(_ command: String) {
        guard let scrollView = pageScrollView() else { return }

        let top = -scrollView.adjustedContentInset.top
        let bottom = max(top, scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height)
        let step = scrollView.bounds.height * 0.6
        var y = scrollView.contentOffset.y

        switch command {
        case "homeBannerNext":
            NotificationCenter.default.post(name: GratisBannerRow.debugMove, object: 1)
            return

        case "homeBannerPrev":
            NotificationCenter.default.post(name: GratisBannerRow.debugMove, object: -1)
            return

        case "homeTop":
            y = top

        case "homeDown":
            y += step

        case "homeUp":
            y -= step

        default:
            guard let index = Int(command.dropFirst("homeRow".count)) else { return }

            let rows = rowPositions(in: scrollView)

            guard rows.indices.contains(index) else { return }

            // Leave room for the row's title above its cards.
            y = rows[index] - 200
        }

        scrollView.setContentOffset(
            CGPoint(x: scrollView.contentOffset.x, y: min(max(y, top), bottom)),
            animated: false
        )
    }

    private static func describeScroll() -> [String: Any] {
        guard let scrollView = pageScrollView() else { return ["found": false] }

        return [
            "found": true,
            "offset": Double(scrollView.contentOffset.y),
            "top": Double(-scrollView.adjustedContentInset.top),
            "contentHeight": Double(scrollView.contentSize.height),
            "viewportHeight": Double(scrollView.bounds.height),
            "rows": rowPositions(in: scrollView).map { Double($0) },
        ]
    }

    /// The top of each row of cards, in page coordinates, top to bottom.
    private static func rowPositions(in scrollView: UIScrollView) -> [CGFloat] {
        var positions: [CGFloat] = []

        for row in scrollViews(in: scrollView) where row !== scrollView {
            let y = row.convert(row.bounds, to: scrollView).minY.rounded()

            if !positions.contains(y) {
                positions.append(y)
            }
        }

        return positions.sorted()
    }

    /// The scroll view that moves the page up and down. The largest one on screen
    /// whose content is taller than it is.
    private static func pageScrollView() -> UIScrollView? {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return nil }

        return scrollViews(in: window)
            .filter { $0.window != nil && !$0.isHidden && $0.contentSize.height > $0.bounds.height + 1 }
            .filter { $0.bounds.width >= window.bounds.width * 0.8 }
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        var found: [UIScrollView] = []

        if let scrollView = view as? UIScrollView {
            found.append(scrollView)
        }

        for subview in view.subviews {
            found += scrollViews(in: subview)
        }

        return found
    }
}

/// A row that can say what it shows.
@MainActor
protocol GratisDebugHomeRow {

    var gratisDebugDescription: [String: Any] { get }
}

extension GratisBannerContentGroup: GratisDebugHomeRow {

    var gratisDebugDescription: [String: Any] {
        [
            "title": "Banner",
            "shape": "banner",
            "cards": viewModel.items.count,
            "cardTitles": viewModel.items.map(\.displayTitle),
        ]
    }
}

extension PosterGroup: GratisDebugHomeRow {

    var gratisDebugDescription: [String: Any] {
        [
            "title": displayTitle,
            "shape": posterDisplayType.rawValue,
            "cards": viewModel.elements.count,
            "cardTitles": viewModel.elements.elements.map(\.displayTitle),
            "library": "\(Library.self)",
        ]
    }
}
#endif
