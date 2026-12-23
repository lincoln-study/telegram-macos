import PlatformMac; import PlatformServices
import Foundation
import InputDataUI
import LoomCore
import LoomUI
import TelegramTheme

final class DatabaseUpgradeImages: LoomImageSource {
    static let iconName = "app.icon"
    func handles(_ name: String) -> Bool { name == DatabaseUpgradeImages.iconName }
    func loadImage(_ name: String, size: CGSize, scale: CGFloat, update: @escaping (LoomPixelImage?, Bool) -> Void) -> LoomImageRequest? {
        let icon = handles(name) ? Platform.current.application.icon?.nativeImage : nil
        update(icon.map { LoomImage($0).precomposed(scale: scale, zoom: (size.width > 0 ? size.width : 84) / $0.size.width) }, false)
        return nil
    }
}

public final class DatabaseUpgradeOverlay {
    private static let removalFallback: TimeInterval = 0.8
    private static var shown: [DatabaseUpgradeOverlay] = []
    private let screen: LoomEmbeddedScreen
    private var backingObserver: NSObjectProtocol?
    private(set) public var isDismissing = false

    public static func existing(in window: PlatformWindow?) -> DatabaseUpgradeOverlay? {
        guard let window else { return nil }
        return shown.first { $0.screen.view.window === window }
    }

    public init?(size: CGSize) {
        let source = LoomScreenSource.bundled(id: "passcode.database-upgrade", bundle: .module)
        guard let environment = InputDataUIHooks.shared.loomEnvironment(theme),
              let screen = LoomEmbeddedScreen(source, environment: environment, account: nil, frame: CGRect(origin: .zero, size: size), images: DatabaseUpgradeImages(), prefetchImages: false) else {
            return nil
        }
        self.screen = screen
        screen.view.autoresizingMask = [.width, .height]
        screen.onEvent = { [weak self] name, _ in if name == "dismissed" { self?.remove() } }
    }
    deinit { if let backingObserver { NotificationCenter.default.removeObserver(backingObserver) } }
    public func show(in window: PlatformWindow, behindContent: Bool = false) {
        guard let content = window.contentHost else { return }
        content.attachSlot(screen.view, below: behindContent ? (content as? LoomHost)?.childHosts.first as? PlatformHost : nil)
        if !DatabaseUpgradeOverlay.shown.contains(where: { $0 === self }) { DatabaseUpgradeOverlay.shown.append(self) }
        if let backingObserver { NotificationCenter.default.removeObserver(backingObserver) }
        backingObserver = NotificationCenter.default.addObserver(forName: Platform.current.application.notification(.windowDidChangeBacking), object: window, queue: .main) { [weak self] _ in
            self?.updateTextSmoothing()
        }
        updateTextSmoothing()
    }
    private func updateTextSmoothing() {
        guard let window = screen.view.window else { return }
        screen.view.runtime.set("smoothText", .bool(window.backingScaleFactor == 1))
    }

    public func setProgress(_ progress: Float) {
        let runtime = screen.view.runtime
        guard let next = DatabaseUpgradeProgress(progress, shown: runtime.value(of: "progress")?.asDouble, percent: runtime.value(of: "percent")?.asInt) else { return }
        runtime.set("progress", .double(next.fraction))
        if next.isAnimated {
            runtime.animateNextFlush(0.3, curve: LoomCurve(kind: .timing("easeOut"), duration: 0.3, delay: 0))
        }
        runtime.set("percent", .int(next.percent))
    }

    public func dismiss() {
        if isDismissing { return }
        isDismissing = true
        setProgress(1)
        guard screen.view.window != nil, screen.handle("dismiss") else { return remove() }
        DispatchQueue.main.asyncAfter(deadline: .now() + DatabaseUpgradeOverlay.removalFallback) { [weak self] in self?.remove() }
    }
    private func remove() {
        screen.view.removeFromSuperview()
        DatabaseUpgradeOverlay.shown.removeAll { $0 === self }
    }
}
