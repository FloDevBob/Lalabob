import Foundation

// Édition d'un état lumineux (J14, étape 4c) : changer de type, passer de « Chacun » à « Ensemble ». Valeurs pures : le panneau
// du bas les appelle, `ShowController.setLook` les enregistre (⌘Z).

extension LightLook.Content {
    /// Le type d'un état, tel que le panneau du bas le propose : Couleurs · Alternance · Programme · Sur le son.
    public enum Style: String, CaseIterable, Sendable {
        case colors, alternate, ambiance, fixtureProgram, soundActive

        public var title: String {
            switch self {
            case .colors: "Couleurs"
            case .alternate: "Alternance"
            case .ambiance: "Ambiance"
            case .fixtureProgram: "Programme"
            case .soundActive: "Sur le son"
            }
        }
    }

    public var style: Style {
        switch self {
        case .colors: .colors
        case .alternate: .alternate
        case .fixtureProgram: .fixtureProgram
        case .soundActive: .soundActive
        case .ambiance: .ambiance
        }
    }
}

extension FixtureProfile {
    /// Les types d'état que cet appareil sait jouer (une barre sans programmes n'a pas « Programme »).
    public var supportedLookStyles: [LightLook.Content.Style] {
        var kinds: [LightLook.Content.Style] = [.colors, .alternate]
        if headCount > 0 { kinds.append(.ambiance) }
        if programs != nil { kinds.append(.fixtureProgram) }
        if soundActiveValue != nil { kinds.append(.soundActive) }
        return kinds
    }
}

extension LightLook {
    /// Cet état est jouable sur cet appareil (nombre de projecteurs, programmes, bornes). Sert à refuser une édition invalide.
    public func isValid(for profile: FixtureProfile) -> Bool {
        (try? validate(for: profile)) != nil
    }

    /// Le même état changé de type, en gardant le fondu d'entrée et ce qui se garde (les couleurs d'un état « couleurs »
    /// deviennent celles de l'alternance, et inversement). `nil` si l'appareil ne sait pas jouer ce type.
    public func converted(to style: Content.Style, profile: FixtureProfile) -> LightLook? {
        guard profile.supportedLookStyles.contains(style) else { return nil }
        if content.style == style { return self }
        let heads = max(profile.headCount, 1)
        let new: Content
        switch (content, style) {
        case (.colors(let look), .alternate):
            let lit = look.heads.filter { $0.isOn && $0.intensity > 0 }
            let a = lit.first?.color ?? look.heads.first?.color ?? .white
            var b = lit.dropFirst().first(where: { $0.color != a })?.color ?? a
            if b == a { b = LightColor(hue: a.hue + 180, saturation: 1) }  // un seul ton : son opposé sur la roue
            new = .alternate(AlternateLook(a: a, b: b, every: .beat, switchFade: 0.1, fallbackBPM: 120))
        case (.ambiance(let look), .colors):
            // Les couleurs de l'ambiance à un instant typique, figées.
            let hds = look.heads(at: Self.ambianceSnapshotTime, count: heads).map { HeadLook(isOn: true, color: $0.color, intensity: $0.intensity) }
            new = .colors(ColorsLook(heads: hds, linked: false, strobe: nil))
        case (_, .ambiance): new = .ambiance(AmbianceLook(kind: .fire))
        case (.alternate(let look), .colors):
            let hds = (0..<heads).map { HeadLook(isOn: true, color: $0 % 2 == 0 ? look.a : look.b, intensity: 1) }
            new = .colors(ColorsLook(heads: hds, linked: false, strobe: nil))
        case (_, .colors):
            return LightLook(fadeIn: fadeIn, content: LightLook.uniform(color: .white, intensity: 1, headCount: heads).content)
        case (_, .alternate):
            guard let colors = converted(to: .colors, profile: profile) else { return nil }
            return colors.converted(to: .alternate, profile: profile).map { LightLook(fadeIn: fadeIn, content: $0.content) }
        case (_, .fixtureProgram): new = .fixtureProgram(number: 1, speed: 0.5)
        case (_, .soundActive): new = .soundActive(sensitivity: 0.5)
        }
        return LightLook(fadeIn: fadeIn, content: new)
    }
}

extension LightLook {
    /// L'instant (secondes après le départ) dont on montre une ambiance figée : points du pad, couleur du pad, passage en Couleurs.
    public static let ambianceSnapshotTime = 2.0
}

extension ColorsLook {
    /// Passe de « Chacun » à « Ensemble » (ou l'inverse). En « Ensemble », les quatre projecteurs prennent la couleur et
    /// l'intensité du projecteur `source` (0 = le premier) ; ceux qui étaient allumés ou éteints le restent. Revenir à
    /// « Chacun » ne change aucune couleur.
    public func settingLinked(_ linked: Bool, source: Int = 0) -> ColorsLook {
        var result = self
        result.linked = linked
        guard linked, heads.indices.contains(source) else { return result }
        let reference = heads[source]
        for index in result.heads.indices {
            result.heads[index].color = reference.color
            result.heads[index].intensity = reference.intensity
        }
        return result
    }
}

// MARK: - Couleur du pad d'après sa lumière

extension LightLook {
    /// La couleur qui représente cet état sur son pad : celle du premier projecteur allumé (« Ensemble » : la même pour tous),
    /// ou la couleur A d'une alternance. `nil` pour un programme de la barre ou « sur le son » (la barre choisit ses couleurs).
    public var representativeColor: LightColor? {
        switch content {
        case .colors(let look): (look.heads.first { $0.isOn && $0.intensity > 0 } ?? look.heads.first)?.color
        case .alternate(let look): look.a
        case .ambiance(let look): look.heads(at: Self.ambianceSnapshotTime, count: 4).max { $0.intensity < $1.intensity }?.color
        case .fixtureProgram, .soundActive: nil
        }
    }
}

extension Tint {
    /// La teinte de pad la plus proche d'une couleur de la roue (distance entre les couleurs vives à l'écran).
    public static func nearest(to color: LightColor) -> Tint {
        let target = color.rgb
        func distance(_ other: RGB) -> Double {
            let r = Double(target.red) - Double(other.red), g = Double(target.green) - Double(other.green)
            let b = Double(target.blue) - Double(other.blue)
            return r * r + g * g + b * b
        }
        return Tint.allCases.min { distance($0.spec.vivid) < distance($1.spec.vivid) } ?? .ambre
    }
}
