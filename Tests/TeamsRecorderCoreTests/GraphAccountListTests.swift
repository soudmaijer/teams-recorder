import Foundation
import Testing
@testable import TeamsRecorderCore

private final class MemorySecrets: SecretStore {
    var values: [String: String] = [:]
    func read(_ key: String) -> String? { values[key] }
    func write(_ value: String, for key: String) { values[key] = value.isEmpty ? nil : value }
}

struct GraphAccountListTests {
    private func account(_ id: String, name: String? = nil) -> StoredGraphAccount {
        var account = StoredGraphAccount.new(clientID: "client", tenant: "organizations", id: id)
        account.name = name
        return account
    }

    @Test func addsAccountsInOrder() {
        var list = GraphAccountList()
        list.add(account("a"))
        list.add(account("b"))
        #expect(list.accounts.map(\.id) == ["a", "b"])
        #expect(list.accounts[0].keychainKey != list.accounts[1].keychainKey)
    }

    @Test func signingInTheSamePersonAgainReplacesTheOldRecordAndItsToken() {
        let secrets = MemorySecrets()
        var list = GraphAccountList()
        list.add(account("old", name: "Sanne de Boer <sanne@example.com>"))
        list.add(account("other", name: "Sanne de Boer <sanne@contoso.com>"))
        list.add(account("new"))
        secrets.write("old-token", for: list.accounts[0].keychainKey)
        secrets.write("new-token", for: list.accounts[2].keychainKey)

        let replaced = list.setName("sanne de boer <SANNE@example.com>", of: "new", secrets: secrets)

        #expect(replaced.map(\.id) == ["old"])
        #expect(list.accounts.map(\.id) == ["new", "other"])
        #expect(secrets.values == ["graph-refresh-token.new": "new-token"])
    }

    @Test func aDifferentPersonIsAdded() {
        var list = GraphAccountList()
        list.add(account("a", name: "Sanne de Boer <sanne@example.com>"))
        list.add(account("b"))
        #expect(list.setName("Joris Bakker <joris@example.com>", of: "b", secrets: MemorySecrets()).isEmpty)
        #expect(list.accounts.count == 2)
    }

    @Test func signingOutRemovesTheRecordAndItsToken() {
        let secrets = MemorySecrets()
        var list = GraphAccountList()
        list.add(account("a"))
        list.add(account("b"))
        secrets.write("token-a", for: list.accounts[0].keychainKey)
        secrets.write("token-b", for: list.accounts[1].keychainKey)

        list.remove("a", secrets: secrets)

        #expect(list.accounts.map(\.id) == ["b"])
        #expect(secrets.values == ["graph-refresh-token.b": "token-b"])
    }

    @Test func survivesStorage() {
        var list = GraphAccountList()
        list.add(account("a", name: "Sanne de Boer <sanne@example.com>"))
        #expect(GraphAccountList.decode(list.encoded()) == list)
        #expect(GraphAccountList.decode(nil).accounts.isEmpty)
    }

    @Test func migratesTheSingleSignInOfOlderVersions() {
        let list = GraphAccountList.migrated(clientID: "client", tenant: "organizations", name: "Sanne de Boer")
        #expect(list.accounts.map(\.keychainKey) == [GraphAccountList.legacyKeychainKey])
        #expect(list.accounts.first?.name == "Sanne de Boer")
        #expect(GraphAccountList.migrated(clientID: nil, tenant: "organizations", name: nil).accounts.isEmpty)
    }

    @Test func mergesCalendarsAndCountsASharedMeetingOnce() {
        let nine = ISO8601DateFormatter().date(from: "2026-12-10T09:00:00Z")!
        let ten = nine.addingTimeInterval(3600)
        let work = [GraphEvent(subject: "Sprint planning", start: ten), GraphEvent(subject: "Standup", start: nine)]
        let client = [GraphEvent(subject: "sprint planning ", start: ten.addingTimeInterval(20)), GraphEvent(subject: "Review", start: ten)]

        let merged = GraphCalendar.merged([work, client])

        #expect(merged.map(\.subject) == ["Standup", "Sprint planning", "Review"])
    }
}
