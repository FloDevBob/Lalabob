import Foundation
import LalabobAudio
import LalabobModel
import Testing

@testable import LalabobEngine

/// Un spectacle venu d'un autre Mac : les identifiants des pads ne sont pas ceux de cette bibliothèque (J35).
@MainActor
@Suite("Morceaux retrouvés par leurs informations", .serialized)
struct MusicTrackResolverTests {
    static let noel = MusicTrackRef(
        persistentID: "702FD0D592D9CCC9", title: "La fille du Père Noël", artist: "Clara Luciani",
        album: "La fille du Père Noël - Single", duration: 149.05, playlistName: "Bob Noël Flo")

    /// Le même morceau dans la bibliothèque de ce Mac : autre identifiant.
    static let local = MusicTrack(
        id: "AAAA000000000001", title: "La fille du père Noël", artist: "Clara Luciani",
        album: "La fille du Père Noël - Single", duration: 149.1, isDownloaded: true)

    private func defaults() -> UserDefaults { UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")! }

    // MARK: Appariement

    @Test("Titre, accents et majuscules : « père Noël » = « Père Noël »")
    func normalization() {
        #expect(MusicTrackMatcher.normalized("La fille du Père Noël") == MusicTrackMatcher.normalized("la fille du pere noel"))
        #expect(MusicTrackMatcher.normalized("Jingle Bells (Live)") != MusicTrackMatcher.normalized("Jingle Bells"))
    }

    @Test("Le même morceau est reconnu malgré l'autre identifiant")
    func matchesSameTrack() {
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [Self.local])?.id == "AAAA000000000001")
    }

    @Test("Une autre version (durée différente) n'est pas prise pour le morceau")
    func differentVersionRefused() {
        var live = Self.local
        live.duration = 213
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [live]) == nil)
    }

    @Test("Un autre artiste ou un autre titre est refusé ; « A & B » vaut « A »")
    func artistAndTitle() {
        var other = Self.local
        other.artist = "Quelqu'un d'autre"
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [other]) == nil)
        var other2 = Self.local
        other2.title = "La fille de Noël"
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [other2]) == nil)
        var duo = Self.local
        duo.artist = "Clara Luciani & Invité"
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [duo]) != nil)
    }

    @Test("Entre deux candidats : le bon album, puis le morceau téléchargé")
    func prefersAlbumThenDownloaded() {
        var compilation = Self.local
        compilation.id = "BBBB"
        compilation.album = "Noël 2020"
        var cloud = Self.local
        cloud.id = "CCCC"
        cloud.isDownloaded = false
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [compilation, Self.local])?.id == Self.local.id)
        #expect(MusicTrackMatcher.best(for: Self.noel, in: [cloud, Self.local])?.id == Self.local.id)
    }

    // MARK: Résolveur

    private func makeLibrary(content: [MusicTrack], found: [MusicTrack]) async -> FakeMusicLibrary {
        let fake = FakeMusicLibrary()
        await fake.configure(lists: [], content: ["P": content], found: found)
        return fake
    }

    @Test("Identifiant inconnu de ce Mac : le morceau est retrouvé, disponible, et l'identifiant local est retenu")
    func relinksMissingTrack() async {
        let fake = await makeLibrary(content: [Self.local], found: [Self.local])
        let resolver = MusicTrackResolver(library: fake, defaults: defaults())
        let result = await resolver.availability(of: [Self.noel])
        #expect(result[Self.noel.persistentID] == .downloaded)
        #expect(resolver.localID(for: Self.noel) == "AAAA000000000001")
    }

    @Test("Identifiant déjà bon : rien n'est cherché ni retenu")
    func knownIDIsKept() async {
        let same = MusicTrack(id: Self.noel.persistentID, title: Self.noel.title, artist: Self.noel.artist, duration: 149, isDownloaded: false)
        let fake = await makeLibrary(content: [same], found: [])
        let resolver = MusicTrackResolver(library: fake, defaults: defaults())
        let result = await resolver.availability(of: [Self.noel])
        #expect(result[Self.noel.persistentID] == .cloud)
        #expect(resolver.localID(for: Self.noel) == Self.noel.persistentID)
    }

    @Test("Morceau absent de la bibliothèque : « Introuvable »")
    func missingStaysMissing() async {
        let fake = await makeLibrary(content: [], found: [])
        let resolver = MusicTrackResolver(library: fake, defaults: defaults())
        let result = await resolver.availability(of: [Self.noel])
        #expect(result[Self.noel.persistentID] == .missing)
        #expect(resolver.localID(for: Self.noel) == Self.noel.persistentID)
    }

    @Test("La correspondance est gardée par ce Mac et survit au relancement")
    func mappingIsPersisted() async {
        let store = defaults()
        let fake = await makeLibrary(content: [Self.local], found: [Self.local])
        let first = MusicTrackResolver(library: fake, defaults: store)
        _ = await first.availability(of: [Self.noel])
        let second = MusicTrackResolver(library: fake, defaults: store)
        #expect(second.localID(for: Self.noel) == "AAAA000000000001")
    }

    @Test("Une correspondance devenue fausse est oubliée quand le morceau a disparu")
    func staleMappingForgotten() async {
        let store = defaults()
        let fake = await makeLibrary(content: [Self.local], found: [Self.local])
        let resolver = MusicTrackResolver(library: fake, defaults: store)
        _ = await resolver.availability(of: [Self.noel])
        await fake.configure(lists: [], content: [:], found: [])  // morceau supprimé de la bibliothèque
        let result = await resolver.availability(of: [Self.noel])
        #expect(result[Self.noel.persistentID] == .missing)
        #expect(resolver.localID(for: Self.noel) == Self.noel.persistentID)
    }

    @Test("Le panneau range la disponibilité sous l'identifiant du pad (l'affichage ne change pas)")
    func controllerKeysByPadID() async {
        let fake = await makeLibrary(content: [Self.local], found: [Self.local])
        let controller = MusicLibraryController(library: fake, resolver: MusicTrackResolver(library: fake, defaults: defaults()))
        await controller.refreshAvailability(of: [Self.noel])
        #expect(controller.padAvailability[Self.noel.persistentID] == .downloaded)
    }

    // MARK: Lecture

    @Test("Appui sur un pad venu d'un autre Mac : le morceau local est joué, et suivi jusqu'à sa fin")
    func playsRelinkedTrack() async {
        var grid = PadGrid.emptyAppleMusic(name: "M")
        let position = GridPosition(column: 0, row: 0)
        let pad = Pad.track(Self.noel, tint: .rose)
        grid[position] = pad
        let controller = ShowController(
            show: Show(name: "S", grids: [grid]), audio: RecordingAudioEngine(), audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: defaults(), isLocked: true)
        let player = FakeMusicPlayer()
        await player.configure(library: ["AAAA000000000001"])  // ce Mac n'a pas l'identifiant du pad
        let music = MusicPlaybackCoordinator(player: player)
        music.crossfadeDuration = 0.1
        music.rampStep = 0.01
        music.pollInterval = .milliseconds(20)
        let fake = await makeLibrary(content: [Self.local], found: [Self.local])
        music.resolver = MusicTrackResolver(library: fake, defaults: defaults())
        controller.musicPlayer = music

        controller.audition(at: position)
        #expect(await waitUntil { await player.plays == ["AAAA000000000001"] })
        #expect(await waitUntil { await music.state == .playing })
        try? await Task.sleep(for: .milliseconds(200))  // quelques lectures d'état : le pad ne s'éteint pas à tort
        #expect(music.state == .playing)
        #expect(controller.playback[pad.id] != nil)
        music.stopAll()
    }
}
