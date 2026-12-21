import AppKit
import QuartzCore

@MainActor
final class HologramPresentation {
    private let content: CALayer
    private let fadeOutTask = DelayedTask()
    private(set) var isPresented = false
    private(set) var isFadingOut = false
    private var pendingEntrance = false

    init(content: CALayer) {
        self.content = content
    }

    func begin(presented: Bool, reducesMotion: Bool) -> Bool {
        guard presented != isPresented else {
            return false
        }
        isPresented = presented
        content.removeAnimation(for: .presence)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.opacity = presented ? 1 : 0
        content.transform = presented || reducesMotion
            ? CATransform3DIdentity
            : CATransform3DMakeScale(HologramTuning.hiddenContentScale, HologramTuning.hiddenContentScale, 1)
        CATransaction.commit()
        pendingEntrance = false
        isFadingOut = false
        fadeOutTask.cancel()
        return true
    }

    func deferEntrance(_ wanted: Bool) {
        pendingEntrance = wanted
    }

    func playPendingEntranceIfNeeded(reducesMotion: Bool) {
        guard pendingEntrance, isPresented else {
            return
        }
        pendingEntrance = false
        content.add(HologramAnimations.presenceAnimation(presenting: true, reducesMotion: reducesMotion), for: .presence)
    }

    func animate(presenting: Bool, reducesMotion: Bool, onHidden: @escaping @MainActor () -> Void) {
        content.add(HologramAnimations.presenceAnimation(presenting: presenting, reducesMotion: reducesMotion), for: .presence)
        guard !presenting else {
            return
        }
        isFadingOut = true
        fadeOutTask.schedule(after: HologramTiming.transitionDuration, action: onHidden)
    }

    func finishFadeOut() -> Bool {
        guard !isPresented else {
            return false
        }
        fadeOutTask.cancel()
        isFadingOut = false
        return true
    }
}
