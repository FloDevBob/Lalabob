import Foundation
import LalabobAudio
import Observation
import os

/// Un son de la bibliothèque (colonne de gauche).
public struct AudioLibraryItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    /// `nil` si le fichier n'a pas pu être lu.
    public let duration: TimeInterval?
    public var id: URL { url }

    public init(url: URL, name: String, duration: TimeInterval?) {
        self.url = url
        self.name = name
        self.duration = duration
    }
}

/// Ce que contient un dossier de la bibliothèque : ses sous-dossiers (avec le nombre de sons de chacun, sans descendre plus
/// bas) et ses sons.
public struct FolderContents: Sendable, Equatable {
    public var folders: [URL]
    public var soundCounts: [URL: Int]
    public var items: [AudioLibraryItem]

    public init(folders: [URL] = [], soundCounts: [URL: Int] = [:], items: [AudioLibraryItem] = []) {
        self.folders = folders
        self.soundCounts = soundCounts
        self.items = items
    }
}

/// Une ligne de la bibliothèque : un dossier (dépliable) ou un son, à sa profondeur dans l'arbre. Dans les résultats d'une
/// recherche, `location` dit dans quel sous-dossier est le son (« Nature › Mer »).
public struct LibraryRow: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case folder(soundCount: Int, isOpen: Bool)
        case sound(AudioLibraryItem)
    }

    public let url: URL
    public let name: String
    public let depth: Int
    public let kind: Kind
    public var location: String?
    public var id: URL { url }

    public var item: AudioLibraryItem? {
        if case .sound(let item) = kind { return item }
        return nil
    }
}

public enum AudioLibrary {
    /// Chemin d'un dossier ou d'un fichier, sans « / » final : la même clé que l'URL vienne du Finder ou d'une liste.
    public static func key(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    private static func isFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    private static func isSound(_ url: URL) -> Bool {
        AudioImporter.isSupported(url) && (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }

    private static func sortedByName(_ urls: [URL]) -> [URL] {
        urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func children(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []
    }

    /// Sous-dossiers (triés comme dans le Finder, chacun avec son nombre de sons directs) et sons d'un dossier. Les paquets
    /// (un spectacle `.lalabob`, une app) ne sont pas des dossiers ici.
    public static func contents(of folder: URL) async -> FolderContents {
        let all = children(of: folder)
        let folders = sortedByName(all.filter(isFolder)).map { URL(filePath: key($0), directoryHint: .isDirectory) }
        var counts: [URL: Int] = [:]
        for sub in folders { counts[sub] = children(of: sub).filter(isSound).count }
        return FolderContents(folders: folders, soundCounts: counts, items: await items(in: folder))
    }

    /// Recherche (sans majuscules ni accents) dans un dossier et tous ses sous-dossiers ; chaque son avec le chemin de son
    /// sous-dossier depuis `root` (vide à la racine). Au plus `limit` résultats, dans l'ordre du Finder.
    public static func search(in root: URL, query: String, limit: Int = 300) async -> [(item: AudioLibraryItem, folders: [String])] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty,
            let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isRegularFileKey, .isPackageKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [] }
        var matches: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            guard url.lastPathComponent.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil, isSound(url) else { continue }
            matches.append(url)
            if matches.count >= limit { break }
        }
        let rootPath = key(root)
        return matches
            .sorted { key($0).localizedStandardCompare(key($1)) == .orderedAscending }
            .map { url in
                let folderPath = key(url.deletingLastPathComponent())
                let relative = folderPath.hasPrefix(rootPath) ? String(folderPath.dropFirst(rootPath.count)) : ""
                return (
                    AudioLibraryItem(url: url, name: url.lastPathComponent, duration: AudioFileInfo.duration(of: url)),
                    relative.split(separator: "/").map(String.init)
                )
            }
    }

    /// Sons d'un dossier (sans les sous-dossiers), triés comme dans le Finder, avec leur durée.
    public static func items(in folder: URL) async -> [AudioLibraryItem] {
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []
        return
            urls
            .filter { AudioImporter.isSupported($0) && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { AudioLibraryItem(url: $0, name: $0.lastPathComponent, duration: AudioFileInfo.duration(of: $0)) }
    }

    /// Recherche sans tenir compte des majuscules ni des accents.
    public static func filter(_ items: [AudioLibraryItem], query: String) -> [AudioLibraryItem] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return items }
        return items.filter { $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// Durée d'un fondu : « 1,0 s », « 2,6 s ».
    public static func formatFade(_ seconds: TimeInterval) -> String {
        seconds.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) + " s"
    }

