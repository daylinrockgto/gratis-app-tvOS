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

/// The banner on top of the Gratis home page on iPhone and iPad. The same titles, in the same order, as the
/// banner on Apple TV and Android TV, one card for each, moved by swiping.
///
/// The card the row rests on has the acid outline, as the card with focus has on a television. While it is
/// on screen its trailer starts after three seconds, plays once inside the card and makes no sound. See
/// `GratisBannerTrailer`.
struct GratisPhoneBannerContentGroup: ContentGroup {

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
        GratisPhoneBannerRow(viewModel: viewModel)
    }
}

/// The sizes of the banner in the space it has.
///
/// Where there is width for it, the card has the shape of the television's, 8 to 3, with the text on the
/// left. An iPhone held upright, or an iPad window that narrow, is too narrow for text beside a picture, so
/// there the picture is on top and the text runs over its lower edge onto ink.
struct GratisPhoneBannerLayout: Equatable {

    let isStacked: Bool
    let cardSize: CGSize
    let pictureHeight: CGFloat
    let edge: CGFloat
    /// The space after the last card, so it can rest on the page margin like every other.
    let trailingEdge: CGFloat
    let logoSize: CGSize
    let textWidth: CGFloat
    let textPadding: CGFloat
    let factsSize: CGFloat
    let overviewSize: CGFloat

    static let spacing: CGFloat = 10
    static let cornerRadius: CGFloat = 14
    static let outlineWidth: CGFloat = 2.5
    /// Most trailers are widescreen inside a 16 to 9 file, with black bars above and below. The television's
    /// card is wide enough to crop them. The picture on top of a stacked card is not, so there the trailer is
    /// drawn this much larger, which takes bars of 2.39 to 1 off.
    static let trailerZoom: CGFloat = 1.35
    /// How much of the next card shows at the edge.
    private static let peek: CGFloat = 18
    /// The television's card is 800 wide in its own units, and every size on it is in proportion to that.
    private static let televisionWidth: CGFloat = 800

    init(container: CGSize, edge: CGFloat, isStacked: Bool) {
        let container = container.width > 0 ? container : CGSize(width: 390, height: 700)

        self.edge = edge
        self.isStacked = isStacked

        if isStacked {
            let width = max(200, container.width - edge - Self.spacing - Self.peek)

            cardSize = CGSize(width: width, height: (width * 1.08).rounded())
            pictureHeight = (width * 0.66).rounded()
            logoSize = CGSize(width: width * 0.68, height: width * 0.24)
            textPadding = 18
            textWidth = width - textPadding * 2
            factsSize = 12
            overviewSize = 15
        } else {
            // On an iPhone held sideways the card also has to fit between the bars.
            let widest = container.width - edge - Self.spacing - Self.peek
            let tallest = max(210, container.height * 0.62)
            let width = min(widest, tallest * 8 / 3)
            let scale = width / Self.televisionWidth

            cardSize = CGSize(width: width.rounded(), height: (width * 3 / 8).rounded())
            pictureHeight = cardSize.height
            logoSize = CGSize(width: 300 * scale, height: 96 * scale)
            textPadding = 28 * scale
            textWidth = 400 * scale
            factsSize = min(16, max(11, 13 * scale))
            overviewSize = min(18, max(12, 14 * scale))
        }

        trailingEdge = max(edge, container.width - edge - cardSize.width)
    }
}

struct GratisPhoneBannerRow: View {

    @AdaptiveLayout
    private var viewLayout

    @ObservedObject
    var viewModel: GratisBannerViewModel

    @ObservedObject
    private var trailer = GratisBannerTrailer.shared

    @Router
    private var router

    /// The place of the card at the page margin, from how far the row is scrolled.
    @State
    private var currentIndex = 0
    /// The cards are changing size, so how far the row is scrolled says nothing about the card.
    @State
    private var isResizing = false
    /// Most of the banner is on screen.
    @State
    private var isInView = true
    /// The home page is showing: not another tab, and nothing pushed over it.
    @State
    private var isPageShowing = false

    private var layout: GratisPhoneBannerLayout {
        GratisPhoneBannerLayout(
            container: viewLayout.size,
            edge: viewLayout.edgePadding,
            isStacked: viewLayout.isCompact
        )
    }

