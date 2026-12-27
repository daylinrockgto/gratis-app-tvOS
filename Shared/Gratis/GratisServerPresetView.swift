//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// Takes the place of upstream's "connect to a server" prompt when no server is stored.
///
/// Release builds have no preset, so a fresh install shows the server screen here: the
/// address, then Connect, which opens sign in with Quick Connect or a user name and password.
/// It uses upstream's `ConnectToServerViewModel`, so the networking is upstream's.
///
/// A debug build with a preset address connects by itself and opens sign in. If that
/// server cannot be reached the same server screen shows with the address filled in.
struct GratisServerPresetView: View {

    @AdaptiveLayout
    private var viewLayout

    @AppTheme
    private var theme

    @FocusState
    private var isURLFocused: Bool

    @Router
    private var router

    @StateObject
    private var viewModel = ConnectToServerViewModel()

    @State
    private var didAttempt = false

    @State
    private var url: String = GratisServerPreset.address ?? ""

    /// The splash covers the preset's own attempt only. A typed address keeps the form on screen.
    private var isConnectingToPreset: Bool {
        GratisServerPreset.address != nil && (!didAttempt || (viewModel.state == .connecting && !isManual))
    }

    @State
    private var isManual = false

    private func connectToPreset() {
        guard let address = GratisServerPreset.address else { return }

        didAttempt = true
        viewModel.connect(url: address)
    }

    private func connect() {
        isManual = true
        isURLFocused = false
        viewModel.connect(url: url)
    }

    private func onEvent(_ event: ConnectToServerViewModel._Event) {
        switch event {
        case let .connected(server), let .duplicateServer(server):
            UIDevice.feedback(.success)
            #if !targetEnvironment(macCatalyst)
            // On the Mac sign in is the page itself, not a sheet over it.
            router.route(to: .userSignIn(server: server))
            #endif
            Notifications[.didConnectToServer].post(server)

        case .error:
            UIDevice.feedback(.error)
            isManual = true
        }
    }

    // MARK: - Server form

    @ContentBuilder
    private var connectButton: some View {
        if viewModel.state == .connecting {
            Button(role: .cancel) {
                viewModel.cancel()
            } label: {
                Text(L10n.cancel)
                    .frame(maxWidth: .infinity)
            }
            .fontWeight(.semibold)
            .backport
            .buttonStyle(.glassProminent.shadow(false))
            #if os(iOS)
            .controlSize(.large)
            .frame(minHeight: viewLayout.controlHeight)
            #else
            .frame(height: viewLayout.controlHeight)
            #endif
        } else {
            Button(action: connect) {
                Text(L10n.connect)
                    .frame(maxWidth: .infinity)
            }
            .fontWeight(.semibold)
            .backport
            .buttonStyle(.glassProminent.shadow(false))
            .tint(theme.accentColor)
            #if os(iOS)
            .controlSize(.large)
            .frame(minHeight: viewLayout.controlHeight)
            #else
            .frame(height: viewLayout.controlHeight)
            #endif
            .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @ContentBuilder
    private var serverForm: some View {
        VStack(spacing: viewLayout.value(standard: 24, large: 40)) {
            GratisLogo()

            VStack(spacing: viewLayout.value(standard: 8, large: 16)) {
                Text(L10n.connectToServer)
                    .font(.title3)
                    .fontWeight(.semibold)

                Text(L10n.gratisServerAddressHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            TextField(L10n.gratisServerAddress, text: $url)
                .disableAutocorrection(true)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .submitLabel(.go)
                .onSubmit {
                    if !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        connect()
                    }
                }
                .focused($isURLFocused)
                #if os(iOS)
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: viewLayout.controlHeight)
                #endif
                .accessibilityIdentifier("gratisServerAddress")

            connectButton

            if viewModel.state == .connecting {
                ProgressView()
            }
        }
        .frame(maxWidth: viewLayout.value(standard: 400, large: 800))
        .padding(.horizontal)
    }

    @ContentBuilder
    var body: some View {
        ZStack {
            if isConnectingToPreset {
                GratisSplashView()
            } else {
                serverForm
            }
        }
        .onFirstAppear {
            if GratisServerPreset.address != nil {
                connectToPreset()
            } else {
                isURLFocused = true
            }
        }
        .onReceive(viewModel.events, perform: onEvent)
        .errorMessage($viewModel.error)
    }
}
