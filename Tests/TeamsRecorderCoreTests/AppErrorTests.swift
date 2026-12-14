import Foundation
import Testing
@testable import TeamsRecorderCore

struct AppErrorTests {
    @Test func dyldFailureOfWhisperSuggestsBrewUpgradeOfItsCellarPackage() {
        let failure = ExternalToolFailure(
            tool: "whisper-cli",
            kind: .failed("exit 6: dyld[123]: Library not loaded: @rpath/libwhisper.1.dylib"),
            brewPackage: "whisper-cpp",
            executablePath: "/opt/homebrew/Cellar/whisper.cpp/1.9.6/bin/whisper-cli")
        let error = AppError.from(failure, area: .transcription)
        #expect(error.title == "whisper.cpp start niet na een Homebrew-update")
        #expect(error.fix == "Voer uit: brew upgrade whisper.cpp")
        #expect(error.area == .transcription)
        #expect(error.detail.contains("Library not loaded"))
    }

    @Test func brewPackageFallsBackWithoutCellarPath() {
        let failure = ExternalToolFailure(tool: "ffmpeg", kind: .failed("dyld: Library not loaded"), brewPackage: "ffmpeg", executablePath: "/usr/local/bin/ffmpeg")
        #expect(AppError.from(failure, area: .transcription).fix == "Voer uit: brew upgrade ffmpeg")
    }

    @Test func missingToolSuggestsBrewInstall() {
        let error = AppError.from(ExternalToolFailure(tool: "ffmpeg", kind: .missing, brewPackage: "ffmpeg"), area: .transcription)
        #expect(error.title == "ffmpeg ontbreekt")
        #expect(error.fix == "Voer uit: brew install ffmpeg")
    }

    @Test func networkFailuresHaveClearTitles() {
        #expect(AppError.from(URLError(.notConnectedToInternet), area: .summary).title == "Geen internetverbinding")
        #expect(AppError.from(URLError(.timedOut), area: .summary).title == "De server reageerde niet op tijd")
        #expect(AppError.from(URLError(.cannotConnectToHost), area: .summary).title == "Kan de server niet bereiken")
    }

    @Test func httpFailuresMapToTitlesWithFixes() {
        #expect(AppError.from(ChatRequestError(status: 401, body: ""), area: .summary).title == "De API-sleutel is geweigerd")
        #expect(AppError.from(ChatRequestError(status: 403, body: ""), area: .transcription).title == "De API-sleutel is geweigerd")
        #expect(AppError.from(ChatRequestError(status: 429, body: ""), area: .summary).title == "De provider krijgt te veel verzoeken")
        let tooLong = AppError.from(ChatRequestError(status: 400, body: "prompt is too long"), area: .summary)
        #expect(tooLong.title == "Het transcript is te lang voor dit model")
        #expect(tooLong.fix != nil)
    }

    @Test func httpBodiesNeverReachTheDetail() {
        let body = "{\"error\":\"Sanne de Boer said the budget is secret\"}"
        for status in [400, 401, 418, 429, 503] {
            let error = AppError.from(ChatRequestError(status: status, body: body), area: .summary)
            #expect(!error.detail.contains("Sanne"))
            #expect(!error.copyText.contains("budget"))
        }
        #expect(AppError.from(ChatRequestError(status: 418, body: body), area: .summary).detail == "HTTP 418")
    }

    @Test func missingModelSaysToDownloadIt() {
        let error = AppError.from(ModelMissing(name: "ggml-large-v3-turbo"), area: .transcription)
        #expect(error.title == "Model ggml-large-v3-turbo ontbreekt")
        #expect(error.fix == "Download het in Instellingen.")
    }

    @Test func unknownErrorGetsGenericTitleAndRedactedDetail() {
        let unknown = NSError(domain: "Demo", code: 7, userInfo: [NSLocalizedDescriptionKey: "failed at /Users/sanne/Library/Application Support/TeamsRecorder/x.json"])
        let error = AppError.from(unknown, area: .summary)
        #expect(error.title == "Samenvatten is mislukt")
        #expect(error.fix == nil)
        #expect(error.detail.contains("Demo 7"))
        #expect(error.detail.contains("x.json"))
        #expect(!error.detail.contains("/Users"))
    }

    @Test func messagesWrittenForTheUserBecomeTheTitle() {
        let error = AppError.from(ChatCompletionParser.Failure(message: "Het model gaf een leeg antwoord."), area: .summary)
        #expect(error.title == "Het model gaf een leeg antwoord.")
    }
}

struct RedactionTests {
    @Test func homePathsBecomeTheFileName() {
        #expect(Redaction.redact("cannot open /Users/sanne/Library/Application Support/TeamsRecorder/Models/ggml-base.bin now") == "cannot open ggml-base.bin now")
        #expect(Redaction.redact("at ~/Recordings/2026-01-01/teams.aac") == "at teams.aac")
        #expect(Redaction.redact("/private/var/folders/ab/T/chunk-1.wav: bad") == "chunk-1.wav: bad")
    }

    @Test func toolPathsOutsideHomeStay() {
        #expect(Redaction.redact("/opt/homebrew/bin/whisper-cli") == "/opt/homebrew/bin/whisper-cli")
    }

    @Test func keysAndTokensAreMasked() {
        let text = Redaction.redact("key sk-or-v1-abcdef0123456789abcdef and Authorization: Bearer abc.def.ghi and token 0123456789abcdefABCDEF0123456789xyz")
        #expect(!text.contains("abcdef0123456789"))
        #expect(!text.contains("abc.def.ghi"))
        #expect(!text.contains("0123456789abcdefABCDEF"))
        #expect(text.contains("sk-•••"))
        #expect(text.contains("Bearer •••"))
    }

    @Test func appErrorRedactsItsDetail() {
        let error = AppError(area: .general, title: "Er ging iets mis", detail: "Bearer secret-token at /Users/sanne/notes.txt")
        #expect(error.detail == "Bearer ••• at notes.txt")
    }
}

struct ErrorLogStoreTests {
    private func demoError(_ number: Int) -> AppError {
        AppError(area: .transcription, title: "Fout \(number)", fix: "Probeer het opnieuw.", detail: "detail \(number)")
    }

    @Test func newestEntryComesFirst() {
        let store = ErrorLogStore(file: nil)
        store.record(demoError(1), at: Date(timeIntervalSince1970: 1))
        store.record(demoError(2), at: Date(timeIntervalSince1970: 2))
        #expect(store.entries.map(\.title) == ["Fout 2", "Fout 1"])
    }

    @Test func keepsTheNewest200() {
        let store = ErrorLogStore(file: nil)
        for number in 1...205 { store.record(demoError(number)) }
        #expect(store.entries.count == 200)
        #expect(store.entries.first?.title == "Fout 205")
        #expect(store.entries.last?.title == "Fout 6")
    }

    @Test func persistsAndClears() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("errors-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        ErrorLogStore(file: file).record(demoError(1))
        let reloaded = ErrorLogStore(file: file)
        #expect(reloaded.entries.map(\.title) == ["Fout 1"])
        #expect(reloaded.entries.first?.area == .transcription)
        reloaded.clear()
        #expect(ErrorLogStore(file: file).entries.isEmpty)
    }

    @Test func concurrentRecordsAreAllKept() async {
        let store = ErrorLogStore(file: nil)
        await withTaskGroup(of: Void.self) { group in
            for number in 1...50 { group.addTask { store.record(AppError(area: .general, title: "Fout \(number)")) } }
        }
        #expect(store.entries.count == 50)
    }
}
