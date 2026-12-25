import ColorPalette
import Foundation
import HiddenChats
import InputDataUI
import LoomUI
import SwiftSignalKit
import TelegramCore
import TelegramMediaImages
import TelegramScreenBackend
import TelegramTheme
import TelegramUtils
import UniqueGiftBackground

public func installPeerAvatars() {
    TelegramPeerAvatars.resolver = { account, peerIds in
        combineLatest(TelegramEngine(account: account).data.subscribe(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) })), HiddenChatsContext.context(for: account).visibility)
        |> map { peers, visibility in peerIds.compactMap { id in id == account.peerId || visibility.allowsActivity(from: id) ? peers[id]??._asPeer() : nil } }
    }
    TelegramPeerAvatars.install()
}

public extension AppAccountContext {
    func accountImages(_ add: (LoomImagePipeline) -> Void = { _ in }) -> LoomImageSource {
        let pipeline = LoomMessageImages.pipeline(account: account, emoji: { [weak self] in self?.inlinePacksContext.load(fileId: $0) ?? .single(nil) })
        pipeline.register("qr:", loader: loomQrCode)
        add(pipeline)
        return UniqueGiftLoomImages(context: self, fallback: LoomPeerAvatars.make(account: account, fallback: pipeline))
    }
}

private func loomQrCode(_ name: String, size: CGSize, scale: CGFloat, deliver: @escaping LoomImagePipeline.Deliver) -> (() -> Void)? {
    let rest = name.dropFirst("qr:".count)
    guard let colon = rest.firstIndex(of: ":"), size.width > 0, size.height > 0 else { return nil }
    let text = String(rest[rest.index(after: colon)...])
    let cap = rest[..<colon] == "logo" ? theme.icons[.login_qr_cap] : theme.icons[.login_qr_empty_cap]
    deliver(QRCode.image(text, ink: dayClassicPalette.text, paper: dayClassicPalette.background, emblem: cap, side: size.width, scale: scale), true)
    return {}
}
