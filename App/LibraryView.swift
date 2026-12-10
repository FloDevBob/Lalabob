import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

/// Bibliothèque : recherche, dossiers favoris, arbre du dossier choisi (piste C, 05/12/2026 : sous-dossiers qu'on déplie,
/// « Entrer » pour en faire la racine, fil d'Ariane pour remonter ; recherche dans tous les sous-dossiers). Glisser un son
/// vers un pad.
struct LibraryView: View {
    @Environment(LibraryController.self) private var library
    @Environment(ShowController.self) private var controller
    @Environment(PreviewController.self) private var preview
    @State private var choosingFolder = false
    @State private var previewWaveform: Waveform?

    var body: some View {
        @Bindable var library = library
        VStack(alignment: .leading, spacing: 12) {
            TextField("Rechercher", text: $library.query)
                .textFieldStyle(.roundedBorder)
                .help("Chercher un son par son nom, dans le dossier affiché et tous ses sous-dossiers")
                .task(id: library.query) {
                    try? await Task.sleep(for: .milliseconds(200))  // attendre la fin de la frappe
                    guard !Task.isCancelled else { return }
                    await library.search()
                }

            HStack {
                Text("Favoris").font(.system(size: TextSize.note, weight: .semibold)).foregroundStyle(Surface.textTertiary)
                    .help("Dossiers de sons épinglés")
                Spacer()
                Button("Ajouter un dossier", icon: .plus) { choosingFolder = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Ajouter un dossier de sons")
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(library.favorites) { favorite in
                    favoriteRow(favorite)
                }
                if library.favorites.isEmpty {
                    Text("Ajoutez un dossier de sons avec +.")
                        .font(.system(size: TextSize.body))
                        .foregroundStyle(Surface.textTertiary)
                }
            }

            Divider().overlay(Color.white.opacity(0.06))

            if library.breadcrumb.count > 1 { breadcrumbBar }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(library.rows) { row in
                        switch row.kind {
                        case .folder(let count, let isOpen): folderRow(row, count: count, isOpen: isOpen)
                        case .sound(let item): itemRow(item, depth: row.depth, location: row.location)
                        }
                    }
                    if library.rows.isEmpty, library.currentFavorite != nil {
                        Text(library.query.trimmingCharacters(in: .whitespaces).isEmpty ? "Aucun son dans ce dossier." : "Aucun son trouvé.")
                            .font(.system(size: TextSize.body))
                            .foregroundStyle(Surface.textTertiary)
                            .padding(.horizontal, 8)
                    }
                }
            }

            Text("Glissez un son sur un pad")
                .font(.system(size: TextSize.body))
                .foregroundStyle(Surface.textTertiary)
                .frame(maxWidth: .infinity)

            previewZone
        }
        .padding(14)
        .background(Surface.chrome)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { Task { await library.addFavorite(url) } }
        }
        .task {
            if library.currentFavorite == nil, let first = library.favorites.first { await library.select(first.id) }
        }
    }

    /// Pré-écoute du son sélectionné : bouton lecture, titre, mini forme d'onde avec avancement.
    private var previewZone: some View {
        let item = library.item(withID: library.selectedItem)
        let isPlaying = item.map { preview.playingItem == $0.id } ?? false
        return HStack(spacing: 10) {
            Button {
                if let item { togglePreview(item) }
            } label: {
                (isPlaying ? Icon.stopFill : Icon.playFill).view(size: 20)
                    .frame(width: 42, height: 42)
                    .background(item == nil ? Surface.well : Surface.lightAccent, in: .circle)
                    .foregroundStyle(item == nil ? Surface.textTertiary : Surface.window)
            }
            .buttonStyle(.plain)
            .disabled(item == nil)
            .interactiveCursor(.link, enabled: item != nil)
            .help(item == nil ? "Sélectionnez d'abord un son dans la liste" : isPlaying ? "Arrêter la pré-écoute" : "Pré-écouter (double-clic sur un son : même chose)")
            .accessibilityLabel(isPlaying ? "Arrêter la pré-écoute" : "Pré-écouter")

            VStack(alignment: .leading, spacing: 4) {
                Text(item?.name ?? "Sélectionnez un son")
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(item == nil ? Surface.textTertiary : Surface.textPrimary)
                    .lineLimit(1)
                miniWave(progress: isPlaying ? preview.progress : 0)
            }
        }
        .padding(10)
        .background(Surface.panel, in: .rect(cornerRadius: 12))
        .task(id: library.selectedItem) {
            previewWaveform = nil
            guard let item else { return }
            previewWaveform = try? await WaveformStore.shared.waveform(for: item.url, buckets: 80)
        }
        .task(id: preview.playingItem) {
            while preview.playingItem != nil, !Task.isCancelled {
                preview.refreshProgress()
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
        .onChange(of: controller.isLocked) { if controller.isLocked { preview.stop() } }
        .alert("Pré-écoute impossible", isPresented: Binding(get: { preview.error != nil }, set: { if !$0 { preview.dismissError() } })) {
            Button("OK") { preview.dismissError() }
        } message: {
            Text(preview.error ?? "")
        }
    }

    private func miniWave(progress: Double) -> some View {
        Canvas { context, size in
            guard let peaks = previewWaveform?.peaks, !peaks.isEmpty else {
                context.fill(Path(CGRect(x: 0, y: size.height / 2 - 0.5, width: size.width, height: 1)), with: .color(Surface.textTertiary.opacity(0.4)))
                return
            }
            let barWidth = size.width / CGFloat(peaks.count)
            for (index, peak) in peaks.enumerated() {
                let half = max(CGFloat(min(peak, 1)) * size.height / 2, 0.5)
                let played = Double(index) / Double(peaks.count) < progress
                context.fill(
                    Path(CGRect(x: CGFloat(index) * barWidth, y: size.height / 2 - half, width: max(barWidth - 0.6, 0.5), height: half * 2)),
                    with: .color(played ? Surface.lightAccent : Surface.textTertiary.opacity(0.7)))
            }
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }

    private func togglePreview(_ item: AudioLibraryItem) {
        preview.toggle(item, deviceUID: controller.selectedOutputUID, isLocked: controller.isLocked)
    }

    private func favoriteRow(_ favorite: LibraryController.Favorite) -> some View {
        let isCurrent = library.currentFavorite == favorite.id
        return Button {
            Task { await library.select(favorite.id) }
        } label: {
            Label { Text(favorite.name) } icon: { Icon.folder.view(size: 15) }
                .font(.system(size: TextSize.label))
                .foregroundStyle(isCurrent ? Surface.textPrimary : Surface.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(isCurrent ? Surface.panel : .clear, in: .rect(cornerRadius: 8))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(enabled: !isCurrent)
        .interactiveCursor(.link)
        .help("Afficher les sons de ce dossier · clic droit : retirer des favoris")
        .contextMenu {
            Button("Retirer des favoris", role: .destructive) { library.removeFavorite(favorite.id) }
        }
    }

    /// Décalage d'une ligne selon sa profondeur : 12 pt par niveau, plafonné au 4ᵉ pour que le nom reste lisible dans la
    /// colonne étroite (plus profond, « Entrer » donne toute la largeur).
    private func indent(_ depth: Int) -> CGFloat { CGFloat(min(depth, 4)) * 12 }

    /// Fil d'Ariane : du favori au dossier affiché ; chaque étape se clique pour remonter. Trop long, le milieu devient « … ».
    private var breadcrumbBar: some View {
        let crumbs = library.breadcrumb
        let shown: [URL?] = crumbs.count > 3 ? [crumbs[0], nil, crumbs[crumbs.count - 2], crumbs[crumbs.count - 1]] : crumbs
        return HStack(spacing: 4) {
            Button {
                Task { await library.goToCrumb(crumbs[crumbs.count - 2]) }
            } label: {
                Chevron()
                    .stroke(Surface.textSecondary, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 7, height: 4)
                    .rotationEffect(.degrees(90))
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight(cornerRadius: 5)
            .interactiveCursor(.link)
            .help("Remonter d'un dossier")
            .accessibilityLabel("Remonter d'un dossier")
            ForEach(Array(shown.enumerated()), id: \.offset) { index, crumb in
                if index > 0 { Text("›").font(.system(size: TextSize.note)).foregroundStyle(Surface.textTertiary) }
                if let crumb {
                    let isLast = index == shown.count - 1
                    Button(crumb.lastPathComponent) { Task { await library.goToCrumb(crumb) } }
                        .buttonStyle(.plain)
                        .font(.system(size: TextSize.body, weight: isLast ? .semibold : .regular))
                        .foregroundStyle(isLast ? Surface.textPrimary : Surface.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(isLast ? 1 : 0)
                        .interactiveCursor(.link, enabled: !isLast)
                        .disabled(isLast)
                        .help(isLast ? crumb.path(percentEncoded: false) : "Revenir à « \(crumb.lastPathComponent) »")
                } else {
                    Text("…").font(.system(size: TextSize.body)).foregroundStyle(Surface.textTertiary)
                        .help(crumbs.dropFirst().dropLast(2).map(\.lastPathComponent).joined(separator: " › "))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(height: 22)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dossier affiché : " + crumbs.map(\.lastPathComponent).joined(separator: ", "))
    }

    /// Un sous-dossier : clic = le déplier ou le replier ; « Entrer » (flèche à droite, double-clic) = en faire la racine.
    private func folderRow(_ row: LibraryRow, count: Int, isOpen: Bool) -> some View {
        HStack(spacing: 6) {
            Chevron()
                .stroke(Surface.textTertiary, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 7, height: 4)
                .rotationEffect(.degrees(isOpen ? 0 : -90))
                .frame(width: 10)
                .accessibilityHidden(true)
            Icon.folder.view(size: 15).foregroundStyle(Surface.textSecondary)
            Text(row.name)
                .font(.system(size: TextSize.label, weight: isOpen ? .semibold : .regular))
                .foregroundStyle(Surface.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if count > 0 {
                Text("\(count)").font(Typography.mono).foregroundStyle(Surface.textTertiary)
                    .help("\(count) son\(count > 1 ? "s" : "") dans ce dossier (sans ses sous-dossiers)")
            }
            Button {
                Task { await library.enterFolder(row.url) }
            } label: {
                Chevron()
                    .stroke(Surface.textSecondary, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 7, height: 4)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight(cornerRadius: 5)
            .interactiveCursor(.link)
            .help("Entrer dans « \(row.name) » (double-clic : même chose)")
            .accessibilityLabel("Entrer dans \(row.name)")
        }
        .padding(.leading, 8 + indent(row.depth))
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .contentShape(.rect)
        .hoverHighlight()
        .interactiveCursor(.link)
        .help(row.url.path(percentEncoded: false))
        .onTapGesture(count: 2) { Task { await library.enterFolder(row.url) } }
        .onTapGesture { Task { await library.toggleFolder(row.url) } }
        .contextMenu {
            Button(isOpen ? "Replier" : "Déplier") { Task { await library.toggleFolder(row.url) } }
            Button("Entrer dans ce dossier") { Task { await library.enterFolder(row.url) } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Dossier \(row.name)")
        .accessibilityValue(isOpen ? "déplié" : "replié")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Entrer dans ce dossier") { Task { await library.enterFolder(row.url) } }
    }

    private func itemRow(_ item: AudioLibraryItem, depth: Int = 0, location: String? = nil) -> some View {
        let isSelected = library.selectedItem == item.id
        return HStack(spacing: 8) {
            Icon.wave.view(size: 15)
                .foregroundStyle(Surface.lightAccent.opacity(0.8))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: TextSize.label))
                    .foregroundStyle(Surface.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let location {
                    Text(location)
                        .font(.system(size: TextSize.note))
                        .foregroundStyle(Surface.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            Spacer(minLength: 4)
            if controller.usesAudioFile(named: item.name) {
                Circle().fill(Tint.turquoise.vividColor).frame(width: 6, height: 6)
                    .accessibilityLabel("Déjà sur la grille")
            }
            Text(item.duration.map(AudioLibrary.formatDuration) ?? "—")
                .font(Typography.mono)
                .foregroundStyle(Surface.textTertiary)
        }
        .padding(.leading, 8 + indent(depth))
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .background(isSelected ? Surface.panel : .clear, in: .rect(cornerRadius: 8))
        .overlay {
            if isSelected { RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18)) }
        }
        .contentShape(.rect)
        .hoverHighlight(enabled: !isSelected)
        .help("Clic : sélectionner · Double-clic : pré-écouter · Glisser vers un pad pour l'utiliser")
        .onTapGesture(count: 2) {
            library.selectItem(item.id)
            togglePreview(item)
        }
        .onTapGesture { library.selectItem(item.id) }
        .onDrag {
            library.selectItem(item.id)
            return NSItemProvider(object: item.url as NSURL)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
