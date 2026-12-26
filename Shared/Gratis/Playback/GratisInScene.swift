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

    /// More people than this do not fit beside the controls, so the rest are counted.
    private static let maximumPeople = 5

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
        let shown = people.count > Self.maximumPeople ? Array(people.prefix(Self.maximumPeople - 1)) : people

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Capsule()
                    .fill(Color.gratisAcid)
                    .frame(width: 6, height: 26)

                Text(L10n.inScene)
                    .font(.system(size: 28, weight: .bold))
            }

            ForEach(shown, id: \.self) { person in
                row(person)
            }

            if shown.count < people.count {
                Text(L10n.inSceneMore(people.count - shown.count))
                    .font(.system(size: 24))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.leading, 96)
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 470, alignment: .leading)
        .background(Color.gratisInk.opacity(0.82), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    @ContentBuilder
    private func row(_ person: GratisInSceneTimeline.Person) -> some View {
        HStack(spacing: 20) {
            // Portraits are taller than the circle, and the face is in their upper half
            Color.clear
                .frame(width: 76, height: 76)
                .overlay(alignment: .top) {
                    PosterImage(item: poster(person), type: .portrait, size: .small)
                        .frame(width: 76, height: 114)
                }
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .font(.system(size: 28, weight: .semibold))

                if let role = person.role, role.isNotEmpty {
                    Text(role)
                        .font(.system(size: 24))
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
