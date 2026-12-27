//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import UIKit

/// The few things a Mac window can do that UIKit has no call for, reached through the
/// Objective-C runtime. Everything here does nothing when a call is not there.
@MainActor
enum GratisMacAppKit {

    /// The places of `NSWindow.ButtonType`: close, minimise and zoom.
    private static let trafficLights = [0, 1, 2]
    private static let fullScreenMask: UInt = 1 << 14

    static var application: NSObject? {
        (NSClassFromString("NSApplication") as? NSObject.Type)?.value(forKey: "sharedApplication") as? NSObject
    }

    /// The app has one window.
    static var window: NSObject? {
        if let window = application?.value(forKey: "mainWindow") as? NSObject {
            return window
        }

        return (application?.value(forKey: "windows") as? [NSObject])?.first {
            ($0.value(forKey: "styleMask") as? UInt ?? 0) & 1 == 1
        }
    }

    static var isFullScreen: Bool {
        (window?.value(forKey: "styleMask") as? UInt ?? 0) & fullScreenMask != 0
    }

    static func toggleFullScreen() {
        let selector = NSSelectorFromString("toggleFullScreen:")

        guard let window, window.responds(to: selector) else { return }

        window.perform(selector, with: nil)
    }

    #if DEBUG
    /// Gives the window a size, as a drag of its corner does. For the steps of `GratisMacDebug`.
    static func resize(to size: CGSize) -> String {
        guard let window, let frame = window.value(forKey: "frame") as? CGRect else { return "no window" }

        typealias SetFrame = @convention(c) (NSObject, Selector, CGRect, Bool) -> Void
        let selector = NSSelectorFromString("setFrame:display:")
        let wanted = CGRect(x: frame.minX, y: frame.maxY - size.height, width: size.width, height: size.height)
        unsafeBitCast(window.method(for: selector), to: SetFrame.self)(window, selector, wanted, true)

        return "\((window.value(forKey: "frame") as? CGRect)?.size ?? .zero)"
    }
    #endif

    /// Asks the window to close, as its red button does.
    static func closeWindow() {
        window?.perform(NSSelectorFromString("performClose:"), with: nil)
    }

    /// UIKit does not close a window with a full screen page in it, and says nothing. While a film plays, the red
    /// button comes here instead of to the window.
    static func takeCloseButton(_ isTaken: Bool) {
        guard let button = windowButton(0) else { return }

        if isTaken, closeButtonOwner == nil {
            closeButtonOwner = (button.value(forKey: "target") as? NSObject, action(of: button))
            button.setValue(GratisMacCloseTarget.shared, forKey: "target")
            setAction(#selector(GratisMacCloseTarget.close), of: button)
        } else if !isTaken, let owner = closeButtonOwner {
            closeButtonOwner = nil
            button.setValue(owner.target, forKey: "target")
            setAction(owner.action ?? NSSelectorFromString("performClose:"), of: button)
        }
    }

    private static var closeButtonOwner: (target: NSObject?, action: Selector?)?

    static func action(of button: NSObject) -> Selector? {
        typealias Function = @convention(c) (NSObject, Selector) -> Selector?

        let selector = NSSelectorFromString("action")
        return unsafeBitCast(button.method(for: selector), to: Function.self)(button, selector)
    }

    private static func setAction(_ action: Selector, of button: NSObject) {
        typealias Function = @convention(c) (NSObject, Selector, Selector) -> Void

        let selector = NSSelectorFromString("setAction:")
        unsafeBitCast(button.method(for: selector), to: Function.self)(button, selector, action)
    }

    /// Hides the pointer until the mouse or the trackpad moves again.
    static func hidePointer() {
        let selector = NSSelectorFromString("setHiddenUntilMouseMoves:")

        guard let cursor = NSClassFromString("NSCursor"),
              let method = class_getClassMethod(cursor, selector) else { return }

        typealias Function = @convention(c) (AnyClass, Selector, Bool) -> Void
        unsafeBitCast(method_getImplementation(method), to: Function.self)(cursor, selector, true)
    }

    /// The tabs sit in the window's toolbar, which AppKit draws over a page in full screen too.
    static func showToolbar(_ isShown: Bool) {
        guard let toolbar = window?.value(forKey: "toolbar") as? NSObject else { return }

        toolbar.setValue(isShown, forKey: "visible")
    }

    /// The close, minimise and zoom buttons go with the player's controls.
    static func showTrafficLights(_ isShown: Bool) {
        for place in trafficLights {
            windowButton(place)?.setValue(isShown ? 1.0 : 0.0, forKey: "alphaValue")
        }
    }

    static func windowButton(_ place: Int) -> NSObject? {
        let selector = NSSelectorFromString("standardWindowButton:")

        guard let window, window.responds(to: selector) else { return nil }

        typealias Function = @convention(c) (NSObject, Selector, Int) -> NSObject?
        return unsafeBitCast(window.method(for: selector), to: Function.self)(window, selector, place)
    }
}

private final class GratisMacCloseTarget: NSObject {

    @MainActor
    static let shared = GratisMacCloseTarget()

    @objc
    @MainActor
    func close() {
        GratisMacPlayer.shared.closeWindow()
    }
}
#endif
