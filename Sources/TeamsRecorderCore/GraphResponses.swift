import Foundation

/// An error from the Microsoft identity platform or Graph, with an explanation for the user.
public struct GraphError: Error, Equatable, Sendable {
    public let code: String
    public let description: String

    public init(code: String, description: String) {
        self.code = code
        self.description = description
    }

    /// The AADSTS number in the description, such as "AADSTS65001".
    public var aadstsCode: String? {
        description.range(of: #"AADSTS\d+"#, options: .regularExpression).map { String(description[$0]) }
    }

    /// The first line of Microsoft's description: the rest is trace and correlation IDs.
    public var firstLine: String {
        description.split(whereSeparator: \.isNewline).first.map(String.init) ?? description
    }

    /// What the user can do about it, when we know. Tries the AADSTS number first, then the plain code,
    /// so a code such as access_denied still matches when Microsoft adds an AADSTS number in the text.
    public var explanation: String? {
        if let aadstsCode, let hit = Self.explanation(for: aadstsCode) { return hit }
        return Self.explanation(for: code)
    }

    private static func explanation(for code: String) -> String? {
        switch code {
        case "AADSTS65001", "consent_required":
            return String(localized: "Er is nog geen toestemming voor de rechten van deze app. Geef zelf toestemming in het aanmeldvenster als je organisatie dat toestaat, of vraag een beheerder om toestemming (admin consent).")
        case "AADSTS90094", "AADSTS90008":
            return String(localized: "Alleen een beheerder mag toestemming geven voor deze rechten. Vraag een beheerder om admin consent, of kies een andere app.")
        case "AADSTS65002":
            return String(localized: "Deze Microsoft-app mag geen Graph-token krijgen. Kies Graph Command Line Tools.")
        case "AADSTS50011":
            return String(localized: "De redirect-URI staat niet in de app-registratie. Voeg hem toe onder Authentication → Mobile and desktop applications.")
        case "AADSTS700016":
            return String(localized: "Deze client ID bestaat niet in deze tenant. Controleer de client ID en tenant ID.")
        case "AADSTS90002", "AADSTS900023":
            return String(localized: "Deze tenant bestaat niet. Controleer de tenant ID.")
        case "AADSTS7000218":
            return String(localized: "De app-registratie is geen public client. Zet Allow public client flows aan onder Authentication.")
        case "AADSTS50020", "AADSTS90072":
            return String(localized: "Dit account bestaat niet in deze tenant. Kies bij Tenant Automatisch via account.")
        case "AADSTS50105":
            return String(localized: "Je organisatie staat deze app alleen toe voor toegewezen gebruikers. Probeer Microsoft Office (fallback), of vraag IT om toegang tot deze app.")
        case "AADSTS53003":
            return String(localized: "Je organisatie eist een geregistreerd apparaat (Conditional Access). Kies Browser als aanmeldmethode op een Mac die je organisatie beheert.")
        case "AADSTS50199":
            return String(localized: "Microsoft vraagt een extra bevestiging die hier niet lukte. Probeer het opnieuw of kies Browser als aanmeldmethode.")
        case "AADSTS70020", "expired_token":
            return String(localized: "De code is verlopen voordat je je aanmeldde. Start het aanmelden opnieuw.")
        case "authorization_declined":
            return String(localized: "Aanmelden is geweigerd in de browser.")
        case "AADSTS70008", "AADSTS700082", "invalid_grant", "AADSTS50076", "AADSTS50079", "AADSTS50173", "interaction_required":
            return String(localized: "De aanmelding is verlopen of vraagt een nieuwe bevestiging. Meld opnieuw aan.")
        case "access_denied", "cancelled":
            return String(localized: "Aanmelden is afgebroken.")
        case "timeout":
            return String(localized: "Er kwam binnen 5 minuten geen antwoord uit de browser. Probeer het opnieuw.")
        case "state_mismatch":
            return String(localized: "Het antwoord van Microsoft hoort niet bij deze aanmelding. Probeer het opnieuw.")
        case "ErrorAccessDenied", "Authorization_RequestDenied":
            return String(localized: "Graph weigert de toegang. Controleer of User.Read en Calendars.Read zijn toegekend.")
        case "InvalidAuthenticationToken":
            return String(localized: "Het toegangstoken is ongeldig. Meld opnieuw aan.")
        default:
            return nil
        }
    }

    /// The exact error and, when known, what to do about it.
    public var message: String {
        let exact = description.isEmpty ? code : "\(code): \(firstLine)"
        return explanation.map { "\(exact)\n\n\($0)" } ?? exact
    }
}

public struct GraphTokens: Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresIn: Int
    /// The permissions Microsoft granted, separated by spaces.
    public let scope: String?
    /// The account that signed in, such as "Sanne de Boer <sanne@example.com>", from the ID token.
    public var account: String?

