import AccountTestSupport
import Foundation
import SwiftSignalKit
import TelegramCore
import XCTest
@testable import TelegramMediaResources

final class FetchManagerTests: XCTestCase {
    private func key(_ id: Int32, elevated: Bool = false, index: Int32? = nil, ref: FetchManagerPriority? = .userInitiated) -> FetchManagerPriorityKey {
        FetchManagerPriorityKey(locationKey: .messageId(EngineMessage.Id(peerId: EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(1)), namespace: Namespaces.Message.Cloud, id: id)), hasElevatedPriority: elevated, userInitiatedPriority: index, topReference: ref)
    }

    func testPriorityKeyOrderingTopEntryAndUserMapping() {
        XCTAssertTrue(key(9, index: 1) < key(1, index: 2))
        XCTAssertTrue(key(9, index: 1) < key(1, elevated: true))
        XCTAssertTrue(key(9, elevated: true) < key(1))
        XCTAssertTrue(key(9) < key(1, ref: nil))
        XCTAssertTrue(key(1) < key(2)); XCTAssertFalse(key(2) < key(2))
        XCTAssertEqual([FetchManagerPriority.userInitiated, .userInitiated].max(), .userInitiated)
        XCTAssertFalse(FetchManagerPriority.userInitiated < .userInitiated)

        let cases: [(String, Int?, Bool, (String, Int)?, String?, Int?)] = [
            ("paused", 1, true, nil, nil, nil), ("paused", 1, true, ("running", 5), "running", 5),
            ("running", 5, true, ("running", 5), nil, nil), ("new", 3, false, nil, "new", 3),
            ("urgent", 1, false, ("running", 5), "urgent", 1), ("running", 9, false, ("running", 5), nil, nil),
            ("later", 9, false, ("running", 5), "running", 5), ("running", nil, false, ("running", 5), nil, nil),
            ("other", nil, false, ("running", 5), "running", 5),
        ]
        for (id, prio, paused, current, expId, expPrio) in cases {
            let top = fetchTopEntry(afterUpdating: id, priority: prio, isPaused: paused, currentTop: current)
            XCTAssertEqual(top?.0, expId); XCTAssertEqual(top?.1, expPrio)
        }

        let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudChannel, id: ._internalFromInt64Value(42))
        XCTAssertEqual(fetchUserLocation(.chat(peerId)), .peer(peerId))
        for (cat, type) in [(.image, .image), (.video, .video), (.file, .file), (.audio, .audio), (.generic, .other), (.call, .other), (.stickers, .other), (.voiceMessages, .other)] as [(MediaResourceStatsCategory, MediaResourceUserContentType)] {
            XCTAssertEqual(fetchUserContentType(cat), type)
        }
    }

    func testFailedDownloadLeavesTheQueueAndTheNextOneStarts() throws {
        try withDownloads { downloads in
            let first = downloads.start(file: 1, message: 1)
            let second = downloads.start(file: 2, message: 2)
            XCTAssertTrue(waitUntil { downloads.requested == [1] && first.status == .Fetching(isActive: true, progress: 0) && second.status == .Fetching(isActive: false, progress: 0) })

            downloads.fail(0)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2] })
            XCTAssertTrue(waitUntil { first.status == .Remote(progress: 0) })
            XCTAssertTrue(waitUntil { downloads.queued == [2] })

            downloads.finish(1)
            XCTAssertTrue(waitUntil { second.status == .Local && downloads.queued.isEmpty })
            XCTAssertEqual(first.status, .Remote(progress: 0))
            let recent = try downloads.recent()
            XCTAssertEqual(recent.map { $0.messageId.id }, [2])
            XCTAssertEqual(recent.map(\.resourceId), [makeTestFile(id: 2).resource.id.stringRepresentation])
            XCTAssertEqual(recent.map(\.isSeen), [false])
            XCTAssertEqual(downloads.requested, [1, 2])

            let again = downloads.start(file: 1, message: 1)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
            downloads.finish(2)
            XCTAssertTrue(waitUntil { again.status == .Local && first.status == .Local && downloads.queued.isEmpty })
        }
    }

    func testAutomaticDownloadIsStoredOnceAndOpeningTheCachedFileDoesNotAddItToHistory() throws {
        try withDownloads { downloads in
            let automatic = downloads.start(file: 1, message: 1, userInitiated: false)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.finish(0)
            XCTAssertTrue(waitUntil { automatic.status == .Local && downloads.store.messages == [1] })
            let cached = downloads.start(file: 1, message: 2)
            XCTAssertTrue(waitUntil { cached.status == .Local && downloads.queued.isEmpty })
            XCTAssertEqual(downloads.requested, [1])
            XCTAssertEqual(downloads.store.messages, [1])
            XCTAssertTrue(try downloads.recent().isEmpty)
        }
    }

    func testAFileWithoutAUsableMessageReferenceIsNotSavedOrListed() throws {
        try withDownloads { downloads in
            let row = downloads.start(file: 1, message: 1, accessHash: nil)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.finish(0)
            XCTAssertTrue(waitUntil { row.status == .Local && downloads.queued.isEmpty })
            XCTAssertTrue(downloads.store.messages.isEmpty)
            XCTAssertTrue(try downloads.recent().isEmpty)
        }
    }

    func testFailedAutomaticDownloadIsNotRepeated() throws {
        try withDownloads { downloads in
            let automatic = downloads.start(file: 1, message: 1, userInitiated: false)
            let next = downloads.start(file: 2, message: 2, userInitiated: false)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.fail(0)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2] })
            downloads.fail(1)
            XCTAssertTrue(waitUntil { automatic.status == .Remote(progress: 0) && next.status == .Remote(progress: 0) })
            automatic.fetch.dispose()
            XCTAssertFalse(waitUntil(timeout: 0.5) { downloads.requested.count != 2 })
        }
    }

    func testFailedFullDownloadAfterUpgradingActivePartialDownload() throws {
        try withDownloads { downloads in
            let partial = downloads.start(file: 1, message: 1, userInitiated: false, ranges: IndexSet(integersIn: 0 ..< 1024))
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            let top = downloads.start(file: 2, message: 2)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2] })
            let full = downloads.start(file: 1, message: 1)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
            downloads.fail(2)
            XCTAssertTrue(waitUntil { downloads.queued == [2] && partial.status == .Remote(progress: 0) && full.status == .Remote(progress: 0) })
            XCTAssertEqual(top.status, .Fetching(isActive: true, progress: 0))
        }
    }

    func testFinishedAndCancelledDownloadsLetTheNextOneStart() throws {
        try withDownloads { downloads in
            let first = downloads.start(file: 1, message: 1)
            let second = downloads.start(file: 2, message: 2)
            let third = downloads.start(file: 3, message: 3)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.finish(0)
            XCTAssertTrue(waitUntil { first.status == .Local && downloads.requested == [1, 2] })

            downloads.cancel(file: 2, message: 2)
            XCTAssertTrue(waitUntil { second.status == .Remote(progress: 0) && downloads.requested == [1, 2, 3] && downloads.queued == [3] })
            downloads.fail(1)
            XCTAssertFalse(waitUntil(timeout: 0.5) { downloads.queued != [3] || downloads.requested.count != 3 })
            downloads.finish(2)
            XCTAssertTrue(waitUntil { third.status == .Local && downloads.queued.isEmpty })
            XCTAssertEqual(try downloads.recent().map { $0.messageId.id }, [3, 1])
            XCTAssertEqual(downloads.store.messages, [1, 3])
        }
    }

    func testPausedDownloadStaysQueuedAndCanFailAfterResume() throws {
        try withDownloads { downloads in
            let first = downloads.start(file: 1, message: 1)
            let second = downloads.start(file: 2, message: 2)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.pause(file: 1, true)
            XCTAssertTrue(waitUntil { first.status == .Paused(progress: 0) && downloads.requested == [1, 2] && downloads.queued == [1, 2] })
            downloads.fail(0)
            XCTAssertFalse(waitUntil(timeout: 0.5) { first.status != .Paused(progress: 0) || downloads.queued != [1, 2] })

            downloads.finish(1)
            XCTAssertTrue(waitUntil { second.status == .Local && downloads.queued == [1] })
            XCTAssertEqual(first.status, .Paused(progress: 0))
            downloads.pause(file: 1, false)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
            downloads.fail(2)
            XCTAssertTrue(waitUntil { first.status == .Remote(progress: 0) && downloads.queued.isEmpty })
            XCTAssertFalse(waitUntil(timeout: 0.5) { downloads.requested.count != 3 })
        }
    }

    func testFileQueuedFromTwoMessagesIsTriedOncePerMessage() throws {
        try withDownloads { downloads in
            let first = downloads.start(file: 1, message: 1)
            let second = downloads.start(file: 1, message: 2)
            XCTAssertTrue(waitUntil { downloads.requested == [1] && downloads.queued == [1, 2] })
            downloads.fail(0)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 1] && downloads.queued == [2] })
            downloads.fail(1)
            XCTAssertTrue(waitUntil { downloads.queued.isEmpty })
            XCTAssertTrue(waitUntil { first.status == .Remote(progress: 0) && second.status == .Remote(progress: 0) })
            XCTAssertFalse(waitUntil(timeout: 0.5) { downloads.requested.count != 2 })
        }
    }

    func testCancellingAFileQueuedFromTwoMessagesStopsBothAndFreesTheQueue() throws {
        let cancels: [(Downloads) -> Void] = [
            { $0.cancel(file: 1, message: 1) },
            { $0.cancel(file: 1, message: 2) },
            { $0.cancel(file: 1) }
        ]
        for cancel in cancels {
            try withDownloads { downloads in
                let first = downloads.start(file: 1, message: 1)
                let second = downloads.start(file: 1, message: 2)
                let next = downloads.start(file: 2, message: 3)
                XCTAssertTrue(waitUntil { downloads.requested == [1] && downloads.queued == [1, 2, 3] })
                cancel(downloads)
                XCTAssertTrue(waitUntil { downloads.requested == [1, 2] && downloads.queued == [3] })
                XCTAssertTrue(waitUntil { first.status == .Remote(progress: 0) && second.status == .Remote(progress: 0) })
                downloads.finish(1)
                XCTAssertTrue(waitUntil { next.status == .Local && downloads.queued.isEmpty })

                let again = downloads.start(file: 1, message: 2)
                XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
                downloads.finish(2)
                XCTAssertTrue(waitUntil { again.status == .Local && downloads.queued.isEmpty })
            }
        }
    }

    func testPausingAFileQueuedFromTwoMessagesPausesBothUntilResume() throws {
        try withDownloads { downloads in
            let first = downloads.start(file: 1, message: 1)
            let second = downloads.start(file: 1, message: 2)
            let next = downloads.start(file: 2, message: 3)
            XCTAssertTrue(waitUntil { downloads.requested == [1] && downloads.queued == [1, 2, 3] })
            downloads.pause(file: 1, true)
            XCTAssertTrue(waitUntil { first.status == .Paused(progress: 0) && second.status == .Paused(progress: 0) })
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2] })
            downloads.finish(1)
            XCTAssertTrue(waitUntil { next.status == .Local && downloads.queued == [1, 2] })

            downloads.pause(file: 1, false)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
            downloads.finish(2)
            XCTAssertTrue(waitUntil { first.status == .Local && second.status == .Local && downloads.queued.isEmpty })
        }
    }

    func testAFileRemovedFromTheCacheCanBeDownloadedAgainFromTheSameRows() throws {
        try withDownloads { downloads in
            let rows = [downloads.start(file: 1, message: 1), downloads.start(file: 1, message: 2)], other = downloads.start(file: 2, message: 3)
            XCTAssertTrue(waitUntil { downloads.requested == [1] })
            downloads.finish(0)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2] })
            downloads.finish(1)
            XCTAssertTrue(waitUntil { (rows + [other]).allSatisfy { $0.status == .Local } && downloads.queued.isEmpty })

            downloads.remove(file: 1)
            XCTAssertTrue(waitUntil { rows.allSatisfy { $0.status == .Remote(progress: 0) } })
            XCTAssertEqual(other.status, .Local)
            XCTAssertEqual(downloads.requested, [1, 2])

            let again = downloads.start(file: 1, message: 1)
            XCTAssertTrue(waitUntil { downloads.requested == [1, 2, 1] })
            downloads.finish(2)
            XCTAssertTrue(waitUntil { (rows + [again]).allSatisfy { $0.status == .Local } })
        }
    }

    private func withDownloads(_ body: (Downloads) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { OfflineAccount.removeAccountDirectory(root) }
        try body(Downloads(at: root))
    }
}

