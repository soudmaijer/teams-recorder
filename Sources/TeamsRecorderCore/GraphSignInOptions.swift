import Foundation

/// The public client that signs in. Microsoft's first-party clients need no app registration,
/// but accept only a `http://localhost` redirect or the device code flow.
public enum GraphApp: String, CaseIterable, Sendable {
    case graphCommandLineTools
    /// A fallback for organizations that block Graph Command Line Tools: the app signs in as Office.
    /// Only the device code flow works; Office has no loopback or msauth redirect.
    case office
    case custom

    /// Nil for `custom`: the user enters the client ID.
    public var presetClientID: String? {
        switch self {
        case .graphCommandLineTools: "14d82eec-204b-4c2f-b7e8-296a70dab67e"
        case .office: "d3590ed6-52b3-4102-aeff-aad2292ab01c"
        case .custom: nil
        }
    }
}

/// Which tenant the sign-in goes to.
public enum GraphTenantMode: String, CaseIterable, Sendable {
    /// `organizations`: the home tenant of the account that signs in.
    case automatic
    /// The tenant ID in the Microsoft Office preferences. It can belong to another organization than the account.
    case office
    case custom
}

public enum GraphSignInMethod: String, CaseIterable, Sendable {
    /// The default browser with a loopback redirect. On a managed Mac it can pass the device state.
    case browser
    /// `ASWebAuthenticationSession` with the msauth redirect: only an own app registration has that redirect.
    case embedded
    case deviceCode
}

/// The choices in the tab Outlook / Teams, resolved to a configuration.
public struct GraphSignInSetup: Equatable, Sendable {
    public var app: GraphApp
    public var customClientID: String
    public var tenantMode: GraphTenantMode
    /// The tenant found in the Office preferences, nil when there is none.
    public var officeTenant: String?
    public var customTenant: String
    public var method: GraphSignInMethod

    public init(app: GraphApp = .graphCommandLineTools, customClientID: String = "", tenantMode: GraphTenantMode = .automatic,
                officeTenant: String? = nil, customTenant: String = "", method: GraphSignInMethod = .browser) {
        self.app = app
        self.customClientID = customClientID
        self.tenantMode = tenantMode
        self.officeTenant = officeTenant
        self.customTenant = customTenant
        self.method = method
    }

    public var clientID: String { app.presetClientID ?? customClientID }

    /// Nil when the Office mode has no detected tenant.
    public var tenant: String? {
        switch tenantMode {
        case .automatic: "organizations"
        case .office: officeTenant
        case .custom: customTenant
        }
    }

    /// The embedded window uses the msauth redirect, which only an own app registration can have.
    /// Microsoft Office has no loopback redirect either, so it signs in only with the device code flow.
    public static func isAvailable(_ method: GraphSignInMethod, for app: GraphApp) -> Bool {
        switch app {
        case .office: return method == .deviceCode
        case .custom: return true
        case .graphCommandLineTools: return method != .embedded
        }
    }

    /// The sign-in method to fall back to when the chosen one does not fit the app.
    public static func defaultMethod(for app: GraphApp) -> GraphSignInMethod {
        app == .office ? .deviceCode : .browser
    }

    /// Why sign-in cannot start, or nil.
    public var problem: String? {
        guard let tenant else {
            return String(localized: "Er is geen tenant gevonden in de instellingen van Microsoft Office. Kies Automatisch via account.")
        }
        if !Self.isAvailable(method, for: app) {
            return app == .office
                ? String(localized: "Microsoft Office werkt alleen met Device code. Die methode is gekozen.")
                : String(localized: "Venster in de app werkt alleen met een eigen app-registratie. Kies Browser of Device code.")
        }
        return GraphAuthConfig.problem(tenant: tenant, clientID: clientID)
    }

    public var config: GraphAuthConfig? {
        guard problem == nil, let tenant else { return nil }
        return GraphAuthConfig(tenant: tenant, clientID: clientID)
    }
}
