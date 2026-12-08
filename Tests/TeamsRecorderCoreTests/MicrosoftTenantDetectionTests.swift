import Foundation
import Testing
@testable import TeamsRecorderCore

struct MicrosoftTenantDetectionTests {
    private let tenant = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"

    private func plist(_ value: Any) -> Data {
        try! PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
    }

    @Test func readsTenantIDKeyFromOfficePreferences() {
        let office = plist(["TenantIDKey": tenant, "TenantIDResult": 6])
        #expect(MicrosoftTenantDetection.tenantID(in: [office]) == tenant.lowercased())
    }

    @Test func readsNestedTenantIdFromSharedPreferences() {
        let shared = plist(["HostMetadata.x": ["Audience": "Production", "Tenant_Id": tenant]])
        #expect(MicrosoftTenantDetection.tenantID(in: [plist([:]), shared]) == tenant.lowercased())
    }

    @Test func skipsConsumerAndEmptyTenants() {
        let consumer = plist(["TenantIDKey": "9188040d-6c67-4c5b-b112-36a304b66dad"])
        let zero = plist(["Tenant_Id": "00000000-0000-0000-0000-000000000000"])
        #expect(MicrosoftTenantDetection.tenantID(in: [consumer, zero]) == nil)
        #expect(MicrosoftTenantDetection.tenantID(in: [consumer, plist(["Tenant_Id": tenant])]) == tenant.lowercased())
    }

    @Test func returnsNilWithoutTenantOrForBrokenFiles() {
        #expect(MicrosoftTenantDetection.tenantID(in: []) == nil)
        #expect(MicrosoftTenantDetection.tenantID(in: [Data("not a plist".utf8)]) == nil)
        #expect(MicrosoftTenantDetection.tenantID(in: [plist(["TenantIDKey": "not-a-guid"])]) == nil)
    }
}
