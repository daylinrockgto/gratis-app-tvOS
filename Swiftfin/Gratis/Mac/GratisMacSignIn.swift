//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//
#if targetEnvironment(macCatalyst)
import JellyfinAPI
import SwiftUI

/// Sign in for the Mac app, laid out as on the Gratis website: the logo, who is watching, one panel, the server's own
/// line and the maker line. The steps behind it are upstream's. See `UserSignInView`.
struct GratisMacSignInPage: View {

    private enum Field: Hashable {

        case username
        case password
    }

    @FocusState
    private var focusedField: Field?

    @Binding
    var username: String
    @Binding
    var password: String

    @ObservedObject
    var viewModel: UserSignInViewModel

    /// The page is for one known user, whose sign-in has expired.
    let isExpired: Bool
    let signIn: () -> Void
    let quickConnect: () -> Void
    let security: () -> Void
    /// Nil on the first page of the app, which has nothing behind it.
    let close: (() -> Void)?

    private var isSigningIn: Bool {
        viewModel.state == .signingIn
    }

    private func submit() {
        guard username.isNotEmpty else { return }

        focusedField = nil
        signIn()
    }

    @ContentBuilder
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 26) {
                    GratisLogo(showsMakerLine: false)
                        .frame(width: 190)
                        .shadow(color: Color.gratisAcid.opacity(0.16), radius: 30)

                    if !isExpired, viewModel.publicUsers.isNotEmpty {
                        users
                    }

                    panel

                    if let disclaimer = viewModel.serverDisclaimer {
                        Text(disclaimer.markdown)
                            .textCase(.uppercase)
                            .font(.system(size: 12, weight: .bold))
                            .tracking(2)
                            .foregroundStyle(Color.gratisAcid)
                            .shadow(color: Color.gratisAcid.opacity(0.35), radius: 11)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 460)
                    }

                    GratisMacSignature()
                }
                .padding(.vertical, 44)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            GratisMacBackdrop(isSignIn: true)
        }
        .overlay(alignment: .topTrailing) {
            corner
        }
        .toolbar(.hidden, for: .navigationBar)
        .onFirstAppear {
            focusedField = isExpired ? .password : .username
        }
    }

    // MARK: Who is watching

    @ContentBuilder
    private var users: some View {
        VStack(spacing: 16) {
            Text(L10n.gratisMacWhosWatching)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.gratisText)

            GratisMacCenteredRows(spacing: 14) {
                ForEach(viewModel.publicUsers) { user in
                    GratisMacUserTile(
                        name: user.name ?? .emptyDash,
                        userID: user.id,
                        source: user.profileImageSource(client: viewModel.server.client, maxWidth: 160),
                        size: 68,
                        isChosen: user.name == username
                    ) {
                        username = user.name ?? ""
                        password = ""
                        focusedField = .password
                    }
                }
            }
            .frame(maxWidth: 640)
        }
        .disabled(isSigningIn)
    }

    // MARK: Panel

    @ContentBuilder
    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        VStack(spacing: 14) {
            if isExpired {
                Text(L10n.gratisSignInExpired)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.gratisMuted)
                    .multilineTextAlignment(.center)
            }

            TextField(L10n.username, text: $username)
                .disabled(isExpired)
                .autocorrectionDisabled()
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .focused($focusedField, equals: .username)
                .onSubmit { focusedField = .password }
                .modifier(GratisMacField(systemImage: "person.fill", isFocused: focusedField == .username))

            SwiftUI.SecureField(L10n.password, text: $password)
                .textContentType(.password)
                .focused($focusedField, equals: .password)
                .onSubmit(submit)
                .modifier(GratisMacField(systemImage: "lock.fill", isFocused: focusedField == .password))

            if isSigningIn {
                Button(L10n.cancel, role: .cancel) { viewModel.cancel() }
                    .buttonStyle(GratisMacButtonStyle(isPrimary: false))
            } else {
                Button(L10n.signIn.localizedCapitalized, action: submit)
                    .buttonStyle(GratisMacButtonStyle())
                    .disabled(username.isEmpty)
            }

            if viewModel.isQuickConnectEnabled {
                Button(L10n.quickConnect, action: quickConnect)
                    .buttonStyle(GratisMacButtonStyle(isPrimary: false))
                    .disabled(isSigningIn)

                Text(L10n.gratisMacQuickConnectHint)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.gratisMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(width: 400)
        .background(
            LinearGradient(
                colors: [Color.gratisRaised.opacity(0.82), Color(red: 13 / 255, green: 16 / 255, blue: 13 / 255).opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: shape
        )
        .overlay {
            shape.strokeBorder(Color.gratisAcid.opacity(0.1))
        }
        .shadow(color: .black.opacity(0.5), radius: 34, y: 22)
        .shadow(color: Color.gratisAcid.opacity(0.06), radius: 30)
    }

    @ContentBuilder
    private var corner: some View {
        HStack(spacing: 10) {
            if isSigningIn || viewModel.background.is(.gettingPublicData) {
                ProgressView()
                    .tint(Color.gratisAcid)
            }

            GratisMacRoundButton(systemImage: "gearshape.fill", label: L10n.security, action: security)

            if let close {
                GratisMacRoundButton(systemImage: "xmark", label: L10n.close, action: close)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isSigningIn)
            }
        }
        .padding(16)
    }
}

