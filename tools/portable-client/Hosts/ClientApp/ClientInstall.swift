import CLoomHost
import ClientPlatform
import ClientSystem
import Foundation
import IsolatedProcess
import PlatformServices
#if os(Windows)
import PlatformWindows
#endif

extension ClientServices {
    static func install() {
        #if !os(macOS)
        ProcessIsolatedBackend.install()
        #endif
        #if os(Linux)
        Platform.install(linux(base: Platform.current, portal: HostPortalBus.connect(), notifications: HostNotificationBus.connect()))
        #elseif os(Windows)
        let pasteboard = WindowsPasteboard(Clipboard(NativeOwner()))
        Platform.install(windows(base: Platform.current, shell: HostShell(), displays: HostDisplays(), pasteboard: pasteboard))
        Screen.copy = pasteboard.copyText
        #endif
    }
}

#if os(Windows)
private final class HostShell: WindowsShellBus {
    private func open(_ target: String) -> Bool { client_shell_open(Array(target.utf16) + [0]) }

    func openURI(_ uri: String) -> Bool { open(uri) }
    func openFile(_ path: String) -> Bool { open(path) }
    func openFolder(_ folder: String) { _ = open(folder) }
    func revealItems(_ paths: [String], inFolder folder: String) -> Bool { false }
    func recycle(_ paths: [String], completion: @escaping (Result<[String: String], Error>) -> Void) { completion(.failure(WindowsWorkspaceError.recycleFailed)) }
}

private final class HostDisplays: WindowsDisplaySource {
    private static let lock = NSLock()
    private static var monitors: [WindowsMonitor] = []
    private static var changed: (() -> Void)?

    func currentMonitors() -> [WindowsMonitor] {
        Self.lock.withLock {
            Self.monitors = []
            loom_displays_list { path, display in
                HostDisplays.monitors.append(WindowsMonitor(
                    devicePath: String(cString: path),
                    bounds: WindowsRect(left: Int(display.left), top: Int(display.top), right: Int(display.right), bottom: Int(display.bottom)),
                    workArea: WindowsRect(left: Int(display.work_left), top: Int(display.work_top), right: Int(display.work_right), bottom: Int(display.work_bottom)),
                    dpi: Int(display.dpi), refreshRate: Double(display.refresh), isPrimary: display.primary))
            }
            return Self.monitors
        }
    }

    func observeDisplayChanges(_ handler: @escaping () -> Void) -> PlatformObservation {
        Self.changed = handler
        loom_displays_observe { HostDisplays.changed?() }
        return PlatformBlockObservation { HostDisplays.changed = nil }
    }
}
#endif
