//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The round filter buttons beside a library grid on Apple TV, with their Liquid Glass drawn together.
///
/// Upstream's `CapsuleButtonStyle` puts each button's glass on an empty view behind the label. Each of the
/// eight buttons then has a glass of its own, and the render server draws every one into a buffer of its
/// own on every frame: 39 offscreen passes a frame on the Movies grid, about 13 ms of a 16.7 ms frame
/// (measured 2026-12-09). Seven of the 39 are the rest of the page.
///
/// Here the glass is put on the label itself, so the label is the glass's own content, and the column of
/// buttons sits in one `GlassEffectContainer`, which draws the glass of all its buttons in one pass. With
/// the glass on an empty view, the container drew its glass over the labels and the icons were hidden.
/// Every size, colour, scale, shadow and animation is upstream's, so the buttons look the same.
struct GratisFilterButtonStyle: ButtonStyle {

    @AdaptiveLayout
    private var viewLayout

    @Environment(\.controlSize)
    private var controlSize
    @Environment(\.isEnabled)
    private var isEnabled
    @Environment(\.isSelected)
    private var isSelected
    @Environment(\.isFocused)
    private var isFocused
    @Environment(\.font)
    private var font
    @Environment(\.isInGratisFilterGlassColumn)
    private var isInGlassColumn

    var selectionTint: Color = .white
    var focusTint: Color?
    var isSelectionActive: Bool = true
    var anchor: HorizontalEdge?

    private var metrics: CapsuleButtonStyle.CapsuleControlMetrics {
        CapsuleButtonStyle.CapsuleControlMetrics(controlSize, layout: viewLayout)
    }

    private var isHighlighted: Bool {
        isSelected || (isEnabled && isFocused)
    }

    private var highlightTint: Color {
        isEnabled && isFocused ? focusTint ?? selectionTint : selectionTint
    }

    private var foregroundStyle: AnyShapeStyle {
        isHighlighted ? AnyShapeStyle(highlightTint.overlayColor) : AnyShapeStyle(HierarchicalShapeStyle.primary)
    }

    private var focusShadow: Color {
        isEnabled && isFocused ? .black.opacity(0.5) : .clear
    }

    /// Upstream puts its focus shadow on the whole button. It falls from the label onto the white fill, which gives
    /// the focused button its soft grey shading, and twice onto the page below, once from the glass and once from
    /// the fill. In the column the container draws no shadow for a modifier after the glass, so the same three
    /// shadows are put on the label and the fill. Measured on 2026-12-15 against main, in the Simulator.
    private var hasColumnShadow: Bool {
        isInGlassColumn && isEnabled && isFocused
    }

    private var columnShadow: Color {
        hasColumnShadow ? .black.opacity(0.5) : .clear
    }

    private var highlightOpacity: Double {
        guard isHighlighted else { return 0 }

        return isFocused || isSelectionActive ? 1 : 0.8
    }

    /// Upstream draws a disabled button at half opacity. Inside the glass container an opacity here reaches
    /// neither the glass nor the label, so in the column `GratisFilterGlassColumn` draws it instead. The column's
    /// buttons are only ever disabled all together (upstream's `.secondary` focus role).
    private func opacity(isPressed: Bool) -> Double {
        if !isEnabled, !isInGlassColumn {
            return 0.5
        }

        if isPressed {
            return 0.6
        }

        return 1
    }

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font ?? metrics.font)
            .fontWeight(.semibold)
            .foregroundStyle(foregroundStyle)
            .symbolRenderingMode(.monochrome)
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, metrics.verticalPadding)
            .frame(minHeight: metrics.minimumHeight)
            .shadow(color: columnShadow, radius: 10)
            .clipShape(.capsule)
            .background {
                Capsule()
                    .fill(highlightTint)
                    .opacity(highlightOpacity)
                    .shadow(color: columnShadow, radius: 10)
                    .background {
                        // The second shadow, the one upstream's glass casts. Hidden under the fill above.
                        Capsule()
                            .fill(highlightTint)
                            .opacity(hasColumnShadow ? 1 : 0)
                            .shadow(color: columnShadow, radius: 10)
                    }
            }
            // Upstream scales the whole button, glass included, when it has focus. Inside the glass container a
            // scale after the glass grows the glass but only moves the label and the white fill, so a rim of glass
            // showed at the focused button's right end and bottom. Scaled here, the label and the fill grow about
            // their centre as upstream's do and cover the glass.
            .scaleEffect(isEnabled && isFocused ? 1.05 : 1)
            // Keep the glass configuration stable as focus and selection change.
            .backport
            .glassEffect(.regular.interactive(isEnabled), in: .capsule)
            .contentShape(.capsule)
            .opacity(opacity(isPressed: configuration.isPressed))
            .shadow(color: isInGlassColumn ? .clear : focusShadow, radius: 10)
            .animation(.linear(duration: 0.1), value: isFocused)
            .animation(.linear(duration: 0.1), value: isSelected)
            .animation(.linear(duration: 0.1), value: isSelectionActive)
            .animation(.linear(duration: 0.1), value: configuration.isPressed)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .frame(width: anchor == nil ? nil : metrics.minimumHeight, alignment: anchor == .leading ? .leading : .trailing)
    }
}

/// The column of filter buttons beside a library grid, in one `GlassEffectContainer`. See `GratisFilterButtonStyle`.
/// A spacing of zero keeps each button's glass its own shape, as before: the buttons never melt into each other.
///
/// Upstream keeps the column disabled until a card has had focus, and draws each disabled button at half opacity,
/// glass and icon. The container draws its buttons' glass and labels itself, so the half opacity is put on the
/// container, where it reaches both.
struct GratisFilterGlassColumn<Content: View>: View {

    @Environment(\.isEnabled)
    private var isEnabled

    @ContentBuilder
    let content: () -> Content

    @ContentBuilder
    var body: some View {
        GlassEffectContainer(spacing: 0) {
            content()
                .environment(\.isInGratisFilterGlassColumn, true)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }
}

extension EnvironmentValues {

    /// Set inside `GratisFilterGlassColumn`, which draws its disabled buttons' half opacity itself.
    @Entry
    var isInGratisFilterGlassColumn = false
}
