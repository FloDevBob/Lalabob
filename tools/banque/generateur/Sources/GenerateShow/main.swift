// Écrit un spectacle .lalabob depuis un plan JSON.
// Usage : swift run GenerateShow <plan.json> <sortie.lalabob>
import Foundation
import LalabobModel

struct PlanPad: Decodable {
    let title: String
    let subtitle: String
    let tint: String
    let led: String
    let file: String
    let path: String
    let loops: Bool
    let gainDB: Double
    let retrigger: String
    let fadeIn: Double?
    let fadeOut: Double?
}

struct PlanColumn: Decodable {
    let name: String
    let slots: [String: PlanPad]
}

struct PlanGrid: Decodable {
    let name: String
    let columns: [PlanColumn]
}

struct Plan: Decodable {
    let name: String
    let grids: [PlanGrid]
    let bank: String
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { fail("Usage : GenerateShow <plan.json> <sortie.lalabob>") }
let plan = try JSONDecoder().decode(Plan.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
let output = URL(fileURLWithPath: arguments[2])
let bank = URL(fileURLWithPath: plan.bank, isDirectory: true)

var grids: [PadGrid] = []
for planGrid in plan.grids {
    var grid = PadGrid.empty(name: planGrid.name)
    for (index, planColumn) in planGrid.columns.enumerated() {
        var column = Column.empty(name: planColumn.name, kind: .audio)
        for (row, pad) in planColumn.slots {
            guard let rowIndex = Int(row), (0..<PadGrid.size).contains(rowIndex) else { fail("Rang invalide : \(row)") }
            guard let tint = Tint(rawValue: pad.tint) else { fail("Teinte inconnue : \(pad.tint)") }
            guard let led = LEDIntensity(rawValue: pad.led) else { fail("Intensité inconnue : \(pad.led)") }
            let clip = AudioClip(
                fileName: pad.file,
                fadeIn: pad.fadeIn,
                fadeOut: pad.fadeOut,
                loops: pad.loops,
                retrigger: pad.retrigger == "stop" ? .stop : .restart,
                gainDB: pad.gainDB
            )
            column.slots[rowIndex] = .sound(
                title: String(pad.title.prefix(80)), subtitle: String(pad.subtitle.prefix(80)), tint: tint, ledIntensity: led, clip: clip)
        }
        grid.columns[index] = column
    }
    for index in PadGrid.defaultLightColumns.sorted() { grid.columns[index].name = "Lumière \(index - 5)" }
    grids.append(grid)
}

let show = Show(name: plan.name, grids: grids)
try show.validate()

// Chemin du son dans la banque, par nom de fichier (les noms sont uniques dans toute la banque).
var sources: [String: URL] = [:]
for grid in plan.grids {
    for column in grid.columns {
        for pad in column.slots.values { sources[pad.file] = bank.appendingPathComponent(pad.path) }
    }
}
var added: [String: FileWrapper] = [:]
for name in show.usedAudioFileNames.sorted() {
    guard let url = sources[name], FileManager.default.fileExists(atPath: url.path) else { fail("Son introuvable : \(name)") }
    added[name] = try FileWrapper(url: url, options: .immediate)
}

let package = try ShowPackage.wrapper(for: show, audio: nil, adding: added)
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
if FileManager.default.fileExists(atPath: output.path) { try FileManager.default.removeItem(at: output) }
try package.write(to: output, options: .atomic, originalContentsURL: nil)

// Relecture comme à l'ouverture dans l'app : décodage, validation, sons présents.
let reread = try ShowPackage.read(try FileWrapper(url: output))
guard reread.show == show, reread.missingAudio.isEmpty else { fail("Relecture différente ou sons manquants : \(reread.missingAudio)") }
let pads = show.grids.flatMap(\.columns).flatMap(\.slots).compactMap { $0 }.count
print("Écrit : \(output.path) — \(show.grids.count) grilles, \(pads) pads, \(reread.audioFileNames.count) sons, format v\(show.formatVersion)")