/// The users who have signed in on this Mac.
struct GratisMacUserPicker: View {

    let users: [SelectUserView.UserItem]
    let select: (UserState) -> Void
    let delete: (UserState) -> Void
    /// Nil while there is no telling which server to add a user on.
    let add: (() -> Void)?

    @ContentBuilder
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 34) {
                    GratisLogo(showsMakerLine: false)
                        .frame(width: 210)
                        .shadow(color: Color.gratisAcid.opacity(0.16), radius: 30)

                    Text(L10n.gratisMacWhosWatching)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Color.gratisText)

                    GratisMacCenteredRows(spacing: 26) {
                        ForEach(users, id: \.user.id) { item in
                            GratisMacUserTile(
                                name: item.user.username,
                                userID: item.user.id,
                                source: item.user.profileImageSource(client: item.server.client),
                                size: 112
                            ) {
                                select(item.user)
                            }
                            .contextMenu {
                                Button(L10n.delete, role: .destructive) { delete(item.user) }
                            }
                        }

                        if let add {
                            GratisMacUserTile(name: L10n.addUser, size: 112, action: add)
                        }
                    }
                    .frame(maxWidth: 860)

                    GratisMacSignature()
                        .padding(.top, 10)
                }
                .padding(.vertical, 44)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            GratisMacBackdrop(isSignIn: true)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Quick Connect, with the code as the one thing on the page.
struct GratisMacQuickConnectCode: View {

    let code: String

    @ContentBuilder
    var body: some View {
        VStack(spacing: 30) {
            GratisLogo(size: .compact, showsMakerLine: false)
                .scaleEffect(1.8)
                .padding(.vertical, 14)

            HStack(spacing: 10) {
                ForEach(Array(code.enumerated()), id: \.offset) { _, digit in
                    Text(String(digit))
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.gratisAcid)
                        .frame(width: 58, height: 72)
                        .background(Color.gratisSurface, in: .rect(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.gratisAcid.opacity(0.24))
                        }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: code))

            VStack(alignment: .leading, spacing: 16) {
                step(1, L10n.quickConnectStep1)
                step(2, L10n.quickConnectStep2)
                step(3, L10n.gratisMacQuickConnectStep3)
            }
            .frame(maxWidth: 420)

            ProgressView()
                .tint(Color.gratisAcid)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ContentBuilder
    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(number, format: .number)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.gratisInk)
                .frame(width: 24, height: 24)
                .background(Color.gratisAcid, in: .circle)

            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Color.gratisText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Parts

private struct GratisMacField: ViewModifier {

    let systemImage: String
    let isFocused: Bool

    @ContentBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        HStack(spacing: 11) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .foregroundStyle(isFocused ? Color.gratisAcid : Color.gratisMuted)
                .frame(width: 18)

            content
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(Color.gratisText)
                .tint(Color.gratisAcid)
                .focusEffectDisabled()
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Color(red: 13 / 255, green: 16 / 255, blue: 13 / 255).opacity(0.9), in: shape)
        .overlay {
            shape.strokeBorder(isFocused ? Color.gratisAcid : Color.gratisEdge)
        }
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.gratisAcid.opacity(0.16), lineWidth: 3)
                    .padding(-3)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

