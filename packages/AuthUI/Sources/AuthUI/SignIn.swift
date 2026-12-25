import ApiCredentials
import InAppSettings
import InputDataUI
import Localization
import LoomCore
import LoomSignalBridge
import LoomUI
import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import TelegramEngineBackend
import TelegramHelpers
import TelegramLinks
import TelegramTheme
import TelegramUtils

extension LoomAppDataAuthBackend: LoomScreenLibrary {}

public final class SignIn {
    public let account: UnauthorizedAccount
    public let screen: LoomScreenController
    public let modal: LoomNavigationHost

    private let window: PlatformWindow
    private let accountManager: AccountManager<TelegramAccountManagerTypes>
    private let updates: Disposable
    private let backend: LoomAppDataAuthBackend

    public init?(_ request: OpenAccounts.SignInRequest, accounts: OpenAccounts, window: LoomPlatformWindow & PlatformWindow, frame: CGRect, switchToAccount: @escaping (AccountRecordId) -> Void) {
        let host = AuthStepsHost(window: window), manager = accounts.manager
        let hooks = LoomAppDataAuthHooks(
            apiId: ApiEnvironment.apiId, apiHash: ApiEnvironment.apiHash, appName: appName,
            languageCode: appearanceSignal |> map { $0.language.baseLanguageCode }, currentLanguage: { appCurrentLanguage.baseLanguageCode },
            formatPhone: formatPhoneNumber, openProxy: { host.openProxy(call: $0, network: $1, accountManager: manager) },
            pickPhoto: host.pickSignupPhoto, removePhoto: host.removeSignupPhoto, presentationAnchor: { host.presentationAnchor },
            bindSecret: { key, call, submit, attach in
                host.bindSecret(key: key, call: call, onSubmit: submit, onAttach: attach).map { LoomAppDataAuthSecret(text: $0.text, submit: $0.submit, clear: $0.clear, fill: $0.fill, isAttached: $0.isAttached) }
            },
            countries: host.countryValues)
        let opened = accounts.states |> map { (primary: $0.primary, accounts: $0.accounts.map { ($0.0, $0.1) }) }
        let backend = LoomAppDataAuthBackend(account: request.account, accountManager: manager, activeAccounts: opened, otherAccountPhoneNumbers: request.phones, switchToAccount: switchToAccount, hooks: hooks)
        guard let environment = InputDataUIHooks.shared.loomEnvironment(theme), let screen = host.makeScreen(environment: environment, backend: backend) else { return nil }
        (account, self.screen, self.backend, self.window, accountManager) = (request.account, screen, backend, window, manager)
        updates = managedAppConfigurationUpdates(accountManager: manager, network: account.network).start()
        modal = LoomNavigationHost(type(of: screen), screen, window)
        modal._frameRect = frame
        modal.alwaysAnimate = true
        let options = modal.modalOptions
        options.fillsWindow = screen.meta["fullScreen"]?.isTruthy == true
        options.isClosable = screen.meta["closable"]?.isTruthy != false
        options.dynamicBackground = { [weak screen] in (screen?.backdorColor).map { PlatformColor($0) } ?? .clear }
        options.onEscape = { [weak screen] in screen?.handle("escape") == true ? .invoked : .rejected }
        account.shouldBeServiceTaskMaster.set(.single(.now))
    }

    deinit {
        account.shouldBeServiceTaskMaster.set(.single(.never))
        updates.dispose()
    }

    public static func data(for call: LoomCall) -> LoomAppDataAuthBackend? {
        (call.origin as? LoomView).flatMap { LoomScreenController.account(of: $0) as? LoomAppDataAuthBackend ?? LoomScreenController.owner(of: $0)?.host() }
    }

    public func open(_ link: String) -> Bool {
        let (server, isProxy) = proxySettings(from: link)
        guard isProxy else { return false }
        guard let server else {
            _ = updateProxySettingsInteractively(accountManager: accountManager) {
                ProxySettings(enabled: $0.enabled, servers: $0.servers, activeServer: nil, useForCalls: $0.useForCalls)
            }.startStandalone()
            return true
        }
        if LoomAppDataAccountBackend.acceptsProxy(server) {
            confirmProxyBeforeSignIn(server, for: window) { [accountManager] in LoomAppDataAccountBackend.connectProxy(server, accountManager: accountManager) }
        }
        return true
    }

    public func applyExternalLoginCode(_ code: String) { backend.applyExternalLoginCode(code) }
}
