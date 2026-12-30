import TelegramCore

public protocol DownloadedMediaStoreManager: AnyObject {
    func store(_ media: AnyMediaReference)
}
