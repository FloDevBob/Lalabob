import Foundation
import os

/// Repères de mesure du jeu en direct : visibles dans Instruments (« Points of Interest ») et dans le journal
/// (sous-système `fr.lalabob.app`, catégorie `performance`). Ils disent combien de temps un message du contrôleur a
/// attendu avant d'être traité, et combien coûte chaque traitement. Aucun coût notable : pas d'allocation hors journal.
enum LivePerformance {
    static let signposter = OSSignposter(subsystem: "fr.lalabob.app", category: .pointsOfInterest)
    static let log = Logger(subsystem: "fr.lalabob.app", category: "performance")
    /// Attente au-delà de laquelle un message du contrôleur est noté dans le journal (un appui doit partir sans délai audible).
    static let lateThreshold: Duration = .milliseconds(30)

    /// Note l'attente d'un message reçu du contrôleur (de sa réception par CoreMIDI à son traitement).
    static func controllerMessageWaited(since receivedAt: ContinuousClock.Instant) {
        let waited = ContinuousClock.now - receivedAt
        let milliseconds = Int(waited / .milliseconds(1))
        signposter.emitEvent("Attente contrôleur", "\(milliseconds) ms")
        if waited > lateThreshold {
            log.notice("Message du contrôleur traité avec \(milliseconds, privacy: .public) ms de retard")
        }
    }
}
