import Foundation

/// Removes private data from technical error text before it is shown, copied or stored.
public enum Redaction {
    /// Paths in a home folder become the file name, keys and tokens become "•••".
    public static func redact(_ text: String) -> String {
        var result = text
        // "Bearer <token>" first, so the token is masked as a whole.
        result = replace(#"(?i)bearer\s+\S+"#, in: result, with: "Bearer •••")
        // OpenAI-style keys: sk-..., sk-or-v1-..., sk-ant-...
        result = replace(#"\bsk-[A-Za-z0-9_\-]{8,}"#, in: result, with: "sk-•••")
        // Any other long token: 32 or more letters, digits, - or _ with at least one digit.
        result = replace(#"\b(?=[A-Za-z0-9_\-]*[0-9])[A-Za-z0-9_\-]{32,}\b"#, in: result, with: "•••")
        // Home folder paths, also with a space in a folder name (Application Support), up to the file name.
        result = replace(#"(?:/Users|/private/var/folders|/var/folders)/(?:[^\s:'"]| (?=Support/))*?/([^/\s:'"]+)(?=$|[\s:'",)])(?! Support/)"#, in: result, with: "$1")
        result = replace(#"~/(?:(?:[^\s:'"]| (?=Support/))*?/)?([^/\s:'"]+)(?=$|[\s:'",)])(?! Support/)"#, in: result, with: "$1")
        return result
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
