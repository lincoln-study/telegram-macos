import ChatHistoryModel
import Colors
import Foundation
import InstantPageRendering
import LoomCore
import PlatformServices
import Postbox
import TelegramCore
import TelegramTheme

public enum ChatCodeColors {
    public static func palette(_ presentation: TelegramPresentationTheme, bubbled: Bool, isIncoming: Bool) -> [String: PlatformColor] {
        let adjust: (PlatformColor) -> PlatformColor = presentation.colors.isDark ? { $0.lighter(amount: 0.05) } : { $0.darker(amount: 0.15) }
        let bubble = presentation.chat.bubble(isIncoming, bubbled)
        let text = adjust(bubble.text), gray = adjust(bubble.grayText), red = adjust(bubble.redUI), green = adjust(bubble.greenUI), blue = adjust(bubble.link)
        let purple = presentation.colors.isDark ? adjust(presentation.colors.peerAvatarVioletTop) : blue.darker(amount: 0.15)
        return [
            "comment": gray,
            "block-comment": gray,
            "prolog": gray,
            "doctype": gray,
            "cdata": gray,
            "punctuation": gray,
            "property": purple,
            "tag": green,
            "boolean": green,
            "number": green,
            "constant": red,
            "symbol": red,
            "deleted": red,
            "selector": red,
            "attr-name": red,
            "string": text,
            "char": purple,
            "builtin": text,
            "inserted": green,
            "operator": blue,
            "entity": blue,
            "url": blue,
            "atrule": text,
            "attr-value": blue,
            "keyword": blue,
            "function-definition": green,
            "class-name": red
        ]
    }

    public static func style(_ presentation: TelegramPresentationTheme, bubbled: Bool = false, isIncoming: Bool = false, isDark: Bool? = nil, textColor: PlatformColor? = nil, fontSize: CGFloat) -> SyntaxterTheme {
        SyntaxterTheme(dark: isDark ?? presentation.colors.isDark, textColor: textColor ?? presentation.colors.text, textFont: LoomFont.code(fontSize), italicFont: LoomFont.italicMonospace(fontSize),
                       mediumFont: LoomFont.semiboldMonospace(fontSize), themeKeys: palette(presentation, bubbled: bubbled, isIncoming: isIncoming))
    }

    public static func spans(in text: String, range: NSRange, language: String?, style: SyntaxterTheme, messageId: MessageId? = nil, loaded: [CodeSyntaxKey: CodeSyntaxResult] = [:],
                             load: @escaping (CodeSyntaxKey, SyntaxterTheme) -> Void = { _, _ in }) -> [(range: NSRange, color: PlatformColor)] {
        let length = (text as NSString).length
        guard let language, let language = CodeSyntax.language(language),
              range.location >= 0, range.length > 0, range.length <= 64 * 1024,
              range.location <= length, range.length <= length - range.location else { return [] }
        let code = (text as NSString).substring(with: range)
        let highlight: CodeSyntax.Highlight?
        if let messageId {
            let key = CodeSyntaxKey(messageId: messageId, range: range, language: language, code: code,
                                    theme: .init(dark: style.dark, textColor: style.textColor, textFont: style.textFont, italicFont: style.italicFont, mediumFont: style.mediumFont))
            highlight = loaded[key]?.highlight
            DispatchQueue.main.async { load(key, style) }
        } else {
            highlight = CodeSyntax.cachedSyntax(code: code, language: language, theme: style)
        }
        var spans: [(range: NSRange, color: PlatformColor)] = []
        if let highlight { CodeSyntax.apply(highlight, to: text, offset: range.location) { spans.append(($0, $1)) } }
        return spans
    }
}
