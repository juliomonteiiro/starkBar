import Foundation

enum CommonModeTimer {
    @MainActor
    static func schedule(interval: TimeInterval, repeats: Bool = true, handler: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats) { _ in
            Task { @MainActor in
                handler()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    @MainActor
    static func isScheduledInCommonModes(_ timer: Timer) -> Bool {
        CFRunLoopContainsTimer(CFRunLoopGetMain(), timer, CFRunLoopMode.commonModes)
    }
}
