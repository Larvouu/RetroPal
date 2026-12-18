//
//  ControlLayoutStore.swift
//  EmulateurGBA
//
//  Persistence and resolution for control layout presets.
//  Stores presets as JSON in UserDefaults, following the cheats storage pattern.
//

import Foundation
import CoreGraphics

final class ControlLayoutStore {
    static let shared = ControlLayoutStore()

    private let presetsKey = "controlPresets"
    private let activeGBAKey = "activePresetGBA"
    private let activeGBCKey = "activePresetGBC"
    private let activeNDSKey = "activePresetNDS"
    private let activeSNESKey = "activePresetSNES"
    private let activeNESKey = "activePresetNES"
    private let activePS1Key = "activePresetPS1"
    private let activeN64Key = "activePresetN64"
    private let activeMDKey = "activePresetMD"
    private let activeSMSKey = "activePresetSMS"
    private let activeGGKey = "activePresetGG"
    private let activePSPKey = "activePresetPSP"
    private let activeN3DSKey = "activePresetN3DS"

    private init() {}

    /// UserDefaults key holding the active-preset id for one system.
    private func activeKey(for system: PresetSystem) -> String {
        switch system {
        case .gba: return activeGBAKey
        case .gbc: return activeGBCKey
        case .nds: return activeNDSKey
        case .snes: return activeSNESKey
        case .nes: return activeNESKey
        case .ps1: return activePS1Key
        case .n64: return activeN64Key
        case .md: return activeMDKey
        case .sms: return activeSMSKey
        case .gg: return activeGGKey
        case .psp: return activePSPKey
        case .n3ds: return activeN3DSKey
        }
    }

    // MARK: - Controller layout

    /// One stored layout per system, JSON in UserDefaults like the presets.
    /// Absent or pristine means "never customised", which resolves to exactly
    /// the geometry the app renders today.
    private func controllerKey(for system: PresetSystem) -> String {
        "controllerLayout_" + system.rawValue
    }

    func controllerLayout(system: PresetSystem) -> ControllerLayout? {
        guard let data = UserDefaults.standard.data(forKey: controllerKey(for: system)),
              let layout = try? JSONDecoder().decode(ControllerLayout.self, from: data)
        else { return nil }
        return layout
    }

    func saveControllerLayout(_ layout: ControllerLayout, system: PresetSystem) {
        if let data = try? JSONEncoder().encode(layout) {
            UserDefaults.standard.set(data, forKey: controllerKey(for: system))
        }
    }

    func resetControllerLayout(system: PresetSystem) {
        UserDefaults.standard.removeObject(forKey: controllerKey(for: system))
    }

    /// The layout to actually apply in game, or nil for "render as before".
    ///
    /// nil is returned for a free user, for a system that was never customised,
    /// and for a stored-but-pristine layout. That is the whole zero-regression
    /// guarantee: anyone who does not opt in reaches the untouched code path.
    /// A lapsed Pro subscriber falls back safely rather than losing the game
    /// behind an unusable layout.
    func activeControllerLayout(system: PresetSystem) -> ControllerLayout? {
        guard UserDefaults.standard.bool(forKey: "isPro"),
              let layout = controllerLayout(system: system),
              !layout.isPristine
        else { return nil }
        return layout
    }

    func hasControllerLayout(system: PresetSystem) -> Bool {
        guard let l = controllerLayout(system: system) else { return false }
        return !l.isPristine
    }

    // MARK: - Preset CRUD

    func loadPresets() -> [ControlPreset] {
        guard let data = UserDefaults.standard.data(forKey: presetsKey),
              let presets = try? JSONDecoder().decode([ControlPreset].self, from: data)
        else { return [] }
        return presets
    }

    func savePresets(_ presets: [ControlPreset]) {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: presetsKey)
        }
    }

    func addPreset(_ preset: ControlPreset) {
        var presets = loadPresets()
        presets.append(preset)
        savePresets(presets)
    }

    func updatePreset(_ preset: ControlPreset) {
        var presets = loadPresets()
        if let idx = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[idx] = preset
            savePresets(presets)
        }
    }

    func deletePreset(id: UUID) {
        var presets = loadPresets()
        presets.removeAll { $0.id == id }
        savePresets(presets)

        // Clear active references if this preset was active for any system.
        // `allCases` rather than a list: written out, this one had gone stale by
        // one console, so deleting a preset that was active on the PlayStation
        // left its "active preset" key pointing at a preset that no longer
        // exists.
        for system in PresetSystem.allCases where activePresetID(system: system) == id {
            setActivePreset(nil, system: system)
        }
    }

    // MARK: - Active Preset

    func activePresetID(system: PresetSystem) -> UUID? {
        guard let str = UserDefaults.standard.string(forKey: activeKey(for: system)) else { return nil }
        return UUID(uuidString: str)
    }

    func setActivePreset(_ id: UUID?, system: PresetSystem) {
        UserDefaults.standard.set(id?.uuidString, forKey: activeKey(for: system))
    }

    /// Returns the active preset for the given system, or nil if "Default" is selected.
    ///
    /// nil too for a player who is not Pro (his call, 2026-12-09): a lapsed
    /// subscriber goes back to the original layout, its dress included,
    /// instead of keeping a layout that every way to change ("Écran et
    /// commandes", Customize controls) now answers with the Pro sheet. The
    /// same rule as `activeControllerLayout`. The choice itself is kept, not
    /// cleared: a wrong "not Pro" for a moment costs the player nothing, and
    /// Pro again brings their layout back.
    func activePreset(system: PresetSystem) -> ControlPreset? {
        guard UserDefaults.standard.bool(forKey: "isPro"),
              let id = activePresetID(system: system) else { return nil }
        return loadPresets().first { $0.id == id }
    }

    // (Layout resolution lives in PresetLayoutResolver — the store is pure
    // persistence. The old resolvedPreset merge was replaced when components
    // gained their own size/opacity and screens became part of the layout.)

    /// Convenience: returns presets that are applicable to the given system.
    func presetsForSystem(_ system: PresetSystem) -> [ControlPreset] {
        return loadPresets().filter { $0.systems.system == system }
    }
}
