import Postbox
import SwiftSignalKit
import TelegramCore

private let banSendMediaSubFlags: TelegramChatBannedRightsFlags = [
    .banSendPhotos,
    .banSendVideos,
    .banSendGifs,
    .banSendMusic,
    .banSendFiles,
    .banSendVoice,
    .banSendInstantVideos,
    .banEmbedLinks,
    .banSendPolls,
    .banSendReactions,
]

public struct ChatBoosts {
    public let required: Int32, applied: Int32

    public init?(_ cachedData: CachedPeerData?) {
        let data = cachedData as? CachedChannelData
        self.init(required: data?.boostsToUnrestrict, applied: data?.appliedBoosts)
    }

    public init?(required: Int32?, applied: Int32?) {
        guard let required, required > 0 else { return nil }
        (self.required, self.applied) = (required, applied ?? 0)
    }

    public var isEnough: Bool { applied >= required }
    public var missing: Int32 { isEnough ? 0 : required - applied }
}

public func canBypassChatRestrictions(_ cachedData: CachedPeerData?) -> Bool {
    return ChatBoosts(cachedData)?.isEnough == true
}

public extension Peer {
    func liftingLimits(by cachedData: CachedPeerData?) -> Peer {
        guard let channel = self as? TelegramChannel, canBypassChatRestrictions(cachedData) else { return self }
        return channel.withUpdatedDefaultBannedRights(nil)
    }

    func refusal(of flags: TelegramChatBannedRightsFlags) -> String? { permissionText(from: self, for: flags) }
}

public extension Postbox {
    func liftingLimits(of peers: [Peer]) -> Signal<[Peer], NoError> {
        return transaction { transaction in peers.map { $0.liftingLimits(by: transaction.getPeerCachedData(peerId: $0.id)) } }
    }
}

public func bannedPermission(from peer: Peer?, for flags: TelegramChatBannedRightsFlags, cachedData: CachedPeerData? = nil) -> (until: Int32, personal: Bool)? {
    guard let peer = peer else {
        return nil
    }
    let ignoreDefault = canBypassChatRestrictions(cachedData)
    let get: (TelegramChatBannedRightsFlags) -> (Int32, Bool)? = { flags in
        if let channel = peer as? TelegramChannel {
            return channel.hasBannedPermission(flags, ignoreDefault: ignoreDefault)
        } else if let group = peer as? TelegramGroup {
            return group.hasBannedPermission(flags) ? (Int32.max, false) : nil
        } else {
            return nil
        }
    }
    if let banned = get(flags) {
        return banned
    }
    if flags.rawValue != 0, (flags.rawValue & (flags.rawValue - 1)) == 0, banSendMediaSubFlags.contains(flags) {
        return get(.banSendMedia)
    }
    return nil
}
