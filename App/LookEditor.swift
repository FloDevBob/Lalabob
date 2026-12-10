import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

// Panneau du bas d'un pad lumière en mode Projecteurs (J14, étape 4c) : la bande du haut (Essayer, titre, fondu d'entrée,
// nouvel appui, couleur du pad) et la bande du bas (type de l'état, puis ses réglages). Maquette : planches « Inspecteur »,
// « InspEnsemble », « InspAlternance », « InspProgramme », « InspSon » (plan J14).

extension Color {
    /// La couleur de la roue telle qu'on la voit à l'écran (pleine intensité).
    init(light: LightColor) {
        let rgb = light.rgb
        self.init(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

// MARK: - Bande du haut

struct DMXLightHeader: View {
    @Environment(ShowController.self) private var controller
    @Environment(DMXSession.self) private var dmx
    let position: GridPosition
    let pad: Pad
    /// Pad son et lumière : revenir aux réglages du son (bouton « ‹ Son » en tête de bande).
    var onBackToSound: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            if let onBackToSound {
                Button {
                    onBackToSound()
                } label: {
                    HStack(spacing: 3) {
                        Text("‹").fontWeight(.semibold)
                        Text("Son")
                    }
                }
                .controlSize(.small)
                .help("Revenir aux réglages du son de ce pad")
                .accessibilityLabel("Revenir au son")
                Text("Lumière")
                    .font(.system(size: TextSize.caption, weight: .semibold))
                    .foregroundStyle(Surface.lightAccent)
                HeaderDivider()
            }
            TitleFields(position: position, pad: pad)
            Spacer(minLength: 8)
            Button("Essayer", icon: .spotlight, size: 12) { controller.testCue(at: position) }
                .buttonStyle(.borderedProminent)
                .tint(Surface.lightAccent)
                .foregroundStyle(Surface.window)
                .controlSize(.small)
                .help("Joue cet état sur les projecteurs, comme un appui sur le pad")
            HeaderDivider()
            previewToggle
            fadeStepper
            retriggerMenu
            HeaderDivider()
            ColorPopoverButton(position: position, pad: pad)
            PadActionsMenu(position: position, hasPad: true)
        }
        .padding(.horizontal, 14)
    }

    /// « Aperçu sur la barre » : chaque réglage se voit tout de suite sur les projecteurs (jamais verrouillé).
    private var previewToggle: some View {
        @Bindable var dmx = dmx
        return HStack(spacing: 5) {
            Text("Aperçu").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
            Toggle("Aperçu sur la barre", isOn: $dmx.isLivePreviewEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .help("Aperçu sur la barre : chaque réglage s'applique tout de suite aux projecteurs, sans fondu. En quittant le pad, la barre revient à la lumière d'avant.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Aperçu sur la barre")
    }

    private var fadeIn: Double { controller.effectiveLook(at: position)?.fadeIn ?? LightLook.defaultFadeIn }

    private var fadeStepper: some View {
        HStack(spacing: 4) {
            Text("Fondu").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
            stepButton("−", delta: -0.5, help: "Fondu plus court")
            Text(String(format: "%.1f s", fadeIn))
                .font(Typography.mono)
                .frame(minWidth: 40)
                .foregroundStyle(Surface.textSecondary)
            stepButton("+", delta: 0.5, help: "Fondu plus long")
        }
        .disabled(controller.isLocked)
        .help("Durée du fondu depuis la lumière en cours quand ce pad est joué")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fondu d'entrée")
    }

    private func stepButton(_ title: String, delta: Double, help: String) -> some View {
        Button(title) {
            guard var look = controller.effectiveLook(at: position) else { return }
            let range = LightLook.fadeInRange
            look.fadeIn = min(max((fadeIn + delta).rounded(toPlaces: 1), range.lowerBound), range.upperBound)
            controller.setLook(at: position, to: look)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .help(help)
    }

    private var retriggerMenu: some View {
        HStack(spacing: 6) {
            Text("Nouvel appui").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary).lineLimit(1)
            Picker(
                "Nouvel appui",
                selection: Binding(
                    get: { pad.lightRetrigger }, set: { controller.setLightRetrigger(at: position, to: $0) })
            ) {
                Text("Laisse allumé").tag(LightRetrigger.turnOnOnly)
                Text("Allume ou éteint").tag(LightRetrigger.toggle)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 130)
            .disabled(controller.isLocked)
            .help("Si on rejoue ce pad pendant qu'il éclaire : le laisser allumé, ou l'éteindre en fondu")
        }
        .fixedSize()
    }
}

extension Double {
    fileprivate func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10.0, Double(places))
        return (self * factor).rounded() / factor
    }
}

// MARK: - Bande du bas

struct DMXLookPanel: View {
    @Environment(ShowController.self) private var controller
    let position: GridPosition
    let pad: Pad

