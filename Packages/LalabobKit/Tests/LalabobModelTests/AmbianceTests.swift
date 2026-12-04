import Foundation
import Testing

@testable import LalabobModel

/// Ambiances lumineuses animées (J14, 04/12/2026) : un état « Ambiance » joue un programme calculé par Lalabob (feu, orage…),
/// où chaque projecteur bouge sans cesse. Le calcul est une fonction du temps : mêmes réglages, même instant = même lumière.
@Suite("Ambiances lumineuses")
struct AmbianceTests {
    let profile = FixtureProfile.chauvet4BarLTBT

    /// Les projecteurs d'une ambiance échantillonnés toutes les 0,1 s pendant `duration` secondes.
    func samples(_ look: AmbianceLook, duration: Double = 20, count: Int = 4) -> [[AmbianceLook.Head]] {
        stride(from: 0.0, to: duration, by: 0.1).map { look.heads(at: $0, count: count) }
    }

    // MARK: - Calcul

    @Test("Chaque ambiance donne un projecteur par projecteur de la barre, couleurs et intensités dans les bornes", arguments: AmbianceKind.allCases)
    func bounds(kind: AmbianceKind) {
        for agitation in [0.0, 0.6, 1.0] {
            let look = AmbianceLook(kind: kind, agitation: agitation)
            for heads in samples(look) {
                #expect(heads.count == 4)
                for head in heads {
                    #expect(head.color.isValid)
                    #expect(head.intensity.isFinite)
                    #expect((0...1).contains(head.intensity))
                }
            }
        }
    }

