import Foundation

/// The answer of `/devicecode` (RFC 8628): the code the user types at the verification URI.
public struct GraphDeviceCode: Equatable, Sendable {
    public let deviceCode: String
    public let userCode: String
    public let verificationURI: URL
    /// Seconds between polls.
    public let interval: Int
    public let expiresIn: Int

    public init(deviceCode: String, userCode: String, verificationURI: URL, interval: Int, expiresIn: Int) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationURI = verificationURI
        self.interval = interval
        self.expiresIn = expiresIn
    }

    public static func parse(_ data: Data) throws -> GraphDeviceCode {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GraphError(code: "invalid_response", description: String(decoding: data.prefix(200), as: UTF8.self))
        }
        if let error = json["error"] as? String {
            throw GraphError(code: error, description: json["error_description"] as? String ?? "")
        }
        guard let deviceCode = json["device_code"] as? String, !deviceCode.isEmpty,
              let userCode = json["user_code"] as? String, !userCode.isEmpty,
              let uri = (json["verification_uri"] as? String).flatMap(URL.init(string:)), uri.scheme == "https"
        else {
            throw GraphError(code: "invalid_response", description: "incomplete device code response")
        }
        return GraphDeviceCode(
            deviceCode: deviceCode, userCode: userCode, verificationURI: uri,
            interval: max(json["interval"] as? Int ?? 5, 1), expiresIn: json["expires_in"] as? Int ?? 900
        )
    }
}

/// The outcome of one poll of the token endpoint during the device code flow.
public enum GraphDevicePoll: Equatable, Sendable {
    case signedIn(GraphTokens)
    /// The user has not finished yet: poll again after the interval.
    case pending
    /// Poll again, 5 seconds slower (RFC 8628 section 3.5).
    case slowDown
    case failed(GraphError)

    public static func parse(_ data: Data) -> GraphDevicePoll {
        do {
            return .signedIn(try GraphTokens.parse(data))
        } catch let error as GraphError {
            switch error.code {
            case "authorization_pending": return .pending
            case "slow_down": return .slowDown
            default: return .failed(error)
            }
        } catch {
            return .failed(GraphError(code: "invalid_response", description: ""))
        }
    }

    /// The interval to wait before the next poll.
    public func nextInterval(after interval: Int) -> Int {
        self == .slowDown ? interval + 5 : interval
    }
}
