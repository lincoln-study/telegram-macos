#if os(Linux)
import PlatformLinux
import PlatformServices

public extension ClientServices {
    static func linux(base: PlatformServicing, portal: (PortalBus & PortalWorkspaceBus)?, notifications: DesktopNotificationBus?) -> ClientServices {
        ClientServices(base: base, workspace: portal.map { PortalWorkspace(bus: $0, base: base.workspace) },
                       notifications: notifications.map { DesktopNotificationCenter(bus: $0) }, filePanels: portal.map { PortalFilePanels(bus: $0) })
    }
}
#endif
