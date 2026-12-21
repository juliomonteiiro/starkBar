import XCTest
@testable import StarkBarCore

final class TouchBarAvailabilityTests: XCTestCase {
    private func report(
        hardware: Bool = true,
        server: Bool = true,
        controlStrip: Bool = true,
        api: Bool = true,
        active: Bool = false,
        visible: Bool = false,
        mode: PresentationMode = .appWithControlStrip
    ) -> TouchBarAvailabilityReport {
        TouchBarAvailabilityReport(
            hardwarePresent: hardware,
            touchBarServerRunning: server,
            controlStripRunning: controlStrip,
            publicAPIAvailable: api,
            appIsActive: active,
            touchBarVisible: visible,
            presentationMode: mode
        )
    }

    func testMessageTextsAreTheOnesTheDocsDescribe() {
        XCTAssertEqual(Strings.Availability.noHardware, "Touch Bar física não detectada.")
        XCTAssertEqual(Strings.Availability.serverNotRunning, "Hardware presente, mas TouchBarServer não está em execução.")
        XCTAssertEqual(Strings.Availability.publicAPIUnavailable, "API pública NSTouchBar indisponível.")
        XCTAssertEqual(Strings.Availability.publicVisible, "NSTouchBar público visível neste aplicativo.")
        XCTAssertEqual(Strings.Availability.waitingForVisibility, "Aplicativo ativo; aguardando visibilidade do NSTouchBar.")
        XCTAssertEqual(Strings.Availability.foregroundOnly, "Touch Bar disponível. O conteúdo público só aparece com o app em primeiro plano.")
        XCTAssertEqual(Strings.Availability.controlStripNotRunning, "ControlStrip não está em execução; o Control Strip pode não aparecer à direita.")
        XCTAssertEqual(
            Strings.Availability.presentationModeNote("functionKeys"),
            "Modo de apresentação do sistema: functionKeys. A preservação do Control Strip só foi validada em appWithControlStrip."
        )
    }

    func testSummaryWithoutHardware() {
        XCTAssertEqual(report(hardware: false).summary, Strings.Availability.noHardware)
        XCTAssertEqual(report(hardware: false, server: false, api: false, visible: true).summary, Strings.Availability.noHardware, "hardware tem precedência")
    }

    func testSummaryWithoutTouchBarServer() {
        XCTAssertEqual(report(server: false).summary, Strings.Availability.serverNotRunning)
        XCTAssertEqual(report(server: false, api: false, visible: true).summary, Strings.Availability.serverNotRunning)
    }

    func testSummaryWithoutThePublicAPI() {
        XCTAssertEqual(report(api: false).summary, Strings.Availability.publicAPIUnavailable)
        XCTAssertEqual(report(api: false, active: true, visible: true).summary, Strings.Availability.publicAPIUnavailable)
    }

    func testSummaryWhenThePublicBarIsVisible() {
        XCTAssertEqual(report(active: true, visible: true).summary, Strings.Availability.publicVisible)
        XCTAssertEqual(report(active: false, visible: true).summary, Strings.Availability.publicVisible)
    }

    func testSummaryWhenActiveButNotYetVisible() {
        XCTAssertEqual(report(active: true).summary, Strings.Availability.waitingForVisibility)
    }

    func testSummaryWhenTheAppIsInTheBackground() {
        XCTAssertEqual(report().summary, Strings.Availability.foregroundOnly)
    }

    func testNoNotesInTheValidatedConfiguration() {
        XCTAssertTrue(report().notes.isEmpty)
        XCTAssertTrue(report(mode: .notVerified).notes.isEmpty, "modo não verificado já aparece como tal no relatório")
    }

    func testNoteWhenTheControlStripProcessIsMissing() {
        XCTAssertEqual(report(controlStrip: false).notes, [Strings.Availability.controlStripNotRunning])
    }

    func testNoteForEveryPresentationModeThatWasNotValidated() {
        let modes: [PresentationMode] = [.app, .fullControlStrip, .functionKeys, .other("workflows")]
        for mode in modes {
            XCTAssertEqual(report(mode: mode).notes, [Strings.Availability.presentationModeNote(mode.displayText)], "\(mode)")
        }
        XCTAssertEqual(report(controlStrip: false, mode: .functionKeys).notes.count, 2)
    }

