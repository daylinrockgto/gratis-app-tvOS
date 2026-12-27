//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && targetEnvironment(macCatalyst)
import CoreGraphics
import FactoryKit
import Foundation
import ImageIO
import UIKit

/// Works the Mac app from a script, for checks on a Mac with nobody at it.
///
/// Launch a debug build with `-GratisDebugDir <folder>`. The app reads `go.txt` there, one step on a line, and
/// writes `done.txt` when it has run them. Keys, clicks and pointer moves are sent to the app as events of its own,
/// so they pass through the menu bar and the window as real ones do. Places are in points from the top left of the
/// window. Steps:
///
/// - `wait <seconds>`, `shot <name>` (a picture of the app's own window), `status <name>`
/// - `key <name or character> [cmd] [opt] [shift] [ctrl]`
/// - `move <x> <y>`, `click <x> <y>`, `double <x> <y>`, `right <x> <y>`, `scroll <x> <y> <dx> <dy>`
/// - `tap <x> <y>`, `taptap <x> <y>`, `drag <x> <y> <x> <y>` (inside UIKit, see `GratisMacDebugTouch`)
/// - `over`, `away` (a pointer over every row of cards, or none), `down <points>` (scrolls the page)
/// - `draw <name>` (the page, or the sheet over it, as UIKit draws it), `tree` (its views, to `tree.txt`)
/// - `go <page>` (see `route`), `tab <index>`, `dismiss` (the sheet), `signout`, `colors`
/// - `size <width> <height>`, `fullscreen`, `close` (the window), `quit`
@MainActor
enum GratisMacDebug {

    private static var isRunning = false
    private static var eventNumber = 0

    /// Lives as long as the app does: a page in full screen takes the root view, and its tasks, away.
    static func start() {
        Task { await run() }
    }

    private static func run() async {
        guard !isRunning, let path = UserDefaults.standard.string(forKey: "GratisDebugDir") else { return }

        isRunning = true
        takeOverMouse()

        let folder = URL(fileURLWithPath: path, isDirectory: true)
        let go = folder.appending(path: "go.txt")
        let done = folder.appending(path: "done.txt")

        while true {
            try? await Task.sleep(for: .milliseconds(200))

            guard let text = try? String(contentsOf: go, encoding: .utf8) else { continue }

            try? FileManager.default.removeItem(at: go)
            var notes: [String] = []

            for line in text.split(separator: "\n") {
                let words = line.split(separator: " ").map(String.init)

                guard let step = words.first else { continue }

                if let note = await perform(step, Array(words.dropFirst()), in: folder) {
                    notes.append("\(line): \(note)")
                }
            }

            try? (notes.joined(separator: "\n") + "\n").write(to: done, atomically: true, encoding: .utf8)
        }
    }

