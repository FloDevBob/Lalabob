import Foundation
import LalabobEngine
import LalabobModel
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Document `.lalabob` (déclaré dans project.yml).
    nonisolated static let lalabobShow = UTType(exportedAs: "fr.flodevbob.lalabob.show")
}

/// Un spectacle ouvert : paquet `.lalabob` = `show.json` + `Audio/`.
///
/// SwiftUI lit et enregistre le document en arrière-plan ; le `ShowController` de la fenêtre vit sur le fil
/// principal. Le document garde donc une copie du spectacle (`mirror`) tenue à jour à chaque modification,
/// et un dossier de travail où se trouvent les sons (copiés à l'ouverture, ajoutés à l'import).
/// L'annulation (⌘Z) sert aussi à SwiftUI pour savoir que le document a changé et l'enregistrer tout seul.
nonisolated final class LalabobDocument: ReferenceFileDocument {
    typealias Snapshot = Show

    static var readableContentTypes: [UTType] { [.lalabobShow] }

    let mirror: ShowMirror
    /// Identifiant de ce document ouvert, pour retrouver son spectacle depuis une deuxième fenêtre (`ShowWindowRegistry`).
    let id = UUID()
    /// Dossier de travail des sons (dans les caches de l'app), supprimé à la fermeture.
    let workingAudio: URL
    /// Sons utilisés par des pads mais absents du paquet (signalés à l'ouverture).
    let missingAudio: [String]
    /// Ancien spectacle : grilles (index) dont les appairages lumière ont été retirés en passant au canal par grille.
    let lightPairingsReset: [Int]
    /// Spectacle déjà enregistré : il s'ouvre verrouillé (prêt pour la scène) ; un nouveau s'ouvre déverrouillé.
    let opensLocked: Bool

    init() {
        mirror = ShowMirror(.new())
        workingAudio = Self.makeWorkingDirectory()
        missingAudio = []
        lightPairingsReset = []
        opensLocked = false
    }

    required init(configuration: ReadConfiguration) throws {
        let contents: ShowPackage.Contents
        do {
            contents = try ShowPackage.read(configuration.file)
        } catch {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedFailureReasonErrorKey: Self.describe(error)])
        }
        let directory = Self.makeWorkingDirectory()
        if let audio = ShowPackage.audioFolder(of: configuration.file) {
            // Seulement les sons que des pads utilisent : un paquet ancien peut en garder d'inutiles, inutile de les copier.
            let used = contents.show.usedAudioFileNames
            for name in contents.audioFileNames where used.contains(name) {
                try? audio.fileWrappers?[name]?.write(
                    to: directory.appending(path: name), options: [], originalContentsURL: nil)
            }
        }
        mirror = ShowMirror(contents.show)
        workingAudio = directory
        missingAudio = contents.missingAudio
        lightPairingsReset = contents.lightPairingsReset
        opensLocked = true
    }

    func snapshot(contentType: UTType) throws -> Show {
        mirror.current
    }

    /// Réécrit `show.json` et ajoute au dossier `Audio/` du paquet les sons importés depuis le dernier enregistrement
    /// (les sons déjà présents ne sont pas recopiés).
    func fileWrapper(snapshot: Show, configuration: WriteConfiguration) throws -> FileWrapper {
        let existing = configuration.existingFile.flatMap(ShowPackage.audioFolder(of:))
        let present = Set(existing?.fileWrappers?.keys.map { $0 } ?? [])
        var added: [String: FileWrapper] = [:]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: workingAudio.path)) ?? []
        for name in names where !present.contains(name) && AudioClip.isSafeFileName(name) {
            if let file = try? FileWrapper(url: workingAudio.appending(path: name), options: []) { added[name] = file }
        }
        return try ShowPackage.wrapper(for: snapshot, audio: existing, adding: added)
    }

    deinit {
        try? FileManager.default.removeItem(at: workingAudio.deletingLastPathComponent())
    }

    private static func makeWorkingDirectory() -> URL {
        let url = URL.cachesDirectory.appending(path: "Spectacles ouverts/\(UUID().uuidString)/Audio", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        WorkingFolders.shared.register(url.deletingLastPathComponent())  // la purge du lancement n'y touche pas
        return url
    }

    private static func describe(_ error: ShowPackageError) -> String {
        switch error {
        case .notAPackage: "Ce fichier n'est pas un spectacle Lalabob."
        case .missingShowFile: "Le fichier show.json est absent."
        case .corrupt: "Le fichier show.json est illisible."
        case .tooLarge: "Le fichier show.json est anormalement gros."
        case .invalid(let reason): "Le spectacle contient des données invalides (\(reason))."
        }
    }
}

extension EnvironmentValues {
    /// La session MIDI de l'app (absente si CoreMIDI n'a pas pu démarrer).
    @Entry var midiSession: ControllerSession?
}

