import TelegramCore
import XCTest
@testable import TelegramEngineBackend

final class FolderSharingLimitsTests: XCTestCase {
    private func folder(_ id: Int32, shared: Bool = false, links: Bool = false) -> ChatListFilter {
        .filter(id: id, title: ChatFolderTitle(text: "Folder \(id)", entities: [], enableAnimations: false), emoticon: nil, data: ChatListFilterData(isShared: shared, hasSharedLinks: links, categories: [],
            excludeMuted: false, excludeRead: false, excludeArchived: false, includePeers: ChatListFilterIncludePeers(), excludePeers: [], color: nil))
    }

    func testFoldersAndLinksStopAtTheLimitOfTheAccount() {
        for (name, current, premium, folderLimit, linkCount, folders, links) in [
            ("both full, free", folder(1), false, 1, 3, true, true), ("both full, Premium", folder(1), true, 1, 3, true, false), ("an own shared folder takes no new place", folder(1, shared: true, links: true), true, 1, 3, false, true),
            ("a joined folder takes one", folder(1, shared: true), false, 1, 3, true, true), ("room for one link", folder(1), false, 2, 2, false, false), ("links not loaded", folder(1), false, 2, nil, false, false),
        ] as [(String, ChatListFilter, Bool, Int, Int?, Bool, Bool)] {
            let made = linkCount.map { (0 ..< $0).map { ExportedChatFolderLink(title: "", link: "link\($0)", peerIds: [], isRevoked: false) } }
            let limits = folderSharingLimits([folder(9, shared: true)], current: current, links: made, isPremium: premium, folderLimit: folderLimit, linkLimit: 3)
            XCTAssertEqual(limits.limitFilters, folders, name)
            XCTAssertEqual(limits.limitInvites, links, name)
        }
    }
}
