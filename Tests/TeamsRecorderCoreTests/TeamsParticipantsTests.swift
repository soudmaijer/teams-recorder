import Foundation
import Testing
@testable import TeamsRecorderCore

struct TeamsParticipantsTests {
    // The real self tile label captured from a live call.
    let selfTile = "Video over mezelf, Stephan Oudmaijer, Heeft controle over productiehulpprogramma's, Niet gedempt, video is ingeschakeld, Frame vullen, Heeft contextmenu"

    @Test func readsNameFromSelfTile() {
        #expect(TeamsParticipants.name(fromTileLabel: selfTile) == "Stephan Oudmaijer")
        #expect(TeamsParticipants.selfName(fromTileLabels: [selfTile]) == "Stephan Oudmaijer")
    }

    @Test func readsNameFromOthersTile() {
        let tile = "Video over Sanne de Boer, Gedempt, video is uitgeschakeld, Frame vullen"
        #expect(TeamsParticipants.name(fromTileLabel: tile) == "Sanne de Boer")
    }

    @Test func ignoresNonTileLabels() {
        #expect(TeamsParticipants.name(fromTileLabel: "/b47c7387-smallimage.png") == nil)
        #expect(TeamsParticipants.name(fromTileLabel: "Ongelabelde afbeelding") == nil)
    }

    @Test func othersExcludeSelfAndDeduplicate() {
        let labels = [
            selfTile,
            "Video over Sanne de Boer, Niet gedempt",
            "Video over Sanne de Boer, Niet gedempt",
            "Video over Youssef El Amrani, Gedempt",
        ]
        #expect(TeamsParticipants.otherNames(fromTileLabels: labels) == ["Sanne de Boer", "Youssef El Amrani"])
    }

    @Test func emptyWhenOnlySelf() {
        #expect(TeamsParticipants.otherNames(fromTileLabels: [selfTile]).isEmpty)
    }
}
