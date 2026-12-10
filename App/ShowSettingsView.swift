import LalabobDMX
import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

/// Réglages lumière du spectacle : qui pilote la lumière (LightKey ou les projecteurs, J14), l'appareil DMX, et l'option
/// « Mêmes lumières sur toutes les grilles » (fiche 01b) avec son canal. Page de second niveau du Centre de contrôle
/// (capsule de l'en-tête › Réglages lumière, ou menu Spectacle › Réglages lumière…, déverrouillé).
struct ShowSettingsView: View {
    @Environment(ShowController.self) private var controller
    @Environment(\.openWindow) private var openWindow
    @Environment(DMXSession.self) private var dmx
    /// Activation en attente de confirmation (elle met des colonnes de côté dans les autres grilles).
    @State private var confirmsActivation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Réglages lumière")
                .font(.title3.weight(.semibold))
                .padding(.bottom, 2)

            // 1. Qui allume les projecteurs.
            SettingsCard(title: "Qui allume les projecteurs ?") { lightingModeSection }

            if controller.isDMXLighting {
                // 2. Le matériel : boîtier, adresse de la barre.
                SettingsCard(title: "Boîtier USB-DMX", trailing: { boxStatus }) { deviceSection }
                // 3. Comportement de la lumière.
                SettingsCard(title: "Comportement") { behaviorSection }
                // 4. Essai.
                SettingsCard(title: "Essai") { testSection }
            }

