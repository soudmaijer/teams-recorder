import Foundation

/// Configured in Settings: the endpoints, which models are offered, the default and the instructions.
/// Both endpoints speak the OpenAI-compatible chat completions API.
public struct SummarySettings: Codable, Equatable {
    public var localBaseURL = "http://localhost:11434/v1"
    public var localModels: [String] = []
    public var remoteBaseURL = "https://openrouter.ai/api/v1"
    public var remoteModels = SummarySettings.remoteModelSuggestions
    public var defaultChoice = EngineChoice(provider: .remote, model: SummarySettings.remoteModelSuggestions[0])
    public var instructions = SummaryPrompt.defaultInstructions

    /// Chat models on OpenRouter, offered as suggestions; any other model ID can be added.
    public static let remoteModelSuggestions = ["anthropic/claude-sonnet-5.5", "anthropic/claude-haiku-5.5", "anthropic/claude-opus-5.5"]

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SummarySettings()
        localBaseURL = try container.decodeIfPresent(String.self, forKey: .localBaseURL) ?? defaults.localBaseURL
        localModels = try container.decodeIfPresent([String].self, forKey: .localModels) ?? defaults.localModels
        remoteBaseURL = try container.decodeIfPresent(String.self, forKey: .remoteBaseURL) ?? defaults.remoteBaseURL
        remoteModels = try container.decodeIfPresent([String].self, forKey: .remoteModels) ?? defaults.remoteModels
        defaultChoice = try container.decodeIfPresent(EngineChoice.self, forKey: .defaultChoice) ?? defaults.defaultChoice
        instructions = try container.decodeIfPresent(String.self, forKey: .instructions) ?? defaults.instructions
    }

    /// `managedLocal` are the chat models the app runs itself; they come before the models of your own server.
    public func choices(managedLocal: [String] = []) -> [EngineChoiceGroup] {
        EngineChoices.grouped(local: managedLocal + localModels, remote: remoteModels)
    }

    public func baseURL(for choice: EngineChoice) -> String {
        choice.provider == .local ? localBaseURL : remoteBaseURL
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
    public static let defaultInstructions = """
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

    /// The chat messages for summarizing one meeting: instructions, then the meeting details and transcript.
    public static func messages(instructions: String, metadata: RecordingMetadata, transcript: Transcript) -> [ChatMessage] {
        var details = ["Onderwerp: \(metadata.displayTitle)"]
        details.append("Datum: \(ISO8601DateFormatter().string(from: metadata.startedAt))")
        details.append(metadata.isAdHoc ? "Soort: ad-hoc call" : "Soort: geplande meeting")
        if !metadata.participants.isEmpty {
            details.append("Genodigden: " + metadata.participants.map(\.name).joined(separator: ", "))
        }
        let user = details.joined(separator: "\n") + "\n\nTranscript:\n\n" + transcript.markdown
        return [ChatMessage(role: "system", content: instructions), ChatMessage(role: "user", content: user)]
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
            throw Failure(message: "Het model gaf een leeg antwoord.")
        }
        return stripThinking(content).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripThinking(_ text: String) -> String {
        guard let end = text.range(of: "</think>") else { return text }
        return String(text[end.upperBound...])
    }
}
