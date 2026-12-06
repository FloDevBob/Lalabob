import Foundation
import Synchronization

/// File unique des scripts envoyés à Music (lot 3 du plan d'optimisation, retour du premier spectacle : « on stoppe, ça ne
/// s'arrête pas »). `NSAppleScript` ne s'exécute qu'un à la fois ; avant, un stop attendait derrière tous les réglages de volume
/// d'un fondu, du 9e fader et du suivi de l'état. Désormais :
/// - les ordres **urgents** (lecture, pause, reprise, stop) passent avant tout ce qui attend ;
/// - un ordre **avec une clé** remplace celui de même clé qui attend encore (seul le dernier volume compte) ; le remplacé
///   se termine par `CancellationError` ;
/// - un script en cours n'est jamais interrompu (le délai maximum est posé dans le script lui-même, `MusicScripting`).
final class ScriptLane: Sendable {
    enum Priority: Sendable {
        case urgent, normal
    }

    private struct Job: Sendable {
        let key: String?
        let run: @Sendable () -> Void
        let supersede: @Sendable () -> Void
    }

    private struct State {
        var urgent: [Job] = []
        var normal: [Job] = []
        var draining = false
    }

    private let state = Mutex(State())
    private let queue: DispatchQueue

    init(label: String) {
        queue = DispatchQueue(label: label, qos: .userInitiated)
    }

    /// Exécute `work` sur la file, à son tour (urgent : avant tout ce qui attend).
    func run<T: Sendable>(
        priority: Priority = .normal, key: String? = nil, _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let job = Job(
                key: key,
                run: {
                    do { continuation.resume(returning: try work()) } catch { continuation.resume(throwing: error) }
                },
                supersede: { continuation.resume(throwing: CancellationError()) })
            enqueue(job, priority: priority)
        }
    }

    private func enqueue(_ job: Job, priority: Priority) {
        let (superseded, startsDraining) = state.withLock { state -> ([Job], Bool) in
            var superseded: [Job] = []
            if let key = job.key {
                superseded = state.urgent.filter { $0.key == key } + state.normal.filter { $0.key == key }
                state.urgent.removeAll { $0.key == key }
                state.normal.removeAll { $0.key == key }
            }
            switch priority {
            case .urgent: state.urgent.append(job)
            case .normal: state.normal.append(job)
            }
            let starts = !state.draining
            state.draining = true
            return (superseded, starts)
        }
        for job in superseded { job.supersede() }
        if startsDraining { queue.async { self.drain() } }
    }

    private func drain() {
        while let job = nextJob() { job.run() }
    }

    private func nextJob() -> Job? {
        state.withLock { state in
            if !state.urgent.isEmpty { return state.urgent.removeFirst() }
            if !state.normal.isEmpty { return state.normal.removeFirst() }
            state.draining = false
            return nil
        }
    }
}
