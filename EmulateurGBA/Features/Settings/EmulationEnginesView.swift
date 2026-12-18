//
//  EmulationEnginesView.swift
//  EmulateurGBA
//
//  What runs each console, on its own screen.
//
//  Replaces a single About row that read "mGBA / melonDS / MesenCE /
//  PCSX-ReARMed" on one line beside its label (five cores since the Nintendo
//  64's Mupen64Plus-Next). That worked at two cores,
//  truncated at four, and would have got worse with every console added, which
//  is the shape of problem a row cannot be styled out of.
//
//  So it becomes a link, and the space buys something the old row never said:
//  WHICH core runs WHICH console. That mapping exists nowhere else in the app.
//  The licences are here too, but they are not the point: Settings → General →
//  Legal Notice & Licenses remains the complete legal surface, with copyrights.
//  This screen is the plain-language answer to "what is actually emulating my
//  game", and it is the honest place to say which cores we patch (MesenCE and
//  Mupen64Plus-Next), which the GPL asks be stated.
//

import SwiftUI

struct EmulationEnginesView: View {
    struct Engine: Identifiable {
        let name: String
        let licence: String
        let consoles: [PixelConsole]
        /// Consoles whose drawing does not exist yet (the PSP, 2026-10-10),
        /// as stored system types: shown by their lettered pill and name, the
        /// stand-in every console surface uses until the art lands. Move one
        /// into `consoles` with its drawing.
        var undrawn: [String] = []
        /// How many changes we make to it, stated where there are any: because
        /// the licence asks, and because "used without modification" was
        /// shipped as a falsehood about MesenCE until 2026-08-17. One change
        /// and several read differently, so the count picks the sentence.
        let patches: Int
        var id: String { name }
    }

    // Ordered the way the consoles arrived, which is also the order a
    // long-time user would recognise. Internal and static so
    // `EngineAndLegalCoverageTests` can hold it to the consoles, the patch
    // folders and the Legal page.
    static let engines: [Engine] = [
        Engine(name: "mGBA", licence: "MPL-2.0",
               consoles: [.gb, .gbc, .gba], patches: 0),
        Engine(name: "melonDS", licence: "GPL-3.0",
               // Two patches since 1.3.3 (`Vendor/melonds-ios/patches`), which
               // this row said nothing of until 2026-10-08 while the Legal page did.
               consoles: [.nds], patches: 2),
        // Four consoles since 1.3.4: the Master System and the Game Gear ride
        // the same core and its one patch.
        Engine(name: "MesenCE", licence: "GPL-3.0",
               consoles: [.snes, .nes, .sms, .gg], patches: 1),
        Engine(name: "PCSX-ReARMed", licence: "GPL-2.0 or later",
               consoles: [.ps1], patches: 0),
        // Ten patches (`Vendor/n64-ios/patches`, 0006 to 0010 added in
        // 1.3.4), and its picture drawn by ParaLLEl-RDP through MoltenVK,
        // which the Legal page names.
        Engine(name: "Mupen64Plus-Next", licence: "GPL-2.0 or later",
               consoles: [.n64], patches: 10),
        // Two patches (`Vendor/blastem-ios/patches`).
        Engine(name: "BlastEm", licence: "GPL-3.0 or later",
               consoles: [.md], patches: 2),
        // PPSSPP's own libretro port, two patches (`Vendor/ppsspp-ios/patches`:
        // 0001 since 1.3.4, the PSP's memory found outside the 4-6 GB band when
        // it is full; 0002 since 1.3.5, a game that stopped for good is
        // reported instead of freezing). Its picture is drawn through MoltenVK
        // like the Nintendo 64's.
        Engine(name: "PPSSPP", licence: "GPL-2.0 or later",
               consoles: [.psp], patches: 2),
        // Azahar, the 3DS (1.3.5), its patches in `Vendor/azahar-ios/patches`
        // (in 1.3.6, 0022: a personal Mii for the games that need one; 0023:
        // a jump to the missing Home Menu, a game's manual, wakes the game;
        // 0024 and 0025: two CPU instructions FastInterp ran wrong, a VMOV
        // form and VFP short vectors).
        // Its picture is drawn through MoltenVK like the PSP's.
        Engine(name: "Azahar", licence: "GPL-3.0 or later",
               consoles: [.n3ds], patches: 25),
    ]

    var body: some View {
        LandscapeListSwitch(title: NSLocalizedString("settings.core", comment: "")) {
            List {
                ForEach(Self.engines) { engine in
                    Section {
                        ForEach(engine.consoles, id: \.self) { console in
                            HStack(spacing: 12) {
                                PixelConsoleIcon(console: console)
                                    .frame(width: 36, height: 36)
                                Text(console.label)
                                Spacer()
                            }
                        }
                        ForEach(engine.undrawn, id: \.self) { system in
                            HStack(spacing: 12) {
                                ConsolePill(systemType: system)
                                    .frame(width: 36, height: 36)
                                Text(SystemColor.name(system))
                                Spacer()
                            }
                        }
                    } header: {
                        // Core names are project names and stay unlocalized, the
                        // same rule the old row followed.
                        Text(engine.name)
                    } footer: {
                        Text(String(format: NSLocalizedString(
                            engine.patches > 1 ? "settings.engines.footer.patches"
                                : engine.patches == 1 ? "settings.engines.footer.patched"
                                : "settings.engines.footer", comment: ""),
                                    engine.licence))
                    }
                    .landscapeGlassRow()
                }
            }
        }
        .navigationTitle(NSLocalizedString("settings.core", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
    }
}