    private var currentItem: BaseItemDto? {
        viewModel.items[safe: currentIndex] ?? viewModel.items.first
    }

    @ContentBuilder
    var body: some View {
        ScrollViewReader { proxy in
            row
                .onChange(of: layout.cardSize) {
                    isResizing = true
                }
                .task(id: layout.cardSize) {
                    // The cards have another size once an iPad is turned or its window is resized, and the row
                    // would rest between two of them. It goes back to its card when the size has settled.
                    guard isResizing, await (try? Task.sleep(for: .milliseconds(400))) != nil else { return }

                    proxy.scrollTo(currentItem?.id, anchor: .leading)
                    isResizing = false
                }
        }
    }

    @ContentBuilder
    private var row: some View {
        let layout = layout

        ScrollView(.horizontal) {
            LazyHStack(spacing: GratisPhoneBannerLayout.spacing) {
                ForEach(viewModel.items, id: \.id) { item in
                    Button {
                        router.route(to: .item(item: item))
                    } label: {
                        GratisPhoneBannerCard(
                            item: item,
                            layout: layout,
                            isCurrent: item.id == currentItem?.id,
                            trailerPlayer: trailer.hostID != nil && trailer.hostID == item.id ? trailer.player : nil,
                            isTrailerShowing: trailer.isShowing && trailer.hostID == item.id
                        )
                    }
                    .buttonStyle(GratisPhoneCardButtonStyle())
                    .accessibilityLabel(item.displayTitle)
                    .accessibilityHint(item.gratisBannerFacts)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.leading, layout.edge, for: .scrollContent)
        .contentMargins(.trailing, layout.trailingEdge, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(height: layout.cardSize.height)
        .gratisRowArrows(step: layout.cardSize.width + GratisPhoneBannerLayout.spacing)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.x
        } action: { _, offset in
            guard !isResizing else { return }

            let index = Int((offset / (layout.cardSize.width + GratisPhoneBannerLayout.spacing)).rounded())

            currentIndex = min(max(0, index), max(0, viewModel.items.count - 1))
        }
        .onScrollVisibilityChange(threshold: 0.6) { isVisible in
            isInView = isVisible
            updateTrailer()
        }
        .onChange(of: currentItem?.id) {
            updateTrailer()
        }
        .onChange(of: trailer.resumeCount) {
            // The main player closed or the app came back. The card starts its three seconds again.
            updateTrailer()
        }
        .onAppear {
            isPageShowing = true
            updateTrailer()
        }
        .onDisappear {
            isPageShowing = false
            trailer.release(because: "the home page went away")
        }
    }

    private func updateTrailer() {
        guard isPageShowing else { return }

        if isInView, let currentItem {
            trailer.select(currentItem)
        } else {
            trailer.stop()
        }
    }
}

/// A card gives a little under the finger.
struct GratisPhoneCardButtonStyle: ButtonStyle {

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// One spotlight title: its backdrop, ink under the text, the title's logo or its name, a line of facts in
/// acid capitals and the start of the synopsis.
struct GratisPhoneBannerCard: View {

    let item: BaseItemDto
    let layout: GratisPhoneBannerLayout
    let isCurrent: Bool
    /// The trailer player, when this is the card it plays in.
    var trailerPlayer: AVPlayer?
    /// True once the trailer's first frame is drawn. The picture covers the still.
    var isTrailerShowing = false

    private var hasLogo: Bool {
        item.imageTags?[ImageType.logo.rawValue]?.isNotEmpty == true
    }

    private var pictureSize: CGSize {
        CGSize(width: layout.cardSize.width, height: layout.pictureHeight)
    }

    /// Beside the text the synopsis steps aside for the trailer, as on a television. Under the picture it
    /// is not in the way and stays.
    private var overviewOpacity: Double {
        isTrailerShowing && !layout.isStacked ? 0 : 1
    }

    @ContentBuilder
    private var name: some View {
        Text(item.displayTitle)
            .font(.system(size: layout.isStacked ? 26 : layout.overviewSize * 2, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.leading)
    }

    @ContentBuilder
    private var logo: some View {
        if hasLogo {
            ImageView(
                item.imageSource(
                    .logo,
                    itemID: item.id,
                    environment: ImageSourceOptions(maxWidth: layout.logoSize.width)
                )
            )
            .image { image in
                image
                    .aspectRatio(contentMode: .fit)
            }
            .placeholder { _ in
                EmptyView()
            }
            .failure {
                name
            }
            .frame(width: layout.logoSize.width, height: layout.logoSize.height, alignment: .bottomLeading)
        } else {
            name
        }
    }

    @ContentBuilder
    private var text: some View {
        VStack(alignment: .leading, spacing: 0) {
            logo

            Text(item.gratisBannerFacts)
                .font(.system(size: layout.factsSize, weight: .bold))
                .tracking(1)
                .foregroundStyle(Color.gratisAcid)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 10)

            if let overview = item.overview, overview.isNotEmpty {
                Text(overview)
                    .font(.system(size: layout.overviewSize))
                    .foregroundStyle(Color(red: 0.93, green: 0.95, blue: 0.91))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 6)
                    .opacity(overviewOpacity)
            }
        }
        .frame(width: layout.textWidth, alignment: .leading)
        .padding(.horizontal, layout.textPadding)
        .padding(.bottom, layout.isStacked ? 18 : layout.textPadding * 0.8)
    }

    @ContentBuilder
    private var picture: some View {
        ZStack {
            ImageView(
                item.imageSource(
                    .backdrop,
                    itemID: item.id,
                    // The backdrop is 16 to 9 and fills the height, so it is asked for that wide.
                    environment: ImageSourceOptions(maxWidth: max(pictureSize.width, pictureSize.height * 16 / 9))
                )
            )
            .failure {
                EmptyView()
            }
            .aspectRatio(contentMode: .fill)
            .frame(width: pictureSize.width, height: pictureSize.height)
            .clipped()

            // The trailer plays here, over the still and under the text.
            if let trailerPlayer, let id = item.id {
                GratisBannerTrailerView(player: trailerPlayer) {
                    GratisBannerTrailer.shared.didDrawFirstFrame(in: id)
                }
                .frame(width: pictureSize.width, height: pictureSize.height)
                .scaleEffect(layout.isStacked ? GratisPhoneBannerLayout.trailerZoom : 1)
                .clipped()
                .opacity(isTrailerShowing ? 1 : 0)
            }
        }
        .frame(width: pictureSize.width, height: pictureSize.height)
    }

    /// Ink under the text, so the logo and the words read on any picture.
    @ContentBuilder
    private var shade: some View {
        if layout.isStacked {
            LinearGradient(
                stops: [
                    .init(color: Color.gratisInk.opacity(0), location: 0.3),
                    .init(color: Color.gratisInk.opacity(0.75), location: 0.72),
                    .init(color: Color.gratisInk, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: pictureSize.width, height: pictureSize.height)
        } else {
            LinearGradient(
                stops: [
                    .init(color: Color.gratisInk.opacity(0.95), location: 0),
                    .init(color: Color.gratisInk.opacity(0.7), location: 0.5),
                    .init(color: Color.gratisInk.opacity(0), location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: pictureSize.width * 0.7, height: pictureSize.height)
        }
    }

    @ContentBuilder
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GratisPhoneBannerLayout.cornerRadius)

        ZStack(alignment: .topLeading) {
            Color.gratisInk

            picture

            shade
        }
        .frame(width: layout.cardSize.width, height: layout.cardSize.height, alignment: .topLeading)
        .overlay(alignment: .bottomLeading) {
            text
        }
        .clipShape(shape)
        .overlay {
            // Acid marks the card the row rests on, as it marks focus on a television. The others have a
            // hairline, because an ink card on an ink page has no edge of its own.
            shape
                .strokeBorder(
                    isCurrent ? Color.gratisAcid : Color.white.opacity(0.12),
                    lineWidth: isCurrent ? GratisPhoneBannerLayout.outlineWidth : 1
                )
        }
        .contentShape(shape)
        .animation(.easeOut(duration: 0.2), value: isCurrent)
        .animation(.easeInOut(duration: GratisBannerTrailer.fade), value: isTrailerShowing)
    }
}
