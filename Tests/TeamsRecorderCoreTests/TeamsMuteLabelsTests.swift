import Testing
@testable import TeamsRecorderCore

struct TeamsMuteLabelsTests {
    /// Per language: a button label while muted, one while not muted, and own tiles.
    struct Sample: Sendable {
        let language: String
        let buttonMuted: String
        let buttonNotMuted: String
        let tileMuted: String
        let tileNotMuted: String
    }

    static let samples = [
        Sample(language: "nl", buttonMuted: "Microfoon is uit, Ctrl+Shift+M, dempen opheffen", buttonNotMuted: "Microfoon dempen",
               tileMuted: "Video over mezelf, Sanne de Boer, 3, gedempt, video is ingeschakeld",
               tileNotMuted: "Video over mezelf, Sanne de Boer, 3, niet gedempt, video is ingeschakeld"),
        Sample(language: "en", buttonMuted: "Unmute mic", buttonNotMuted: "Mute mic",
               tileMuted: "Video about myself, Sanne de Boer, 3, muted, Video is on",
               tileNotMuted: "Video about myself, Sanne de Boer, 3, unmuted, Video is on"),
        Sample(language: "de", buttonMuted: "Stummschaltung aufheben", buttonNotMuted: "Mikrofon stummschalten",
               tileMuted: "Video über mich, Sanne de Boer, 3, stummgeschaltet, Video ist an",
               tileNotMuted: "Video über mich, Sanne de Boer, 3, nicht stummgeschaltet, Video ist an"),
        Sample(language: "fr", buttonMuted: "Réactiver le micro", buttonNotMuted: "Désactiver le micro",
               tileMuted: "Vidéo de moi-même, Sanne de Boer, 3, muet, vidéo activée",
               tileNotMuted: "Vidéo de moi-même, Sanne de Boer, 3, non muet, vidéo activée"),
        Sample(language: "es", buttonMuted: "Activar sonido del micrófono", buttonNotMuted: "Silenciar micrófono",
               tileMuted: "Vídeo sobre mí, Sanne de Boer, 3, silenciado, vídeo activado",
               tileNotMuted: "Vídeo sobre mí, Sanne de Boer, 3, no silenciado, vídeo activado"),
    ]

    @Test(arguments: samples) func buttonMutedMeansMuted(sample: Sample) {
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: sample.buttonMuted) == true)
    }

    @Test(arguments: samples) func buttonNotMutedMeansNotMuted(sample: Sample) {
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: sample.buttonNotMuted) == false)
    }

    @Test(arguments: samples) func tileMutedMeansMuted(sample: Sample) {
        #expect(TeamsMuteLabels.selfMuteState(fromTileLabels: [sample.tileMuted]) == true)
    }

    @Test(arguments: samples) func tileNotMutedNeverCountsAsMuted(sample: Sample) {
        #expect(TeamsMuteLabels.selfMuteState(fromTileLabels: [sample.tileNotMuted]) == false)
    }

    @Test(arguments: samples) func selfNameIsReadInEveryLanguage(sample: Sample) {
        #expect(TeamsParticipants.selfName(fromTileLabels: [sample.tileMuted]) == "Sanne de Boer")
    }

    @Test func unmuteActionIsCheckedBeforeMuteAction() {
        // "dempen opheffen" contains "dempen"; "unmute mic" contains "mute mic".
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "Microfoon dempen opheffen") == true)
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "Unmute mic, mute mic") == true)
    }

    @Test func frenchMuteActionIsNotTheUnmuteAction() {
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "Désactiver le micro") == false)
    }

    @Test func buttonMatchingIsCaseInsensitive() {
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "MICROFOON DEMPEN OPHEFFEN") == true)
    }

    @Test func unknownLanguageButtonIsNil() {
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "マイクをミュート") == nil)
        #expect(TeamsMuteLabels.muteState(fromButtonLabel: "") == nil)
    }

    @Test func unknownLanguageTileIsNil() {
        #expect(TeamsMuteLabels.selfMuteState(fromTileLabels: ["自分のビデオ, Sanne de Boer, ミュート"]) == nil)
    }

    @Test func buttonWinsOverTile() {
        let tile = "Video over mezelf, Sanne de Boer, niet gedempt"
        let state = TeamsMuteState.resolve(buttonLabel: "Microfoon dempen opheffen") { [tile] }
        #expect(state == .muted)
    }

    @Test func tileIsTheFallbackWhenTheButtonIsUnrecognised() {
        let tile = "Video over mezelf, Sanne de Boer, gedempt"
        #expect(TeamsMuteState.resolve(buttonLabel: "マイク") { [tile] } == .muted)
        #expect(TeamsMuteState.resolve(buttonLabel: nil) { [tile] } == .muted)
    }

    @Test func unrecognisedButtonWithoutTileIsUnrecognisedLabel() {
        #expect(TeamsMuteState.resolve(buttonLabel: "マイク") { [] } == .unrecognisedLabel)
        #expect(TeamsMuteState.resolve(buttonLabel: "") { [] } == .unrecognisedLabel)
    }

    @Test func noButtonAndNoTileIsUnknown() {
        #expect(TeamsMuteState.resolve(buttonLabel: nil) { [] } == .unknown)
    }

    @Test func tilesAreNotReadWhenTheButtonSettlesIt() {
        let state = TeamsMuteState.resolve(buttonLabel: "Mute mic") { Issue.record("tiles read"); return [] }
        #expect(state == .unmuted)
    }
}
