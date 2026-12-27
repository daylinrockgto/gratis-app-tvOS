//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension VideoPlayer {

    struct OverlayActions: View {

        @AdaptiveLayout
        private var viewLayout

        @Environment(ViewState.self)
        private var viewState

        @FocusState
        private var focusedAction: String?

        @State
        private var offsets: [ViewState.OverlayAction.ID: CGFloat] = [:]

        // Gratis: `true` for the copy the Apple TV controls draw above themselves during a pause.
        private let gratisIsAboveControls: Bool

        init(gratisIsAboveControls: Bool = false) {
            self.gratisIsAboveControls = gratisIsAboveControls
        }

        // Gratis: each copy has its own focus name.
        private func focusID(_ action: ViewState.OverlayAction) -> String {
            viewState.gratisSkipFocusID(action.id, aboveControls: gratisIsAboveControls)
        }

        private var actions: [ViewState.OverlayAction] {
            // Gratis: only one copy draws the button at a time.
            guard viewState.gratisDrawsSkipAboveControls == gratisIsAboveControls else { return [] }

            return viewState.visibleElements.contains(.overlayActions) ? viewState.overlayActions : []
        }

        @ContentBuilder
        var body: some View {
            ViewThatFits(in: .horizontal) {
                buttons(axis: .horizontal)
                #if os(tvOS)
                ScrollView(.horizontal) {
                    buttons(axis: .horizontal)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .fixedSize(horizontal: false, vertical: true)
                #else
                buttons(axis: .vertical)
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            #if os(tvOS)
            .focusSection()
            .onMoveCommand { direction in
                if direction == .left || direction == .right,
                   let action = actions.first(where: { focusID($0) == focusedAction }) {
                    // Gratis: while the picture plays, Left and Right jump and the button stays.
                    if viewState.gratisArrowsJumpPastSkip {
                        viewState.containerView?.gratisJump(direction == .left ? .leftArrow : .rightArrow)
                    } else {
                        dismissOverlayAction(action, towards: direction == .left ? .left : .right)
                    }
                } else if viewState.presentation == .hidden, direction == .up || direction == .down {
                    viewState.showControls()
                }
            }
            .onChange(of: actions.map(\.id), initial: true) { oldIDs, _ in
                viewState.updateOverlayActionFocus(previousIDs: oldIDs)
            }
            .onChange(of: viewState.presentation) {
                viewState.updateOverlayActionFocus()
            }
            .onChange(of: viewState.isPresentingCloseConfirmation) {
                if !viewState.isPresentingCloseConfirmation {
                    viewState.updateOverlayActionFocus()
                }
            }
            #endif
        }

        @ContentBuilder
        private func buttons(axis: Axis) -> some View {
            let layout = axis == .horizontal
                ? AnyLayout(HStackLayout(spacing: viewLayout.isLarge ? 24 : 12))
                : AnyLayout(VStackLayout(alignment: .trailing, spacing: 12))

            layout {
                ForEach(actions) { action in
                    Button {
                        viewState.performOverlayAction(action.id)
                    } label: {
                        if let systemImage = action.button.systemImage {
                            Label(action.button.title, systemImage: systemImage)
                        } else {
                            Text(action.button.title)
                        }
                    }
                    .buttonStyle(OverlayActionButtonStyle())
                    .coordinatedFocus(focusID(action), selection: $focusedAction)
                    .offset(x: offsets[action.id] ?? 0)
                    .opacity(1 - min(abs(offsets[action.id] ?? 0) / 60, 1))
                    #if os(iOS)
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in
                                offsets[action.id] = value.translation.width
                            }
                            .onEnded { value in
                                if abs(value.predictedEndTranslation.width) > 120 {
                                    dismissOverlayAction(action, towards: value.predictedEndTranslation.width < 0 ? .left : .right)
                                } else {
                                    withAnimation(.spring(duration: 0.3)) {
                                        offsets[action.id] = 0
                                    }
                                }
                            }
                    )
                    #endif
                }
            }
        }

        private func dismissOverlayAction(_ action: ViewState.OverlayAction, towards direction: Direction) {
            withAnimation(.easeOut(duration: 0.25)) {
                offsets[action.id] = direction == .left ? -60 : 60
            } completion: {
                viewState.dismissOverlayAction(action.id)
                offsets[action.id] = nil
            }
        }
    }

    private struct OverlayActionButtonStyle: ButtonStyle {

        @AdaptiveLayout
        private var viewLayout

        @Environment(\.isFocused)
        private var isFocused
        @Environment(\.isEnabled)
        private var isEnabled
        @Environment(\.accessibilityReduceMotion)
        private var reduceMotion

        @ContentBuilder
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.headline)
                .fontWeight(.semibold)
                // Gratis: ink on acid while focused, so it is clear that Select will skip.
                .foregroundStyle(Color.gratisInk)
                .symbolRenderingMode(.monochrome)
                .padding(.horizontal, viewLayout.isLarge ? 28 : 20)
                .padding(.vertical, viewLayout.isLarge ? 16 : 10)
                .frame(minHeight: 44)
                .background(isFocused ? Color.gratisAcid : .gratisHighlight, in: Capsule())
                .contentShape(Capsule())
                .scaleEffect(isFocused && !reduceMotion ? 1.08 : 1)
                .shadow(color: .black.opacity(isFocused ? 0.5 : 0.2), radius: isFocused ? 12 : 4)
                .opacity(isEnabled ? (configuration.isPressed ? 0.65 : 1) : 0.5)
                .animation(.easeOut(duration: 0.15), value: isFocused)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}
