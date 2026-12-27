//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && targetEnvironment(macCatalyst)
import UIKit

/// A press made inside UIKit, for `GratisMacDebug`: UIKit on the Mac ignores mouse events that did not come from the
/// window server. Debug builds only, since it reaches into UIKit the way UI test tools do.
@MainActor
enum GratisMacDebugTouch {

    /// What is in front: the page's window, or the sheet over it, which the Mac puts in a window of its own.
    static var front: UIView? {
        let window = UIApplication.shared
            .connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first { !$0.isHidden } }
            .first

        var controller = window?.rootViewController

        while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }

        guard let view = controller?.view, controller !== window?.rootViewController else { return window }

        return view
    }

    /// The sheet or page over the window's own page, if there is one.
    static var frontController: UIViewController? {
        var responder: UIResponder? = front is UIWindow ? nil : front

        while let next = responder, !(next is UIViewController) {
            responder = next.next
        }

        return responder as? UIViewController
    }

    /// Presses at a place in the window, and lifts there or at the end of a drag. Returns the view that took it.
    static func press(at start: CGPoint, to end: CGPoint? = nil, count: Int = 1, hold: Duration = .milliseconds(50)) async -> String {
        guard let front,
              let window = front as? UIWindow ?? front.window,
              case let start = front.convert(start, to: window),
              case let end = end.map({ front.convert($0, to: window) }),
              let view = window.hitTest(start, with: nil) ?? front.hitTest(front.convert(start, from: window), with: nil)
        else { return "nothing there" }

        let responder = responder(in: view, at: view.convert(start, from: window))

        for tap in 1 ... count {
            let touch = UITouch()
            call(touch, "setWindow:", window)
            call(touch, "setTapCount:", tap)
            call(touch, "_setLocationInWindow:resetPrevious:", start, true)
            call(touch, "setView:", view)
            if let responder {
                call(touch, "_setResponder:", responder)
            }
            call(touch, "setPhase:", UITouch.Phase.began.rawValue)
            call(touch, "_setIsFirstTouchForView:", true)
            call(touch, "setTimestamp:", ProcessInfo.processInfo.systemUptime)
            send(touch, at: start)

            try? await Task.sleep(for: hold)

            if let end {
                for step in 1 ... 12 {
                    let part = CGFloat(step) / 12
                    let point = CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
                    move(touch, to: point, phase: .moved)
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }

            move(touch, to: end ?? start, phase: .ended)
            try? await Task.sleep(for: .milliseconds(70))
        }

        return "\(type(of: view)) \(responder.map { "\(type(of: $0))" } ?? "no responder")"
    }

    /// SwiftUI takes touches with an object of its own that is not a view.
    private static func responder(in view: UIView, at point: CGPoint) -> NSObject? {
        typealias Make = @convention(c) (AnyClass, Selector, CGPoint, CGFloat, UIEvent?) -> NSObject?

        let make = NSSelectorFromString("contextWithPoint:radius:event:")
        let test = NSSelectorFromString("_hitTestWithContext:")

        guard let contexts = NSClassFromString("_UIHitTestContext"),
              let method = class_getClassMethod(contexts, make)
        else { return nil }

        var next: UIView? = view
        var point = point

        // The view that hosts SwiftUI answers, which may be one that holds the view under the pointer.
        while let current = next {
            let context = unsafeBitCast(method_getImplementation(method), to: Make.self)(contexts, make, point, 0, nil)

            if let context,
               let found = current.perform(test, with: context)?.takeUnretainedValue() as? NSObject,
               !(found is UIView) {
                return found
            }

            guard let parent = current.superview else { return nil }

            point = current.convert(point, to: parent)
            next = parent
        }

        return nil
    }

    private static func move(_ touch: UITouch, to point: CGPoint, phase: UITouch.Phase) {
        call(touch, "setTimestamp:", ProcessInfo.processInfo.systemUptime)
        call(touch, "_setLocationInWindow:resetPrevious:", point, false)
        call(touch, "setPhase:", phase.rawValue)
        send(touch, at: point)
    }

    private static func send(_ touch: UITouch, at point: CGPoint) {
        let application = UIApplication.shared

        guard let event = application.perform(NSSelectorFromString("_touchesEvent"))?.takeUnretainedValue() as? UIEvent
        else { return }

        event.perform(NSSelectorFromString("_clearTouches"))

        if let hidEvent = hidEvent(at: point, phase: touch.phase) {
            call(touch, "_setHidEvent:", hidEvent)
            call(event, "_setHIDEvent:", hidEvent)
        }

        call(event, "_addTouch:forDelayedDelivery:", touch, false)
        application.sendEvent(event)
    }

    // MARK: Runtime

    private static func method<F>(_ object: NSObject, _ name: String, as type: F.Type) -> (Selector, F)? {
        let selector = NSSelectorFromString(name)

        guard object.responds(to: selector), let implementation = object.method(for: selector) else {
            print("GratisMacDebugTouch: no \(name)")
            return nil
        }

        return (selector, unsafeBitCast(implementation, to: type))
    }

    private static func call(_ object: NSObject, _ name: String, _ value: AnyObject) {
        typealias F = @convention(c) (NSObject, Selector, AnyObject) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, value)
        }
    }

    private static func call(_ object: NSObject, _ name: String, _ value: Int) {
        typealias F = @convention(c) (NSObject, Selector, Int) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, value)
        }
    }

    private static func call(_ object: NSObject, _ name: String, _ value: Bool) {
        typealias F = @convention(c) (NSObject, Selector, Bool) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, value)
        }
    }

    private static func call(_ object: NSObject, _ name: String, _ value: Double) {
        typealias F = @convention(c) (NSObject, Selector, Double) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, value)
        }
    }

    private static func call(_ object: NSObject, _ name: String, _ point: CGPoint, _ flag: Bool) {
        typealias F = @convention(c) (NSObject, Selector, CGPoint, Bool) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, point, flag)
        }
    }

    private static func call(_ object: NSObject, _ name: String, _ value: AnyObject, _ flag: Bool) {
        typealias F = @convention(c) (NSObject, Selector, AnyObject, Bool) -> Void
        if let (selector, function) = method(object, name, as: F.self) {
            function(object, selector, value, flag)
        }
    }

    /// The hardware event that UIKit expects behind a touch: one finger on a digitizer.
    private static func hidEvent(at point: CGPoint, phase: UITouch.Phase) -> AnyObject? {
        typealias Create = @convention(c) (
            CFAllocator?,
            UInt64,
            UInt32,
            UInt32,
            UInt32,
            UInt32,
            UInt32,
            Double,
            Double,
            Double,
            Double,
            Double,
            Bool,
            Bool,
            UInt32
        ) -> Unmanaged<CFTypeRef>?
        typealias CreateFinger = @convention(c) (
            CFAllocator?,
            UInt64,
            UInt32,
            UInt32,
            UInt32,
            Double,
            Double,
            Double,
            Double,
            Double,
            Bool,
            Bool,
            UInt32
        ) -> Unmanaged<CFTypeRef>?
        typealias Append = @convention(c) (CFTypeRef, CFTypeRef, UInt32) -> Void
        typealias SetInteger = @convention(c) (CFTypeRef, UInt32, Int) -> Void

        guard let kit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
              let create = dlsym(kit, "IOHIDEventCreateDigitizerEvent"),
              let createFinger = dlsym(kit, "IOHIDEventCreateDigitizerFingerEvent"),
              let append = dlsym(kit, "IOHIDEventAppendEvent"),
              let setInteger = dlsym(kit, "IOHIDEventSetIntegerValue")
        else { return nil }

        let isTouching = phase != .ended && phase != .cancelled
        let now = mach_absolute_time()

        // Range and touch changed; a move only changes the position.
        let mask: UInt32 = phase == .moved ? 1 << 2 : 1 << 0 | 1 << 1

        guard let hand = unsafeBitCast(create, to: Create.self)(
            kCFAllocatorDefault,
            now,
            3,
            0,
            0,
            1 << 1,
            0,
            0,
            0,
            0,
            0,
            0,
            false,
            isTouching,
            0
        )?.takeRetainedValue(),
              let finger = unsafeBitCast(createFinger, to: CreateFinger.self)(
                  kCFAllocatorDefault,
                  now,
                  1,
                  2,
                  mask,
                  point.x,
                  point.y,
                  0,
                  0,
                  0,
                  isTouching,
                  isTouching,
                  0
              )?.takeRetainedValue()
        else { return nil }

        // Built for the display.
        unsafeBitCast(setInteger, to: SetInteger.self)(hand, 0xB0019, 1)
        unsafeBitCast(append, to: Append.self)(hand, finger, 0)

        return hand
    }
}
#endif
