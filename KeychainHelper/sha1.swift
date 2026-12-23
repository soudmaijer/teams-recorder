import CryptoKit
import Foundation

/// The form a code requirement names a certificate in.
func sha1(_ data: Data) -> String {
    Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined()
}