    /// État en cours de réglage (pendant un glissé) : il n'entre dans le spectacle — et dans ⌘Z — qu'au relâchement.
    @State private var draft: LightLook?

    private var profile: FixtureProfile { controller.show.lighting.rig.profile }
    private var look: LightLook { draft ?? controller.effectiveLook(at: position) ?? LightLook.uniform(color: .white, intensity: 1, headCount: profile.headCount) }

    // Disposition « piste 3 » (04/12/2026, maquette https://claude.ai/artifact/LFjxH8hybvNxiqHmVCzgbq, page « Piste 3 · tous les
    // types ») : à gauche ce que joue le pad, en grand ; au centre le type et ses choix ; à droite ses réglages, alignés.
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            LookPreview(look: look, headCount: profile.headCount, address: controller.show.lighting.rig.address)
                .frame(width: 250)
                .frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 12) {
                    typeSelector
                    if case .colors(let colors) = look.content { linkedSelector(colors) }
                }
                center
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            settings
                .frame(width: 360)
                .frame(maxHeight: .infinity)
                .background(Surface.well, in: .rect(cornerRadius: 12))
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .disabled(controller.isLocked)
        .id(pad.id)
        .onChange(of: pad.id) { draft = nil }
        .onDisappear { controller.endLookPreview() }  // on quitte le pad : la barre revient à la lumière d'avant
    }

    // MARK: Modifications

    /// Modifie l'état : tout de suite dans le spectacle (clic), ou en brouillon tant qu'on glisse (`final: false`).
    private func edit(final: Bool = true, _ change: (inout LightLook) -> Void) {
        var updated = look
        change(&updated)
        if final {
            draft = nil
            controller.setLook(at: position, to: updated)
        } else {
            draft = updated
            controller.previewLook(at: position, updated)  // le glissé se voit tout de suite sur la barre
        }
    }

    private func commitDraft() {
        guard let draft else { return }
        self.draft = nil
        controller.setLook(at: position, to: draft)
    }

    /// Un curseur dont le glissé reste un brouillon, validé au relâchement.
    private func slider(_ value: Double, in range: ClosedRange<Double> = 0...1, label: String, set: @escaping (inout LightLook, Double) -> Void) -> some View {
        Slider(
            value: Binding(get: { value }, set: { new in edit(final: false) { set(&$0, new) } }), in: range,
            onEditingChanged: { editing in if !editing { commitDraft() } }
        )
        .controlSize(.small)
        .accessibilityLabel(label)
    }

    /// Une ligne de réglage : nom (colonne fixe), commande, valeur (alignée à droite, police à chasse fixe).
    private func settingRow(_ title: String, _ value: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: TextSize.body)).foregroundStyle(Surface.textSecondary).lineLimit(1).frame(width: 66, alignment: .leading)
            control()
            if let value {
                Text(value).font(Typography.mono).foregroundStyle(Surface.textPrimary).lineLimit(1).frame(width: 46, alignment: .trailing)
            }
        }
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) %" }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: TextSize.note)).foregroundStyle(Surface.textTertiary).fixedSize(horizontal: false, vertical: true)
    }

    /// Carte des réglages (à droite) : ses lignes centrées en hauteur.
    private func settingsCard(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) { rows() }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Type

    private var typeSelector: some View {
        HStack(spacing: 2) {
            ForEach(profile.supportedLookStyles, id: \.self) { style in
                let selected = look.content.style == style
                Button {
                    controller.setLookStyle(at: position, to: style)
                } label: {
                    Text(style.title)
                        .font(.system(size: TextSize.body, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(selected ? Surface.lightAccent.opacity(0.18) : Color.clear, in: .rect(cornerRadius: 6))
                        .foregroundStyle(selected ? Surface.lightAccent : Surface.textSecondary)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .interactiveCursor(.link)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background(Surface.well, in: .rect(cornerRadius: 9))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Type de lumière")
    }

    private func linkedSelector(_ colors: ColorsLook) -> some View {
        Picker(
            "Réglage",
            selection: Binding(
                get: { colors.linked },
                set: { linked in
                    // Vers « Ensemble » : les quatre prennent la couleur du premier projecteur allumé.
                    let source = colors.heads.firstIndex { $0.isOn } ?? 0
                    updateColors { $0 = $0.settingLinked(linked, source: source) }
                })
        ) {
            Text("Chacun").tag(false)
            Text("Ensemble").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
        .help("Chacun : une couleur par projecteur. Ensemble : la même couleur et la même intensité pour tous.")
    }

    // MARK: Centre et réglages selon le type

    @ViewBuilder
    private var center: some View {
        switch look.content {
        case .colors(let colors): colorsCenter(colors)
        case .alternate(let alternate): alternateCenter(alternate)
        case .ambiance(let ambiance): ambianceCenter(ambiance)
        case .fixtureProgram(let number, let speed): programCenter(number: number, speed: speed)
        case .soundActive: soundCenter
        }
    }

    @ViewBuilder
    private var settings: some View {
        switch look.content {
        case .colors(let colors): colorsSettings(colors)
        case .alternate(let alternate): alternateSettings(alternate)
        case .ambiance(let ambiance): ambianceSettings(ambiance)
        case .fixtureProgram(let number, let speed): programSettings(number: number, speed: speed)
        case .soundActive(let sensitivity): soundSettings(sensitivity)
        }
    }

    // MARK: Couleurs

    private func updateColors(final: Bool = true, _ change: @escaping (inout ColorsLook) -> Void) {
        edit(final: final) { look in
            guard case .colors(var colors) = look.content else { return }
            change(&colors)
            look.content = .colors(colors)
        }
    }

    private func colorsCenter(_ colors: ColorsLook) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if colors.linked {
                linkedCard(colors)
            } else {
                ForEach(colors.heads.indices, id: \.self) { index in headCard(index, colors.heads[index]) }
            }
            favoriteColors(colors)
        }
    }

    private func headCard(_ index: Int, _ head: HeadLook) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("Proj. \(index + 1)").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
                Spacer(minLength: 2)
                Toggle("Allumé", isOn: Binding(get: { head.isOn }, set: { on in updateColors { $0.heads[index].isOn = on } }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .help("Allumer ou éteindre le projecteur \(index + 1) dans cet état")
            }
            ColorSwatchButton(color: head.color, label: "Couleur du projecteur \(index + 1)") { color, final in
                updateColors(final: final) { $0.heads[index].color = color }
            }
            .opacity(head.isOn ? 1 : 0.45)
        }
        .padding(7)
        .frame(width: 92)
        .background(Surface.well, in: .rect(cornerRadius: 10))
    }

    private func linkedCard(_ colors: ColorsLook) -> some View {
        let first = colors.heads.first ?? HeadLook(isOn: true, color: .white, intensity: 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Les \(colors.heads.count) projecteurs").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
            HStack(spacing: 8) {
                ColorSwatchButton(color: first.color, label: "Couleur des projecteurs") { color, final in
                    updateColors(final: final) { colors in colors.heads.indices.forEach { colors.heads[$0].color = color } }
                }
                ForEach(colors.heads.indices, id: \.self) { index in
                    let on = colors.heads[index].isOn
                    Button("\(index + 1)") { updateColors { $0.heads[index].isOn.toggle() } }
                        .buttonStyle(.plain)
                        .font(.system(size: TextSize.note, weight: .bold, design: .rounded))
                        .frame(width: 22, height: 22)
                        .background(on ? Surface.lightAccent : Color.white.opacity(0.08), in: .circle)
                        .foregroundStyle(on ? Surface.window : Surface.textSecondary)
                        .interactiveCursor(.link)
                        .help("Projecteur \(index + 1) : \(on ? "allumé" : "éteint")")
                        .accessibilityLabel("Projecteur \(index + 1)")
                        .accessibilityValue(on ? "allumé" : "éteint")
                }
            }
        }
        .padding(7)
        .background(Surface.well, in: .rect(cornerRadius: 10))
    }

    /// Les couleurs du spectacle : un clic les donne aux projecteurs allumés de cet état.
    @ViewBuilder
    private func favoriteColors(_ colors: ColorsLook) -> some View {
        let favorites = controller.show.lighting.rig.favoriteColors
        if !favorites.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text("Couleurs du spectacle").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(16), spacing: 4), count: 6), alignment: .leading, spacing: 4) {
                    ForEach(Array(favorites.enumerated()), id: \.offset) { _, favorite in
                        Button {
                            updateColors { colors in
                                for index in colors.heads.indices where colors.heads[index].isOn || colors.linked {
                                    colors.heads[index].color = favorite
                                }
                            }
                        } label: {
                            RoundedRectangle(cornerRadius: 4).fill(Color(light: favorite)).frame(width: 16, height: 16)
                                .overlay { RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.2), lineWidth: 1) }
                        }
                        .buttonStyle(.plain)
                        .interactiveCursor(.link)
                        .help("Donner cette couleur aux projecteurs allumés")
                        .accessibilityLabel("Couleur du spectacle")
                    }
                }
                .frame(width: 116, alignment: .leading)
            }
            .padding(.top, 2)
        }
    }

    private func colorsSettings(_ colors: ColorsLook) -> some View {
        settingsCard {
            if colors.linked {
                let first = colors.heads.first?.intensity ?? 1
                settingRow("Intensité", percent(first)) {
                    slider(first, label: "Intensité") { look, value in
                        guard case .colors(var colors) = look.content else { return }
                        colors.heads.indices.forEach { colors.heads[$0].intensity = value }
                        look.content = .colors(colors)
                    }
                }
            } else {
                ForEach(colors.heads.indices, id: \.self) { index in
                    let head = colors.heads[index]
                    settingRow("Proj. \(index + 1)", head.isOn ? percent(head.intensity) : "—") {
                        slider(head.intensity, label: "Intensité du projecteur \(index + 1)") { look, value in
                            guard case .colors(var colors) = look.content else { return }
                            colors.heads[index].intensity = value
                            look.content = .colors(colors)
                        }
                    }
                    .opacity(head.isOn ? 1 : 0.4)
                }
            }
            settingRow("Strobo", colors.strobe.map(percent)) {
                Toggle(
                    "Strobo",
                    isOn: Binding(get: { colors.strobe != nil }, set: { on in updateColors { $0.strobe = on ? 0.3 : nil } })
                )
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .help("Faire clignoter la barre (arrêté par défaut, jamais déclenché par erreur)")
                if let strobe = colors.strobe {
                    slider(strobe, label: "Vitesse du strobo") { look, value in
                        guard case .colors(var colors) = look.content else { return }
                        colors.strobe = max(value, 0.01)
                        look.content = .colors(colors)
                    }
                } else {
                    Text("Arrêté").font(.system(size: TextSize.note)).foregroundStyle(Surface.textTertiary)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: Alternance

    private func updateAlternate(final: Bool = true, _ change: @escaping (inout AlternateLook) -> Void) {
        edit(final: final) { look in
            guard case .alternate(var alternate) = look.content else { return }
            change(&alternate)
            look.content = .alternate(alternate)
        }
    }

    private func alternateCenter(_ alternate: AlternateLook) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .bottom, spacing: 10) {
                colorChoice("Couleur A · projecteurs 1 et 3", alternate.a) { color, final in updateAlternate(final: final) { $0.a = color } }
                Button {
                    updateAlternate { swap(&$0.a, &$0.b) }
                } label: {
                    Text("⇄").font(.system(size: TextSize.label, weight: .semibold)).frame(width: 30, height: 24)
                }
                .controlSize(.small)
                .help("Échanger les couleurs A et B")
                .accessibilityLabel("Échanger A et B")
                colorChoice("Couleur B · projecteurs 2 et 4", alternate.b) { color, final in updateAlternate(final: final) { $0.b = color } }
            }
            TempoLine(fallbackBPM: alternate.fallbackBPM)
        }
    }

    private func colorChoice(_ title: String, _ color: LightColor, onChange: @escaping (LightColor, Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
            ColorSwatchButton(color: color, label: title, width: 120, onChange: onChange)
        }
    }

    private func alternateSettings(_ alternate: AlternateLook) -> some View {
        settingsCard {
            settingRow("Bascule") {
                Picker(
                    "Bascule",
                    selection: Binding(get: { alternate.every }, set: { value in updateAlternate { $0.every = value } })
                ) {
                    Text("1 temps").tag(AlternateLook.Interval.beat)
                    Text("2 temps").tag(AlternateLook.Interval.twoBeats)
                    Text("1 mesure").tag(AlternateLook.Interval.bar)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }
            settingRow("Fondu", alternate.switchFade == 0 ? "net" : String(format: "%.2f s", alternate.switchFade).replacingOccurrences(of: ".", with: ",")) {
                slider(alternate.switchFade, in: 0...0.5, label: "Fondu à la bascule") { look, value in
                    guard case .alternate(var alternate) = look.content else { return }
                    alternate.switchFade = value
                    look.content = .alternate(alternate)
                }
            }
            settingRow("Repli") {
                Stepper(
                    value: Binding(get: { alternate.fallbackBPM }, set: { value in updateAlternate { $0.fallbackBPM = value } }),
                    in: 40...240, step: 1
                ) {
                    Text("\(Int(alternate.fallbackBPM.rounded())) BPM").font(Typography.mono)
                }
                .controlSize(.small)
                .help("Tempo utilisé quand aucun son rythmé ne joue")
                Text("sans son rythmé").font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary)
            }
        }
    }

    // MARK: Ambiance

    private func updateAmbiance(_ change: @escaping (inout AmbianceLook, Double) -> Void) -> (inout LightLook, Double) -> Void {
        { look, value in
            guard case .ambiance(var current) = look.content else { return }
            change(&current, value)
            look.content = .ambiance(current)
        }
    }

    private func setAmbianceKind(_ kind: AmbianceKind) {
        edit { look in
            guard case .ambiance(var current) = look.content else { return }
            current.kind = kind
            look.content = .ambiance(current)
        }
    }

    private func ambianceCenter(_ ambiance: AmbianceLook) -> some View {
        let all = AmbianceKind.allCases
        let index = all.firstIndex(of: ambiance.kind) ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Picker("Ambiance", selection: Binding(get: { ambiance.kind }, set: { setAmbianceKind($0) })) {
                    ForEach(all, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .controlSize(.regular)
                .frame(width: 220)
                .help("Choisir l'ambiance : les projecteurs bougent sans cesse, chacun de son côté")
                Button { setAmbianceKind(all[(index + all.count - 1) % all.count]) } label: { Text("‹").frame(width: 14) }
                    .help("Ambiance précédente (l'aperçu suit sur la barre)")
                    .accessibilityLabel("Ambiance précédente")
                Button { setAmbianceKind(all[(index + 1) % all.count]) } label: { Text("›").frame(width: 14) }
                    .help("Ambiance suivante (l'aperçu suit sur la barre)")
                    .accessibilityLabel("Ambiance suivante")
            }
            (Text(ambiance.kind.summary + " ").foregroundColor(Surface.textTertiary)
                + Text("Pour : " + ambiance.kind.scenes + ".").foregroundColor(Surface.textSecondary))
                .font(.system(size: TextSize.body))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ambianceSettings(_ ambiance: AmbianceLook) -> some View {
        let shift = Int(ambiance.hueShift.rounded())
        return ZStack(alignment: .topTrailing) {
            settingsCard {
                settingRow("Intensité", percent(ambiance.intensity)) {
                    slider(ambiance.intensity, label: "Intensité de l'ambiance", set: updateAmbiance { $0.intensity = $1 })
                }
                settingRow("Saturation", percent(ambiance.saturation)) {
                    slider(ambiance.saturation, label: "Saturation de l'ambiance", set: updateAmbiance { $0.saturation = $1 })
                }
                .help("100 % : les couleurs de l'ambiance ; en baissant, elles pâlissent ; 0 % : blanc (le mouvement reste)")
                settingRow("Vitesse", "×" + String(format: "%.2f", ambiance.speed).replacingOccurrences(of: ".", with: ",")) {
                    slider(ambiance.speed, in: AmbianceLook.speedRange, label: "Vitesse de l'ambiance", set: updateAmbiance { $0.speed = $1 })
                }
                settingRow("Agitation", percent(ambiance.agitation)) {
                    slider(ambiance.agitation, label: "Agitation de l'ambiance", set: updateAmbiance { $0.agitation = $1 })
                }
                settingRow("Teinte", "\(shift > 0 ? "+" : "")\(shift)°") {
                    slider(ambiance.hueShift, in: AmbianceLook.hueShiftRange, label: "Décalage de teinte", set: updateAmbiance { $0.hueShift = $1 })
                }
            }
            .padding(.trailing, 18)
            Button { edit { $0.content = .ambiance(AmbianceLook(kind: ambiance.kind)) } } label: {
                Text("↺").font(.system(size: TextSize.label, weight: .semibold)).frame(width: 20, height: 20).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Surface.textSecondary)
            .hoverHighlight(cornerRadius: 5)
            .interactiveCursor(.link)
            .padding(4)
            .help("Réglages d'origine : intensité, saturation, vitesse, agitation et teinte")
            .accessibilityLabel("Réglages d'origine")
        }
    }

    // MARK: Programme de la barre

    private func programCenter(number: Int, speed: Double) -> some View {
        let count = profile.programs?.count ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 5), count: 6), alignment: .leading, spacing: 5) {
                ForEach(1...max(count, 1), id: \.self) { index in
                    let selected = index == number
                    Button {
                        edit { $0.content = .fixtureProgram(number: index, speed: speed) }
                    } label: {
                        Text("\(index)")
                            .font(.system(size: TextSize.body, weight: .semibold, design: .rounded))
                            .frame(width: 56, height: 26)
                            .background(selected ? Surface.lightAccent.opacity(0.18) : Surface.well, in: .rect(cornerRadius: 7))
                            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Surface.lightAccent : .clear, lineWidth: 1.5) }
                            .foregroundStyle(selected ? Surface.lightAccent : Surface.textSecondary)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .interactiveCursor(.link)
                    .accessibilityLabel("Programme \(index)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            note("Programme \(number) de la barre : c'est la barre qui choisit ses couleurs et ses enchaînements.")
        }
    }

    private func programSettings(number: Int, speed: Double) -> some View {
        settingsCard {
            settingRow("Vitesse", percent(speed)) {
                slider(speed, label: "Vitesse du programme") { look, value in look.content = .fixtureProgram(number: number, speed: value) }
            }
            note("L'intensité suit le fader Général. Le strobo et les couleurs ne se règlent pas : ils viennent du programme.")
        }
    }

    // MARK: Sur le son

    private var soundCenter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("La barre écoute la salle avec son propre micro et change de couleur sur les coups forts (musique, rires, applaudissements).")
                .font(.system(size: TextSize.body))
                .foregroundStyle(Surface.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 560, alignment: .leading)
            note("Lalabob n'entend pas ce micro : la barre réagit seule, l'aperçu ne peut que l'annoncer.")
        }
    }

    private func soundSettings(_ sensitivity: Double) -> some View {
        settingsCard {
            settingRow("Sensibilité", percent(sensitivity)) {
                slider(sensitivity, label: "Sensibilité au son") { look, value in look.content = .soundActive(sensitivity: value) }
            }
            note("Plus haut : réagit aux sons faibles. L'intensité suit le fader Général.")
        }
    }
}

