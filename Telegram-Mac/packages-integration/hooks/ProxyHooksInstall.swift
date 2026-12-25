import InputDataUI
import TelegramCore
import TelegramCoreBackend

func applyExternalProxy(_ server: ProxyServerSettings) {
    guard let context = appDelegate?.currentContext else { return }
    LoomScreens.present("proxy.alert", context: context, state: ["server": LoomAppDataAccountBackend.proxyServerRecord(server)], style: .alert)
}
