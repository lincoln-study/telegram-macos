import Postbox
import TelegramCore
import XCTest
@testable import TelegramUtils

final class PeerDisplayTests: XCTestCase {
    private let group = PeerId(namespace: Namespaces.Peer.CloudGroup, id: ._internalFromInt64Value(2))

    func testDisplayLettersUseTheFirstGraphemeOfEachAvailableName() {
        XCTAssertEqual(peerDisplayLetters(user(firstName: "ßeta", lastName: "👩🏽‍🚀Name")), ["SS", "👩🏽‍🚀"])
        XCTAssertEqual(peerDisplayLetters(user(firstName: "Alice", lastName: "")), ["A"])
        XCTAssertEqual(peerDisplayLetters(user(firstName: nil, lastName: "Example")), ["E"])
    }

    func testNamelessUsersUseTheLocalizedDeletedUserInitial() {
        let name = TelegramUtils.L.peer.deletedUser
        let expected = name.isEmpty ? [] : [name.prefix(1).uppercased()]
        XCTAssertEqual(peerDisplayLetters(user(firstName: nil, lastName: nil)), expected)
        XCTAssertEqual(peerDisplayLetters(user(firstName: "", lastName: "")), expected)
    }

    func testChannelDisplayLettersUseTheTitle() {
        XCTAssertEqual(peerDisplayLetters(channel(title: "équipe", flags: [])), ["É"])
        XCTAssertEqual(peerDisplayLetters(channel(title: "", flags: [])), [])
    }

    func testOnlyAChannelWithTheForumFlagIsAChannelForum() {
        XCTAssertTrue(peerIsChannelForum(channel(flags: [.isForum])))
        XCTAssertFalse(peerIsChannelForum(channel(flags: [.isMonoforum])))
        XCTAssertFalse(peerIsChannelForum(user(firstName: "Bot", lastName: nil, botInfo: BotUserInfo(flags: [.hasForum], inlinePlaceholder: nil))))
    }

    func testCompleteAndRawTitlesKeepTheOriginalNameSpacingAndFallbacks() {
        let samples: [(String?, String?, String?, String, String)] = [
            ("Ada", "Lovelace", nil, "Ada Lovelace", "Ada Lovelace"),
            ("", "Lovelace", nil, " Lovelace", " Lovelace"),
            ("Ada", "", nil, "Ada ", "Ada "),
            ("", "", "1555", " ", " "),
            ("", nil, "1555", "", "1555"),
            (nil, "", nil, "", " "),
            (nil, nil, "1555", "", TelegramUtils.L.peer.deletedUser),
        ]
        for (first, last, phone, raw, displayed) in samples {
            let peer: Peer = user(firstName: first, lastName: last, phone: phone)
            XCTAssertEqual(peer.rawDisplayTitle, raw)
            XCTAssertEqual(peer.displayTitle, displayed)
        }
    }

    func testFilterCategoryTitlesAreAvailableOnlyForSingleCategories() {
        XCTAssertEqual(TelegramFilterCategory(category: .contacts).displayTitle, TelegramUtils.L.chatList.filterContacts)
        XCTAssertEqual(TelegramFilterCategory(category: .premiumUsers).displayTitle, TelegramUtils.L.chatList.filterPremiumUsers)
        XCTAssertNil(TelegramFilterCategory(category: [.contacts, .bots]).displayTitle)
        XCTAssertNil(TelegramFilterCategory(category: []).icon)
    }

    func testUniquePeersKeepFirstOccurrencesInOrder() {
        let first = user(firstName: "Ada", lastName: nil)
        let second = channel(flags: [])
        XCTAssertEqual(uniquePeers(from: [first, second, first]).map(\.id), [first.id, second.id])
    }

    func testCompactDisplayTitlesSkipMissingPeersWithoutLeavingASeparator() {
        let ada = user(firstName: "Ada", lastName: nil, id: 1)
        let bob = user(firstName: "Bob", lastName: nil, id: 2)
        let missing = user(firstName: "Cy", lastName: nil, id: 3)
        let dict = SimpleDictionary<PeerId, Peer>([ada.id: ada, bob.id: bob])
        XCTAssertEqual(peerCompactDisplayTitles([ada.id, bob.id, missing.id], dict), "Ada, Bob")
        XCTAssertEqual(peerCompactDisplayTitles([ada.id, bob.id, ada.id], dict), "Ada, Bob, Ada")
    }

