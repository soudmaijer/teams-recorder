import Foundation

/// What the recorder knows about the user's mute state in Teams.
public enum TeamsMuteState: Sendable, Equatable {
    case muted
    case unmuted
    /// No mute button and no own tile found (no call, or the window is not readable).
    case unknown
    /// The mute button was found, but its text is in a language this app does not know.
    case unrecognisedLabel

    /// Combines the mute button label with the own video tile as a fallback.
    /// `tileLabels` is only called when the button does not settle the state.
    public static func resolve(buttonLabel: String?, tileLabels: () -> [String]) -> TeamsMuteState {
        if let buttonLabel, let muted = TeamsMuteLabels.muteState(fromButtonLabel: buttonLabel) {
            return muted ? .muted : .unmuted
        }
        if let muted = TeamsMuteLabels.selfMuteState(fromTileLabels: tileLabels()) {
            return muted ? .muted : .unmuted
        }
        return buttonLabel == nil ? .unknown : .unrecognisedLabel
    }
}

/// The Teams mute texts of one UI language. All markers are lowercased.
///
/// The mute button (AXDOMIdentifier "microphone-button") describes the action it performs:
/// the unmute action means the user is muted now. The own video tile states the mute
/// state itself, as one comma-separated field.
public struct TeamsMuteLabels: Sendable {
    public let language: String
    /// Button texts of the unmute action: shown while muted.
    public let buttonUnmuteMarkers: [String]
    /// Button texts of the mute action: shown while not muted.
    public let buttonMuteMarkers: [String]
    /// Whole tile fields that mean muted.
    public let tileMuted: [String]
    /// Whole tile fields that mean not muted.
    public let tileUnmuted: [String]
    /// Start of the first tile field of the user's own tile.
    public let tileSelfMarkers: [String]

    /// nl and en are verified in a live call. de, fr and es are NOT verified in a live call:
    /// they follow the Microsoft Teams wording as far as it could be found (the German
    /// screen reader page names the button "Stummschalten") and are otherwise best guesses.
    public static let all: [TeamsMuteLabels] = [
        TeamsMuteLabels(
            language: "nl",
            buttonUnmuteMarkers: ["dempen opheffen"],
            buttonMuteMarkers: ["microfoon dempen"],
            tileMuted: ["gedempt"],
            tileUnmuted: ["niet gedempt"],
            tileSelfMarkers: ["video over mezelf", "video van mezelf"]
        ),
        TeamsMuteLabels(
            language: "en",
            buttonUnmuteMarkers: ["unmute mic", "unmute"],
            buttonMuteMarkers: ["mute mic", "mute"],
            tileMuted: ["muted"],
            tileUnmuted: ["unmuted"],
            tileSelfMarkers: ["video about myself", "video of myself"]
        ),
        TeamsMuteLabels(
            language: "de",
            buttonUnmuteMarkers: ["stummschaltung aufheben", "stummschaltung des mikrofons aufheben"],
            buttonMuteMarkers: ["mikrofon stummschalten", "stummschalten"],
            tileMuted: ["stummgeschaltet"],
            tileUnmuted: ["nicht stummgeschaltet"],
            tileSelfMarkers: ["video über mich", "video von mir"]
        ),
        TeamsMuteLabels(
            language: "fr",
            buttonUnmuteMarkers: ["réactiver le micro", "activer le micro", "réactiver le son"],
            buttonMuteMarkers: ["désactiver le micro", "couper le micro", "mettre le micro en sourdine"],
            tileMuted: ["muet", "en sourdine"],
            tileUnmuted: ["non muet", "pas en sourdine"],
            tileSelfMarkers: ["vidéo de moi-même", "vidéo à propos de moi"]
        ),
        TeamsMuteLabels(
            language: "es",
            buttonUnmuteMarkers: ["activar sonido", "reactivar sonido", "reactivar el sonido", "activar micrófono"],
            buttonMuteMarkers: ["silenciar micrófono", "silenciar"],
            tileMuted: ["silenciado"],
            tileUnmuted: ["no silenciado"],
            tileSelfMarkers: ["vídeo sobre mí", "vídeo de mí", "video sobre mí", "video de mí"]
        ),
    ]

    /// Every self-tile marker of every language.
    public static var allSelfMarkers: [String] { all.flatMap(\.tileSelfMarkers) }

    /// Every tile field that is a mute status, of every language.
    public static var allTileStatusFields: [String] { all.flatMap { $0.tileMuted + $0.tileUnmuted } }

    /// Whether the mute button label shows the unmute action (true: muted) or the mute action
    /// (false: not muted). Nil when no language matches.
    /// The unmute markers are checked first, in every language: "dempen opheffen" contains
    /// "dempen" and "unmute mic" contains "mute mic". Markers match at a word start, so the
    /// French "désactiver le micro" (mute) does not match "activer le micro" (unmute).
    public static func muteState(fromButtonLabel label: String) -> Bool? {
        let text = label.lowercased()
        if all.contains(where: { $0.buttonUnmuteMarkers.contains { containsPhrase(text, $0) } }) { return true }
        if all.contains(where: { $0.buttonMuteMarkers.contains { containsPhrase(text, $0) } }) { return false }
        return nil
    }

    /// Whether the user is muted, read from the mute field of the own video tile.
    /// True: muted. False: not muted. Nil: no self tile, or the tile has no mute field.
    /// Fields are compared whole, so "Niet gedempt" never counts as "Gedempt".
    public static func selfMuteState(fromTileLabels labels: [String]) -> Bool? {
        for label in labels {
            let fields = label.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            guard let first = fields.first, allSelfMarkers.contains(where: first.hasPrefix) else { continue }
            for field in fields {
                if all.contains(where: { $0.tileUnmuted.contains(field) }) { return false }
                if all.contains(where: { $0.tileMuted.contains(field) }) { return true }
            }
            return nil
        }
        return nil
    }

    /// Whether `phrase` occurs in `text` starting at a word boundary.
    private static func containsPhrase(_ text: String, _ phrase: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let found = text.range(of: phrase, range: searchRange) {
            let startsWord = found.lowerBound == text.startIndex || !text[text.index(before: found.lowerBound)].isLetter
            if startsWord { return true }
            searchRange = found.upperBound..<text.endIndex
        }
        return false
    }
}
