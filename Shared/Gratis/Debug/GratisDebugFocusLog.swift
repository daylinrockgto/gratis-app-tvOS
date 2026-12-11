//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Every focus change, press and touch on the remote, in the order they happened, with the
/// device clock. A focus change with no press or touch just before it was made by the app,
/// not by the viewer.
///
/// Focus changes come from `UIFocusSystem.didUpdateNotification`. Presses and touches are
/// seen by a gesture recognizer on the window that never recognizes anything, so nothing
/// in the app behaves differently because of it.
///
/// `gratis.debug.focusLog` writes the log to `focuslog.json` next to `status.json`.
/// `gratis.debug.focusLogReset` empties it.
@MainActor
enum GratisDebugFocusLog {

    static let commands = ["focusLog", "focusLogReset"]

    private static var entries: [[String: Any]] = []
    private static let limit = 4000
    private static var observer: NSObjectProtocol?
    private weak static var watchedWindow: UIWindow?

    static func start() {
        guard observer == nil else { return }

        observer = NotificationCenter.default.addObserver(
            forName: UIFocusSystem.didUpdateNotification,
            object: nil,
            queue: .main
        ) { notification in
            let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext

            MainActor.assumeIsolated {
                guard let context else { return }

                record(context)
            }
        }
    }

    static func handle(_ command: String) {
        switch command {
        case "focusLog":
            GratisDebugRequest.write(
                ["time": Date().timeIntervalSince1970, "entries": entries],
                to: "focuslog.json"
            )

        case "focusLogReset":
            entries.removeAll()

        default:
            break
        }
    }

    /// The window can be made after the app starts listening, so this is checked on every focus change.
    private static func watchWindow() {
        guard watchedWindow == nil else { return }

        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }

        window.addGestureRecognizer(Watcher())
        watchedWindow = window
    }

    private static func append(_ entry: [String: Any]) {
        var entry = entry
        entry["t"] = Date().timeIntervalSince1970

        if let viewState = GratisDebugRemote.playerContainer()?.viewState {
            entry["pres"] = "\(viewState.presentation)"
            entry["ids"] = viewState.focusCoordinator.focusedIDs.sorted()
        }

        entries.append(entry)

        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
    }

    private static func record(_ context: UIFocusUpdateContext) {
        watchWindow()

        var entry: [String: Any] = [
            "kind": "focus",
            "heading": headingName(context.focusHeading),
            "from": describe(context.previouslyFocusedItem),
            "to": describe(context.nextFocusedItem),
        ]

        if let item = context.nextFocusedItem, let isInside = GratisPlayerFocusGuard.isInsidePlayer(item) {
            entry["insidePlayer"] = isInside
            entry["rest"] = GratisPlayerFocusGuard.isRest(item)
        }

        append(entry)
    }

    /// A line from the app's own focus code, so a request can be told from what the engine then did.
    static func note(_ text: String) {
        append(["kind": "note", "note": text])
    }

    fileprivate static func recordPress(_ type: UIPress.PressType, phase: String) {
        append(["kind": "press", "press": pressName(type), "phase": phase])
    }

    fileprivate static func recordTouch(phase: String, count: Int) {
        append(["kind": "touch", "phase": phase, "touches": count])
    }

    private static func describe(_ item: UIFocusItem?) -> String {
        guard let item else { return "none" }

        var text = "\(type(of: item))".prefix(60).description

        if let space = item.parentFocusEnvironment?.focusItemContainer?.coordinateSpace, let window = watchedWindow {
            let frame = space.convert(item.frame, to: window)
            let values = [frame.minX, frame.minY, frame.width, frame.height]

            // Int() of a value that is not finite, or past Int's range, stops the app. A focus item can report
            // such a frame while its view leaves the screen (a debug build crashed here on 2026-12-09).
            if values.allSatisfy({ $0.isFinite && abs($0) < 1_000_000 }) {
                text += " \(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))"
            } else {
                text += " frame not finite"
            }
        }

        return text
    }

    private static func headingName(_ heading: UIFocusHeading) -> String {
        var names: [String] = []

        if heading.contains(.up) {
            names.append("up")
        }
        if heading.contains(.down) {
            names.append("down")
        }
        if heading.contains(.left) {
            names.append("left")
        }
        if heading.contains(.right) {
            names.append("right")
        }
        if heading.contains(.next) {
            names.append("next")
        }
        if heading.contains(.previous) {
            names.append("previous")
        }

        return names.isEmpty ? "none" : names.joined(separator: "+")
    }

    private static func pressName(_ type: UIPress.PressType) -> String {
        switch type {
        case .upArrow: "up"
        case .downArrow: "down"
        case .leftArrow: "left"
        case .rightArrow: "right"
        case .select: "select"
        case .menu: "menu"
        case .playPause: "playPause"
        default: "other(\(type.rawValue))"
        }
    }

    /// Sees presses and touches and recognizes nothing. It never changes state, so it never
    /// ends, cancels or delays anything else.
    private final class Watcher: UIGestureRecognizer {

        private var lastMove: CFTimeInterval = 0

        init() {
            super.init(target: nil, action: nil)

            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            for press in presses {
                GratisDebugFocusLog.recordPress(press.type, phase: "began")
            }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            for press in presses {
                GratisDebugFocusLog.recordPress(press.type, phase: "ended")
            }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            for press in presses {
                GratisDebugFocusLog.recordPress(press.type, phase: "cancelled")
            }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            GratisDebugFocusLog.recordTouch(phase: "began", count: touches.count)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            // One line for each tenth of a second is enough to place a focus change against a swipe.
            let now = CACurrentMediaTime()
            guard now - lastMove > 0.1 else { return }

            lastMove = now
            GratisDebugFocusLog.recordTouch(phase: "moved", count: touches.count)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            GratisDebugFocusLog.recordTouch(phase: "ended", count: touches.count)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            GratisDebugFocusLog.recordTouch(phase: "cancelled", count: touches.count)
        }
    }
}
#endif
