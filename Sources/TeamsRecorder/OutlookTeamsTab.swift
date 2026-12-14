import AppKit
import SwiftUI
import TeamsRecorderCore

/// Configures and tests Microsoft Graph access on behalf of the user. Recordings do not use it yet.
struct OutlookTeamsTab: View {
    @ObservedObject var account: GraphAccount

    var body: some View {
        Form {
            Section("Outlook-agenda") {
                Text("Koppel je Outlook-agenda, dan krijgen opnames de titel en deelnemers van de meeting.")
                    .foregroundStyle(.secondary)
            }
            Section("Aanmelden met") {
                Picker("App", selection: $account.app) {
                    ForEach(GraphApp.allCases, id: \.self) { Text(GraphAccount.title($0)).tag($0) }
                }
                if account.app == .custom {
                    InputField(label: "Client ID", text: $account.customClientID, prompt: Text(verbatim: "00000000-0000-0000-0000-000000000000"), monospaced: true)
                    LabeledContent("Redirect-URI") {
                        HStack {
                            Text(GraphAuthConfig.redirectURI).textSelection(.enabled).font(.body.monospaced())
                            CopyButton(text: { GraphAuthConfig.redirectURI })
                        }
                    }
                }
                Text("Microsoft Office werkt in de meeste organisaties zonder extra toestemming, met Device code. Lukt dat niet, probeer dan Graph Command Line Tools: daar geef je eenmalig toestemming voor je agenda, als je organisatie dat toestaat. Met een eigen app-registratie (public client, rechten User.Read en Calendars.Read) bepaalt je organisatie zelf de toegang.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Organisatie", selection: $account.tenantMode) {
                    Text("Automatisch (aanbevolen)").tag(GraphTenantMode.automatic)
                    Text("Uit Microsoft Office").tag(GraphTenantMode.office)
                    Text("Eigen tenant-ID").tag(GraphTenantMode.custom)
                }
                if account.tenantMode == .automatic {
                    Text("Je meldt je aan bij de organisatie van je account. Dit werkt bijna altijd. Kies alleen iets anders als je IT-afdeling je een tenant-ID heeft gegeven.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if account.tenantMode == .office {
                    LabeledContent("Tenant-ID") {
                        Text(account.officeTenant ?? String(localized: "niet gevonden")).textSelection(.enabled).font(.body.monospaced())
                    }
                    Text("Deze ID staat in de instellingen van Microsoft Office. Hij kan van een andere organisatie zijn dan je account; kies dan Automatisch.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if account.tenantMode == .custom {
                    InputField(label: "Tenant-ID", text: $account.customTenant, prompt: Text(verbatim: "contoso.onmicrosoft.com"), monospaced: true)
                }

                Picker("Methode", selection: $account.method) {
                    Text("Browser").tag(GraphSignInMethod.browser)
                    Text("Venster in de app").tag(GraphSignInMethod.embedded)
                        .disabled(account.app != .custom)
                    Text("Device code").tag(GraphSignInMethod.deviceCode)
                }
                Text(methodCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let problem = account.configurationProblem, !(account.app == .custom && account.customClientID.isEmpty) {
                    Text(problem).foregroundStyle(.red)
                }
            }
            Section("Accounts") {
                if account.sessions.isEmpty {
                    Text("Nog geen account toegevoegd.").foregroundStyle(.secondary)
                }
                ForEach(account.sessions) { session in
                    GraphAccountRow(session: session, account: account)
                }
                HStack {
                    Text("Voeg een account toe met de keuzes hierboven. Meld je een account opnieuw aan, dan vervangt dat de oude regel.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if account.isBusy {
                        ProgressView().controlSize(.small)
                        if account.method != .embedded { Button("Annuleren") { account.cancelSignIn() } }
                    } else {
                        Button("Account toevoegen") { account.signIn() }
                            .disabled(account.configurationProblem != nil)
                    }
                }
                if let code = account.deviceCode {
                    DeviceCodeRow(code: code)
                }
                if let status = account.status {
                    Text(status).textSelection(.enabled)
                }
                if let error = account.error {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .task { await account.refreshOnAppear() }
    }

    private var methodCaption: String {
        switch account.method {
        case .browser:
            String(localized: "Opent je standaardbrowser. Op een Mac die je organisatie beheert, ziet Microsoft daar dat je apparaat geregistreerd is.")
        case .embedded:
            String(localized: "Een aanmeldvenster in de app. Alleen voor een eigen app-registratie: de apps van Microsoft accepteren de redirect-URI van deze app niet.")
        case .deviceCode:
            String(localized: "Je typt een code in op een webpagina van Microsoft, ook op een ander apparaat. Werkt niet als je organisatie een geregistreerd apparaat eist.")
        }
    }
}

/// One signed-in account with its own test result.
private struct GraphAccountRow: View {
    @ObservedObject var session: GraphSession
    let account: GraphAccount

    var body: some View {
        HStack {
            Text(session.title)
            if session.needsSignIn {
                Text("Meld opnieuw aan").font(.caption).foregroundStyle(.orange)
            }
            Spacer()
            if session.isBusy {
                ProgressView().controlSize(.small)
            } else if session.needsSignIn {
                Button("Meld opnieuw aan") { account.signIn() }
                    .disabled(account.isBusy || account.configurationProblem != nil)
            } else {
                Button("Testen") { Task { await session.test() } }
            }
            Button("Afmelden", role: .destructive) { account.signOut(session) }
        }
        if let status = session.status {
            Text(status).textSelection(.enabled)
        }
        if let details = session.details {
            DisclosureGroup("Details") {
                Text(details).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        if let error = session.error {
            Text(error).foregroundStyle(.red).textSelection(.enabled)
        }
    }
}

/// The code to type at the verification URI, while the device code flow waits.
private struct DeviceCodeRow: View {
    let code: GraphDeviceCode

    var body: some View {
        LabeledContent("Code") {
            HStack {
                Text(code.userCode).font(.title3.monospaced()).textSelection(.enabled)
                CopyButton(text: { code.userCode })
            }
        }
        LabeledContent("Webpagina") {
            HStack {
                Text(code.verificationURI.absoluteString).textSelection(.enabled)
                Button("Openen") { NSWorkspace.shared.open(code.verificationURI) }
            }
        }
        Text("Open de webpagina, vul de code in en meld je aan. De app wacht tot dat gelukt is.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