// MARK: - Aperçu du pad

/// Ce que joue le pad, en grand (à gauche du panneau) : ses projecteurs à leur couleur et leur intensité, calculés à partir de
/// son état (une ambiance bouge, une alternance bascule à son tempo de repli, un strobo clignote). Un programme ou « sur le
/// son » : la barre choisit elle-même ses couleurs, l'aperçu l'annonce.
struct LookPreview: View {
    let look: LightLook
    let headCount: Int
    let address: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var origin = Date()

    var body: some View {
        VStack(spacing: 10) {
            Text("CE PAD").font(.system(size: TextSize.caption, weight: .semibold)).tracking(0.6).foregroundStyle(Surface.textTertiary)
            switch look.content {
            case .fixtureProgram(let number, _):
                rainbow
                caption("Programme \(number) · couleurs de la barre")
            case .soundActive:
                rainbow.opacity(0.7)
                caption("Suit le micro de la barre")
            default:
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { context in
                    lamps(at: context.date.timeIntervalSince(origin))
                }
                caption("Adresse \(address)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.035, blue: 0.045), in: .rect(cornerRadius: 12))
        .overlay { HairlineBorder(RoundedRectangle(cornerRadius: 12), opacity: 0.06) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aperçu du pad")
        .accessibilityValue(look.summary.subtitle)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: TextSize.note)).foregroundStyle(Surface.textTertiary).lineLimit(1)
    }

    private var rainbow: some View {
        Capsule()
            .fill(LinearGradient(colors: [.red, .yellow, .green, .blue, .purple], startPoint: .leading, endPoint: .trailing))
            .frame(width: 174, height: 30)
            .opacity(0.85)
    }

    /// Les projecteurs `t` secondes après l'ouverture de l'aperçu.
    private func lamps(at t: Double) -> some View {
        let heads: [(LightColor, Double)]
        switch look.content {
        case .colors(let colors):
            // Strobo : la moitié du temps éteint, de 2 à 20 éclairs par seconde selon la vitesse.
            let flashOn = colors.strobe.map { (t * (2 + 18 * $0)).truncatingRemainder(dividingBy: 1) < 0.5 } ?? true
            heads = colors.heads.map { ($0.color, $0.isOn && flashOn ? $0.intensity : 0) }
        case .alternate(let alternate):
            let beats: Double = switch alternate.every {
            case .beat: 1
            case .twoBeats: 2
            case .bar: 4
            }
            let swapped = Int((t * alternate.fallbackBPM / 60 / beats).rounded(.down)) % 2 == 1
            heads = (0..<headCount).map { index in ((index % 2 == 0) != swapped ? alternate.a : alternate.b, 1) }
        case .ambiance(let ambiance):
            heads = ambiance.heads(at: t, count: headCount).map { ($0.color, $0.intensity) }
        case .fixtureProgram, .soundActive:
            heads = []
        }
        return HStack(spacing: 12) {
            ForEach(Array(heads.enumerated()), id: \.offset) { _, head in
                let (color, intensity) = head
                let level = min(max(intensity, 0), 1)
                Circle()
                    .fill(Color(red: 0.07, green: 0.08, blue: 0.09))
                    .overlay { Circle().fill(Color(light: color).opacity(level)).padding(3) }
                    .overlay { Circle().stroke(Color.white.opacity(0.12), lineWidth: 1) }
                    .shadow(color: Color(light: color).opacity(level * 0.8), radius: 8)
                    .frame(width: 30, height: 30)
            }
        }
    }
}

/// Alternance : d'où vient le tempo — le dernier son rythmé lancé, ou le tempo de repli — avec un point qui bat.
private struct TempoLine: View {
    @Environment(ShowController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let fallbackBPM: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            let lead = controller.tempoLead(atUptime: now)
            let bpm = lead?.bpm ?? fallbackBPM
            let phase = (now * bpm / 60).truncatingRemainder(dividingBy: 1)
            HStack(spacing: 8) {
                Circle().fill(lead == nil ? Surface.textTertiary : Surface.loopAccent).frame(width: 8, height: 8)
                    .opacity(reduceMotion || phase < 0.3 ? 1 : 0.3)
                Text("⇄ \(Int(bpm.rounded())) BPM").font(.system(size: TextSize.body, weight: .semibold)).foregroundStyle(Surface.textPrimary)
                Text(lead.map { "· donné par « \($0.title) », le dernier son lancé" } ?? "· tempo de repli (aucun son rythmé ne joue)")
                    .font(.system(size: TextSize.note))
                    .foregroundStyle(Surface.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lead.map { "Tempo \(Int($0.bpm.rounded())), donné par \($0.title)" } ?? "Tempo de repli \(Int(bpm.rounded()))")
        }
    }
}


// MARK: - Pastille de couleur et roue

/// Une pastille de la couleur d'un projecteur ; un clic ouvre la roue des couleurs. `onChange(couleur, final)` : `final` est
/// faux pendant un glissé sur la roue, vrai au relâchement ou pour un choix direct (favori).
struct ColorSwatchButton: View {
    @Environment(ShowController.self) private var controller
    let color: LightColor
    let label: String
    var width: CGFloat = 34
    let onChange: (LightColor, Bool) -> Void

    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(light: color))
                .frame(width: width, height: width > 34 ? 28 : 22)
                .overlay { RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .interactiveCursor(.link)
        .help("Choisir la couleur")
        .accessibilityLabel(label)
        .popover(isPresented: $shown, arrowEdge: .top) {
            ColorWheelPopover(
                color: color, favorites: controller.show.lighting.rig.favoriteColors, onChange: onChange,
                onToggleFavorite: { controller.toggleFavoriteColor($0) })
        }
    }
}

/// La roue : l'angle est la teinte, la distance au centre la saturation (centre = blanc, bord = intense). Deux curseurs
/// donnent le même réglage au clavier ; en dessous, les couleurs du spectacle.
private struct ColorWheelPopover: View {
    let color: LightColor
    let favorites: [LightColor]
    let onChange: (LightColor, Bool) -> Void
    let onToggleFavorite: (LightColor) -> Void

