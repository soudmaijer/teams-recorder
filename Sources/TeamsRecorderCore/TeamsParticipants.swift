import Foundation

/// Extracts participant names from the accessibility labels of the Teams video tiles.
///
/// A tile label is comma-separated. The real sample is:
///   "Video over mezelf, Sanne de Boer, Niet gedempt, video is ingeschakeld, ..."
/// The first field names the tile ("Video over mezelf" / "Video over <naam>"), then the
/// person's name, then status phrases. Only the name is kept.
public enum TeamsParticipants {
    /// Field prefixes that mark a tile label (lowercased), in the app's languages.
    private static let tilePrefixes = [
        "video over mezelf", "video van mezelf", "video about myself",
        "video over ", "video van ", "video about ", "video of ",
    ]

    /// Status/role fields that are never a person's name (lowercased).
    private static let statusPhrases: Set<String> = [
        "niet gedempt", "gedempt", "muted", "unmuted",
        "video is ingeschakeld", "video is uitgeschakeld", "video is on", "video is off",
        "frame vullen", "fill frame", "heeft contextmenu", "has context menu",
        "heeft controle over productiehulpprogramma's", "opsteken", "hand raised",
    ]

    /// The names on the tiles, deduplicated, order preserved.
    public static func names(fromTileLabels labels: [String]) -> [String] {
        var seen = Set<String>()
        return labels.compactMap(name(fromTileLabel:)).filter { seen.insert($0.lowercased()).inserted }
    }

    /// The user's own name, read from the "Video over mezelf" tile.
    public static func selfName(fromTileLabels labels: [String]) -> String? {
        for label in labels {
            let first = label.components(separatedBy: ", ").first?.lowercased() ?? ""
            let selfMarkers = ["video over mezelf", "video van mezelf", "video about myself"]
            if selfMarkers.contains(where: first.hasPrefix) { return name(fromTileLabel: label) }
        }
        return nil
    }

    /// Whether the user is muted in Teams, read from the mute field of the "Video over mezelf" tile.
    /// True: muted. False: not muted. Nil: no self tile, or the tile has no mute field.
    /// Fields are compared whole, so "Niet gedempt" never counts as "Gedempt".
    public static func selfMuteState(fromTileLabels labels: [String]) -> Bool? {
        let selfMarkers = ["video over mezelf", "video van mezelf", "video about myself"]
        for label in labels {
            let fields = label.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            guard let first = fields.first, selfMarkers.contains(where: first.hasPrefix) else { continue }
            for field in fields {
                if field == "gedempt" || field == "muted" { return true }
                if field == "niet gedempt" || field == "unmuted" { return false }
            }
            return nil
        }
        return nil
    }

    /// The names of the other people in the call: every tile name except the user's own.
    public static func otherNames(fromTileLabels labels: [String]) -> [String] {
        let mine = selfName(fromTileLabels: labels)?.lowercased()
        return names(fromTileLabels: labels).filter { $0.lowercased() != mine }
    }

    /// The person's name on one tile label, or nil when the label is not a participant tile.
    static func name(fromTileLabel label: String) -> String? {
        let fields = label.components(separatedBy: ", ").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = fields.first?.lowercased(),
              tilePrefixes.contains(where: first.hasPrefix)
        else { return nil }
        // The self tile ("Video over mezelf") carries the name in the next field.
        // An "others" tile ("Video over <naam>") carries the name in that same first field.
        if let embedded = embeddedName(inFirstField: fields[0]) { return embedded }
        return fields.dropFirst().first { !isStatus($0) }
    }

    /// The name inside "Video over <naam>" style first fields, excluding the "mezelf" self tile.
    private static func embeddedName(inFirstField field: String) -> String? {
        let lower = field.lowercased()
        let selfMarkers = ["video over mezelf", "video van mezelf", "video about myself"]
        if selfMarkers.contains(where: lower.hasPrefix) { return nil }
        for prefix in ["Video over ", "Video van ", "Video about ", "Video of "] {
            if field.hasPrefix(prefix) {
                let name = String(field.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : name
            }
        }
        return nil
    }

    private static func isStatus(_ field: String) -> Bool {
        field.isEmpty || statusPhrases.contains(field.lowercased())
    }
}
