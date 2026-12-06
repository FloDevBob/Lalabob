import AppKit
import Foundation

/// Accès à l'app Music par AppleScript (`NSAppleScript`, exécuté dans Lalabob) : volume, bibliothèque, lecture.
/// Tout passe par ici : une seule façon d'adresser Music, de traduire ses erreurs et d'échapper le texte.
enum MusicScripting {
    static let bundleIdentifier = "com.apple.Music"

    /// Music tourne-t-il ? Vérifié avant chaque commande : `tell application` seul le lancerait, ce qu'on ne fait jamais.
    static var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty }

    /// Une seule file pour tous les scripts (`NSAppleScript` n'en exécute qu'un à la fois ; une lecture de la bibliothèque peut
    /// durer plus d'une seconde : jamais sur le fil principal). Les ordres urgents passent devant, un volume remplace le volume
    /// qui attend encore (`ScriptLane`).
    private static let lane = ScriptLane(label: "fr.lalabob.music-scripting")

    /// Exécute `body` dans Music, à son tour sur la file des scripts, et en tire une valeur (`parse`, sur la même file).
    /// - `priority` : `.urgent` pour un geste de jeu (lecture, pause, stop), qui passe avant ce qui attend.
    /// - `key` : un script de même clé qui attend encore est remplacé (il se termine par `CancellationError`).
    /// - `timeout` : délai maximum (secondes) donné à Music pour répondre ; au-delà, erreur −1712 au lieu des 2 minutes
    ///   d'AppleScript. `nil` pour les lectures longues de la bibliothèque.
    static func run<T: Sendable>(
        _ body: String, priority: ScriptLane.Priority = .normal, key: String? = nil, timeout: Int? = nil,
        parse: @escaping @Sendable (NSAppleEventDescriptor) -> T
    ) async throws -> T {
        try await lane.run(priority: priority, key: key) { parse(try execute(body, timeout: timeout)) }
    }

    /// Délai donné à Music pour répondre à un ordre de jeu (lecture, pause, stop, volume, état).
    static let playerTimeout = 2

    /// Exécute `body` à l'intérieur de `tell application id "com.apple.Music"`. À n'appeler que depuis `run` (sa file).
    /// −1743 (refus de macOS) → `.notAuthorized` ; toute autre erreur → `.failed` avec le message et le numéro.
    private static func execute(_ body: String, timeout: Int?) throws -> NSAppleEventDescriptor {
        let inner = timeout.map { "with timeout of \(max(1, $0)) seconds\n\(body)\nend timeout" } ?? body
        let source = "tell application id \"\(bundleIdentifier)\"\n\(inner)\nend tell"
        var info: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&info)
        if let info {
            let number = info[NSAppleScript.errorNumber] as? Int ?? 0
            let message = info[NSAppleScript.errorMessage] as? String ?? "erreur inconnue"
            if number == -1712 { throw MediaVolumeError.failed("Music ne répond pas (\(number))") }
            throw number == -1743 ? MediaVolumeError.notAuthorized : MediaVolumeError.failed("\(message) (\(number))")
        }
        return result ?? NSAppleEventDescriptor.null()
    }

    /// Un texte placé entre guillemets dans un script : barres obliques inverses et guillemets échappés, caractères de
    /// contrôle retirés. Ce qui vient de l'utilisateur (recherche) ne peut pas sortir de la chaîne.
    static func quoted(_ text: String) -> String {
        let cleaned = String(String.UnicodeScalarView(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
        return "\"" + cleaned.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

extension NSAppleEventDescriptor {
    /// Les éléments d'une liste AppleScript (vide si ce n'est pas une liste).
    var listItems: [NSAppleEventDescriptor] {
        guard descriptorType == typeAEList else { return [] }
        return numberOfItems > 0 ? (1...numberOfItems).compactMap { atIndex($0) } : []
    }

    var text: String { stringValue ?? "" }
}
