//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI
import UIKit

/// The colours of the Gratis web theme, for the Mac app.
///
/// UIKit gives forms, lists, sheets and search fields the Mac's own greys. `install` puts the theme's colours in
/// their place at the one point they all come from, so a page of upstream's looks like Gratis with no change to it.
@MainActor
enum GratisMacPalette {

    static let surface = UIColor(red: 22 / 255, green: 26 / 255, blue: 22 / 255, alpha: 1)
    static let raised = UIColor(red: 29 / 255, green: 34 / 255, blue: 30 / 255, alpha: 1)
    static let high = UIColor(red: 37 / 255, green: 44 / 255, blue: 38 / 255, alpha: 1)
    static let text = UIColor(red: 238 / 255, green: 243 / 255, blue: 232 / 255, alpha: 1)
    static let muted = UIColor(red: 147 / 255, green: 160 / 255, blue: 143 / 255, alpha: 1)
    static let faint = UIColor(red: 147 / 255, green: 160 / 255, blue: 143 / 255, alpha: 0.6)
    static let edge = UIColor(red: 233 / 255, green: 245 / 255, blue: 220 / 255, alpha: 0.10)

    private static var colors: [String: UIColor] {
        [
            "systemBackgroundColor": .gratisInk,
            "secondarySystemBackgroundColor": surface,
            "tertiarySystemBackgroundColor": raised,
            "systemGroupedBackgroundColor": .gratisInk,
            "secondarySystemGroupedBackgroundColor": surface,
            "tertiarySystemGroupedBackgroundColor": raised,
            "systemFillColor": high,
            "secondarySystemFillColor": high,
            "tertiarySystemFillColor": raised,
            "quaternarySystemFillColor": raised,
            "separatorColor": edge,
            "opaqueSeparatorColor": raised,
            "labelColor": text,
            "secondaryLabelColor": muted,
            "tertiaryLabelColor": faint,
            "placeholderTextColor": faint,
        ]
    }

