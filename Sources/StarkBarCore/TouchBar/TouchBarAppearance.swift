import CoreGraphics
import Foundation

struct TouchBarAppearance: Equatable, Sendable {
    static let standard = TouchBarAppearance(preferences: .standard)

    var order: [MascotKind]
    var scale: CGFloat
    var styles: [MascotKind: HologramStyle]
    var names: AgentNames
    var selection: BarSelectionPolicy
    var effectsIntensity: Double

    init(preferences: StarkBarPreferences) {
        order = preferences.orderedMascots
        scale = HologramMetrics.clampedScale(preferences.appearance.hologramScale)
        styles = Dictionary(uniqueKeysWithValues: MascotKind.allCases.map { ($0, HologramStyle(preferences: preferences, mascot: $0)) })
        names = AgentNames(preferences: preferences)
        selection = BarSelectionPolicy(preferences: preferences)
        effectsIntensity = preferences.bar.sanitized().effectsIntensity
    }

    func style(for mascot: MascotKind) -> HologramStyle {
        styles[mascot] ?? .standard
    }
}
