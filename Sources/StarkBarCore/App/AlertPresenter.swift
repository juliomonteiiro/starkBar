import AppKit

@MainActor
enum AlertPresenter {
    @discardableResult
    static func confirm(title: String, message: String, action: String) -> Bool {
        let alert = makeAlert(title: title, message: message)
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: Strings.cancel)
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func inform(title: String, message: String) {
        let alert = makeAlert(title: title, message: message)
        alert.addButton(withTitle: Strings.Alerts.ok)
        alert.runModal()
    }

    private static func makeAlert(title: String, message: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        return alert
    }
}