    @State private var live: LightColor?

    private var current: LightColor { live ?? color }
    private static let diameter: CGFloat = 150

    var body: some View {
        VStack(spacing: 10) {
            wheel
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 6).fill(Color(light: current)).frame(width: 34, height: 22)
                VStack(spacing: 2) {
                    labeled("Teinte", value: current.hue, range: 0...359) { LightColor(hue: $0, saturation: current.saturation) }
                    labeled("Pâle → intense", value: current.saturation, range: 0...1) { LightColor(hue: current.hue, saturation: $0) }
                }
            }
            HStack(spacing: 5) {
                ForEach(Array(favorites.enumerated()), id: \.offset) { _, favorite in
                    Button { onChange(favorite, true) } label: {
                        Circle().fill(Color(light: favorite)).frame(width: 18, height: 18)
                            .overlay { Circle().stroke(Color.white.opacity(favorite == current ? 1 : 0.2), lineWidth: 1.5) }
                    }
                    .buttonStyle(.plain)
                    .interactiveCursor(.link)
                    .accessibilityLabel("Couleur du spectacle")
                }
                Button { onToggleFavorite(current) } label: {
                    Text(favorites.contains(current) ? "−" : "+")
                        .font(.system(size: TextSize.label, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(Color.white.opacity(0.1), in: .circle)
                }
                .buttonStyle(.plain)
                .interactiveCursor(.link)
                .help(favorites.contains(current) ? "Retirer des couleurs du spectacle" : "Garder cette couleur dans le spectacle")
                .accessibilityLabel(favorites.contains(current) ? "Retirer des couleurs du spectacle" : "Garder cette couleur")
                Spacer(minLength: 0)
            }
            .frame(width: Self.diameter + 20)
        }
        .padding(14)
    }