private func waitUntil(timeout: Double = 5, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return condition()
}

private func makeTestFile(id: Int64) -> TelegramMediaFile {
    TelegramMediaFile(fileId: EngineMedia.Id(namespace: 0, id: id), partialReference: nil, resource: LocalFileMediaResource(fileId: id), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "application/octet-stream", size: 1024, attributes: [], alternativeRepresentations: [])
}

private final class Downloads {
    final class Store: DownloadedMediaStoreManager {
        private let saved = Atomic<[Int32]>(value: [])
        var messages: [Int32] { saved.with { $0 } }

        func store(_ media: AnyMediaReference) {
            guard case let .message(message, _) = media, let id = message.id else { return }
            _ = saved.modify { $0 + [id.id] }
        }
    }

    let store = Store()

    final class Row {
        var status: EngineMediaResourceStatus?
        let fetch: Disposable
        let observation = MetaDisposable()

        init(fetch: Disposable) { self.fetch = fetch }

        deinit {
            fetch.dispose()
            observation.dispose()
        }
    }

    private typealias Request = (file: Int64, subscriber: Subscriber<EngineMediaResourceDataFetchResult, EngineMediaResourceDataFetchError>)

    private let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(1))
    private let requests = Atomic<[Request]>(value: [])
    private let manager: FetchManagerImpl
    private let engine: TelegramEngine
    private let summary = MetaDisposable()
    private(set) var queued: [Int32] = []

    var requested: [Int64] { requests.with { $0.map(\.file) } }

    init(at root: URL) throws {
        let defaults = OfflineAccount.methods
        let methods = AccountAuxiliaryMethods(fetchResource: { [requests] _, resource, _, _ in
            guard let file = resource as? LocalFileMediaResource else { return nil }
            return Signal { subscriber in
                _ = requests.modify { $0 + [(file.fileId, subscriber)] }
                return EmptyDisposable
            }
        }, fetchResourceMediaReferenceHash: defaults.fetchResourceMediaReferenceHash,
           prepareSecretThumbnailData: defaults.prepareSecretThumbnailData, backgroundUpload: defaults.backgroundUpload)
        let account = try OfflineAccount.open(at: root.path, methods: methods).account
        setupAccount(account)
        engine = TelegramEngine(account: account)
        manager = FetchManagerImpl(engine: engine, storeManager: store)
        summary.set(manager.entriesSummary.start(next: { [weak self] entries in
            self?.queued = entries.compactMap { if case let .messageId(id) = $0.id.locationKey { return id.id }; return nil }
        }))
    }

    deinit { summary.dispose() }

    private func id(_ message: Int32) -> EngineMessage.Id { EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Cloud, id: message) }

    func start(file: Int64, message: Int32, accessHash: TelegramPeerAccessHash? = .personal(1), userInitiated: Bool = true, ranges: IndexSet = IndexSet(integersIn: 0 ..< Int(Int32.max))) -> Row {
        let media = makeTestFile(id: file)
        let user = TelegramUser(id: peerId, accessHash: accessHash, firstName: "Test", lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
        let reference = AnyMediaReference.message(message: MessageReference(peer: user, author: nil, id: id(message), timestamp: 1, incoming: true, secret: false, threadId: nil), media: media)
        let row = Row(fetch: manager.interactivelyFetched(category: .file, location: .chat(peerId), locationKey: .messageId(id(message)), mediaReference: reference, resourceReference: reference.resourceReference(media.resource), ranges: ranges, statsCategory: .file, elevatedPriority: false, userInitiated: userInitiated).start())
        row.observation.set(manager.fetchStatus(category: .file, location: .chat(peerId), locationKey: .messageId(id(message)), resource: EngineMediaResource(media.resource)).start(next: { [weak row] in row?.status = $0 }))
        return row
    }

    func cancel(file: Int64, message: Int32) {
        manager.cancelInteractiveFetches(category: .file, location: .chat(peerId), locationKey: .messageId(id(message)), resource: EngineMediaResource(makeTestFile(id: file).resource))
    }

    func cancel(file: Int64) {
        manager.cancelInteractiveFetches(resourceId: makeTestFile(id: file).resource.id.stringRepresentation)
    }

    func remove(file: Int64) {
        _ = engine.resources.removeCachedResources(ids: [.init(makeTestFile(id: file).resource.id)], force: true, notify: true).start()
    }

    func recent() throws -> [RecentDownloadItem] {
        let list = TelegramEngine.EngineData.Item.OrderedLists.ListItems(collectionId: Namespaces.OrderedItemList.RecentDownloads)
        return try OfflineAccount.first(engine.data.get(list)).map { try XCTUnwrap($0.contents.get(RecentDownloadItem.self)) }
    }

    func pause(file: Int64, _ isPaused: Bool) {
        manager.toggleInteractiveFetchPaused(resourceId: makeTestFile(id: file).resource.id.stringRepresentation, isPaused: isPaused)
    }

    private func subscriber(_ index: Int) -> Subscriber<EngineMediaResourceDataFetchResult, EngineMediaResourceDataFetchError>? {
        requests.with { $0.indices.contains(index) ? $0[index].subscriber : nil }
    }

    func fail(_ index: Int) { subscriber(index)?.putError(.generic) }

    func finish(_ index: Int) {
        let subscriber = subscriber(index)
        subscriber?.putNext(.dataPart(resourceOffset: 0, data: Data(repeating: 1, count: 1024), range: 0 ..< 1024, complete: true))
        subscriber?.putCompletion()
    }
}
