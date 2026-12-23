"""connection.py TREE: the client prints with the time what the system says about the network and what state the engine reports. LAB_NETWORK=off starts it without the network service, as on loom."""
import pathlib
import sys

sources = pathlib.Path(sys.argv[1]) / "Sources/ClientApp"

def change(name, *pairs):
    file = sources / name
    text = file.read_text(encoding="utf-8")
    for old, new, count in pairs:
        if text.count(old) != count: sys.exit(f"{name}: {text.count(old)} places for {old}")
        text = text.replace(old, new)
    file.write_text(text, encoding="utf-8")

change("ClientProxies.swift", (
    "        check = app.sample ? ClientSample.check : ClientProxyWatch.check(network)\n",
    "        check = app.sample ? ClientSample.check : ClientProxyWatch.check(network)\n"
    "        let _ = connection.start(next: { ClientLab.write(\"connection: \\(Self.name($0))\") })\n", 1), (
    "final class ClientProxies: LoomAppDataBackend {\n",
    """enum ClientLab {
    private static let clock: DateFormatter = {
        let clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss.SSS"
        return clock
    }()
    private static let lock = NSLock()
    static var path: PlatformObservation?

    static func write(_ text: String) {
        lock.withLock { FileHandle.standardError.write(Data("\\(clock.string(from: Date())) \\(text)\\n".utf8)) }
    }
}

final class ClientProxies: LoomAppDataBackend {
""", 1), ("import LoomTelegramAPI\n", "import LoomTelegramAPI\nimport PlatformServices\n", 1))
change("ClientServices.swift", (
    "network: HostConnectivity())", "network: ProcessInfo.processInfo.environment[\"LAB_NETWORK\"] == \"off\" ? nil : HostConnectivity())", 2))
change("ClientApp.swift", (
    "        if !options.rest.contains(\"--shot\") { presence.follow() }\n",
    "        if !options.rest.contains(\"--shot\") { presence.follow() }\n"
    "        ClientLab.path = Platform.current.network.observePath(on: .main) { ClientLab.write(\"network: \\($0.isConnected ? \"there\" : \"gone\"), metered \\($0.isMetered), address \\($0.address.map { $0.suffix(4).map(String.init).joined(separator: \".\") } ?? \"none\")\") }\n", 1))
print("connection printing")
