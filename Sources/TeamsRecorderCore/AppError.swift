import Foundation

/// Where in the app an error happened. The raw value is stored in the error log.
public enum ErrorArea: String, Codable, CaseIterable, Sendable {
    case recording, transcription, summary, calendar, update, general

    public var label: String {
        switch self {
        case .recording: String(localized: "Opname")
        case .transcription: String(localized: "Transcriptie")
        case .summary: String(localized: "Samenvatting")
        case .calendar: String(localized: "Agenda")
        case .update: String(localized: "Update")
        case .general: String(localized: "Algemeen")
        }
    }
}

/// An error as the user sees it: a short title, an optional fix, and a redacted technical detail.
public struct AppError: Error, Equatable, Codable, Sendable {
    public let area: ErrorArea
    public let title: String
    public let fix: String?
    /// Technical detail, already redacted: safe to show, copy and store.
    public let detail: String

    public init(area: ErrorArea, title: String, fix: String? = nil, detail: String = "") {
        self.area = area
        self.title = title
        self.fix = fix
        self.detail = Redaction.redact(detail)
    }

    /// The text for "Kopiëren": title, fix and detail.
    public var copyText: String {
        [title, fix, detail.isEmpty ? nil : detail].compactMap { $0 }.joined(separator: "\n")
    }

    /// Maps a technical failure to a clear title with a fix. Unknown errors get a generic title plus the detail.
    public static func from(_ error: Error, area: ErrorArea) -> AppError {
        if let error = error as? AppError { return error }
        if let failure = error as? ExternalToolFailure { return from(failure, area: area) }
        if let missing = error as? ModelMissing {
            return AppError(area: area, title: String(localized: "Model \(missing.name) ontbreekt"),
                            fix: String(localized: "Download het in Instellingen."), detail: "model missing: \(missing.name)")
        }
        if let request = error as? ChatRequestError { return from(request, area: area) }
        if let url = error as? URLError { return from(url, area: area) }
        let message = (error as? UserMessage)?.userMessage
        return AppError(area: area, title: message ?? genericTitle(for: area), detail: technicalDetail(of: error))
    }

    private static func from(_ failure: ExternalToolFailure, area: ErrorArea) -> AppError {
        let package = failure.brewPackage
        switch failure.kind {
        case .missing:
            return AppError(area: area, title: String(localized: "\(failure.tool) ontbreekt"),
                            fix: String(localized: "Voer uit: brew install \(package)"), detail: "\(failure.tool): not found")
        case .failed(let message):
            if message.contains("Library not loaded") {
                return AppError(area: area, title: String(localized: "\(package) start niet na een Homebrew-update"),
                                fix: String(localized: "Voer uit: brew upgrade \(package)"), detail: "\(failure.tool): \(message)")
            }
            return AppError(area: area, title: failure.userMessage ?? String(localized: "\(failure.tool) is mislukt"),
                            detail: "\(failure.tool): \(message)")
        }
    }

    private static func from(_ error: ChatRequestError, area: ErrorArea) -> AppError {
        // Only the kind of failure is kept: response bodies never reach the log.
        let detail: String
        let fix: String?
        let title: String
        switch error {
        case .contextTooLong:
            (title, fix, detail) = (String(localized: "Het transcript is te lang voor dit model"),
                                    String(localized: "Kies een model met een groter contextvenster."), "context too long")
        case .unauthorized:
            (title, fix, detail) = (String(localized: "De API-sleutel is geweigerd"),
                                    String(localized: "Controleer de sleutel in Instellingen › Providers."), "HTTP 401/403")
        case .rateLimited:
            (title, fix, detail) = (String(localized: "De provider krijgt te veel verzoeken"),
                                    String(localized: "Probeer het over een paar minuten opnieuw."), "HTTP 429")
        case .modelNotFound:
            (title, fix, detail) = (String(localized: "De provider kent dit model niet"),
                                    String(localized: "Controleer de model-ID."), "HTTP 404")
        case .serverError:
            (title, fix, detail) = (String(localized: "De provider heeft een storing"),
                                    String(localized: "Probeer het later opnieuw."), "HTTP 5xx")
        case .failed(let status):
            (title, fix, detail) = (genericTitle(for: area), nil, "HTTP \(status)")
        }
        return AppError(area: area, title: title, fix: fix, detail: detail)
    }

    private static func from(_ error: URLError, area: ErrorArea) -> AppError {
        let detail = "URLError \(error.code.rawValue)"
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return AppError(area: area, title: String(localized: "Geen internetverbinding"),
                            fix: String(localized: "Controleer je netwerk en probeer het opnieuw."), detail: detail)
        case .timedOut:
            return AppError(area: area, title: String(localized: "De server reageerde niet op tijd"),
                            fix: String(localized: "Probeer het later opnieuw."), detail: detail)
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            return AppError(area: area, title: String(localized: "Kan de server niet bereiken"),
                            fix: String(localized: "Controleer het adres in Instellingen › Providers en je netwerk."), detail: detail)
        default:
            return AppError(area: area, title: genericTitle(for: area), detail: detail)
        }
    }

    static func genericTitle(for area: ErrorArea) -> String {
        switch area {
        case .recording: String(localized: "Opnemen is mislukt")
        case .transcription: String(localized: "Transcriberen is mislukt")
        case .summary: String(localized: "Samenvatten is mislukt")
        case .calendar: String(localized: "De agenda lezen is mislukt")
        case .update: String(localized: "Bijwerken is mislukt")
        case .general: String(localized: "Er ging iets mis")
        }
    }

    private static func technicalDetail(of error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code): \(error.localizedDescription)"
    }
}

/// An error whose description is already a clear sentence for the user.
public protocol UserMessage {
    var userMessage: String? { get }
}

/// A local model that is not downloaded.
public struct ModelMissing: LocalizedError, Equatable {
    public let name: String
    public init(name: String) { self.name = name }
    public var errorDescription: String? { String(localized: "Model \(name) is niet gedownload. Download het in Instellingen.") }
}

/// A command line tool (whisper-cli, ffmpeg, llama-server) that is missing or failed.
public struct ExternalToolFailure: LocalizedError, UserMessage {
    public enum Kind: Equatable { case missing, failed(String) }

    public let tool: String
    public let kind: Kind
    /// The Homebrew package, from the Cellar path of the tool when it is known.
    public let brewPackage: String
    /// A sentence for the user, when the app wrote the message itself.
    public let userMessage: String?

    public init(tool: String, kind: Kind, brewPackage: String, executablePath: String? = nil, userMessage: String? = nil) {
        self.tool = tool
        self.kind = kind
        self.brewPackage = executablePath.flatMap(Self.cellarPackage(in:)) ?? brewPackage
        self.userMessage = userMessage
    }

    /// `/opt/homebrew/Cellar/whisper.cpp/1.9.6/bin/whisper-cli` gives `whisper.cpp`.
    public static func cellarPackage(in path: String) -> String? {
        let parts = path.split(separator: "/")
        guard let index = parts.firstIndex(of: "Cellar"), index + 1 < parts.count else { return nil }
        return String(parts[index + 1])
    }

    public var errorDescription: String? {
        switch kind {
        case .missing: "\(tool): " + String(localized: "niet gevonden. Installeer het met: brew install \(brewPackage)")
        case .failed(let message): userMessage ?? "\(tool): \(message)"
        }
    }
}
