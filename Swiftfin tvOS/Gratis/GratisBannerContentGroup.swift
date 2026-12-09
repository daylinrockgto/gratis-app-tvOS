//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import AVFoundation
import JellyfinAPI
import SwiftUI

/// The banner on top of the Gratis home page. A row of wide cards, one for each
/// title on the server's Gratis Spotlight list, in the order the server sent.
/// The card focus rests on plays its trailer. See `GratisBannerTrailer`.
struct GratisBannerContentGroup: ContentGroup {

    let id = "gratis-home-banner"
    let viewModel: GratisBannerViewModel

    var _shouldBeResolved: Bool {
        viewModel.items.isNotEmpty
    }

    init(items: [BaseItemDto]) {
        self.viewModel = GratisBannerViewModel(items: items)
    }

    @ContentBuilder
    func body(with viewModel: GratisBannerViewModel) -> some View {
        GratisBannerRow(viewModel: viewModel)
    }
}

/// The banner's titles do not change while the app runs, so a refresh does nothing.
final class GratisBannerViewModel: ViewModel, WithRefresh {

    let items: [BaseItemDto]

    init(items: [BaseItemDto]) {
        self.items = items

        super.init()
    }

    func refresh() {}

    func refresh() async {}
}

enum GratisBannerLayout {

    /// 8 to 3, the shape of the Android TV banner card. On a 1920 wide screen the
    /// next card shows at the edge.
    static let cardSize = CGSize(width: 1600, height: 600)
    static let cornerRadius: CGFloat = 20
    static let spacing: CGFloat = 40
    static let outlineWidth: CGFloat = 6
    /// How much the focused card grows.
    static let focusScale: CGFloat = 1.03
    /// Room around the row for the focused card to grow into.
    static let verticalPadding: CGFloat = 30
    static let textWidth: CGFloat = 800
    static let logoSize = CGSize(width: 600, height: 190)
    /// Where the left edge of the card with focus rests, before it grows. The page's own margin on Apple TV.
    static let pageMargin: CGFloat = 60
    /// The space after the last card, so the last card can rest on the page margin like every other:
    /// the screen's 1920 points less the margin and one card.
    static let roomAfterLastCard: CGFloat = 1920 - pageMargin - cardSize.width
}

struct GratisBannerRow: View {

    @FocusState
    private var focusedID: String?

    @ObservedObject
    var viewModel: GratisBannerViewModel

    @ObservedObject
    private var trailer = GratisBannerTrailer.shared

    /// Gives focus back to the banner card a film was started from.
    @ObservedObject
    private var focusReturn = GratisHomeFocusReturn.shared

    @Router
    private var router

    @State
    private var leaveCheck: Task<Void, Never>?

