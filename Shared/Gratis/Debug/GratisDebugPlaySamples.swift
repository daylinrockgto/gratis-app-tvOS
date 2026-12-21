//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

#if DEBUG
/// Debug builds: what a title page's Play button would do in the first two seconds after the page opens.
///
/// Every 100 ms from the moment the page appears: whether the page shows its content (before that it shows a
/// spinner and there is no button), the button's label, whether it is enabled, and the point a press would start
/// from. The copy of the item the page was opened with, the row's copy, is noted once at the start. The last ten
/// pages are kept in `Library/Caches/GratisDebug/playsamples.json`.
@MainActor
private enum GratisDebugPlaySampleLog {

    static var pages: [[String: Any]] = []

    static func add(_ page: [String: Any]) {
        pages = Array((pages + [page]).suffix(10))
        GratisDebugRequest.write(["pages": pages], to: "playsamples.json")
    }
}

private struct GratisDebugPlaySampler: ViewModifier {

    let provider: ItemContentGroupProvider
    let isContentShown: () -> Bool

    @State
    private var task: Task<Void, Never>?

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .onAppear {
                guard task == nil else { return }

                let opened = ContinuousClock.now
                let rowCopy = provider.item.userData?.playbackPositionTicks.map { Double($0) / 10_000_000 }
                let name = provider.item.displayTitle

                task = Task { @MainActor in
                    var samples: [[String: Any]] = []

                    for step in 0 ... 20 {
                        let due = opened + .milliseconds(step * 100)
                        try? await Task.sleep(until: due, clock: .continuous)

                        guard !Task.isCancelled else { break }

                        let intent = provider.playbackIntent
                        let start = intent.map { $0.configuration.startSeconds ?? $0.item.startSeconds ?? .zero }
                        let ms = (ContinuousClock.now - opened).components

                        samples.append([
                            "ms": Int(ms.seconds * 1000 + ms.attoseconds / 1_000_000_000_000_000),
                            "shown": isContentShown(),
                            "label": intent?.item.playButtonLabel ?? L10n.play,
                            "enabled": intent != nil,
                            "start": start.map { Double($0.components.seconds) } ?? -1,
                        ])
                    }

                    GratisDebugPlaySampleLog.add([
                        "title": name,
                        "rowCopyStart": rowCopy ?? -1,
                        "opened": Date.now.timeIntervalSince1970 - 2,
                        "samples": samples,
                    ])
                }
            }
    }
}
#endif

extension View {

    /// Debug builds: see `GratisDebugPlaySampler`. Release builds: nothing.
    @ContentBuilder
    func gratisDebugPlaySamples(_ provider: ItemContentGroupProvider, isContentShown: @escaping () -> Bool) -> some View {
        #if DEBUG
        modifier(GratisDebugPlaySampler(provider: provider, isContentShown: isContentShown))
        #else
        self
        #endif
    }
}
