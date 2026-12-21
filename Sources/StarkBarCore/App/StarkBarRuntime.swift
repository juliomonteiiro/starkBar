import AppKit

public enum StarkBarRuntime {
    @MainActor
    private static var retainedDelegate: AppDelegate?

    @MainActor
    public static func run(configuration: AppConfiguration) {
        let application = NSApplication.shared
        let delegate = AppDelegate(configuration: configuration)
        retainedDelegate = delegate
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        MainMenuBuilder.install(on: application)
        application.run()
    }
}
