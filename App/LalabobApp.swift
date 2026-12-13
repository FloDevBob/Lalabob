import AppKit
import LalabobDesign
import LalabobEngine
import SwiftUI

/// Fermeture de l'app : avant de quitter, les contrôleurs sont éteints et remis dans leur mode d'origine
/// (`ControllerSession.shutdown`) et la barre DMX suit le réglage « En quittant Lalabob » (`DMXSession.shutdown`), en même
/// temps. Ne coupe aucun son : la fermeture de l'app le fait déjà.
@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    /// La session MIDI de l'app (renseignée au lancement de la première fenêtre).
    static var session: ControllerSession?
    /// La lumière DMX de l'app.
    static var dmx: DMXSession?

    /// Ouvre la fenêtre d'accueil (renseigné par les vues, qui ont `openWindow`).
    static var openWelcome: (() -> Void)?

    /// Démarre la session MIDI pour toute l'app, dès la fenêtre d'accueil : elle dit quel contrôleur est branché avant
    /// qu'un spectacle soit ouvert. Sans effet si elle tourne déjà.
    static func startSessions(midi: ControllerSession?) {
        if let midi { session = midi }
        midi?.start()
    }

    /// Fenêtre d'accueil au lancement : pas de fenêtre « Ouvrir » ni de spectacle sans titre à la place. Les réglages
    /// passent par le domaine d'enregistrement (rien d'écrit dans les préférences) : décocher « Afficher au lancement »
    /// rend le comportement habituel de macOS.
    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": !Welcome.showsAtLaunch])
        // Dossiers de travail laissés par les lancements précédents (rien ne les efface quand on quitte) : en arrière-plan.
        Task.detached(priority: .background) {
            for parent in [WorkingFolders.openShowsParent, WorkingFolders.trainingParent] {
                WorkingFolders.shared.purge(parent)
            }
            // Caches dont la clé a changé (lot 2 du plan d'optimisation) : vidés une fois.
            CacheVersions.resetIfOutdated(URL.cachesDirectory.appending(path: "Tempos"), version: CacheVersions.tempos)
            CacheVersions.resetIfOutdated(URL.cachesDirectory.appending(path: "Formes d'onde"), version: CacheVersions.waveforms)
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        !Welcome.showsAtLaunch
    }

    /// Clic sur l'icône du Dock sans fenêtre ouverte : la fenêtre d'accueil plutôt qu'un spectacle vide.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag, Welcome.showsAtLaunch, let openWelcome = Self.openWelcome else { return true }
        openWelcome()
        return false
    }

    func applicationShouldTerminate(_ application: NSApplication) -> NSApplication.TerminateReply {
        guard Self.session != nil || Self.dmx != nil else { return .terminateNow }
        let session = Self.session, dmx = Self.dmx
        // Répond une seule fois, même si l'extinction traîne : au bout de 1,5 s on quitte quand même.
        var replied = false
        func reply() {
            guard !replied else { return }
            replied = true
            application.reply(toApplicationShouldTerminate: true)
        }
        Task { @MainActor in
            await withTaskGroup(of: Void.self) { group in
                if let session { group.addTask { await session.shutdown() } }
                if let dmx { group.addTask { await dmx.shutdown() } }
            }
            reply()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            reply()
        }
        return .terminateLater
    }
}

