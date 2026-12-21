import Foundation
@testable import StarkBarCore

extension StarkBarPreferences {
    static var hidingIdleAgents: StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.bar.idleStyle = .ocultos
        return preferences
    }
}

extension TouchBarAppearance {
    static var hidingIdleAgents: TouchBarAppearance {
        TouchBarAppearance(preferences: .hidingIdleAgents)
    }
}
