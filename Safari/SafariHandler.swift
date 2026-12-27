import SafariServices

/// Answers the extension's own script (Resources/background.js) with the snippets the app keeps on this device. It only
/// reads the file the app shares with its keyboard: no page can ask it, and it has nothing to send anywhere.
final class SafariHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let snippets = (SharedLibrary.load()?.all ?? []).map { ["keyword": $0.keyword, "name": $0.title, "text": $0.text] }
        let answer = NSExtensionItem()
        answer.userInfo = [SFExtensionMessageKey: ["snippets": snippets]]
        context.completeRequest(returningItems: [answer])
    }
}
