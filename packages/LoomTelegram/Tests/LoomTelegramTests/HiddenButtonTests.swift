import Foundation
@testable import LoomCompiler
import LoomCore
import LoomTelegram
import XCTest

private struct Effect: Hashable {
    let name: String
    var arguments: [Value?] = [nil]

    var text: String { "\(name)(\(arguments.map { $0?.asString ?? $0.map { "\($0)" } ?? "_" }.joined(separator: ", ")))" }

    func covers(_ other: Effect) -> Bool {
        name == other.name && arguments.count == other.arguments.count && zip(arguments, other.arguments).allSatisfy { $0 == nil || $0 == $1 }
    }
}

private struct HiddenButtons {
    let document: Document
    private(set) var found: Set<String> = []

    init(_ document: Document) {
        self.document = document
        visit(document.root, inside: nil, path: "")
    }

    private func constant(_ node: Node, _ key: PropKey) -> Value? {
        guard case let .constant(value)? = node.prop(key) else { return nil }
        return value
    }

    private func effect(_ name: String, _ expressions: [Int32]) -> Effect {
        Effect(name: name, arguments: expressions.map {
            let code = document.exprs[Int($0)].code
            guard code.count == 1, case let .push(value) = code[0] else { return nil }
            return value
        })
    }

    private func effects(at action: Int32, _ seen: Set<Int32> = []) -> Set<Effect> {
        guard action >= 0, !seen.contains(action) else { return [] }
        return effects(of: document.actions[Int(action)].ops, seen.union([action]))
    }

    private func effects(of ops: [ActionOp], _ seen: Set<Int32>) -> Set<Effect> {
        ops.reduce(into: []) { found, op in
            switch op {
            case let .emit(name, args): found.insert(effect(name, args))
            case let .set(slot, value): found.insert(effect(document.state[Int(slot)].name, [value]))
            case let .append(slot, _), let .remove(slot, _), let .toggle(slot), let .setField(slot, _, _, _), let .setIndex(slot, _, _): found.insert(Effect(name: document.state[Int(slot)].name))
            case let .host(function, args): found.insert(effect(document.functions[Int(function)], args))
            case let .awaitHost(function, args, _, _, resume, _, _): found.formUnion(effects(at: resume, seen).union([effect(document.functions[Int(function)], args)]))
            case let .animate(_, ops), let .timer(_, _, _, _, ops): found.formUnion(effects(of: ops, seen))
            case let .ifElse(_, then, otherwise): found.formUnion(effects(of: then + otherwise, seen))
            case let .jump(action): found.formUnion(effects(at: action, seen))
            default: break
            }
        }
    }

    private func effects(_ node: Node, _ keys: [PropKey]) -> Set<Effect> {
        keys.reduce(into: []) { found, key in
            if case let .action(index)? = node.prop(key) { found.formUnion(effects(at: index)) }
        }
    }

    private func closes(_ effect: Effect) -> Bool {
        ["close", "cancel", "hide", "dismiss"].contains { effect.name.localizedCaseInsensitiveContains($0) }
    }

    private mutating func visit(_ index: Int32, inside group: Set<Effect>?, path: String) {
        let node = document.nodes[Int(index)], role = constant(node, .accessibilityRole)?.asString ?? ""
        guard role != "none", constant(node, .hidden)?.isTruthy != true else { return }
        let path = constant(node, .id)?.asString.map { "\(path)/\($0)" } ?? path
        let taps = effects(node, [.onTap, .onAccessibilityPress]), isTapped = node.prop(.onTap) != nil || !taps.isEmpty
        var group = group
        if let offered = group {
            let missing = taps.union(effects(node, [.onChange])).filter { needed in !offered.contains { $0.covers(needed) } }
            if !missing.isEmpty { found.insert("\(path): \(missing.map(\.text).sorted().joined(separator: ", "))") }
        } else if LoomAccessibilityRole(named: role) == .button, !isTapped, node.prop(.onDrag) != nil, node.prop(.onAccessibilityAction) == nil, node.prop(.onAccessibilityAdjust) == nil {
            found.insert("\(path): a button that only drags")
        } else if !LoomAccessibilityRole.exposesChildren(named: role), node.kind != .text {
            let named = LoomAccessibilityRole(named: role)
            guard named != .image, named != .tabGroup, taps.allSatisfy(closes) else { return }
            if isTapped || named != nil { group = effects(node, [.onAccessibilityAction, .onAccessibilityAdjust, .onChange, .onMenu]).union(taps) }
        }
        for child in node.children { visit(child, inside: group, path: path) }
    }
}

