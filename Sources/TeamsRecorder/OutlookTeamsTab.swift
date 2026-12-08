import SwiftUI
import TeamsRecorderCore

/// Configures and tests Microsoft Graph access on behalf of the user. Recordings do not use it yet.
struct OutlookTeamsTab: View {
    @ObservedObject var account: GraphAccount

    var body: some View {
        Form {
            Section("Microsoft Graph") {
                Text("Met Microsoft Graph kan de app later meer details van je Teams-meetings uit Outlook lezen. Daarvoor is een app-registratie in Microsoft Entra ID nodig: een registratie van deze app bij je organisatie. Maak er een aan als public client (geen secret) met de gedelegeerde rechten User.Read en Calendars.Read. Vaak moet een beheerder eerst toestemming geven (admin consent).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("App-registratie") {
                HStack {
                    TextField("Tenant ID", text: $account.tenant, prompt: Text("organizations"))
                    Button("Detecteren") { account.detectTenant() }
                }
                TextField("Client ID", text: $account.clientID, prompt: Text("00000000-0000-0000-0000-000000000000"))
                LabeledContent("Redirect-URI") {
                    HStack {
                        Text(GraphAuthConfig.redirectURI).textSelection(.enabled).font(.body.monospaced())
                        CopyButton(text: { GraphAuthConfig.redirectURI })
                    }
                }
                Text("Voeg deze redirect-URI toe onder Authentication → Add a platform → Mobile and desktop applications, en zet Allow public client flows aan. Tenant ID: organizations of common als je hem niet weet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !account.clientID.isEmpty, let problem = account.configurationProblem {
                    Text(problem).foregroundStyle(.red)
                }
            }
            Section("Account") {
                HStack {
                    Text(account.isSignedIn ? "Aangemeld" : "Niet aangemeld").foregroundStyle(.secondary)
                    Spacer()
                    if account.isBusy { ProgressView().controlSize(.small) }
                    if account.isSignedIn {
                        Button("Testen") { Task { await account.test() } }
                        Button("Afmelden", role: .destructive) { account.signOut() }
                    } else {
                        Button("Aanmelden") { account.signIn() }
                            .disabled(account.configurationProblem != nil)
                    }
                }
                .disabled(account.isBusy)
                if let status = account.status {
                    Text(status).textSelection(.enabled)
                }
                if let error = account.error {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
    }
}