    private func labeled(_ title: String, value: Double, range: ClosedRange<Double>, make: @escaping (Double) -> LightColor) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: TextSize.caption)).foregroundStyle(Surface.textTertiary).frame(width: 78, alignment: .leading)
            Slider(
                value: Binding(get: { value }, set: { live = make($0); onChange(make($0), false) }), in: range,
                onEditingChanged: { editing in if !editing, let live { onChange(live, true) } }
            )
            .controlSize(.mini)
            .accessibilityLabel(title)
        }
        .frame(width: 150)
    }

    private var wheel: some View {
        let hues = (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }
        return ZStack {
            Circle().fill(AngularGradient(colors: hues, center: .center, angle: .degrees(-90)))
            Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: Self.diameter / 2))
            // Repère de la couleur en cours.
            let radius = Self.diameter / 2 * current.saturation
            let angle = (current.hue - 90) * .pi / 180
            Circle()
                .stroke(.white, lineWidth: 2)
                .background(Circle().fill(Color(light: current)))
                .frame(width: 16, height: 16)
                .shadow(radius: 2)
                .offset(x: radius * cos(angle), y: radius * sin(angle))
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let new = Self.color(at: drag.location, diameter: Self.diameter)
                    live = new
                    onChange(new, false)
                }
                .onEnded { drag in
                    let new = Self.color(at: drag.location, diameter: Self.diameter)
                    live = nil
                    onChange(new, true)
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Roue des couleurs")
        .accessibilityHint("Utilisez les curseurs Teinte et Pâle à intense")
    }

    /// Teinte et saturation d'un point de la roue (0 en haut, dans le sens des aiguilles d'une montre).
    static func color(at point: CGPoint, diameter: CGFloat) -> LightColor {
        let radius = diameter / 2
        let dx = point.x - radius, dy = point.y - radius
        var degrees = atan2(dy, dx) * 180 / .pi + 90
        if degrees < 0 { degrees += 360 }
        return LightColor(hue: degrees, saturation: min(hypot(dx, dy) / radius, 1))
    }
}