            // 5. Grilles : lumières communes.
            SettingsCard(title: "Grilles") { sharedLightSection }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("Mêmes lumières sur toutes les grilles ?", isPresented: $confirmsActivation) {
            Button("Activer") { controller.setSharedLight(true) }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(activationMessage)
        }
    }

    // MARK: - Qui pilote la lumière

    private var lightingModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                modeChoice(
                    .lightKey, title: "Logiciel lumière",
                    detail: "Lalabob envoie les appuis à LightKey, qui allume les projecteurs et renvoie leur état.")
                modeChoice(
                    .dmx, title: "Projecteurs pilotés par Lalabob",
                    detail: "Lalabob allume la barre lui-même par un boîtier USB-DMX. Pas besoin de logiciel lumière.")
            }
            .disabled(controller.isLocked)
        }
    }

    private func modeChoice(_ mode: LightingMode, title: String, detail: String) -> some View {
        let selected = controller.show.lighting.mode == mode
        return Button {
            controller.setLightingMode(mode)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: TextSize.label, weight: .semibold))
                Text(detail)
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(Surface.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(selected ? Surface.lightAccent.opacity(0.14) : Surface.panel, in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? Surface.lightAccent : Color.white.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .interactiveCursor(.link, enabled: !controller.isLocked)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Projecteurs

    private var rig: DMXRig { controller.show.lighting.rig }

    private func edit(_ change: (inout DMXRig) -> Void) {
        var updated = rig
        change(&updated)
        controller.setDMXRig(updated)
    }

    /// Pastille d'état du boîtier, à droite du titre de sa carte.
    private var boxStatus: some View {
        HStack(spacing: 6) {
            Circle().fill(dmx.status.isConnected ? Color.green : Surface.lightAccent).frame(width: 7, height: 7)
            Text(dmx.status.headline).font(.system(size: TextSize.body)).foregroundStyle(Surface.textSecondary)
        }
    }

    private var deviceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingRow("Boîtier de ce Mac") {
                Picker("Boîtier", selection: Binding(get: { dmx.selectedPortSerial }, set: { dmx.selectPort(serialNumber: $0) })) {
                    Text("Le premier branché").tag(String?.none)
                    ForEach(dmx.ports) { port in Text(port.name).tag(String?.some(port.serialNumber)) }
                }
                .labelsHidden()
                .frame(maxWidth: 220)
            }
            SettingsDivider()
            SettingRow("Appareil") { Text(rig.profile.name).foregroundStyle(Surface.textSecondary) }
            SettingsDivider()
            SettingRow(
                "Adresse", hint: "Celle affichée par la barre : MENU → 15Ch → d \(String(format: "%03d", rig.address))"
            ) {
                Stepper(
                    value: Binding(get: { rig.address }, set: { value in edit { $0.address = value } }),
                    in: DMXRig.addressRange(for: rig.profile)
                ) {
                    Text("\(rig.address)").monospacedDigit()
                }
                .fixedSize()
            }
            if let detail = dmx.status.detail {
                Text(detail)
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(Surface.lightAccent)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Text(
                "La barre doit être en mode 15 canaux. Si LightKey est ouvert, il ne doit pas piloter ce boîtier en même temps : "
                    + "les deux enverraient à la barre."
            )
            .font(.caption)
            .foregroundStyle(Surface.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
        }
        .disabled(controller.isLocked)
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingRow("Fondu du noir", hint: "Durée du bouton Noir et de l'extinction.") {
                Stepper(
                    value: Binding(get: { rig.blackoutFade }, set: { value in edit { $0.blackoutFade = value } }),
                    in: DMXRig.blackoutFadeRange, step: 0.5
                ) {
                    Text(String(format: "%.1f s", rig.blackoutFade)).monospacedDigit()
                }
                .fixedSize()
            }
            SettingsDivider()
            SettingRow("Avance de la lumière", hint: "Les alternances basculent un peu avant le temps du son.") {
                Stepper(
                    value: Binding(get: { rig.lightLead }, set: { value in edit { $0.lightLead = value } }),
                    in: DMXRig.lightLeadRange, step: 0.01
                ) {
                    Text("\(Int((rig.lightLead * 1000).rounded())) ms").monospacedDigit()
                }
                .fixedSize()
            }
            SettingsDivider()
            SettingRow("En quittant Lalabob") {
                Picker("En quittant Lalabob", selection: Binding(get: { rig.onQuit }, set: { value in edit { $0.onQuit = value } })) {
                    Text("Fondu au noir").tag(DMXRig.QuitBehavior.fadeToBlack)
                    Text("Laisser la lumière").tag(DMXRig.QuitBehavior.leaveLight)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 240)
            }
        }
        .disabled(controller.isLocked)
    }

    private var testSection: some View {
        HStack(spacing: 8) {
            Button("4 projecteurs en blanc") { dmx.testWhite() }
                .help("Allume les 4 projecteurs en blanc, sans pad")
            Button("Noir") { controller.blackout() }
            Spacer(minLength: 8)
            Button("Banc d'essai DMX…") { openWindow(id: LalabobCommands.dmxBenchWindowID) }
                .help("Le boîtier USB-DMX canal par canal")
        }
    }

    // MARK: - Grilles : lumières communes

    private var sharedLightSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingRow("Mêmes lumières sur toutes les grilles") {
                Toggle("", isOn: Binding(get: { controller.show.sharedLight != nil }, set: toggle))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .disabled(controller.isLocked || (controller.show.sharedLight == nil && activationProblem != nil))
            }
            Text(explanation)
                .font(.system(size: TextSize.body))
                .foregroundStyle(Surface.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)

            if controller.show.sharedLight == nil, let activationProblem {
                Text(activationProblem)
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(Surface.lightAccent)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }

            if let sharedLight = controller.show.sharedLight {
                SettingsDivider().padding(.top, 8)
                SettingRow(
                    "Canal des lumières communes",
                    hint: "Changer ce canal oblige à relier de nouveau les lumières et intensités communes aux projecteurs."
                ) {
                    Picker("Canal des lumières communes", selection: Binding(
                        get: { sharedLight.channel },
                        set: { controller.setSharedLightChannel($0) }
                    )) {
                        ForEach(Array(Show.lightChannels), id: \.self) { channel in
                            let owner = controller.gridIndex(usingLightChannel: channel)
                            Text(owner.map { "Canal \(channel) — \(controller.show.grids[$0].name)" } ?? "Canal \(channel)")
                                .tag(channel)
                                .selectionDisabled(owner != nil)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                    .disabled(controller.isLocked)
                }
            }
        }
    }

    private var activationProblem: String? {
        controller.show.sharedLightActivationProblem(fromGrid: controller.selectedGridIndex)
    }

    private var explanation: String {
        if controller.show.sharedLight != nil {
            return "Les colonnes lumière sont les mêmes dans toutes les grilles : "
                + "changer de grille ne change pas la lumière. Désactiver rend à chaque grille les colonnes mises de côté ; "
                + "la grille « \(originName) » garde les colonnes communes."
        }
        return "Activée, les colonnes lumière de la grille affichée (« \(controller.currentGrid.name) ») deviennent communes à "
            + "toutes les grilles : on les relie aux projecteurs une seule fois. Les colonnes des autres grilles sont mises de côté et "
            + "reviennent si vous désactivez l'option."
    }

    private var originName: String {
        guard let id = controller.show.sharedLight?.originGridID else { return "" }
        return controller.show.grids.first { $0.id == id }?.name ?? ""
    }

    /// Ce qui sera mis de côté, grille par grille.
    private var activationMessage: String {
        let parking = controller.show.sharedLightParkingPreview(fromGrid: controller.selectedGridIndex)
        guard !parking.isEmpty else { return "Rien n'est mis de côté dans les autres grilles." }
        let lines = parking.map { item -> String in
            let name = controller.show.grids[item.grid].name
            let columns = item.columns.map { "\($0 + 1)" }.joined(separator: ", ")
            let pads = item.padCount == 0 ? "vides" : "\(item.padCount) pad\(item.padCount > 1 ? "s" : "")"
            return "• \(name) : colonne\(item.columns.count > 1 ? "s" : "") \(columns) (\(pads))"
        }
        return "Mis de côté (rien n'est perdu, tout revient si vous désactivez l'option) :\n"
            + lines.joined(separator: "\n") + "\n\nAnnulable avec ⌘Z. Aucun son n'est arrêté."
    }

    private func toggle(_ enabled: Bool) {
        if enabled {
            confirmsActivation = true
        } else {
            controller.setSharedLight(false)
        }
    }
}

extension FocusedValues {
    /// Ouvre les réglages lumière de la fenêtre active (menu Spectacle) dans le Centre de contrôle.
    @Entry var showSettingsPresented: Binding<Bool>?
}


// MARK: - Composants de la page

/// Une boîte de la page : titre (et un petit état à droite), puis son contenu. Même fond que les tuiles du Centre de contrôle.
private struct SettingsCard<Content: View, Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    init(title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: TextSize.note, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Surface.textTertiary)
                Spacer(minLength: 8)
                trailing
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 12))
        .overlay { HairlineBorder(RoundedRectangle(cornerRadius: 12), opacity: 0.06) }
    }
}

/// Une ligne de réglage : le nom à gauche, la commande à droite, une précision en dessous.
private struct SettingRow<Control: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder let control: Control

    init(_ label: String, hint: String? = nil, @ViewBuilder control: () -> Control) {
        self.label = label
        self.hint = hint
        self.control = control()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 12) {
                Text(label).font(.system(size: TextSize.label)).foregroundStyle(Surface.textPrimary)
                Spacer(minLength: 8)
                control
            }
            if let hint {
                Text(hint)
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(Surface.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }
}

/// Filet entre deux lignes d'une même boîte.
private struct SettingsDivider: View {
    var body: some View { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
}