struct GratisMacUserTile: View {

    @Environment(\.isEnabled)
    private var isEnabled

    @State
    private var isUnderPointer = false

    let name: String
    var userID: String?
    /// Nil for the tile that adds a user.
    var source: ImageSource?
    let size: CGFloat
    var isChosen = false
    let action: () -> Void

    private var isLit: Bool {
        isChosen || (isUnderPointer && isEnabled)
    }

    @ContentBuilder
    var body: some View {
        Button(action: action) {
            VStack(spacing: size * 0.12) {
                picture
                    .frame(width: size, height: size)
                    .clipShape(.circle)
                    .padding(4)
                    .overlay {
                        Circle()
                            .strokeBorder(isLit ? Color.gratisAcid : Color.gratisEdge, lineWidth: isLit ? 2.5 : 1)
                    }
                    .shadow(color: Color.gratisAcid.opacity(isLit ? 0.28 : 0), radius: 15)

                Text(name)
                    .font(.system(size: max(13, size * 0.145), weight: .semibold))
                    .foregroundStyle(isLit ? Color.gratisAcid : Color.gratisText)
                    .lineLimit(1)
            }
            .frame(width: size + 22)
            .contentShape(.rect)
            .offset(y: isUnderPointer && isEnabled ? -3 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isUnderPointer = $0 }
        .animation(.easeOut(duration: 0.18), value: isLit)
    }

    /// A user with no picture gets the first letter of the name.
    @ContentBuilder
    private var letter: some View {
        ZStack {
            LinearGradient(colors: [.gratisHigh, .gratisSurface], startPoint: .top, endPoint: .bottom)

            Text(name.prefix(1).uppercased())
                .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.gratisAcid)
        }
    }

    @ContentBuilder
    private var picture: some View {
        if let source {
            if source.url == nil {
                letter
            } else {
                ImageView(source)
                    .image { $0.aspectRatio(contentMode: .fill) }
                    .placeholder { _ in letter }
                    .failure { letter }
            }
        } else {
            ZStack {
                Color.gratisSurface

                Image(systemName: "plus")
                    .font(.system(size: size * 0.3, weight: .bold))
                    .foregroundStyle(isLit ? Color.gratisAcid : Color.gratisMuted)
            }
        }
    }
}

struct GratisMacRoundButton: View {

    @State
    private var isUnderPointer = false

    let systemImage: String
    let label: String
    let action: () -> Void

    @ContentBuilder
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isUnderPointer ? Color.gratisAcid : Color.gratisText)
                .frame(width: 34, height: 34)
                .background(isUnderPointer ? Color.gratisAcid.opacity(0.12) : Color.gratisSurface, in: .circle)
                .overlay {
                    Circle().strokeBorder(Color.gratisEdge)
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isUnderPointer = $0 }
        .animation(.easeOut(duration: 0.18), value: isUnderPointer)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Tiles from the middle out, in as many rows as they need.
struct GratisMacCenteredRows: Layout {

    let spacing: CGFloat

    private func rows(_ sizes: [CGSize], width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = []
        var used: CGFloat = 0

        for (index, size) in sizes.enumerated() {
            if rows.isEmpty || used + spacing + size.width > width {
                rows.append([index])
                used = size.width
            } else {
                rows[rows.count - 1].append(index)
                used += spacing + size.width
            }
        }

        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rows = rows(sizes, width: proposal.width ?? .infinity)
        let widths = rows.map { row in row.reduce(CGFloat(row.count - 1) * spacing) { $0 + sizes[$1].width } }
        let heights = rows.map { row in row.map { sizes[$0].height }.max() ?? 0 }

        return CGSize(
            width: widths.max() ?? 0,
            height: heights.reduce(CGFloat(max(0, rows.count - 1)) * spacing, +)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY

        for row in rows(sizes, width: proposal.width ?? bounds.width) {
            let width = row.reduce(CGFloat(row.count - 1) * spacing) { $0 + sizes[$1].width }
            var x = bounds.midX - width / 2

            for index in row {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += sizes[index].width + spacing
            }

            y += (row.map { sizes[$0].height }.max() ?? 0) + spacing
        }
    }
}
#endif
