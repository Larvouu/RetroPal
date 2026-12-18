//
//  ControlsShowcase.swift
//  EmulateurGBA
//
//  What the "use your whole screen" Pro sheet shows (1.3.6, his plan of
//  2026-12-07, part B): the console's Retro Pal layout drawn on THIS device,
//  in the Invisible skin (a layout of one's own always plays undressed), with
//  the game's own picture in its screens. Which windows it draws follows his
//  rule: on their side only, except the two-screen consoles (DS, 3DS), which
//  show upright too; on the iPhone Duo the inner screen on its side, plus the
//  outer screen on its side too for the DS and the 3DS (his call, 2026-12-10:
//  where his Duo layouts are; upright, the outer screen had none of his).
//
//  The picture: the frame on screen when the sheet opens from a game; from
//  Settings, the newest save picture of the last played game that has a
//  layout here; in a DEBUG build with none, a bundled presentation screen
//  (`LibraryPresentation`, read under `#if DEBUG` only). With no picture, or
//  a game whose console has no layout yet, the sheet keeps its former hero.
//

import UIKit
import CoreData

enum ControlsShowcase {

    /// One window the sheet draws: its size and safe area as the game reads
    /// them on this device, and the Duo screen it is (nil off a Duo).
    struct Window: Equatable {
        let size: CGSize
        let insets: UIEdgeInsets
        let duo: DuoScreen?
        var isLandscape: Bool { size.width > size.height }
    }

    /// Everything one sheet needs: the console, its layout, the picture.
    struct Content {
        let system: PresetSystem
        let layout: ControlPreset
        let picture: UIImage?
    }

    /// Whether the console shows its upright window too: the two-screen
    /// consoles, whose upright page is where a layout changes the most.
    static func showsUpright(_ system: PresetSystem) -> Bool {
        system == .nds || system == .n3ds
    }

    // MARK: - Windows

    /// The windows to draw for `system`, in order, from this device's own
    /// window (`current`, its size and insets as the game reads them) and,
    /// for the other orientation, its size turned and the insets the system
    /// gives there.
    static func windows(for system: PresetSystem, current: Window) -> [Window] {
        if current.duo != nil {
            var list: [Window] = [duoWindow(.inner, landscape: true)]
            // The outer screen ON ITS SIDE (his call, 2026-12-10): his Duo
            // layouts place both screens that way, so upright it would show
            // the Duo's built-in page instead of his.
            if showsUpright(system) { list.insert(duoWindow(.outer, landscape: true), at: 0) }
            return list
        }
        let landscape = oriented(current, landscape: true)
        guard showsUpright(system) else { return [landscape] }
        return [oriented(current, landscape: false), landscape]
    }

