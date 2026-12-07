import Foundation

/// Configured in Settings: which models of each provider are offered for summaries, the default and the instructions.
public struct SummarySettings: Codable, Equatable {
    /// Per provider ID, the chat models you use from it.
    public var providerModels: [String: [String]] = [:]
    public var defaultChoice = EngineChoice(source: "openrouter", model: SummarySettings.remoteModelSuggestions[0])
    public var instructions = SummaryPrompt.defaultInstructions

    /// Chat models on OpenRouter, offered as suggestions; any other model ID can be added.
    public static let remoteModelSuggestions = ["anthropic/claude-sonnet-5.5", "anthropic/claude-haiku-5.5", "anthropic/claude-opus-5.5"]

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SummarySettings()
        providerModels = try container.decodeIfPresent([String: [String]].self, forKey: .providerModels) ?? defaults.providerModels
        defaultChoice = try container.decodeIfPresent(EngineChoice.self, forKey: .defaultChoice) ?? defaults.defaultChoice
        instructions = try container.decodeIfPresent(String.self, forKey: .instructions).map { SummaryPrompt.resolved($0) } ?? defaults.instructions
    }
}

public struct Summary: Codable, Equatable {
    public var markdown: String
    public var engine: String
    public var createdAt: Date

    public init(markdown: String, engine: String, createdAt: Date) {
        self.markdown = markdown
        self.engine = engine
        self.createdAt = createdAt
    }
}

