//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI
import SwiftUI

/// What a home card shows on its picture and under it, for a page that draws its own cards.
///
/// Worked out the way the SwiftUI card works it out: the label as `BaseItemDtoPosterLabel`, the marks as
/// `PosterIndicatorsOverlay`, the spoken label as `posterAccessibility`. A card that is not a Jellyfin item
/// shows its title only.
struct GratisHomeCardLook: Hashable {

    /// The mark in the top trailing corner of a title not watched yet.
    enum Unplayed: Hashable {

        /// The acid corner.
        case corner
        /// How many episodes are not watched yet.
        case count(Int)
    }

    /// A mark in the bottom trailing corner, in the SwiftUI card's order.
    enum Mark: Hashable {

        case recording
        case favorite
        case played
    }

    struct Progress: Hashable {

        /// The time left, as the SwiftUI card writes it.
        let label: String
        /// From 0 to 1.
        let fraction: Double
    }

    /// The title line, or nil when the settings hide titles.
    var title: String?
    /// The line under the title: the episode and a chosen detail, or a programme's times.
    var subtitle: String?
    var unplayed: Unplayed?
    var progress: Progress?
    var marks: [Mark] = []
    /// The symbol shown while there is no picture.
    var systemImage = "film"
    var accessibilityLabel: String
    var accessibilityValue = ""
}

extension GratisHomeCardLook {

    /// - Parameters:
    ///   - isInResume: the card is in Continue Watching, where a watched mark is not shown.
    ///   - row: the id of the card's row.
    @MainActor
    init(_ element: some Poster, configuration: PosterConfiguration, isInResume: Bool, row: String) {
        let accessibility = element.posterAccessibility(configuration: configuration)
        accessibilityLabel = accessibility.label
        accessibilityValue = accessibility.value

        guard let item = (element as? ItemEntry)?.snapshot ?? (element as? BaseItemDto) else {
            title = element.displayTitle
            return
        }

        systemImage = item.systemImage
        title = Self.isTitleShown(item, configuration: configuration) ? item.displayTitle : nil
        subtitle = Self.subtitle(item, configuration: configuration)

        #if DEBUG
        if let marked = GratisDebugCardMarks.shared.marked(item, row: row) {
            setMarks(marked.item, configuration: marked.configuration, isInResume: isInResume)
            return
        }
        #endif

        setMarks(item, configuration: configuration, isInResume: isInResume)
    }

    private mutating func setMarks(_ item: BaseItemDto, configuration: PosterConfiguration, isInResume: Bool) {
        let indicators = configuration.indicators
        let position = item.userData?.playbackPositionTicks ?? 0
        let isPlayable = item.canBePlayed && !item.isLiveStream

        if indicators.contains(.unplayed), isPlayable, item.userData?.isPlayed == false, position == 0 {
            let count = configuration.unplayedStyle == .count ? item.userData?.unplayedItemCount : nil

            if let count, count > 0 {
                unplayed = .count(count)
            } else {
                unplayed = .corner
            }
        }

        if indicators.contains(.progress), let label = item.progressLabel {
            let fraction = item.progressPercentage ?? 0
            progress = Progress(label: label, fraction: fraction.isFinite ? min(max(fraction, 0), 1) : 0)
        }

        if item.isRecording {
            marks.append(.recording)
        }

        if indicators.contains(.favorited), item.userData?.isFavorite == true {
            marks.append(.favorite)
        }

        if indicators.contains(.played), isPlayable, item.userData?.isPlayed == true, !isInResume, position == 0 {
            marks.append(.played)
        }
    }

    private static func isTitleShown(_ item: BaseItemDto, configuration: PosterConfiguration) -> Bool {
        switch item.type {
        case .audio, .audioBook, .book, .boxSet, .episode, .liveTvProgram, .movie, .musicAlbum, .musicVideo,
             .photo, .photoAlbum, .playlist, .program, .recording, .season, .series, .trailer, .tvProgram, .video:
            configuration.isTitlePresented
        default:
            true
        }
    }

    /// The words of the line under the title, joined with the dot the SwiftUI card draws between them.
    private static func subtitle(_ item: BaseItemDto, configuration: PosterConfiguration) -> String? {
        let parts: [String]

        if item.type == .program || item.type == .liveTvProgram || item.type == .tvProgram {
            parts = [programTimes(item)]
        } else {
            let episode = item.type == .episode ? item.seasonEpisodeLabel ?? item.episodeLocator : nil
            let detail = item.posterSubtitle(using: configuration.subtitleField)
                .flatMap { item.extraType != nil || $0 != item.displayTitle ? $0 : nil }

            parts = [episode, detail].compactMap(\.self)
        }

        return parts.isEmpty ? nil : parts.joined(separator: " \u{2022} ")
    }

    private static func programTimes(_ item: BaseItemDto) -> String {
        guard let start = item.startDate else { return .emptyRuntime }

        let startText = Calendar.current.isDateInToday(start)
            ? start.formatted(date: .omitted, time: .shortened)
            : start.formatted(.dateTime.weekday(.abbreviated).hour().minute())

        guard let end = item.endDate else { return startText }

        return "\(startText) - \(end.formatted(date: .omitted, time: .shortened))"
    }
}