    private static func perform(_ step: String, _ words: [String], in folder: URL) async -> String? {
        let numbers = words.compactMap(Double.init)

        switch step {
        case "wait":
            try? await Task.sleep(for: .seconds(numbers.first ?? 1))

        case "shot":
            try? await Task.sleep(for: .milliseconds(150))
            return shot(to: folder.appending(path: "\(words.first ?? "shot").png"))

        case "draw":
            guard let view = GratisMacDebugTouch.front else { return "no window" }

            let image = UIGraphicsImageRenderer(bounds: view.bounds).image { context in
                UIColor.darkGray.setFill()
                context.fill(view.bounds)
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)

                // The window's own buttons and the tabs in its toolbar are not in the page.
                if view is UIWindow || view.bounds.width > 800, let frame = windowPicture() {
                    let strip = CGRect(x: 0, y: 0, width: frame.width, height: 52 * frame.width / Int(view.bounds.width))

                    if let strip = frame.cropping(to: strip).flatMap(withoutBackground) {
                        UIImage(cgImage: strip).draw(in: CGRect(x: 0, y: 0, width: view.bounds.width, height: 52))
                    }

                    // Nor are the bar's own items in the window's picture.
                    for item in GratisMacToolbar.shared.debugItems where view is UIWindow {
                        item.view.drawHierarchy(in: item.frame, afterScreenUpdates: false)
                    }
                }
            }
            try? image.pngData()?.write(to: folder.appending(path: "\(words.first ?? "draw").png"))
            return "\(Int(view.bounds.width)) x \(Int(view.bounds.height)) \(type(of: view))"

        case "tree":
            let text = "\(GratisMacDebugTouch.front?.value(forKey: "recursiveDescription") ?? "")"
            try? text.write(to: folder.appending(path: "tree.txt"), atomically: true, encoding: .utf8)

        case "status":
            let data = try? JSONSerialization.data(withJSONObject: status(), options: [.prettyPrinted, .sortedKeys])
            try? data?.write(to: folder.appending(path: "\(words.first ?? "status").json"))

        case "key":
            return key(words)

        case "move":
            guard numbers.count == 2 else { return "needs x y" }

            mouse(.mouseMoved, at: CGPoint(x: numbers[0] - 6, y: numbers[1] - 6))
            try? await Task.sleep(for: .milliseconds(60))
            mouse(.mouseMoved, at: CGPoint(x: numbers[0], y: numbers[1]))

        case "click", "double", "right":
            guard numbers.count == 2 else { return "needs x y" }

            let point = CGPoint(x: numbers[0], y: numbers[1])
            let isRight = step == "right"
            mouse(.mouseMoved, at: point)

            for count in 1 ... (step == "double" ? 2 : 1) {
                mouse(isRight ? .rightMouseDown : .leftMouseDown, at: point, clicks: count)
                try? await Task.sleep(for: .milliseconds(40))
                mouse(isRight ? .rightMouseUp : .leftMouseUp, at: point, clicks: count)
                try? await Task.sleep(for: .milliseconds(60))
            }

        case "tap", "taptap":
            guard numbers.count == 2 else { return "needs x y" }

            return await GratisMacDebugTouch.press(at: CGPoint(x: numbers[0], y: numbers[1]), count: step == "tap" ? 1 : 2)

        case "drag":
            guard numbers.count == 4 else { return "needs x y x y" }

            return await GratisMacDebugTouch.press(
                at: CGPoint(x: numbers[0], y: numbers[1]),
                to: CGPoint(x: numbers[2], y: numbers[3])
            )

        case "scroll":
            guard numbers.count == 4 else { return "needs x y dx dy" }

            await scroll(at: CGPoint(x: numbers[0], y: numbers[1]), by: CGSize(width: numbers[2], height: numbers[3]))

        case "over", "away":
            NotificationCenter.default.post(name: GratisMacRow.debugPointer, object: step == "over")

        case "down":
            // The tallest scroll view of the page, moved by this many points.
            let scrollView = GratisMacDebugTouch.front.flatMap { tallest(in: $0) }

            guard let scrollView, let distance = numbers.first else { return "nothing to scroll" }

            let inset = scrollView.adjustedContentInset
            let last = max(-inset.top, scrollView.contentSize.height + inset.bottom - scrollView.bounds.height)

            scrollView.setContentOffset(
                CGPoint(x: scrollView.contentOffset.x, y: min(max(-inset.top, scrollView.contentOffset.y + distance), last)),
                animated: true
            )

        case "size":
            guard numbers.count == 2 else { return "needs width height" }

            let limits = scene?.sizeRestrictions
            limits?.minimumSize = CGSize(width: numbers[0], height: numbers[1])
            limits?.maximumSize = CGSize(width: numbers[0], height: numbers[1])

            return GratisMacAppKit.resize(to: CGSize(width: numbers[0], height: numbers[1]))

        case "go":
            guard let route = route(words.first ?? "") else { return "no such page" }

            GratisMacNavigation.shared.open(route)

        case "tab":
            GratisMacNavigation.shared.select(Int(numbers.first ?? 0))

        case "dismiss":
            GratisMacDebugTouch.frontController?.dismiss(animated: false)

        case "signout":
            await Container.shared.userSessionManager().signOut(reason: .explicit)

        case "bar":
            return GratisMacToolbar.shared
                .debugItems
                .map { "\($0.frame) \($0.view.bounds.size) \($0.view.window.map { "\(type(of: $0))" } ?? "no window")" }
                .joined(separator: "; ")

        case "colors":
            return colors()

        case "fullscreen":
            GratisMacAppKit.toggleFullScreen()

        case "who":
            guard let window = GratisMacAppKit.window,
                  let application = GratisMacAppKit.application,
                  let view = window.value(forKey: "contentView") as? NSObject else { return "no window" }

            typealias HitTest = @convention(c) (NSObject, Selector, CGPoint) -> NSObject?
            let selector = NSSelectorFromString("hitTest:")
            let hit = numbers.count == 2 ? unsafeBitCast(view.method(for: selector), to: HitTest.self)(
                view,
                selector,
                windowPoint(CGPoint(x: numbers[0], y: numbers[1]))
            ) : nil
            let menus = (application.value(forKeyPath: "mainMenu.itemArray.title") as? [String]) ?? []
            return """
            active \(application.value(forKey: "isActive") ?? "-") key \(window.value(forKey: "isKeyWindow") ?? "-") \
            main \(window.value(forKey: "isMainWindow") ?? "-") window \(type(of: window)) \
            events \(window.value(forKey: "acceptsMouseMovedEvents") ?? "-") hit \(hit.map { "\(type(of: $0))" } ?? "-") \
            first \(window.value(forKey: "firstResponder").map { "\(type(of: $0))" } ?? "-") menus \(menus) \
            close \(GratisMacAppKit.windowButton(0).map { "\(type(of: $0)) \($0.value(forKey: "isEnabled") ?? "") \($0.value(forKey: "target").map { "\(type(of: $0))" } ?? "no target") \(GratisMacAppKit.action(of: $0).map(NSStringFromSelector) ?? "no action")" } ?? "none") \
            windows \((application.value(forKey: "windows") as? [NSObject] ?? []).map { "\(type(of: $0)) \($0.value(forKey: "frame") ?? "")" })
            """

        case "mode":
            mode = Int(numbers.first ?? 0)

        case "close":
            // Presses the red button.
            GratisMacAppKit.windowButton(0)?.perform(NSSelectorFromString("performClick:"), with: nil)

        case "quit":
            exit(0)

        default:
            return "unknown step"
        }

