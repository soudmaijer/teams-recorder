import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphSignInOptionsTests {
    private let ownClientID = "11111111-2222-3333-4444-555555555555"
    private let officeTenant = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    // MARK: Apps

    @Test func presetsAreMicrosoftFirstPartyClients() {
        #expect(GraphApp.graphCommandLineTools.presetClientID == "14d82eec-204b-4c2f-b7e8-296a70dab67e")
        #expect(GraphApp.custom.presetClientID == nil)
    }

    @Test func officeIsAFallbackClientUsingDeviceCodeOnly() {
        #expect(GraphApp.office.presetClientID == "d3590ed6-52b3-4102-aeff-aad2292ab01c")
        #expect(GraphSignInSetup.isAvailable(.deviceCode, for: .office))
        #expect(!GraphSignInSetup.isAvailable(.browser, for: .office))
        #expect(!GraphSignInSetup.isAvailable(.embedded, for: .office))
        #expect(GraphSignInSetup.defaultMethod(for: .office) == .deviceCode)
        #expect(GraphSignInSetup.defaultMethod(for: .graphCommandLineTools) == .browser)
    }

    @Test func officeWithBrowserReportsItNeedsDeviceCode() {
        let setup = GraphSignInSetup(app: .office, method: .browser)
        #expect(setup.problem != nil)
        #expect(setup.config == nil)
    }

    @Test func officeWithDeviceCodeIsReady() {
        #expect(GraphSignInSetup(app: .office, method: .deviceCode).config?.clientID == "d3590ed6-52b3-4102-aeff-aad2292ab01c")
    }

    @Test func teamsClientIsNotOffered() {
        #expect(!GraphApp.allCases.contains { $0.presetClientID?.hasPrefix("1fec8e78") == true })
    }

    @Test func defaultsAreOfficeAutomaticTenantAndDeviceCode() throws {
        let setup = GraphSignInSetup()
        #expect(setup.app == .office)
        #expect(GraphApp.allCases.first == .office)
        #expect(setup.tenantMode == .automatic)
        #expect(setup.method == .deviceCode)
        let config = try #require(setup.config)
        #expect(config.clientID == "d3590ed6-52b3-4102-aeff-aad2292ab01c")
        #expect(config.tenant == "organizations")
    }

    @Test func customAppUsesTheEnteredClientID() {
        let setup = GraphSignInSetup(app: .custom, customClientID: ownClientID)
        #expect(setup.config?.clientID == ownClientID)
    }

    @Test func customAppRejectsClientIDThatIsNoGuid() {
        let setup = GraphSignInSetup(app: .custom, customClientID: "my-app")
        #expect(setup.config == nil)
        #expect(setup.problem?.contains("Client ID") == true)
    }

    @Test func presetIgnoresTheCustomClientID() {
        let setup = GraphSignInSetup(app: .graphCommandLineTools, customClientID: "not-a-guid")
        #expect(setup.config?.clientID == "14d82eec-204b-4c2f-b7e8-296a70dab67e")
    }

    // MARK: Tenant

    @Test func automaticTenantIsTheHomeTenantOfTheAccount() {
        #expect(GraphSignInSetup(tenantMode: .automatic, officeTenant: officeTenant, customTenant: "x.nl").tenant == "organizations")
    }

    @Test func officeTenantUsesTheDetectedID() {
        #expect(GraphSignInSetup(tenantMode: .office, officeTenant: officeTenant).config?.tenant == officeTenant)
    }

    @Test func officeTenantWithoutDetectionCannotSignIn() {
        let setup = GraphSignInSetup(tenantMode: .office, officeTenant: nil)
        #expect(setup.config == nil)
        #expect(setup.problem?.contains("Automatisch") == true)
    }

    @Test func customTenantUsesTheEnteredID() {
        #expect(GraphSignInSetup(tenantMode: .custom, customTenant: "contoso.onmicrosoft.com").config?.tenant == "contoso.onmicrosoft.com")
    }

    @Test func customTenantRejectsUnusableID() {
        let setup = GraphSignInSetup(tenantMode: .custom, customTenant: "contoso")
        #expect(setup.config == nil)
        #expect(setup.problem?.contains("Tenant ID") == true)
    }

    // MARK: Method

    @Test func embeddedWindowOnlyWithOwnAppRegistration() {
        #expect(GraphSignInSetup.isAvailable(.embedded, for: .custom))
        #expect(!GraphSignInSetup.isAvailable(.embedded, for: .graphCommandLineTools))
        // Device code fits every app; browser fits all but Office.
        for app in GraphApp.allCases { #expect(GraphSignInSetup.isAvailable(.deviceCode, for: app)) }
        #expect(GraphSignInSetup.isAvailable(.browser, for: .graphCommandLineTools))
        #expect(GraphSignInSetup.isAvailable(.browser, for: .custom))
        #expect(!GraphSignInSetup.isAvailable(.browser, for: .office))
    }

    @Test func embeddedWindowWithPresetCannotSignIn() {
        let setup = GraphSignInSetup(app: .graphCommandLineTools, method: .embedded)
        #expect(setup.config == nil)
        #expect(setup.problem?.contains("eigen app-registratie") == true)
        #expect(GraphSignInSetup(app: .custom, customClientID: ownClientID, method: .embedded).config != nil)
    }

    @Test func choicesRoundTripThroughRawValues() {
        for app in GraphApp.allCases { #expect(GraphApp(rawValue: app.rawValue) == app) }
        for mode in GraphTenantMode.allCases { #expect(GraphTenantMode(rawValue: mode.rawValue) == mode) }
        for method in GraphSignInMethod.allCases { #expect(GraphSignInMethod(rawValue: method.rawValue) == method) }
        #expect(GraphApp(rawValue: "teams") == nil)
    }
}
