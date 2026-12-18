//
//  ControlPresetsView.swift
//  EmulateurGBA
//
//  Preset management and active layout selection for custom controls.
//

import SwiftUI
import UIKit

struct ControlPresetsView: View {
    @State private var presets: [ControlPreset] = []
    /// The active preset per console, keyed by console rather than one @State each: the three
    /// hardcoded properties are what limited the rows above to three consoles.
    @State private var activeIDs: [PresetSystem: UUID?] = [:]
    @State private var showNewPresetSheet = false
    @State private var editingPreset: ControlPreset?
    @State private var newPresetName = ""
    @State private var newPresetSystem: PresetSystem = .gba
    /// The preset a long press is renaming, and the name being typed.
    @State private var renaming: ControlPreset?
    @State private var renameDraft = ""
    #if DEBUG
    /// The file a DEBUG export shares (his layouts reaching the bundle).
    @State private var exportURL: URL?
    #endif

    private let store = ControlLayoutStore.shared

    var body: some View {
        LandscapeListSwitch(title: NSLocalizedString("settings.customizeControls", comment: "")) {
            List {
                activeLayoutSection
                presetsSection
                #if DEBUG
                exportSection
                #endif
            }
        }
        .navigationTitle(NSLocalizedString("settings.customizeControls", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reload() }
        .sheet(isPresented: $showNewPresetSheet) {
            newPresetSheet
        }
        .alert(NSLocalizedString("layout.rename.title", comment: ""),
               isPresented: Binding(get: { renaming != nil },
                                    set: { if !$0 { renaming = nil } })) {
            TextField(NSLocalizedString("layout.newPreset.namePlaceholder", comment: ""),
                      text: $renameDraft)
            Button(NSLocalizedString("common.cancel", comment: ""), role: .cancel) {}
            Button(NSLocalizedString("common.save", comment: "")) { commitRename() }
        }
        .fullScreenCover(item: $editingPreset) { preset in
            EditorWrapper(preset: preset, system: preset.systems.system,
                onSave: { updatedPreset in
                    store.updatePreset(updatedPreset)
                    editingPreset = nil
                    reload()
                },
                onCancel: {
                    editingPreset = nil
                })
            // The editor canvas must span the WHOLE screen like the in-game
            // view does (the game's cover ignores the safe area too) — without
            // this, SwiftUI lays the editor out inside the safe areas, every
            // coordinate is computed against a shorter canvas, and the preview
            // no longer matches the game.
            .ignoresSafeArea()
        }
    }

    // MARK: - Active Layout Section

    private var activeLayoutSection: some View {
        Section {
            // One row per console, from the same list the new-preset sheet offers. It was three
            // hardcoded rows, so a preset could be MADE for the Super Nintendo (the sheet has
            // always offered it) and then never activated: the row that switches it on did not
            // exist. The same hole existed for the NES.
            ForEach(ConsoleChoiceList.all, id: \.self) { system in
                activeRow(label: system.shareLabel, system: system,
                          get: { activeIDs[system] ?? nil }, set: { activeIDs[system] = $0 })
            }
        } header: {
            Text(NSLocalizedString("layout.activeLayout", comment: ""))
        }
        .landscapeGlassRow()
    }

    /// One "active preset" picker row for a system. `get`/`set` bind the matching
    /// @State id so the menu reflects and persists the choice.
    private func activeRow(label: String, system: PresetSystem,
                           get: @escaping () -> UUID?, set: @escaping (UUID?) -> Void) -> some View {
        HStack {
            // The console's own drawing, before its name. Six rows of text read
            // as a list of words; the same six with their machines in front read
            // as a list of consoles, which is what the row is actually about.
            PresetConsoleIcon(system: system)
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Text(label)
            Spacer()
            Picker("", selection: Binding(
                get: { get()?.uuidString ?? "default" },
                set: { val in
                    let id = val == "default" ? nil : UUID(uuidString: val)
                    store.setActivePreset(id, system: system)
                    set(id)
                }
            )) {
                Text(NSLocalizedString("layout.default", comment: "")).tag("default")
                ForEach(store.presetsForSystem(system)) { preset in
                    Text(preset.name).tag(preset.id.uuidString)
                }
            }
            .pickerStyle(.menu)
        }
    }

    // MARK: - Presets Section

    private var presetsSection: some View {
        Section {
            ForEach(presets) { preset in
                Button {
                    editingPreset = preset
                } label: {
                    HStack(spacing: 10) {
                        // The name, then its console's drawing to the right of it
                        // (asked 2026-10-09), the machine the active-layout rows
                        // above already carry, rather than a text tag under it.
                        Text(preset.name)
                            .foregroundColor(.primary)
                            .font(.body)
                        PresetConsoleIcon(system: preset.systems.system)
                            .frame(width: 26, height: 26)
                            .accessibilityLabel(Text(verbatim: ConsoleChoiceList.name(preset.systems.system)))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                // A long press renames it (his ask, 2026-12-10), the same
                // menu and alert a game's long press offers in the library.
                .contextMenu {
                    Button {
                        renameDraft = preset.name
                        renaming = preset
                    } label: {
                        Label(NSLocalizedString("details.rename", comment: ""), systemImage: "pencil")
                    }
                }
            }
            .onDelete { indexSet in
                for index in indexSet {
                    store.deletePreset(id: presets[index].id)
                }
                reload()
            }

            Button {
                newPresetName = ""
                newPresetSystem = .gba
                showNewPresetSheet = true
            } label: {
                Label(NSLocalizedString("layout.newPreset", comment: ""),
                      systemImage: "plus.circle")
            }
        } header: {
            Text(NSLocalizedString("layout.presets", comment: ""))
        } footer: {
            Text(NSLocalizedString("layout.presets.footer", comment: "")
                 + " " + NSLocalizedString("layout.presets.renameHint", comment: ""))
        }
        .landscapeGlassRow()
    }

    #if DEBUG
    // MARK: - Export (DEBUG)

    /// One row per preset: shares it as a `.json` file, the form the bundled
    /// `RetroPalLayouts.json` holds (his ready-made layouts, 2026-12-07). From
    /// a phone, AirDrop it to the Mac; from the simulator, Save to Files. The
    /// files go in `ressources/presets/` for the bundle to be built from them.
    private var exportSection: some View {
        Section {
            ForEach(presets) { preset in
                Button {
                    exportURL = writeExport(preset)
                } label: {
                    Label("Export \(preset.name) (\(RetroPalLayouts.shortTag(preset.systems.system)))",
                          systemImage: "square.and.arrow.up")
                }
            }
        } header: {
            Text(verbatim: "Debug: export for the Retro Pal layouts")
        }
        .sheet(item: Binding(get: { exportURL.map(ExportFile.init) },
                             set: { if $0 == nil { exportURL = nil } })) { file in
            ActivityShareSheet(activityItems: [file.url], tracked: false)
        }
    }

    private struct ExportFile: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    /// Written to a temporary file named after the console and the device
    /// family, so a folder of exports says what each one is.
    private func writeExport(_ preset: ControlPreset) -> URL? {
        guard let data = RetroPalLayouts.exportJSON(preset) else { return nil }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        let safeName = preset.name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("layout-\(RetroPalLayouts.shortTag(preset.systems.system))-\(device)-\(safeName).json")
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }
    #endif

    // MARK: - New Preset Sheet

    private var newPresetSheet: some View {
        NavigationView {
            Form {
                Section {
                    TextField(NSLocalizedString("layout.newPreset.namePlaceholder", comment: ""), text: $newPresetName)
                }

                Section(NSLocalizedString("layout.newPreset.systems", comment: "")) {
                    ConsoleChoiceGrid(systems: ConsoleChoiceList.all,
                                      selection: $newPresetSystem)
                }
            }
            .navigationTitle(NSLocalizedString("layout.newPreset.title", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("common.cancel", comment: "")) {
                        showNewPresetSheet = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("layout.newPreset.create", comment: "")) {
                        createPreset()
                        showNewPresetSheet = false
                    }
                    .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        // The full height, so the name, all twelve consoles and Create are seen at once (his
        // ask, 2026-10-27): at half height the last row (MS, GG, PSP, 3DS) sat below the fold,
        // and scrolling down to it hid the name field. The content is about 500 points; half
        // a sheet is 333 on an iPhone SE and 426 on a 14 Pro, the full sheet 610 on the SE.
        .presentationDetents([.large])
    }

    // MARK: - Helpers

    private func reload() {
        presets = store.loadPresets()
        for system in ConsoleChoiceList.all {
            activeIDs[system] = store.activePresetID(system: system)
        }
    }

    /// Saves the typed name; an empty one leaves the preset as it was.
    private func commitRename() {
        let name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var preset = renaming, !name.isEmpty, name != preset.name else { renaming = nil; return }
        preset.name = name
        store.updatePreset(preset)
        renaming = nil
        reload()
    }

    private func createPreset() {
        let name = newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let systems = SystemApplicability(system: newPresetSystem)
        // Seed the new preset's directional style from the current default
        // (the global Settings choice) so it starts matching what the user
        // already sees; it becomes independent of the default from here on.
        let preset = ControlPreset(name: name, systems: systems,
                                   useJoystick: UserDefaults.standard.bool(forKey: "useJoystick"))
        store.addPreset(preset)

        // Auto-activate the new preset for its system — the user explicitly
        // chose to create a preset for this system, so they almost certainly
        // want it to be the active one. Saves a second tap on "Set active".
        store.setActivePreset(preset.id, system: newPresetSystem)

        reload()

        // Open editor immediately for the new preset
        editingPreset = store.loadPresets().first { $0.id == preset.id }
    }
}

// MARK: - Console chooser

/// Pick one console from the full list.
///
/// This replaced a segmented control when the fifth and sixth consoles arrived.
/// Six segments cannot hold "Game Boy Advance" and "Super Nintendo" side by side,
/// and the answer to text that does not fit is a different control, never a
/// shorter name: these rows say each console in full and grow with the list.
/// Pick one console from a GRID of machines rather than a list of names.
///
/// The same choice `ConsoleChoiceList` offers, in the shape the new-preset sheet
/// wants: six rows of text is a list of words, while six drawings is a list of
/// consoles, and the player is choosing a machine. Four to a row, so the six fit
/// in two rows on every iPhone the app supports and a seventh console changes
/// nothing.
///
/// Built like the pause menu's Appearance button, which is where this shape
/// already exists in the app: the machine on top, its name under it. The
/// selected tile takes the same purple the list's checkmark took, its name in
/// white.
struct ConsoleChoiceGrid: View {
    let systems: [PresetSystem]
    @Binding var selection: PresetSystem

    private let tint = Color(red: 0.45, green: 0.2, blue: 0.85)
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(systems, id: \.self) { system in
                Button {
                    selection = system
                } label: {
                    VStack(spacing: 6) {
                        PresetConsoleIcon(system: system)
                            .frame(width: 40, height: 40)
                        Text(ConsoleChoiceList.name(system))
                            .font(.caption2)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            // White on the selected tile (asked 2026-10-09): the purple
                            // border and wash already say which one is chosen, and the
                            // name reads better in plain white over them.
                            .foregroundColor(selection == system ? .white : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selection == system ? tint.opacity(0.14) : .clear)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(selection == system ? tint : .clear, lineWidth: 1.5)
                            }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: ConsoleChoiceList.name(system)))
                .accessibilityAddTraits(selection == system ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ConsoleChoiceList: View {
    let systems: [PresetSystem]
    @Binding var selection: PresetSystem
    let tint: Color

    /// Every console, in the order the enum declares them, which is the order
    /// the library already orders them in.
    ///
    /// ⚠ READ OFF THE ENUM, never written out again. This list was a literal
    /// and the PlayStation was left out of it, which cost that console THREE
    /// Pro features at once and none of them noisily: custom touch presets,
    /// controller remapping and the controller-connected screen layout all
    /// choose their console from here, and all three were already built for it
    /// (`ControllerMapping.actions(for:)` has its own case, `SystemApplicability`
    /// has its field, the editor places its thirteen controls). The console was
    /// simply never offered. A seventh will not go missing the same way.
    static let all: [PresetSystem] = PresetSystem.allCases

    /// Proper nouns, deliberately not localized, matching the names the rest of
    /// the app shows.
    static func name(_ system: PresetSystem) -> String {
        switch system {
        case .gba:  return "Game Boy Advance"
        case .gbc:  return "Game Boy / Color"
        case .nds:  return "Nintendo DS"
        case .snes: return "Super Nintendo"
        case .nes:  return "NES"
        case .ps1:  return "PlayStation"
        case .n64:  return "Nintendo 64"
        case .md:   return SystemColor.name("md")
        case .sms:  return SystemColor.name("sms")
        case .gg:   return SystemColor.name("gg")
        case .psp:  return SystemColor.name("psp")
        case .n3ds: return SystemColor.name("n3ds")
        }
    }

    var body: some View {
        ForEach(systems, id: \.self) { system in
            Button {
                selection = system
            } label: {
                HStack {
                    // The machine before its name, the same way the active-layout
                    // rows carry it. This list is the console chooser for the
                    // remap screen and the controller-layout screen as well, so
                    // putting the drawing here is what makes all three read the
                    // same rather than one of them reading better.
                    PresetConsoleIcon(system: system)
                        .frame(width: 26, height: 26)
                        .accessibilityHidden(true)
                    Text(Self.name(system)).foregroundColor(.primary)
                    Spacer()
                    if system == selection {
                        Image(systemName: "checkmark").foregroundColor(tint)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Colored Segmented Picker

/// A segmented control whose selected segment carries a custom color.
/// SwiftUI's native segmented Picker does not expose the selected-segment
/// color, so this thin UIKit wrapper does.
/// Internal (not private): also the tab bar of the in-game Appearance sheet.
struct ColoredSegmentedPicker<Value: Equatable>: UIViewRepresentable {
    let segments: [(label: String, value: Value)]
    @Binding var selection: Value
    let selectedColor: UIColor

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: segments.map { $0.label })
        control.selectedSegmentTintColor = selectedColor
        control.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        control.selectedSegmentIndex = currentIndex
        let coordinator = context.coordinator
        control.addAction(UIAction { [weak coordinator] action in
            guard let coordinator,
                  let segmented = action.sender as? UISegmentedControl else { return }
            coordinator.select(index: segmented.selectedSegmentIndex)
        }, for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.parent = self
        if control.selectedSegmentIndex != currentIndex {
            control.selectedSegmentIndex = currentIndex
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private var currentIndex: Int {
        segments.firstIndex { $0.value == selection } ?? 0
    }

    final class Coordinator {
        var parent: ColoredSegmentedPicker
        init(_ parent: ColoredSegmentedPicker) { self.parent = parent }
        func select(index: Int) {
            guard parent.segments.indices.contains(index) else { return }
            parent.selection = parent.segments[index].value
        }
    }
}

// MARK: - Editor UIKit Wrapper

private struct EditorWrapper: UIViewControllerRepresentable {
    let preset: ControlPreset
    let system: PresetSystem
    let onSave: (ControlPreset) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> ControlLayoutEditorViewController {
        Analytics.signalOnce("controls_editor", ["action": "opened", "system": "\(system)"])
        Analytics.signal("pro_feature_used", ["feature": "custom_controls", "system": "\(system)"])
        let vc = ControlLayoutEditorViewController(system: system, preset: preset)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: ControlLayoutEditorViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onSave: onSave, onCancel: onCancel, system: system)
    }

    final class Coordinator: NSObject, ControlLayoutEditorDelegate {
        let onSave: (ControlPreset) -> Void
        let onCancel: () -> Void
        let system: PresetSystem

        init(onSave: @escaping (ControlPreset) -> Void,
             onCancel: @escaping () -> Void,
             system: PresetSystem) {
            self.onSave = onSave
            self.onCancel = onCancel
            self.system = system
        }

        func editorDidSave(preset: ControlPreset) {
            Analytics.signal("controls_editor", ["action": "preset_saved", "system": "\(system)"])
            onSave(preset)
        }

        func editorDidCancel() {
            onCancel()
        }
    }
}
