import SwiftUI

/// Règle de la saisie sur place (double-clic pour renommer un titre, un nom de colonne ou de grille), la même partout :
/// le texte est **entièrement sélectionné** à l'ouverture (taper remplace tout ; une flèche place le curseur au début ou à
/// la fin pour compléter), Entrée ou un clic ailleurs **valide**, Échap **annule**.
public enum InlineTextEdit {
    public enum Outcome: Equatable, Sendable {
        /// Le nouveau texte, sans espaces autour.
        case commit(String)
        /// Rien à enregistrer : texte inchangé ou vide refusé.
        case discard
    }

    /// Ce qu'il faut faire d'un texte saisi. `allowsEmpty` : un sous-titre peut être vidé, pas un titre ni un nom.
    public static func outcome(draft: String, original: String, allowsEmpty: Bool) -> Outcome {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty, !allowsEmpty { return .discard }
        if trimmed == original.trimmingCharacters(in: .whitespacesAndNewlines) { return .discard }
        return .commit(trimmed)
    }

    /// Tout le texte, pour la sélection à l'ouverture.
    public static func fullRange(of text: String) -> Range<String.Index> {
        text.startIndex..<text.endIndex
    }
}

/// Champ de saisie sur place commun. Il ne fixe **ni largeur, ni cadre, ni fond** : l'appelant les pose, car chaque endroit
/// a sa taille de texte et sa place (pad, colonne, onglet, panneau du bas) ; seules la police et la couleur (celle du contexte par défaut) sont passées.
/// Il se montre à la place du texte et prévient une seule fois, par `onFinish`, de ce qu'il faut faire du texte saisi.
public struct InlineTextField: View {
    private let placeholder: String
    private let original: String
    private let font: Font
    private let color: Color?
    private let allowsEmpty: Bool
    private let onFinish: (InlineTextEdit.Outcome) -> Void

    @State private var draft: String
    @State private var selection: TextSelection?
    @State private var finished = false
    @FocusState private var focused: Bool

    public init(
        _ placeholder: String = "", text original: String, font: Font, color: Color? = nil,
        allowsEmpty: Bool = false, onFinish: @escaping (InlineTextEdit.Outcome) -> Void
    ) {
        self.placeholder = placeholder
        self.original = original
        self.font = font
        self.color = color
        self.allowsEmpty = allowsEmpty
        self.onFinish = onFinish
        _draft = State(initialValue: original)
    }

    public var body: some View {
        TextField(placeholder, text: $draft, selection: $selection)
            .textFieldStyle(.plain)
            .font(font)
            .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(ForegroundStyle()))
            .focused($focused)
            .onSubmit { finish(commit: true) }
            .onExitCommand { finish(commit: false) }
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused, !isFocused { finish(commit: true) }
                // Le champ prend parfois le focus après l'ouverture (selon la mise en page) : on sélectionne à ce moment aussi.
                if isFocused { Task { await selectAll() } }
            }
            .task {
                focused = true
                await selectAll()
            }
    }

    /// macOS pose le curseur à son idée quand le champ prend le focus : on sélectionne tout juste après, à quelques
    /// reprises, tant que rien n'a été tapé (sinon le curseur resterait à la fin).
    private func selectAll() async {
        for delay in [0, 40, 120, 250] {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            guard !finished, focused, draft == original else { return }
            selection = TextSelection(range: InlineTextEdit.fullRange(of: draft))
        }
    }

    private func finish(commit: Bool) {
        guard !finished else { return }
        finished = true
        onFinish(commit ? InlineTextEdit.outcome(draft: draft, original: original, allowsEmpty: allowsEmpty) : .discard)
    }
}
