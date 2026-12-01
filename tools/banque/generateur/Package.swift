// swift-tools-version: 6.2
// Écrit un spectacle .lalabob à partir d'un plan JSON (voir tools/banque/plan_spectacle.py), avec le modèle de l'app :
// le fichier passe par Show.validate() et le même encodage que Lalabob.
import PackageDescription

let package = Package(
    name: "GenerateShow",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../../../Packages/LalabobKit")],
    targets: [
        .executableTarget(
            name: "GenerateShow",
            dependencies: [.product(name: "LalabobModel", package: "LalabobKit")]
        )
    ],
    swiftLanguageModes: [.v6]
)