    func testNotesStayQuietWithoutHardwareOrServer() {
        XCTAssertTrue(report(hardware: false, controlStrip: false, mode: .app).notes.isEmpty)
        XCTAssertTrue(report(server: false, controlStrip: false, mode: .app).notes.isEmpty)
    }

    func testPresentationModeKnownAndUnknownSystemValues() {
        XCTAssertEqual(PresentationMode(systemValue: "app"), .app)
        XCTAssertEqual(PresentationMode(systemValue: "appWithControlStrip"), .appWithControlStrip)
        XCTAssertEqual(PresentationMode(systemValue: "fullControlStrip"), .fullControlStrip)
        XCTAssertEqual(PresentationMode(systemValue: "functionKeys"), .functionKeys)
        XCTAssertEqual(PresentationMode(systemValue: "workflows"), .other("workflows"))
        XCTAssertEqual(PresentationMode(systemValue: nil), .notVerified)
        XCTAssertEqual(PresentationMode(systemValue: ""), .notVerified)
    }

    func testPresentationModeDisplayTextKeepsTheSystemValue() {
        XCTAssertEqual(PresentationMode.appWithControlStrip.displayText, "appWithControlStrip")
        XCTAssertEqual(PresentationMode.other("workflows").displayText, "workflows")
        XCTAssertEqual(PresentationMode.notVerified.displayText, Strings.Diagnostics.notVerified)
    }

    func testCurrentModeReadsTheTouchBarAgentDomainKey() {
        var requested: [String] = []
        let mode = TouchBarAvailability.currentPresentationMode { domain in
            requested.append(domain)
            return ["PresentationModeGlobal": "appWithControlStrip", "PresentationModeFnModes": ["appWithControlStrip": "functionKeys"]]
        }
        XCTAssertEqual(mode, .appWithControlStrip)
        XCTAssertEqual(requested, ["com.apple.touchbar.agent"])
    }

    func testCurrentModeIsNotVerifiedWhenTheDomainOrKeyIsMissingOrMalformed() {
        XCTAssertEqual(TouchBarAvailability.currentPresentationMode { _ in nil }, .notVerified)
        XCTAssertEqual(TouchBarAvailability.currentPresentationMode { _ in [:] }, .notVerified)
        XCTAssertEqual(TouchBarAvailability.currentPresentationMode { _ in ["PresentationModeGlobal": 3] }, .notVerified)
        XCTAssertEqual(TouchBarAvailability.currentPresentationMode { _ in ["PresentationModeFnModes": "x"] }, .notVerified)
    }

    func testDiagnosticsReportShowsTheSummaryNotesAndEveryRawFlag() {
        let lines = DiagnosticsReportBuilder.touchBarLines(for: report(controlStrip: false, mode: .functionKeys))
        XCTAssertEqual(lines.first, Strings.Diagnostics.touchBarSection)
        XCTAssertEqual(lines[1], "\(Strings.Diagnostics.summary): \(Strings.Availability.foregroundOnly)")
        XCTAssertTrue(lines.contains("- \(Strings.Availability.controlStripNotRunning)"))
        XCTAssertTrue(lines.contains("- \(Strings.Availability.presentationModeNote("functionKeys"))"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.hardware): presente"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.touchBarServer): ativo"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.controlStrip): inativo"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.appActive): não"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.touchBarVisible): não"))
        XCTAssertTrue(lines.contains("\(Strings.Diagnostics.presentationMode): functionKeys"))
    }

    func testDiagnosticsLabelsMatchThePhaseOneCapture() {
        XCTAssertEqual(Strings.Diagnostics.touchBarSection, "Touch Bar")
        XCTAssertEqual(Strings.Diagnostics.hardware, "Hardware")
        XCTAssertEqual(Strings.Diagnostics.touchBarServer, "TouchBarServer")
        XCTAssertEqual(Strings.Diagnostics.controlStrip, "ControlStrip")
        XCTAssertEqual(Strings.Diagnostics.appActive, "App ativo")
        XCTAssertEqual(Strings.Diagnostics.touchBarVisible, "NSTouchBar visível")
        XCTAssertEqual(Strings.Diagnostics.presentationMode, "Modo de apresentação")
    }
}
