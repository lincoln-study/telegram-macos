import Foundation
import LoomCore
import Postbox
import SwiftSignalKit
import TelegramCore

final class ClientPins {
    private struct Hidden: Codable { let ids: [MessageId] }

    private static let prefix = "client-pinned:"
    private static let button: CGFloat = 52

    private unowned let app: ClientApp
    private let account: Account
    private let engine: TelegramEngine
    private let history: ClientHistory
    private let media: ClientMedia
    private let pages: ClientPages
    private let menus: ClientMenus
    private let view = MetaDisposable()
    private var bar: ClientPinnedBar?
    private weak var page: Screen?
    private(set) weak var list: ClientHistory?
    private var messages: [Message] = []
    private var hidden: Set<MessageId> = []
    private var newest: MessageIndex?
    private var visited: MessageIndex?
    private var shown: ClientPinnedBar.Pin?
    private var stills: [String: ClientSharedStill] = [:]
    private var isOpen = false
    private var leaving: ClientTimer?
    var canPin = false { didSet { showList() } }
    var isSelecting = false { didSet { page?.show(["selecting": .bool(isSelecting)]) } }

    private var labels: ClientLabels { history.labels }
    private var current: Message? { messages.first { $0.id == shown?.id } }
    var latest: MessageId? { messages.last?.id }

    init(_ app: ClientApp, account: Account, history: ClientHistory, media: ClientMedia, pages: ClientPages, menus: ClientMenus) {
        (self.app, self.account, self.history, self.media, self.pages, self.menus) = (app, account, history, media, pages, menus)
        engine = TelegramEngine(account: account)
        app.place(nil, "pins")
        app.show(["pinned": false])
        history.looked = { [weak self] in self?.look($0) }
        let key = Self.key(history.peerId)
        let pinned = account.viewTracker.aroundMessageHistoryViewForLocation(history.place.location, index: .upperBound, anchorIndex: .upperBound, count: 100, fixedCombinedReadStates: nil, tag: .tag(.pinned))
        let hidden = account.postbox.transaction { $0.getNoticeEntry(key: key)?.get(Hidden.self)?.ids ?? [] }
        view.set((combineLatest(pinned, hidden) |> deliverOnMainQueue).start(next: { [weak self] update, hidden in
            guard let self, !update.0.isLoading || !update.0.entries.isEmpty else { return }
            messages = update.0.entries.map(\.message)
            self.hidden.formUnion(hidden)
            show()
            isOpen = true
        }))
    }

    deinit { view.dispose() }

    private static func key(_ peerId: PeerId) -> NoticeEntryKey {
        let key = ValueBoxKey(length: 8)
        key.setInt64(0, value: peerId.toInt64())
        return NoticeEntryKey(namespace: ValueBoxKey("clientHiddenPins"), key: key)
    }

    static func choice(_ pins: [MessageIndex], hidden: Set<MessageId>, newest: MessageIndex?, visited: MessageIndex?, _ menus: ClientMenus) -> Int? {
        let facts = pins.map { pin -> Value in
            ["sameThread": true, "accountThread": false, "inRange": .bool(newest.map { pin <= $0 } == true), "dismissed": .bool(hidden.contains(pin.id)), "atLimit": .bool(visited.map { pin >= $0 } == true)]
        }
        let index = menus.ask("chat.screen.mode-policy", "format", [["kind": "pinnedIndex", "thread": false, "pins": .list(facts)]]).asInt
        return index.flatMap { pins.indices.contains($0) && !hidden.contains(pins[$0].id) ? $0 : nil }
    }

    private func look(_ visible: [MessageId]) {
        newest = visible.last.flatMap(history.message)?.index
        if let visited, !visible.contains(visited.id) { self.visited = nil }
        show()
    }

    private func show() {
        defer { showList() }
        let next = Self.choice(messages.map(\.index), hidden: hidden, newest: newest, visited: visited, menus).map { describe(messages[$0], index: messages.count - 1 - $0) }
        guard next != shown else { return }
        let old = shown?.id
        shown = next
        history.room.top = next == nil ? 0 : ClientPinnedBar.room
        guard let next else { return leave() }
        leaving = nil
        if bar == nil { bar = makeBar() }
        bar?.show(next, isNewer: old.map { $0 < next.id } ?? false, isAnimated: isOpen)
        app.show(["pinned": true])
    }

    private func leave() {
        bar?.leave()
        leaving = ClientTimer(0.2, repeats: false) { [weak self] in
            guard let self else { return }
            (bar, leaving) = (nil, nil)
            app.place(nil, "pins")
            app.show(["pinned": false])
        }
    }

    private func describe(_ message: Message, index: Int) -> ClientPinnedBar.Pin {
        let key = ClientSharedRow.key(message.id), item = media.describe(message)
        let isPlain = item.map { !$0.isAudio } == true && !message.containsSecretMedia && !message.attributes.contains { $0 is MediaSpoilerMessageAttribute }
        stills[key] = isPlain ? ClientSharedStill(message) : nil
        return ClientPinnedBar.Pin(id: message.id, text: labels.line(message), image: stills[key] == nil ? "" : Self.prefix + key, isRound: item?.kind == .round, isPoll: message.media.contains { $0 is TelegramMediaPoll },
                                   total: messages.count, index: index)
    }

