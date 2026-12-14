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
    /// The language code the summary was written in, for example "nl". Nil for summaries of older versions.
    public var language: String?
    /// What you asked the summary to focus on; filled in again when you redo it.
    public var focus: String?

    public init(markdown: String, engine: String, createdAt: Date, language: String? = nil, focus: String? = nil) {
        self.markdown = markdown
        self.engine = engine
        self.createdAt = createdAt
        self.language = language
        self.focus = focus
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
    /// The default instructions. Always English, whatever the language of the app or the summary: models follow
    /// English instructions most closely. The summary language is set by a separate sentence.
    public static var defaultInstructions: String { englishInstructions }

    /// Unedited earlier defaults (Dutch or English) become the current default; instructions you edited stay as they are.
    public static func resolved(_ stored: String) -> String {
        [dutchInstructions, englishInstructionsBeforeRuleBullets, englishInstructionsWithExactHeadings, englishInstructionsBeforeLabels, previousDutchInstructions, olderEnglishInstructions]
            .contains(stored) ? englishInstructions : stored
    }

    static let dutchInstructions = """
        Je vat een opgenomen Teams-meeting samen voor iemand die erbij was en later terugkijkt, \
        of voor iemand die er niet bij was en moet weten wat er gezegd is.
        Schrijf in de taal van het transcript. Gebruik Markdown met precies deze koppen:

        ## Samenvatting
        Drie tot zes zinnen: waar ging het over en wat is de uitkomst.

        ## Besproken onderwerpen
        Per onderwerp een kop "### Onderwerp (mm:ss)" met het tijdstip waarop het begon, en daaronder bullets: \
        wat er gezegd is, standpunten en argumenten, wie wat vond, bedragen, data en andere concrete details. \
        Volg de volgorde van de meeting. Reken op ongeveer één onderwerp per vijf tot tien minuten meeting: \
        een lange meeting krijgt een uitgebreide samenvatting.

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
        You summarize a recorded Teams meeting for someone who attended and looks back at it later, \
        or for someone who missed it and needs to know what was said.
        Write in the language of the transcript. Use Markdown with these sections, in this order. Write each heading in the language of the summary:

        ## Summary
        Three to six sentences: what it was about and what the outcome is.

        ## Topics discussed
        For each topic a heading "### Topic (mm:ss)" with the time it started, and below it bullets: \
        what was said, positions and arguments, who thought what, amounts, dates and other concrete details. \
        Follow the order of the meeting. Expect about one topic per five to ten minutes of meeting: \
        a long meeting gets an extensive summary.

        ## Decisions
        A list of decisions made. Write "None" if there are none.

        ## Action items
        A list in the form "**Who**: what (deadline if one was mentioned)". Write "None" if there are none.

        ## Open questions
        Questions that stayed unanswered. Leave this heading out if there are none.

        Rules:
        - "Me" (or "Ik") in the transcript is the person who recorded the meeting. "Others" (or "Anderen") are the other participants.
        - Do not make anything up. Only write what was said.
        - Do not expand abbreviations or explain terms you do not know. Write them as they were said.
        - Do not guess names. Only use a name when you are sure it is right; otherwise leave it out.
        - The transcript comes from speech recognition and can contain errors. Silently correct obvious errors.
        """

    static let englishInstructionsBeforeRuleBullets = """
        You summarize a recorded Teams meeting for someone who attended and looks back at it later, \
        or for someone who missed it and needs to know what was said.
        Write in the language of the transcript. Use Markdown with these sections, in this order. Write each heading in the language of the summary:

        ## Summary
        Three to six sentences: what it was about and what the outcome is.

        ## Topics discussed
        For each topic a heading "### Topic (mm:ss)" with the time it started, and below it bullets: \
        what was said, positions and arguments, who thought what, amounts, dates and other concrete details. \
        Follow the order of the meeting. Expect about one topic per five to ten minutes of meeting: \
        a long meeting gets an extensive summary.

        ## Decisions
        A list of decisions made. Write "None" if there are none.

        ## Action items
        A list in the form "**Who**: what (deadline if one was mentioned)". Write "None" if there are none.

        ## Open questions
        Questions that stayed unanswered. Leave this heading out if there are none.

        Rules:
        - "Me" (or "Ik") in the transcript is the person who recorded the meeting. "Others" (or "Anderen") are the other participants.
        - Only use names of participants when they appear in the transcript. Do not make anything up.
        - The transcript comes from speech recognition and can contain errors. Silently correct obvious errors.
        """

    static let englishInstructionsWithExactHeadings = """
        You summarize a recorded Teams meeting for someone who attended and looks back at it later, \
        or for someone who missed it and needs to know what was said.
        Write in the language of the transcript. Use Markdown with exactly these headings:

        ## Summary
        Three to six sentences: what it was about and what the outcome is.

        ## Topics discussed
        For each topic a heading "### Topic (mm:ss)" with the time it started, and below it bullets: \
        what was said, positions and arguments, who thought what, amounts, dates and other concrete details. \
        Follow the order of the meeting. Expect about one topic per five to ten minutes of meeting: \
        a long meeting gets an extensive summary.

        ## Decisions
        A list of decisions made. Write "None" if there are none.

        ## Action items
        A list in the form "**Who**: what (deadline if one was mentioned)". Write "None" if there are none.

        ## Open questions
        Questions that stayed unanswered. Leave this heading out if there are none.

        Rules:
        - "Me" (or "Ik") in the transcript is the person who recorded the meeting. "Others" (or "Anderen") are the other participants.
        - Only use names of participants when they appear in the transcript. Do not make anything up.
        - The transcript comes from speech recognition and can contain errors. Silently correct obvious errors.
        """

    // Earlier defaults: unedited instructions with one of these texts follow the current default.
    static let englishInstructionsBeforeLabels = """
        You summarize a recorded Teams meeting for someone who attended and looks back at it later, \
        or for someone who missed it and needs to know what was said.
        Write in the language of the transcript. Use Markdown with exactly these headings:

        ## Summary
        Three to six sentences: what it was about and what the outcome is.

        ## Topics discussed
        For each topic a heading "### Topic (mm:ss)" with the time it started, and below it bullets: \
        what was said, positions and arguments, who thought what, amounts, dates and other concrete details. \
        Follow the order of the meeting. Expect about one topic per five to ten minutes of meeting: \
        a long meeting gets an extensive summary.

        ## Decisions
        A list of decisions made. Write "None" if there are none.

        ## Action items
        A list in the form "**Who**: what (deadline if one was mentioned)". Write "None" if there are none.

        ## Open questions
        Questions that stayed unanswered. Leave this heading out if there are none.

        Rules:
        - "Me" in the transcript is the person who recorded the meeting. "Others" are the other participants.
        - Only use names of participants when they appear in the transcript. Do not make anything up.
        - The transcript comes from speech recognition and can contain errors. Silently correct obvious errors.
        """

    // Defaults before "Besproken onderwerpen": unedited instructions with this text follow the current default.
    static let previousDutchInstructions = """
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

    static let olderEnglishInstructions = """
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
        let user = details(metadata, names: names) + "\n\nTranscript:\n\n" + transcript
        return [ChatMessage(role: "system", content: instructions), ChatMessage(role: "user", content: user)]
    }

    /// For a long meeting: notes on one part, to be combined later by `combineMessages`.
    /// `language` is the language of the final summary: notes in that language keep its topic titles from mixing.
    /// `context` carries the focus and the people found in earlier parts.
    public static func partMessages(metadata: RecordingMetadata, part: String, number: Int, of count: Int, language: String,
                                    names: SpeakerNames = SpeakerNames(), context: PartContext = PartContext()) -> [ChatMessage] {
        let system = """
            You get part \(number) of \(count) of the transcript of a meeting. Write extensive notes on this part, \
            per topic with the time it started: what was said, positions and arguments, who thought what, \
            amounts, dates and other details, decisions, action items with owner and deadline, and open questions. \
            Leave out nothing important: these notes are the only source later on. Do not make anything up.
            """ + "\n\nWrite the notes, topic titles included, in \(SummaryLanguage.name(of: language))."
            + "\n\n" + peopleRule
            + "\n\n" + SummaryLanguage.onlyWhatWasSaid
        var user = details(metadata, names: names)
        if !context.people.isEmpty {
            user += "\n\n" + "People found in the earlier parts (use the same names and roles):" + "\n"
                + context.people.map { "- " + $0 }.joined(separator: "\n")
        }
        user += "\n\n" + "Transcript, part \(number) of \(count):" + "\n\n" + part
        return [ChatMessage(role: "system", content: SummaryFocus.instructions(system, focus: context.focus)), ChatMessage(role: "user", content: user)]
    }

    /// Every part starts its notes with the people in it, so the next part keeps their names and roles.
    static let peopleRule = """
        Start the notes with the heading "\(PartContext.peopleHeading)" (exactly so, in English) and below it one line per person \
        who speaks or is discussed in this part: "- Name: role and what this part says about them". \
        Only names that are said in the transcript or listed in the meeting details. Leave the list empty if there are none.
        """

    /// The final summary from the notes on all parts, with the configured instructions.
    public static func combineMessages(instructions: String, metadata: RecordingMetadata, notes: [String], language: String,
                                       names: SpeakerNames = SpeakerNames()) -> [ChatMessage] {
        let numbered = notes.enumerated().map { index, note in
            "Notes on part \(index + 1) of \(notes.count):" + "\n\n" + note
        }
        let user = details(metadata, names: names) + "\n\n"
            + "The meeting was read in parts. Below are notes on each part, in order. Use them as the transcript and carry their details over into the topics discussed."
            + "\n\n" + numbered.joined(separator: "\n\n---\n\n")
            + "\n\n" + SummaryLanguage.sentence(for: language)
        return [ChatMessage(role: "system", content: instructions), ChatMessage(role: "user", content: user)]
    }

    /// The meeting details for a prompt, in English like the rest of the prompt.
    static func details(_ metadata: RecordingMetadata, names: SpeakerNames = SpeakerNames()) -> String {
        var details = ["Subject: \(metadata.displayTitle)"]
        details.append("Date: \(ISO8601DateFormatter().string(from: metadata.startedAt))")
        if let duration = metadata.duration {
            details.append("Duration: \(Int((duration / 60).rounded())) minutes")
        }
        details.append(metadata.isAdHoc ? "Type: ad-hoc call" : "Type: scheduled meeting")
        if !metadata.participants.isEmpty {
            details.append("Invitees: \(metadata.participants.map(InviteeGroups.promptName).joined(separator: ", "))")
        }
        // The transcript uses these names instead of "Ik"/"Me" and "Anderen"/"Others".
        if let me = names.me, !me.isEmpty { details.append("Recorded by (\"Me\"): \(me)") }
        if let others = names.others, !others.isEmpty { details.append("Other speaker (\"Others\"): \(others)") }
        // The agenda helps to know what the meeting was for; what was said comes from the transcript only.
        if let invitation = metadata.invitationText {
            details.append("Description from the invitation (context, not what was said):\n" + InvitationText.forPrompt(invitation))
        }
        return details.joined(separator: "\n")
    }
}

public enum ChatCompletionParser {
    public struct Failure: LocalizedError, UserMessage {
        public let message: String
        public init(message: String) { self.message = message }
        public var errorDescription: String? { message }
        public var userMessage: String? { message }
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
