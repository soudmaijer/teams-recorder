import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphSignInOptionsTests {
    private let ownClientID = "11111111-2222-3333-4444-555555555555"
    private let officeTenant = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    // MARK: Apps

    @Test func presetsAreMicrosoftFirstPartyClients() {
        #expect(GraphApp.graphCommandLineTools.presetClientID == "14d82eec-204b-4c2f-b7e8-296a70dab67e")
        #expect(GraphApp.azureCLI.presetClientID == "04b07795-8ddb-461a-bbee-02f9e1bf7b46")
        #expect(GraphApp.custom.presetClientID == nil)
    }

    @Test func teamsClientIsNotOffered() {
        #expect(!GraphApp.allCases.contains { $0.presetClientID?.hasPrefix("1fec8e78") == true })
    }

    @Test func defaultsAreGraphCommandLineToolsAutomaticTenantAndBrowser() throws {
        let setup = GraphSignInSetup()
        #expect(setup.app == .graphCommandLineTools)
        #expect(setup.tenantMode == .automatic)
        #expect(setup.method == .browser)
        let config = try #require(setup.config)
        #expect(config.clientID == "14d82eec-204b-4c2f-b7e8-296a70dab67e")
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
        let setup = GraphSignInSetup(app: .azureCLI, customClientID: "not-a-guid")
        #expect(setup.config?.clientID == "04b07795-8ddb-461a-bbee-02f9e1bf7b46")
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
        #expect(!GraphSignInSetup.isAvailable(.embedded, for: .azureCLI))
        for method in [GraphSignInMethod.browser, .deviceCode] {
            for app in GraphApp.allCases { #expect(GraphSignInSetup.isAvailable(method, for: app)) }
        }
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
