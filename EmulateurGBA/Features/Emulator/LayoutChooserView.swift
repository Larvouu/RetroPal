//
//  LayoutChooserView.swift
//  EmulateurGBA
//
//  "Écran et commandes" in the pause menu, for a Pro player (1.3.6, his
//  decision of 2026-12-09): this console's layouts in one list, the original
//  one, the ready-made Retro Pal Pro one when one is bundled for this device,
//  then the player's own. A tap uses it at once (the game behind relays out);
//  "Edit this one" and "Create your own" open the editor. A free player never
//  sees this sheet: the button opens the Pro sheet.
//
//  The Retro Pal Pro row is a COPY in the player's presets once used
//  (`RetroPalLayouts.use`), so the resolver and the editor treat it as any of
//  theirs. Using it again re-selects an unchanged copy instead of adding
//  another. "Edit this one" on it never touches it: the editor opens on a new
//  preset of the player's that starts from it (`edit`).
//

import SwiftUI

struct LayoutChooserView: View {
    /// Posted when the editor opened from this sheet saved a preset.
    static let refresh = Notification.Name("LayoutChooserView.refresh")
    /// The saved preset's id (UUID) and name (String), in that notification.
    static let savedIDKey = "savedID"
    static let savedNameKey = "savedName"

    let system: PresetSystem
    /// The active preset changed: the game relayouts.
    var onApplied: () -> Void
    /// Edit this preset (an existing one) in the editor.
    var onEdit: (ControlPreset) -> Void
    /// Create a new preset in the editor.
    var onCreate: () -> Void
    var onClose: () -> Void

    @State private var activeID: UUID?
    @State private var own: [ControlPreset] = []
    /// The copy "Copy and edit" opened the editor on, until it is saved.
    @State private var pendingCopyID: UUID?
    /// "GBA preset created", shown a moment once that copy is saved.
    @State private var banner: String?
    @State private var bannerHide: DispatchWorkItem?

    private let store = ControlLayoutStore.shared
    private let background = Color(red: 0.06, green: 0.04, blue: 0.08)

    init(system: PresetSystem, onApplied: @escaping () -> Void,
         onEdit: @escaping (ControlPreset) -> Void, onCreate: @escaping () -> Void,
         onClose: @escaping () -> Void) {
        self.system = system
        self.onApplied = onApplied
        self.onEdit = onEdit
        self.onCreate = onCreate
        self.onClose = onClose
        // Filled before the first frame, so it never shows "Original" ticked
        // for an instant.
        _own = State(initialValue: ControlLayoutStore.shared.presetsForSystem(system))
        _activeID = State(initialValue: ControlLayoutStore.shared.activePreset(system: system)?.id)
    }

    private var bundled: ControlPreset? { RetroPalLayouts.layout(for: system) }

    /// The player's presets that are unchanged copies of the bundled layout:
    /// the Retro Pal Pro row stands for them.
    /// Named as a copy is ("Retro Pal Pro", "Retro Pal Pro_2"): a preset the
    /// player named themselves stays in their list even when its content is
    /// the ready-made layout (taken with the editor's "Use" item).
    private func isRetroPalCopy(_ preset: ControlPreset) -> Bool {
        guard let bundled else { return false }
        return preset.name.hasPrefix(NSLocalizedString("layout.retroPal.name", comment: ""))
            && RetroPalLayouts.matches(preset, bundled)
    }

