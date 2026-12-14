import Foundation
import Testing
@testable import TeamsRecorderCore

/// The translator mappings for disk, download and calendar failures.
struct AppErrorMappingTests {
    @Test func fullDiskHasAClearTitleAndFix() {
        let cocoa = CocoaError(.fileWriteOutOfSpace)
        let posix = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        for error in [AppError.from(cocoa, area: .recording), AppError.from(posix, area: .update)] {
            #expect(error.title == "De schijf is vol")
            #expect(error.fix == "Maak ruimte vrij en probeer het opnieuw.")
        }
    }

    @Test func missingWritePermissionHasAClearTitleAndFix() {
        let errors: [Error] = [CocoaError(.fileWriteNoPermission), CocoaError(.fileReadNoPermission),
                               NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))]
        for error in errors {
            let mapped = AppError.from(error, area: .recording)
            #expect(mapped.title == "Geen toegang tot de map of het bestand")
            #expect(mapped.fix == "Controleer de rechten van de map in Finder.")
        }
    }

    @Test func badServerResponseOfADownloadIsExplained() {
        let error = AppError.from(URLError(.badServerResponse), area: .transcription)
        #expect(error.title == "De server gaf een onverwacht antwoord")
        #expect(error.fix == "Probeer het later opnieuw.")
    }

    @Test func fallbackTitleReplacesOnlyTheGenericTitle() {
        let unknown = AppError.from(NSError(domain: "Test", code: 7), area: .update, fallbackTitle: "Bijwerken naar 1.0 mislukt")
        #expect(unknown.title == "Bijwerken naar 1.0 mislukt")
        #expect(unknown.detail.contains("Test 7"))
        let known = AppError.from(CocoaError(.fileWriteOutOfSpace), area: .update, fallbackTitle: "Bijwerken naar 1.0 mislukt")
        #expect(known.title == "De schijf is vol")
    }

    @Test func contextIsAddedToTheDetail() {
        let error = AppError(area: .transcription, title: "Titel", detail: "URLError -1011").with(context: "ggml-small")
        #expect(error.detail == "ggml-small: URLError -1011")
        #expect(AppError(area: .general, title: "Titel").with(context: "Parakeet").detail == "Parakeet")
    }

    @Test func expiredOutlookSessionAsksToSignInAgain() {
        for code in ["invalid_grant", "interaction_required", "InvalidAuthenticationToken"] {
            let error = AppError.from(GraphError(code: code, description: ""), area: .calendar)
            #expect(error.title == "Je bent niet meer aangemeld bij Outlook")
            #expect(error.fix == "Log opnieuw in bij Outlook.")
            #expect(error.area == .calendar)
        }
    }

    @Test func otherGraphErrorsKeepTheKnownExplanationAsFix() {
        let error = AppError.from(GraphError(code: "TooManyRequests", description: "slow down"), area: .calendar)
        #expect(error.title == "Outlook gaf een foutmelding")
        #expect(error.fix == "Microsoft vraagt even te wachten. Probeer het over een minuut opnieuw.")
        #expect(AppError.from(GraphError(code: "SomethingNew", description: ""), area: .calendar).fix == nil)
    }

    @Test func graphDescriptionsNeverReachTheError() {
        let description = "AADSTS65001: The user Sanne de Boer <sanne@example.com> has not consented to 'Budget review with Mark Jansen'.\r\nTrace ID: 1234"
        for code in ["invalid_grant", "access_denied", "SomethingNew", "AADSTS65001"] {
            let error = AppError.from(GraphError(code: code, description: description), area: .calendar)
            for text in [error.detail, error.copyText, error.title, error.fix ?? ""] {
                #expect(!text.contains("Sanne"))
                #expect(!text.contains("example.com"))
                #expect(!text.contains("Budget"))
                #expect(!text.contains("Trace ID"))
            }
        }
        let detail = AppError.from(GraphError(code: "access_denied", description: description), area: .calendar).detail
        #expect(detail == "Graph error: access_denied AADSTS65001")
    }

    @Test func cancellationsByTheUserAreNotErrors() {
        #expect(AppError.isUserCancellation(CancellationError()))
        #expect(AppError.isUserCancellation(URLError(.cancelled)))
        #expect(AppError.isUserCancellation(GraphError(code: "access_denied", description: "")))
        #expect(!AppError.isUserCancellation(GraphError(code: "invalid_grant", description: "")))
        #expect(!AppError.isUserCancellation(URLError(.notConnectedToInternet)))
    }
}
