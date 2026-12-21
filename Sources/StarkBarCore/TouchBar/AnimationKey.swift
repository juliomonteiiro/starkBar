import QuartzCore

enum AnimationKey: String, CaseIterable {
    case presence
    case spin
    case scan
    case jitter
    case halo
    case core
    case nucleus
    case spark
    case ripple
    case markDraw = "mark-draw"
    case ringDraw = "ring-draw"
    case ping
    case pingFlash = "ping-flash"
    case escalation
    case escalationFlash = "escalation-flash"
    case burst
    case completionFlash = "completion-flash"
    case morph
    case morphGlow = "morph-glow"
    case twinkle
    case flare
    case orbit
    case glitchFlash = "glitch-flash"
    case glitchTremor = "glitch-tremor"
    case glitchShake = "glitch-shake"
    case glitchCore = "glitch-core"
}

enum AnimationKeyPath: String {
    case rotationZ = "transform.rotation.z"
    case scale = "transform.scale"
    case translationX = "transform.translation.x"
    case opacity
    case strokeEnd
    case path
    case shadowPath
}

extension CALayer {
    func add(_ animation: CAAnimation, for key: AnimationKey) {
        add(animation, forKey: key.rawValue)
    }

    func removeAnimation(for key: AnimationKey) {
        removeAnimation(forKey: key.rawValue)
    }

    func hasAnimation(for key: AnimationKey) -> Bool {
        animation(forKey: key.rawValue) != nil
    }
}

extension CABasicAnimation {
    convenience init(_ keyPath: AnimationKeyPath) {
        self.init(keyPath: keyPath.rawValue)
    }
}

extension CAKeyframeAnimation {
    convenience init(_ keyPath: AnimationKeyPath) {
        self.init(keyPath: keyPath.rawValue)
    }
}