public struct ChatMessage: Codable, Equatable {
    public var role: String
    public var content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public enum SummaryPrompt {
    /// The default instructions in the language of the app.
    public static var defaultInstructions: String { defaultInstructions(for: AppLanguage.current) }

    public static func defaultInstructions(for language: String) -> String {
        language == AppLanguage.english ? englishInstructions : dutchInstructions
    }

    /// The instructions to use for stored ones: unedited defaults (in either language) follow the language of the app,
    /// instructions that you edited stay as they are.
    public static func resolved(_ stored: String, for language: String = AppLanguage.current) -> String {
        [dutchInstructions, englishInstructions].contains(stored) ? defaultInstructions(for: language) : stored
    }

    static let dutchInstructions = """
        Je vat een opgenomen Teams-meeting samen voor iemand die erbij was en later terugkijkt.
        Schrijf in de taal van het transcript. Gebruik Markdown met precies deze koppen:

        ## Samenvatting
        Drie tot zes zinnen: waar ging het over en wat is de uitkomst.

        ## Besluiten
        Een lijst van genomen besluiten. Schrijf "Geen" als er geen zijn.

        ## Actiepunten
        Een lijst in de vorm "**Wie**: wat (deadline als die genoemd is)". Schrijf "Geen" als er geen zijn.

        ## Open vragen
        Vragen die onbeantwoord bleven. Laat deze kop weg als er geen zijn.

        Regels:
        - "Ik" in het transcript is de persoon die de meeting opnam. "Anderen" zijn de overige deelnemers.
        - Gebruik namen van deelnemers alleen als ze uit het transcript blijken. Verzin niets.
        - Het transcript komt van spraakherkenning en kan fouten bevatten. Corrigeer duidelijke fouten stilzwijgend.
        """

    static let englishInstructions = """
        You summarize a recorded Teams meeting for someone who attended and looks back at it later.
        Write in the language of the transcript. Use Markdown with exactly these headings:

        ## Summary
        Three to six sentences: what the meeting was about and what the outcome is.

        ## Decisions
        A list of decisions made. Write "None" if there are none.

        ## Action items
        A list in the form "**Who**: what (deadline if mentioned)". Write "None" if there are none.

        ## Open questions
        Questions that stayed unanswered. Leave this heading out if there are none.

        Rules:
        - "Me" in the transcript is the person who recorded the meeting. "Others" are the other participants.
        - Only use names of participants when they appear in the transcript. Do not make anything up.
        - The transcript comes from speech recognition and can contain errors. Silently correct obvious errors.
        """

    /// The chat messages for summarizing one meeting in one request: instructions, then the meeting details and transcript.
    public static func messages(instructions: String, metadata: RecordingMetadata, transcript: String, names: SpeakerNames = SpeakerNames()) -> [ChatMessage] {
        let user = details(metadata, names: names) + "\n\n" + String(localized: "Transcript:") + "\n\n" + transcript
        return [ChatMessage(role: "system", content: instructions), ChatMessage(role: "user", content: user)]
    }

    /// For a long meeting: notes on one part, to be combined later by `combineMessages`.
    public static func partMessages(metadata: RecordingMetadata, part: String, number: Int, of count: Int, names: SpeakerNames = SpeakerNames()) -> [ChatMessage] {
        let system = String(localized: """
            Je krijgt deel \(number) van \(count) van het transcript van een meeting. Schrijf beknopte notities over dit deel: \
            wat er besproken is, besluiten, actiepunten met eigenaar en deadline, en open vragen. Noem tijdstempels bij belangrijke punten. \
            Schrijf in de taal van het transcript. Verzin niets.
            """)
        let user = details(metadata, names: names) + "\n\n" + String(localized: "Transcript, deel \(number) van \(count):") + "\n\n" + part
        return [ChatMessage(role: "system", content: system), ChatMessage(role: "user", content: user)]
    }

    /// The final summary from the notes on all parts, with the configured instructions.
    public static func combineMessages(instructions: String, metadata: RecordingMetadata, notes: [String], names: SpeakerNames = SpeakerNames()) -> [ChatMessage] {
        let numbered = notes.enumerated().map { index, note in
            String(localized: "Notities deel \(index + 1) van \(notes.count):") + "\n\n" + note
        }
        let user = details(metadata, names: names) + "\n\n"
            + String(localized: "De meeting was te lang om in één keer te lezen. Hieronder staan notities over elk deel, op volgorde. Gebruik ze als transcript.")
            + "\n\n" + numbered.joined(separator: "\n\n---\n\n")
        return [ChatMessage(role: "system", content: instructions), ChatMessage(role: "user", content: user)]
    }

    static func details(_ metadata: RecordingMetadata, names: SpeakerNames = SpeakerNames()) -> String {
        var details = [String(localized: "Onderwerp: \(metadata.displayTitle)")]
        details.append(String(localized: "Datum: \(ISO8601DateFormatter().string(from: metadata.startedAt))"))
        details.append(metadata.isAdHoc ? String(localized: "Soort: ad-hoc call") : String(localized: "Soort: geplande meeting"))
        if !metadata.participants.isEmpty {
            details.append(String(localized: "Genodigden: \(metadata.participants.map(\.name).joined(separator: ", "))"))
        }
        // The transcript uses these names instead of "Ik" and "Anderen".
        if let me = names.me, !me.isEmpty { details.append(String(localized: "Opgenomen door (\"Ik\"): \(me)")) }
        if let others = names.others, !others.isEmpty { details.append(String(localized: "Andere spreker (\"Anderen\"): \(others)")) }
        return details.joined(separator: "\n")
    }
}

public enum ChatCompletionParser {
    public struct Failure: LocalizedError {
        public let message: String
        public init(message: String) { self.message = message }
        public var errorDescription: String? { message }
    }

    /// The text of the first choice of an OpenAI-compatible chat completion.
    /// Reasoning models sometimes wrap their thinking in <think> tags; that part is removed.
    public static func content(from data: Data) throws -> String {
        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String? }
                let message: Message
            }
            let choices: [Choice]
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let content = response.choices.first?.message.content, !content.isEmpty else {
            throw Failure(message: String(localized: "Het model gaf een leeg antwoord."))
        }
        return stripThinking(content).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func stripThinking(_ text: String) -> String {
        guard let end = text.range(of: "</think>") else { return text }
        return String(text[end.upperBound...])
    }
}
