import ChatCore
import ChatHistoryModel
import ChatUI
import EntertainmentUI
import FeatureScreensUI
import Foundation
import InputDataUI
import LoomCore
import LoomUI
import PeerModerationUI
import Postbox
import StatisticsUI
import TelegramContext
import TelegramCore
import TelegramTheme
import TelegramUtils

public extension AppHooks {
    static var history: ChatHistoryUIHooks {
        var hooks = ChatHistoryUIHooks()
        hooks.showChannelParticipant = { context, peerId, participant, analyticsContext, source in
            LoomScreens.present("channel.participant", context: context, state: ["peerId": .string(String(peerId.toInt64()))], native: ["participant": participant, "analyticsContext": analyticsContext as Any], source: source)
        }
        hooks.participantModerationMenuItems = channelParticipantModerationMenuItems(context:channel:member:participant:)
        hooks.showFragmentAdsInfo = { context, message, interactions, source in
            let menu = message.flatMap { message in interactions.map { SponsoredAdMenu(context: context, message: message, interactions: $0) } }
            LoomScreens.present("monetization.fragment_ads_info", context: context, native: ["hasAdMenu": menu != nil, "adMenu": menu as Any], source: source)
        }
        hooks.showTranslateModal = { context, from, toLang, text, entities, source, onToneChanged, translateEntireChat, analyticsContext in
            let options: (canBreak: Bool, rich: Bool, page: InstantPage?, entities: [MessageTextEntity])
            switch source {
            case let .richMessage(_, page): options = (true, true, page, entities)
            case .poll: options = (false, false, nil, entities)
            case .message, .selectedText: options = (true, false, nil, entities)
            case .transcription: options = (true, false, nil, [])
            }
            LoomScreens.present("translate.modal", context: context, state: ["from": .string(from ?? ""), "toLang": .string(toLang), "text": .string(text), "fromRevealed": .bool(!options.canBreak), "rich": .bool(options.rich), "dismissOnly": true],
                                native: ["entities": options.entities, "messageId": source.messageId as Any, "richMessagePage": options.page as Any, "onToneChanged": onToneChanged as Any, "translateEntireChat": translateEntireChat as Any, "analyticsContext": analyticsContext])
        }
        hooks.makeForwardMessagesObject = { ForwardMessagesObject($0, messages: $1, album: $2, getMessages: $3, analyticsContext: $4) }
        hooks.makeReactionsWindow = { context, peerId, selectedItems, picker, react, reactLarge in
            let selected = selectedItems.map { EmojiesSectionRowItem.SelectedItem(source: $0.source, style: $0.type) }
            let window: ReactionsWindowController
            switch picker {
            case let .reactions(tags):
                window = ReactionsWindowController(context, peerId: peerId, selectedItems: selected, react: react, reactLarge: reactLarge, orderedTags: tags)
            case .messageEffects:
                window = ReactionsWindowController(context, peerId: peerId, selectedItems: selected, react: react, moveTop: true, mode: .messageEffects)
            }
            return { slot in
                if let source = ChatReactionSlot.source(for: slot) { window.show(source) }
            }
        }
        hooks.messageNewReactions = { $0.newReactions(with: $1, isTags: $2) }
        return hooks
    }
}