    @ContentBuilder
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: GratisBannerLayout.spacing) {
                ForEach(viewModel.items, id: \.id) { item in
                    Button {
                        router.route(to: .item(item: item))
                    } label: {
                        GratisBannerCard(
                            item: item,
                            isFocused: focusedID != nil && focusedID == item.id,
                            trailerPlayer: trailer.hostID != nil && trailer.hostID == item.id ? trailer.player : nil,
                            isTrailerShowing: trailer.isShowing && trailer.hostID == item.id
                        )
                    }
                    .buttonStyle(GratisBannerButtonStyle())
                    .focused($focusedID, equals: item.id)
                    .accessibilityLabel(item.displayTitle)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, GratisBannerLayout.verticalPadding)
            .padding(.trailing, GratisBannerLayout.roomAfterLastCard)
        }
        // The card with focus always comes to rest with its left edge on the page margin, whichever way
        // focus came from. The row itself starts on the margin and is not clipped, and the room after the
        // last card lets it reach the margin too. Content margins are not used for this: inside the home
        // page's focus scope they were handed to the page's own scroll view, which slid the page sideways.
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
        .scrollIndicators(.hidden)
        .padding(.leading, GratisBannerLayout.pageMargin)
        .focusSection()
        .onChange(of: focusedID) { oldValue, newValue in
            focusChanged(to: newValue)

            if let oldValue {
                focusReturn.lost(.banner(oldValue))
            }

            if let newValue {
                let title = viewModel.items.first { $0.id == newValue }?.displayTitle
                focusReturn.took(.banner(newValue), title: title ?? "a banner card")
            }
        }
        .onChange(of: focusReturn.request) { _, request in
            guard case let .banner(id) = request?.card, viewModel.items.contains(where: { $0.id == id }) else { return }

            focusedID = id
        }
        .onChange(of: trailer.resumeCount) {
            // The main player closed or the app came back. A card that kept focus
            // starts its three seconds again.
            focusChanged(to: focusedID)
        }
        .onAppear {
            // For the debug report: when the banner was drawn, against when focus reached it.
            GratisHomeStore.shared.noteFocus("the banner is drawn")
            takeFocusIfJustJoined()
        }
        .onDisappear {
            leaveCheck?.cancel()
            trailer.release(because: "the home page went away")
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: GratisBannerRow.debugMove)) { notification in
            debugMove(by: notification.object as? Int ?? 0)
        }
        #endif
    }

    private func focusChanged(to id: String?) {
        leaveCheck?.cancel()

        if let id, let item = viewModel.items.first(where: { $0.id == id }) {
            trailer.select(item)
            return
        }

        // No banner card has focus. That is either the viewer moving to another row
        // or focus being nowhere for a moment while rows load or rebuild. Only the
        // first stops the trailer, so wait until focus is somewhere.
        leaveCheck = Task { @MainActor in
            for _ in 0 ..< 240 {
                try? await Task.sleep(for: .milliseconds(250))

                guard !Task.isCancelled, focusedID == nil else { return }

                if Self.isFocusSomewhere {
                    trailer.stop()
                    return
                }
            }
        }
    }

    /// The banner was left out of the first rows because its list was late, and
    /// has now joined at a refresh. Focus goes to its first card.
    private func takeFocusIfJustJoined() {
        guard GratisHomeStore.shared.takeBannerJoined(), let first = viewModel.items.first?.id else { return }

        Task { @MainActor in
            // tvOS only takes this once the new rows have settled and focus is
            // back on the page.
            for _ in 0 ..< 8 {
                try? await Task.sleep(for: .milliseconds(250))

                guard focusedID == nil else { return }

                focusedID = first
            }
        }
    }

    /// True when the focus engine has a focused item, anywhere in the app.
    private static var isFocusSomewhere: Bool {
        UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { UIFocusSystem.focusSystem(for: $0)?.focusedItem != nil }
    }

    #if DEBUG
    /// Posted by the debug remote with a step as its object. Moves focus along the
    /// banner, which the Simulator used for checks has no remote to do.
    static let debugMove = Notification.Name("GratisDebugBannerMove")

    private func debugMove(by step: Int) {
        let ids = viewModel.items.compactMap(\.id)

        guard ids.isNotEmpty else { return }

        let current = focusedID.flatMap { ids.firstIndex(of: $0) } ?? 0

        focusedID = ids[min(max(current + step, 0), ids.count - 1)]
    }
    #endif
}

/// Draws the card and nothing else. The card shows its own focus.
private struct GratisBannerButtonStyle: ButtonStyle {

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// One spotlight title: its backdrop, an ink fade on the left, the title's logo or
/// its name, a line of facts in acid capitals and the start of the synopsis.
struct GratisBannerCard: View {

    let item: BaseItemDto
    let isFocused: Bool
    /// The trailer player, when this is the card it plays in.
    var trailerPlayer: AVPlayer?
    /// True once the trailer's first frame is drawn. The picture covers the still
    /// and the synopsis steps aside. The logo and the facts stay.
    var isTrailerShowing = false

    private var hasLogo: Bool {
        item.imageTags?[ImageType.logo.rawValue]?.isNotEmpty == true
    }

