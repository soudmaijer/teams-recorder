import Foundation

/// One Outlook account that signed in. The refresh token lives in the Keychain under `keychainKey`;
/// this record holds no secrets and is kept in UserDefaults.
public struct StoredGraphAccount: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    /// The client ID and tenant that issued the refresh token: a refresh must use the same.
    public let clientID: String
    public let tenant: String
    public let keychainKey: String
    /// For example "Sanne de Boer <sanne@example.com>"; nil until Graph has told who signed in.
    public var name: String?

    public init(id: String, clientID: String, tenant: String, keychainKey: String, name: String? = nil) {
        self.id = id
        self.clientID = clientID
        self.tenant = tenant
        self.keychainKey = keychainKey
        self.name = name
    }

    /// A new account with its own Keychain entry.
    public static func new(clientID: String, tenant: String, id: String = UUID().uuidString) -> StoredGraphAccount {
        StoredGraphAccount(id: id, clientID: clientID, tenant: tenant, keychainKey: "graph-refresh-token.\(id)")
    }

    /// Two records are the same person when their names match, case ignored.
    func isSamePerson(as other: StoredGraphAccount) -> Bool {
        guard let name, let otherName = other.name else { return false }
        return name.lowercased() == otherName.lowercased()
    }
}

/// Where refresh tokens are kept: the Keychain in the app, a dictionary in tests.
public protocol SecretStore {
    func read(_ key: String) -> String?
    /// An empty value removes the entry.
    func write(_ value: String, for key: String)
}

/// The list of signed-in Outlook accounts and the rules for changing it.
public struct GraphAccountList: Equatable, Sendable {
    public static let defaultsKey = "graphAccounts"
    /// Where the single account of older versions kept its token and choices.
    public static let legacyKeychainKey = "graph-refresh-token"
    public static let legacyClientIDKey = "graphTokenClientID"
    public static let legacyTenantKey = "graphTokenTenant"
    public static let legacyNameKey = "graphSignedInAccount"

    public private(set) var accounts: [StoredGraphAccount]

    public init(accounts: [StoredGraphAccount] = []) {
        self.accounts = accounts
    }

    /// Adds an account, or puts it in place of the record it already has.
    public mutating func add(_ account: StoredGraphAccount) {
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index] = account
        } else {
            accounts.append(account)
        }
    }

    /// Sets the name of an account once Graph has told it. A sign-in of a person already in the list
    /// replaces the older record, and the token of that record is removed. Returns the replaced records.
    @discardableResult
    public mutating func setName(_ name: String, of id: String, secrets: some SecretStore) -> [StoredGraphAccount] {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return [] }
        accounts[index].name = name
        let updated = accounts[index]
        let replaced = accounts.filter { $0.id != id && $0.isSamePerson(as: updated) }
        guard !replaced.isEmpty else { return [] }
        // The new record takes the place of the first one it replaces, so the order in the tab stays.
        let position = accounts.firstIndex { $0.id == replaced[0].id }!
        accounts.removeAll { $0.id == id || replaced.contains($0) }
        accounts.insert(updated, at: min(position, accounts.count))
        for account in replaced where account.keychainKey != updated.keychainKey { secrets.write("", for: account.keychainKey) }
        return replaced
    }

    /// Signs an account out: removes the record and its token.
    @discardableResult
    public mutating func remove(_ id: String, secrets: some SecretStore) -> StoredGraphAccount? {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return nil }
        let account = accounts.remove(at: index)
        secrets.write("", for: account.keychainKey)
        return account
    }

    // MARK: Storage

    public static func decode(_ data: Data?) -> GraphAccountList {
        guard let data, let accounts = try? JSONDecoder().decode([StoredGraphAccount].self, from: data) else { return GraphAccountList() }
        return GraphAccountList(accounts: accounts)
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(accounts)) ?? Data()
    }

    /// The single sign-in of an older version, kept with its own Keychain entry so it needs no new sign-in.
    public static func migrated(clientID: String?, tenant: String?, name: String?) -> GraphAccountList {
        guard let clientID, let tenant else { return GraphAccountList() }
        return GraphAccountList(accounts: [
            StoredGraphAccount(id: "legacy", clientID: clientID, tenant: tenant, keychainKey: legacyKeychainKey, name: name),
        ])
    }
}

extension GraphCalendar {
    /// The events of several calendars as one list. A meeting in two calendars (same subject and start minute) counts once.
    public static func merged(_ calendars: [[GraphEvent]]) -> [GraphEvent] {
        var seen = Set<String>()
        var merged: [GraphEvent] = []
        for event in calendars.joined() {
            let minute = event.start.map { Int($0.timeIntervalSince1970 / 60) } ?? -1
            let key = "\(event.subject.trimmingCharacters(in: .whitespaces).lowercased())@\(minute)"
            if seen.insert(key).inserted { merged.append(event) }
        }
        // Sorted by start; equal starts keep the order of the calendars.
        return merged.enumerated()
            .sorted { ($0.element.start ?? .distantPast, $0.offset) < ($1.element.start ?? .distantPast, $1.offset) }
            .map(\.element)
    }
}
