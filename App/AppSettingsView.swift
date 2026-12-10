import ControllerDrivers
import LalabobDesign
import LalabobEngine
import SwiftUI

/// Réglages de l'app (⌘,, menu Lalabob › Réglages…) : ce qui est propre à ce Mac et ne change pas d'un spectacle à
/// l'autre. Ce qui est propre à un spectacle (lumière, grilles) reste dans le menu Spectacle ; l'état en direct du
/// matériel (sortie audio, contrôleur branché, boîtier) reste dans le Centre de contrôle de la fenêtre.
struct AppSettingsView: View {
    @Environment(\.midiSession) private var session
    @Environment(\.openWindow) private var openWindow
    @AppStorage(Welcome.showAtLaunchKey) private var showWelcome = true

    var body: some View {
        TabView {
            page { general }.tabItem { Text("Général") }
            page { controllers }.tabItem { Text("Contrôleurs") }
            page { lighting }.tabItem { Text("Lumière") }
            page { music }.tabItem { Text("Apple Music") }
        }
        .frame(width: 500, height: 380)
        .background(Surface.window)
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
        }
    }

    // MARK: Général

    @ViewBuilder
    private var general: some View {
        Toggle("Afficher la fenêtre Bienvenue au lancement", isOn: $showWelcome)
            .toggleStyle(.switch)
        note("Propre à ce Mac. La fenêtre Bienvenue reste toujours dans Fenêtre › Bienvenue dans Lalabob (⇧⌘1).")
    }

    // MARK: Contrôleurs

    @ViewBuilder
    private var controllers: some View {
        if let session, let model = session.connectedModel {
            LEDCalibrationView(session: session, model: model)
        } else {
            Text("Aucun contrôleur branché").font(.system(size: TextSize.label, weight: .semibold))
            note("Branchez un Launchpad ou un APC mini mk2 : ses couleurs se règlent ici, en regardant le contrôleur.")
        }
    }

    // MARK: Lumière

    @ViewBuilder
    private var lighting: some View {
        Text("La lumière se règle pour chaque spectacle").font(.system(size: TextSize.label, weight: .semibold))
        note(
            "Qui allume les projecteurs, le boîtier USB-DMX, les fondus : Spectacle › Réglages lumière… (⌥⌘,), dans la fenêtre du spectacle."
        )
        HStack {
            Button("Banc d'essai lumière") { openWindow(id: LalabobCommands.benchWindowID) }
            Button("Banc d'essai DMX") { openWindow(id: LalabobCommands.dmxBenchWindowID) }
        }
        note("Les bancs d'essai servent à vérifier la liaison avec les projecteurs ; ils ne changent rien au spectacle.")
    }

    // MARK: Apple Music

    @ViewBuilder
    private var music: some View {
        if let session {
            MusicVolumePopover(session: session)
                .padding(-14)  // la vue est dessinée pour un popover : on retire sa marge, la page a la sienne
        } else {
            note("Le contrôle d'Apple Music n'est pas disponible.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: TextSize.body))
            .foregroundStyle(Surface.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
