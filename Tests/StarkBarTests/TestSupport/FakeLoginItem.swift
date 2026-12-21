@testable import StarkBarCore

@MainActor
final class FakeLoginItem: LoginItemControlling {
    var status: LoginItemStatus = .disabled
    private(set) var settingsOpened = 0

    func setEnabled(_ enabled: Bool) throws {
        status = enabled ? .enabled : .disabled
    }

    func openSystemSettings() {
        settingsOpened += 1
    }
}
