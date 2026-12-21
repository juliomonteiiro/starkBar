import XCTest
@testable import StarkBarCore

final class PreferencesArchiveTests: XCTestCase {
    private let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)

    private func sample() -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.serverPort = 54_321
        preferences.appearance = AppearancePreferences(glowIntensity: 0.7, hologramScale: 0.9, agentOrder: [.ultron, .jarvis])
        preferences[agent: .jarvis] = AgentPreferences(displayName: "Friday", accentColor: AccentColor(hex: "#336699"), urgencyEscalation: false)
        preferences.tap = TapPreferences(launchIfClosed: false)
        preferences[agent: .jarvis].tapAction = .focusApp
        preferences[agent: .jarvis].focusBundleIdentifier = "com.apple.dt.Xcode"
        preferences.touchBar = TouchBarPreferences(recoverySeconds: 8, recoveryEnabled: true, showsIdleAgents: true)
        return preferences
    }

    private func text(_ data: Data) -> String {
        String(decoding: data, as: UTF8.self)
    }

    func testRoundTrip() throws {
        let data = try PreferencesArchive.encode(sample(), exportedAt: fixedDate)
        XCTAssertEqual(try PreferencesArchive.decode(data), sample())
    }

    func testExportIsReadableVersionedAndImpersonal() throws {
        let json = text(try PreferencesArchive.encode(sample(), exportedAt: fixedDate))
        XCTAssertTrue(json.contains("\n"))
        XCTAssertTrue(json.contains(#""exportedBy" : "Stark Bar""#))
        XCTAssertTrue(json.contains(#""schemaVersion" : 5"#))
        XCTAssertTrue(json.contains(#""exportedAt" : "2027-01-15T08:00:00Z""#))
        XCTAssertLessThan(try XCTUnwrap(json.range(of: "exportedAt")).lowerBound, try XCTUnwrap(json.range(of: "exportedBy")).lowerBound)
        XCTAssertFalse(json.contains("/Users"))
        XCTAssertFalse(json.contains(NSHomeDirectory()))
        XCTAssertFalse(json.contains(NSUserName()))
        XCTAssertFalse(json.contains(ProcessInfo.processInfo.hostName))
    }

    func testExportIsDeterministic() throws {
        XCTAssertEqual(try PreferencesArchive.encode(sample(), exportedAt: fixedDate), try PreferencesArchive.encode(sample(), exportedAt: fixedDate))
    }

    func testImportAlwaysSanitizes() throws {
        let json = """
        {"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":2,"preferences":{
        "schemaVersion":2,"serverPort":80,"completedFeedbackSeconds":9999,
        "appearance":{"glowIntensity":50,"hologramScale":0,"agentOrder":["ultron","ultron"]},
        "agents":{"jarvis":{"displayName":"\\u0007Evil\\n"}},
        "tap":{"action":"focusApp","focusBundleIdentifier":"/bin/sh"},
        "touchBar":{"recoverySeconds":0}}}
        """
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.serverPort, StarkBarPreferences.Defaults.serverPort)
        XCTAssertEqual(result.completedFeedbackSeconds, 30)
        XCTAssertEqual(result.appearance, AppearancePreferences(glowIntensity: 1.5, hologramScale: 0.8, agentOrder: [.ultron, .jarvis]))
        XCTAssertEqual(result[agent: .jarvis].displayName, "Evil")
        XCTAssertEqual(result[agent: .jarvis].tapAction, .focusApp)
        XCTAssertEqual(result[agent: .jarvis].focusBundleIdentifier, "com.microsoft.VSCode")
        XCTAssertEqual(result[agent: .ultron].focusBundleIdentifier, "com.microsoft.VSCode")
        XCTAssertEqual(result.touchBar.recoverySeconds, 1)
        XCTAssertEqual(result, result.sanitized())
    }

    func testRejectsFilesOverTheSizeLimit() throws {
        let padding = String(repeating: "a", count: PreferencesArchive.maximumByteCount)
        let json = #"{"exportedBy":"Stark Bar","schemaVersion":2,"junk":"\#(padding)"}"#
        XCTAssertThrowsError(try PreferencesArchive.decode(Data(json.utf8))) { error in
            guard case PreferencesArchiveError.tooLarge = error else {
                return XCTFail("esperava tooLarge, veio \(error)")
            }
            XCTAssertTrue(error.localizedDescription.contains("KB"))
        }
        let exactly = Data(repeating: 0x20, count: PreferencesArchive.maximumByteCount)
        XCTAssertThrowsError(try PreferencesArchive.decode(exactly)) { error in
            XCTAssertEqual(error as? PreferencesArchiveError, .notAnArchive)
        }
    }

    func testRejectsFutureSchemaWithClearMessage() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":99,"preferences":{"coisaNova":[1,2]}}"#
        XCTAssertThrowsError(try PreferencesArchive.decode(Data(json.utf8))) { error in
            XCTAssertEqual(error as? PreferencesArchiveError, .futureSchema(found: 99))
            XCTAssertTrue(error.localizedDescription.contains("99"))
            XCTAssertTrue(error.localizedDescription.contains("Atualize"))
        }
    }

    func testRejectsMaliciousOrMalformedFiles() {
        let cases: [(String, PreferencesArchiveError)] = [
            ("", .notAnArchive),
            ("não é json", .notAnArchive),
            ("[1,2,3]", .notAnArchive),
            ("null", .notAnArchive),
            (#"{"preferences":{}}"#, .notAnArchive),
            (#"{"exportedBy":"Outro App","schemaVersion":2,"preferences":{}}"#, .notAnArchive),
            (#"{"exportedBy":["Stark Bar"],"schemaVersion":2}"#, .notAnArchive),
            (#"{"exportedBy":"Stark Bar","preferences":{}}"#, .missingSchemaVersion),
            (#"{"exportedBy":"Stark Bar","schemaVersion":0,"preferences":{}}"#, .missingSchemaVersion),
            (#"{"exportedBy":"Stark Bar","schemaVersion":-5,"preferences":{}}"#, .missingSchemaVersion),
            (#"{"exportedBy":"Stark Bar","schemaVersion":2}"#, .malformed),
            (#"{"exportedBy":"Stark Bar","schemaVersion":2,"exportedAt":"ontem","preferences":{}}"#, .malformed),
            (#"{"exportedBy":"Stark Bar","schemaVersion":2,"exportedAt":"2027-01-15T08:00:00Z","preferences":{"serverPort":"80"}}"#, .malformed),
            (#"{"exportedBy":"Stark Bar","schemaVersion":2,"exportedAt":"2027-01-15T08:00:00Z","preferences":{"serverPort":99999999}}"#, .malformed),
            (#"{"exportedBy":"Stark Bar","schemaVersion":2,"exportedAt":"2027-01-15T08:00:00Z","preferences":{"appearance":{"glowIntensity":"muito"}}}"#, .malformed)
        ]
        for (json, expected) in cases {
            XCTAssertThrowsError(try PreferencesArchive.decode(Data(json.utf8)), json) { error in
                XCTAssertEqual(error as? PreferencesArchiveError, expected, json)
                XCTAssertNotNil(error.localizedDescription.range(of: "arquivo|formato|Atualize", options: .regularExpression), json)
            }
        }
    }

    func testRejectsBinaryGarbageAndDeepNesting() {
        XCTAssertThrowsError(try PreferencesArchive.decode(Data([0xFF, 0xFE, 0x00, 0x01])))
        let nested = String(repeating: "[", count: 5_000) + String(repeating: "]", count: 5_000)
        XCTAssertThrowsError(try PreferencesArchive.decode(Data(nested.utf8)))
    }

    func testImportOfUnknownFieldsAndAgentsIsTolerated() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":2,"extra":true,"preferences":{"agents":{"hal":{}},"enabledMascots":["hal","ultron"]}}"#
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.enabledMascots, Set([MascotKind.ultron] + MascotKind.introducedInSchemaVersion4))
    }

    func testImportsLegacySchemaOneArchive() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":1,"preferences":{"serverPort":54100}}"#
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.serverPort, 54_100)
        XCTAssertEqual(result.schemaVersion, StarkBarPreferences.currentSchemaVersion)
    }
}
