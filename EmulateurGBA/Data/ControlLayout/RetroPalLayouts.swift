//
//  RetroPalLayouts.swift
//  EmulateurGBA
//
//  The ready-made "Retro Pal" layouts (1.3.6, his plan of 2026-12-07): one per
//  console, made by him in the editor on his own devices, exported with the
//  DEBUG "Export" row (`exportJSON`), then bundled as `RetroPalLayouts.json`.
//  A Pro player takes one from the in-game chooser (`LayoutChooserView`) or
//  with "Use the Retro Pal Pro layout" in the editor: it is COPIED into
//  their own presets and made active, so the store, the resolver and the
//  editor treat it as any preset of theirs, and they can adjust it. The same
//  layouts dress the "use your whole screen" Pro sheet.
//
//  A preset stores ONE portrait and ONE landscape layout as fractions of the
//  window, so an iPad (4:3) needs its own: the bundle holds one entry per
//  console AND device family, `{"family": "iphone"|"ipad", "preset": {...}}`,
//  the preset exactly as the store writes it. The iPhone one carries the
//  iPhone Duo's two screens too (`ControlPreset.duo`). A console with none
//  bundled for this device simply offers none.
//

import Foundation
import UIKit

enum RetroPalLayouts {
    static let resourceName = "RetroPalLayouts"

    enum Family: String, Codable { case iphone, ipad }

    struct Entry: Codable {
        let family: Family
        let preset: ControlPreset
    }

    /// The family this device takes its layouts from (the iPhone Duo is an iPhone).
    static var currentFamily: Family {
        UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone
    }

    /// The bundled layouts, read once. Empty when the file is absent or holds
    /// none yet: every caller then offers nothing, never an empty layout.
    static let all: [Entry] = {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return decode(data)
    }()

    static func decode(_ data: Data) -> [Entry] {
        (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    /// The families the app offers a ready-made layout on. The iPad waits for
    /// 1.3.7 (his call, 2026-12-10): there, no Retro Pal Pro row in the
    /// chooser, no "Use" item in the editor, and the generic Pro sheet, even
    /// if an iPad entry reaches the bundle early. Customize controls and
    /// "Screen and controls" stay on the iPad. Add `.ipad` here to open it.
    static let offeredFamilies: Set<Family> = [.iphone]

    /// This console's ready-made layout for this device family, if one is
    /// bundled and the family is offered. The ONE door every surface uses.
    static func layout(for system: PresetSystem, family: Family = currentFamily,
                       in entries: [Entry] = all) -> ControlPreset? {
        guard offeredFamilies.contains(family) else { return nil }
        return entries.first { $0.family == family && $0.preset.systems.system == system }?.preset
    }

    /// A copy for the player's own list: a new id, the localized name.
    static func copyForPlayer(_ layout: ControlPreset, existingNames: [String]) -> ControlPreset {
        ControlPreset(name: uniqueName(base: NSLocalizedString("layout.retroPal.name", comment: ""),
                                              existing: existingNames),
                             systems: layout.systems, portrait: layout.portrait,
                             landscape: layout.landscape, opacity: layout.opacity,
                             scale: layout.scale, useJoystick: layout.useJoystick, duo: layout.duo)
    }

    /// Adds this console's ready-made layout to the player's presets and makes
    /// it the active one. Returns the copy, or nil when none is bundled.
    @discardableResult
    static func use(for system: PresetSystem, store: ControlLayoutStore = .shared) -> ControlPreset? {
        guard let layout = layout(for: system) else { return nil }
        let copy = copyForPlayer(layout, existingNames: store.loadPresets().map(\.name))
        store.addPreset(copy)
        store.setActivePreset(copy.id, system: system)
        return copy
    }

    /// A preset holds this ready-made layout unchanged (name and id aside):
    /// the in-game chooser shows such a copy as the Retro Pal Pro row and
    /// selects it again rather than adding another copy.
    static func matches(_ preset: ControlPreset, _ layout: ControlPreset) -> Bool {
        preset.systems.system == layout.systems.system
            && preset.portrait == layout.portrait
            && preset.landscape == layout.landscape
            && preset.duo == layout.duo
            && preset.opacity == layout.opacity
            && preset.scale == layout.scale
            && preset.useJoystick == layout.useJoystick
    }

    // MARK: - Names

    /// The short tag a new preset is named after (his examples: "GBA", "3DS",
    /// "PSP_4"). Proper nouns, not localized.
    static func shortTag(_ system: PresetSystem) -> String {
        switch system {
        case .gba: return "GBA"
        case .gbc: return "GBC"
        case .nds: return "DS"
        case .snes: return "SNES"
        case .nes: return "NES"
        case .ps1: return "PS1"
        case .n64: return "N64"
        case .md: return "MD"
        case .sms: return "SMS"
        case .gg: return "GG"
        case .psp: return "PSP"
        case .n3ds: return "3DS"
        }
    }

    /// `base`, or `base_2`, `base_3`... the first one no preset already has.
    static func uniqueName(base: String, existing: [String]) -> String {
        let taken = Set(existing)
        guard taken.contains(base) else { return base }
        var n = 2
        while taken.contains("\(base)_\(n)") { n += 1 }
        return "\(base)_\(n)"
    }

    // MARK: - Export (DEBUG: how his layouts reach the bundle)

    /// The preset as the bundled file holds it, pretty-printed so a diff of the
    /// bundle reads. Shared with the system share sheet as a `.json` file.
    static func exportJSON(_ preset: ControlPreset) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(preset)
    }
}