    public init(accessToken: String, refreshToken: String?, expiresIn: Int, scope: String? = nil, account: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.scope = scope
        self.account = account
    }

    /// Name and user name in the payload of an ID token. Only shown, so the signature is not checked.
    public static func account(fromIDToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let name = claims["name"] as? String
        let user = (claims["preferred_username"] as? String) ?? (claims["email"] as? String)
        switch (name, user) {
        case let (name?, user?): return "\(name) <\(user)>"
        case let (name?, nil): return name
        case let (nil, user?): return user
        default: return nil
        }
    }

    /// Parses a token endpoint response; an error body becomes a `GraphError`.
    public static func parse(_ data: Data) throws -> GraphTokens {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let json else { throw GraphError(code: "invalid_response", description: String(decoding: data.prefix(200), as: UTF8.self)) }
        if let error = json["error"] as? String {
            throw GraphError(code: error, description: json["error_description"] as? String ?? "")
        }
        guard let access = json["access_token"] as? String, !access.isEmpty else {
            throw GraphError(code: "invalid_response", description: "no access_token")
        }
        return GraphTokens(accessToken: access, refreshToken: json["refresh_token"] as? String, expiresIn: json["expires_in"] as? Int ?? 3600, scope: json["scope"] as? String,
                           account: (json["id_token"] as? String).flatMap(account(fromIDToken:)))
    }
}

public struct GraphProfile: Equatable, Sendable {
    public let displayName: String
    public let mail: String?

    public static func parse(_ data: Data) throws -> GraphProfile {
        let json = try GraphResponse.object(data)
        return GraphProfile(
            displayName: json["displayName"] as? String ?? "",
            mail: (json["mail"] as? String) ?? (json["userPrincipalName"] as? String)
        )
    }
}

public struct GraphEvent: Equatable, Sendable {
    public let subject: String
    public let start: Date?
    public let attendeeCount: Int
    public let isOnlineMeeting: Bool
    /// An all-day event: its start is midnight in UTC, not a time of day.
    public var isAllDay: Bool = false

    public static func parseList(_ data: Data) throws -> [GraphEvent] {
        let json = try GraphResponse.object(data)
        guard let values = json["value"] as? [[String: Any]] else {
            throw GraphError(code: "invalid_response", description: "no value array")
        }
        return values.map { event in
            let start = event["start"] as? [String: Any]
            return GraphEvent(
                subject: event["subject"] as? String ?? "",
                start: (start?["dateTime"] as? String).flatMap(GraphResponse.date),
                attendeeCount: (event["attendees"] as? [Any])?.count ?? 0,
                isOnlineMeeting: event["isOnlineMeeting"] as? Bool ?? false,
                isAllDay: event["isAllDay"] as? Bool ?? false
            )
        }
    }
}

public enum GraphResponse {
    public static let meURL = URL(string: "https://graph.microsoft.com/v1.0/me?$select=displayName,mail,userPrincipalName")!

    /// Events of the calendar day around `date`, in UTC (the request sends no Prefer time zone header).
    public static func calendarViewURL(day date: Date, calendar: Calendar = .current) -> URL {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let format = ISO8601DateFormatter()
        var components = URLComponents(string: "https://graph.microsoft.com/v1.0/me/calendarView")!
        components.queryItems = [
            URLQueryItem(name: "startDateTime", value: format.string(from: start)),
            URLQueryItem(name: "endDateTime", value: format.string(from: end)),
            URLQueryItem(name: "$select", value: "subject,start,isAllDay,attendees,isOnlineMeeting"),
            URLQueryItem(name: "$orderby", value: "start/dateTime"),
            URLQueryItem(name: "$top", value: "50"),
        ]
        return components.url!
    }

    /// A Graph JSON object, or the `GraphError` in its `error` field.
    static func object(_ data: Data) throws -> [String: Any] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GraphError(code: "invalid_response", description: String(decoding: data.prefix(200), as: UTF8.self))
        }
        if let error = json["error"] as? [String: Any] {
            throw GraphError(code: error["code"] as? String ?? "unknown", description: error["message"] as? String ?? "")
        }
        return json
    }

    /// Graph's `dateTime` in UTC, with up to seven fraction digits and no zone.
    static func date(_ text: String) -> Date? {
        let trimmed = text.split(separator: ".").first.map(String.init) ?? text
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        format.timeZone = TimeZone(identifier: "UTC")
        return format.date(from: trimmed)
    }
}