    private func makeBar() -> ClientPinnedBar? {
        do {
            let made = try ClientPinnedBar(app, heading: labels.text("Chat.Header.PinnedMessage"), draw: { [weak self] name, canvas, rect in
                guard let self, name.hasPrefix(Self.prefix) else { return false }
                ClientShared.draw(stills[String(name.dropFirst(Self.prefix.count))], media.pictures, canvas, rect)
                return true
            }, pressed: { [weak self] in self?.handle($0) })
            app.place(made.screen, "pins")
            return made
        } catch {
            Log.warn("\(error)")
            return nil
        }
    }

    private func handle(_ name: String) {
        switch name {
        case "openPinned": open()
        case "dismissPinned" where messages.count > 1: openList()
        case "dismissPinned", "hidePinned": hide()
        case "partTap": unpinAll()
        case "closed":
            if isSelecting { app.main?.endSelection() }
            history.attend()
        default: break
        }
    }

    private func open() {
        guard let index = current?.index else { return }
        history.reveal(index.id) { [weak self] in
            self?.visited = index
            self?.show()
        }
    }

    private func openList() {
        guard let current, let made = pages.make("client.pins.list") else { return }
        do {
            let list = try history.pinned(app, from: current)
            made.embedded = { $0 == "screen:list" ? list.screen : nil }
            made.emitted = { [weak self] name, _ in
                self?.handle(name)
                return true
            }
            list.room.bottom = Self.button
            (page, self.list) = (made, list)
            showList()
            pages.push("client.pins.list", made)
        } catch {
            Log.warn("\(error)")
        }
    }

    private func showList() {
        guard let page else { return }
        if messages.isEmpty { return pages.close(page) }
        let ink = page.ink("palette.background")
        page.show(["barTitle": .string(labels.counted("Chat.Title.PinnedMessages", messages.count)), "tint": [.double(ink.r), .double(ink.g), .double(ink.b), 0.4],
                   "button": .string(canPin ? labels.counted("Chat.Pinned.UnpinAll", messages.count) : labels.text("Chat.Pinned.DontShow"))])
    }

    static func update(_ id: MessageId, _ plan: [String: Value], isChecked: Bool) -> PinnedMessageUpdate {
        if plan["unpin"]?.isTruthy == true { return .clear(id: id) }
        let choice = plan["spec"]?.fields == nil ? plan : plan[isChecked ? "checked" : "unchecked"]?.fields ?? [:]
        return .pin(id: id, silent: choice["silent"]?.isTruthy == true, forThisPeerOnlyIfPossible: choice["peerOnly"]?.isTruthy == true)
    }

    func follow(_ plan: [String: Value], _ id: MessageId) {
        if plan["unpin"]?.isTruthy == true { return unpin(id) }
        guard let spec = plan["spec"]?.fields else { return change(Self.update(id, plan, isChecked: false)) }
        app.ask(ClientQuestion.Content(text: spec["text"]?.asString ?? "", ok: spec["ok"]?.asString ?? "", cancel: labels.text("Alert.Cancel"), option: spec["option"]?.asString, isChecked: spec["checked"]?.isTruthy == true)) { [weak self] in
            self?.change(Self.update(id, plan, isChecked: $0))
        }
    }

    private func unpin(_ id: MessageId) {
        app.ask(ClientQuestion.Content(title: labels.text("Chat.Confirm.Unpin.Header"), text: labels.text("Chat.Confirm.Unpin"), ok: labels.text("Chat.Confirm.Unpin.OK"), cancel: labels.text("Alert.Cancel"))) { [weak self] _ in
            self?.change(.clear(id: id))
        }
    }

    private func change(_ update: PinnedMessageUpdate) {
        let (id, isPinned) = switch update {
        case let .pin(id, _, _): (id, true)
        case let .clear(id): (id, false)
        }
        apply(app.sample ? ClientSample.pin([id], isPinned, in: account) |> castError(UpdatePinnedMessageError.self) : engine.messages.requestUpdatePinnedMessage(peerId: id.peerId, update: update))
    }

    private func hide() {
        guard let current else { return }
        if canPin { unpin(current.id) } else { hide([current.id]) }
    }

    private func hide(_ ids: [MessageId]) {
        hidden.formUnion(ids)
        show()
        let key = Self.key(history.peerId)
        let _ = account.postbox.transaction { transaction in
            let old = transaction.getNoticeEntry(key: key)?.get(Hidden.self)?.ids ?? []
            transaction.setNoticeEntry(key: key, value: CodableEntry(Hidden(ids: old + ids)))
        }.start()
    }

    private func unpinAll() {
        let ids = messages.map(\.id)
        guard canPin else {
            hide(ids)
            return pages.close(page)
        }
        app.ask(ClientQuestion.Content(text: labels.counted("Chat.UnpinAllMessagesConfirmation", ids.count), ok: labels.text("Chat.Confirm.Unpin.OK"), cancel: labels.text("Modal.Cancel"))) { [weak self] _ in
            guard let self else { return }
            apply(app.sample ? ClientSample.pin(ids, false, in: account) |> castError(UpdatePinnedMessageError.self) : engine.messages.requestUnpinAllMessages(peerId: history.peerId, threadId: history.place.threadId) |> map { _ in })
        }
    }

    private func apply(_ change: Signal<Void, UpdatePinnedMessageError>) {
        let _ = (change |> deliverOnMainQueue).start(error: { [weak self] _ in
            guard let self else { return }
            app.ask(ClientQuestion.Content(text: labels.text("UnknownError"), ok: labels.text("Alert.OK"))) { _ in }
        })
    }
}
