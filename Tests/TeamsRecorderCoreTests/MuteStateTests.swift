import Testing
@testable import TeamsRecorderCore

struct MuteStateTests {
    @Test func mutedSelfTileIsMuted() {
        let tile = "Video over mezelf, Sanne de Boer, Gedempt, video is ingeschakeld, Frame vullen"
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: [tile]) == true)
    }

    @Test func nietGedemptIsNotMuted() {
        let tile = "Video over mezelf, Sanne de Boer, Niet gedempt, video is ingeschakeld, Frame vullen"
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: [tile]) == false)
    }

    @Test func readsEnglishLabels() {
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: ["Video about myself, Sanne de Boer, Muted, Video is on"]) == true)
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: ["Video about myself, Sanne de Boer, Unmuted, Video is on"]) == false)
    }

    @Test func othersTileDoesNotCount() {
        let others = "Video over Mark Jansen, Gedempt, video is uitgeschakeld"
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: [others]) == nil)
        let mine = "Video over mezelf, Sanne de Boer, Niet gedempt, video is ingeschakeld"
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: [others, mine]) == false)
    }

    @Test func noSelfTileIsUnknown() {
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: []) == nil)
    }

    @Test func selfTileWithoutMuteFieldIsUnknown() {
        #expect(TeamsParticipants.selfMuteState(fromTileLabels: ["Video over mezelf, Sanne de Boer, video is ingeschakeld"]) == nil)
    }

    @Test func silencerZeroesWhenMuted() {
        var samples: [Float] = [0.5, -0.3, 0.9]
        samples.withUnsafeMutableBufferPointer { MuteSilencer.apply(muted: true, to: $0) }
        #expect(samples == [0, 0, 0])
    }

    @Test func silencerKeepsSamplesWhenNotMuted() {
        var samples: [Float] = [0.5, -0.3, 0.9]
        samples.withUnsafeMutableBufferPointer { MuteSilencer.apply(muted: false, to: $0) }
        #expect(samples == [0.5, -0.3, 0.9])
    }
}
