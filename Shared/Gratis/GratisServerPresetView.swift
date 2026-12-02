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
/// With a preset address the app connects by itself and opens sign in.
/// If the server cannot be reached the server screen opens with the address filled in.
/// Without a preset this shows a Connect button, as upstream did.
struct GratisServerPresetView: View {

    @AdaptiveLayout
    private var viewLayout

    @AppTheme
    private var theme

    @Router
    private var router

    @StateObject
    private var viewModel = ConnectToServerViewModel()

    @State
    private var didAttempt = false

    private var isConnecting: Bool {
        GratisServerPreset.address != nil && (!didAttempt || viewModel.state == .connecting)
    }

    private func connect() {
        guard let address = GratisServerPreset.address else { return }

        didAttempt = true
        viewModel.connect(url: address)
    }

    private func onEvent(_ event: ConnectToServerViewModel._Event) {
        switch event {
        case let .connected(server), let .duplicateServer(server):
            router.route(to: .userSignIn(server: server))
            Notifications[.didConnectToServer].post(server)

        case .error:
            router.route(to: .connectToServer)
        }
    }

    @ContentBuilder
    var body: some View {
        ZStack {
            if isConnecting {
                GratisSplashView()
            } else {
                VStack(spacing: 40) {
                    GratisLogo()

                    Button {
                        router.route(to: .connectToServer)
                    } label: {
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
                    .frame(maxWidth: 400)
                }
            }
        }
        .onFirstAppear(perform: connect)
        .onReceive(viewModel.events, perform: onEvent)
    }
}
