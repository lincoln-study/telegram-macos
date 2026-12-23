import ClientSystem
import Foundation
import PlatformServices
import XCTest
#if os(Linux)
import PlatformLinux
#elseif os(Windows)
import PlatformWindows
#endif

final class ClientServicesTests: XCTestCase {
    private let base = Platform.headless()

    override func tearDown() {
        Platform.install(Platform.headless())
    }

    private func url(_ text: String) throws -> URL { try XCTUnwrap(URL(string: text)) }

    #if os(Linux)
    func testLinksOpenThroughThePortalAfterInstall() throws {
        let portal = Portal()
        Platform.install(ClientServices.linux(base: base, portal: portal, notifications: nil))
        XCTAssertTrue(Platform.current.workspace.open(try url("https://telegram.org/faq")))
        XCTAssertTrue(Platform.current.workspace.open(try url("mailto:a@example.org")))
        XCTAssertFalse(Platform.current.workspace.open(try url("javascript:alert(1)")))
        XCTAssertEqual(portal.opened, ["https://telegram.org/faq", "mailto:a@example.org"])
    }

    func testFilePanelsAskThePortal() {
        let portal = Portal()
        let services = ClientServices.linux(base: base, portal: portal, notifications: nil)
        let chosen = expectation(description: "a file is chosen")
        services.filePanels.open(PlatformOpenPanelRequest(), host: .floating) { result in
            XCTAssertEqual(result.value?.map(\.path), ["/tmp/a"])
            chosen.fulfill()
        }
        XCTAssertEqual(portal.requests, [.open])
        wait(for: [chosen], timeout: 5)
    }

    func testNotificationsReachTheDaemon() {
        let daemon = Daemon()
        let services = ClientServices.linux(base: base, portal: nil, notifications: daemon)
        let posted = expectation(description: "the notification is posted")
        services.notifications.post(PlatformNotificationRequest(identifier: "1", title: "Mira", body: "Hello")) { error in
            XCTAssertNil(error)
            posted.fulfill()
        }
        wait(for: [posted], timeout: 5)
        XCTAssertEqual(daemon.shown, ["Mira"])
    }

    func testMissingBusesKeepTheBase() {
        let services = ClientServices.linux(base: base, portal: nil, notifications: nil)
        XCTAssertTrue(services.workspace === base.workspace)
        XCTAssertTrue(services.filePanels === base.filePanels)
        XCTAssertTrue(services.notifications === base.notifications)
    }

    func testOtherServicesComeFromTheBase() {
        let services = ClientServices.linux(base: base, portal: Portal(), notifications: nil)
        assertForwarding(services)
        XCTAssertTrue(services.pasteboard === base.pasteboard)
        XCTAssertTrue(services.screens === base.screens)
    }
    #elseif os(Windows)
    func testLinksAndFilesOpenThroughTheShellAfterInstall() throws {
        let shell = Shell()
        Platform.install(ClientServices.windows(base: base, shell: shell, displays: Displays(), pasteboard: base.pasteboard))
        XCTAssertTrue(Platform.current.workspace.open(try url("https://telegram.org/faq")))
        XCTAssertTrue(Platform.current.workspace.open(try url("mailto:a@example.org")))
        XCTAssertFalse(Platform.current.workspace.open(try url("ms-settings:about")))
        Platform.current.workspace.activateFileViewerSelecting([URL(fileURLWithPath: "C:\\Folder\\a.txt")])
        XCTAssertEqual(shell.opened, ["https://telegram.org/faq", "mailto:a@example.org", "C:\\Folder"])
    }

    func testDisplayChangesReachObservers() {
        let displays = Displays()
        let services = ClientServices.windows(base: base, shell: Shell(), displays: displays, pasteboard: base.pasteboard)
        XCTAssertEqual(services.screens.all.count, 1)
        var changes = 0
        let observation = services.screens.observeParameters { changes += 1 }
        displays.connect()
        XCTAssertEqual(services.screens.all.count, 2)
        XCTAssertEqual(changes, 1)
        observation.cancel()
    }

