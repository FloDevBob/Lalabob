import Foundation
import Synchronization
import Testing

@testable import LalabobEngine

/// File des scripts envoyés à Music : un stop ne doit jamais attendre derrière une pile de réglages de volume.
@Suite("File des scripts de Music")
struct ScriptLaneTests {
    /// Ce que les « scripts » ont fait, dans l'ordre.
    final class Journal: Sendable {
        private let entries = Mutex<[String]>([])
        func add(_ entry: String) { entries.withLock { $0.append(entry) } }
        var all: [String] { entries.withLock { $0 } }
    }

    /// Un premier script qui occupe la file (Music lent) jusqu'à ce qu'on le libère.
    private func blockLane(_ lane: ScriptLane, journal: Journal) -> (task: Task<Void, Never>, release: DispatchSemaphore) {
        let release = DispatchSemaphore(value: 0)
        let task = Task {
            _ = try? await lane.run(priority: .normal) {
                release.wait()
                journal.add("lent")
            }
        }
        return (task, release)
    }

    private func waitUntilBusy() async { try? await Task.sleep(for: .milliseconds(50)) }

    @Test("Un stop passe avant les volumes en attente, et seul le dernier volume est envoyé")
    func urgentFirstAndLastVolumeWins() async {
        let lane = ScriptLane(label: "test")
        let journal = Journal()
        let blocker = blockLane(lane, journal: journal)
        await waitUntilBusy()

        let superseded = Mutex(0)
        var volumes: [Task<Void, Never>] = []
        for percent in [90, 70, 50, 30, 10] {
            volumes.append(Task {
                do { try await lane.run(key: "volume") { journal.add("volume \(percent)") } } catch is CancellationError {
                    superseded.withLock { $0 += 1 }
                } catch {}
            })
            try? await Task.sleep(for: .milliseconds(10))  // dans l'ordre des mouvements du fader
        }
        try? await Task.sleep(for: .milliseconds(30))
        let stop = Task { try? await lane.run(priority: .urgent) { journal.add("stop") } }
        try? await Task.sleep(for: .milliseconds(30))
        blocker.release.signal()
        _ = await stop.value
        for volume in volumes { await volume.value }
        _ = await blocker.task.value

        #expect(journal.all == ["lent", "stop", "volume 10"])
        #expect(superseded.withLock { $0 } == 4)
    }

    @Test("Les ordres urgents gardent leur ordre entre eux (pause puis reprise)")
    func urgentKeepsOrder() async {
        let lane = ScriptLane(label: "test")
        let journal = Journal()
        let blocker = blockLane(lane, journal: journal)
        await waitUntilBusy()
        let pause = Task { try? await lane.run(priority: .urgent) { journal.add("pause") } }
        try? await Task.sleep(for: .milliseconds(20))
        let resume = Task { try? await lane.run(priority: .urgent) { journal.add("reprise") } }
        try? await Task.sleep(for: .milliseconds(20))
        blocker.release.signal()
        _ = await pause.value
        _ = await resume.value
        #expect(journal.all == ["lent", "pause", "reprise"])
    }

    @Test("Une erreur du script revient à l'appelant ; la file continue")
    func errorsAreReturned() async {
        struct Failure: Error {}
        let lane = ScriptLane(label: "test")
        await #expect(throws: Failure.self) { try await lane.run { throw Failure() } }
        let value = try? await lane.run { 42 }
        #expect(value == 42)
    }
}