    /// Year, star rating, age rating and two genres.
    private var facts: String {
        let genres = (item.genres ?? []).prefix(2).joined(separator: " · ")

        return [
            item.productionYear.map { "\($0)" },
            item.communityRating.map { "★ " + String(format: "%.1f", $0) },
            item.officialRating,
            genres.isEmpty ? nil : genres,
        ]
            .compactMap(\.self)
            .joined(separator: "   ")
            .uppercased()
    }

    @ContentBuilder
    private var name: some View {
        Text(item.displayTitle)
            .font(.title2)
            .fontWeight(.bold)
            .foregroundStyle(.white)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
    }

    @ContentBuilder
    private var logo: some View {
        if hasLogo {
            ImageView(
                item.imageSource(
                    .logo,
                    itemID: item.id,
                    environment: ImageSourceOptions(maxHeight: GratisBannerLayout.logoSize.height)
                )
            )
            .image { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
            .placeholder { _ in
                EmptyView()
            }
            .failure {
                name
            }
            .frame(
                maxWidth: GratisBannerLayout.logoSize.width,
                maxHeight: GratisBannerLayout.logoSize.height,
                alignment: .bottomLeading
            )
        } else {
            name
        }
    }

    @ContentBuilder
    private var text: some View {
        VStack(alignment: .leading, spacing: 0) {
            logo

            Text(facts)
                .font(.caption)
                .fontWeight(.bold)
                .tracking(2)
                .foregroundStyle(Color.gratisAcid)
                .lineLimit(1)
                .padding(.top, 20)

            if let overview = item.overview, overview.isNotEmpty {
                Text(overview)
                    .font(.body)
                    .foregroundStyle(Color(red: 0.93, green: 0.95, blue: 0.91))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 12)
                    .opacity(isTrailerShowing ? 0 : 1)
            }
        }
        .frame(width: GratisBannerLayout.textWidth, alignment: .leading)
        .padding(.leading, 56)
        .padding(.bottom, 44)
    }

    @ContentBuilder
    var body: some View {
        let size = GratisBannerLayout.cardSize
        let shape = RoundedRectangle(cornerRadius: GratisBannerLayout.cornerRadius)

        ZStack(alignment: .bottomLeading) {
            Color.gratisInk

            ImageView(
                item.imageSource(
                    .backdrop,
                    itemID: item.id,
                    environment: ImageSourceOptions(maxWidth: size.width)
                )
            )
            .failure {
                EmptyView()
            }
            .aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height)
            .clipped()

            // The trailer plays here, over the still and under the text.
            if let trailerPlayer, let id = item.id {
                GratisBannerTrailerView(player: trailerPlayer) {
                    GratisBannerTrailer.shared.didDrawFirstFrame(in: id)
                }
                .frame(width: size.width, height: size.height)
                .clipped()
                .opacity(isTrailerShowing ? 1 : 0)
            }

            // Ink on the left so the logo and text read on any backdrop.
            LinearGradient(
                stops: [
                    .init(color: Color.gratisInk.opacity(0.95), location: 0),
                    .init(color: Color.gratisInk.opacity(0.7), location: 0.5),
                    .init(color: Color.gratisInk.opacity(0), location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: size.width * 0.7, height: size.height)
            .opacity(GratisDraws.bannerFade.isOn ? 1 : 0)

            if GratisDraws.bannerText.isOn {
                text
            }
        }
        .frame(width: size.width, height: size.height)
        .if(GratisDraws.bannerClip.isOn) { $0.clipShape(shape) }
        .overlay {
            // Acid marks focus everywhere in Gratis.
            if GratisDraws.bannerOutline.isOn {
                shape
                    .strokeBorder(Color.gratisAcid, lineWidth: GratisBannerLayout.outlineWidth)
                    .opacity(isFocused ? 1 : 0)
            }
        }
        .scaleEffect(isFocused ? GratisBannerLayout.focusScale : 1)
        .if(GratisDraws.bannerShadow.isOn) { $0.shadow(color: .black.opacity(isFocused ? 0.5 : 0), radius: 30, y: 20) }
        .animation(.easeOut(duration: 0.2), value: isFocused)
        .animation(.easeInOut(duration: GratisBannerTrailer.fade), value: isTrailerShowing)
    }
}