@main
struct LalabobApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    @State private var library = LibraryController()
    @State private var preview = PreviewController()
    /// La bibliothèque d'Apple Music (panneau des grilles Apple Music), partagée par toutes les fenêtres.
    @State private var musicLibrary = MusicLibraryController(library: AppleMusicLibrary())
    /// Le lecteur des pads Apple Music : Music n'a qu'un lecteur, partagé par toutes les fenêtres.
    @State private var musicPlayer = MusicPlaybackCoordinator(player: AppleMusicPlayer())
    /// Une seule session MIDI pour l'app, rattachée à la fenêtre active.
    @State private var midiSession = ControllerSession.live()
    /// Banc d'essai DMX : la sortie ne tourne que fenêtre ouverte.
    @State private var dmxBench = DMXTestBench()
    /// La lumière DMX (mode Projecteurs) : une barre, une console, rattachée à la fenêtre active.
    @State private var dmxSession = DMXSession()
    /// LightKey ouvert ou fermé, pour la carte « Éclairage » du panneau de repos (prévenu par macOS).
    @State private var lightKeyWatcher = LightKeyWatcher.live()
    /// Apple Music ouvert ou fermé, pour la ligne « Apple Music » du panneau de repos.
    @State private var musicAppWatcher = RunningAppWatcher.music()

    init() {
        Fonts.register()  // Fredoka, pour le logo
    }

    var body: some Scene {
        DocumentGroup(newDocument: { LalabobDocument() }) { file in
            DocumentWindow(document: file.document)
                .environment(library)
                .environment(preview)
                .environment(musicLibrary)
                .environment(musicPlayer)
                .environment(\.midiSession, midiSession)
                .environment(dmxSession)
                .environment(lightKeyWatcher)
                .environment(musicAppWatcher)
                .preferredColorScheme(.dark)
                // Largeur : bibliothèque (273) + 8 colonnes de même largeur sans être coupées. Hauteur : la grille tient en entier, sans défiler.
                .frame(minWidth: 1320, minHeight: Metrics.minimumWindowHeight)
                .onAppear {
                    AppLifecycle.session = midiSession
                    AppLifecycle.dmx = dmxSession
                    // Le banc d'essai DMX prend le boîtier tant qu'il est ouvert ; le spectacle le reprend ensuite.
                    dmxBench.willOpen = { [dmxSession] in dmxSession.suspendForBench() }
                    dmxBench.didClose = { [dmxSession] in dmxSession.resumeAfterBench() }
                    AppLifecycle.startSessions(midi: midiSession)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands { LalabobCommands() }

        // Deuxième fenêtre d'un spectacle ouvert (Fenêtre › Nouvelle fenêtre du spectacle, ⌥⌘N) : même spectacle, autre écran.
        // Une seule par spectacle (rouvrir la commande ramène la fenêtre existante) ; jamais rouverte au relancement.
        WindowGroup("Deuxième fenêtre du spectacle", id: LalabobCommands.mirrorWindowID, for: UUID.self) { $documentID in
            if let documentID {
                MirrorWindow(documentID: documentID)
                    .environment(library)
                    .environment(preview)
                    .environment(musicLibrary)
                    .environment(musicPlayer)
                    .environment(\.midiSession, midiSession)
                    .environment(dmxSession)
                    .environment(lightKeyWatcher)
                    .environment(musicAppWatcher)
                    .preferredColorScheme(.dark)
                    .frame(minWidth: 1320, minHeight: Metrics.minimumWindowHeight)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .restorationBehavior(.disabled)

        // Fenêtre d'accueil : au lancement (si la préférence le veut) et par Fenêtre › Bienvenue dans Lalabob (⇧⌘1).
        Window("Bienvenue dans Lalabob", id: Welcome.windowID) {
            WelcomeView()
                .environment(\.midiSession, midiSession)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(Welcome.showsAtLaunch ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .keyboardShortcut("1", modifiers: [.command, .shift])

        Window("Aide de Lalabob", id: LalabobCommands.helpWindowID) {
            HelpView()
        }
        .defaultSize(width: 900, height: 640)

        Window("Visite guidée", id: Tour.windowID) {
            TourView()
        }
        .defaultSize(width: 1360, height: 820)

        Window("Banc d'essai lumière", id: LalabobCommands.benchWindowID) {
            LightingBenchView(session: midiSession)
        }

        Window("Banc d'essai DMX", id: LalabobCommands.dmxBenchWindowID) {
            DMXBenchView(bench: dmxBench)
        }
        .defaultSize(width: 620, height: 720)

        // Réglages de l'app (⌘,) : ce qui est propre à ce Mac. La lumière d'un spectacle reste dans le menu Spectacle.
        Settings {
            AppSettingsView()
                .environment(\.midiSession, midiSession)
                .preferredColorScheme(.dark)
        }
    }
}
