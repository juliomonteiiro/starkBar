import AppKit
import QuartzCore

final class HologramView: NSView {
    let mascot: MascotKind
    let stack: HologramLayerStack
    let animator: HologramAnimator
    let presentation: HologramPresentation

    private let environment: HologramEnvironment
    private let visibility: HologramVisibilityMonitor
    private var state: AssistantState = .inactive
    private var applied: AppliedConfiguration?
    private(set) var urgency: WaitUrgency = .calm
    private(set) var reducesMotion = false
    private(set) var style = HologramStyle.standard

    private struct AppliedConfiguration: Equatable {
        var state: AssistantState
        var urgency: WaitUrgency
        var reducesMotion: Bool
        var rests: Bool
        var style: HologramStyle
    }

    init(mascot: MascotKind, frame: NSRect? = nil, environment: HologramEnvironment = .system) {
        self.mascot = mascot
        self.environment = environment
        stack = HologramLayerStack(rig: MascotRigs.rig(for: mascot))
        animator = HologramAnimator(stack: stack)
        presentation = HologramPresentation(content: stack.contentLayer)
        visibility = HologramVisibilityMonitor(environment: environment)
        super.init(frame: frame ?? NSRect(x: 0, y: 0, width: HologramMetrics.grid, height: HologramMetrics.grid))
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.addSublayer(stack.contentLayer)
        visibility.onChange = { [weak self] _ in
            self?.systemVisibilityChanged()
        }
        isHidden = true
        reducesMotion = environment.motion.reducesMotion
        apply(state: .inactive)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isPresented: Bool {
        presentation.isPresented
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: HologramMetrics.grid, height: HologramMetrics.grid)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibility.attach(to: window)
        guard window != nil else {
            suspendAnimations()
            return
        }
        reapply()
        presentation.playPendingEntranceIfNeeded(reducesMotion: reducesMotion)
    }

    override func layout() {
        super.layout()
        stack.layout(in: bounds)
    }

    func setPresented(_ presented: Bool, animated: Bool) {
        guard presentation.begin(presented: presented, reducesMotion: reducesMotion) else {
            return
        }
        if presented {
            isHidden = false
            reapply()
        }
        guard animated, window != nil else {
            isHidden = !presented
            presentation.deferEntrance(presented && animated)
            if !presented {
                suspendAnimations()
            }
            return
        }
        presentation.animate(presenting: presented, reducesMotion: reducesMotion) { [weak self] in
            self?.completeFadeOut()
        }
    }

    func completeFadeOut() {
        guard presentation.finishFadeOut() else {
            return
        }
        isHidden = true
        suspendAnimations()
    }

    func apply(style newStyle: HologramStyle) {
        guard newStyle != style else {
            return
        }
        style = newStyle
        reapply()
    }

    func apply(state: AssistantState, urgency: WaitUrgency = .calm, reducesMotion: Bool? = nil) {
        let reduces = reducesMotion ?? environment.motion.reducesMotion
        let effectiveUrgency: WaitUrgency = state == .waiting ? urgency : .calm
        let rests = style.restsWhenIdle && (state == .idle || state == .inactive)
        let next = AppliedConfiguration(
            state: state, urgency: effectiveUrgency, reducesMotion: reduces, rests: rests, style: style
        )
        let previous = applied
        let stateChanged = previous?.state != state
        let urgencyChanged = previous?.urgency != effectiveUrgency
        let configurationChanged = previous != next
        let escalated = !stateChanged && previous.map { effectiveUrgency > $0.urgency } == true
        applied = next
        self.state = state
        self.urgency = effectiveUrgency
        self.reducesMotion = reduces
        let profile = MascotAnimationProfile.profile(for: state, urgency: effectiveUrgency, reduceMotion: reduces || rests)

        stack.layout(in: bounds)
        if configurationChanged {
            let crossfades = (stateChanged || urgencyChanged) && window != nil && presentation.isPresented
            stack.updateMark(for: state)
            CATransaction.begin()
            CATransaction.setDisableActions(!crossfades)
            CATransaction.setAnimationDuration(HologramTiming.crossfadeDuration)
            stack.applyColors(
                palette: MascotPalette.palette(for: state, mascot: mascot, accent: style.accent),
                profile: profile,
                state: state,
                glow: style.glow
            )
            CATransaction.commit()
        }

        guard runsAnimations else {
            suspendAnimations()
            return
        }
        if configurationChanged || !animator.isAnimating {
            animator.restart(profile: profile, state: state, reducesMotion: reduces)
        }
        if escalated && presentation.isPresented && !reduces {
            animator.playEscalationBurst()
        }
        if reduces {
            animator.cancelGlitch()
        }
        stack.satellites.updateOrbit(active: !reduces)
    }

    func apply(subagentCount: Int) {
        stack.satellites.apply(
            count: subagentCount,
            animated: window != nil && presentation.isPresented,
            reducesMotion: reducesMotion
        )
    }

    func glitch() {
        guard window != nil, presentation.isPresented, !visibility.isSuspended, state.allowsGlitch else {
            return
        }
        animator.playGlitch(reducesMotion: reducesMotion)
    }

    func ping() {
        guard window != nil, animator.isAnimating, state.allowsPing, !reducesMotion else {
            return
        }
        animator.playPing()
    }

    func refreshMotion(reducesMotion: Bool? = nil) {
        apply(state: state, urgency: urgency, reducesMotion: reducesMotion)
        stack.satellites.restyle(reducesMotion: self.reducesMotion)
    }

    private var runsAnimations: Bool {
        window != nil && (presentation.isPresented || presentation.isFadingOut) && !visibility.isSuspended
    }

    private func reapply() {
        apply(state: state, urgency: urgency, reducesMotion: reducesMotion)
    }

    private func systemVisibilityChanged() {
        if visibility.isSuspended {
            suspendAnimations(keepingRotation: true)
        } else {
            reapply()
        }
    }

    private func suspendAnimations(keepingRotation: Bool = false) {
        guard animator.isAnimating || stack.satellites.isOrbiting || stack.glitch.isPlaying else {
            return
        }
        animator.stop(keepingRotation: keepingRotation)
        animator.cancelGlitch()
        stack.satellites.updateOrbit(active: false)
    }
}

private extension AssistantState {
    var allowsGlitch: Bool {
        self == .thinking || self == .working || self == .waiting
    }

    var allowsPing: Bool {
        self == .thinking || self == .working
    }
}
