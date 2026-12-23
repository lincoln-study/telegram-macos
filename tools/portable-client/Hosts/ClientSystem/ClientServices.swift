import Foundation
import PlatformServices

public final class ClientServices: PlatformServicing {
    private let base: PlatformServicing
    public let workspace: PlatformWorkspace
    public let pasteboard: PlatformPasteboard
    public let screens: PlatformScreens
    public let notifications: PlatformNotifications
    public let filePanels: PlatformFilePanels
    public var accessibility: PlatformAccessibility { base.accessibility }
    public var cursor: PlatformCursor { base.cursor }
    public var haptics: PlatformHaptics { base.haptics }
    public var sounds: PlatformSounds { base.sounds }
    public var mapSnapshots: PlatformMapSnapshots { base.mapSnapshots }
    public var sharing: PlatformSharing { base.sharing }
    public var mediaControls: PlatformMediaControls { base.mediaControls }
    public var location: PlatformLocation { base.location }
    public var userVerification: PlatformUserVerification { base.userVerification }
    public var application: PlatformApplication { base.application }
    public var input: PlatformInput { base.input }
    public var glass: PlatformGlassFactory { base.glass }
    public var fonts: PlatformFonts { base.fonts }
    public var formulaFonts: PlatformFormulaFonts { base.formulaFonts }
    public var compositor: PlatformCompositor { base.compositor }
    public var geocoder: PlatformGeocoder { base.geocoder }
    public var biometricsAvailable: Bool { base.biometricsAvailable }
    public var passkeys: PlatformPasskeys { base.passkeys }
    public var network: PlatformNetwork { base.network }

    init(base: PlatformServicing, workspace: PlatformWorkspace? = nil, pasteboard: PlatformPasteboard? = nil, screens: PlatformScreens? = nil,
         notifications: PlatformNotifications? = nil, filePanels: PlatformFilePanels? = nil) {
        self.base = base
        self.workspace = workspace ?? base.workspace
        self.pasteboard = pasteboard ?? base.pasteboard
        self.screens = screens ?? base.screens
        self.notifications = notifications ?? base.notifications
        self.filePanels = filePanels ?? base.filePanels
    }

    public func pasteboard(named name: String) -> PlatformPasteboard { base.pasteboard(named: name) }
    public func isolatedService(_ helper: IsolatedHelper) -> IsolatedService { base.isolatedService(helper) }
    public func distanceString(meters: Double) -> String { base.distanceString(meters: meters) }
}
