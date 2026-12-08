import Foundation

/// Finds the work tenant ID in the preferences Microsoft Office for Mac keeps outside its sandbox:
/// `com.microsoft.office.plist` (`TenantIDKey`) and `com.microsoft.shared.plist` (`Tenant_Id` per host).
/// The Teams and Outlook containers hold it too, but macOS protects those with a privacy prompt.
public enum MicrosoftTenantDetection {
    public static let preferenceFiles = ["com.microsoft.office.plist", "com.microsoft.shared.plist"]

    /// The tenant of personal Microsoft accounts: not a work tenant.
    static let consumerTenant = "9188040d-6c67-4c5b-b112-36a304b66dad"

    /// The first work tenant ID in the given property lists, in order.
    public static func tenantID(in plists: [Data]) -> String? {
        for data in plists {
            guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) else { continue }
            if let tenant = candidates(in: root).first(where: isWorkTenant) { return tenant.lowercased() }
        }
        return nil
    }

    private static func candidates(in value: Any) -> [String] {
        if let dictionary = value as? [String: Any] {
            let direct = ["TenantIDKey", "Tenant_Id"].compactMap { dictionary[$0] as? String }
            return direct + dictionary.keys.sorted().flatMap { candidates(in: dictionary[$0]!) }
        }
        if let array = value as? [Any] { return array.flatMap(candidates) }
        return []
    }

    static func isWorkTenant(_ text: String) -> Bool {
        guard UUID(uuidString: text) != nil else { return false }
        return text != "00000000-0000-0000-0000-000000000000" && text.lowercased() != consumerTenant
    }
}