final class HiddenButtonTests: XCTestCase {
    private func buttons(_ source: String, prelude: LoomCompiler.PreparedPrelude, file: URL) throws -> [String]? {
        let modules = LoomScreenBuild.moduleFiles(root: file.deletingLastPathComponent())
        do {
            return try HiddenButtons(LoomCompiler.compile(source, prelude: prelude, libraries: LoomTelegramLibraries.registry(), modules: modules, sourceID: file.path)).found.sorted()
        } catch let error as CompileError where error.isViewlessModule {
            return nil
        }
    }

    func testAGroupLetsItsButtonsBeRead() throws {
        let packages = featureLoomFile(""), prelude = try LoomCompiler.PreparedPrelude(LoomPrelude.telegram)
        let folders = try FileManager.default.contentsOfDirectory(at: packages, includingPropertiesForKeys: nil).filter { $0.lastPathComponent != "Loom" }.map { $0.appendingPathComponent("Sources") }
        let files = folders.flatMap { FileManager.default.enumerator(at: $0, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? [] }
            .filter { file in file.pathExtension == "loom" && !["/Resources/", "/Starters/", "/Demo/"].contains(where: file.path.contains) && ![".test.loom", ".mock.loom"].contains(where: file.lastPathComponent.hasSuffix) }
        var results = [[String]?](repeating: nil, count: files.count)
        results.withUnsafeMutableBufferPointer { results in
            let results = results
            DispatchQueue.concurrentPerform(iterations: files.count) { index in
                let file = files[index]
                do {
                    results[index] = try buttons(String(contentsOf: file, encoding: .utf8), prelude: prelude, file: file)?.map { "\(file.lastPathComponent) \($0)" }
                } catch {
                    results[index] = ["\(file.lastPathComponent) can't be checked: \(error)"]
                }
            }
        }
        let checked = results.compactMap { $0 }
        XCTAssertGreaterThan(checked.count, 800)
        XCTAssertEqual(checked.flatMap { $0 }.sorted(), [])
    }

    func testAGroupOffersEachChoice() throws {
        let source = """
        VStack {
            Rect().accessibility("Small", role: "button").onTap { emit("pick", "small") }
            Rect().accessibility("Large", role: "button").onTap { emit("pick", "large") }
        }.accessibility("Size", role: "group").accessibilityAction("Small") { emit("pick", "small") }
        """
        XCTAssertEqual(try buttons(source, prelude: LoomCompiler.PreparedPrelude(LoomPrelude.telegram), file: featureLoomFile("size.loom")), [": pick(large)"])
    }

    func testTheWalletCardIsAButtonOnlyWithAnAddress() throws {
        let file = featureLoomFile("WalletUI/Sources/WalletUI/Loom/wallet.peerBalance.loom"), libraries = LoomTelegramLibraries.registry()
        let document = try compileFeatureLoom(String(contentsOf: file, encoding: .utf8), file: file, libraries: libraries)
        for (address, role) in [("", "none"), ("UQabc", "button")] {
            let runtime = LoomRuntime(document: document, environment: DefaultEnvironment(strings: [:]), libraries: libraries, trust: .app)
            runtime.set("data", .record(["peerId": .int(2), "accountPeerId": .int(1), "name": .string("Alice"), "address": .string(address)]))
            _ = runtime.flush()
            XCTAssertEqual(find(runtime, "card")?.style.accessibilityRole, role)
        }
    }
}