    /// The iPhone Duo's two windows as the Duo reports them (the values the
    /// Duo pages are built on: `DuoPreviewWindow`, read 2026-11-27): the
    /// inner screen on its side with the 84-point status column, the outer
    /// screen upright with it at its side. Fixed values, because the sheet is
    /// on one screen and draws the other.
    static func duoWindow(_ screen: DuoScreen, landscape: Bool) -> Window {
        switch (screen, landscape) {
        case (.inner, true):
            return Window(size: CGSize(width: 951, height: 669),
                          insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84), duo: .inner)
        case (.inner, false):
            return Window(size: CGSize(width: 669, height: 951),
                          insets: UIEdgeInsets(top: 82, left: 0, bottom: 34, right: 0), duo: .inner)
        case (.outer, true):
            return Window(size: CGSize(width: 678, height: 466),
                          insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84), duo: .outer)
        case (.outer, false):
            return Window(size: CGSize(width: 466, height: 678),
                          insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84), duo: .outer)
        }
    }

    /// This device's window in one orientation. The current one as it is;
    /// the other one turned, with the insets an iPhone gives there: the
    /// notch or island side, 59 points on its side and on top upright, the
    /// home indicator 21 points on its side and 34 upright; a phone without
    /// a home indicator (an iPhone SE) has none on its side and the 20-point
    /// status bar upright. An iPad keeps the same insets both ways (status
    /// bar and home indicator, top and bottom).
    static func oriented(_ current: Window, landscape: Bool) -> Window {
        guard current.isLandscape != landscape else { return current }
        let size = CGSize(width: current.size.height, height: current.size.width)
        if UIDevice.current.userInterfaceIdiom == .pad {
            return Window(size: size, insets: current.insets, duo: nil)
        }
        let i = current.insets
        // Measured on this phone: the larger side inset on its side is the
        // notch's, the top inset upright is the notch's too.
        let notch = landscape ? i.top : max(i.left, i.right)
        let hasHomeIndicator = i.bottom > 0
        let insets: UIEdgeInsets
        if landscape {
            insets = notch > 24
                ? UIEdgeInsets(top: 0, left: notch, bottom: hasHomeIndicator ? 21 : 0, right: notch)
                : .zero
        } else {
            insets = notch > 0
                ? UIEdgeInsets(top: notch, left: 0, bottom: hasHomeIndicator ? 34 : 0, right: 0)
                : UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)
        }
        return Window(size: size, insets: insets, duo: nil)
    }

    // MARK: - The picture

    /// The picture of a game that is not running: its newest save picture
    /// (the quick-save first, then the newest slot), the one the library
    /// shows. The DS's and the 3DS's are their top screen only.
    static func savedPicture(romFilePath: String) -> UIImage? {
        let romName = BatterySaveImporter.romBasename(forStoredFilename: romFilePath)
        guard !romName.isEmpty else { return nil }
        let manager = SaveStateManager(romName: romName)
        if let image = manager.loadPreviewImage(slot: SaveStateManager.autoSaveSlotIndex) { return image }
        let newest = manager.allManualSlots()
            .filter { $0.exists }
            .max { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        return newest.flatMap { manager.loadPreviewImage(slot: $0.slotIndex) }
    }

    /// The layout family of a stored `systemType` (GB and GBC are one).
    static func presetSystem(systemType: String?) -> PresetSystem? {
        switch ROMSystemType(rawValue: systemType ?? "") {
        case .gb?, .gbc?: return .gbc
        case .gba?: return .gba
        case .nds?: return .nds
        case .snes?: return .snes
        case .nes?: return .nes
        case .ps1?: return .ps1
        case .n64?: return .n64
        case .md?: return .md
        case .sms?: return .sms
        case .gg?: return .gg
        case .psp?: return .psp
        case .n3ds?: return .n3ds
        case nil: return nil
        }
    }

    /// The sheet's content outside a game (Settings): the most recently
    /// played game whose console has a Retro Pal layout for this device AND
    /// a save picture, so the layout is never drawn around an empty screen.
    /// In a DEBUG build with none, the first console with a layout, on its
    /// presentation screen. nil otherwise: the sheet then keeps its former
    /// hero card.
    static func contentOutsideGame(context: NSManagedObjectContext) -> Content? {
        let request = NSFetchRequest<GameEntity>(entityName: "GameEntity")
        request.predicate = NSPredicate(format: "lastPlayedAt != nil")
        request.sortDescriptors = [NSSortDescriptor(key: "lastPlayedAt", ascending: false)]
        request.fetchLimit = 50
        for game in (try? context.fetch(request)) ?? [] {
            guard let system = presetSystem(systemType: game.systemType),
                  let layout = RetroPalLayouts.layout(for: system),
                  let picture = game.romFilePath.flatMap(savedPicture(romFilePath:)) else { continue }
            return Content(system: system, layout: layout, picture: picture)
        }
        for system in PresetSystem.allCases {
            if let layout = RetroPalLayouts.layout(for: system),
               let picture = presentationPicture(for: system) {
                return Content(system: system, layout: layout, picture: picture)
            }
        }
        return nil
    }

    /// DEBUG only: a bundled presentation screen of the console, for a device
    /// with no game of it (his iPhone Duo simulator). Always nil in a release
    /// build (the `#if DEBUG` below), whatever the bundle holds.
    static func presentationPicture(for system: PresetSystem) -> UIImage? {
        #if DEBUG
        let key: String
        switch system {
        case .n3ds: key = "nds"   // no 3DS screen in the set: the DS's, top screen
        default: key = system.rawValue
        }
        guard let demo = LibraryPresentation.catalogue.first(where: { $0.system == key }) else { return nil }
        return LibraryPresentation.cover(forROMPath: LibraryPresentation.pathPrefix + demo.asset)
        #else
        return nil
        #endif
    }

    // MARK: - Splitting the picture over two screens

    /// The picture each screen shows. A two-screen console's picture is
    /// either both screens stacked (a still taken from a running game) or the
    /// top screen alone (a save picture, a presentation screen): stacked, it
    /// is cut in two the way the game draws it (the 3DS's lower screen 320 of
    /// 400 columns, centred); alone, the top screen gets it and the lower one
    /// stays dark. One-screen consoles: the whole picture.
    static func screenImages(_ picture: UIImage?, system: PresetSystem) -> (top: UIImage?, bottom: UIImage?) {
        guard let picture, let cg = picture.cgImage else { return (picture, nil) }
        guard system == .nds || system == .n3ds else { return (picture, nil) }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        // A stacked still is about twice as tall as one screen (DS 256x384,
        // 3DS 400x480); a single screen is wider than tall.
        guard h > w * 1.05 else { return (picture, nil) }
        let top = CGRect(x: 0, y: 0, width: w, height: (h / 2).rounded(.down))
        let bottomWidth = system == .n3ds ? w * 320 / 400 : w
        let bottom = CGRect(x: ((w - bottomWidth) / 2).rounded(.down), y: top.height,
                            width: bottomWidth.rounded(.down), height: h - top.height)
        func crop(_ r: CGRect) -> UIImage? {
            cg.cropping(to: r.integral).map { UIImage(cgImage: $0) }
        }
        return (crop(top), crop(bottom))
    }
}