    @Test("Même ambiance, même instant : même lumière (pas de hasard tiré au sort)", arguments: AmbianceKind.allCases)
    func deterministic(kind: AmbianceKind) {
        let look = AmbianceLook(kind: kind)
        for t in [0.0, 1.3, 7.77, 42.0] { #expect(look.heads(at: t, count: 4) == look.heads(at: t, count: 4)) }
    }

    @Test("Les projecteurs ne sont jamais fixes : chaque ambiance bouge en 20 s", arguments: AmbianceKind.allCases)
    func neverStill(kind: AmbianceKind) {
        let all = samples(AmbianceLook(kind: kind))
        // Pour au moins un projecteur, l'intensité ou la teinte change nettement.
        let moves = (0..<4).map { head -> Double in
            let levels = all.map { $0[head].intensity }, hues = all.map { $0[head].color.hue }
            return (levels.max()! - levels.min()!) + (hues.max()! - hues.min()!) / 360
        }
        #expect(moves.max()! > 0.15)
    }

    @Test("Intensité 0 : tout est éteint", arguments: AmbianceKind.allCases)
    func zeroIntensityIsDark(kind: AmbianceKind) {
        for heads in samples(AmbianceLook(kind: kind, intensity: 0), duration: 5) {
            #expect(heads.allSatisfy { $0.intensity == 0 })
        }
    }

    @Test("Le feu reste dans les rouges et les oranges")
    func fireIsWarm() {
        for heads in samples(AmbianceLook(kind: .fire)) {
            for head in heads { #expect(head.color.hue <= 40 || head.color.hue >= 350) }
        }
    }

    @Test("Le feu vacille chaque projecteur de son côté")
    func fireHeadsIndependent() {
        let all = samples(AmbianceLook(kind: .fire))
        #expect(all.contains { $0[0].intensity != $0[1].intensity })
    }

    @Test("L'orage reste sombre la plupart du temps et lance au moins un éclair blanc en 20 s")
    func stormFlashes() {
        let look = AmbianceLook(kind: .storm, agitation: 1)
        let all = stride(from: 0.0, to: 20, by: 1.0 / 30).map { look.heads(at: $0, count: 4) }  // trames DMX à 30 Hz
        let dark = all.filter { $0.allSatisfy { $0.intensity < 0.3 } }.count
        #expect(Double(dark) / Double(all.count) > 0.7)
        #expect(all.contains { $0.contains { $0.intensity > 0.8 && $0.color.saturation < 0.3 } })
    }

    @Test("La lampe torche n'éclaire vraiment qu'un ou deux projecteurs à la fois")
    func torchIsNarrow() {
        for heads in samples(AmbianceLook(kind: .torch)) {
            #expect(heads.filter { $0.intensity > 0.5 }.count <= 2)
        }
    }

    @Test("Le battement de cœur bat au pouls réglé : 62 par minute à la vitesse 1, deux fois plus vite à 2")
    func heartbeatPulse() {
        func beats(speed: Double) -> Int {
            let look = AmbianceLook(kind: .heartbeat, speed: speed)
            var count = 0, wasHigh = false
            for t in stride(from: 0.0, to: 60, by: 0.01) {
                let high = look.heads(at: t, count: 4)[1].intensity > 0.85  // le 1er coup seul (le 2e monte à ~0,77)
                if high, !wasHigh { count += 1 }
                wasHigh = high
            }
            return count
        }
        #expect((60...64).contains(beats(speed: 1)))
        #expect((120...128).contains(beats(speed: 2)))
    }

    @Test("Le décalage de teinte tourne toutes les couleurs")
    func hueShift() {
        let plain = AmbianceLook(kind: .underwater).heads(at: 3, count: 4)
        let shifted = AmbianceLook(kind: .underwater, hueShift: 40).heads(at: 3, count: 4)
        for (a, b) in zip(plain, shifted) {
            let d = (b.color.hue - a.color.hue + 360).truncatingRemainder(dividingBy: 360)
            #expect(abs(d - 40) < 0.001)
        }
    }

    @Test("Saturation : 100 % garde les couleurs, en baissant elles pâlissent, à 0 % tout est blanc (et bouge encore)", arguments: AmbianceKind.allCases)
    func saturation(kind: AmbianceKind) {
        #expect(AmbianceLook(kind: kind).saturation == 1)
        let full = AmbianceLook(kind: kind), half = AmbianceLook(kind: kind, saturation: 0.5), white = AmbianceLook(kind: kind, saturation: 0)
        for t in [0.5, 3.0, 11.0] {
            let a = full.heads(at: t, count: 4), b = half.heads(at: t, count: 4), w = white.heads(at: t, count: 4)
            for i in 0..<4 {
                #expect(abs(b[i].color.saturation - a[i].color.saturation * 0.5) < 1e-9)
                #expect(w[i].color.saturation == 0)
                #expect(b[i].intensity == a[i].intensity)  // la saturation ne change pas le mouvement
            }
        }
        let levels = stride(from: 0.0, to: 20, by: 0.1).map { white.heads(at: $0, count: 4).map(\.intensity) }
        let moves = (0..<4).map { h in (levels.map { $0[h] }.max() ?? 0) - (levels.map { $0[h] }.min() ?? 0) }
        if kind != .sunset && kind != .dream && kind != .underwater { #expect(moves.max()! > 0.1) }
    }

    @Test("Saturation : relue absente d'un fichier = 100 % ; hors bornes = refusée")
    func saturationFile() throws {
        let json = #"{"kind":"fire","intensity":1,"speed":1,"agitation":0.5,"hueShift":0}"#
        #expect(try JSONDecoder().decode(AmbianceLook.self, from: Data(json.utf8)).saturation == 1)
        let look = AmbianceLook(kind: .storm, saturation: 0.3)
        #expect(try JSONDecoder().decode(AmbianceLook.self, from: JSONEncoder().encode(look)) == look)
        #expect(!LightLook(content: .ambiance(AmbianceLook(kind: .fire, saturation: 1.5))).isValid(for: profile))
        #expect(!LightLook(content: .ambiance(AmbianceLook(kind: .fire, saturation: .nan))).isValid(for: profile))
    }

    @Test("Une barre d'un autre nombre de projecteurs reçoit autant de valeurs")
    func otherHeadCounts() {
        for count in [1, 2, 6] {
            for kind in AmbianceKind.allCases { #expect(AmbianceLook(kind: kind).heads(at: 5, count: count).count == count) }
        }
    }

    // MARK: - Fichier et validation

    @Test("Un état « Ambiance » s'écrit et se relit à l'identique")
    func roundTrip() throws {
        for kind in AmbianceKind.allCases {
            let look = LightLook(fadeIn: 2, content: .ambiance(AmbianceLook(kind: kind, intensity: 0.8, speed: 1.5, agitation: 0.3, hueShift: -20)))
            let data = try JSONEncoder().encode(look)
            #expect(try JSONDecoder().decode(LightLook.self, from: data) == look)
        }
    }

    @Test("Réglages hors bornes ou non numériques : refusés")
    func validation() {
        func valid(_ a: AmbianceLook) -> Bool { LightLook(content: .ambiance(a)).isValid(for: profile) }
        #expect(valid(AmbianceLook(kind: .fire)))
        #expect(!valid(AmbianceLook(kind: .fire, intensity: 1.2)))
        #expect(!valid(AmbianceLook(kind: .fire, intensity: .nan)))
        #expect(!valid(AmbianceLook(kind: .fire, speed: 0.1)))
        #expect(!valid(AmbianceLook(kind: .fire, speed: 4)))
        #expect(!valid(AmbianceLook(kind: .fire, agitation: -0.1)))
        #expect(!valid(AmbianceLook(kind: .fire, hueShift: 90)))
        #expect(!valid(AmbianceLook(kind: .fire, hueShift: .infinity)))
    }

    @Test("Une ambiance inconnue dans un fichier est refusée à la lecture")
    func unknownKind() {
        let json = #"{"fadeIn":1,"content":{"type":"ambiance","ambiance":{"kind":"disco","intensity":1,"speed":1,"agitation":0.5,"hueShift":0}}}"#
        #expect(throws: (any Error).self) { try JSONDecoder().decode(LightLook.self, from: Data(json.utf8)) }
    }

    @Test("Une ambiance demande le format 5 ; sans ambiance, un spectacle DMX reste en format 4")
    func formatVersion() throws {
        #expect(Show.currentFormatVersion == 5)
        var show = Show.new(name: "Veillée")
        show.lighting = LightingSettings(mode: .dmx, rig: DMXRig(address: 50))
        let plain = LightLook.uniform(color: .white, intensity: 1, headCount: 4)
        show.grids[0][GridPosition(column: 6, row: 0)] = Pad.cue(title: "Plein feu", tint: .blanc, cue: LightCue(look: plain))
        #expect(show.requiredFormatVersion == 4)

        show.grids[0][GridPosition(column: 7, row: 0)] = Pad.cue(
            title: "Feu", tint: .orange, cue: LightCue(look: LightLook(content: .ambiance(AmbianceLook(kind: .fire)))))
        #expect(show.requiredFormatVersion == 5)
        try show.validate()
        let text = try #require(String(data: try ShowPackage.encode(show), encoding: .utf8))
        #expect(text.contains("\"formatVersion\" : 5"))
        var expected = show
        expected.formatVersion = 5
        #expect(try ShowPackage.decode(try ShowPackage.encode(show)) == expected)
    }

    // MARK: - Édition et affichage

    @Test("Passer en Ambiance part du feu ; revenir en Couleurs garde les couleurs de l'ambiance, figées")
    func conversions() throws {
        let colors = LightLook.uniform(color: .white, intensity: 1, headCount: 4)
        let ambiance = try #require(colors.converted(to: .ambiance, profile: profile))
        guard case .ambiance(let a) = ambiance.content else { Issue.record("pas une ambiance"); return }
        #expect(a.kind == .fire)
        #expect(ambiance.fadeIn == colors.fadeIn)
        let back = try #require(ambiance.converted(to: .colors, profile: profile))
        guard case .colors(let c) = back.content else { Issue.record("pas des couleurs"); return }
        #expect(c.heads.count == 4)
        #expect(c.heads.allSatisfy { $0.color.hue <= 40 || $0.color.hue >= 350 })
        #expect(back.isValid(for: profile))
    }

    @Test("Le pad résume l'ambiance : 4 points, son nom et « Ambiance »")
    func summaryAndLabel() {
        let look = LightLook(content: .ambiance(AmbianceLook(kind: .storm)))
        let summary = look.summary
        #expect(summary.kind == .ambiance(.storm))
        #expect(summary.dots.count == 4)
        #expect(summary.subtitle == "Ambiance · Orage")
        #expect(look.autoLabel == LightLabel(title: "Orage", subtitle: "Ambiance animée"))
        #expect(look.representativeColor != nil)
    }

    @Test("Chaque ambiance a un nom et des scènes en français")
    func names() {
        #expect(AmbianceKind.allCases.count == 10)
        #expect(AmbianceKind.fire.title == "Feu de cheminée")
        #expect(Set(AmbianceKind.allCases.map(\.title)).count == 10)
        #expect(AmbianceKind.allCases.allSatisfy { !$0.scenes.isEmpty })
    }
}
