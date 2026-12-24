//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// Downloads the first segment of the stream that follows a stall's step down, while MPV opens nothing yet, and times it
/// as it arrives. The rule is `GratisFirstSegment`; `GratisTranscodeStart` gives MPV the file.
///
/// The download has no limit on how long it takes, only the request's 30 s without data. The hold has one
/// (`GratisHoldLimit`): when it comes, `GratisTranscodeStart` cancels the download and MPV reads the segment itself.
enum GratisHeldSegment {

    /// What to do when the segment is too slow. Called once, at the segment's deadline. True when another load takes
    /// this one's place, which ends the download. False keeps it going: this stream is the one that will play.
    typealias TooSlow = @MainActor @Sendable (_ film: Double, _ verdict: GratisFirstSegment.Verdict) -> Bool

    struct Hold: Sendable {

        let tooSlow: TooSlow
    }

    /// A segment that is in.
    struct Arrived: Sendable {

        /// From the request to the server's answer, the transcode's start included.
        let answer: Duration
        let film: Double
        let bytes: Int64
        /// From the segment's first byte to its last.
        let seconds: Double
        let verdict: GratisFirstSegment.Verdict
    }

    enum Failure: Error {

        case status(Int)
        case noData
    }

    /// Another load took this one's place.
    struct Superseded: Error {}

    private enum Event: Sendable {

        case answered(status: Int)
        case data(Data, at: TimeInterval)
        case deadline
        case finished(Error?, at: TimeInterval)
    }

    /// Turns the download's callbacks into events in the order they came, each with its time.
    private final class Receiver: NSObject, URLSessionDataDelegate {

        let events: AsyncStream<Event>
        let continuation: AsyncStream<Event>.Continuation

        override init() {
            (events, continuation) = AsyncStream.makeStream(of: Event.self)
        }

        func urlSession(
            _: URLSession,
            dataTask _: URLSessionDataTask,
            didReceive response: URLResponse,
            completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
        ) {
            continuation.yield(.answered(status: (response as? HTTPURLResponse)?.statusCode ?? 0))
            completionHandler(.allow)
        }

        func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive data: Data) {
            continuation.yield(.data(data, at: ProcessInfo.processInfo.systemUptime))
        }

        func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
            continuation.yield(.finished(error, at: ProcessInfo.processInfo.systemUptime))
            continuation.finish()
        }
    }

    /// Downloads `request`, which plays for `film` seconds, into `file`.
    static func download(_ request: URLRequest, film: Double, to file: URL, hold: Hold) async throws -> Arrived {
        guard var timing = GratisFirstSegment(film: film) else { throw Failure.noData }

        let receiver = Receiver()
        let task = URLSession.shared.dataTask(with: request)
        task.delegate = receiver

        let asked = ContinuousClock.now
        var answer: Duration?
        var body = Data()
        var timer: Task<Void, Never>?
        var isTold = false

        defer {
            timer?.cancel()
            task.cancel()
        }

        task.resume()

        for await event in receiver.events {
            switch event {
            case let .answered(status):
                guard (200 ..< 300).contains(status) else { throw Failure.status(status) }

                answer = asked.duration(to: .now)

            case let .data(data, at):
                body.append(data)
                _ = timing.received(Int64(data.count), at: at)

                if timer == nil, let deadline = timing.deadline {
                    timer = Task {
                        try? await Task.sleep(for: .seconds(max(0, deadline - ProcessInfo.processInfo.systemUptime)))
                        guard !Task.isCancelled else { return }

                        receiver.continuation.yield(.deadline)
                    }
                }

            case .deadline:
                _ = timing.look(at: ProcessInfo.processInfo.systemUptime)

            case let .finished(error, at):
                if let error {
                    throw error
                }

                let verdict = timing.finished(at: at)

                guard let answer, let firstByteAt = timing.firstByteAt else { throw Failure.noData }

                if case .tooSlow = verdict, !isTold, await hold.tooSlow(film, verdict) {
                    throw Superseded()
                }

                try body.write(to: file, options: .atomic)

                return Arrived(answer: answer, film: film, bytes: timing.bytes, seconds: at - firstByteAt, verdict: verdict)
            }

            if case .tooSlow = timing.verdict, !isTold {
                isTold = true

                if await hold.tooSlow(film, timing.verdict) {
                    throw Superseded()
                }
            }
        }

        // The events end early only when this task is cancelled.
        throw CancellationError()
    }
}
