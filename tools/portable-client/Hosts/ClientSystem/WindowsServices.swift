#if os(Windows)
import PlatformServices
import PlatformWindows

public extension ClientServices {
    static func windows(base: PlatformServicing, shell: WindowsShellBus, displays: WindowsDisplaySource, pasteboard: PlatformPasteboard) -> ClientServices {
        ClientServices(base: base, workspace: WindowsWorkspace(shell: shell, base: base.workspace), pasteboard: pasteboard, screens: WindowsScreens(source: displays))
    }
}
#endif
