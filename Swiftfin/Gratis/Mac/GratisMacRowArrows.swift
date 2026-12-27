//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI

/// See `gratisRowArrows` in `GratisPointer.swift`.
struct GratisMacRowArrows: ViewModifier {

    let step: CGFloat?

    @State
    private var isPointerOver = false
    @State
    private var row = GratisMacRow()

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .background {
                RowReader(row: row)
            }
            .overlay {
                HStack {
                    if isPointerOver, row.canGoBack {
                        ArrowButton(systemName: "chevron.left", title: L10n.previous) { row.turn(forward: false, step: step) }
                    }

                    Spacer()

                    if isPointerOver, row.canGoForward {
                        ArrowButton(systemName: "chevron.right", title: L10n.next) { row.turn(forward: true, step: step) }
                    }
                }
                .padding(.horizontal, 10)
                .animation(.easeOut(duration: 0.15), value: isPointerOver)
            }
            .onHover { isPointerOver = $0 }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: GratisMacRow.debugPointer)) { note in
                isPointerOver = (note.object as? Bool) ?? false
            }
            #endif
    }

    private struct ArrowButton: View {

        let systemName: String
        let title: String
        let action: () -> Void

        @State
        private var isPointerOver = false

        @ContentBuilder
        var body: some View {
            Button(action: action) {
                Image(systemName: systemName)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(isPointerOver ? Color.gratisInk : .white)
                    .frame(width: 44, height: 44)
                    .background(isPointerOver ? Color.gratisAcid : Color.gratisInk.opacity(0.85), in: .circle)
                    .overlay {
                        Circle()
                            .strokeBorder(.white.opacity(isPointerOver ? 0 : 0.25))
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .onHover { isPointerOver = $0 }
            .transition(.opacity)
        }
    }

    private struct RowReader: UIViewRepresentable {

        let row: GratisMacRow

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            row.reader = view

            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            row.reader = view
            row.findScrollView()
        }
    }
}

/// The scroll view behind a row of cards, whether SwiftUI or the row package made it.
@MainActor
@Observable
final class GratisMacRow {

    #if DEBUG
    /// The debug driver cannot move a pointer inside UIKit. It says that one is over every row.
    static let debugPointer = Notification.Name("GratisMacRowDebugPointer")
    #endif

    private(set) var canGoBack = false
    private(set) var canGoForward = false

    @ObservationIgnored
    weak var reader: UIView?
    @ObservationIgnored
    private weak var scrollView: UIScrollView?
    @ObservationIgnored
    private var observations: [NSKeyValueObservation] = []

    /// Runs once the row is laid out, and again when it is updated without a scroll view.
    func findScrollView() {
        guard scrollView?.window == nil else { return }

        Task {
            for _ in 0 ..< 20 {
                try? await Task.sleep(for: .milliseconds(150))

                if let found = search() {
                    observe(found)
                    return
                }
            }
        }
    }

    func turn(forward: Bool, step: CGFloat?) {
        guard let scrollView else { return }

        let inset = scrollView.adjustedContentInset
        let first = -inset.left
        let last = max(first, scrollView.contentSize.width + inset.right - scrollView.bounds.width)
        let visible = scrollView.bounds.width - inset.left - inset.right
        let current = scrollView.contentOffset.x

        var target = current + (forward ? 1 : -1) * (step ?? visible)

        // A page turn starts on the first card that was cut off.
        if step == nil, let cards = scrollView as? UICollectionView {
            let edges = cards.collectionViewLayout
                .layoutAttributesForElements(in: CGRect(origin: .zero, size: cards.contentSize))?
                .map(\.frame) ?? []
            let leading = current + inset.left

            if forward {
                let cutOff = edges.filter { $0.minX > leading + 1 && $0.maxX > leading + visible + 1 }.map(\.minX).min()
                target = (cutOff ?? target + inset.left) - inset.left
            } else {
                let fitting = edges.filter { $0.minX >= leading - visible - 1 }.map(\.minX).min()
                target = (fitting ?? target + inset.left) - inset.left
            }
        }

        scrollView.setContentOffset(CGPoint(x: min(max(first, target), last), y: scrollView.contentOffset.y), animated: true)
    }

    private func observe(_ scrollView: UIScrollView) {
        self.scrollView = scrollView
        observations = [
            scrollView.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.updateReach() }
            },
            scrollView.observe(\.contentSize) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.updateReach() }
            },
        ]
        updateReach()
    }

    private func updateReach() {
        guard let scrollView else { return }

        let inset = scrollView.adjustedContentInset
        let isBack = scrollView.contentOffset.x > -inset.left + 2
        let isForward = scrollView.contentOffset.x < scrollView.contentSize.width + inset.right - scrollView.bounds.width - 2

        if isBack != canGoBack {
            canGoBack = isBack
        }
        if isForward != canGoForward {
            canGoForward = isForward
        }
    }

    /// The nearest sideways scroll view in the same place as the reader.
    private func search() -> UIScrollView? {
        guard let reader, reader.window != nil, reader.bounds.width > 0 else { return nil }

        let place = reader.convert(reader.bounds, to: nil)
        var parent = reader.superview

        for _ in 0 ..< 8 {
            guard let current = parent else { return nil }

            if let found = sideways(in: current, over: place) {
                return found
            }

            parent = current.superview
        }

        return nil
    }

    private func sideways(in view: UIView, over place: CGRect) -> UIScrollView? {
        for child in view.subviews {
            let frame = child.convert(child.bounds, to: nil)

            guard frame.intersects(place) else { continue }

            if let scrollView = child as? UIScrollView, abs(frame.midY - place.midY) < 20, abs(frame.height - place.height) < 40 {
                return scrollView
            }

            if let found = sideways(in: child, over: place) {
                return found
            }
        }

        return nil
    }
}

/// See `gratisPointerLift` in `GratisPointer.swift`.
struct GratisMacPointerLift: ViewModifier {

    @State
    private var isPointerOver = false

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .scaleEffect(isPointerOver ? 1.03 : 1)
            .brightness(isPointerOver ? 0.05 : 0)
            .animation(.easeOut(duration: 0.15), value: isPointerOver)
            .onHover { isPointerOver = $0 }
    }
}
#endif