        return nil
    }

    private static func route(_ name: String) -> NavigationRoute? {
        let session = Container.shared.currentUserSession()

        return switch name {
        case "settings": .settings
        case "about": .aboutApp
        case "appSettings": .appSettings
        case "customize": .customizeSettingsView
        case "poster": .posterSettings
        case "library": .librarySettings
        case "items": .itemSettings
        case "indicators": .indicatorSettings
        case "filters": .savedFilters
        case "player": .videoPlayerSettings
        case "quality": .playbackQualitySettings
        case "gestures": .gestureSettings
        case "experimental": .experimentalSettings
        case "log": .log
        case "permissions": .appPermissions
        case "licences": .gratisLicences
        case "security": .localUserSecurity
        case "user": session.map { .localUserSettings(user: $0.userData) }
        case "server": session.map { .editLocalServer(server: $0.server) }
        case "password": session.map { .resetUserPassword(userID: $0.user.id) }
        case "code": session.map { .quickConnect(client: $0.client) { _ in } }
        case "signin": session.map { session in .userSignIn(server: session.server) }
        default: .item(id: name)
        }
    }

    /// What AppKit draws its own menus and selections with in this app.
    private static func colors() -> String {
        guard let colors = NSClassFromString("NSColor") as? NSObject.Type else { return "none" }

        return ["controlAccentColor", "selectedContentBackgroundColor", "selectedMenuItemTextColor", "windowBackgroundColor"]
            .map { name in
                let color = colors.perform(NSSelectorFromString(name))?.takeUnretainedValue() as? NSObject
                let space = (NSClassFromString("NSColorSpace") as? NSObject.Type)?
                    .perform(NSSelectorFromString("sRGBColorSpace"))?
                    .takeUnretainedValue()
                let plain = color?.perform(NSSelectorFromString("colorUsingColorSpace:"), with: space)?.takeUnretainedValue()
                return "\(name) \(plain.map { "\($0)" } ?? "-")"
            }
            .joined(separator: "; ")
    }

    private static func tallest(in view: UIView) -> UIScrollView? {
        var found = view.subviews.compactMap { tallest(in: $0) }

        if let scrollView = view as? UIScrollView,
           !view.isHidden,
           view.window != nil,
           scrollView.contentSize.height > scrollView.bounds.height {
            found.append(scrollView)
        }

        return found.max { $0.bounds.height * $0.bounds.width < $1.bounds.height * $1.bounds.width }
    }

    private static var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    // MARK: Pictures

    /// An app may take a picture of its own window without the screen recording permission. The page is missing in it.
    private static func windowPicture() -> CGImage? {
        typealias Function = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

        guard let number = GratisMacAppKit.window?.value(forKey: "windowNumber") as? Int,
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage")
        else { return nil }

        // Including the window alone, without its shadow.
        return unsafeBitCast(symbol, to: Function.self)(.null, 1 << 3, UInt32(number), 1)?.takeRetainedValue()
    }

    /// The empty page behind the window's buttons is one dark grey.
    private static func withoutBackground(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }

        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()?.copy(maskingColorComponents: [20, 42, 20, 42, 20, 42])
    }

    private static func shot(to file: URL) -> String? {
        guard let image = windowPicture(),
              let destination = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)
        else { return "no picture" }

        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? "\(image.width) x \(image.height)" : "not written"
    }

    // MARK: Events

    private enum MouseEvent: UInt {

        case leftMouseDown = 1
        case leftMouseUp = 2
        case rightMouseDown = 3
        case rightMouseUp = 4
        case mouseMoved = 5
    }

    private static var mode = 0
    private static var pressed: UInt = 0
    private static var pointer: CGPoint?

    /// AppKit answers "which buttons are down" and "where is the pointer" from the real mouse. While the driver runs
    /// it answers for the events sent here instead.
    private static func takeOverMouse() {
        guard let events = NSClassFromString("NSEvent"),
              let buttons = class_getClassMethod(events, NSSelectorFromString("pressedMouseButtons")),
              let location = class_getClassMethod(events, NSSelectorFromString("mouseLocation"))
        else { return }

        let buttonsBlock: @convention(block) (AnyObject) -> UInt = { _ in pressed }
        let locationBlock: @convention(block) (AnyObject) -> CGPoint = { _ in pointer ?? .zero }

        method_setImplementation(buttons, imp_implementationWithBlock(buttonsBlock))
        method_setImplementation(location, imp_implementationWithBlock(locationBlock))
    }

    private static func send(_ event: NSObject) {
        if mode % 2 == 1 {
            typealias Function = @convention(c) (NSObject, Selector, NSObject, Bool) -> Void

            let selector = NSSelectorFromString("postEvent:atStart:")

            guard let application = GratisMacAppKit.application,
                  let method = class_getInstanceMethod(type(of: application), selector) else { return }

            unsafeBitCast(method_getImplementation(method), to: Function.self)(application, selector, event, false)
            return
        }
        GratisMacAppKit.application?.perform(NSSelectorFromString("sendEvent:"), with: event)
    }

    private static func windowPoint(_ point: CGPoint) -> CGPoint {
        let height = (GratisMacAppKit.window?.value(forKey: "frame") as? CGRect)?.height ?? 0
        return CGPoint(x: point.x, y: height - point.y)
    }

    private static func mouse(_ type: MouseEvent, at point: CGPoint, clicks: Int = 0) {
        switch type {
        case .leftMouseDown: pressed = 1
        case .rightMouseDown: pressed = 2
        default: pressed = 0
        }

        if let frame = GratisMacAppKit.window?.value(forKey: "frame") as? CGRect {
            pointer = CGPoint(x: frame.minX + point.x, y: frame.maxY - point.y)
        }

        if mode >= 2 {
            let types: [MouseEvent: CGEventType] = [
                .leftMouseDown: .leftMouseDown,
                .leftMouseUp: .leftMouseUp,
                .rightMouseDown: .rightMouseDown,
                .rightMouseUp: .rightMouseUp,
                .mouseMoved: .mouseMoved,
            ]
            guard let frame = GratisMacAppKit.window?.value(forKey: "frame") as? CGRect,
                  let number = GratisMacAppKit.window?.value(forKey: "windowNumber") as? Int64,
                  let event = CGEvent(
                      mouseEventSource: nil,
                      mouseType: types[type]!,
                      mouseCursorPosition: CGPoint(
                          x: frame.minX + point.x,
                          y: CGDisplayBounds(CGMainDisplayID()).height - frame.maxY + point.y
                      ),
                      mouseButton: type == .rightMouseDown || type == .rightMouseUp ? .right : .left
                  )
            else { return }

            event.setIntegerValueField(.mouseEventClickState, value: Int64(clicks))
            event.setIntegerValueField(CGEventField(rawValue: 91)!, value: number)
            event.setIntegerValueField(CGEventField(rawValue: 92)!, value: number)

            if mode == 4 {
                event.postToPid(getpid())
            } else if let event = appKitEvent(event) {
                send(event)
            }
            return
        }

        typealias Function = @convention(c) (
            AnyClass,
            Selector,
            UInt,
            CGPoint,
            UInt,
            TimeInterval,
            Int,
            NSObject?,
            Int,
            Int,
            Float
        ) -> NSObject?

        let selector = NSSelectorFromString(
            "mouseEventWithType:location:modifierFlags:timestamp:windowNumber:context:eventNumber:clickCount:pressure:"
        )

        guard let events = NSClassFromString("NSEvent"),
              let method = class_getClassMethod(events, selector),
              let number = GratisMacAppKit.window?.value(forKey: "windowNumber") as? Int
        else { return }

        eventNumber += 1

        let event = unsafeBitCast(method_getImplementation(method), to: Function.self)(
            events,
            selector,
            type.rawValue,
            windowPoint(point),
            0,
            ProcessInfo.processInfo.systemUptime,
            number,
            nil,
            eventNumber,
            clicks,
            type == .leftMouseDown || type == .rightMouseDown ? 1 : 0
        )

        if let event {
            send(event)
        }
    }

    private static func appKitEvent(_ event: CGEvent) -> NSObject? {
        (NSClassFromString("NSEvent") as? NSObject.Type)?
            .perform(NSSelectorFromString("eventWithCGEvent:"), with: event)?
            .takeUnretainedValue() as? NSObject
    }

    private static func scroll(at point: CGPoint, by distance: CGSize) async {
        guard let frame = GratisMacAppKit.window?.value(forKey: "frame") as? CGRect else { return }

        let screenHeight = CGDisplayBounds(CGMainDisplayID()).height

        // Screen places count from the top left, window frames from the bottom left.
        let place = CGPoint(x: frame.minX + point.x, y: screenHeight - frame.maxY + point.y)

        for _ in 0 ..< 10 {
            guard let event = CGEvent(
                scrollWheelEvent2Source: nil,
                units: .pixel,
                wheelCount: 2,
                wheel1: Int32(distance.height / 10),
                wheel2: Int32(distance.width / 10),
                wheel3: 0
            ) else { return }

            event.location = place

            if let number = GratisMacAppKit.window?.value(forKey: "windowNumber") as? Int64 {
                event.setIntegerValueField(CGEventField(rawValue: 91)!, value: number)
                event.setIntegerValueField(CGEventField(rawValue: 92)!, value: number)
            }

            if let event = appKitEvent(event) {
                send(event)
            }

            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    private static let keyCodes: [String: CGKeyCode] = [
        "space": 49,
        "left": 123,
        "right": 124,
        "down": 125,
        "up": 126,
        "escape": 53,
        "return": 36,
        "tab": 48,
        "delete": 51,
        "a": 0,
        "s": 1,
        "d": 2,
        "f": 3,
        "h": 4,
        "g": 5,
        "z": 6,
        "x": 7,
        "c": 8,
        "v": 9,
        "b": 11,
        "q": 12,
        "w": 13,
        "e": 14,
        "r": 15,
        "y": 16,
        "t": 17,
        "1": 18,
        "2": 19,
        "3": 20,
        "4": 21,
        "6": 22,
        "5": 23,
        "9": 25,
        "7": 26,
        "8": 28,
        "0": 29,
        "]": 30,
        "o": 31,
        "u": 32,
        "[": 33,
        "i": 34,
        "p": 35,
        "l": 37,
        "j": 38,
        "k": 40,
        "\\": 42,
        ",": 43,
        "n": 45,
        "m": 46,
        ".": 47,
    ]

    private static func key(_ words: [String]) -> String? {
        guard let name = words.first, let code = keyCodes[name] else { return "unknown key" }

        var flags: CGEventFlags = []
        if words.contains("cmd") {
            flags.insert(.maskCommand)
        }
        if words.contains("opt") {
            flags.insert(.maskAlternate)
        }
        if words.contains("shift") {
            flags.insert(.maskShift)
        }
        if words.contains("ctrl") {
            flags.insert(.maskControl)
        }
        if (123 ... 126).contains(code) {
            flags.insert([.maskNumericPad, .maskSecondaryFn])
        }

        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown) else { return "no event" }

            event.flags = flags

            if let event = appKitEvent(event) {
                send(event)
            }
        }

        return nil
    }

    // MARK: Status

    private static func status() -> [String: Any] {
        var status: [String: Any] = [
            "fullScreen": GratisMacAppKit.isFullScreen,
            "playerShowing": GratisMacPlayer.shared.isShowing,
            "tab": "\(GratisMacNavigation.shared.tabs?.selectedTabID ?? "none")",
            "idiom": UIDevice.current.userInterfaceIdiom.rawValue,
        ]

        if let screen = scene?.screen {
            status["edr"] = [
                "current": Double(screen.currentEDRHeadroom),
                "potential": Double(screen.potentialEDRHeadroom),
            ]
        }

        guard let session = GratisMacPlayer.shared.session else { return status }

        status["seconds"] = session.seconds / .seconds(1)
        status["state"] = "\(session.state)"
        status["request"] = "\(session.playbackRequestStatus)"
        status["title"] = session.item.displayTitle
        status["controls"] = "\(String(describing: GratisMacPlayer.shared.viewState?.presentation))"
        status["overlayActions"] = GratisMacPlayer.shared.viewState?.overlayActions.map { "\($0.id)" }

        if let item = session.playbackItem {
            status["playMethod"] = item.url.path.contains("master.m3u8") || item.url.path.contains("hls") ? "transcode" : "direct"
            status["transcodeReasons"] = "\(String(describing: item.mediaSource.transcodingURL != nil))"
        }

        if let mpv = session.player as? MPVMediaPlayer {
            status["mpv"] = [
                "output": "\(mpv.player.videoOutput)",
                "volume": mpv.player.volume,
                "hdr": "\(mpv.player.mediaInformation.hdr)",
                "diagnostics": "\(mpv.player.playbackDiagnostics)",
            ]
        }

        return status
    }
}
#endif
