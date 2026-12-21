import Foundation
import ObjectiveC

enum PrivateTouchBarSelectors {
    static let presentWithPlacement = "presentSystemModalTouchBar:placement:systemTrayItemIdentifier:"
    static let present = "presentSystemModalTouchBar:systemTrayItemIdentifier:"
    static let dismiss = "dismissSystemModalTouchBar:"

    static let probed = [present, presentWithPlacement, dismiss]

    static func canPresent(among available: Set<String>) -> Bool {
        available.contains(presentWithPlacement) || available.contains(present)
    }

    static func canDismiss(among available: Set<String>) -> Bool {
        available.contains(dismiss)
    }

    static func isImplemented(_ name: String) -> Bool {
        guard let touchBarClass = NSClassFromString("NSTouchBar") else {
            return false
        }
        return class_getClassMethod(touchBarClass, NSSelectorFromString(name)) != nil
    }
}