    func testOtherServicesComeFromTheBase() {
        let pasteboard = MemoryPasteboard()
        let services = ClientServices.windows(base: base, shell: Shell(), displays: Displays(), pasteboard: pasteboard)
        assertForwarding(services)
        XCTAssertTrue(services.pasteboard === pasteboard)
        XCTAssertTrue(services.notifications === base.notifications)
        XCTAssertTrue(services.filePanels === base.filePanels)
    }
    #endif

    #if os(Linux) || os(Windows)
    private func assertForwarding(_ services: PlatformServicing) {
        let helper = IsolatedHelper(name: "ImageDecodeHelper", operations: [])
        XCTAssertTrue(services.isolatedService(helper) === base.isolatedService(helper))
        XCTAssertTrue(services.pasteboard(named: "drafts") === base.pasteboard(named: "drafts"))
        XCTAssertTrue(services.sounds === base.sounds)
        XCTAssertTrue(services.input === base.input)
    }
    #endif
}

#if os(Linux)
private final class Portal: PortalBus, PortalWorkspaceBus {
    let uniqueName = ":1.1"
    private(set) var opened: [String] = []
    private(set) var requests: [PortalFileChooserRequest.Method] = []
    private var response: ((PortalFileChooserResponse) -> Void)?

    func openURI(_ uri: String) -> Bool {
        opened.append(uri)
        return true
    }

    func openFile(_ path: String) -> Bool { false }
    func showItems(_ uris: [String]) -> Bool { false }
    func openDirectory(containing path: String) {}

    func onResponse(handle: String, _ handler: @escaping (PortalFileChooserResponse) -> Void) -> PlatformObservation {
        response = handler
        return PlatformBlockObservation({})
    }

    func onServiceLoss(_ handler: @escaping () -> Void) -> PlatformObservation { PlatformBlockObservation({}) }
    func close(handle: String) {}

    func send(_ request: PortalFileChooserRequest, reply: @escaping (String?) -> Void) {
        requests.append(request.method)
        reply("/request")
        response?(PortalFileChooserResponse(code: 0, uris: ["file:///tmp/a"]))
    }
}

private final class Daemon: DesktopNotificationBus {
    private let lock = NSLock()
    private var summaries: [String] = []
    var shown: [String] { lock.withLock { summaries } }

    func observe(_ handler: @escaping (DesktopNotificationSignal) -> Void) -> PlatformObservation { PlatformBlockObservation({}) }
    func capabilities(_ reply: @escaping ([String]?) -> Void) { reply(["body"]) }
    func close(id: UInt32) {}

    func notify(_ call: DesktopNotificationCall, replaces: UInt32, reply: @escaping (UInt32?) -> Void) {
        lock.withLock { summaries.append(call.summary) }
        reply(1)
    }
}
#elseif os(Windows)
private final class Shell: WindowsShellBus {
    private(set) var opened: [String] = []

    private func open(_ target: String) -> Bool {
        opened.append(target)
        return true
    }

    func openURI(_ uri: String) -> Bool { open(uri) }
    func openFile(_ path: String) -> Bool { open(path) }
    func openFolder(_ folder: String) { _ = open(folder) }
    func revealItems(_ paths: [String], inFolder folder: String) -> Bool { false }
    func recycle(_ paths: [String], completion: @escaping (Result<[String: String], Error>) -> Void) { completion(.success([:])) }
}

private final class Displays: WindowsDisplaySource {
    private var monitors = [Displays.monitor("a", 0)]
    private var changed: (() -> Void)?

    private static func monitor(_ path: String, _ left: Int) -> WindowsMonitor {
        let bounds = WindowsRect(left: left, top: 0, right: left + 1920, bottom: 1080)
        return WindowsMonitor(devicePath: path, bounds: bounds, workArea: bounds, dpi: 96, refreshRate: 60, isPrimary: left == 0)
    }

    func currentMonitors() -> [WindowsMonitor] { monitors }

    func observeDisplayChanges(_ handler: @escaping () -> Void) -> PlatformObservation {
        changed = handler
        return PlatformBlockObservation({})
    }

    func connect() {
        monitors.append(Self.monitor("b", 1920))
        changed?()
    }
}
#endif
