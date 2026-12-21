import AppKit

extension MascotKind {
    @MainActor
    func makeHologramView(environment: HologramEnvironment = .system) -> HologramView {
        HologramView(mascot: self, environment: environment)
    }
}

final class TouchBarStatusView: NSView {
    private static let slideDuration: TimeInterval = 0.35
    private static let slideTiming = CAMediaTimingFunction(name: .easeInEaseOut)
    private static let fadeDuration: TimeInterval = 0.25
    private static let emphasisKey = "emphasis.scale"

    private let environment: HologramEnvironment
    private let holograms: [MascotKind: HologramView]
    private let effects = MultiAgentEffectsLayer()
    private var placedTargets: [MascotKind: NSRect] = [:]
    private var needsImmediatePlacement: Set<MascotKind> = []
    private var barAppearance = TouchBarAppearance.standard
    private var lanes = AgentLane.allInactive
    private var selection = LaneSelection.empty
    private var slotLayout = BarSlotLayout.make(forCount: 1)
    private var effectsPlan = MultiAgentEffectsPlan(
        agents: [:], links: [], activeAgentCount: 0, concurrentUnitCount: 0, context: .off
    )
    private var previousStates: [MascotKind: AssistantState] = [:]
    private var appliedEmphasis: [MascotKind: EmphasisKey] = [:]
    private var effectsSignature: EffectsSignature?
    private var lastReducesMotion = false
    private let tapRecognizer = NSClickGestureRecognizer()

    private struct EmphasisKey: Equatable {
        var scale: CGFloat
        var size: CGSize
    }

    private struct EffectsSignature: Equatable {
        var plan: MultiAgentEffectsPlan
        var frames: [MascotKind: NSRect]
        var scale: CGFloat
        var running: Bool
    }

    private static let dragThreshold: CGFloat = 3

    private var mouseDownLocation: NSPoint?
    private var mouseDragged = false

    var onTap: (@MainActor (MascotKind) -> Void)?
    var acceptsMouseTaps = false