    func testActivityLineTakesItsStringFromTheKindOfChat() throws {
        let ann = user(firstName: "Ann", lastName: "Lee", id: 5)
        let direct = try XCTUnwrap(ChatActivityPresentation.resolve((ann.id, [(ann, .recordingVoice)])))
        XCTAssertEqual(direct.text, TelegramUtils.L.peer.activityUserRecordingAudio)
        XCTAssertEqual(direct.fallbackText, direct.text)
        let inGroup = try XCTUnwrap(ChatActivityPresentation.resolve((group, [(ann, .recordingVoice)])))
        XCTAssertEqual(inGroup.text, TelegramUtils.L.peer.activityChatRecordingAudio(ann.compactDisplayTitle))
        XCTAssertEqual(inGroup.fallbackText, direct.text)
        XCTAssertNil(ChatActivityPresentation.resolve((group, []), includesCompactTitle: true))
        let two = (group, [(ann, PeerInputActivity.recordingVoice), (ann, .recordingVoice)] as [(Peer, PeerInputActivity)])
        XCTAssertNil(ChatActivityPresentation.resolve(two)?.compactTitle)
        XCTAssertEqual(ChatActivityPresentation.resolve(two, includesCompactTitle: true)?.compactTitle, TelegramUtils.L.peer.activityChatMultiRecordingAudio1(ann.compactDisplayTitle, 1))
    }

    func testUploadsAreNotShownAsTyping() throws {
        let ann = user(firstName: "Ann", lastName: "Lee", id: 5), bo = user(firstName: "Bo", lastName: nil, id: 6)
        let direct = try XCTUnwrap(ChatActivityPresentation.resolve((ann.id, [(ann, .uploadingInstantVideo(progress: 1))])))
        XCTAssertEqual(direct.text, TelegramUtils.L.peer.activityUserSendingVideo)
        let inGroup = try XCTUnwrap(ChatActivityPresentation.resolve((group, [(ann, .uploadingInstantVideo(progress: 1))])))
        XCTAssertEqual(inGroup.text, TelegramUtils.L.peer.activityChatSendingVideo(ann.compactDisplayTitle))
        for (first, second, text) in [(.uploadingVideo(progress: 1), .uploadingInstantVideo(progress: 40), TelegramUtils.L.peer.activityChatMultiSendingVideo1),
                                      (.uploadingPhoto(progress: 1), .uploadingPhoto(progress: 40), TelegramUtils.L.peer.activityChatMultiSendingPhoto1),
                                      (.uploadingFile(progress: 1), .uploadingFile(progress: 40), TelegramUtils.L.peer.activityChatMultiSendingFile1)] as [(PeerInputActivity, PeerInputActivity, (String, Int) -> String)] {
            let several = try XCTUnwrap(ChatActivityPresentation.resolve((group, [(ann, first), (bo, second)])))
            XCTAssertEqual(several.text, text(ann.displayTitle, 1))
            XCTAssertEqual(several.animation, .uploading)
        }
        XCTAssertEqual(ChatActivityPresentation.resolve((group, [(ann, .uploadingPhoto(progress: 1)), (bo, .uploadingFile(progress: 1))]))?.text, "Ann, Bo")
    }

    func testActivityLinePicksItsAnimation() throws {
        let ann = user(firstName: "Ann", lastName: nil, id: 5), bo = user(firstName: "Bo", lastName: nil, id: 6)
        let expected: [(PeerInputActivity, ChatActivityAnimation)] = [
            (.typingText, .text), (.playingGame, .text), (.recordingVoice, .recording), (.recordingInstantVideo, .recording),
            (.uploadingFile(progress: 1), .uploading), (.uploadingPhoto(progress: 1), .uploading), (.uploadingVideo(progress: 1), .uploading),
            (.uploadingInstantVideo(progress: 1), .uploading),
            (.choosingSticker, .choosingSticker), (.seeingEmojiInteraction(emoticon: "👍"), .choosingSticker),
        ]
        for (activity, animation) in expected {
            XCTAssertEqual(try XCTUnwrap(ChatActivityPresentation.resolve((group, [(ann, activity)]))).animation, animation, "\(activity)")
        }
        XCTAssertEqual(try XCTUnwrap(ChatActivityPresentation.resolve((group, [(ann, .recordingVoice), (bo, .typingText)]))).animation, .text)
    }

    private func user(firstName: String?, lastName: String?, botInfo: BotUserInfo? = nil, phone: String? = nil, id: Int64 = 1) -> TelegramUser {
        return TelegramUser(id: PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(id)),
                            accessHash: nil, firstName: firstName, lastName: lastName, username: nil, phone: phone,
                            photo: [], botInfo: botInfo, restrictionInfo: nil, flags: [], emojiStatus: nil,
                            usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil,
                            profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    }

    private func channel(title: String = "Channel", flags: TelegramChannelFlags) -> TelegramChannel {
        return TelegramChannel(id: PeerId(namespace: Namespaces.Peer.CloudChannel, id: ._internalFromInt64Value(1)),
                               accessHash: nil, title: title, username: nil, photo: [], creationDate: 0, version: 0,
                               participationStatus: .member, info: .group(.init(flags: [])), flags: flags,
                               restrictionInfo: nil, adminRights: nil, bannedRights: nil, defaultBannedRights: nil,
                               usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil,
                               profileColor: nil, profileBackgroundEmojiId: nil, emojiStatus: nil,
                               approximateBoostLevel: nil, subscriptionUntilDate: nil, verificationIconFileId: nil,
                               sendPaidMessageStars: nil, linkedMonoforumId: nil)
    }
}
