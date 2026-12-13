import Foundation
import LalabobModel

/// Retrouve, dans la bibliothèque d'un Mac, le morceau qu'un pad désigne.
///
/// L'identifiant persistant d'un morceau est propre à chaque bibliothèque Music : le même titre en a un autre sur un second Mac,
/// même avec le même compte. Quand l'identifiant du pad est introuvable, on cherche donc le morceau par ses informations
/// (titre, artiste, album, durée), enregistrées dans le pad au moment du dépôt.
public enum MusicTrackMatcher {
    /// Écart de durée toléré entre le pad et le morceau trouvé (secondes) : au-delà, c'est une autre version.
    public static let durationTolerance: TimeInterval = 2

    /// Minuscules, sans accents ni ponctuation : « La fille du Père Noël » = « la fille du pere noel ».
    public static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "fr_FR"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }

    /// Le meilleur candidat pour ce pad, ou `nil` s'il n'y en a aucun de sûr. Exigé : même titre, artiste compatible (égal ou
    /// contenu dans l'autre : « A & B » et « A »), durée à `durationTolerance` près quand elle est connue des deux côtés.
    /// Préféré : même album, durée la plus proche, morceau déjà téléchargé.
    public static func best(for ref: MusicTrackRef, in candidates: [MusicTrack]) -> MusicTrack? {
        let title = normalized(ref.title)
        guard !title.isEmpty else { return nil }
        let artist = normalized(ref.artist)
        let album = normalized(ref.album)
        var best: (track: MusicTrack, score: Double)?
        for candidate in candidates {
            guard normalized(candidate.title) == title else { continue }
            let candidateArtist = normalized(candidate.artist)
            if !artist.isEmpty, !candidateArtist.isEmpty,
                !(artist == candidateArtist || artist.contains(candidateArtist) || candidateArtist.contains(artist))
            { continue }
            var gap = 0.0
            if ref.duration > 0, candidate.duration > 0 {
                gap = abs(ref.duration - candidate.duration)
                if gap > durationTolerance { continue }
            }
            var score = 0.0
            if !album.isEmpty, normalized(candidate.album) == album { score += 2 }
            if candidate.isDownloaded == true { score += 1 }
            score -= gap * 0.1
            if best == nil || score > best!.score { best = (candidate, score) }
        }
        return best?.track
    }
}

/// La table « identifiant du pad → identifiant sur ce Mac », gardée par Mac (jamais dans le spectacle : le même fichier
/// reste valable sur tous les Mac).
@MainActor
public final class MusicTrackResolver {
    public static let defaultsKey = "musicTrackIDMap"
    /// Morceaux regardés dans la bibliothèque pour un titre.
    public static let searchLimit = 25

    private let library: any MusicLibraryReading
    private let defaults: UserDefaults
    private var map: [String: String]

    public init(library: any MusicLibraryReading, defaults: UserDefaults = .standard) {
        self.library = library
        self.defaults = defaults
        self.map = defaults.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:]
    }

    /// L'identifiant à utiliser sur ce Mac pour ce pad : celui retrouvé s'il y en a un, sinon celui du pad.
    public func localID(for track: MusicTrackRef) -> String {
        map[track.persistentID] ?? track.persistentID
    }

    /// La disponibilité des morceaux de pads, par identifiant **du pad**. Un morceau introuvable par son identifiant est
    /// cherché par ses informations ; l'identifiant trouvé est retenu pour la lecture.
    public func availability(of tracks: [MusicTrackRef]) async -> [String: MusicTrackAvailability] {
        guard !tracks.isEmpty else { return [:] }
        let ids = Array(Set(tracks.map(localID(for:)))).sorted()
        let known = (try? await library.availability(of: ids)) ?? [:]
        var result: [String: MusicTrackAvailability] = [:]
        var seen = Set<String>()
        for track in tracks where seen.insert(track.persistentID).inserted {
            let local = localID(for: track)
            if let state = known[local], state != .missing {
                result[track.persistentID] = state
            } else if known[local] == .missing {
                result[track.persistentID] = await relink(track).map { $0.state } ?? .missing
            }
        }
        return result
    }

    /// Cherche ce morceau par ses informations (la lecture n'a pas trouvé son identifiant). `nil` : rien de sûr.
    public func resolve(_ track: MusicTrackRef) async -> String? {
        await relink(track)?.id
    }

    private func relink(_ track: MusicTrackRef) async -> (id: String, state: MusicTrackAvailability)? {
        guard let found = try? await library.search(track.title, limit: Self.searchLimit),
            let match = MusicTrackMatcher.best(for: track, in: found),
            let state = (try? await library.availability(of: [match.id]))?[match.id], state != .missing
        else {
            if map.removeValue(forKey: track.persistentID) != nil { save() }  // l'ancienne correspondance ne vaut plus
            return nil
        }
        if match.id == track.persistentID {
            if map.removeValue(forKey: track.persistentID) != nil { save() }
        } else if map[track.persistentID] != match.id {
            map[track.persistentID] = match.id
            save()
        }
        return (match.id, state)
    }

    private func save() {
        defaults.set(map, forKey: Self.defaultsKey)
    }
}