    /// « 0:04 », « 1:02 », « 1:02:05 ».
    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(seconds, 0))
        let (hours, minutes, secs) = (total / 3600, (total % 3600) / 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

/// Dossiers favoris de la bibliothèque, mémorisés par signets (sandbox) pour y revenir au prochain lancement.
@MainActor
@Observable
public final class LibraryController {
    public struct Favorite: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let url: URL
        public var name: String { url.lastPathComponent }
    }

    public private(set) var favorites: [Favorite] = []
    public private(set) var currentFavorite: Favorite.ID?
    /// Son sélectionné dans la liste (surbrillance, pré-écoute).
    public private(set) var selectedItem: AudioLibraryItem.ID?
    public var query = ""

    /// Du dossier favori jusqu'au dossier affiché (« Entrer » dans un sous-dossier l'allonge ; le fil d'Ariane le raccourcit).
    public private(set) var breadcrumb: [URL] = []
    /// Contenu des dossiers déjà lus (clé : `AudioLibrary.key`).
    private var contents: [String: FolderContents] = [:]
    /// Dossiers dépliés (clé : `AudioLibrary.key`), retenus pour chaque favori.
    private var expanded: Set<String> = []
    /// Résultats de la dernière recherche, pour `query` non vide.
    private var searchResults: [LibraryRow] = []
    private var searchedQuery = ""

    /// Le dossier affiché : le favori, ou un sous-dossier où l'on est entré.
    public var root: URL? { breadcrumb.last }

    /// Les sons du dossier affiché seulement (sans les sous-dossiers).
    public var items: [AudioLibraryItem] { root.flatMap { contents[AudioLibrary.key($0)]?.items } ?? [] }

    /// Les lignes à montrer : l'arbre depuis le dossier affiché (dossiers d'abord, puis sons), ou les résultats de la recherche.
    public var rows: [LibraryRow] {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return searchResults }
        guard let root else { return [] }
        var rows: [LibraryRow] = []
        appendRows(of: root, depth: 0, into: &rows)
        return rows
    }

    /// Les sons des lignes montrées, dans l'ordre.
    public var visibleItems: [AudioLibraryItem] { rows.compactMap(\.item) }

    private func appendRows(of folder: URL, depth: Int, into rows: inout [LibraryRow]) {
        guard let content = contents[AudioLibrary.key(folder)] else { return }
        for sub in content.folders {
            let isOpen = expanded.contains(AudioLibrary.key(sub))
            rows.append(LibraryRow(url: sub, name: sub.lastPathComponent, depth: depth, kind: .folder(soundCount: content.soundCounts[sub] ?? 0, isOpen: isOpen)))
            if isOpen { appendRows(of: sub, depth: depth + 1, into: &rows) }
        }
        rows += content.items.map { LibraryRow(url: $0.url, name: $0.name, depth: depth, kind: .sound($0)) }
    }

    /// Un son affiché (arbre ou recherche), pour la pré-écoute.
    public func item(withID id: AudioLibraryItem.ID?) -> AudioLibraryItem? {
        guard let id else { return nil }
        if let found = searchResults.lazy.compactMap(\.item).first(where: { $0.id == id }) { return found }
        for content in contents.values {
            if let found = content.items.first(where: { $0.id == id }) { return found }
        }
        return nil
    }

    // MARK: - Arborescence

    /// Déplie ou replie un sous-dossier (lu la première fois qu'on l'ouvre).
    public func toggleFolder(_ url: URL) async {
        let key = AudioLibrary.key(url)
        if expanded.contains(key) {
            expanded.remove(key)
        } else {
            expanded.insert(key)
            if contents[key] == nil { contents[key] = await AudioLibrary.contents(of: url) }
        }
        saveExpanded()
    }

    /// « Entrer » : le sous-dossier devient le dossier affiché, avec toute la largeur pour ses noms.
    public func enterFolder(_ url: URL) async {
        guard let favorite = breadcrumb.first else { return }
        let base = AudioLibrary.key(favorite), target = AudioLibrary.key(url)
        guard target.hasPrefix(base + "/") else { return }
        var crumbs = [favorite]
        var path = base
        for part in target.dropFirst(base.count + 1).split(separator: "/") {
            path += "/" + part
            crumbs.append(URL(filePath: path, directoryHint: .isDirectory))
        }
        breadcrumb = crumbs
        await loadVisibleFolders()
        if !query.isEmpty { await search() }
    }

    /// Remonte au dossier choisi dans le fil d'Ariane.
    public func goToCrumb(_ url: URL) async {
        let key = AudioLibrary.key(url)
        guard let index = breadcrumb.firstIndex(where: { AudioLibrary.key($0) == key }) else { return }
        breadcrumb = Array(breadcrumb.prefix(index + 1))
        await loadVisibleFolders()
        if !query.isEmpty { await search() }
    }

    /// Lance la recherche dans le dossier affiché et tous ses sous-dossiers (le dernier texte tapé gagne).
    public func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        searchedQuery = text
        guard !text.isEmpty, let root else {
            searchResults = []
            return
        }
        let found = await AudioLibrary.search(in: root, query: text)
        guard searchedQuery == text else { return }  // on a tapé autre chose entre-temps
        searchResults = found.map { result in
            var row = LibraryRow(url: result.item.url, name: result.item.name, depth: 0, kind: .sound(result.item))
            row.location = result.folders.isEmpty ? nil : result.folders.joined(separator: " › ")
            return row
        }
    }

    /// Lit le dossier affiché et ses sous-dossiers dépliés (qui existent encore).
    private func loadVisibleFolders() async {
        guard let root else { return }
        var pending = [root]
        while let folder = pending.popLast() {
            let content = await AudioLibrary.contents(of: folder)
            contents[AudioLibrary.key(folder)] = content
            pending += content.folders.filter { expanded.contains(AudioLibrary.key($0)) }
        }
    }

    private static let expandedKey = "libraryExpandedFolders"

    private func saveExpanded() {
        guard let favorite = breadcrumb.first else { return }
        var stored = defaults.dictionary(forKey: Self.expandedKey) as? [String: [String]] ?? [:]
        let base = AudioLibrary.key(favorite)
        stored[base] = expanded.filter { $0.hasPrefix(base + "/") }.sorted()
        defaults.set(stored, forKey: Self.expandedKey)
    }

    private func restoreExpanded(for favorite: URL) {
        let stored = defaults.dictionary(forKey: Self.expandedKey) as? [String: [String]] ?? [:]
        expanded = Set(stored[AudioLibrary.key(favorite)] ?? [])
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let securityScoped: Bool
    @ObservationIgnored private var bookmarks: [UUID: Data] = [:]
    @ObservationIgnored private var accessed: Set<URL> = []
    @ObservationIgnored private let log = Logger(subsystem: "fr.lalabob.app", category: "library")
    private static let defaultsKey = "libraryFavorites"

    /// `securityScoped: false` pour les tests (hors sandbox).
    public init(defaults: UserDefaults = .standard, securityScoped: Bool = true) {
        self.defaults = defaults
        self.securityScoped = securityScoped
        restore()
    }

    /// Ajoute un dossier choisi par l'utilisateur et l'affiche.
    public func addFavorite(_ url: URL) async {
        let standardized = url.standardizedFileURL
        if let existing = favorites.first(where: { $0.url.standardizedFileURL == standardized }) {
            await select(existing.id)
            return
        }
        let scoped = securityScoped && url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: bookmarkCreationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        else {
            log.error("Signet impossible pour \(url.path)")
            return
        }
        let favorite = Favorite(id: UUID(), url: url)
        bookmarks[favorite.id] = data
        favorites.append(favorite)
        save()
        await select(favorite.id)
    }

    public func removeFavorite(_ id: Favorite.ID) {
        if let favorite = favorites.first(where: { $0.id == id }), accessed.remove(favorite.url) != nil {
            favorite.url.stopAccessingSecurityScopedResource()
        }
        favorites.removeAll { $0.id == id }
        bookmarks[id] = nil
        if currentFavorite == id {
            currentFavorite = nil
            breadcrumb = []
            contents = [:]
            searchResults = []
            selectedItem = nil
        }
        save()
    }

    /// Affiche un dossier favori (à sa racine, avec ses sous-dossiers dépliés la dernière fois). L'accès au dossier reste
    /// ouvert pour pouvoir glisser ses sons, sous-dossiers compris.
    public func select(_ id: Favorite.ID) async {
        guard let favorite = favorites.first(where: { $0.id == id }) else { return }
        if securityScoped, !accessed.contains(favorite.url), favorite.url.startAccessingSecurityScopedResource() {
            accessed.insert(favorite.url)
        }
        if currentFavorite != id {
            selectedItem = nil
            contents = [:]
        }
        currentFavorite = id
        breadcrumb = [favorite.url]
        restoreExpanded(for: favorite.url)
        await loadVisibleFolders()
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { await search() }
    }

    public func selectItem(_ id: AudioLibraryItem.ID?) {
        selectedItem = id
    }

    /// Relit le dossier affiché et ses sous-dossiers dépliés (sans revenir à la racine du favori).
    public func refresh() async {
        await loadVisibleFolders()
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { await search() }
    }

    // MARK: - Signets

    private var bookmarkCreationOptions: URL.BookmarkCreationOptions { securityScoped ? [.withSecurityScope] : [] }
    private var bookmarkResolutionOptions: URL.BookmarkResolutionOptions { securityScoped ? [.withSecurityScope] : [] }

    private func restore() {
        let stored = defaults.array(forKey: Self.defaultsKey) as? [Data] ?? []
        for data in stored {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: bookmarkResolutionOptions, bookmarkDataIsStale: &stale),
                FileManager.default.fileExists(atPath: url.path)
            else { continue }  // dossier disparu : on l'oublie
            let id = UUID()
            let fresh = stale ? (try? url.bookmarkData(options: bookmarkCreationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)) : nil
            bookmarks[id] = fresh ?? data
            favorites.append(Favorite(id: id, url: url))
        }
        save()
    }

    private func save() {
        defaults.set(favorites.compactMap { bookmarks[$0.id] }, forKey: Self.defaultsKey)
    }
}