    init(frame frameRect: NSRect, environment: HologramEnvironment = .system) {
        self.environment = environment
        holograms = Dictionary(
            uniqueKeysWithValues: MascotKind.allCases.map { ($0, $0.makeHologramView(environment: environment)) }
        )
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        MascotKind.allCases.compactMap { holograms[$0] }.forEach { addSubview($0) }
        layer?.addSublayer(effects.underlay)
        layer?.addSublayer(effects.root)
        effects.setRunning(false)
        installTapRecognizer()
        apply(lanes: AgentLane.allInactive)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    convenience init(environment: HologramEnvironment = .system) {
        self.init(frame: NSRect(origin: .zero, size: Self.preferredSize(forVisibleLanes: 0)), environment: environment)
    }

    static var preferredSize: NSSize {
        preferredSize(forVisibleLanes: MascotKind.allCases.count)
    }

    static func preferredSize(forVisibleLanes count: Int) -> NSSize {
        BarSlotLayout.make(forCount: count).size
    }

    override var intrinsicContentSize: NSSize {
        slotLayout.size
    }

    var visibleMascots: [MascotKind] {
        selection.mascots
    }

    var currentSelection: LaneSelection {
        selection
    }

    var currentSlotLayout: BarSlotLayout {
        slotLayout
    }

    var currentEffectsPlan: MultiAgentEffectsPlan {
        effectsPlan
    }

    var effectsLayerCount: Int {
        effects.layerCount
    }

    var effectsAnimationCount: Int {
        effects.animatingLayerCount
    }

    var effectsLayers: MultiAgentEffectsLayer {
        effects
    }

    var activeAgentCount: Int {
        effectsPlan.activeAgentCount
    }

    var concurrentUnitCount: Int {
        effectsPlan.concurrentUnitCount
    }

    var presentedMascots: [MascotKind] {
        barAppearance.order.filter { holograms[$0]?.isPresented == true }
    }

    var currentAppearance: TouchBarAppearance {
        barAppearance
    }

    func apply(appearance newAppearance: TouchBarAppearance, reducesMotion: Bool? = nil) {
        guard newAppearance != barAppearance else {
            return
        }
        barAppearance = newAppearance
        refresh(reducesMotion: reducesMotion ?? environment.motion.reducesMotion)
    }

    func apply(lanes newLanes: [AgentLane], reducesMotion: Bool? = nil) {
        lanes = newLanes
        refresh(reducesMotion: reducesMotion ?? environment.motion.reducesMotion)
    }

    func refreshMotion(reducesMotion: Bool? = nil) {
        let reduces = reducesMotion ?? environment.motion.reducesMotion
        holograms.values.forEach { $0.refreshMotion(reducesMotion: reduces) }
        refresh(reducesMotion: reduces)
    }

    func ping(mascot: MascotKind) {
        holograms[mascot]?.ping()
    }

    func glitch(mascot: MascotKind) {
        holograms[mascot]?.glitch()
    }

    func hologram(for mascot: MascotKind) -> HologramView? {
        holograms[mascot]
    }

    func mascot(at point: NSPoint) -> MascotKind? {
        barAppearance.order.first { mascot in
            guard let hologram = holograms[mascot], hologram.isPresented else {
                return false
            }
            let slot = placedTargets[mascot] ?? hologram.frame
            return abs(point.x - slot.midX) <= slotLayout.pitch / 2 && point.y >= 0 && point.y <= bounds.height
        }
    }

    @discardableResult
    func handleTap(at point: NSPoint) -> MascotKind? {
        guard let mascot = mascot(at: point) else {
            return nil
        }
        onTap?(mascot)
        return mascot
    }

    static func shouldSlide(animated: Bool, reducesMotion: Bool, hasWindow: Bool) -> Bool {
        animated && !reducesMotion && hasWindow
    }

    override func layout() {
        super.layout()
        layoutHolograms(animated: false, reducesMotion: lastReducesMotion)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        effects.setRunning(window != nil)
        effects.resetCaches()
        effectsSignature = nil
        layoutHolograms(animated: false, reducesMotion: lastReducesMotion)
    }

    override var mouseDownCanMoveWindow: Bool {
        !acceptsMouseTaps
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        acceptsMouseTaps
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return acceptsMouseTaps && hit != nil ? self : hit
    }

    override func mouseDown(with event: NSEvent) {
        guard acceptsMouseTaps else {
            super.mouseDown(with: event)
            return
        }
        mouseDownLocation = event.locationInWindow
        mouseDragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard acceptsMouseTaps, let origin = mouseDownLocation, !mouseDragged else {
            super.mouseDragged(with: event)
            return
        }
        let current = event.locationInWindow
        guard hypot(current.x - origin.x, current.y - origin.y) >= Self.dragThreshold else {
            return
        }
        mouseDragged = true
        guard let window, window.isMovableByWindowBackground else {
            return
        }
        window.performDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard acceptsMouseTaps else {
            super.mouseUp(with: event)
            return
        }
        defer {
            mouseDownLocation = nil
            mouseDragged = false
        }
        guard mouseDownLocation != nil, !mouseDragged else {
            return
        }
        handleTap(at: convert(event.locationInWindow, from: nil))
    }

    private func installTapRecognizer() {
        tapRecognizer.target = self
        tapRecognizer.action = #selector(didRecognizeTap(_:))
        tapRecognizer.numberOfClicksRequired = 1
        tapRecognizer.allowedTouchTypes = [.direct]
        addGestureRecognizer(tapRecognizer)
    }

    @objc private func didRecognizeTap(_ recognizer: NSClickGestureRecognizer) {
        handleTap(at: recognizer.location(in: self))
    }

    private func refresh(reducesMotion reduces: Bool) {
        lastReducesMotion = reduces
        let context = EffectsContext(intensity: barAppearance.effectsIntensity, reducesMotion: reduces)
        selection = LaneSelector.select(lanes: lanes, policy: barAppearance.selection)
        effectsPlan = MultiAgentEffectsPlan.make(lanes: lanes, selection: selection, context: context)
        presentSelection(context: context)
        refreshAccessibility()
        layoutHolograms(animated: true, reducesMotion: reduces)
    }

    private func presentSelection(context: EffectsContext) {
        let previousLayout = slotLayout
        slotLayout = BarSlotLayout.make(forCount: selection.shown.count)
        let shown = Set(selection.mascots)
        let animatesChange = window != nil && !context.reducesMotion
        for lane in lanes {
            guard let hologram = holograms[lane.mascot] else {
                continue
            }
            let isShown = shown.contains(lane.mascot)
            if isShown && !hologram.isPresented {
                needsImmediatePlacement.insert(lane.mascot)
            }
            let agentPlan = effectsPlan.agents[lane.mascot]
            hologram.apply(style: barAppearance.style(for: lane.mascot))
            hologram.apply(state: lane.state, urgency: lane.urgency, reducesMotion: context.reducesMotion)
            hologram.apply(subagentCount: isShown && lane.isActive ? lane.subagentCount : 0)
            hologram.setPresented(isShown, animated: true)
            applyAlpha(agentPlan?.viewAlpha ?? 1, to: hologram, animated: animatesChange)
            playTransitionIfNeeded(for: lane, shown: isShown, hologram: hologram, context: context)
        }
        if previousLayout.size != slotLayout.size {
            invalidateIntrinsicContentSize()
            setFrameSize(slotLayout.size)
        }
    }

    private func applyAlpha(_ alpha: CGFloat, to hologram: HologramView, animated: Bool) {
        guard hologram.alphaValue != alpha else {
            return
        }
        guard animated else {
            hologram.alphaValue = alpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            hologram.animator().alphaValue = alpha
        }
    }

    private func playTransitionIfNeeded(for lane: AgentLane, shown: Bool, hologram: HologramView, context: EffectsContext) {
        let previous = previousStates[lane.mascot]
        previousStates[lane.mascot] = lane.state
        guard shown, hologram.isPresented, window != nil,
              MultiAgentEffectsPlan.shouldPulseOnTransition(from: previous, to: lane.state, context: context) else {
            return
        }
        effects.playTransition(for: lane.mascot, tint: tint(for: lane.mascot, state: lane.state), intensity: context.intensity)
    }

    private func tint(for mascot: MascotKind, state: AssistantState) -> PaletteColor {
        MascotPalette.palette(for: state, mascot: mascot, accent: barAppearance.style(for: mascot).accent).highlight
    }

    private func refreshAccessibility() {
        for lane in lanes {
            guard let hologram = holograms[lane.mascot] else {
                continue
            }
            let name = barAppearance.names.name(for: lane.mascot)
            let base = Strings.TouchBar.hologramLabel(name: name, state: lane.state)
            hologram.setAccessibilityElement(selection.isShown(lane.mascot))
            hologram.setAccessibilityRole(.image)
            hologram.setAccessibilityLabel(Strings.Effects.accessibilityLabel(base: base, units: effectsPlan.agents[lane.mascot]?.badge))
            hologram.toolTip = name
        }
    }

    private func layoutHolograms(animated: Bool, reducesMotion: Bool) {
        let baseSide = HologramMetrics.side(forScale: barAppearance.scale) * slotLayout.scale
        let originY = bounds.height / 2
        let shouldAnimate = Self.shouldSlide(animated: animated, reducesMotion: reducesMotion, hasWindow: window != nil)
        var frames: [MascotKind: NSRect] = [:]

        var slotIndex = 0
        for mascot in barAppearance.order {
            guard let hologram = holograms[mascot], hologram.isPresented else {
                continue
            }
            let side = baseSide
            let centerX = slotLayout.originX(at: slotIndex) + slotLayout.side / 2
            slotIndex += 1
            let target = NSRect(x: centerX - side / 2, y: originY - side / 2, width: side, height: side)
            frames[mascot] = target
            applyEmphasis(effectsPlan.agents[mascot]?.emphasisScale ?? 1, to: hologram, size: target.size, animated: shouldAnimate)
            let appearsNow = needsImmediatePlacement.remove(mascot) != nil
            guard placedTargets[mascot] != target || appearsNow && hologram.frame != target else {
                continue
            }
            placedTargets[mascot] = target

            if shouldAnimate && !appearsNow && !hologram.isHidden {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = Self.slideDuration
                    context.timingFunction = Self.slideTiming
                    hologram.animator().frame = target
                }
            } else {
                hologram.frame = target
            }
        }
        layoutEffects(frames: frames, slides: shouldAnimate)
    }

