//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Get
import JellyfinAPI
import SwiftUI

/// Who is on screen and when in one title. The X-Ray plugin on the server works it out from the video.
///
/// The shape follows the plugin's API, `/XRay/Items/{mediaSourceId}`. The decoding is based on
/// the `xray` branch of jobinlawrance/Swiftfin.
struct GratisInSceneTimeline: Decodable, Equatable, Sendable {

    struct Person: Decodable, Equatable, Hashable, Sendable {

        let id: String?
        let name: String
        let role: String?

        enum CodingKeys: String, CodingKey {

            case id = "Id"
            case name = "Name"
            case role = "Role"
        }
    }

    struct Scene: Decodable, Equatable, Sendable {

        let start: Double
        let end: Double

        /// Positions in `people`.
        let people: [Int]

        enum CodingKeys: String, CodingKey {

            case start = "Start"
            case end = "End"
            case people = "People"
        }
    }

    let people: [Person]
    let scenes: [Scene]

    enum CodingKeys: String, CodingKey {

        case people = "People"
        case scenes = "Scenes"
    }

    /// Everybody on screen at a position, in billing order. Nobody between scenes, as during credits.
    func people(at position: Duration) -> [Person] {
        let seconds = position / .seconds(1)

        guard let scene = scenes.first(where: { seconds >= $0.start && seconds < $0.end }) else { return [] }

        return scene.people.compactMap { people.indices.contains($0) ? people[$0] : nil }
    }

    /// `nil` is normal: the server has not looked at this title yet, or it does not have the plugin.
    static func load(mediaSourceID: String, client: JellyfinClient) async -> GratisInSceneTimeline? {
        let request = Request<Data>(path: "/XRay/Items/\(mediaSourceID)", method: .get)

        guard let data = try? await client.send(request).value else { return nil }

        return try? JSONDecoder().decode(GratisInSceneTimeline.self, from: data)
    }
}

/// The list of who is on screen, drawn beside the player controls while they are up.
/// It never takes focus or touches, so every press does what it did before.
struct GratisInScene: View {

    /// Sizes for a screen across the room, on a desk and in a hand. A phone on its side has little
    /// height, so there the list has to end above the progress bar.
    private struct Metrics {

        /// More people than this do not fit beside the controls, so the rest are counted.
        let maximumPeople: Int
        let width: CGFloat
        let portrait: CGFloat
        let title: CGFloat
        let detail: CGFloat
        let spacing: CGFloat
        let padding: CGFloat

        static let television = Metrics(
            maximumPeople: 5,
            width: 470,
            portrait: 76,
            title: 28,
            detail: 24,
            spacing: 16,
            padding: 24
        )
        static let tablet = Metrics(
            maximumPeople: 5,
            width: 250,
            portrait: 42,
            title: 15,
            detail: 13,
            spacing: 9,
            padding: 13
        )
        static let phone = Metrics(
            maximumPeople: 5,
            width: 190,
            portrait: 32,
            title: 13,
            detail: 11,
            spacing: 7,
            padding: 10
        )
        static let phoneOnItsSide = Metrics(
            maximumPeople: 4,
            width: 176,
            portrait: 26,
            title: 12,
            detail: 10,
            spacing: 5,
            padding: 8
        )
    }

    #if os(iOS)
    @Environment(\.horizontalSizeClass)
    private var horizontalSizeClass
    @Environment(\.verticalSizeClass)
    private var verticalSizeClass
    #endif

    @Environment(VideoPlayer.ViewState.self)
    private var viewState
    @Environment(MediaSession.self)
    private var mediaSession

    @State
    private var timeline: GratisInSceneTimeline?

    private var mediaSourceID: String? {
        guard let item = mediaSession.playbackItem,
              item.baseItem.mediaType != .audio,
              !item.baseItem.isLiveStream else { return nil }

        return item.mediaSource.id
    }

    private var metrics: Metrics {
        #if os(tvOS)
        .television
        #else
        if verticalSizeClass == .compact {
            .phoneOnItsSide
        } else if horizontalSizeClass == .regular {
            .tablet
        } else {
            .phone
        }
        #endif
    }

    private var isShown: Bool {
        viewState.presentation == .controls && !viewState.isPresentingSupplement && !viewState.isScrubbing
    }

    private var people: [GratisInSceneTimeline.Person] {
        guard isShown, let timeline else { return [] }

        return timeline.people(at: mediaSession.seconds)
    }

    @ContentBuilder
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear

            if people.isNotEmpty {
                panel(people)
                    .transition(.opacity.combined(with: .offset(x: -24)))
            }
        }
        .animation(.easeOut(duration: 0.25), value: people)
        .allowsHitTesting(false)
        .task(id: mediaSourceID) {
            timeline = nil

            guard let mediaSourceID else { return }

            let loaded = await GratisInSceneTimeline.load(mediaSourceID: mediaSourceID, client: mediaSession.userSession.client)

            guard !Task.isCancelled else { return }

            timeline = loaded
        }
    }

    @ContentBuilder
    private func panel(_ people: [GratisInSceneTimeline.Person]) -> some View {
        let metrics = metrics
        let shown = people.count > metrics.maximumPeople ? Array(people.prefix(metrics.maximumPeople - 1)) : people

        VStack(alignment: .leading, spacing: metrics.spacing) {
            HStack(spacing: metrics.title / 2) {
                Capsule()
                    .fill(Color.gratisAcid)
                    .frame(width: metrics.title / 4.5, height: metrics.title - 2)

                Text(L10n.inScene)
                    .font(.system(size: metrics.title, weight: .bold))
            }

            ForEach(shown, id: \.self) { person in
                row(person, metrics: metrics)
            }

            if shown.count < people.count {
                Text(L10n.inSceneMore(people.count - shown.count))
                    .font(.system(size: metrics.detail))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.leading, metrics.portrait * 1.26)
            }
        }
        .foregroundStyle(.white)
        .padding(metrics.padding)
        .frame(width: metrics.width, alignment: .leading)
        .background(Color.gratisInk.opacity(0.82), in: RoundedRectangle(cornerRadius: metrics.padding))
        .overlay {
            RoundedRectangle(cornerRadius: metrics.padding)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    @ContentBuilder
    private func row(_ person: GratisInSceneTimeline.Person, metrics: Metrics) -> some View {
        HStack(spacing: metrics.portrait * 0.26) {
            // Portraits are taller than the circle, and the face is in their upper half
            Color.clear
                .frame(width: metrics.portrait, height: metrics.portrait)
                .overlay(alignment: .top) {
                    PosterImage(item: poster(person), type: .portrait, size: .small)
                        .frame(width: metrics.portrait, height: metrics.portrait * 1.5)
                }
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: metrics.title / 14) {
                Text(person.name)
                    .font(.system(size: metrics.title, weight: .semibold))

                if let role = person.role, role.isNotEmpty {
                    Text(role)
                        .font(.system(size: metrics.detail))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
            .lineLimit(1)
        }
    }

    /// The cast entry carries the tag of the portrait, so it is used where there is one.
    private func poster(_ person: GratisInSceneTimeline.Person) -> BaseItemPerson {
        mediaSession.playbackItem?.baseItem.people?.first { $0.id != nil && $0.id == person.id }
            ?? BaseItemPerson(id: person.id, name: person.name, role: person.role, type: .actor)
    }
}