    static func install() {
        for (name, color) in colors {
            guard let method = class_getClassMethod(UIColor.self, NSSelectorFromString(name)) else { continue }

            let block: @convention(block) (AnyObject) -> UIColor = { _ in color }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }

        // The rows of a form take their grey from the Mac and not from the colours above.
        for name in ["listCellConfiguration", "listGroupedCellConfiguration"] {
            let selector = NSSelectorFromString(name)

            guard let method = class_getClassMethod(NSClassFromString("UIBackgroundConfiguration"), selector) else { continue }

            typealias Function = @convention(c) (AnyObject, Selector) -> NSObject

            let original = unsafeBitCast(method_getImplementation(method), to: Function.self)
            let block: @convention(block) (AnyObject) -> NSObject = { owner in
                let configuration = original(owner, selector)
                configuration.setValue(surface, forKey: "backgroundColor")
                return configuration
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
    }

    /// Gratis is dark on every device, also on a Mac set to light.
    static func darken(_ window: UIWindow) {
        window.overrideUserInterfaceStyle = .dark

        let selector = NSSelectorFromString("appearanceNamed:")

        if let appearances = NSClassFromString("NSAppearance") as? NSObject.Type,
           appearances.responds(to: selector),
           let dark = appearances.perform(selector, with: "NSAppearanceNameDarkAqua")?.takeUnretainedValue() {
            GratisMacAppKit.application?.setValue(dark, forKey: "appearance")
        }
    }
}

extension Color {

    static let gratisSurface = Color(uiColor: GratisMacPalette.surface)
    static let gratisRaised = Color(uiColor: GratisMacPalette.raised)
    static let gratisHigh = Color(uiColor: GratisMacPalette.high)
    static let gratisText = Color(uiColor: GratisMacPalette.text)
    static let gratisMuted = Color(uiColor: GratisMacPalette.muted)
    static let gratisFaint = Color(uiColor: GratisMacPalette.faint)
    static let gratisEdge = Color(uiColor: GratisMacPalette.edge)
    static let gratisAcidDeep = Color(red: 158 / 255, green: 204 / 255, blue: 0)
    static let gratisAcidSoft = Color(red: 217 / 255, green: 1, blue: 92 / 255)
}

/// Ink with a little acid light from two corners, as behind every page of the Gratis website.
struct GratisMacBackdrop: View {

    /// Sign in has its light from above, as on the website.
    var isSignIn = false

    @ContentBuilder
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size

            ZStack {
                Color.gratisInk

                if isSignIn {
                    glow(0.13, at: UnitPoint(x: 0.5, y: 0), radius: max(size.width, size.height) * 0.42)
                } else {
                    glow(0.08, at: UnitPoint(x: 0.88, y: -0.06), radius: max(size.width, size.height) * 0.5)
                    glow(0.04, at: UnitPoint(x: 0.04, y: 1.04), radius: max(size.width, size.height) * 0.42)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ContentBuilder
    private func glow(_ opacity: Double, at center: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(
            colors: [Color.gratisAcid.opacity(opacity), Color.gratisAcid.opacity(0)],
            center: center,
            startRadius: 0,
            endRadius: radius
        )
    }
}

/// The maker line between two fading rules, as at the foot of the website's sign in.
struct GratisMacSignature: View {

    @ContentBuilder
    var body: some View {
        HStack(spacing: 14) {
            rule(from: .leading)

            Text(verbatim: GratisBrand.makerLine)
                .textCase(.uppercase)
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.7)
                .foregroundStyle(Color.gratisMuted)
                .fixedSize()

            rule(from: .trailing)
        }
    }

    @ContentBuilder
    private func rule(from edge: UnitPoint) -> some View {
        LinearGradient(
            colors: [Color.gratisText.opacity(0), Color.gratisText.opacity(0.26)],
            startPoint: edge,
            endPoint: edge == .leading ? .trailing : .leading
        )
        .frame(width: 34, height: 1)
    }
}

/// An acid ring in place of the Mac's grey spinner. A bar that knows how far it is stays a bar.
struct GratisMacProgressStyle: ProgressViewStyle {

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        if configuration.fractionCompleted == nil {
            Ring()
        } else {
            ProgressView(configuration)
                .progressViewStyle(.linear)
                .tint(Color.gratisAcid)
        }
    }

    private struct Ring: View {

        @State
        private var isTurning = false

        @ContentBuilder
        var body: some View {
            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(
                    AngularGradient(
                        colors: [Color.gratisAcid.opacity(0), .gratisAcid],
                        center: .center,
                        startAngle: .zero,
                        endAngle: .degrees(260)
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 24, height: 24)
                .rotationEffect(.degrees(isTurning ? 360 : 0))
                .shadow(color: Color.gratisAcid.opacity(0.38), radius: 6)
                .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: isTurning)
                .onAppear { isTurning = true }
        }
    }
}

/// The website's two buttons: acid for the one thing to do, charcoal for the others.
struct GratisMacButtonStyle: ButtonStyle {

    var isPrimary = true

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        Label(isPrimary: isPrimary, configuration: configuration)
    }

    private struct Label: View {

        @Environment(\.isEnabled)
        private var isEnabled

        @State
        private var isUnderPointer = false

        let isPrimary: Bool
        let configuration: ButtonStyleConfiguration

        private var isBright: Bool {
            isUnderPointer && isEnabled
        }

        private var colors: [Color] {
            if !isPrimary || !isEnabled {
                isBright ? [.gratisHigh, .gratisHigh] : [.gratisRaised, .gratisRaised]
            } else {
                isBright ? [.gratisAcidSoft, .gratisAcid] : [.gratisAcid, .gratisAcidDeep]
            }
        }

        private var textColor: Color {
            if !isEnabled {
                .gratisFaint
            } else {
                isPrimary ? .gratisInk : .gratisText
            }
        }

        @ContentBuilder
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

            configuration.label
                .font(.system(size: 15, weight: isPrimary ? .heavy : .semibold))
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
                .overlay {
                    if !isPrimary || !isEnabled {
                        shape.strokeBorder(isBright ? Color.gratisAcid.opacity(0.38) : Color.gratisEdge)
                    }
                }
                .shadow(
                    color: Color.gratisAcid.opacity(isPrimary && isEnabled ? (isBright ? 0.35 : 0.2) : 0),
                    radius: isBright ? 16 : 11,
                    y: 7
                )
                .contentShape(shape)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .onHover { isUnderPointer = $0 }
                .animation(.easeOut(duration: 0.18), value: isUnderPointer)
        }
    }
}

/// What stands in for glass: a raised Gratis surface with a fine edge, that lets a little of a picture through.
struct GratisMacGlass<Outline: Shape>: ViewModifier {

    let isVisible: Bool
    let tint: Color?
    let shape: Outline

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .background {
                if isVisible {
                    shape
                        .fill(Color.gratisRaised.opacity(0.84))
                        .overlay {
                            if let tint {
                                shape.fill(tint)
                            }
                        }
                        .overlay {
                            shape.stroke(Color.gratisEdge, lineWidth: 1)
                        }
                }
            }
    }
}

/// The round buttons in the middle of the player: play in acid, the jumps on a Gratis surface.
struct GratisMacPlayerButton: ViewModifier {

    @State
    private var isUnderPointer = false

    let isPrimary: Bool
    let isPressed: Bool

    private var fill: AnyShapeStyle {
        if isPrimary {
            AnyShapeStyle(LinearGradient(colors: [.gratisAcid, .gratisAcidDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            AnyShapeStyle(Color.gratisRaised.opacity(0.84))
        }
    }

    private var edge: Color {
        if isPrimary {
            .clear
        } else {
            isUnderPointer ? .gratisAcid.opacity(0.6) : .gratisEdge
        }
    }

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .background(fill, in: .circle)
            .overlay {
                Circle().strokeBorder(edge)
            }
            .shadow(color: isPrimary ? .gratisAcid.opacity(isUnderPointer ? 0.4 : 0.2) : .clear, radius: 14)
            .scaleEffect(isPressed ? 0.94 : isUnderPointer ? 1.04 : 1)
            .onHover { isUnderPointer = $0 }
            .animation(.easeOut(duration: 0.16), value: isUnderPointer)
            .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}
#endif
