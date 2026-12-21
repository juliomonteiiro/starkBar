import XCTest
@testable import StarkBarCore

@MainActor
final class FakeOnboardingEnvironment: OnboardingEnvironment {
    var globalIntegrationAvailable = true
    var serverState = LocalHTTPServerState.running
    var serverPort: UInt16 = 53_777
    var hardwarePresent = true
    private let preferencesBox = PreferencesBox()
    let hookActions: HookActionsPresenter

    var preferences: StarkBarPreferences {
        get { preferencesBox.value }
        set { preferencesBox.value = newValue }
    }
    let manager: HookConfigurationManager
    let home: URL
    private(set) var demoRuns = 0
    private(set) var completions = 0

    init(home: URL) {
        self.home = home
        let manager = TempHome.makeManager(home: home)
        self.manager = manager
        let box = ConfirmationBox()
        confirmationBox = box
        hookActions = HookActionsPresenter(
            manager: { manager },
            modeProvider: { [preferencesBox] in preferencesBox.value[agent: $0.mascot].integrationMode },
            confirm: { title, _, _ in
                box.titles.append(title)
                return box.answer
            }
        )
    }

    func updatePreferences(_ mutate: (inout StarkBarPreferences) -> Void) {
        mutate(&preferences)
        preferences = preferences.sanitized()
    }

    private let confirmationBox: ConfirmationBox

    var confirmationTitles: [String] {
        confirmationBox.titles
    }

    func setConfirmation(_ answer: Bool) {
        confirmationBox.answer = answer
    }

    func touchBarHardwarePresent() async -> Bool {
        hardwarePresent
    }

    func runDemo() {
        demoRuns += 1
    }

    func completeOnboarding() {
        completions += 1
    }

    static func make(for testCase: XCTestCase) throws -> FakeOnboardingEnvironment {
        FakeOnboardingEnvironment(home: try TempHome.make(for: testCase))
    }
}

@MainActor
final class PreferencesBox {
    var value = StarkBarPreferences.standard
}

@MainActor
final class ConfirmationBox {
    var titles: [String] = []
    var answer = true
}
