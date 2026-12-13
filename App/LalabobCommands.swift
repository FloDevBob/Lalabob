import AppKit
import LalabobEngine
import SwiftUI

extension FocusedValues {
    /// Le spectacle de la fenêtre active, pour les commandes des menus.
    @Entry var showController: ShowController?
    /// La pré-écoute de la fenêtre active : « Tout arrêter » des menus l'arrête aussi, comme le bouton de l'en-tête.
    @Entry var previewController: PreviewController?
}

/// Menus : ⌘L (cadenas), ⌘D (dupliquer le pad), menu Jouer (lecture, pause, arrêt, Noir), onglets ⌘1…⌘9, nouvelle grille ⌘T.
/// ⌘X, ⌘C, ⌘V et ⌫ passent par la grille (`onCopyCommand`…), pour ne pas gêner les champs de texte.
struct LalabobCommands: Commands {
    static let benchWindowID = "lighting-bench"
    static let dmxBenchWindowID = "dmx-bench"
    static let helpWindowID = "help"
    static let mirrorWindowID = "show-mirror"

    @FocusedValue(\.showController) private var controller
    @FocusedValue(\.previewController) private var preview
    @FocusedValue(\.showSettingsPresented) private var showSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openDocument) private var openDocument

    /// « Lecture », « Pause » ou « Reprendre » selon l'état du pad sélectionné.
    private var playTitle: String {
        switch controller?.selectionPlayback {
        case .pause?: "Pause (Espace)"
        case .resume?: "Reprendre (Espace)"
        default: "Lecture (Espace)"
        }
    }

    /// Vrai quand une saisie de texte est en cours dans la fenêtre : ⌘Z annule alors la frappe, pas le spectacle.
    private var isEditingText: Bool {
        NSApp.keyWindow?.firstResponder is NSText
    }

    private func undo() {
        if isEditingText || controller?.undoManager == nil {
            NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
        } else {
            controller?.undoManager?.undo()
        }
    }

    private func redo() {
        if isEditingText || controller?.undoManager == nil {
            NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
        } else {
            controller?.undoManager?.redo()
        }
    }

    var body: some Commands {
        // Annuler / Rétablir passent par le spectacle de la fenêtre active : dans la 2e fenêtre d'un spectacle, ⌘Z agit
        // sur l'historique du document. Un champ de texte en cours de saisie garde son propre ⌘Z.
        CommandGroup(replacing: .undoRedo) {
            Button(controller?.undoManager?.undoMenuItemTitle ?? "Annuler") { undo() }
                .keyboardShortcut("z")
            Button(controller?.undoManager?.redoMenuItemTitle ?? "Rétablir") { redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .windowArrangement) {
            Button("Nouvelle fenêtre du spectacle") {
                if let controller, let id = ShowWindowRegistry.shared.id(of: controller) {
                    openWindow(id: Self.mirrorWindowID, value: id)
                }
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            .disabled(controller == nil)
        }
        CommandGroup(after: .pasteboard) {
            Button("Dupliquer le pad") { controller?.duplicateSelection() }
                .keyboardShortcut("d")
                .disabled(controller?.selection == nil || controller?.isLocked == true)
        }
        // Menu Aide : l'aide de l'app remplace l'entrée par défaut (qui ne trouve aucun Help Book).
        CommandGroup(replacing: .help) {
            Button("Aide de Lalabob") { openWindow(id: Self.helpWindowID) }
                .keyboardShortcut("?", modifiers: .command)
            Divider()
            Button("Visite guidée") { openWindow(id: Tour.windowID) }
            Button("Ouvrir le spectacle d'entraînement") {
                Task { await Tour.openTrainingShow(with: openDocument) }
            }
        }
        CommandGroup(after: .windowArrangement) {
            Button("Banc d'essai lumière") { openWindow(id: Self.benchWindowID) }
                .keyboardShortcut("l", modifiers: [.command, .option])
            Button("Banc d'essai DMX") { openWindow(id: Self.dmxBenchWindowID) }
        }
        CommandMenu("Spectacle") {
            Button(controller?.isLocked == true ? "Déverrouiller" : "Verrouiller") { controller?.isLocked.toggle() }
                .keyboardShortcut("l")
                .disabled(controller == nil)
            Divider()
            Button("Réglages lumière…") { showSettings?.wrappedValue = true }
                .keyboardShortcut(",", modifiers: [.command, .option])
                .disabled(showSettings == nil || controller?.isLocked != false)
            Divider()
            // En attendant les Réglages lumière complets (J14, étape 4) : de quoi essayer la barre.
            Toggle(
                "Projecteurs pilotés par Lalabob",
                isOn: Binding(
                    get: { controller?.isDMXLighting == true },
                    set: { controller?.setLightingMode($0 ? .dmx : .lightKey) })
            )
            .disabled(controller == nil || controller?.isLocked != false)
        }
        // Les commandes de jeu, aussi dans les menus : on les découvre sans connaître le clavier, et elles marchent
        // verrouillé (jouer n'est pas modifier). Espace, Retour et Échap restent gérés par la grille et le bouton
        // « Tout arrêter » : en faire des raccourcis de menu leur ferait voler ces touches aux champs de texte.
        CommandMenu("Jouer") {
            Button(playTitle) { controller?.togglePlaybackOfSelection() }
                .disabled((controller?.selectionPlayback ?? .nothing) == .nothing)
            Button("Relancer le pad (Retour)") { controller?.playSelection() }
                .disabled((controller?.selectionPlayback ?? .nothing) == .nothing)
            Button("Arrêter le pad") { controller?.stopSelection() }
                .disabled(controller?.canStopSelection != true)
            Divider()
            Button("Tout arrêter (Échap)") {
                controller?.stopAll()
                preview?.stop()
            }
            .disabled(controller == nil)
            Button("Noir") { controller?.blackout() }
                .disabled(controller?.isDMXLighting != true)
        }
        CommandMenu("Grilles") {
            Button("Nouvelle grille") { controller?.addGrid() }
                .keyboardShortcut("t")
                .disabled(controller?.isLocked != false)
            Button("Nouvelle grille Apple Music") { controller?.addGrid(kind: .appleMusic) }
                .keyboardShortcut("t", modifiers: [.command, .option])
                .disabled(controller?.isLocked != false)
            Divider()
            ForEach(1...9, id: \.self) { number in
                Button("Grille \(number)") { controller?.selectGrid(at: number - 1) }
                    .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                    .disabled((controller?.show.grids.count ?? 0) < number)
            }
        }
    }
}
