import Foundation

/// Removing downloaded models you no longer use, and files in the models folder that belong to no model.
public enum ModelCleanup {
    /// Why a model cannot be removed now.
    public enum Blocker: Equatable {
        case isDefault
        case inUse
        case downloading

        public var explanation: String {
            switch self {
            case .isDefault: String(localized: "Dit is het standaardmodel. Kies eerst een ander standaardmodel.")
            case .inUse: String(localized: "Er loopt nu een transcript of samenvatting. Verwijder het model als die klaar is.")
            case .downloading: String(localized: "Dit model wordt nu gedownload.")
            }
        }
    }

    /// Nil when the model can be removed.
    public static func blocker(for modelID: String, defaultModelIDs: Set<String>, isWorking: Bool, downloading: Set<String>) -> Blocker? {
        if downloading.contains(modelID) { return .downloading }
        if defaultModelIDs.contains(modelID) { return .isDefault }
        if isWorking { return .inUse }
        return nil
    }

    /// The top-level entries of the models folder that every known model uses.
    public static var knownEntries: Set<String> {
        var entries: Set<String> = [WhisperArguments.vadModelFileName]
        for model in LocalWhisperModel.all { entries.insert(model.fileName) }
        for model in LocalChatModel.all {
            for path in model.localPaths { entries.insert(String(path.split(separator: "/").first ?? Substring(path))) }
        }
        return entries
    }

    /// Entries of the models folder that belong to no model, such as an aborted download. Hidden files are left alone.
    public static func strayEntries(in entries: [String], known: Set<String> = knownEntries) -> [String] {
        entries.filter { !$0.hasPrefix(".") && !known.contains($0) }.sorted()
    }

    /// "7,1 GB" or "480 MB".
    public static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
