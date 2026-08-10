import SwiftUI
import UIKit

/// Envoi de retour — non intrusif et robuste : fonctionne même sans app Mail
/// configurée (copie de l'adresse + partage via n'importe quelle app).
struct FeedbackView: View {
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    static let email = "justcuisineapp@gmail.com"
    private var mailURL: URL? { URL(string: "mailto:\(Self.email)?subject=Retour%20JustCuisine") }
    private var canMail: Bool { mailURL.map { UIApplication.shared.canOpenURL($0) } ?? false }

    var body: some View {
        List {
            Section {
                Text("Un bug, une idée, un retour ? On adore. Jamais de sollicitation intrusive.")
                    .font(.callout)
            }

            Section("Par e-mail") {
                if canMail {
                    Button {
                        if let url = mailURL { openURL(url) }
                    } label: {
                        Label("Écrire un e-mail", systemImage: "envelope")
                    }
                }
                HStack {
                    Text(Self.email).foregroundStyle(.secondary).textSelection(.enabled)
                    Spacer()
                    Button(copied ? "Copié ✓" : "Copier l'adresse") {
                        Clipboard.copy(Self.email)
                        copied = true
                    }
                    .buttonStyle(.borderless)
                }
            }

            Section {
                ShareLink(
                    item: String(localized: "Mon retour sur JustCuisine :\n\n"),
                    subject: Text("Retour JustCuisine"),
                    message: Text(String(format: String(localized: "À envoyer à %@"), Self.email))
                ) {
                    Label("Partager un retour…", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("L'app n'est pas encore sur l'App Store ; la notation et les avis y seront possibles une fois publiée.")
            }
        }
        .navigationTitle("Envoyer un retour")
        .navigationBarTitleDisplayMode(.inline)
    }
}
