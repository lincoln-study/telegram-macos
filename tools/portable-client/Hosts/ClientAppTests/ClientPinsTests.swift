@testable import ClientApp
import Foundation
import LoomCore
import Postbox
import SwiftSignalKit
import TelegramCore
import XCTest

final class ClientPinsTests: XCTestCase {
    private let review = PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(7))
    private let mira = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(2))
    private let readers = PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(77))

    private func id(_ value: Int32, in peer: PeerId) -> MessageId { MessageId(peerId: peer, namespace: Namespaces.Message.Cloud, id: value) }

    private func open(_ sample: SampleApp, _ peer: PeerId) throws {
        let old = sample.app.screens["history"]
        try XCTUnwrap(sample.app.screens["chats"]).send("open", [.string("chat-\(peer.toInt64())")])
        try sample.settle("history") { sample.app.screens["history"] !== old && sample.app.screens["history"]?.value("rows").asList?.isEmpty == false }
    }

    private func panel(_ sample: SampleApp) -> [String: Value] { sample.app.screens["pins"]?.value("parts").fields?["pinned"]?.fields ?? [:] }

    private func lines(_ sample: SampleApp) -> [[String: Value]] { panel(sample)["items"]?.asList?.compactMap(\.fields) ?? [] }

    private func bar(_ sample: SampleApp) -> [String] {
        guard sample.history?.room.top != 0, let row = lines(sample).last(where: { $0["leaving"]?.isTruthy != true }) else { return [] }
        return ["headerLabel", "messageLabel"].compactMap { row[$0]?.asString }
    }

    private func settle(_ sample: SampleApp, _ texts: [String], _ line: UInt = #line) throws {
        try? sample.settle("bar") { bar(sample) == texts }
        XCTAssertEqual(bar(sample), texts, line: line)
    }

    private func message(_ sample: SampleApp, _ id: MessageId) throws -> Message { try XCTUnwrap(first(sample.account.postbox.transaction { $0.getMessage(id) }) ?? nil) }

    private func pin(_ sample: SampleApp, _ id: MessageId, _ pinned: Bool = true) { _ = first(ClientSample.pin([id], pinned, in: sample.account)) }

    private func row(_ sample: SampleApp, _ id: MessageId, in screen: Screen? = nil) throws -> CGRect? {
        let key = try Int(message(sample, id).stableId), screen = try XCTUnwrap(screen ?? sample.app.screens["history"]), list = try XCTUnwrap(screen.scroller)
        let rows = screen.value("rows").asList ?? [], heights = rows.map { CGFloat($0.fields?["h"]?.asInt ?? 0) }
        return rows.firstIndex { $0.fields?["k"]?.asInt == key }.map { index in
            CGRect(x: 0, y: max(0, list.frame.height - heights.reduce(0, +)) + heights[..<index].reduce(0, +) - list.scrollOffset.y, width: list.frame.width, height: heights[index])
        }
    }

    private func isVisible(_ sample: SampleApp, _ id: MessageId) throws -> Bool {
        let height = try XCTUnwrap(sample.app.screens["history"]?.scroller?.frame.height)
        return try row(sample, id).map { $0.minY >= 0 && $0.maxY <= height } == true
    }

    private func stored(_ value: Int32, _ text: String, pinned: Bool = false, media: [Media] = [], reply: MessageId? = nil, in peer: PeerId? = nil) -> StoreMessage {
        StoreMessage(id: id(value, in: peer ?? readers), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: 1_700_000_000 + value, flags: [.Incoming], tags: ClientSampleChannels.tags(media, pinned: pinned), globalTags: [], localTags: [],
                     forwardInfo: nil, authorId: ClientSample.accounts[1].peer.id, text: text, attributes: reply.map { [ReplyMessageAttribute(messageId: $0, threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil)] } ?? [], media: media)
    }

    private func fill(_ sample: SampleApp, pinned: Set<Int32> = [], canPin: Bool = false, _ more: [StoreMessage] = []) throws {
        let author = ClientSample.accounts[1].peer, group = TelegramGroup(id: readers, title: "Readers", photo: [], participantCount: 2, role: .member, membership: .Member, flags: [],
                                                                         defaultBannedRights: TelegramChatBannedRights(flags: canPin ? [] : [.banPinMessages], untilDate: Int32.max), migrationReference: nil, creationDate: 0, version: 1)
        _ = first(sample.account.postbox.transaction { transaction in
            transaction.updatePeersInternal([group, author]) { $1 }
            ClientSample.keep((1 ... 3).map { self.stored($0, "Rule \($0)", pinned: pinned.contains($0)) } + more, in: self.readers, last: Int32(3 + more.count), transaction)
        })
    }

    private func messages(_ sample: SampleApp, _ peer: PeerId) -> [Message] {
        first(sample.account.postbox.transaction { transaction -> [Message] in
            var found: [Message] = []
            transaction.withAllMessages(peerId: peer, namespace: Namespaces.Message.Cloud) { message in
                found.append(message)
                return true
            }
            return found.sorted { $0.index < $1.index }
        }) ?? []
    }

    private func choose(_ sample: SampleApp, _ title: String, _ id: MessageId) throws {
        let key = try Int(message(sample, id).stableId)
        try sample.settle("row") { sample.app.screens["history"]?.value("rows").asList?.contains { $0.fields?["k"]?.asInt == key } == true }
        XCTAssertEqual(sample.app.screens["history"]?.emitted?("drawnRow", [.int(key), "menu"]), true)
        sample.draw()
        try sample.pick(sample.app.strings.localized(title))
    }

    private func words(_ update: PinnedMessageUpdate) -> String {
        switch update {
        case let .pin(_, silent, isOwn): (isOwn ? "own" : "shared") + (silent ? " silent" : "")
        case .clear: "unpin"
        }
    }

    func testTheMacDecidesWhetherPinAsks() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings, own = sample.account.peerId
        try fill(sample, pinned: [2], canPin: true)
        _ = first(sample.account.postbox.transaction { ClientSample.keep([self.stored(1, "Keep this", in: own)], in: own, last: 1, $0) })
        func plan(_ message: Message) throws -> [String] {
            sample.app.main?.open(PeerAndThreadId(peerId: message.id.peerId, threadId: nil))
            try sample.settle("chat") { sample.history?.peerId == message.id.peerId && sample.history?.isLoading == false }
            sample.draw(20)
            let plan = try XCTUnwrap(sample.app.main?.pinPlan(message)), spec = plan["spec"]?.fields
            return [spec?["text"]?.asString, spec?["option"]?.asString, spec?["checked"].map { $0.isTruthy ? "ticked" : "unticked" }].compactMap { $0 } + [false, true].map { words(ClientPins.update(message.id, plan, isChecked: $0)) }
        }
        let new = strings.localized("Message.Context.Confirm.Pin1"), old = strings.localized("Chat.Confirm.PinOld"), notify = strings.localized("Message.Context.Confirm.NotifyPin")
        XCTAssertEqual(try plan(XCTUnwrap(messages(sample, mira).last)), [new, try XCTUnwrap(strings.formatted("Chat.Confirm.PinFor", ["Mira Lindqvist"])), "unticked", "own", "shared"])
        XCTAssertEqual(try plan(message(sample, id(3, in: readers))), [new, notify, "ticked", "shared", "shared silent"])
        XCTAssertEqual(try plan(message(sample, id(1, in: readers))), [old, "ticked", "shared", "shared silent"])
        XCTAssertEqual(try plan(message(sample, id(2, in: readers))), ["unpin", "unpin"])
        XCTAssertEqual(try plan(XCTUnwrap(messages(sample, ClientSampleChannels.club.id).last)), [new, notify, "ticked", "shared silent", "shared"])
        XCTAssertEqual(try plan(XCTUnwrap(messages(sample, ClientSampleChannels.diary.id).last { !$0.tags.contains(.pinned) })), ["shared silent", "shared silent"])
        XCTAssertEqual(try plan(message(sample, id(1, in: own))), ["shared silent", "shared silent"])
    }

    func testPinWaitsForTheAnswer() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try open(sample, mira)
        try sample.settle("bar") { !bar(sample).isEmpty }
        let line = "Looks right to me", text = try XCTUnwrap(messages(sample, mira).first { $0.text == line }).id
        func isPinned() throws -> Bool { try message(sample, text).tags.contains(.pinned) }
        let question = ["Telegram", strings.localized("Chat.Confirm.PinOld"), strings.localized("Message.Context.Pin"), strings.localized("Alert.Cancel")]
        for answer in ["secondary", "escape", "beside"] {
            try choose(sample, "Message.Context.Pin", text)
            XCTAssertEqual(sample.question, question)
            XCTAssertEqual(sample.texts("option.0"), [try XCTUnwrap(strings.formatted("Chat.Confirm.PinFor", ["Mira Lindqvist"]))])
            XCTAssertEqual(sample.app.question?.page.value("selected"), [false])
            switch answer {
            case "escape": XCTAssertEqual(Desktop.back?(), true)
            case "beside": _ = sample.app.question?.screen.emitted?("background", [1, 1])
            default: try sample.tap(answer)
            }
            sample.draw(3)
            XCTAssertEqual(sample.question, [])
            XCTAssertFalse(try isPinned())
        }
        try choose(sample, "Message.Context.Pin", text)
        try sample.tap("option.0")
        XCTAssertEqual(sample.app.question?.page.value("selected"), [true])
        XCTAssertEqual(Desktop.taken?("up"), true)
        XCTAssertEqual(Desktop.taken?("enter"), true)
        try sample.settle("pinned message") { (try? isPinned()) == true }
        XCTAssertEqual(sample.question, [])
        try choose(sample, "Message.Context.Unpin", text)
        XCTAssertEqual(sample.question, ["Chat.Confirm.Unpin.Header", "Chat.Confirm.Unpin", "Chat.Confirm.Unpin.OK", "Alert.Cancel"].map(strings.localized))
        try sample.tap("primary")
        try sample.settle("unpinned message") { (try? isPinned()) == false }
    }

    func testTheBarLiesAboveTheHistoryAsOnTheMac() throws {
        let sample = try SampleApp(self, opensSettings: false)
        try fill(sample, pinned: [1])
        try open(sample, readers)
        try sample.settle("bar") { !bar(sample).isEmpty }
        func top() -> Double? { sample.app.screens["history"]?.value("rows").asList?.first?.fields?["h"]?.asDouble }
        let history = try XCTUnwrap(sample.area("history"))
        XCTAssertEqual(sample.area("slot.pinned"), CGRect(x: history.minX + 12, y: history.minY + 11, width: history.width - 24, height: 40))
        XCTAssertEqual(top(), Double(ClientPinnedBar.room))
        try sample.tap("pinned|dismiss")
        try settle(sample, [])
        try sample.settle("free place") { sample.app.window?.value("pinned") == false }
        XCTAssertNotEqual(top(), Double(ClientPinnedBar.room))
    }

    func testTheBarOffersThePinOnScreenOrTheNextOlderOne() throws {
        let sample = try SampleApp(self, opensSettings: false), menus = ClientMenus(sample.app)
        let pins = [10, 20, 30].map { MessageIndex(id: id($0, in: review), timestamp: $0) }
        func choice(newest: Int32? = 40, visited: Int? = nil, hidden: [Int32] = []) -> Int? {
            ClientPins.choice(pins, hidden: Set(hidden.map { id($0, in: review) }), newest: newest.map { MessageIndex(id: id($0, in: review), timestamp: $0) }, visited: visited.map { pins[$0] }, menus)
        }
        XCTAssertEqual(choice(), 2)
        XCTAssertEqual(choice(newest: nil), 2)
        XCTAssertEqual(choice(newest: 30), 2)
        XCTAssertEqual(choice(newest: 29), 1)
        XCTAssertEqual(choice(newest: 5), 2)
        XCTAssertEqual(choice(visited: 2), 1)
        XCTAssertEqual(choice(newest: 15, visited: 1), 0)
        XCTAssertEqual(choice(visited: 0), 2)
        XCTAssertEqual(choice(hidden: [30]), 1)
        XCTAssertNil(choice(newest: 5, hidden: [30]))
        XCTAssertNil(choice(hidden: [10, 20, 30]))
        XCTAssertNil(ClientPins.choice([], hidden: [], newest: nil, visited: nil, menus))
    }

    func testAClickShowsTheMessageAndThenOffersTheNextOlderOne() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try open(sample, review)
        let newest = [strings.localized("Chat.Header.PinnedMessage"), "New layouts are out for every size"]
        try settle(sample, newest)
        XCTAssertEqual(sample.texts("pinned|open").filter { !$0.isEmpty }, newest)
        for (value, position) in [(Int32(205), 3), (131, 2), (75, 1)] {
            try sample.tap("pinned|open")
            let older = try message(sample, id([205: 131, 131: 75, 75: 16][value] ?? 0, in: review))
            try settle(sample, [try XCTUnwrap(strings.formatted("Chat.Header.PinnedMessage_Numer", [.int(position)])), older.text])
            XCTAssertTrue(try isVisible(sample, id(value, in: review)))
            XCTAssertEqual(panel(sample)["pinIndex"], .int(4 - position))
        }
        try sample.tap("pinned|open")
        try settle(sample, newest)
        XCTAssertTrue(try isVisible(sample, id(16, in: review)))
        XCTAssertFalse(try isVisible(sample, id(205, in: review)))
        try sample.settle("one line") { lines(sample).count == 1 }
    }

    func testTheBarFollowsTheScrollPosition() throws {
        let sample = try SampleApp(self, opensSettings: false)
        try open(sample, review)
        try sample.settle("bar") { !bar(sample).isEmpty }
        let list = try XCTUnwrap(sample.app.screens["history"]?.scroller)
        list.sticksToBottom = false
        list.scrollOffset.y -= 1200
        try settle(sample, [try XCTUnwrap(sample.app.strings.formatted("Chat.Header.PinnedMessage_Numer", [3])), try message(sample, id(131, in: review)).text])
        list.scrollOffset.y = list.maxScrollOffset
        try sample.settle("newest again") { bar(sample).last == "New layouts are out for every size" }
    }

    func testWithOnePinTheCrossAsksAndUnpins() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try open(sample, mira)
        let texts = [strings.localized("Chat.Header.PinnedMessage"), "The same build on Linux"]
        try settle(sample, texts)
        XCTAssertNotEqual(lines(sample).last?["thumbImage"], "")
        try sample.tap("pinned|dismiss")
        XCTAssertEqual(sample.question, ["Chat.Confirm.Unpin.Header", "Chat.Confirm.Unpin", "Chat.Confirm.Unpin.OK", "Alert.Cancel"].map(strings.localized))
        try sample.tap("secondary")
        XCTAssertEqual(sample.question, [])
        XCTAssertEqual(bar(sample), texts)
        try sample.tap("pinned|dismiss")
        try sample.tap("primary")
        try settle(sample, [])
        try sample.settle("free place") { sample.app.screens["pins"] == nil && sample.app.window?.value("pinned") == false }
        let photo = try XCTUnwrap(messages(sample, mira).first { $0.text == "The same build on Linux" })
        XCTAssertFalse(photo.tags.contains(.pinned))
        pin(sample, photo.id)
        try settle(sample, texts)
    }

    func testWithoutTheRightTheCrossHidesTheBarUntilANewerPin() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try fill(sample, pinned: [1])
        try open(sample, readers)
        try settle(sample, [strings.localized("Chat.Header.PinnedMessage"), "Rule 1"])
        try sample.tap("pinned|dismiss")
        try settle(sample, [])
        XCTAssertEqual(sample.question, [])
        XCTAssertTrue(try message(sample, id(1, in: readers)).tags.contains(.pinned))
        try open(sample, mira)
        try sample.settle("bar") { !bar(sample).isEmpty }
        try open(sample, readers)
        sample.draw(20)
        XCTAssertEqual(bar(sample), [])
        pin(sample, id(3, in: readers))
        try settle(sample, [strings.localized("Chat.Header.PinnedMessage"), "Rule 3"])
        try sample.tap("pinned|dismiss")
        try sample.settle("list") { sample.title == strings.formatted("Chat.Title.PinnedMessages", [2]) }
        XCTAssertEqual(sample.texts("unpin-all.pill"), [strings.localized("Chat.Pinned.DontShow")])
        try sample.tap("unpin-all.pill")
        try sample.settle("chat") { sample.page == nil }
        try settle(sample, [])
        XCTAssertTrue(try message(sample, id(3, in: readers)).tags.contains(.pinned))
    }

    func testSeveralPinsOpenAListThatUnpinsAll() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try open(sample, review)
        try sample.settle("bar") { !bar(sample).isEmpty }
        try sample.tap("pinned|dismiss")
        try sample.settle("title") { sample.title == strings.formatted("Chat.Title.PinnedMessages", [4]) }
        let list = try XCTUnwrap(sample.page?.embedded?("screen:list"))
        let keys = try [Int32(16), 75, 131, 205].map { try Int(message(sample, id($0, in: review)).stableId) }
        try sample.settle("listed messages") { list.value("rows").asList?.compactMap { $0.fields?["k"]?.asInt }.filter { $0 < 4_000_000_000 } == keys }
        XCTAssertEqual(sample.texts("unpin-all.pill"), [try XCTUnwrap(strings.formatted("Chat.Pinned.UnpinAll", [4]))])
        pin(sample, id(75, in: review), false)
        try sample.settle("fewer messages") { sample.title == strings.formatted("Chat.Title.PinnedMessages", [3]) }
        try sample.tap("unpin-all.pill")
        XCTAssertEqual(sample.question, ["Telegram", try XCTUnwrap(strings.formatted("Chat.UnpinAllMessagesConfirmation", [3])), strings.localized("Chat.Confirm.Unpin.OK"), strings.localized("Modal.Cancel")])
        try sample.tap("primary")
        try sample.settle("chat") { sample.page == nil }
        try settle(sample, [])
        XCTAssertFalse(try message(sample, id(205, in: review)).tags.contains(.pinned))
    }

    func testAMessageInTheListLeadsBackToTheChat() throws {
        let sample = try SampleApp(self, opensSettings: false)
        try open(sample, review)
        try sample.settle("bar") { !bar(sample).isEmpty }
        for isMenu in [false, true] {
            try sample.tap("pinned|dismiss")
            try sample.settle("list") { sample.page?.embedded?("screen:list")?.scroller?.contentSize.height ?? 0 > 0 }
            let list = try XCTUnwrap(sample.page?.embedded?("screen:list")), key = try Int(message(sample, id(isMenu ? 75 : 16, in: review)).stableId)
            if isMenu {
                XCTAssertEqual(list.emitted?("drawnRow", [.int(key), "menu"]), true)
                sample.draw()
                let items = try XCTUnwrap(sample.app.window?.value("menu").asList).compactMap { $0.fields?["title"]?.asString }
                let absent = ["Message.Context.Reply1", "Message.Context.Edit"].map(sample.app.strings.localized)
                XCTAssertTrue(items.contains(sample.app.strings.localized("Message.Context.Unpin")))
                XCTAssertTrue(Set(items).isDisjoint(with: absent))
                try sample.pick(sample.app.strings.localized("Chat.MessageAction.ShowMessage"))
            } else {
                let place = try XCTUnwrap(row(sample, id(16, in: review), in: list))
                list.tapped?(CGPoint(x: place.midX, y: place.midY))
            }
            try sample.settle("message in the chat") { sample.page == nil && (try? isVisible(sample, id(isMenu ? 75 : 16, in: review))) == true }
        }
    }

    private func press(_ sample: SampleApp, _ id: MessageId, in list: Screen? = nil, modifiers: UInt32 = 0) throws {
        let area = try XCTUnwrap(sample.area(list == nil ? "history" : "page")), place = try XCTUnwrap(row(sample, id, in: list)), point = CGPoint(x: area.minX + place.midX, y: area.minY + place.midY)
        sample.app.window?.down(point, button: 0, clicks: 1, modifiers: modifiers)
        sample.app.window?.up(point, button: 0, clicks: 1, modifiers: modifiers)
        sample.draw()
    }

    private func done(_ sample: SampleApp) -> CGRect { CGRect(x: sample.size.width - 52, y: 5, width: 40, height: 40) }

    func testTheBarStaysInReachWhileMessagesAreSelected() throws {
        let sample = try SampleApp(self, opensSettings: false), chosen = id(205, in: review)
        try open(sample, review)
        try sample.settle("bar") { !bar(sample).isEmpty }
        let place = sample.area("slot.pinned")
        try sample.tap("chat-menu")
        try sample.pick("Edit")
        try sample.settle("selection") { sample.shows("selection-area") && sample.app.window?.value("menu") == .null }
        sample.draw(5)
        XCTAssertEqual(sample.area("selection-done"), done(sample))
        XCTAssertEqual(sample.area("slot.pinned"), place)
        try sample.tap("pinned|open")
        try settle(sample, [try XCTUnwrap(sample.app.strings.formatted("Chat.Header.PinnedMessage_Numer", [3])), try message(sample, id(131, in: review)).text])
        XCTAssertTrue(try isVisible(sample, chosen))
        XCTAssertEqual(sample.app.main?.selection?.ids, [])
        try press(sample, chosen)
        XCTAssertEqual(sample.app.main?.selection?.ids, [chosen])
        try sample.tap("pinned|dismiss")
        try sample.settle("list") { sample.shows("unpin-all.pill") }
        XCTAssertFalse(sample.shows("selection-area"))
        XCTAssertFalse(sample.shows("selection-done"))
        XCTAssertEqual(Desktop.back?(), true)
        try sample.settle("selection again") { sample.page == nil && sample.shows("selection-area") }
        XCTAssertEqual(sample.app.main?.selection?.ids, [chosen])
        XCTAssertEqual(Desktop.back?(), true)
        try sample.settle("composer") { sample.shows("composer") }
        XCTAssertNil(sample.app.main?.selection)
        XCTAssertEqual(sample.area("slot.pinned"), place)
    }

    func testTheListHasASelectionOfItsOwn() throws {
        let sample = try SampleApp(self, opensSettings: false), pins = [Int32(16), 75, 131, 205].map { id($0, in: review) }
        try open(sample, review)
        try sample.settle("bar") { !bar(sample).isEmpty }
        try sample.tap("pinned|dismiss")
        try sample.settle("list") { sample.page?.embedded?("screen:list")?.scroller?.contentSize.height ?? 0 > 0 }
        let list = try XCTUnwrap(sample.page?.embedded?("screen:list"))
        func start(_ id: MessageId) throws {
            try sample.settle("button") { sample.shows("unpin-all.pill") }
            XCTAssertNil(sample.app.main?.selection)
            XCTAssertEqual(list.emitted?("drawnRow", [.int(Int(try message(sample, id).stableId)), "menu"]), true)
            sample.draw()
            try sample.pick("Select")
            try sample.settle("selection") { sample.app.main?.selection?.isLoaded == true && sample.app.window?.value("menu") == .null && sample.shows("selection-area") }
            sample.draw(5)
            XCTAssertEqual(sample.app.main?.selection?.ids, [id])
            XCTAssertEqual(sample.area("selection-done"), done(sample))
            XCTAssertFalse(sample.shows("unpin-all.pill"))
        }
        try start(pins[0])
        try press(sample, pins[3], in: list, modifiers: 1)
        try sample.settle("everything between in the list") { sample.app.main?.selection?.ids == Set(pins) }
        try press(sample, pins[1], in: list)
        XCTAssertEqual(sample.app.main?.selection?.ids, [pins[0], pins[2], pins[3]])
        XCTAssertEqual(Desktop.back?(), true)
        try start(pins[1])
        try sample.tap("selection-done")
        try start(pins[2])
        try sample.tap("delete")
        try sample.settle("question") { sample.shows("dialog-ok") }
        try sample.tap("dialog-ok")
        try sample.settle("three left") { sample.title == sample.app.strings.formatted("Chat.Title.PinnedMessages", [3]) }
        try start(pins[0])
        try sample.tap("page-close")
        try sample.settle("chat") { sample.page == nil && sample.shows("composer") }
        XCTAssertNil(sample.app.main?.selection)
    }

    func testATopicShowsOnlyItsOwnPins() throws {
        let sample = try SampleApp(self, opensSettings: false), forum = ClientSample.forum.id
        let bug = try XCTUnwrap(messages(sample, forum).first { $0.threadId == 4 && !$0.text.isEmpty })
        pin(sample, bug.id)
        for (thread, texts) in [(Int64(4), [sample.app.strings.localized("Chat.Header.PinnedMessage"), bug.text]), (5, [])] {
            let place = PeerAndThreadId(peerId: forum, threadId: thread)
            sample.app.main?.open(place)
            try sample.settle("topic") { sample.history?.place == place && sample.history?.isLoading == false }
            sample.draw(20)
            try settle(sample, texts)
        }
    }

    func testChangesFromOutsideReachTheBar() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings, heading = strings.localized("Chat.Header.PinnedMessage")
        try fill(sample)
        try open(sample, readers)
        sample.draw(20)
        XCTAssertEqual(bar(sample), [])
        pin(sample, id(1, in: readers))
        try settle(sample, [heading, "Rule 1"])
        pin(sample, id(2, in: readers))
        try settle(sample, [heading, "Rule 2"])
        _ = first(sample.account.postbox.transaction { transaction in
            transaction.updateMessage(self.id(2, in: self.readers)) { old in
                .update(StoreMessage(id: old.id, customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: old.timestamp, flags: StoreMessageFlags(old.flags), tags: old.tags, globalTags: [], localTags: [],
                                     forwardInfo: nil, authorId: old.author?.id, text: "Rule two\nin short", attributes: [], media: []))
            }
        })
        try settle(sample, [heading, "Rule two in short"])
        _ = first(sample.account.postbox.transaction { $0.deleteMessages([self.id(2, in: self.readers)], forEachMedia: { _ in }) })
        try settle(sample, [heading, "Rule 1"])
        pin(sample, id(1, in: readers), false)
        try settle(sample, [])
    }

    func testTheMenuOfTheBarCanBeClosedAndHides() throws {
        let sample = try SampleApp(self, opensSettings: false), strings = sample.app.strings
        try fill(sample, pinned: [1, 2])
        try open(sample, readers)
        try settle(sample, [strings.localized("Chat.Header.PinnedMessage"), "Rule 2"])
        try sample.tap("pinned|open", button: 1)
        try sample.settle("menu") { sample.shows(strings.localized("Chat.Context.Pinned.Hide")) }
        _ = sample.app.window?.emitted?("menuClosed", [])
        try sample.settle("no menu") { sample.app.window?.value("menu") == .null }
        XCTAssertEqual(bar(sample).last, "Rule 2")
        try sample.tap("pinned|open", button: 1)
        try sample.pick(strings.localized("Chat.Context.Pinned.Hide"))
        try settle(sample, [strings.localized("Chat.Header.PinnedPrevious"), "Rule 1"])
    }
}