/// Une fenêtre de spectacle : crée son `ShowController` (et donc son moteur audio), le rattache au contrôleur
/// MIDI quand elle devient active, et l'en détache à la fermeture.
struct DocumentWindow: View {
    let document: LalabobDocument
    @Environment(\.midiSession) private var midiSession
    @Environment(\.appearsActive) private var appearsActive
    @Environment(MusicPlaybackCoordinator.self) private var musicPlayer
    @Environment(MusicLibraryController.self) private var musicLibrary: MusicLibraryController?
    @Environment(DMXSession.self) private var dmxSession
    @Environment(\.openWindow) private var openWindow
    @State private var controller: ShowController?
    @State private var showsMissingAudio = false
    @State private var showsPairingReset = false

    var body: some View {
        Group {
            if let controller {
                ContentView()
                    .environment(controller)
                    .task { await controller.observePlayback() }
                    .task { await controller.observeOutputDevices() }
            } else {
                Color.clear
            }
        }
        .onAppear {
            if controller == nil {
                let created = ShowController.live(
                    show: document.mirror.current, audioDirectory: document.workingAudio, isLocked: document.opensLocked)
                let mirror = document.mirror
                created.onShowChange = { mirror.update($0) }
                created.musicPlayer = musicPlayer
                if let musicLibrary { musicPlayer.resolver = musicLibrary.resolver }
                created.tempoAnalyzer = TempoStore.shared  // tempo des sons, analysé en arrière-plan (lumière DMX)
                controller = created
                showsMissingAudio = !document.missingAudio.isEmpty
                // Deux alertes ne s'affichent pas en même temps : celle des appairages suit celle des sons manquants.
                showsPairingReset = document.missingAudio.isEmpty && !document.lightPairingsReset.isEmpty
            }
            if let controller { ShowWindowRegistry.shared.register(controller, id: document.id) }
            attachIfActive()
            // Un spectacle s'ouvre (nouveau, récent, entraînement, restauré) : la fenêtre d'accueil a fini son travail.
            Welcome.close()
            AppLifecycle.openWelcome = { [openWindow] in openWindow(id: Welcome.windowID) }
        }
        .onChange(of: appearsActive) { attachIfActive() }
        .onDisappear {
            ShowWindowRegistry.shared.unregister(id: document.id)  // ses deuxièmes fenêtres se ferment
            if let controller {
                midiSession?.detach(controller)
                dmxSession.detach(controller)
            }
        }
        .alert("Sons manquants", isPresented: $showsMissingAudio) {
            Button("OK") { showsPairingReset = !document.lightPairingsReset.isEmpty }
        } message: {
            Text("Ces sons sont introuvables dans le spectacle ; leurs pads restent muets :\n" + document.missingAudio.joined(separator: ", "))
        }
        .alert("Lumières à relier de nouveau", isPresented: $showsPairingReset) {
            Button("OK") {}
        } message: {
            Text(pairingResetMessage)
        }
    }

    /// « Chaque grille a maintenant son propre canal LightKey… », avec les grilles concernées.
    private var pairingResetMessage: String {
        let grids = document.mirror.current.grids
        let names = document.lightPairingsReset.filter { grids.indices.contains($0) }
            .map { "\($0 + 1). \(grids[$0].name)" }
        return "Chaque grille commande maintenant ses propres lumières. Les lumières et intensités de ces grilles sont à "
            + "relier de nouveau aux projecteurs (bouton « Relier ») :\n" + names.joined(separator: ", ")
            + "\n\nEnregistrez le spectacle pour ne plus voir ce message."
    }

    private func attachIfActive() {
        guard appearsActive, let controller else { return }
        midiSession?.attach(controller)
        dmxSession.attach(controller)
    }
}

extension EnvironmentValues {
    /// Vrai dans la deuxième fenêtre d'un spectacle : elle affiche le `ShowController` de la fenêtre du document,
    /// mais ne gère ni son annulation (⌘Z), ni ses alertes d'ouverture, ni le rattachement définitif du contrôleur.
    @Entry var isMirrorWindow = false
}

/// Deuxième fenêtre d'un spectacle ouvert (J34), à poser sur un autre écran : la même `ShowController` que la fenêtre
/// du document, donc un seul moteur audio et des états toujours identiques. Se ferme d'elle-même si le spectacle se ferme.
struct MirrorWindow: View {
    let documentID: UUID
    @Environment(\.midiSession) private var midiSession
    @Environment(\.appearsActive) private var appearsActive
    @Environment(DMXSession.self) private var dmxSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let controller = ShowWindowRegistry.shared.controller(for: documentID) {
            ContentView()
                .environment(controller)
                .environment(\.isMirrorWindow, true)
                .navigationTitle("\(controller.show.name) — 2")
                .onAppear { attachIfActive(controller) }
                .onChange(of: appearsActive) { attachIfActive(controller) }
            // Pas de détachement à la fermeture : le contrôleur MIDI et la barre DMX restent à la fenêtre du document.
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private func attachIfActive(_ controller: ShowController) {
        guard appearsActive else { return }
        midiSession?.attach(controller)
        dmxSession.attach(controller)
    }
}
