import Foundation
import LoomCore
import Postbox

final class ClientPinnedBar {
    struct Pin: Equatable {
        let id: MessageId
        let text: String
        let image: String
        let isRound: Bool
        let isPoll: Bool
        let total: Int
        let index: Int
    }

    private struct Line {
        let slot: Int
        let heading: String
        let pin: Pin
    }

    static let scope = "pinned"
    static let room: CGFloat = 51
    private static let inset = 12.0, top = 11.0, height = 40.0, poll = "poll"
    private static let actions: [String: Value] = ["telegramCall": false, "markupTitle": .null]

    let screen: Screen
    private let heading: String
    private var motion: [String: Value] = [:]
    private var lines: [Line] = []
    private var answer: [String: Value]?
    private var settling: [Int: ClientTimer] = [:]
    private var width = 0.0
    private var pin: Pin?
    private var isShown = false
    private var isAnimated = false

    init(_ app: ClientApp, heading: String, draw: @escaping (String, Canvas, CGRect) -> Bool, pressed: @escaping (String) -> Void) throws {
        self.heading = heading
        screen = try app.screen("chat.header.stack", background: "#00000000", libraries: { _ in })
        screen.draw { [weak self] name, canvas, rect in
            guard name.hasPrefix(Self.scope + "|") else { return false }
            let name = String(name.dropFirst(Self.scope.count + 1))
            guard name == Self.poll else { return draw(name, canvas, rect) }
            self?.drawPoll(canvas, rect)
            return true
        }
        screen.resized = { [weak self] in
            self?.width = Double($0.width)
            self?.push()
        }
        screen.repainted = { [weak self] in self?.push() }
        screen.emitted = { [weak self] name, arguments in
            if name == "headerResult" { self?.answer = arguments.first?.fields } else { pressed(name) }
            return true
        }
    }

    func show(_ next: Pin, isNewer: Bool, isAnimated: Bool) {
        let old = pin, previous = lines.last?.slot
        (pin, isShown, self.isAnimated) = (next, true, isAnimated)
        guard let motion = request("pinnedChange", Self.actions.merging([
            "previous": .record(LoomRecord(motion)), "tasks": false, "total": .int(next.total), "index": .int(next.index), "latest": .bool(next.index == 0),
            "previousLatest": old.map { .bool($0.index == 0) } ?? .null, "animated": .bool(isAnimated), "changedMessage": .bool(old?.id != next.id),
            "sameTranslation": true, "newer": .bool(isNewer), "now": .double(ProcessInfo.processInfo.systemUptime), "capture": .null,
        ]) { $1 }), let slot = motion["key"]?.asInt else { return }
        self.motion = motion
        if previous == slot { lines.removeLast() }
        lines.append(Line(slot: slot, heading: motion["header"]?.asString ?? heading, pin: next))
        if let previous, previous != slot {
            settling[slot] = ClientTimer(0.2, repeats: false) { [weak self] in self?.settle(slot, previous) }
        }
        push()
    }

    func leave() {
        isShown = false
        push()
    }

    private func settle(_ slot: Int, _ previous: Int) {
        settling[slot] = nil
        motion = request("pinnedSettled", ["motion": .record(LoomRecord(motion)), "key": .int(slot)]) ?? motion
        lines.removeAll { $0.slot == previous }
        push()
    }

    private func request(_ name: String, _ facts: [String: Value]) -> [String: Value]? {
        answer = nil
        _ = screen.send(name, [.record(LoomRecord(facts))])
        return answer
    }

    private func push() {
        let panel = width - 2 * Self.inset
        guard let pin, panel > 0, let layout = request("pinnedLayout", Self.actions.merging(["width": .double(panel)]) { $1 }),
              let space = layout["previewWidth"]?.asDouble,
              let rows = request("pinnedRows", ["motion": .record(LoomRecord(motion)), "layout": .record(LoomRecord(layout)), "rows": .list(lines.map { row($0, space) })]) else { return }
        let part = rows.merging(Self.actions) { $1 }.merging([
            "totalCount": .int(pin.total), "pinIndex": .int(pin.index), "scale": .double(Screen.scale), "dismiss": pin.total > 1 ? "list" : "dismiss",
            "dismissWidth": 24, "dismissHeight": 24, "tasks": false, "protect": false,
        ]) { $1 }
        let ink = screen.ink("palette.background")
        let doc = (screen.value("doc").fields ?? [:]).merging([
            "on": true, "background": [.double(ink.r), .double(ink.g), .double(ink.b), .double(ink.a)], "chatTheme": false, "dark": .bool(Screen.theme == "Night"),
        ]) { $1 }
        screen.show(["width": .double(width), "doc": .record(LoomRecord(doc)), "parts": .record(LoomRecord([Self.scope: .record(LoomRecord(part))]))])
        let slot: Value = ["key": .string(Self.scope), "kind": .string(Self.scope), "tags": "", "h": .double(Self.height)]
        _ = screen.send("headerPanels", [[
            "width": .double(panel), "preserve": true, "batch": .null,
            "stack": ["shown": .bool(isShown), "x": .double(isShown ? Self.inset : 0), "y": .double(isShown ? Self.top : 0), "h": .double(isShown ? Self.height : 0), "duration": .double(isAnimated ? 0.2 : 0), "curve": "easeOut",
                      "animated": .bool(isAnimated || !isShown), "border": .double(1 / Screen.scale), "slots": .list(isShown ? [slot] : [])],
            "inline": ["shown": false, "animated": .bool(isAnimated), "slot": ["key": "", "kind": "", "tags": ""]],
        ]])
    }

    private func row(_ line: Line, _ space: Double) -> Value {
        let inset = line.pin.image.isEmpty ? 0.0 : 36.0
        func spans(_ text: String, _ weight: String) -> Value { [["text": .string(text), "size": 13, "weight": .string(weight), "color": "text"]] }
        func size(_ text: String, _ weight: String) -> CGSize {
            text.isEmpty ? .zero : screen.text([Span(text: text, face: screen.face(FontSpec(size: 13, weight: weight)))]).size
        }
        let heading = size(line.heading, "medium"), message = size(line.pin.text, "regular")
        return [
            "slot": .int(line.slot), "glyphRevision": 0, "glyphs": false, "header": spans(line.heading, "medium"), "message": spans(line.pin.text, "regular"),
            "headerLabel": .string(line.heading), "messageLabel": .string(line.pin.text), "hasMedia": .bool(inset > 0), "thumbImage": .string(line.pin.image), "thumbRound": .bool(line.pin.isRound),
            "poll": .string(line.pin.isPoll ? Self.poll : ""), "hasPoll": .bool(line.pin.isPoll), "pollW": .int(line.pin.isPoll ? 14 : 0), "pollH": .int(line.pin.isPoll ? 14 : 0),
            "height": .double(max(38, Double(heading.height + message.height) + 4)), "mediaInset": .double(inset),
            "headerWidth": .double(min(space, Double(heading.width))), "headerHeight": .double(Double(heading.height)),
            "messageWidth": .double(min(space, Double(message.width))), "messageHeight": .double(Double(message.height)),
        ]
    }

    private func drawPoll(_ canvas: Canvas, _ rect: CGRect) {
        let left = (1.75 * Screen.scale).rounded(.down) / Screen.scale, ink = screen.ink("palette.text")
        for (height, offset) in [(8.0, 0.0), (5, 4), (11, 8)] {
            canvas.fill(CGRect(x: rect.minX + left + offset, y: rect.minY + 13 - height, width: 2.5, height: height), Radii(1.25), ink)
        }
    }
}
