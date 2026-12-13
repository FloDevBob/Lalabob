import Foundation
import Observation

/// Les spectacles ouverts, retrouvables par l'identifiant de leur document.
///
/// Une deuxième fenêtre d'un spectacle (J34) n'a pas de `ShowController` à elle : elle affiche celui de la fenêtre du
/// document, un seul moteur audio pour les deux. Ce registre fait le lien. Il ne garde que des **références faibles** :
/// une fenêtre miroir ne retient jamais un moteur audio après la fermeture du spectacle.
/// Observable : une fenêtre miroir qui lit `controller(for:)` est prévenue quand le spectacle se ferme.
@MainActor
@Observable
public final class ShowWindowRegistry {
    /// Le registre de l'app.
    public static let shared = ShowWindowRegistry()

    private struct Entry {
        weak var controller: ShowController?
    }

    private var entries: [UUID: Entry] = [:]

    public init() {}

    /// Inscrit le spectacle d'un document (sans effet si c'est déjà lui).
    public func register(_ controller: ShowController, id: UUID) {
        if entries[id]?.controller === controller { return }
        entries[id] = Entry(controller: controller)
    }

    /// Retire un spectacle fermé.
    public func unregister(id: UUID) {
        entries[id] = nil
    }

    /// Le spectacle d'un document, s'il est toujours ouvert.
    public func controller(for id: UUID) -> ShowController? {
        entries[id]?.controller
    }

    /// L'identifiant du document d'un spectacle (pour ouvrir sa deuxième fenêtre).
    public func id(of controller: ShowController) -> UUID? {
        entries.first { $0.value.controller === controller }?.key
    }

    /// Nombre de spectacles ouverts (ceux dont le contrôleur existe encore).
    public var openCount: Int {
        entries.values.filter { $0.controller != nil }.count
    }
}
