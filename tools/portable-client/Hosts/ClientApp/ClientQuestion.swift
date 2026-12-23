import Foundation
import LoomCore

final class ClientQuestion {
    struct Content {
        var title = "Telegram"
        let text: String
        let ok: String
        var cancel: String?
        var option: String?
        var isChecked = false
    }

    private static let header: CGFloat = 56
    private static let room = CGSize(width: 480, height: 640)

    let screen: Screen
    let page: Screen
    private let content: Content

    init(_ app: ClientApp, _ content: Content, _ answered: @escaping (Bool?) -> Void) throws {
        self.content = content
        screen = try app.screen("modal.chrome", background: "#00000000", libraries: { _ in })
        page = try app.screen("alerts.modal", background: "#00000000", libraries: { libraries in
            libraries.implementAction("ui.done") { arguments, _ in
                let answer = arguments.first?.fields
                answered(answer?["action"] == "confirm" ? answer?["selected"]?.asList?.first?.isTruthy == true : nil)
            }
        })
        page.parent = screen
        page.settled = { [weak page] in
            guard let list = page?.scroller, list.contentInsetTop != Self.header else { return false }
            list.contentInsetTop = Self.header
            list.invalidateLayout()
            return true
        }
        screen.embedded = { [page] in $0 == "modal:content" ? page : nil }
        screen.emitted = { [weak self] name, _ in
            if name == "background" { self?.cancel() }
            return true
        }
        page.repainted = { [weak self] in self?.fill() }
        fill()
        fit()
    }

    func accept() { _ = page.send("key", ["return"]) }

    func cancel() { _ = page.send("dismiss") }

    private func fill() {
        func ink(_ name: String) -> Value {
            let ink = page.ink("palette." + name)
            return .string("#" + [ink.r, ink.g, ink.b, ink.a].map { String(format: "%02x", Int(($0 * 255).rounded())) }.joined())
        }
        page.show(["data": [
            "ready": true, "revision": 1, "monochrome": false, "dark": .bool(Screen.theme == "Night"), "backgroundColor": "clear", "destructive": false, "alignment": 1, "usesFullHeaderInset": false,
            "richInfo": .null, "info": .string(content.text), "darkGrayText": ink("darkGrayText"), "textColor": ink("text"), "accentColor": ink("accent"),
            "options": .list(content.option.map { [["text": .string($0), "selected": .bool(content.isChecked), "mandatory": false, "uncheckEverything": false]] } ?? []),
            "description": .null, "disclaimer": .null, "headerKey": "", "headerId": "", "ownershipTransfer": .null, "footerKey": "", "footer1Key": "", "footerBottomInset": 0,
            "ok": .string(content.ok), "title": .string(content.title), "hasClose": false, "fixedWidth": .null, "fieldRevision": 0, "stacksButtons": false, "exactWidePrimaryActionWidth": false,
            "confirm": content.cancel.map { ["text": .string($0), "isThird": false] } ?? .null, "plainField": .null,
        ]])
    }

    private func fit() {
        var canvas = Canvas()
        canvas.alpha = 0
        page.frame(Self.room, scale: Screen.scale, time: 0, on: canvas)
        _ = page.send("change", ["data"])
        let width = page.value("modalWidth").asDouble ?? 0
        page.show(["width": .double(width)])
        page.frame(CGSize(width: width, height: Double(Self.room.height)), scale: Screen.scale, time: 0, on: canvas)
        screen.show(["requested": [.double(width), .double(Double((page.scroller?.contentSize.height ?? 0) - Self.header))], "header": ["title": .string(content.title), "subtitle": ""],
                     "dimmed": true, "dimAlpha": 0.6, "pixel": .double(1 / Screen.scale)])
    }
}