    private func applyEmphasis(_ scale: CGFloat, to hologram: HologramView, size: CGSize, animated: Bool) {
        guard let layer = hologram.layer else {
            return
        }
        let key = EmphasisKey(scale: scale, size: size)
        guard appliedEmphasis[hologram.mascot] != key else {
            return
        }
        appliedEmphasis[hologram.mascot] = key
        let anchor = CGPoint(x: layer.anchorPoint.x * size.width, y: layer.anchorPoint.y * size.height)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var transform = CATransform3DMakeTranslation(center.x - anchor.x, center.y - anchor.y, 0)
        transform = CATransform3DScale(transform, scale, scale, 1)
        transform = CATransform3DTranslate(transform, anchor.x - center.x, anchor.y - center.y, 0)
        let previous = layer.presentation()?.sublayerTransform ?? layer.sublayerTransform
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = transform
        CATransaction.commit()
        guard animated, !CATransform3DEqualToTransform(previous, transform) else {
            layer.removeAnimation(forKey: Self.emphasisKey)
            return
        }
        let animation = CABasicAnimation(keyPath: "sublayerTransform")
        animation.fromValue = NSValue(caTransform3D: previous)
        animation.toValue = NSValue(caTransform3D: transform)
        animation.duration = Self.fadeDuration
        animation.timingFunction = Self.slideTiming
        layer.add(animation, forKey: Self.emphasisKey)
    }

    private func layoutEffects(frames: [MascotKind: NSRect], slides: Bool) {
        let signature = EffectsSignature(
            plan: effectsPlan, frames: frames, scale: contentsScale, running: effects.isRunning
        )
        guard signature != effectsSignature else {
            return
        }
        effectsSignature = signature
        var tints: [MascotKind: PaletteColor] = [:]
        for lane in lanes {
            tints[lane.mascot] = tint(for: lane.mascot, state: lane.isActive ? lane.state : .working)
        }
        effects.apply(
            plan: effectsPlan,
            frames: frames,
            tints: tints,
            contentsScale: contentsScale,
            slide: slides ? (Self.slideDuration, Self.slideTiming) : nil
        )
    }

    private var contentsScale: CGFloat {
        window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    }
}
