import Foundation
import Testing

@testable import LalabobEngine

/// Le registre des spectacles ouverts, qui permet d'ouvrir une deuxième fenêtre d'un même spectacle.
@MainActor
@Suite("Registre des fenêtres de spectacle")
struct ShowWindowRegistryTests {
    private func makeController() -> ShowController {
        ShowController(defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
    }

    @Test func aRegisteredShowIsFoundByItsDocumentID() {
        let registry = ShowWindowRegistry()
        let controller = makeController()
        let id = UUID()
        registry.register(controller, id: id)
        #expect(registry.controller(for: id) === controller)
        #expect(registry.id(of: controller) == id)
        #expect(registry.openCount == 1)
    }

    @Test func anUnknownDocumentHasNoShow() {
        let registry = ShowWindowRegistry()
        #expect(registry.controller(for: UUID()) == nil)
        #expect(registry.id(of: makeController()) == nil)
    }

    @Test func unregisteringForgetsTheShow() {
        let registry = ShowWindowRegistry()
        let controller = makeController()
        let id = UUID()
        registry.register(controller, id: id)
        registry.unregister(id: id)
        #expect(registry.controller(for: id) == nil)
        #expect(registry.openCount == 0)
    }

    @Test func registeringTwiceKeepsOneEntry() {
        let registry = ShowWindowRegistry()
        let controller = makeController()
        let id = UUID()
        registry.register(controller, id: id)
        registry.register(controller, id: id)
        #expect(registry.openCount == 1)
    }

    @Test func twoShowsStayDistinct() {
        let registry = ShowWindowRegistry()
        let first = makeController()
        let second = makeController()
        let a = UUID()
        let b = UUID()
        registry.register(first, id: a)
        registry.register(second, id: b)
        #expect(registry.controller(for: a) === first)
        #expect(registry.controller(for: b) === second)
        #expect(registry.id(of: second) == b)
        #expect(registry.openCount == 2)
    }

    @Test func theRegistryDoesNotKeepAShowAlive() {
        let registry = ShowWindowRegistry()
        let id = UUID()
        var controller: ShowController? = makeController()
        registry.register(controller!, id: id)
        controller = nil
        #expect(registry.controller(for: id) == nil)
        #expect(registry.openCount == 0)
    }
}