    private var activePreset: ControlPreset? {
        guard let activeID else { return nil }
        return own.first { $0.id == activeID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(NSLocalizedString("overlay.screenControls", comment: ""))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(NSLocalizedString("layout.chooser.caption", comment: ""))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 8) {
                    row(title: NSLocalizedString("layout.chooser.original", comment: ""),
                        caption: NSLocalizedString("layout.chooser.original.caption", comment: ""),
                        icon: AnyView(PresetConsoleIcon(system: system)),
                        selected: activePreset == nil) { apply(nil) }
                    if bundled != nil {
                        row(title: "Retro Pal Pro",
                            caption: NSLocalizedString("layout.chooser.retroPal.caption", comment: ""),
                            icon: AnyView(Image(systemName: "sparkles")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(LinearGradient(
                                    colors: [Color(red: 1.0, green: 0.84, blue: 0.35),
                                             Color(red: 0.45, green: 0.2, blue: 0.85)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing))),
                            selected: activePreset.map(isRetroPalCopy) ?? false) { useRetroPal() }
                    }
                }

                let mine = own.filter { !isRetroPalCopy($0) }
                if !mine.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(NSLocalizedString("layout.chooser.mine", comment: ""))
                            .font(.headline)
                            .foregroundStyle(.white)
                        ForEach(mine) { preset in
                            row(title: preset.name, caption: nil,
                                icon: AnyView(Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.7))),
                                selected: preset.id == activeID) { apply(preset.id) }
                        }
                    }
                }

                VStack(spacing: 10) {
                    if let activePreset {
                        // On Retro Pal Pro the button says what it does: a
                        // copy, the ready-made layout itself never changes.
                        if isRetroPalCopy(activePreset) {
                            secondaryButton(NSLocalizedString("layout.chooser.copyEdit", comment: ""),
                                            icon: "plus.square.on.square") { edit(activePreset) }
                        } else {
                            secondaryButton(NSLocalizedString("layout.chooser.edit", comment: ""),
                                            icon: "pencil") { edit(activePreset) }
                        }
                    }
                    secondaryButton(NSLocalizedString("layout.chooser.create", comment: ""),
                                    icon: "plus") { onCreate() }
                    FocusableButton(action: onClose) {
                        Text(verbatim: "OK")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(LinearGradient(colors: [.purple, .blue],
                                                       startPoint: .leading, endPoint: .trailing))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.top, 4)
            }
            .padding(20)
            .padding(.top, 8)
        }
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear(perform: reload)
        .overlay(alignment: .top) {
            // The in-game speed badge's look: a dark pill, white semibold.
            if let banner {
                Text(banner)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(Color.black.opacity(0.6)))
                    .padding(.top, 10)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.refresh)) { note in
            reload()
            if let id = note.userInfo?[Self.savedIDKey] as? UUID, id == pendingCopyID,
               let name = note.userInfo?[Self.savedNameKey] as? String {
                pendingCopyID = nil
                showBanner(String(format: NSLocalizedString("layout.chooser.copyCreated", comment: ""), name))
            }
        }
    }

    /// Shown, then faded out after a moment, like the speed badge.
    private func showBanner(_ text: String) {
        bannerHide?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { banner = text }
        UIAccessibility.post(notification: .announcement, argument: text)
        let hide = DispatchWorkItem { withAnimation(.easeIn(duration: 0.3)) { banner = nil } }
        bannerHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: hide)
    }

    // MARK: - Actions

    private func reload() {
        own = store.presetsForSystem(system)
        activeID = store.activePreset(system: system)?.id
    }

    private func apply(_ id: UUID?) {
        guard id != activeID else { return }
        Haptics.tap()
        store.setActivePreset(id, system: system)
        reload()
        usedSignal(id)
        onApplied()
    }

    /// A layout taken here is the custom-controls feature used, as the
    /// editor counts it (existing signal and value). Not the original one.
    private func usedSignal(_ id: UUID?) {
        guard id != nil else { return }
        Analytics.signal("pro_feature_used", ["feature": "custom_controls", "system": "\(system)"])
    }

    /// The Retro Pal Pro layout is not edited in place (his call, 2026-12-09):
    /// the editor opens on a NEW preset that starts from it, named after the
    /// console as "Create your own" names one (GBA, GBA_2...), saved (and made
    /// active) only on Done, so Cancel leaves nothing behind and the Retro Pal
    /// Pro row keeps its layout. Any other preset is edited as it is.
    private func edit(_ preset: ControlPreset) {
        guard isRetroPalCopy(preset) else { onEdit(preset); return }
        let name = RetroPalLayouts.uniqueName(base: RetroPalLayouts.shortTag(system),
                                              existing: store.loadPresets().map(\.name))
        let copy = ControlPreset(name: name, systems: preset.systems,
                                 portrait: preset.portrait, landscape: preset.landscape,
                                 opacity: preset.opacity, scale: preset.scale,
                                 useJoystick: preset.useJoystick, duo: preset.duo)
        pendingCopyID = copy.id
        onEdit(copy)
    }

    /// An unchanged copy already in the player's presets is selected again;
    /// otherwise a new copy is added and selected.
    private func useRetroPal() {
        if let copy = own.first(where: isRetroPalCopy) {
            apply(copy.id)
            return
        }
        guard let copy = RetroPalLayouts.use(for: system, store: store) else { return }
        Haptics.tap()
        reload()
        usedSignal(copy.id)
        onApplied()
    }

    // MARK: - Pieces

    private func row(title: String, caption: String?, icon: AnyView, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        FocusableButton(action: action) {
            HStack(spacing: 12) {
                icon.frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    if let caption {
                        Text(caption)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.3))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(selected ? 0.1 : 0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(selected
                              ? AnyShapeStyle(LinearGradient(colors: [.purple, .blue],
                                                             startPoint: .leading, endPoint: .trailing))
                              : AnyShapeStyle(Color.white.opacity(0.12)),
                              lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func secondaryButton(_ title: String, icon: String,
                                 action: @escaping () -> Void) -> some View {
        FocusableButton(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(title).fixedSize(horizontal: false, vertical: true)
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
