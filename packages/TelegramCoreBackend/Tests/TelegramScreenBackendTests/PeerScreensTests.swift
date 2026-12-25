import ColorPalette
import InAppSettings
import InputDataUI
import LoomCore
import LoomUI
import Postbox
import TelegramCore
import TelegramEngineBackend
@testable import TelegramScreenBackend
import TelegramTheme
import TelegramUtils
import ThemeSettings
import XCTest

final class PeerScreensTests: XCTestCase {
    private let me = PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(1))
    private let group = PeerId(namespace: Namespaces.Peer.CloudGroup, id: ._internalFromInt64Value(2))

    private func user(_ value: Int64, _ first: String, _ last: String? = nil) -> TelegramUser {
        TelegramUser(id: PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(value)), accessHash: nil, firstName: first, lastName: last, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    }

    func testAnswerOfThePickerKeepsOrderAndSkipsWhatIsNoPeer() {
        XCTAssertEqual(PeerPickerSession.peerIds(from: .list([.string("7"), .string("x"), .string(""), .string("\(group.toInt64())"), .string("7")])), [PeerId(7), group, PeerId(7)])
        XCTAssertEqual(PeerPickerSession.peerIds(from: .list([])), [])
        XCTAssertNil(PeerPickerSession.peerIds(from: .null))
        XCTAssertNil(PeerPickerSession.peerIds(from: .string("7")))
    }

    func testAPickerSaysSoWhenEveryMatchIsHidden() throws {
        try installTheme(dayClassicPalette)
        func rows(_ peers: [TelegramUser], hidden: Set<PeerId>, showsStrangers: Bool = false) -> [String] {
            let items = peers.map { PickerItem.peer(peer: $0, presence: nil, enabled: true, ignoreStatus: true, isLookSaved: true, savedStatus: nil) }
            return PeerPickerSession.visible(items, PeerPickerVisibility(hiddenPeerIds: hidden, allowsActivity: { !hidden.contains($0) }), query: "a", showsStrangers: showsStrangers).map {
                switch $0 {
                case let .peer(peer, _, _, _, _, _): peer.debugDisplayTitle
                case .searchEmpty: "nothing found"
                default: "other"
                }
            }
        }
        let ann = user(5, "Ann"), ada = user(6, "Ada")
        XCTAssertEqual(rows([ann, ada], hidden: [ann.id]), ["Ada"])
        XCTAssertEqual(rows([ann, ada], hidden: [ann.id, ada.id]), ["nothing found"])
        XCTAssertEqual(rows([], hidden: [ann.id]), [])
        XCTAssertEqual(rows([ann], hidden: [ann.id], showsStrangers: true), [])
    }

    private func installTheme(_ palette: ColorPalette) throws {
        let pixel = LoomImage(try XCTUnwrap(LoomBitmap.image([255, 255, 255, 255], width: 1, height: 1, bytesPerRow: 4, space: LoomRasterSpace.sRGB)), size: CGSize(width: 1, height: 1))
        TelegramThemeHooks.install(TelegramThemeHooks(image: { _ in pixel }, icons: { generateIcons(from: $0, bubbled: $1) }, setDefaultTheme: { _ in }, liteMode: { .standart }, darkAppearance: { theme }))
        telegramUpdateTheme(generateTheme(palette: palette, cloudTheme: nil, bubbled: false, fontSize: 13, wallpaper: ThemeWallpaper(), liquidGlass: false), window: nil, animated: false)
    }

    func testOnlySavedMessagesAndRepliesGetALookOfTheirOwn() {
        XCTAssertEqual(TelegramPeerAvatars.savedLookName(me, accountPeerId: me), "peerLook:saved")
        XCTAssertEqual(TelegramPeerAvatars.savedLookName(repliesPeerId, accountPeerId: me), "peerLook:replies")
        XCTAssertEqual(TelegramPeerAvatars.savedLookName(user(5, "Ann").id, accountPeerId: me), LoomPeerAvatars.name(user(5, "Ann").id))
    }
}
