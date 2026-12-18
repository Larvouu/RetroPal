//
//  DuoAdjust.swift
//  EmulateurGBA
//
//  The in-game page on the iPhone Duo (1.3.6, his review of 2026-11-27).
//
//  THE BASE. On the Duo the game draws the page every other device draws for a
//  window that size: the iPhone page on the outer screen, the iPad page on the
//  inner one (`PresetLayoutResolver.defaultGeometry`, the shared engine). The
//  page of its own the Duo had from 2026-11-14 was taken out on 2026-11-27, at
//  his review.
//
//  THE ADJUSTMENTS. On that base, his notes per console and per Duo window move
//  what they name, and only that: `page` returns the base with those moves, or
//  nil for a console not adjusted yet (which then draws the base untouched).
//  The result is drawn through the free-layout path the game already uses for
//  a custom layout (screens and controls at any place), with the base's own
//  control looks, and with `DuoDress`, the few things the dress places
//  differently.
//
//  EVERY OTHER DEVICE IS UNTOUCHED: this runs only with a `DuoScreen`, which
//  exists only when the window's screen is one of the Duo's panels. The engine
//  files are not modified.
//
//  It imports UIKit for `UIEdgeInsets` only, as `EmulatorLayoutGeometry` does;
//  no view code, so the Linux harness runs it (with its own UIEdgeInsets).
//

import UIKit

/// What the dress draws differently on an adjusted Duo page. Every field nil or
/// false = the dress draws as it does on the base.
struct DuoDress: Equatable {
    /// GB / GBC: where the brand, PHONES and the speaker stand (each nil =
    /// the base's place). The rect is the space each is centred and fitted in:
    /// the mark at its natural size shrunk to fit, PHONES and the speaker
    /// centred in it at their natural size.
    var gbBrand: CGRect?
    var gbPhones: CGRect?
    var gbSpeaker: CGRect?
    /// GB / GBC: the brand's size against its base size (his outer-screen
    /// note: 15 % bigger).
    var gbBrandScale: CGFloat = 1
    /// GB / GBC: PHONES and the speaker against their base size (his outer-screen
    /// note: 10 % bigger).
    var gbDecalScale: CGFloat = 1
    /// GB / GBC: the picture's surround, kept where the base drew it while the
    /// picture grows inside it (inner screen upright); nil = grown from the
    /// picture, as on the base.
    var gbSurround: CGRect?
    /// GB / GBC (2026-12-04): the mark with no plate, the icon and word in the
    /// body colour, to read on the surround it sits in.
    var gbBareBrand = false
    /// GB / GBC: the speaker's height against its base height, its bottom kept
    /// (outer screen upright: 30 % shorter).
    var gbSpeakerHeightScale: CGFloat = 1
    /// GB / GBC: PHONES's size against its base size (inner screen upright: 25 % smaller).
    var gbPhonesScale: CGFloat = 1
    /// GB / GBC on the outer screen on its side: the speaker keeps out of PHONES's
    /// badge, in the part of its room under it (2026-12-04, second round).
    var gbSpeakerBelowPhones = false
    /// GB / GBC on its side: the surround's extra height above the picture
    /// (nil = the base's 14 points), so the mark has a band inside it.
    var gbSurroundTop: CGFloat?
    /// GBA: where the brand stands (nil = the base's place). The mark is
    /// centred in the rect at its size, shrunk to fit; a zero-height rect only
    /// gives its x (the mark keeps the base's height).
    var gbaBrand: CGRect?
    /// GBA on its side: the POWER mark under CLIP instead of between the
    /// picture's frame and CLIP (that gap is the grown picture's).
    var gbaPowerUnderClip = false
    /// GBA on the outer screen on its side: the room the speaker is centred in
    /// (over A and B, as on the Game Boy's Duo page), nil = the base's place.
    var gbaSpeaker: CGRect?
    /// GBA on the inner screen upright: the speaker turned a quarter, 40 % larger,
    /// centred in this room (2026-12-04, second round); nil = the base's place.
    var gbaUprightSpeaker: CGRect?
    /// GBA / SNES on its side (2026-12-04): L and R moved down off their
    /// shoulder recess, which stays where these frames put it (nil = drawn
    /// from L and R as on the base).
    var shoulderRecessL: CGRect?
    var shoulderRecessR: CGRect?
    /// L and R's corner radius against their usual one (`ShoulderButton.cornerScale`);
    /// their seat in the dress follows.
    var shoulderCornerScale: CGFloat = 1
    /// DS: the pieces removed (his notes: the speakers, the two lights, the brand).
    var ndsNoSpeakers = false
    var ndsNoLights = false
    /// DS upright on the Duo: the two speakers and the two lights drawn at the
    /// iPhone's pitch (the base spreads them with its gutters, which the Duo's
    /// wide upper screens make the iPad's), each speaker centred in its gutter
    /// on the upper screen's middle, the lights in the right gutter between the
    /// two screens (his note, 2026-11-30: redraw them the correct way).
    var ndsCompactSpeakers = false
    /// 3DS on the Duo: where its mark stands (nil = none, as the DS's inner
    /// page has none), and its speakers drawn in the gutters beside the upper
    /// screen upright, as the DS's are there.
    var ctrBrand: CGRect?
    var ctrSpeakersBesideUpper = false
    /// 3DS: the mark where and as the iPhone's own page draws it upright
    /// (`ConsoleSkinView`'s `drawCTRBrand`: engraved under the lower screen),
    /// on the outer screen upright, laid out as that page (his note of 2026-11-30).
    var ctrPhoneBrand = false
    /// 3DS: the mark as large as its room lets it (70 % of the room's height,
    /// past the 34-point cap the side page has), his inner-screen note of
    /// 2026-11-30 ("takes the room it can").
    var ctrBrandFills = false
    /// 3DS (2026-12-04, second round): the mark's height against the one it would
    /// have, and drawn engraved in the shell with no plate (the iPhone's upright
    /// look) instead of on its plate.
    var ctrBrandScale: CGFloat = 1
    var ctrBrandEngraved = false
    /// 3DS on its side: L, ZL, R and ZR glued under the screens, rounded only
    /// at their two bottom corners (`FlushEdge.top`), his note of 2026-11-30.
    var ctrShouldersUnderScreens = false
    /// 3DS: MENU and CLIP without their seat (the carved surround and the dark
    /// shape under the key), his inner-screen note of 2026-11-30.
    var ctrNoMenuClipSeat = false
    /// 3DS: L, ZL, R and ZR without their seat (the carved surround), his
    /// inner-screen note of 2026-12-02.
    var ctrNoShoulderSeat = false
    var ndsNoBrand = false
    /// DS: the mark with no plate, its icon and word as the plate showed them,
    /// centred in this room (nil = none, or the base's plate); his note of
    /// 2026-12-04: the inner screen upright keeps its mark, without its pill.
    var ndsBareBrand: CGRect?
    /// NES upright on the outer screen: the mark at the bottom left, centred on
    /// the cross's x and on SELECT and START's pills' y (his note of 2026-11-30).
    var nesBrandAtPad = false
    /// NES upright on the inner screen: the panel round the picture keeps its
    /// skirt on all four sides instead of running the page's width (his note
    /// of 2026-11-30).
    var nesPanelHugsPicture = false
    /// Master System: the room its mark is fitted in (nil = the base's place),
    /// by the base's own rule; `smsBrandFillsWidth`: as wide as the room
    /// instead (his outer-screen note of 2026-11-30: the width of 1 and 2).
    var smsBrand: CGRect?
    var smsBrandFillsWidth = false
    /// Game Gear: the speaker centred here instead of under the cross (his
    /// inner-screen note of 2026-12-02: on the cross's x, centred in the height).
    var ggSpeakerCentre: CGPoint?
    /// Super Nintendo upright: the panel round the picture with the same skirt
    /// on all four sides, not across the page (his note of 2026-12-02).
    var snesPanelHugsPicture = false
    /// Super Nintendo: A B X Y on their own, no disc and no capsules behind
    /// them, as on the inner screen on its side (his note of 2026-12-02).
    var snesBareFaces = false
    /// Super Nintendo (2026-12-04): the room its mark is centred in (nil = the
    /// base's place), with no plate and in the body colour when `snesBareBrand`;
    /// on its side the panel as deep above the picture as `snesPanelTop`.
    var snesBrand: CGRect?
    var snesBareBrand = false
    var snesPanelTop: CGFloat?
    /// Mega Drive: the room its plaque is centred and fitted in (nil = the base's
    /// place), his outer-screen note of 2026-12-02 (on MENU's line).
    var mdBrand: CGRect?
    /// PlayStation: the room its plaque is centred in, as large as fits (nil =
    /// the base's place), his notes of 2026-12-02.
    var ps1Brand: CGRect?
    /// PlayStation: the plaque's plate in the cross plateaus' colour (his
    /// outer-screen note of 2026-12-02).
    var ps1BrandOnPlateauTone = false
    /// PSP: the room its plaque is centred in (nil = the base's place above the
    /// triangle), clear of the cross's column (2026-12-04, second round).
    var pspBrand: CGRect?
    /// Nintendo 64 on its side: the plaque this much larger than its base size
    /// (his outer-screen note of 2026-12-02: 20 % bigger).
    var n64BrandScale: CGFloat = 1
    /// Nintendo 64 upright on the inner screen: the room its plaque is centred
    /// and fitted in, on L and R's line between them (nil = the base's place).
    var n64Brand: CGRect?
    /// Nintendo 64 inner screen on its side: L and R glued under the picture's
    /// frame, rounded only at their bottom corners, the 3DS's look on the Duo
    /// (`FlushEdge.top`), his note of 2026-12-02 (fourth round).
    var n64ShouldersUnderScreen = false
    /// DS: the mark moved by this much from where the base draws it (it moves
    /// with the lower screen and MENU on the outer screen upright); zero = in place.
    var ndsBrandOffset: CGFloat = 0
}

/// An adjusted Duo page: the screens, each control's centre and DRAWN size,
/// and what the dress places differently.
struct DuoPage: Equatable {
    var screens: [ScreenComponent: CGRect]
    var controls: [ControlElement: CGRect]
    var dress: DuoDress
}

enum DuoAdjust {

    /// The base page as drawn: the shared engine's geometry for this window,
    /// each control at the size it is DRAWN at: `polished` (the GBA's wide
    /// SELECT and START, the DS's bottom row and its wide shoulders upright),
    /// then the per-control drawn scale the base applies about each control's
    /// centre (`ControlLayoutDefaults.n64PhoneScale`, which on an iPad-sized
    /// window is the thumbs' scale: the cross at 0.80, the faces at 0.85),
    /// exactly as `TouchControlsView.applyDefaultLayout` draws them.
    static func base(system: PresetSystem, windowSize: CGSize,
                     insets: UIEdgeInsets) -> (screens: [ScreenComponent: CGRect], controls: [ControlElement: CGRect]) {
        let landscape = windowSize.width > windowSize.height
        let g = PresetLayoutResolver.defaultGeometry(system: system, isLandscape: landscape,
                                                     viewSize: windowSize, safeInsets: insets)
        let family = LayoutFamily.of(windowSize)
        var controls: [ControlElement: CGRect] = [:]
        for (e, v) in g.buttons {
            let f = ControlLayoutDefaults.n64PhoneScale(e, isLandscape: landscape, family: family, system: system)
            let w = v.baseSize.width * f, h = v.baseSize.height * f
            controls[e] = CGRect(x: v.center.x - w / 2, y: v.center.y - h / 2, width: w, height: h)
        }
        return (g.screens, controls)
    }

    /// The adjusted page for one console on one Duo window, or nil when this
    /// console keeps the base there (no note of his yet).
    static func page(system: PresetSystem, screen: DuoScreen, windowSize: CGSize,
                     insets: UIEdgeInsets) -> DuoPage? {
        switch system {
        case .gbc:
            return gameBoy(screen: screen, windowSize: windowSize, insets: insets)
        case .gg:
            // The Game Gear stands on the Game Boy's page (`ControlLayoutDefaults.sega8Bit`):
            // his Game Boy notes, on its own dress (his ask, 2026-11-30).
            return gameBoy(screen: screen, windowSize: windowSize, insets: insets, system: .gg)
        case .gba:
            return gameBoyAdvance(screen: screen, windowSize: windowSize, insets: insets)
        case .nds:
            return nintendoDS(screen: screen, windowSize: windowSize, insets: insets)
        case .n3ds:
            return nintendo3DS(screen: screen, windowSize: windowSize, insets: insets)
        case .nes:
            return nesNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .sms:
            return smsNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .snes:
            return snesNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .md:
            return megaDriveNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .ps1:
            return playStationNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .psp:
            return pspNotes(screen: screen, windowSize: windowSize, insets: insets)
        case .n64:
            return n64Notes(screen: screen, windowSize: windowSize, insets: insets)
        default:
            return nil
        }
    }

    // MARK: - With a controller (2026-12-05)

    /// The iPhone Duo's page with a controller attached (his ask, 2026-12-05):
    /// the touch controls are gone, so every console's screens take the most
    /// room the window gives them (the whole outer window, the inner one's safe
    /// area), keeping their shape; MENU, the one control left, centred a few
    /// points under them where it fits, else the engine's place over the picture
    /// as a floating button (`controllerOverPictureOpacity`). The two-screen consoles:
    /// side by side on their side, as large as the width allows, touching;
    /// stacked upright, as large as the height allows, touching, the pair
    /// centred in the window. Read by the game and by the controller layout
    /// editor, as the shared engine's controller geometry is everywhere else.
    static func controllerGeometry(system: PresetSystem, screen: DuoScreen, windowSize: CGSize,
                                   insets: UIEdgeInsets) -> PresetLayoutResolver.DefaultGeometry {
        let landscape = windowSize.width > windowSize.height
        let g = PresetLayoutResolver.defaultGeometry(system: system, isLandscape: landscape,
                                                     viewSize: windowSize, safeInsets: insets,
                                                     controllerConnected: true)
        // On the outer screen the whole window, the status column and the home
        // indicator's band included (his note, 2026-12-05: the status bar is hidden
        // in game there); on the inner screen its safe area.
        let room = screen == .outer
            ? CGRect(origin: .zero, size: windowSize)
            : CGRect(x: insets.left, y: insets.top,
                     width: windowSize.width - insets.left - insets.right,
                     height: windowSize.height - insets.top - insets.bottom)
        var screens: [ScreenComponent: CGRect] = [:]
        switch system {
        case .nds, .n3ds:
            // The two pictures' shapes: the DS 4:3 and 4:3, the 3DS 5:3 over 4:3.
            let upper: CGFloat = system == .n3ds ? ctrUpperAspect : dsAspect
            let lower: CGFloat = dsAspect
            if landscape {
                // Side by side, one height h: widths upper*h + lower*h = the room's width.
                var h = room.width / (upper + lower)
                if h > room.height { h = room.height }
                let total = (upper + lower) * h
                let x0 = room.midX - total / 2, y0 = room.midY - h / 2
                screens[.top] = CGRect(x: x0, y: y0, width: upper * h, height: h)
                screens[.bottom] = CGRect(x: x0 + upper * h, y: y0, width: lower * h, height: h)
            } else {
                // Stacked: heights w/upper + w/lower (each as wide as it can be,
                // the narrower one centred under the wider).
                let wUpper = room.width, hUpper = wUpper / upper
                let hLowerAtFull = room.width / lower
                // Scale both down together until the pair fits the height.
                let s = min(1, room.height / (hUpper + min(hLowerAtFull, hUpper)))
                let uh = hUpper * s, uw = wUpper * s
                let lh = min(hLowerAtFull, hUpper) * s, lw = lh * lower
                let total = uh + lh
                let y0 = room.midY - total / 2
                screens[.top] = CGRect(x: room.midX - uw / 2, y: y0, width: uw, height: uh)
                screens[.bottom] = CGRect(x: room.midX - lw / 2, y: y0 + uh, width: lw, height: lh)
            }
        default:
            let aspect = PresetLayoutResolver.displayAspect(system)
            screens[.main] = fit(aspect, in: room)
        }
        // MENU (his note, 2026-12-05): centred across under the screens, a few points
        // below them, where it fits inside the window; else beside them where a side
        // band holds it; only otherwise where the engine puts it with a controller,
        // over the picture (`controllerOverPictureOpacity`).
        var buttons = g.buttons
        if let menu = buttons[.btnMenu] {
            let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
            let pictures = screens.values.reduce(CGRect.null) { $0.union($1) }
            let floor = screen == .outer ? windowSize.height : windowSize.height - insets.bottom
            let y = pictures.maxY + 8 * k + menu.baseSize.height / 2
            if !pictures.isNull, y + menu.baseSize.height / 2 <= floor {
                buttons[.btnMenu] = (CGPoint(x: pictures.midX, y: y), menu.baseSize)
            } else if !pictures.isNull {
                // No room under them: beside them, in the wider free side band, at the
                // engine's height, if it fits there whole; else over the picture.
                let right = screen == .outer ? windowSize.width : windowSize.width - insets.right
                let left = screen == .outer ? 0 : insets.left
                let margin = 4 * k
                let rightGap = right - pictures.maxX, leftGap = pictures.minX - left
                let gap = max(rightGap, leftGap)
                if gap >= menu.baseSize.width + 2 * margin {
                    let x = rightGap >= leftGap ? (pictures.maxX + right) / 2 : (left + pictures.minX) / 2
                    let half = menu.baseSize.height / 2
                    let y = min(max(menu.center.y, half + margin), floor - half - margin)
                    buttons[.btnMenu] = (CGPoint(x: x, y: y), menu.baseSize)
                }
            }
        }
        return PresetLayoutResolver.DefaultGeometry(screens: screens, controlsFrame: g.controlsFrame,
                                                    buttons: buttons)
    }

    /// MENU's opacity with a controller when it stands over a picture (his ask,
    /// 2026-12-05: a floating button at 0.7); fully opaque where it does not.
    static let controllerOverPictureOpacity: CGFloat = 0.7

    // MARK: - Shared moves

    /// Moves a set of rects by the same offset.
    static func shift(_ rects: inout [ControlElement: CGRect], _ elements: [ControlElement],
                      dx: CGFloat = 0, dy: CGFloat = 0) {
        for e in elements { rects[e] = rects[e]?.offsetBy(dx: dx, dy: dy) }
    }

    /// Upside down on its side (the status column at the LEFT, the camera at
    /// the top left), the base moves a phone page's cross right to clear the
    /// camera, which puts it under the picture. The Duo's page keeps the cross at
    /// the x it has the other way round (his choice for the Game Boy,
    /// 2026-11-27, kept for every console on the base).
    static func crossToNormalSide(_ controls: inout [ControlElement: CGRect], system: PresetSystem,
                                  windowSize: CGSize, insets: UIEdgeInsets) {
        guard insets.left > insets.right, let pad = controls[.dpad] else { return }
        let normal = PresetLayoutResolver.defaultGeometry(
            system: system, isLandscape: windowSize.width > windowSize.height, viewSize: windowSize,
            safeInsets: UIEdgeInsets(top: insets.top, left: insets.right,
                                     bottom: insets.bottom, right: insets.left))
        if let centre = normal.buttons[.dpad]?.center.x {
            shift(&controls, [.dpad], dx: centre - pad.midX)
        }
    }

    /// The largest rect of `aspect` inside `room`, centred.
    static func fit(_ aspect: CGFloat, in room: CGRect) -> CGRect {
        guard room.width > 0, room.height > 0, aspect > 0 else { return .zero }
        var w = room.width, h = w / aspect
        if h > room.height { h = room.height; w = h * aspect }
        return CGRect(x: room.midX - w / 2, y: room.midY - h / 2, width: w, height: h)
    }

    // MARK: - Game Boy and Game Boy Color (his notes, 2026-11-27)

    /// Outer screen upright: as on the base. Outer on its side: the picture's
    /// block centred vertically, the cross and A B lowered for the thumbs,
    /// PHONES and the speaker above them, the mark at the bottom, 15 % bigger.
    /// Inner upright: the picture bigger in the base's surround. Inner on its
    /// side: the mark at the bottom.
    static func gameBoy(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets,
                        system: PresetSystem = .gbc) -> DuoPage? {
        // The Game Gear's dress has no PHONES, speaker over the buttons or DOT
        // MATRIX: its speaker and its mark follow the cross on their own.
        let gameGear = system == .gg
        let base = base(system: system, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var controls = base.controls
        var dress = DuoDress()
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        switch (screen, wide) {
        case (.outer, true):
            // The picture's block: the picture, its surround (14 pt frame, the
            // row under it), and SELECT, MENU and START in that row.
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            let frame = 14 * k
            let blockTop = picture.minY - frame
            let rowBottom = row.compactMap { controls[$0]?.maxY }.max() ?? picture.maxY
            let gap = EmulatorLayoutGeometry.gbcLandscapeRowGap * k
            let blockBottom = rowBottom + gap
            let blockH = blockBottom - blockTop
            let dy = (H - blockH) / 2 - blockTop
            picture = picture.offsetBy(dx: 0, dy: dy)
            shift(&controls, row, dy: dy)
            // The thumbs: the cross and A B as low as the home indicator lets
            // them, their x kept. Upside down (the camera's column at the LEFT)
            // the base moves the cross right to clear the camera, which puts it
            // under the picture's surround; lowered, it is clear of the camera
            // (at the top left), so it keeps the x it has the other way round
            // (his choice, 2026-11-27).
            let floor = H - max(insets.bottom, 8) - 6
            // The Game Gear keeps its thumbs where its page has them: its
            // speaker stands under the cross and there is no room under it
            // once the cross is lowered (seen in the render, 2026-11-30).
            if gameGear {
                // Camera at the top left: the cross at the x it has the other way
                // round, clear of the surround, as on the Game Boy.
                crossToNormalSide(&controls, system: system, windowSize: windowSize, insets: insets)
                // 1 and 2 right by half of 1's width (his note, 2026-12-02).
                if let one = controls[.btnB] { shift(&controls, [.btnA, .btnB], dx: one.width / 2) }
                dress.gbBrand = CGRect(x: 0, y: blockBottom + dy, width: W,
                                       height: max(0, H - (blockBottom + dy)))
                break
            }
            crossToNormalSide(&controls, system: system, windowSize: windowSize, insets: insets)
            if let pad = controls[.dpad] { shift(&controls, [.dpad], dy: floor - pad.maxY) }
            let faces = [controls[.btnA], controls[.btnB]].compactMap { $0 }
            if let low = faces.map(\.maxY).max() { shift(&controls, [.btnA, .btnB], dy: floor - low) }
            // PHONES over the cross, the speaker over A B: each centred in the
            // room between the window's top edge and its control, ten percent
            // larger than their phone size (his notes, 2026-11-30).
            if !gameGear, let pad = controls[.dpad] {
                dress.gbPhones = CGRect(x: pad.minX, y: 0, width: pad.width, height: pad.minY)
            }
            let facesNow = [controls[.btnA], controls[.btnB]].compactMap { $0 }
            if !gameGear, let top = facesNow.map(\.minY).min(), let left = facesNow.map(\.minX).min(),
               let right = facesNow.map(\.maxX).max() {
                dress.gbSpeaker = CGRect(x: left, y: 0, width: right - left, height: top)
            }
            dress.gbDecalScale = 1.1
            // A and B 1.25 times larger, their bottom kept, growing right
            // (2026-12-04); the speaker over them follows.
            scaleBlock(&controls, [.btnA, .btnB], by: 1.25, anchorX: 0, anchorY: 1)
            let grown = [controls[.btnA], controls[.btnB]].compactMap { $0 }
            if let top = grown.map(\.minY).min(), let left = grown.map(\.minX).min(),
               let right = grown.map(\.maxX).max(), let clip = controls[.btnClip] {
                // PHONES centred between CLIP's bottom and the A B pill's top (the
                // pill reaches 6 points past the buttons), on CLIP's column
                // (2026-12-04, second round); the speaker in the room left between
                // PHONES and the pill.
                let pillTop = top - 6 * k
                let phonesRoom = CGRect(x: clip.midX - 80 * k, y: clip.maxY, width: 160 * k,
                                        height: max(0, pillTop - clip.maxY))
                dress.gbPhones = phonesRoom
                dress.gbSpeaker = CGRect(x: left, y: 0, width: right - left, height: top)
                dress.gbSpeakerBelowPhones = true
            }
            // The mark inside the surround, in a band above the picture as deep
            // as the row's band under it, no plate, in the body colour (2026-12-04,
            // as on the inner screen on its side).
            // The band under the picture (its row and gaps): blockBottom and the
            // picture's bottom are both before the shift by dy, so dy cancels.
            let rowBand = blockBottom - (picture.maxY - dy)
            let extra = max(frame, rowBand)
            dress.gbSurroundTop = extra
            dress.gbBrand = CGRect(x: picture.minX, y: picture.minY - extra, width: picture.width,
                                   height: max(0, extra))
            dress.gbBareBrand = true
        case (.inner, false):
            // The Game Gear (his notes, 2026-12-02): CLIP where MENU stood, in
            // the bottom row beside START; MENU centred across the page, just
            // under the surround (`GameGearSkin.surroundRect` upright: 30 points
            // under the picture, inside an 8-point edge) with an 8-point gap.
            if gameGear {
                if let menu = controls[.btnMenu], let clip = controls[.btnClip] {
                    controls[.btnClip] = CGRect(x: menu.midX - clip.width / 2, y: menu.midY - clip.height / 2,
                                                width: clip.width, height: clip.height)
                    let surroundBottom = min(picture.maxY + 30 * k, H - 8 * k)
                    controls[.btnMenu] = CGRect(x: W / 2 - menu.width / 2, y: surroundBottom + 8 * k,
                                                width: menu.width, height: menu.height)
                }
                // The cross and 1 2 up by half the cross's height (second round).
                if let pad = controls[.dpad] {
                    shift(&controls, [.dpad, .btnA, .btnB], dy: -pad.height / 2)
                }
                break
            }
            menuAndClipLevel(&controls)
            // The surround stays where the base draws it (the picture inset by
            // the iPad's side, `EmulatorLayoutGeometry.tabletGBCSurroundSide`);
            // the picture grows into it, leaving the phone's margins for the LED
            // and BATTERY on its left and the DOT MATRIX band above it.
            let side = EmulatorLayoutGeometry.tabletGBCSurroundSide * k
            let edge = 8 * k
            let surround = picture.insetBy(dx: -side, dy: -side)
                .intersection(CGRect(x: 0, y: 0, width: W, height: H).insetBy(dx: edge, dy: edge))
            dress.gbSurround = surround
            let padH = phoneGBCPadH * k, padV = phoneGBCPadV * k
            let room = CGRect(x: surround.minX + padH, y: surround.minY + padV,
                              width: surround.width - 2 * padH, height: surround.height - 2 * padV)
            let aspect = picture.width / max(1, picture.height)
            let grown = fit(aspect, in: room)
            if grown.width > picture.width { picture = grown }
            // 2026-12-04: CLIP on A's x; the cross and A B up by a fifth of the
            // cross's height; PHONES (below); the mark inside the surround,
            // between the picture's bottom and the surround's, no plate.
            if let a = controls[.btnA], let clip = controls[.btnClip] {
                shift(&controls, [.btnClip], dx: a.midX - clip.midX)
            }
            if let pad = controls[.dpad] {
                shift(&controls, [.dpad, .btnA, .btnB], dy: -pad.height * 0.2)
            }
            // PHONES (second round, 2026-12-04): centred across, between START's
            // bottom and the window's bottom, a quarter smaller.
            if let start = controls[.btnStart] {
                dress.gbPhones = CGRect(x: 0, y: start.maxY, width: W, height: max(0, H - start.maxY))
                dress.gbPhonesScale = 0.75
            }
            dress.gbBrand = CGRect(x: surround.minX, y: picture.maxY, width: surround.width,
                                   height: max(0, surround.maxY - picture.maxY))
            dress.gbBareBrand = true
        case (.inner, true):
            // The Game Gear's speaker on the cross's x, centred in the height
            // (his note, 2026-12-02).
            if gameGear, let pad = controls[.dpad] {
                // The cross, 1 2 and CLIP up by half the cross's height (second
                // round); the speaker keeps its place.
                dress.ggSpeakerCentre = CGPoint(x: pad.midX, y: H / 2)
                shift(&controls, [.dpad, .btnA, .btnB, .btnClip], dy: -pad.height / 2)
            }
            // The mark: bottom centre, centred between the surround's bottom
            // and the window's bottom, shrunk to fit clear of the row of
            // SELECT, MENU and START.
            let frame = 14 * k
            let gap = EmulatorLayoutGeometry.gbcLandscapeRowGap * k
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            let rowBottom = row.compactMap { controls[$0]?.maxY }.max() ?? picture.maxY + frame
            let surroundBottom = rowBottom + gap
            if gameGear {
                // Centred between the surround's bottom and the window's bottom
                // edge (his note, 2026-11-30: it sat higher, centred above the
                // home indicator).
                dress.gbBrand = CGRect(x: 0, y: surroundBottom, width: W,
                                       height: max(0, H - surroundBottom))
                break
            }
            // 2026-12-04: A and B 1.25 times larger, their bottom kept, growing
            // left; the surround as deep above the picture as under it, the mark
            // in that band, no plate, in the body colour.
            scaleBlock(&controls, [.btnA, .btnB], by: 1.25, anchorX: 1, anchorY: 1)
            let extra = surroundBottom - picture.maxY
            dress.gbSurroundTop = extra
            dress.gbBrand = CGRect(x: picture.minX, y: picture.minY - extra, width: picture.width,
                                   height: max(0, extra))
            dress.gbBareBrand = true
        case (.outer, false):
            // The Game Gear (his notes, 2026-12-02): CLIP on START's line, the two
            // one block centred across the page, two thirds of CLIP's width
            // apart, CLIP on the left and START on the right.
            if !gameGear {
                // 2026-12-04: A and B 1.25 times larger, their centre's height
                // and right kept, growing left; the speaker 30 % shorter, its
                // bottom kept. Collisions are left for his review.
                scaleBlock(&controls, [.btnA, .btnB], by: 1.25, anchorX: 1, anchorY: 0.5)
                dress.gbSpeakerHeightScale = 0.7
            }
            if gameGear {
                if let clip = controls[.btnClip], let start = controls[.btnStart] {
                    let gap = clip.width * 2 / 3
                    let left = W / 2 - (clip.width + gap + start.width) / 2
                    controls[.btnClip] = CGRect(x: left, y: start.midY - clip.height / 2,
                                                width: clip.width, height: clip.height)
                    controls[.btnStart] = CGRect(x: left + clip.width + gap, y: start.minY,
                                                 width: start.width, height: start.height)
                }
                break
            }
            menuAndClipLevel(&controls)
        }
        return DuoPage(screens: [.main: picture], controls: controls, dress: dress)
    }

    /// A and B (and their pill) `factor` times larger about the anchor point of
    /// their block (unit coordinates: 0 = min, 0.5 = centre, 1 = max), each
    /// button's offset from it scaled too (his notes, 2026-12-04).
    static func scaleBlock(_ controls: inout [ControlElement: CGRect], _ elements: [ControlElement],
                           by factor: CGFloat, anchorX: CGFloat, anchorY: CGFloat) {
        let block = elements.compactMap { controls[$0] }.reduce(CGRect.null) { $0.union($1) }
        guard !block.isNull else { return }
        let ax = block.minX + block.width * anchorX, ay = block.minY + block.height * anchorY
        for e in elements {
            guard let f = controls[e] else { continue }
            let w = f.width * factor, h = f.height * factor
            let cx = ax + (f.midX - ax) * factor, cy = ay + (f.midY - ay) * factor
            controls[e] = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
        }
    }

    /// MENU and CLIP on one height, the average of theirs, each keeping its x
    /// (his note, 2026-11-30, the Game Boy upright on both screens).
    static func menuAndClipLevel(_ controls: inout [ControlElement: CGRect]) {
        guard let menu = controls[.btnMenu], let clip = controls[.btnClip] else { return }
        let y = (menu.midY + clip.midY) / 2
        shift(&controls, [.btnMenu], dy: y - menu.midY)
        shift(&controls, [.btnClip], dy: y - clip.midY)
    }

    // MARK: - Game Boy Advance (his notes, 2026-11-27)

    /// Outer upright: CLIP under MENU, the mark on B's row between the cross and
    /// B. Outer on its side: A and B moved right until A stands on CLIP's line,
    /// then the picture's block grown into the room. Inner upright: the mark on
    /// MENU's line. Inner on its side: the picture's block grown, A and B kept.
    static func gameBoyAdvance(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let base = base(system: .gba, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var controls = base.controls
        var dress = DuoDress()
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        switch (screen, wide) {
        case (.outer, false):
            // 2026-12-04: L and R half as wide again, toward the middle (the
            // shoulder areas, drawn from them, follow); A and B 1.25 times
            // larger, their centre's height and right kept, growing left.
            if let l = controls[.btnL] {
                controls[.btnL] = CGRect(x: l.minX, y: l.minY, width: l.width * 1.5, height: l.height)
            }
            if let r = controls[.btnR] {
                controls[.btnR] = CGRect(x: r.maxX - r.width * 1.5, y: r.minY, width: r.width * 1.5, height: r.height)
            }
            scaleBlock(&controls, [.btnA, .btnB], by: 1.25, anchorX: 1, anchorY: 0.5)
            // CLIP on MENU's line (his "horizontally aligned with the menu
            // button": the same x), at its own height.
            if let menu = controls[.btnMenu], let clip = controls[.btnClip] {
                shift(&controls, [.btnClip], dx: menu.midX - clip.midX)
            }
            // The mark on B's row, centred between the cross and B.
            if let pad = controls[.dpad], let b = controls[.btnB] {
                dress.gbaBrand = CGRect(x: pad.maxX, y: b.midY - 40, width: max(0, b.minX - pad.maxX),
                                        height: 80)
            }
        case (.inner, false):
            // The mark on MENU's line (its x), where the base puts its height.
            if let menu = controls[.btnMenu] {
                dress.gbaBrand = CGRect(x: menu.midX - 1, y: 0, width: 2, height: 0)
            }
            // The cross and A B up by 15 % of the cross's height (2026-12-04).
            if let pad = controls[.dpad] {
                shift(&controls, [.dpad, .btnA, .btnB], dy: -pad.height * 0.15)
            }
            // The speaker under START, centred across (2026-12-04, second round).
            if let start = controls[.btnStart] {
                dress.gbaUprightSpeaker = CGRect(x: 0, y: start.maxY, width: W, height: max(0, H - start.maxY))
            }
            // A, lifted, would meet CLIP above it: CLIP rises to stay 4 points clear.
            if let a = controls[.btnA], let clip = controls[.btnClip], clip.maxY > a.minY - 4 * k,
               clip.maxX > a.minX, clip.minX < a.maxX {
                shift(&controls, [.btnClip], dy: a.minY - 4 * k - clip.maxY)
            }
        case (_, true):
            crossToNormalSide(&controls, system: .gba, windowSize: windowSize, insets: insets)
            if screen == .outer, let clip = controls[.btnClip], let a = controls[.btnA] {
                // First A and B, together, right until A's centre is on CLIP's.
                shift(&controls, [.btnA, .btnB], dx: clip.midX - a.midX)
            }
            picture = grownGBAPicture(picture, controls: controls, windowSize: windowSize,
                                      insets: insets, scale: k)
            // The POWER mark leaves the gap between the frame and CLIP, which the
            // grown block takes, for the room under CLIP.
            dress.gbaPowerUnderClip = true
            // 2026-12-04.
            if screen == .outer {
                // The cross and A B where the Game Boy's Duo page has them on this
                // window (A B grown 1.25, growing right), the speaker over A B at
                // the gap it keeps from them there.
                if let gb = gameBoy(screen: .outer, windowSize: windowSize, insets: insets) {
                    for e in [ControlElement.dpad, .btnA, .btnB] {
                        if let to = gb.controls[e] { controls[e] = to }
                    }
                    // The speaker centred between CLIP's bottom and A's top, on the
                    // faces' column (2026-12-04, second round).
                    if let room = gb.dress.gbSpeaker, let clip = controls[.btnClip], let a = controls[.btnA] {
                        dress.gbaSpeaker = CGRect(x: room.minX, y: clip.maxY, width: room.width,
                                                  height: max(0, a.minY - clip.maxY))
                    }
                }
            } else {
                // A and B 1.25 times larger, their bottom kept, growing left; L
                // and R down to just above the cross (half its height above it),
                // their recess left where it was, their corners half as round.
                scaleBlock(&controls, [.btnA, .btnB], by: 1.25, anchorX: 1, anchorY: 1)
                if let pad = controls[.dpad], let l = controls[.btnL], let r = controls[.btnR] {
                    dress.shoulderRecessL = l
                    dress.shoulderRecessR = r
                    let y = pad.minY - pad.height / 2 - l.height / 2
                    shift(&controls, [.btnL], dy: y - l.midY)
                    shift(&controls, [.btnR], dy: y - r.midY)
                    dress.shoulderCornerScale = 0.5
                }
            }
            // The row under the picture follows its bottom (the base's gap).
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            if let menu = controls[.btnMenu], let old = base.screens[.main] {
                let dy = picture.maxY - old.maxY
                shift(&controls, row, dy: dy)
                // ... and spreads with its width, SELECT and START keeping
                // their distance to the picture's edges, MENU in the middle.
                shift(&controls, [.btnSelect], dx: picture.minX - old.minX)
                shift(&controls, [.btnStart], dx: picture.maxX - old.maxX)
                shift(&controls, [.btnMenu], dx: picture.midX - menu.midX)
            }
        }
        return DuoPage(screens: [.main: picture], controls: controls, dress: dress)
    }

    /// The GBA's picture on its side grown as large as its block (the picture,
    /// its frame, the row under it) fits without touching anything around it:
    /// the cross, A and B, L and R, CLIP and the POWER mark beside it, the
    /// window and its insets. It keeps its aspect and its centre's x; it grows
    /// downward from its top, the room above it being the mark's.
    static func grownGBAPicture(_ picture: CGRect, controls: [ControlElement: CGRect],
                                windowSize: CGSize, insets: UIEdgeInsets, scale k: CGFloat) -> CGRect {
        let aspect = picture.width / max(1, picture.height)
        let side = 8 * k, top = 12 * k, clear = 10 * k
        let rowH = controls[.btnMenu]?.height ?? 0
        let rowGap = (controls[.btnMenu].map { $0.minY - picture.maxY } ?? 6 * k)
        let below = rowGap + rowH + 10 * k
        // Everything the block must stay clear of.
        let others: [ControlElement] = [.dpad, .btnA, .btnB, .btnL, .btnR, .btnClip]
        let obstacles = others.compactMap { controls[$0] }
        let leftLimit = obstacles.filter { $0.midX < picture.midX }.map(\.maxX).max() ?? insets.left
        let rightLimit = obstacles.filter { $0.midX > picture.midX }.map(\.minX).min()
            ?? (windowSize.width - insets.right)
        let bottomLimit = windowSize.height - max(insets.bottom, 8) - 6
        // The block's top stays where the base's is: the mark is above it.
        let blockTop = picture.minY - top
        let cx = picture.midX
        let halfRoom = min(cx - leftLimit, rightLimit - cx) - clear - side
        let maxW = 2 * halfRoom
        let maxH = bottomLimit - clear - blockTop - top - below
        var w = maxW, h = w / aspect
        if h > maxH { h = maxH; w = h * aspect }
        guard w > picture.width else { return picture }
        return CGRect(x: cx - w / 2, y: picture.minY, width: w, height: h)
    }

    // MARK: - Nintendo DS (his notes, 2026-11-27)

    /// The DS's screens are 4:3 each.
    static let dsAspect: CGFloat = 256.0 / 192.0

    /// Outer upright: no speakers, no lights; the lower screen down until its
    /// bottom is level with L and R's, MENU (and the mark) with it; the upper
    /// screen grown from its top down to the base's gap above the lower one.
    /// Outer on its side: L and R lying down under the screens. Inner upright:
    /// the upper screen near the full width, no speakers, lights or mark; the
    /// lower screen with its top on L and R's top, between the cross and the
    /// diamond; MIC left of SELECT; MENU and CLIP mirrored at the two edges.
    /// Inner on its side: L and R a quarter shorter, lying down, just under the
    /// screens.
    /// `dsOnly`: false when the 3DS builds on this page (`ctrOnDSPage`): his DS
    /// notes of 2026-12-04 are the DS's alone, and the 3DS's page stays as he
    /// validated it.
    static func nintendoDS(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets,
                           dsOnly: Bool = true) -> DuoPage? {
        let base = base(system: .nds, windowSize: windowSize, insets: insets)
        guard var top = base.screens[.top], var bottom = base.screens[.bottom] else { return nil }
        var controls = base.controls
        var dress = DuoDress()
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        switch (screen, wide) {
        case (.outer, false):
            dress.ndsCompactSpeakers = true
            // The base's gap between the two screens.
            let gap = bottom.minY - top.maxY
            // The lower block (the lower screen, MENU, and the mark the dress
            // draws on MENU) down until the lower screen's bottom is level with
            // L and R's bottom.
            if let l = controls[.btnL] {
                let dy = l.maxY - bottom.maxY
                bottom = bottom.offsetBy(dx: 0, dy: dy)
                shift(&controls, [.btnMenu], dy: dy)
                dress.ndsBrandOffset = dy
            }
            // The upper screen keeps its top and grows (4:3) until its bottom
            // is the base's gap above the lower screen; full size, under the
            // clock (his choice), centred on the lower screen.
            let h = bottom.minY - gap - top.minY
            let w = h * dsAspect
            if h > top.height {
                top = CGRect(x: bottom.midX - w / 2, y: top.minY, width: w, height: h)
            }
            // MENU, and the mark with it, further down until MENU's centre is
            // level with X's (his note, 2026-11-30).
            if let menu = controls[.btnMenu], let x = controls[.btnX] {
                let more = x.midY - menu.midY
                shift(&controls, [.btnMenu], dy: more)
                dress.ndsBrandOffset += more
            }
        case (_, true):
            // L and R lying down: the bar turned (on the inner screen a quarter
            // shorter first), just under the screens, each centred on its old
            // x and kept inside the window.
            let shorter: CGFloat = screen == .inner ? 0.75 : 1
            // "Just below the screens": a 4-point gap (6 put the bar a point
            // into the cross on the outer screen, where the camera's column
            // leaves it no room to slide left).
            let gap = 4 * k
            // What a bar must stay clear of: the thumbs and the small buttons.
            let others: [ControlElement] = [.dpad, .btnA, .btnB, .btnX, .btnY,
                                            .btnSelect, .btnStart, .btnMenu, .btnClip, .btnMic]
            for e in [ControlElement.btnL, .btnR] {
                guard let f = controls[e] else { continue }
                let long = f.height * shorter, thin = f.width
                let y = max(top.maxY, bottom.maxY) + gap
                let lo = insets.left + 4 * k, hi = W - insets.right - 4 * k - long
                var x = min(max(f.midX - long / 2, lo), hi)
                // Where it meets a control on its row, it slides outward (L to
                // the left, R to the right) until it clears it, inside the window.
                let row = CGRect(x: 0, y: y, width: W, height: thin)
                let blocking = others.compactMap { controls[$0] }.filter { $0.intersects(row) }
                for b in blocking where CGRect(x: x, y: y, width: long, height: thin).intersects(b) {
                    x = e == .btnL ? min(x, b.minX - gap - long) : max(x, b.maxX + gap)
                }
                x = min(max(x, lo), hi)
                controls[e] = CGRect(x: x, y: y, width: long, height: thin)
            }
            let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
            if !dsOnly {
                // The 3DS's page: none of the DS's notes of 2026-12-04.
            } else if screen == .outer {
                // 2026-12-04: the cross left and A B X Y right, each by half the
                // cross's width.
                if let pad = controls[.dpad] {
                    shift(&controls, [.dpad], dx: -pad.width / 2)
                    shift(&controls, faces, dx: pad.width / 2)
                }
                // L and R 15 % shorter, their top kept (second round).
                for e in [ControlElement.btnL, .btnR] {
                    if let f = controls[e] { controls[e] = CGRect(x: f.minX, y: f.minY, width: f.width, height: f.height * 0.85) }
                }
                // MIC stood where B now goes: it moves left of B, on its line.
                if let mic = controls[.btnMic], let b = controls[.btnB], let y = controls[.btnY],
                   mic.intersects(b) || mic.intersects(y) {
                    let left = min(b.minX, y.minX) - 6 * k - mic.width
                    controls[.btnMic] = CGRect(x: left, y: b.midY - mic.height / 2, width: mic.width, height: mic.height)
                }
            } else {
                // 2026-12-04: the cross and A B X Y up by A's height (as far as L
                // and R's row lets them); MIC under A B X Y at the gap it had to
                // them; L and R half as wide again, toward the middle.
                if let a = controls[.btnA] {
                    let before = faces.compactMap { controls[$0] }.reduce(CGRect.null) { $0.union($1) }
                    // As much of A's height as keeps them 4 points under L and R's
                    // row (the screens and that row leave no room for more).
                    let block = ([.dpad] + faces).compactMap { controls[$0] }.reduce(CGRect.null) { $0.union($1) }
                    let rowBottom = [controls[.btnL], controls[.btnR]].compactMap { $0?.maxY }.max() ?? 0
                    let lift = min(a.height, max(0, block.minY - (rowBottom + 4 * k)))
                    shift(&controls, [.dpad] + faces, dy: -lift)
                    if let mic = controls[.btnMic], !before.isNull {
                        let gap = mic.minY - before.maxY
                        let after = faces.compactMap { controls[$0] }.reduce(CGRect.null) { $0.union($1) }
                        controls[.btnMic] = CGRect(x: after.midX - mic.width / 2, y: after.maxY + max(gap, 4 * k),
                                                   width: mic.width, height: mic.height)
                    }
                }
                if let l = controls[.btnL] {
                    controls[.btnL] = CGRect(x: l.minX, y: l.minY, width: l.width * 1.5, height: l.height)
                }
                if let r = controls[.btnR] {
                    controls[.btnR] = CGRect(x: r.maxX - r.width * 1.5, y: r.minY, width: r.width * 1.5, height: r.height)
                }
            }
        case (.inner, false):
            dress.ndsCompactSpeakers = true
            dress.ndsNoBrand = true
            let margin = 14 * k
            let mid = H / 2
            // The upper screen near the full width, its bottom no lower than
            // the window's middle.
            let maxW = W - 2 * margin
            let maxH = (mid - top.minY).rounded(.down)
            var w = maxW, h = w / dsAspect
            if h > maxH { h = maxH; w = h * dsAspect }
            // Up by half the room between the window's top edge and the
            // screen's top (his note, 2026-11-30: no room under it, some above).
            let lift = top.minY / 2
            top = CGRect(x: (W - w) / 2, y: top.minY - lift, width: w, height: h)
            // The lower screen: its top on L and R's top, as large as fits
            // between the cross and the diamond (his choice), centred there.
            if let l = controls[.btnL], let pad = controls[.dpad] {
                let faces = [ControlElement.btnA, .btnB, .btnX, .btnY].compactMap { controls[$0] }
                let left = pad.maxX + margin
                let right = (faces.map(\.minX).min() ?? W) - margin
                // Down to the top of SELECT and START, which stand under it.
                let row = [controls[.btnSelect], controls[.btnStart]].compactMap { $0 }
                let floor = (row.map(\.minY).min() ?? H) - margin
                let room = CGRect(x: left, y: l.minY, width: max(0, right - left),
                                  height: max(0, floor - l.minY))
                var lw = room.width, lh = lw / dsAspect
                if lh > room.height { lh = room.height; lw = lh * dsAspect }
                if lw <= bottom.width {
                    bottom = CGRect(x: room.midX - lw / 2, y: l.minY, width: lw, height: lh)
                } else {
                    bottom = CGRect(x: room.midX - bottom.width / 2, y: l.minY,
                                    width: bottom.width, height: bottom.height)
                }
                // Ten percent bigger, about its centre, whatever it then meets
                // (his note, 2026-11-30: to see how it renders).
                bottom = bottom.insetBy(dx: -bottom.width * 0.05, dy: -bottom.height * 0.05)
            }
            // MIC left of SELECT, narrowed to the gap between the cross and SELECT.
            if let mic = controls[.btnMic], let sel = controls[.btnSelect], let pad = controls[.dpad] {
                let gapL = pad.maxX + 6 * k, gapR = sel.minX - 6 * k
                let mw = min(mic.width, max(0, gapR - gapL))
                controls[.btnMic] = CGRect(x: gapR - mw, y: sel.midY - mic.height / 2,
                                           width: mw, height: mic.height)
            }
            // MENU on today's CLIP x, centred between R's bottom and X's top;
            // CLIP the mirror of it at the left edge.
            if let clip = base.controls[.btnClip], let menu = controls[.btnMenu],
               let r = controls[.btnR], let x = controls[.btnX] {
                let cy = (r.maxY + x.minY) / 2
                controls[.btnMenu] = CGRect(x: clip.midX - menu.width / 2, y: cy - menu.height / 2,
                                            width: menu.width, height: menu.height)
                let mirrorX = W - clip.midX
                controls[.btnClip] = CGRect(x: mirrorX - clip.width / 2, y: cy - clip.height / 2,
                                            width: clip.width, height: clip.height)
            }
            // Second round (2026-12-04): the cross and A B X Y up by half X's height;
            // CLIP centred between L's bottom and the cross's top, MENU on its line.
            // (Done before the screens: the lower one takes X's new centre.)
            // The DS's alone (`dsOnly`), as is everything below dated 2026-12-04.
            let faceKeys: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
            if dsOnly, let x = controls[.btnX] {
                shift(&controls, [.dpad] + faceKeys, dy: -x.height / 2)
            }
            if dsOnly, let l = controls[.btnL], let pad = controls[.dpad], let clip = controls[.btnClip] {
                let y = (l.maxY + pad.minY) / 2
                shift(&controls, [.btnClip], dy: y - clip.midY)
                if let menu = controls[.btnMenu] { shift(&controls, [.btnMenu], dy: y - menu.midY) }
            }
            // 2026-12-04: the upper screen A's width from each side, its centre
            // and shape kept; the lower screen down until its bottom is X's centre.
            if dsOnly, let a = controls[.btnA] {
                let w = W - 2 * a.width, h = w / dsAspect
                top = CGRect(x: top.midX - w / 2, y: top.midY - h / 2, width: w, height: h)
            }
            if dsOnly, let x = controls[.btnX] {
                bottom = bottom.offsetBy(dx: 0, dy: x.midY - bottom.maxY)
            }
            // The mark, without its pill, across between the cross and the faces,
            // its centre level with the two lights (2026-12-04), which the dress
            // centres in the gap between the two screens (`drawDuoSpeakersAndLights`).
            if dsOnly, let pad = controls[.dpad] {
                let faces = [ControlElement.btnA, .btnB, .btnX, .btnY].compactMap { controls[$0] }
                let lo = pad.maxX + 8 * k, hi = (faces.map(\.minX).min() ?? W) - 8 * k
                let lightsY = (top.maxY + bottom.minY) / 2
                let half = max(0, (bottom.minY - top.maxY) / 2)
                dress.ndsBareBrand = CGRect(x: lo, y: lightsY - half, width: max(0, hi - lo), height: 2 * half)
            }
        }
        return DuoPage(screens: [.top: top, .bottom: bottom], controls: controls, dress: dress)
    }

    // MARK: - Nintendo 3DS (his ask, 2026-11-30: the Retro Pal DS mirrored)

    /// The 3DS's upper screen is 5:3 (400 x 240), its lower one 4:3 (320 x 240).
    static let ctrUpperAspect: CGFloat = 400.0 / 240.0

    /// The 3DS on the Duo stands where the DS's Duo page stands (his ask: "the
    /// exact same position of controls and screens as the NDS, as far as it
    /// can"), in its own shapes and sizes: the upper screen the DS's upper box
    /// at 5:3, the lower one the DS's; every control the DS has at the DS's
    /// centre, at the 3DS's size, L and R the DS's bars. Its own three parts,
    /// as on a New 3DS (2026-11-30):
    /// - upright, ZL and ZR above L and R; the circle pad above the cross, the
    ///   C-stick above the faces (on the outer screen those three 15 % smaller,
    ///   his choice: the column under L is 178 points for 210); on the inner
    ///   screen MENU and CLIP under the lower screen, as the real one has its
    ///   HOME and SELECT there, the C-stick taking MENU's place;
    /// - on its side, ZL and ZR beside L and R toward the middle, the circle pad
    ///   outside the cross on its line, the C-stick inside the faces on theirs.
    static func nintendo3DS(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let wide = windowSize.width > windowSize.height
        switch (screen, wide) {
        case (.outer, false):
            return ctrOuterUpright(windowSize: windowSize, insets: insets)
        case (_, true):
            return ctrOnItsSide(screen: screen, windowSize: windowSize, insets: insets)
        case (.inner, false):
            return ctrInnerUpright(windowSize: windowSize, insets: insets)
        }
    }

    /// The 3DS laid on the DS's Duo page (his ask of 2026-11-30, first round),
    /// which his second round of 2026-11-30 keeps for the inner screen upright
    /// (`ctrInnerUpright`) and for the shoulders' x on its side (`ctrOnItsSide`).
    static func ctrOnDSPage(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        guard let ds = nintendoDS(screen: screen, windowSize: windowSize, insets: insets, dsOnly: false),
              var top = ds.screens[.top], let bottom = ds.screens[.bottom] else { return nil }
        let own = base(system: .n3ds, windowSize: windowSize, insets: insets).controls
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = windowSize.width > windowSize.height
        let gap = 6 * k
        let floor = windowSize.height - max(insets.bottom, 8) - 6
        // The upper screen in the DS's box at 5:3: as wide as the box upright
        // (shorter), fitted in it on its side.
        if wide {
            top = fit(ctrUpperAspect, in: top)
        } else {
            top = CGRect(x: top.minX, y: top.minY, width: top.width, height: top.width / ctrUpperAspect)
        }
        /// The 3DS's own size of `e` (times `scale`), centred on `centre`.
        func sized(_ e: ControlElement, _ centre: CGPoint, scale: CGFloat = 1) -> CGRect? {
            guard let size = own[e]?.size else { return nil }
            let w = size.width * scale, h = size.height * scale
            return CGRect(x: centre.x - w / 2, y: centre.y - h / 2, width: w, height: h)
        }
        func mid(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
        var c: [ControlElement: CGRect] = [:]
        for (e, f) in ds.controls {
            if e == .btnL || e == .btnR { c[e] = f; continue }
            if let r = sized(e, mid(f)) { c[e] = r }
        }
        let faceKeys: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
        if !wide {
            let small: CGFloat = screen == .outer ? 0.85 : 1
            // ZL and ZR above L and R, the same bar.
            for (shoulder, second) in [(ControlElement.btnL, ControlElement.btnL2), (.btnR, .btnR2)] {
                if let f = c[shoulder] { c[second] = f.offsetBy(dx: 0, dy: -(f.height + gap)) }
            }
            // The left column: the cross on the DS's line, the circle pad
            // centred above it under L; when the pad has no room there the
            // cross goes down to the floor first.
            if let l = c[.btnL], let dsPad = c[.dpad],
               var cross = sized(.dpad, mid(dsPad), scale: small),
               let stick = sized(.stickLeft, .zero, scale: small) {
                if cross.minY - gap - (l.maxY + gap) < stick.height {
                    cross = cross.offsetBy(dx: 0, dy: floor - cross.maxY)
                }
                let room = (l.maxY + gap + cross.minY - gap) / 2
                c[.dpad] = cross
                c[.stickLeft] = CGRect(x: cross.midX - stick.width / 2, y: room - stick.height / 2,
                                       width: stick.width, height: stick.height)
            }
            // The right column: the faces down as far as the C-stick needs to
            // stand between R and X (never past the floor), the C-stick centred
            // there; MENU keeps its line with X on the outer screen.
            if let r = c[.btnR], let stick = sized(.stickRight, .zero, scale: small) {
                let faces = faceKeys.compactMap { c[$0] }
                if let xTop = faces.map(\.minY).min(), let low = faces.map(\.maxY).max(),
                   let fl = faces.map(\.minX).min(), let fr = faces.map(\.maxX).max() {
                    let need = r.maxY + gap + stick.height + gap - xTop
                    let dy = max(0, min(need, floor - low))
                    shift(&c, faceKeys, dy: dy)
                    if screen == .outer { shift(&c, [.btnMenu], dy: dy) }
                    let cy = (r.maxY + gap + xTop + dy - gap) / 2
                    c[.stickRight] = CGRect(x: (fl + fr) / 2 - stick.width / 2, y: cy - stick.height / 2,
                                            width: stick.width, height: stick.height)
                }
            }
            // Inner screen: MENU and CLIP under the lower screen, between it and
            // SELECT's row, at its quarter and three quarters.
            if screen == .inner, let sel = c[.btnSelect] {
                let y = (bottom.maxY + sel.minY) / 2
                if let m = c[.btnMenu] {
                    c[.btnMenu] = CGRect(x: bottom.minX + bottom.width * 0.75 - m.width / 2,
                                         y: y - m.height / 2, width: m.width, height: m.height)
                }
                if let cl = c[.btnClip] {
                    c[.btnClip] = CGRect(x: bottom.minX + bottom.width * 0.25 - cl.width / 2,
                                         y: y - cl.height / 2, width: cl.width, height: cl.height)
                }
            }
        } else {
            // ZL and ZR beside L and R, toward the middle, the same bar.
            for (shoulder, second, sign) in [(ControlElement.btnL, ControlElement.btnL2, CGFloat(1)),
                                             (.btnR, .btnR2, -1)] {
                if let f = c[shoulder] { c[second] = f.offsetBy(dx: sign * (f.width + gap), dy: 0) }
            }
            // The circle pad outside the cross on its line (the cross moves in
            // if the pad would leave the window).
            if let pad = c[.dpad], let stick = sized(.stickLeft, .zero) {
                var x = pad.minX - gap - stick.width
                let dx = max(0, 4 - x)
                c[.dpad] = pad.offsetBy(dx: dx, dy: 0)
                x += dx
                c[.stickLeft] = CGRect(x: x, y: pad.midY - stick.height / 2,
                                       width: stick.width, height: stick.height)
            }
            // The C-stick inside the faces, on their middle line.
            let faces = faceKeys.compactMap { c[$0] }
            if let fl = faces.map(\.minX).min(), let ft = faces.map(\.minY).min(),
               let fb = faces.map(\.maxY).max(), let stick = sized(.stickRight, .zero) {
                c[.stickRight] = CGRect(x: fl - gap - stick.width, y: (ft + fb) / 2 - stick.height / 2,
                                        width: stick.width, height: stick.height)
            }
        }
        // Every control the 3DS has is on the page (a missing one would be
        // hidden): any the DS's places left out keeps its own base place.
        for (e, f) in own where c[e] == nil { c[e] = f }
        var dress = DuoDress()
        if !wide {
            // His DS has its speakers beside the upper screen upright: the
            // 3DS's own speakers stand there too.
            dress.ctrSpeakersBesideUpper = true
            // Outer upright: the mark under MENU, as the DS's (its centre on
            // MENU's x, between MENU's bottom and SELECT's top). Inner upright:
            // none, as the DS's.
            if screen == .outer, let m = c[.btnMenu], let sel = c[.btnSelect] {
                dress.ctrBrand = CGRect(x: m.midX - 60 * k, y: m.maxY, width: 120 * k,
                                        height: max(0, sel.minY - m.maxY))
            }
        } else if let m = c[.btnMenu], let pad = c[.dpad] {
            // On its side, as the DS's: on MENU's line, between the cross and MENU.
            dress.ctrBrand = CGRect(x: pad.maxX, y: m.midY - 20 * k, width: max(0, m.minX - pad.maxX),
                                    height: 40 * k)
        }
        return DuoPage(screens: [.top: top, .bottom: bottom], controls: c, dress: dress)
    }

    // MARK: - Nintendo 3DS, his second round (2026-11-30)

    /// Outer screen upright: the 3DS's own iPhone page (the base here), its
    /// upper screen grown as large as keeps that page on the window. The
    /// lower screen, with CLIP, MENU and the four bars beside it, comes down as
    /// far as the controls under it let it: they close up on the row of MIC,
    /// SELECT and START (the C-stick to just above it, the iPhone page's own
    /// rule, the cross, the circle pad and the faces with it), and the lower
    /// screen stands just above them. The upper screen then takes the whole
    /// height above the lower one, touching it, at 5:3, centred. Every control
    /// keeps its place against the others: MIC bottom left on the row of
    /// SELECT and START bottom right, the C-stick under the faces, the cross a
    /// little right of the circle pad. The speakers beside the upper screen
    /// where there is room for them; the mark where the iPhone draws it.
    static func ctrOuterUpright(windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let own = base(system: .n3ds, windowSize: windowSize, insets: insets)
        guard own.screens[.top] != nil, var low = own.screens[.bottom] else { return nil }
        var c = own.controls
        let W = windowSize.width
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let row: [ControlElement] = [.btnMic, .btnSelect, .btnStart]
        let columns: [ControlElement] = [.btnClip, .btnMenu, .btnL, .btnL2, .btnR, .btnR2]
        let block = c.keys.filter { !row.contains($0) && !columns.contains($0) }
        guard let rowTop = row.compactMap({ c[$0]?.minY }).min(),
              let cStick = c[.stickRight] else { return nil }
        // The controls under the lower screen close up on the row: the C-stick
        // 2 points above it (`ControlLayoutDefaults.n3dsPortrait`'s own gap),
        // never past the home indicator.
        let floor = windowSize.height - EmulatorLayoutGeometry.n3dsPortraitBottomReserve
        let lowest = block.compactMap { c[$0]?.maxY }.max() ?? floor
        let down = max(0, min(rowTop - 2 * k - cStick.maxY, floor - lowest))
        shift(&c, Array(block), dy: down)
        // The lower screen (and its columns) just above them, the page's 10-point
        // gap (`blockGap`) between.
        let blockTop = block.compactMap { c[$0]?.minY }.min() ?? low.maxY
        let lowDown = max(0, blockTop - 10 * k - low.maxY)
        low = low.offsetBy(dx: 0, dy: lowDown)
        shift(&c, columns, dy: lowDown)
        // The upper screen: from the window's top edge down to the lower one,
        // 5:3, never wider than the window.
        var h = low.minY, w = h * ctrUpperAspect
        if w > W { w = W; h = w / ctrUpperAspect }
        let upper = CGRect(x: low.midX - w / 2, y: low.minY - h, width: w, height: h)
        var dress = DuoDress()
        dress.ctrSpeakersBesideUpper = true
        // Second round (2026-12-04): the mark (engraved, the iPhone's look) 2.5 times
        // its iPhone size, its centre on B's, across between the circle pad and the
        // faces.
        if let b = c[.btnB], let stick = c[.stickLeft] {
            let faces = [ControlElement.btnA, .btnB, .btnX, .btnY].compactMap { c[$0] }
            let right = faces.map(\.minX).min() ?? W
            let lo = stick.maxX + 8 * k, hi = right - 8 * k
            dress.ctrBrand = CGRect(x: lo, y: b.midY - 40 * k, width: max(0, hi - lo), height: 80 * k)
            dress.ctrBrandScale = 2.5
            dress.ctrBrandEngraved = true
        } else {
            dress.ctrPhoneBrand = true
        }
        return DuoPage(screens: [.top: upper, .bottom: low], controls: c, dress: dress)
    }

    /// On its side, both screens (his notes of 2026-11-30, the same on the
    /// outer and the inner screen):
    /// - the two screens the same height, touching, the whole width together
    ///   (the upper 5:3, the lower 4:3: a third of the width high);
    /// - L, ZL, R and ZR lying down, glued under the screens, rounded only at
    ///   their two bottom corners (`DuoDress.ctrShouldersUnderScreens`), each
    ///   at the x and the size the Duo page gave it (`ctrOnDSPage`);
    /// - every other control placed against the others as on the iPhone's page
    ///   on its side (`ControlLayoutDefaults.n3dsLandscape`): the circle pad
    ///   against the left edge with the cross beside it, a fifth of the cross
    ///   further right; A B X Y in two pills on the right, the C-stick right of
    ///   them on the lower one; CLIP and MENU on the top line in the middle,
    ///   MIC, SELECT and START on the bottom one; the mark between them; that
    ///   middle column centred between the cross and the faces, as on the
    ///   iPhone. Each at the size the base page draws it on this window.
    static func ctrOnItsSide(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        guard let ds = ctrOnDSPage(screen: screen, windowSize: windowSize, insets: insets) else { return nil }
        let own = base(system: .n3ds, windowSize: windowSize, insets: insets).controls
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        func size(_ e: ControlElement) -> CGSize { own[e]?.size ?? .zero }
        func at(_ e: ControlElement, _ x: CGFloat, _ y: CGFloat) -> CGRect {
            let s = size(e)
            return CGRect(x: x - s.width / 2, y: y - s.height / 2, width: s.width, height: s.height)
        }
        let shoulders: [ControlElement] = [.btnL, .btnL2, .btnR, .btnR2]
        let barH = shoulders.compactMap { ds.controls[$0]?.height }.max() ?? 0
        // The two screens, one height, the whole width.
        let screenH = W / 3
        let upperW = screenH * ctrUpperAspect
        let margin = 8 * k, gap = 6 * k
        let floor = H - max(insets.bottom, 8) - 6
        // What the band under the bars needs: the tallest of its columns.
        let face = size(.btnA).width
        let spread = ControlLayoutDefaults.n3dsLandscapeSpread
        let vGap = 4 * k * spread
        let middle = max(size(.btnMenu).height, size(.btnClip).height) + 8 * k
            + max(size(.btnMic).height, size(.btnSelect).height, size(.btnStart).height) + 4 * k
        let need = max(size(.stickLeft).height, 2 * face + vGap, middle)
        // The screens at the top, lowered by half of what is spare (at most
        // the page's margin) so the page does not stick to the top edge.
        let spare = floor - (screenH + barH + margin + need)
        let y0 = max(0, min(spare / 2, margin))
        let upper = CGRect(x: 0, y: y0, width: upperW, height: screenH)
        let lower = CGRect(x: upperW, y: y0, width: W - upperW, height: screenH)
        var c: [ControlElement: CGRect] = [:]
        for e in shoulders {
            if let f = ds.controls[e] { c[e] = CGRect(x: f.minX, y: upper.maxY, width: f.width, height: f.height) }
        }
        // The band under the bars, the iPhone page's arrangement in it.
        let top = upper.maxY + barH + margin
        let bottom = max(top + need, floor)
        let left = max(insets.left, margin), right = W - max(insets.right, margin)
        let midY = (top + bottom) / 2
        let stick = size(.stickLeft), pad = size(.dpad)
        c[.stickLeft] = at(.stickLeft, left + stick.width / 2, midY)
        c[.dpad] = at(.dpad, left + stick.width + gap + pad.width / 2 + pad.width * 0.2, midY)
        let pairGap = 28 * k * face / ControlElement.btnA.defaultNDSLandscapeSize.width * spread
        let rowShift = 26 * k * face / ControlElement.btnA.defaultNDSLandscapeSize.width * spread
        let cStick = size(.stickRight)
        let aX = right - cStick.width / 2 - EmulatorLayoutGeometry.n3dsLandscapeFaceSecondLook * k * 1.5
        let upperY = midY - vGap / 2 - face / 2, lowerY = midY + vGap / 2 + face / 2
        let bX = aX - rowShift
        c[.btnA] = at(.btnA, aX, upperY)
        c[.btnX] = at(.btnX, aX - face - pairGap, upperY)
        c[.btnB] = at(.btnB, bX, lowerY)
        c[.btnY] = at(.btnY, bX - face - pairGap, lowerY)
        c[.stickRight] = at(.stickRight, aX + face / 2 + gap + cStick.width / 2, lowerY)
        // The middle column centred between the cross and the faces, where the
        // iPhone page has it (its window's middle there; the Duo's status
        // column at one side makes this window's middle another place).
        let crossRight = c[.dpad]?.maxX ?? left
        let facesLeft = [ControlElement.btnX, .btnY].compactMap { c[$0]?.minX }.min() ?? right
        let cx = (crossRight + facesLeft) / 2
        let menu = size(.btnMenu), clip = size(.btnClip)
        let lineY = top + max(menu.height, clip.height) / 2
        let middleGap = 32 * k
        c[.btnClip] = at(.btnClip, cx - middleGap / 2 - clip.width / 2, lineY)
        c[.btnMenu] = at(.btnMenu, cx + middleGap / 2 + menu.width / 2, lineY)
        let mic = size(.btnMic), select = size(.btnSelect), start = size(.btnStart)
        let rowY = bottom - 4 * k - max(mic.height, select.height, start.height) / 2
        // The iPhone's gaps, closed up where the room between the cross and
        // the faces is narrower than that row.
        let room = facesLeft - crossRight - 8 * k
        let rowGap = max(4 * k, min(18 * k, (room - mic.width - select.width - start.width) / 2))
        let rowLeft = cx - (mic.width + rowGap + select.width + rowGap + start.width) / 2
        c[.btnMic] = at(.btnMic, rowLeft + mic.width / 2, rowY)
        c[.btnSelect] = at(.btnSelect, rowLeft + mic.width + rowGap + select.width / 2, rowY)
        c[.btnStart] = at(.btnStart, rowLeft + mic.width + rowGap + select.width + rowGap + start.width / 2, rowY)
        for (e, f) in own where c[e] == nil { c[e] = f }
        // Second round (2026-12-04): on the outer screen A B X Y and the C-stick right
        // by the C-stick's width; on the inner one the cross and the circle pad right
        // by half the cross's width.
        if screen == .outer, let cs = c[.stickRight] {
            // Never past the window's right edge (upside down the camera's column is
            // on the left and the group already stands near the right edge).
            let block: [ControlElement] = [.btnA, .btnB, .btnX, .btnY, .stickRight]
            let right = block.compactMap { c[$0]?.maxX }.max() ?? 0
            shift(&c, block, dx: min(cs.width, max(0, W - 4 * k - right)))
        } else if screen == .inner, let pad = c[.dpad] {
            shift(&c, [.dpad, .stickLeft], dx: pad.width / 2)
        }
        var dress = DuoDress()
        dress.ctrShouldersUnderScreens = true
        // The mark as the iPhone page draws it on its side, in its plate
        // between MENU's bottom and MIC's top, on the middle column.
        if let m = c[.btnMenu], let mc = c[.btnMic] {
            dress.ctrBrand = CGRect(x: crossRight, y: m.maxY, width: max(0, facesLeft - crossRight),
                                    height: max(0, mc.minY - m.maxY))
        }
        return DuoPage(screens: [.top: upper, .bottom: lower], controls: c, dress: dress)
    }

    /// Inner screen upright: the Duo page of the first round (`ctrOnDSPage`),
    /// with his notes of 2026-11-30:
    /// - the upper screen lowered so the room above it (to the window's top
    ///   edge) and under it (to the fold) are even;
    /// - A B X Y above the C-stick, their centre level with the circle pad's,
    ///   the C-stick under them on the same x;
    /// - MENU and CLIP without their seat (`DuoDress.ctrNoMenuClipSeat`);
    /// - L, ZL, R and ZR without their seat (`DuoDress.ctrNoShoulderSeat`), up
    ///   by half of R's height; the C-stick down by half of B's (2026-12-02);
    /// - MIC and SELECT apart: SELECT and START moved along until SELECT is a
    ///   clear gap from MIC (his note reads "a little left"; moving them left
    ///   brings SELECT onto MIC, so they move right, the way that parts them);
    /// - the mark as large as fits, centred across the page and between the
    ///   fold and the lower screen's top.
    static func ctrInnerUpright(windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        guard let page = ctrOnDSPage(screen: .inner, windowSize: windowSize, insets: insets),
              var upper = page.screens[.top], let lower = page.screens[.bottom] else { return nil }
        var c = page.controls
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let fold = H / 2
        upper.origin.y = max(0, (fold - upper.height) / 2)
        // A B X Y up until their centre is level with the circle pad's.
        let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
        let rects = faces.compactMap { c[$0] }
        if let stick = c[.stickLeft], let t = rects.map(\.minY).min(), let b = rects.map(\.maxY).max(),
           let l = rects.map(\.minX).min(), let r = rects.map(\.maxX).max() {
            let dy = stick.midY - (t + b) / 2
            shift(&c, faces, dy: dy)
            // The C-stick under them, on their centre's x.
            if let cs = c[.stickRight] {
                c[.stickRight] = CGRect(x: (l + r) / 2 - cs.width / 2, y: b + dy + 6 * k,
                                        width: cs.width, height: cs.height)
            }
        }
        // The four bars up by half of R's height; the C-stick down by half of
        // B's (his notes of 2026-12-02).
        if let r = c[.btnR] {
            shift(&c, [.btnL, .btnL2, .btnR, .btnR2], dy: -r.height / 2)
        }
        if let b = c[.btnB] {
            shift(&c, [.stickRight], dy: b.height / 2)
        }
        // SELECT and START along until SELECT stands a clear gap from MIC.
        if let mic = c[.btnMic], let sel = c[.btnSelect] {
            let dx = max(0, mic.maxX + 16 * k - sel.minX)
            shift(&c, [.btnSelect, .btnStart], dx: dx)
        }
        var dress = page.dress
        dress.ctrNoMenuClipSeat = true
        dress.ctrNoShoulderSeat = true
        // The mark between the fold and the lower screen's top, clear of the
        // bars either side of that band.
        let bars = [ControlElement.btnL, .btnL2, .btnR, .btnR2].compactMap { c[$0] }
            .filter { $0.maxY > fold && $0.minY < lower.minY }
        let leftEnd = bars.filter { $0.midX < W / 2 }.map(\.maxX).max() ?? 0
        let rightEnd = bars.filter { $0.midX > W / 2 }.map(\.minX).min() ?? W
        let half = min(W / 2 - leftEnd, rightEnd - W / 2)
        dress.ctrBrand = CGRect(x: W / 2 - half, y: fold, width: 2 * half, height: max(0, lower.minY - fold))
        dress.ctrBrandFills = true
        // Second round (2026-12-04): a third smaller, no plate.
        dress.ctrBrandScale = 0.67
        dress.ctrBrandEngraved = true
        return DuoPage(screens: [.top: upper, .bottom: lower], controls: c, dress: dress)
    }

    // MARK: - NES and Master System (his Game Boy rules on their shared page, 2026-11-30)

    /// The NES's page (the Master System's too, `ControlLayoutDefaults.sega8Bit`)
    /// is laid out like the Game Boy's, so his Game Boy rules carry over: on the
    /// outer screen on its side the picture's block (the picture, its panel and
    /// the row under it) centred in the height, the cross and the faces lowered
    /// to the bottom for the thumbs (the cross at the x it has the other way
    /// round when the camera is at the top left); upright, MENU and CLIP on one
    /// height, and on the outer screen the picture kept clear of them. Every
    /// move goes only as far as it stays clear. The marks follow on their own
    /// (above the cross on its side, under the row upright).
    static func nesPage(system: PresetSystem, screen: DuoScreen, windowSize: CGSize,
                        insets: UIEdgeInsets) -> DuoPage? {
        let base = base(system: system, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var controls = base.controls
        let H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = windowSize.width > H
        if wide && screen == .outer {
            // The block: the picture, the 12-point panel top, and the row under
            // it (CLIP stands in it on the Master System's page), centred in
            // the height.
            let rowItems = [ControlElement.btnSelect, .btnMenu, .btnStart, .btnClip]
                .filter { (controls[$0]?.minY ?? 0) > picture.maxY - 1 }
            let blockTop = picture.minY - 12 * k
            let blockBottom = (rowItems.compactMap { controls[$0]?.maxY }.max() ?? picture.maxY) + 10 * k
            let dy = max(-blockTop, (H - (blockBottom - blockTop)) / 2 - blockTop)
            picture = picture.offsetBy(dx: 0, dy: dy)
            shift(&controls, rowItems, dy: dy)
            // The thumbs, lowered, each as far as it stays clear.
            crossToNormalSide(&controls, system: system, windowSize: windowSize, insets: insets)
            let floor = H - max(insets.bottom, 8) - 6
            let screens: [ScreenComponent: CGRect] = [.main: picture]
            if let pad = controls[.dpad] {
                moveClear(&controls, [.dpad], dy: floor - pad.maxY, screens: screens, windowSize: windowSize)
            }
            let faces: [ControlElement] = [.btnA, .btnB].filter { controls[$0] != nil }
            if let low = faces.compactMap({ controls[$0]?.maxY }).max() {
                moveClear(&controls, faces, dy: floor - low, screens: screens, windowSize: windowSize)
            }
        }
        if !wide {
            levelMenuAndClip(&controls, screens: [:], windowSize: windowSize)
            // A before CLIP (his priority rule): on the outer screen the base
            // squeezes CLIP onto A; MENU and CLIP rise together, on their one
            // height, until CLIP is clear of A and B.
            if screen == .outer, let clip = controls[.btnClip] {
                let faces = [ControlElement.btnA, .btnB].compactMap { controls[$0] }
                let hit = faces.filter { let i = $0.intersection(clip); return !i.isNull && i.width > 0.5 && i.height > 0.5 }
                if let top = hit.map(\.minY).min() {
                    shift(&controls, [.btnMenu, .btnClip], dy: top - 4 * k - clip.maxY)
                }
            }
            if screen == .outer {
                // The picture clear of MENU and CLIP: its bottom just above the
                // higher of the two, its width following its shape.
                let tops = [ControlElement.btnMenu, .btnClip].compactMap { controls[$0]?.minY }
                if let ceiling = tops.min(), picture.maxY > ceiling - 4 * k {
                    let h = ceiling - 4 * k - picture.minY
                    let w = h * picture.width / max(1, picture.height)
                    picture = CGRect(x: picture.midX - w / 2, y: picture.minY, width: w, height: h)
                }
            }
        }
        return DuoPage(screens: [.main: picture], controls: controls, dress: DuoDress())
    }

    // MARK: - PSP and Nintendo 64: the overlaps (pre-work, 2026-12-02)

    /// Before his notes, the base only kept off the controls it puts on the
    /// picture on the Duo's windows: on its side the cross (outer, the camera's
    /// column at the left, where the base moves it right) keeps the x it has the
    /// other way round (his Game Boy rule), and the picture stands between the
    /// controls left and right of it across its height, clear of each by
    /// `margin` (its frame or panel and an 8-point gap), shrunk only as far as
    /// that needs, its top kept, the row under it (those of `row` under the
    /// picture) following its centre
    /// and its width; upright the picture's bottom stays `margin` above the
    /// highest control under it. nil where the base already keeps clear.
    static func pictureClearOfControls(system: PresetSystem, screen: DuoScreen, windowSize: CGSize,
                                       insets: UIEdgeInsets, row: [ControlElement]) -> DuoPage? {
        let base = base(system: system, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var c = base.controls
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let margin = 16 * k
        let wide = windowSize.width > windowSize.height
        // The row: only those of `row` that stand under the picture, within its
        // width (CLIP stands beside it on some pages, and stays).
        let pic = picture
        let row = row.filter { e in c[e].map { $0.minY >= pic.maxY - 1 && $0.midX > pic.minX && $0.midX < pic.maxX } ?? false }
        let others = c.filter { !row.contains($0.key) }
        if wide {
            if screen == .outer {
                crossToNormalSide(&c, system: system, windowSize: windowSize, insets: insets)
            }
            let band = { (r: CGRect) in r.maxY > picture.minY && r.minY < picture.maxY }
            // The Nintendo 64's stick by its drawn surround (`NintendoSixtyFourSkin`,
            // `ControlLayoutDefaults.n64StickSurroundRadius`), which reaches past it.
            let drawn = c.filter { !row.contains($0.key) }.map { e, f -> CGRect in
                guard system == .n64, e == .stickLeft else { return f }
                let r = ControlLayoutDefaults.n64StickSurroundRadius(
                    drawnStickWidth: min(f.width, f.height), isLandscape: true,
                    family: LayoutFamily.of(windowSize))
                return CGRect(x: f.midX - r, y: f.midY - r, width: 2 * r, height: 2 * r)
            }
            let near = drawn.filter(band)
            let lo = (near.filter { $0.midX < picture.midX }.map(\.maxX).max() ?? 0) + margin
            let hi = (near.filter { $0.midX > picture.midX }.map(\.minX).min() ?? windowSize.width) - margin
            let old = picture
            if old.minX < lo || old.maxX > hi {
                let w = min(old.width, max(0, hi - lo))
                let h = w * old.height / max(1, old.width)
                picture = CGRect(x: (lo + hi) / 2 - w / 2, y: old.minY, width: w, height: h)
                let ratio = w / max(1, old.width)
                for e in row {
                    guard let f = c[e] else { continue }
                    let x = picture.midX + (f.midX - old.midX) * ratio
                    c[e] = CGRect(x: x - f.width / 2, y: f.minY + (picture.maxY - old.maxY),
                                  width: f.width, height: f.height)
                }
            }
        } else {
            let under = others.values.filter { $0.minX < picture.maxX && $0.maxX > picture.minX
                && $0.midY > picture.midY }
            if let top = under.map(\.minY).min(), picture.maxY > top - margin {
                let h = max(0, top - margin - picture.minY)
                let w = h * picture.width / max(1, picture.height)
                picture = CGRect(x: picture.midX - w / 2, y: picture.minY, width: w, height: h)
            }
        }
        if picture == base.screens[.main] && c == base.controls { return nil }
        return DuoPage(screens: [.main: picture], controls: c, dress: DuoDress())
    }

    // MARK: - PSP, his notes of 2026-12-02

    /// Upright, both screens: CLIP and MENU join L and R's line in the order
    /// L CLIP MENU R, L and R unmoved, CLIP and MENU one block centred across the
    /// page, MENU's width apart. Inner upright, the picture and its panel up
    /// until the panel's bottom is the fold, and L and R 40 % wider about their
    /// centres.
    /// Outer on its side (on the pre-work page): L and R one block moved right
    /// until R's gap to the right edge is half what it was; the cross's centre on
    /// the picture panel's bottom, as far as the stick (moved to the floor) lets
    /// it; the four faces level with it, on the plaque's
    /// centre x (the right gutter's middle, `PlayStationSkin.drawBrand`).
    /// Inner on its side: the cross down until its gap to the stick is half;
    /// SELECT, MENU, START on MENU's line, 80 % of MENU's width apart, centred
    /// on MENU; L and R out until their outer gap to the side is half; the picture
    /// as large as fits clear of everything, about its centre.
    static func pspNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        let start = pictureClearOfControls(system: .psp, screen: screen, windowSize: windowSize,
                                           insets: insets, row: [.btnClip, .btnSelect, .btnStart, .btnMenu])
        let base = base(system: .psp, windowSize: windowSize, insets: insets)
        guard var picture = start?.screens[.main] ?? base.screens[.main] else { return nil }
        var c = start?.controls ?? base.controls
        func centre(_ e: ControlElement, x: CGFloat, y: CGFloat) {
            guard let f = c[e] else { return }
            c[e] = CGRect(x: x - f.width / 2, y: y - f.height / 2, width: f.width, height: f.height)
        }
        let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
        var dress = DuoDress()
        /// The picture's panel (`PlayStationSkin.drawScreenPanel`, the PSP's skirt).
        func skirt(_ landscape: Bool) -> CGFloat {
            (landscape ? ControlLayoutDefaults.ps1LandscapeSkirt : ControlLayoutDefaults.ps1PortraitSkirt) * k
        }
        switch (screen, wide) {
        case (_, false):
            if screen == .inner {
                let lift = picture.maxY + skirt(false) - H / 2
                if lift > 0 { picture = picture.offsetBy(dx: 0, dy: -min(lift, picture.minY)) }
                for e in [ControlElement.btnL, .btnR] {
                    if let f = c[e] { c[e] = f.insetBy(dx: -f.width * 0.2, dy: 0) }
                }
            } else {
                // Outer upright: L and R 80 % wider, each growing inward from its
                // own edge (his note, 2026-12-02, fourth round).
                if let l = c[.btnL] { c[.btnL] = CGRect(x: l.minX, y: l.minY, width: l.width * 1.8, height: l.height) }
                if let r = c[.btnR] {
                    c[.btnR] = CGRect(x: r.maxX - r.width * 1.8, y: r.minY, width: r.width * 1.8, height: r.height)
                }
            }
            if let l = c[.btnL], let menu = c[.btnMenu], let clip = c[.btnClip] {
                let gap = menu.width
                let left = W / 2 - (clip.width + gap + menu.width) / 2
                centre(.btnClip, x: left + clip.width / 2, y: l.midY)
                centre(.btnMenu, x: left + clip.width + gap + menu.width / 2, y: l.midY)
            }
            if screen == .inner, let tri = c[.btnX] {
                // Second round (2026-12-04): the four faces up by one button's height,
                // the plaque (above the triangle, the dress's rule) by half of it.
                let h = tri.height
                let margin = 10 * k
                let above = [c[.btnR].map { $0.maxY + ControlLayoutDefaults.pspShoulderRecessDepth * k },
                             c[.btnClip]?.maxY, c[.btnMenu]?.maxY]
                    .compactMap { $0 }.filter { $0 < tri.minY }.max() ?? picture.maxY
                let room = CGRect(x: tri.midX - 200 * k, y: above + margin, width: 400 * k,
                                  height: max(0, tri.minY - margin - (above + margin)))
                shift(&c, faces, dy: -h)
                dress.pspBrand = room.offsetBy(dx: 0, dy: -h / 2)
            }
        case (.outer, true):
            if let r = c[.btnR] {
                let dx = (W - r.maxX) / 2
                shift(&c, [.btnL, .btnR], dx: dx)
            }
            // The cross's centre on the panel's bottom, as far as the stick under
            // it lets it: the stick down to the window's floor first, then the
            // cross stops 4 points above the stick (the 466-point window has no
            // room for both, seen 2026-12-02).
            let floor = H - max(insets.bottom, 8) - 2
            if let stick = c[.stickLeft] { shift(&c, [.stickLeft], dy: floor - stick.maxY) }
            if let pad = c[.dpad] {
                var y = picture.maxY + skirt(true)
                if let stick = c[.stickLeft] { y = min(y, stick.minY - 4 * k - pad.height / 2) }
                centre(.dpad, x: pad.midX, y: y)
            }
            // The faces level with the cross, on the plaque's centre x, inside the
            // window; then the picture (and the row under it) kept clear of them
            // and of what stands left of it, `pictureClearOfControls`'s rule.
            let block = faces.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
            if !block.isNull, let pad = c[.dpad] {
                let brandX = (picture.maxX + 8 * k + W - 8 * k) / 2
                let x = min(brandX, W - 4 * k - block.width / 2)
                shift(&c, faces, dx: x - block.midX, dy: pad.midY - block.midY)
            }
            let margin = 16 * k
            let band = { (r: CGRect) in r.maxY > picture.minY && r.minY < picture.maxY }
            let row: [ControlElement] = [.btnClip, .btnSelect, .btnStart, .btnMenu]
            let near = c.filter { !row.contains($0.key) }.map(\.value).filter(band)
            let lo = (near.filter { $0.midX < picture.midX }.map(\.maxX).max() ?? 0) + margin
            let hi = (near.filter { $0.midX > picture.midX }.map(\.minX).min() ?? W) - margin
            if picture.minX < lo || picture.maxX > hi {
                let old = picture
                let w = min(old.width, max(0, hi - lo))
                let h = w * old.height / max(1, old.width)
                picture = CGRect(x: (lo + hi) / 2 - w / 2, y: old.minY, width: w, height: h)
                let ratio = w / max(1, old.width)
                for e in row {
                    guard let f = c[e] else { continue }
                    let x = picture.midX + (f.midX - old.midX) * ratio
                    c[e] = CGRect(x: x - f.width / 2, y: f.minY + (picture.maxY - old.maxY),
                                  width: f.width, height: f.height)
                }
                // The cross back on the panel's new bottom (still above the stick),
                // the faces with it.
                if let pad = c[.dpad] {
                    var y = picture.maxY + skirt(true)
                    if let stick = c[.stickLeft] { y = min(y, stick.minY - 4 * k - pad.height / 2) }
                    shift(&c, [.dpad] + faces, dy: y - pad.midY)
                }
            }
        case (.inner, true):
            if let pad = c[.dpad], let stick = c[.stickLeft] {
                let gap = stick.minY - pad.maxY
                shift(&c, [.dpad], dy: gap / 2)
            }
            if let menu = c[.btnMenu], let sel = c[.btnSelect], let st = c[.btnStart] {
                let gap = menu.width * 0.8
                centre(.btnSelect, x: menu.midX - menu.width / 2 - gap - sel.width / 2, y: menu.midY)
                centre(.btnStart, x: menu.midX + menu.width / 2 + gap + st.width / 2, y: menu.midY)
            }
            if let l = c[.btnL] { shift(&c, [.btnL], dx: -l.minX / 2) }
            if let r = c[.btnR] { shift(&c, [.btnR], dx: (W - r.maxX) / 2) }
            // CLIP centred between R's bottom and the triangle's top (the
            // triangle is `btnX`), on its own x (fourth round).
            if let r = c[.btnR], let tri = c[.btnX], let clip = c[.btnClip] {
                centre(.btnClip, x: clip.midX, y: (r.maxY + tri.minY) / 2)
            }
            // The picture as large as fits, about its centre, its panel 8 points
            // clear of every control and of the window.
            let others = Array(c.values)
            let aspect = picture.width / max(1, picture.height)
            let cx = picture.midX, cy = picture.midY
            let pad8 = skirt(true) + 8 * k
            var w = picture.width
            func clear(_ w: CGFloat) -> Bool {
                let h = w / aspect
                let r = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h).insetBy(dx: -pad8, dy: -pad8)
                guard CGRect(origin: .zero, size: windowSize).contains(r) else { return false }
                return !others.contains { $0.intersects(r) }
            }
            if clear(w) {
                while clear(w + 1) { w += 1 }
            } else {
                while w > 50, !clear(w) { w -= 1 }
            }
            let h = w / aspect
            picture = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - Nintendo 64, his notes of 2026-12-02

    /// Outer upright: START level with C-down. Outer on its side: the picture's
    /// block (the picture, its frame, CLIP, START, MENU) centred across the phone;
    /// the C buttons and A B Z one block centred between the frame's right and
    /// the window's right edge, smaller only if they do not fit; L and R half as
    /// wide again; the plaque 20 % bigger. Inner, both ways: every control at its
    /// outer-upright size, the page's arrangement kept (each control's offset
    /// from the block's centre scaled with it), the block in the lower half.
    /// Inner upright: the picture as large as the upper half takes, centred in
    /// it, the plaque following on L and R's line (the dress's tablet rule).
    /// Inner on its side: CLIP, START, MENU one block centred across, level with
    /// B, MENU's width apart.
    static func n64Notes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        let start = pictureClearOfControls(system: .n64, screen: screen, windowSize: windowSize,
                                           insets: insets, row: [.btnClip, .btnStart, .btnMenu])
        let own = base(system: .n64, windowSize: windowSize, insets: insets)
        guard var picture = start?.screens[.main] ?? own.screens[.main] else { return nil }
        var c = start?.controls ?? own.controls
        var dress = DuoDress()
        func centre(_ e: ControlElement, x: CGFloat, y: CGFloat) {
            guard let f = c[e] else { return }
            c[e] = CGRect(x: x - f.width / 2, y: f.midY == y ? f.minY : y - f.height / 2,
                          width: f.width, height: f.height)
        }
        func union(_ es: [ControlElement]) -> CGRect {
            es.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
        }
        let right: [ControlElement] = [.btnCUp, .btnCDown, .btnCLeft, .btnCRight, .btnA, .btnB, .btnL2]
        // The picture's frame (`NintendoSixtyFourSkin.screenFrameWidth`, 10 points).
        let frame = 10 * k
        switch (screen, wide) {
        case (.outer, false):
            if let st = c[.btnStart], let cd = c[.btnCDown] { centre(.btnStart, x: st.midX, y: cd.midY) }
        case (.outer, true):
            // The block centred across the phone.
            let row: [ControlElement] = [.btnClip, .btnStart, .btnMenu]
            let dx = W / 2 - picture.midX
            picture = picture.offsetBy(dx: dx, dy: 0)
            shift(&c, row, dx: dx)
            // The right controls centred between the frame and the right edge,
            // scaled about their centre only if they do not fit.
            let block = right.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
            if !block.isNull {
                let lo = picture.maxX + frame + 8 * k, hi = W - 4 * k
                let s = min(1, (hi - lo) / block.width)
                let cx = (lo + hi) / 2
                for e in right {
                    guard let f = c[e] else { continue }
                    let w = f.width * s, h = f.height * s
                    let x = cx + (f.midX - block.midX) * s, y = block.midY + (f.midY - block.midY) * s
                    c[e] = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                }
            }
            for e in [ControlElement.btnL, .btnR] {
                if let f = c[e] { c[e] = f.insetBy(dx: -f.width * 0.25, dy: 0) }
            }
            // Held inside the window, each against its own edge.
            if let l = c[.btnL], l.minX < 4 * k { shift(&c, [.btnL], dx: 4 * k - l.minX) }
            if let r = c[.btnR], r.maxX > W - 4 * k { shift(&c, [.btnR], dx: W - 4 * k - r.maxX) }
            dress.n64BrandScale = 1.2
            // Fourth round: A B Z and the C buttons swap heights; the stick level
            // with A B Z's new place; the cross above the stick, 2/3 of their
            // old gap apart.
            let cs: [ControlElement] = [.btnCUp, .btnCDown, .btnCLeft, .btnCRight]
            let abz: [ControlElement] = [.btnA, .btnB, .btnL2]
            let cBlock = union(cs), aBlock = union(abz)
            if !cBlock.isNull, !aBlock.isNull {
                shift(&c, cs, dy: aBlock.midY - cBlock.midY)
                shift(&c, abz, dy: cBlock.midY - aBlock.midY)
                if let stick = c[.stickLeft], let pad = c[.dpad] {
                    let oldGap = pad.minY - stick.maxY
                    shift(&c, [.stickLeft], dy: cBlock.midY - stick.midY)
                    if let st = c[.stickLeft] {
                        let y = st.minY - oldGap * 2 / 3 - pad.height
                        c[.dpad] = CGRect(x: pad.minX, y: y, width: pad.width, height: pad.height)
                    }
                }
            }
        case (.inner, true):
            // Every control at its outer-upright size; each side's controls keep
            // their arrangement, scaled toward their own window edge and the
            // window's bottom, so they stay in their gutter beside the picture.
            let outer = base(system: .n64, windowSize: CGSize(width: 466, height: 678),
                             insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)).controls
            let floor = H - max(insets.bottom, 8)
            for (e, f) in c {
                guard let o = outer[e] else { continue }
                // L and R keep their place in the shoulder band, at the new size.
                if e == .btnL || e == .btnR {
                    c[e] = CGRect(x: f.midX - o.width / 2, y: f.midY - o.height / 2,
                                  width: o.width, height: o.height)
                    continue
                }
                let s = o.width / max(1, f.width)
                let leftSide = f.midX < W / 2
                let x = leftSide ? f.midX * s : W - (W - f.midX) * s
                let y = floor - (floor - f.midY) * s
                c[e] = CGRect(x: x - o.width / 2, y: y - o.height / 2, width: o.width, height: o.height)
            }
            // CLIP, START, MENU one block centred across, level with B.
            if let b = c[.btnB], let clip = c[.btnClip], let st = c[.btnStart], let menu = c[.btnMenu] {
                let gap = menu.width
                let left = W / 2 - (clip.width + gap + st.width + gap + menu.width) / 2
                c[.btnClip] = CGRect(x: left, y: b.midY - clip.height / 2, width: clip.width, height: clip.height)
                c[.btnStart] = CGRect(x: left + clip.width + gap, y: b.midY - st.height / 2,
                                      width: st.width, height: st.height)
                c[.btnMenu] = CGRect(x: left + clip.width + gap + st.width + gap, y: b.midY - menu.height / 2,
                                     width: menu.width, height: menu.height)
            }
            // Fourth round: the stick under the cross on its x, A B Z under the
            // C buttons on theirs, each gap halved (the lower one moves up).
            let cs: [ControlElement] = [.btnCUp, .btnCDown, .btnCLeft, .btnCRight]
            let abz: [ControlElement] = [.btnA, .btnB, .btnL2]
            if let pad = c[.dpad], let stick = c[.stickLeft] {
                let gap = (stick.minY - pad.maxY) / 2
                c[.stickLeft] = CGRect(x: pad.midX - stick.width / 2, y: pad.maxY + gap,
                                       width: stick.width, height: stick.height)
            }
            let cBlock = union(cs), aBlock = union(abz)
            if !cBlock.isNull, !aBlock.isNull {
                let gap = (aBlock.minY - cBlock.maxY) / 2
                shift(&c, abz, dx: cBlock.midX - aBlock.midX, dy: cBlock.maxY + gap - aBlock.minY)
            }
            // The picture wider by MENU's width each side, its shape kept, its
            // top kept (his note, 2026-12-02, fifth round).
            if let menu = c[.btnMenu] {
                let w = picture.width + 2 * menu.width
                let h = w * picture.height / max(1, picture.width)
                picture = CGRect(x: picture.midX - w / 2, y: picture.minY, width: w, height: h)
            }
            // 2026-12-04: B Z A 30 % larger about their centre; the stick down to
            // their centre's height, the cross after it at the same distance.
            scaleBlock(&c, abz, by: 1.3, anchorX: 0.5, anchorY: 0.5)
            let abzNow = union(abz)
            if !abzNow.isNull, let stick = c[.stickLeft] {
                let dy = abzNow.midY - stick.midY
                shift(&c, [.stickLeft, .dpad], dy: dy)
            }
            // L and R glued under the picture's frame, at its bottom-left and
            // bottom-right corners, rounded only at their bottom.
            let frameBox = picture.insetBy(dx: -frame, dy: -frame)
            if let l = c[.btnL] {
                c[.btnL] = CGRect(x: frameBox.minX, y: frameBox.maxY, width: l.width, height: l.height)
            }
            if let r = c[.btnR] {
                c[.btnR] = CGRect(x: frameBox.maxX - r.width, y: frameBox.maxY, width: r.width, height: r.height)
            }
            dress.n64ShouldersUnderScreen = true
        case (.inner, false):
            // Every control at its outer-upright size, the arrangement kept.
            let outer = base(system: .n64, windowSize: CGSize(width: 466, height: 678),
                             insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)).controls
            let all = Array(c.keys)
            let block = all.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
            var ratios: [CGFloat] = []
            for e in all { if let f = c[e], let o = outer[e], f.width > 0 { ratios.append(o.width / f.width) } }
            let s = ratios.isEmpty ? 1 : ratios.reduce(0, +) / CGFloat(ratios.count)
            for e in all {
                guard let f = c[e], let o = outer[e] else { continue }
                let x = block.midX + (f.midX - block.midX) * s, y = block.midY + (f.midY - block.midY) * s
                c[e] = CGRect(x: x - o.width / 2, y: y - o.height / 2, width: o.width, height: o.height)
            }
            // The block in the lower half (upright) or under the picture's band
            // (on its side): its bottom on the window's floor, inside the sides.
            let now = all.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
            let floor = H - max(insets.bottom, 8) - 4 * k
            shift(&c, all, dx: W / 2 - now.midX, dy: floor - now.maxY)
            // The picture: as large as the upper half takes (its frame
            // inside it), centred there.
            let half = CGRect(x: 0, y: 0, width: W, height: H / 2).insetBy(dx: frame + 4 * k, dy: frame + 4 * k)
            picture = fit(picture.width / max(1, picture.height), in: half)
            // The block's top below the fold.
            let top = all.compactMap { c[$0]?.minY }.min() ?? H / 2
            if top < H / 2 + 4 * k {
                // Too tall for the lower half: scale its positions about its
                // bottom until it fits.
                let blockNow = all.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
                let t = (blockNow.maxY - (H / 2 + 4 * k)) / max(1, blockNow.height)
                for e in all {
                    guard let f = c[e] else { continue }
                    let y = blockNow.maxY - (blockNow.maxY - f.midY) * t
                    c[e] = CGRect(x: f.minX, y: y - f.height / 2, width: f.width, height: f.height)
                }
            }
            // Fourth round, in his order.
            let menuW = c[.btnMenu]?.width ?? 44 * k
            // 1. Block 1 (L, cross, stick) and block 2 (R, C, A B Z) out to their
            //    edges, MENU's width from each.
            let b1: [ControlElement] = [.btnL, .dpad, .stickLeft]
            let b2: [ControlElement] = [.btnR, .btnCUp, .btnCDown, .btnCLeft, .btnCRight, .btnA, .btnB, .btnL2]
            let u1 = union(b1), u2 = union(b2)
            if !u1.isNull { shift(&c, b1, dx: menuW - u1.minX) }
            if !u2.isNull { shift(&c, b2, dx: W - menuW - u2.maxX) }
            // 2. L CLIP MENU R one line, centred on L's top edge; CLIP and MENU
            //    one block centred, MENU's width apart.
            if let l = c[.btnL], let r = c[.btnR], let clip = c[.btnClip], let menu = c[.btnMenu] {
                let y = l.minY
                c[.btnL] = l.offsetBy(dx: 0, dy: y - l.midY)
                c[.btnR] = r.offsetBy(dx: 0, dy: y - r.midY)
                let left = W / 2 - (clip.width + menuW + menu.width) / 2
                c[.btnClip] = CGRect(x: left, y: y - clip.height / 2, width: clip.width, height: clip.height)
                c[.btnMenu] = CGRect(x: left + clip.width + menuW, y: y - menu.height / 2,
                                     width: menu.width, height: menu.height)
            }
            // 4. START centred across; the stick and A B Z toward the middle by
            //    half their own width.
            if let st = c[.btnStart] { c[.btnStart] = st.offsetBy(dx: W / 2 - st.midX, dy: 0) }
            if let stick = c[.stickLeft] { shift(&c, [.stickLeft], dx: stick.width / 2) }
            let ab = union([.btnA, .btnB, .btnL2])
            if !ab.isNull { shift(&c, [.btnA, .btnB, .btnL2], dx: -ab.width / 2) }
            // 5. L and R 50 % wider and 20 % taller about their centres.
            for e in [ControlElement.btnL, .btnR] {
                if let f = c[e] { c[e] = f.insetBy(dx: -f.width * 0.25, dy: -f.height * 0.1) }
            }
            // 2026-12-04: B Z A 40 % larger, their left and bottom kept, growing
            // up and right.
            scaleBlock(&c, [.btnA, .btnB, .btnL2], by: 1.4, anchorX: 0, anchorY: 1)
            // The plaque on the C buttons' centre line, between the cross and the
            // C buttons (it stood between the frame and L, 2026-12-02).
            let cBlock = union([.btnCUp, .btnCDown, .btnCLeft, .btnCRight])
            if !cBlock.isNull, let pad = c[.dpad] {
                let lo = pad.maxX + 8 * k, hi = cBlock.minX - 8 * k
                dress.n64Brand = CGRect(x: lo, y: cBlock.midY - 24 * k, width: max(0, hi - lo), height: 48 * k)
            }
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - Super Nintendo, his notes of 2026-12-02

    /// Upright, both screens: the panel hugs the picture (its 18-point skirt on
    /// all four sides, `DuoDress.snesPanelHugsPicture`); CLIP joins L, MENU and
    /// R's line in the order L CLIP MENU R, L and R unmoved, CLIP and MENU one
    /// block centred across the page, MENU's width apart. Inner upright, the
    /// picture also grows upward from its bottom, keeping its shape, until its
    /// panel meets the status bar's edge or the window's sides.
    /// Inner upright, the panel then rises until its bottom is the fold
    /// (2026-12-02). Outer on its side: `snesOuterOnItsSide`.
    /// Inner on its side: the base (his note: correct).
    static func snesNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        if wide && screen == .inner { return snesInnerOnItsSide(windowSize: windowSize, insets: insets) }
        let base = base(system: .snes, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var c = base.controls
        var dress = DuoDress()
        if wide {
            return snesOuterOnItsSide(windowSize: windowSize, insets: insets)
        }
        // Upright.
        dress.snesPanelHugsPicture = true
        let skirt = 18 * k
        if screen == .inner {
            // The picture up from its bottom, its panel inside the window under
            // the status bar and inside the sides; then the whole panel up until
            // its bottom is the fold (his note, 2026-12-02), MENU and CLIP's
            // line staying where it is.
            let top = insets.top + 8 * k + skirt
            let maxH = picture.maxY - top
            let maxW = W - 2 * (8 * k + skirt)
            let aspect = picture.width / max(1, picture.height)
            var h = maxH, w = h * aspect
            if w > maxW { w = maxW; h = w / aspect }
            if h > picture.height {
                picture = CGRect(x: W / 2 - w / 2, y: picture.maxY - h, width: w, height: h)
            }
            let lift = picture.maxY + skirt - H / 2
            if lift > 0 { picture = picture.offsetBy(dx: 0, dy: -min(lift, max(0, picture.minY - skirt))) }
        }
        // CLIP and MENU one block on L and R's line, centred, MENU's width apart.
        if let menu = c[.btnMenu], let clip = c[.btnClip], let l = c[.btnL] {
            let gap = menu.width
            let left = W / 2 - (clip.width + gap + menu.width) / 2
            c[.btnClip] = CGRect(x: left, y: l.midY - clip.height / 2, width: clip.width, height: clip.height)
            c[.btnMenu] = CGRect(x: left + clip.width + gap, y: l.midY - menu.height / 2,
                                 width: menu.width, height: menu.height)
        }
        if screen == .outer {
            // 2026-12-04: A B X Y 1.25 times larger, their centre's height and
            // right kept, growing left; the mark on SELECT and START's line,
            // left of SELECT.
            scaleBlock(&c, [.btnA, .btnB, .btnX, .btnY], by: 1.25, anchorX: 1, anchorY: 0.5)
            if let sel = c[.btnSelect] {
                let lo = 4 * k, hi = sel.minX - 8 * k
                dress.snesBrand = CGRect(x: lo, y: sel.midY - 30 * k, width: max(0, hi - lo), height: 60 * k)
            }
        } else {
            // 2026-12-04, in his order: the L CLIP MENU R line down to the mark's
            // place (centred between MENU and SELECT, the dress's tablet rule);
            // the mark down to X's centre; the picture and its panel larger,
            // the panel 2 points from the sides and as close as that allows to
            // the top and the fold, centred in the upper half.
            if let menu = c[.btnMenu], let sel = c[.btnSelect] {
                let brandY = (menu.maxY + sel.minY) / 2
                shift(&c, [.btnL, .btnR, .btnClip, .btnMenu], dy: brandY - menu.midY)
            }
            if let x = c[.btnX] {
                dress.snesBrand = CGRect(x: 0, y: x.midY - 30 * k, width: W, height: 60 * k)
                // Across between the cross and the faces.
                if let pad = c[.dpad], let y = c[.btnY] {
                    let lo = pad.maxX + 8 * k, hi = y.minX - 8 * k
                    dress.snesBrand = CGRect(x: lo, y: x.midY - 30 * k, width: max(0, hi - lo), height: 60 * k)
                }
            }
            let side = 2 * k
            let room = CGRect(x: side + skirt, y: skirt + side, width: W - 2 * (side + skirt),
                              height: H / 2 - 2 * (skirt + side))
            picture = fit(picture.width / max(1, picture.height), in: room)
            // Second round (2026-12-04): as large as it goes, its top kept, its
            // panel inside the window and clear of every control (8 points).
            let aspect = picture.width / max(1, picture.height)
            let top = picture.minY
            let floorY = (c.values.map(\.minY).filter { $0 > top }.min() ?? H) - 8 * k - skirt
            let maxW = W - 2 * (side + skirt)
            var w = maxW, h = w / aspect
            if top + h > floorY { h = floorY - top; w = h * aspect }
            if w > picture.width { picture = CGRect(x: W / 2 - w / 2, y: top, width: w, height: h) }
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    /// The Super Nintendo inner screen on its side (2026-12-04): the base, with
    /// the mark inside the panel, in a band above the picture as deep as the
    /// row's band under it, no plate, body colour (the Game Boy's rule there);
    /// L and R down to half the cross's height above it, their seats with
    /// them, their corners half as round (the GBA's rule there).
    static func snesInnerOnItsSide(windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let base = base(system: .snes, windowSize: windowSize, insets: insets)
        guard let picture = base.screens[.main] else { return nil }
        var c = base.controls
        var dress = DuoDress()
        let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
        if let rowBottom = row.compactMap({ c[$0]?.maxY }).max() {
            // The panel's bottom: the row's plus its 10-point margin (`SuperNintendoSkin`).
            let extra = rowBottom + 10 * k - picture.maxY
            dress.snesPanelTop = extra
            dress.snesBrand = CGRect(x: picture.minX, y: picture.minY - extra, width: picture.width, height: extra)
            dress.snesBareBrand = true
        }
        if let pad = c[.dpad], let l = c[.btnL], let r = c[.btnR] {
            // Their seats move with them (2026-12-04, second round).
            let y = pad.minY - pad.height / 2 - l.height / 2
            shift(&c, [.btnL], dy: y - l.midY)
            shift(&c, [.btnR], dy: y - r.midY)
            dress.shoulderCornerScale = 0.5
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    /// The Super Nintendo outer screen on its side (his note of 2026-12-02): the
    /// inner screen's page on its side, mirrored onto this window. L, R and CLIP
    /// at the same places against the window's edges; the picture's block (the
    /// picture, its panel, SELECT, MENU and START) centred both ways at its base
    /// size; the cross and A B X Y (bare, `DuoDress.snesBareFaces`) at this
    /// window's own sizes, level with each other, against
    /// the bottom edge as on the inner page but raised so the faces stand under
    /// the camera's column and clear of the camera (the top 120 points of it).
    static func snesOuterOnItsSide(windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let own = base(system: .snes, windowSize: windowSize, insets: insets)
        let innerSize = CGSize(width: 951, height: 669)
        let inner = base(system: .snes, windowSize: innerSize,
                         insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84))
        guard var picture = own.screens[.main] else { return nil }
        var c = own.controls
        /// The inner page's control `e` at this window's own size for it, at the
        /// inner page's distances from the nearer side edge and from the bottom,
        /// scaled by how much smaller the control is here (`scale`), so the
        /// arrangement keeps the inner page's proportions.
        func mirrored(_ e: ControlElement, scale: CGFloat? = nil) -> CGRect? {
            guard let f = inner.controls[e], let mine = c[e] else { return nil }
            let r = scale ?? mine.width / max(1, f.width)
            let fromLeft = f.midX * r, fromRight = (innerSize.width - f.midX) * r
            let cx = f.midX < innerSize.width / 2 ? fromLeft : W - fromRight
            let cy = H - (innerSize.height - f.midY) * r
            return CGRect(x: cx - mine.width / 2, y: cy - mine.height / 2, width: mine.width, height: mine.height)
        }
        for e in [ControlElement.btnL, .btnR, .dpad] {
            if let r = mirrored(e) { c[e] = r }
        }
        // CLIP under R at the inner page's gap (scaled), on R's centre as there.
        if let ir = inner.controls[.btnR], let ic = inner.controls[.btnClip], let r = c[.btnR],
           let clip = c[.btnClip] {
            let gap = (ic.minY - ir.maxY) * clip.width / max(1, ic.width)
            let cx = r.midX + (ic.midX - ir.midX) * clip.width / max(1, ic.width)
            c[.btnClip] = CGRect(x: cx - clip.width / 2, y: r.maxY + gap, width: clip.width, height: clip.height)
        }
        // The four faces one cluster, all at A's scale, so their spacing keeps
        // the inner page's against their size.
        let faceScale = (c[.btnA]?.width ?? 1) / max(1, inner.controls[.btnA]?.width ?? 1)
        for e in [ControlElement.btnA, .btnB, .btnX, .btnY] {
            if let r = mirrored(e, scale: faceScale) { c[e] = r }
        }
        // The cross and the faces level, high enough that the faces stand clear
        // of the camera only at the top of its column: their block's centre at
        // the window's lower third.
        let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
        let block = faces.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
        if !block.isNull, let pad = c[.dpad] {
            let cy = min(block.midY, H - max(insets.bottom, 8) - 6 - block.height / 2)
            let target = min(cy, H * 2 / 3)
            shift(&c, faces, dy: target - block.midY)
            shift(&c, [.dpad], dy: target - pad.midY)
        }
        // The picture's block centred both ways, its panel's 12-point top and the
        // row's 10-point margin (`SuperNintendoSkin.drawScreenPanel`) included.
        let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
        let rowBottom = row.compactMap { c[$0]?.maxY }.max() ?? picture.maxY
        let top = picture.minY - 12 * k, bottom = rowBottom + 10 * k
        let dx = W / 2 - picture.midX, dy = H / 2 - (top + bottom) / 2
        picture = picture.offsetBy(dx: dx, dy: dy)
        shift(&c, row, dx: dx, dy: dy)
        // The faces clear of the panel (8 points round the picture) by 8 points,
        // moved right as far as that needs, inside the window.
        if let left = faces.compactMap({ c[$0]?.minX }).min(),
           let right = faces.compactMap({ c[$0]?.maxX }).max() {
            let need = max(0, picture.maxX + 16 * k - left)
            shift(&c, faces, dx: min(need, max(0, W - 4 * k - right)))
        }
        var dress = DuoDress()
        dress.snesBareFaces = true
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - Mega Drive, his notes of 2026-12-02

    /// Outer upright: CLIP on the cross's x and MENU's y; the plaque on MENU's
    /// line, centred on Y's x (2026-12-02; inner upright the same). Outer on its side: the
    /// picture's block (the picture, its surround, MODE, MENU and START) centred
    /// across the phone at its base size, CLIP and the six faces moved right as
    /// far as clears its surround, held inside the window (their right edge may
    /// stand under the status column, as the base's already does).
    /// Inner upright: CLIP on the cross's x and MENU's y; MODE left of START,
    /// half of START's width apart, START unmoved. Inner on its side: the cross
    /// and the six faces (one block) level with MODE, centre to centre, the
    /// picture's block moved left so its surround clears the raised faces.
    static func megaDriveNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        let base = base(system: .md, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var c = base.controls
        var dress = DuoDress()
        let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY, .btnL, .btnR]
        switch (screen, wide) {
        case (.outer, false), (.inner, false):
            if let pad = c[.dpad], let menu = c[.btnMenu], let clip = c[.btnClip] {
                c[.btnClip] = CGRect(x: pad.midX - clip.width / 2, y: menu.midY - clip.height / 2,
                                     width: clip.width, height: clip.height)
            }
            if screen == .inner, let mode = c[.btnSelect], let start = c[.btnStart] {
                c[.btnSelect] = CGRect(x: start.minX - start.width / 2 - mode.width,
                                       y: start.midY - mode.height / 2, width: mode.width, height: mode.height)
            }
            if screen == .outer {
                // 2026-12-04: the six 1.2 times larger, their top and right kept,
                // growing left; MODE and START down so their gap to A's bottom stays.
                let a0 = c[.btnA]
                scaleBlock(&c, faces, by: 1.2, anchorX: 1, anchorY: 0)
                if let before = a0, let after = c[.btnA] {
                    shift(&c, [.btnSelect, .btnStart], dy: after.maxY - before.maxY)
                }
            } else if let pad = c[.dpad] {
                // The cross and the six up by a fifth of the cross's height (2026-12-04).
                shift(&c, [.dpad] + faces, dy: -pad.height * 0.2)
            }
            // The plaque on MENU's line, centred on the Y button's x (his notes,
            // 2026-12-02), as wide as keeps it clear of MENU and of the window's
            // edge, both screens upright. The Mega Drive's printed Y is the `btnX`
            // element (`MDTouchControlsView`: A btnY, B btnA, C btnB, X btnL, Y btnX,
            // Z btnR). Placed after the faces move, on their new place.
            if let y = c[.btnX], let menu = c[.btnMenu], let clip = c[.btnClip] {
                let half = max(0, min(y.midX - max(menu.maxX, clip.maxX), W - y.midX) - 8 * k)
                dress.mdBrand = CGRect(x: y.midX - half, y: menu.minY - 10 * k,
                                       width: 2 * half, height: menu.height + 20 * k)
            }
        case (.outer, true):
            // The block centred across the phone at its base size; CLIP and the
            // faces right as far as clears its surround (8 points, `MegaDriveSkin`)
            // by 8 points, inside the window's edge.
            crossToNormalSide(&c, system: .md, windowSize: windowSize, insets: insets)
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            let dx = W / 2 - picture.midX
            picture = picture.offsetBy(dx: dx, dy: 0)
            shift(&c, row, dx: dx)
            let moving = faces + [.btnClip]
            if let facesLeft = faces.compactMap({ c[$0]?.minX }).min() {
                shift(&c, moving, dx: max(0, picture.maxX + 16 * k - facesLeft))
            }
            let all = moving.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
            if !all.isNull { shift(&c, moving, dx: min(0, W - 8 * k - all.maxX)) }
            // 2026-12-04: the cross and the six down by half the cross's height.
            if let pad = c[.dpad] { shift(&c, [.dpad] + faces, dy: pad.height / 2) }
        case (.inner, true):
            if let mode = c[.btnSelect] {
                if let pad = c[.dpad] { shift(&c, [.dpad], dy: mode.midY - pad.midY) }
                let block = faces.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
                if !block.isNull { shift(&c, faces, dy: mode.midY - block.midY) }
            }
            // Raised, the faces reach the surround's row: the picture's block
            // (the picture, its surround, MODE, MENU, START) left until its
            // surround clears them by 8 points, never closer than 8 points to
            // the cross.
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            if let facesLeft = faces.compactMap({ c[$0]?.minX }).min(), let pad = c[.dpad] {
                let surroundRight = picture.maxX + 8 * k
                let need = max(0, surroundRight + 8 * k - facesLeft)
                let room = max(0, picture.minX - 8 * k - 8 * k - pad.maxX)
                let dx = -min(need, room)
                picture = picture.offsetBy(dx: dx, dy: 0)
                shift(&c, row, dx: dx)
            }
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - PlayStation, his notes of 2026-12-02

    /// The drawn SELECT / START shape's centre line (`SmallButton.PS1Shape.shapeRise`:
    /// the shape rides above its hitbox's centre by half its word).
    static func ps1MarkY(_ e: ControlElement, _ f: CGRect) -> CGFloat {
        guard let style = SmallButton.PS1Shape.style(for: e) else { return f.midY }
        return f.midY - SmallButton.PS1Shape.shapeRise(style, f)
    }

    /// Outer upright: CLIP joins the shoulder line, L1 L2 CLIP MENU R1 R2, the
    /// bars unmoved, CLIP and MENU one block centred, half of MENU's width
    /// apart; the thumbs' block (the cross, the four faces, the two sticks, L3,
    /// R3) down by 40 % of the left stick's height; the plaque centred across
    /// the page between ANALOG's bottom and SELECT's top.
    /// Outer on its side: the sticks, L3 and R3 up by 40 % of the left stick;
    /// MENU up to SELECT and START's drawn line, SELECT and START twice as far
    /// from MENU; ANALOG on the cross's x and CLIP on the faces' x, each centred
    /// between L1's bottom and the top of its cluster's plateau; the plaque in
    /// the band above the picture, larger.
    /// Inner upright: the picture up until the room above it (from the phone's
    /// top edge, under the status bar) is its room on the left, the shoulder
    /// line with it; CLIP and MENU one block centred;
    /// the plaque centred between ANALOG and SELECT, as large as fits.
    /// Inner on its side: the cross and the faces down by half of the left
    /// stick's height; MENU on SELECT and START's drawn line; ANALOG and CLIP
    /// as on the outer screen; the plaque larger.
    static func playStationNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        let base = base(system: .ps1, windowSize: windowSize, insets: insets)
        guard var picture = base.screens[.main] else { return nil }
        var c = base.controls
        var dress = DuoDress()
        let faces: [ControlElement] = [.btnA, .btnB, .btnX, .btnY]
        /// A cluster's plateau (`PlayStationSkin.drawRaisedGround`): a disc on
        /// the cluster, the cross's size times `ps1PlateauScale`, never smaller
        /// than the cluster and a 6-point lip.
        func plateau(_ cluster: CGRect) -> CGRect {
            let pad = c[.dpad].map { max($0.width, $0.height) * ControlLayoutDefaults.ps1PlateauScale } ?? 0
            let d = max(pad, max(cluster.width, cluster.height) + 12 * k)
            return CGRect(x: cluster.midX - d / 2, y: cluster.midY - d / 2, width: d, height: d)
        }
        func union(_ es: [ControlElement]) -> CGRect {
            es.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }
        }
        func centre(_ e: ControlElement, x: CGFloat, y: CGFloat) {
            guard let f = c[e] else { return }
            c[e] = CGRect(x: x - f.width / 2, y: y - f.height / 2, width: f.width, height: f.height)
        }
        /// CLIP and MENU one block centred across the page on the shoulder line.
        func clipMenuOnShoulderLine(gapFraction: CGFloat) {
            guard let menu = c[.btnMenu], let clip = c[.btnClip], let l1 = c[.btnL] else { return }
            let gap = menu.width * gapFraction
            let left = W / 2 - (clip.width + gap + menu.width) / 2
            centre(.btnClip, x: left + clip.width / 2, y: l1.midY)
            centre(.btnMenu, x: left + clip.width + gap + menu.width / 2, y: l1.midY)
        }
        /// ANALOG on the cross's x, CLIP on the faces', each centred between L1's
        /// bottom and the top of its cluster's plateau.
        func analogAndClipOverClusters() {
            guard let l1 = c[.btnL], let pad = c[.dpad] else { return }
            let padTop = plateau(pad).minY
            centre(.btnMode, x: pad.midX, y: (l1.maxY + padTop) / 2)
            let fs = union(faces)
            if !fs.isNull { centre(.btnClip, x: fs.midX, y: (l1.maxY + plateau(fs).minY) / 2) }
        }
        /// MENU on SELECT and START's drawn line.
        func menuOnMarks() {
            guard let sel = c[.btnSelect], let menu = c[.btnMenu] else { return }
            centre(.btnMenu, x: menu.midX, y: ps1MarkY(.btnSelect, sel))
        }
        /// The plaque centred across the page between ANALOG's bottom and SELECT's top.
        func brandBetweenAnalogAndSelect() {
            guard let mode = c[.btnMode], let sel = c[.btnSelect] else { return }
            let top = mode.maxY, bottom = sel.minY
            let row = CGRect(x: 0, y: top, width: W, height: max(0, bottom - top))
            let sides = c.filter { $0.key != .btnMode && $0.key != .btnSelect && $0.key != .btnStart }
                .map(\.value).filter { $0.minY < row.maxY && $0.maxY > row.minY }
            let cx = W / 2
            let left = sides.filter { $0.midX < cx }.map(\.maxX).max() ?? 0
            let right = sides.filter { $0.midX > cx }.map(\.minX).min() ?? W
            let half = max(0, min(cx - left, right - cx) - 8 * k)
            dress.ps1Brand = CGRect(x: cx - half, y: top, width: 2 * half, height: row.height)
        }
        /// The plaque in the band above the picture's panel, across it.
        func brandAbovePicture() {
            let top = picture.minY - ControlLayoutDefaults.ps1LandscapeSkirt * k
            let bars = [ControlElement.btnL, .btnL2, .btnR, .btnR2].compactMap { c[$0] }
            let left = bars.filter { $0.midX < W / 2 }.map(\.maxX).max() ?? 0
            let right = bars.filter { $0.midX > W / 2 }.map(\.minX).min() ?? W
            let cx = (left + right) / 2
            let half = max(0, (right - left) / 2 - 8 * k)
            dress.ps1Brand = CGRect(x: cx - half, y: 0, width: 2 * half, height: max(0, top))
        }
        /// The plaque half its size, about the same centre (2026-12-02): its room
        /// halved both ways (the dress fits it to 70 % of the room's height).
        func halveBrand() {
            guard let r = dress.ps1Brand else { return }
            dress.ps1Brand = r.insetBy(dx: r.width / 4, dy: r.height / 4)
        }
        let thumbs: [ControlElement] = [.dpad, .btnA, .btnB, .btnX, .btnY, .stickLeft, .stickRight, .btnL3, .btnR3]
        let stickH = c[.stickLeft]?.height ?? 0
        switch (screen, wide) {
        case (.outer, false):
            clipMenuOnShoulderLine(gapFraction: 0.5)
            shift(&c, thumbs, dy: stickH * 0.4)
            brandBetweenAnalogAndSelect()
            dress.ps1BrandOnPlateauTone = true
            // 35 % smaller, about the same centre (2026-12-02, third round).
            if let r = dress.ps1Brand { dress.ps1Brand = r.insetBy(dx: r.width * 0.175, dy: r.height * 0.175) }
        case (.outer, true):
            shift(&c, [.stickLeft, .stickRight, .btnL3, .btnR3], dy: -stickH * 0.4)
            // L3 and R3 up by half their own height (2026-12-02).
            if let l3 = c[.btnL3] { shift(&c, [.btnL3, .btnR3], dy: -l3.height / 2) }
            menuOnMarks()
            if let menu = c[.btnMenu] {
                for e in [ControlElement.btnSelect, .btnStart] {
                    if let f = c[e] { centre(e, x: menu.midX + 2 * (f.midX - menu.midX), y: f.midY) }
                }
            }
            analogAndClipOverClusters()
            brandAbovePicture()
            halveBrand()
        case (.inner, false):
            // His note measures from the phone's top edge, not the status bar's.
            let side = picture.minX
            let dy = side - picture.minY
            if dy < 0 {
                picture = picture.offsetBy(dx: 0, dy: dy)
                shift(&c, [.btnL, .btnL2, .btnR, .btnR2, .btnMenu, .btnClip], dy: dy)
            }
            clipMenuOnShoulderLine(gapFraction: 0.5)
            // 2026-12-04: the shoulder line centred between the picture's panel
            // bottom and the top of the cross's plateau.
            if let pad = c[.dpad], let l1 = c[.btnL] {
                let top = picture.maxY + ControlLayoutDefaults.ps1PortraitSkirt * k
                let bottom = plateau(pad).minY
                shift(&c, [.btnL, .btnL2, .btnR, .btnR2, .btnClip, .btnMenu], dy: (top + bottom) / 2 - l1.midY)
            }
            brandBetweenAnalogAndSelect()
            halveBrand()
        case (.inner, true):
            shift(&c, [.dpad] + faces, dy: stickH / 2)
            menuOnMarks()
            // 2026-12-04: each cluster down until its plateau touches the stick's
            // surround under it (`ControlLayoutDefaults.ps1StickBossSpan`).
            for (cluster, stick) in [([ControlElement.dpad], ControlElement.stickLeft), (faces, .stickRight)] {
                let block = union(cluster)
                guard !block.isNull, let st = c[stick] else { continue }
                let p = plateau(block)
                let boss = max(st.width, st.height) * ControlLayoutDefaults.ps1StickBossSpan / 2
                // The two discs touch: centre distance = the sum of their radii.
                let need = p.width / 2 + boss
                let dx = st.midX - p.midX
                guard need > abs(dx) else { continue }
                let targetY = st.midY - sqrt(need * need - dx * dx)
                shift(&c, cluster, dy: targetY - p.midY)
            }
            analogAndClipOverClusters()
            // L1 L2 R1 R2 a fifth narrower; L2 over L1, R2 over R1, each pair
            // centred across between its stick's surround and SELECT (START on
            // the right), and in height between the picture's panel and the
            // window's bottom, 70 % of R3's height apart.
            let panelBottom = picture.maxY + ControlLayoutDefaults.ps1LandscapeSkirt * k
            let gap = (c[.btnR3]?.height ?? 40 * k) * 0.7
            for (upper, lower, stick, inner) in [(ControlElement.btnL2, ControlElement.btnL, ControlElement.stickLeft, ControlElement.btnSelect),
                                                 (.btnR2, .btnR, .stickRight, .btnStart)] {
                guard var u = c[upper], var l = c[lower], let st = c[stick], let mark = c[inner] else { continue }
                u.size.width *= 0.8; l.size.width *= 0.8
                let boss = max(st.width, st.height) * ControlLayoutDefaults.ps1StickBossSpan / 2
                let leftSide = upper == .btnL2
                let lo = leftSide ? st.midX + boss : mark.maxX
                let hi = leftSide ? mark.minX : st.midX - boss
                let cx = (lo + hi) / 2
                let blockH = u.height + gap + l.height
                let top = (panelBottom + H) / 2 - blockH / 2
                c[upper] = CGRect(x: cx - u.width / 2, y: top, width: u.width, height: u.height)
                c[lower] = CGRect(x: cx - l.width / 2, y: top + u.height + gap, width: l.width, height: l.height)
            }
            // The plaque centred across the window, between its top and the picture's
            // (second round, 2026-12-04; it stood between ANALOG and the cross), clear
            // of the shoulder bars only where they reach it.
            let panelTop = picture.minY - ControlLayoutDefaults.ps1LandscapeSkirt * k
            let bars = [ControlElement.btnL, .btnL2, .btnR, .btnR2].compactMap { c[$0] }
                .filter { $0.minY < panelTop && $0.maxY > 0 }
            let leftEnd = bars.filter { $0.midX < W / 2 }.map(\.maxX).max() ?? 0
            let rightEnd = bars.filter { $0.midX > W / 2 }.map(\.minX).min() ?? W
            let half = max(0, min(W / 2 - leftEnd, rightEnd - W / 2) - 8 * k)
            dress.ps1Brand = CGRect(x: W / 2 - half, y: 0, width: 2 * half, height: max(0, panelTop))
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - NES, his notes of 2026-11-30 (on `nesPage`)

    /// Outer upright: MENU and CLIP where the Game Boy's Duo page has them, the
    /// picture and its panel smaller so the panel clears them; the mark at the
    /// bottom left (`DuoDress.nesBrandAtPad`). Outer on its side: SELECT, MENU
    /// and START up until the room above them (to the picture) equals the
    /// panel's margin under them, the panel shorter with them. Inner upright:
    /// A and B up until B's centre is START's, the cross level with them; the
    /// picture as large as keeps its panel clear of MENU and CLIP, which go
    /// down as far as stays clear of A B's well and leaves the mark its room
    /// above SELECT; the panel hugs the picture. Inner on its side: A and B up
    /// until B's centre is MENU's, the cross level with them, CLIP level with
    /// the mark (above the cross).
    static func nesNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        guard let page = nesPage(system: .nes, screen: screen, windowSize: windowSize, insets: insets),
              var picture = page.screens[.main] else { return nil }
        var c = page.controls
        var dress = DuoDress()
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let skirt = DressKind.nesPanelSkirt * k
        let wide = W > H
        switch (screen, wide) {
        case (.outer, false):
            // MENU and CLIP at the Game Boy's places on this window.
            if let gb = gameBoy(screen: .outer, windowSize: windowSize, insets: insets) {
                for e in [ControlElement.btnMenu, .btnClip] {
                    if let to = gb.controls[e], let f = c[e] {
                        c[e] = CGRect(x: to.midX - f.width / 2, y: to.midY - f.height / 2,
                                      width: f.width, height: f.height)
                    }
                }
            }
            // The panel's bottom (the picture's plus its skirt) above them.
            if let ceiling = [ControlElement.btnMenu, .btnClip].compactMap({ c[$0]?.minY }).min() {
                let h = ceiling - 4 * k - skirt - picture.minY
                if h < picture.height {
                    let w = h * picture.width / max(1, picture.height)
                    picture = CGRect(x: picture.midX - w / 2, y: picture.minY, width: w, height: h)
                }
            }
            dress.nesBrandAtPad = true
            // A and B (and their well, drawn from them) 1.25 times larger, their
            // top and right kept, growing left (2026-12-04).
            scaleBlock(&c, [.btnA, .btnB], by: 1.25, anchorX: 1, anchorY: 0)
        case (.outer, true):
            // The row up: as much room above it (to the picture's bottom) as
            // the panel keeps under it (`NintendoEntertainmentSystemSkin`'s
            // 10-point margin).
            let row: [ControlElement] = [.btnSelect, .btnMenu, .btnStart]
            if let top = row.compactMap({ c[$0]?.minY }).min() {
                shift(&c, row, dy: picture.maxY + 10 * k - top)
            }
            // A and B (and their well) 1.25 times larger, their bottom and left
            // kept, growing right (2026-12-04).
            scaleBlock(&c, [.btnA, .btnB], by: 1.25, anchorX: 0, anchorY: 1)
        case (.inner, false):
            // A and B up, B's centre on START's; the cross level with them.
            if let b = c[.btnB], let start = c[.btnStart] {
                shift(&c, [.btnA, .btnB], dy: start.midY - b.midY)
            }
            if let a = c[.btnA], let b = c[.btnB], let pad = c[.dpad] {
                shift(&c, [.dpad], dy: (a.union(b)).midY - pad.midY)
            }
            // MENU and CLIP (one line) as low as stays clear of A B's well and
            // leaves the mark its room above SELECT (the dress's own band:
            // its height and 16 points, `drawBrand` on a tablet).
            if let menu = c[.btnMenu], let clip = c[.btnClip], let a = c[.btnA], let b = c[.btnB],
               let select = c[.btnSelect] {
                let wellTop = DressKind.nesFaceWellTop(a: a, b: b, scale: k)
                let brandH = nesBrandHeight(scale: k)
                let lowest = min(wellTop - 6 * k, select.minY - brandH - 16 * k - 2 * k)
                let dy = lowest - max(menu.maxY, clip.maxY)
                if dy > 0 { shift(&c, [.btnMenu, .btnClip], dy: dy) }
            }
            // The picture as large as keeps its panel (its skirt all round)
            // clear of MENU and CLIP and inside the window under the status bar.
            if let ceiling = [ControlElement.btnMenu, .btnClip].compactMap({ c[$0]?.minY }).min() {
                let top = insets.top + 8 * k + skirt
                let bottom = ceiling - 8 * k - skirt
                let room = CGRect(x: skirt + 8 * k, y: top, width: W - 2 * (skirt + 8 * k),
                                  height: max(0, bottom - top))
                let aspect = picture.width / max(1, picture.height)
                var w = room.width, h = w / aspect
                if h > room.height { h = room.height; w = h * aspect }
                if w > picture.width {
                    picture = CGRect(x: W / 2 - w / 2, y: top, width: w, height: h)
                }
            }
            dress.nesPanelHugsPicture = true
        case (.inner, true):
            // A and B up, B's centre on MENU's; the cross level with them.
            if let b = c[.btnB], let menu = c[.btnMenu] {
                shift(&c, [.btnA, .btnB], dy: menu.midY - b.midY)
            }
            if let a = c[.btnA], let b = c[.btnB], let pad = c[.dpad] {
                shift(&c, [.dpad], dy: (a.union(b)).midY - pad.midY)
            }
            // CLIP level with the mark, which the dress centres between the
            // window's top and the cross's top.
            if let pad = c[.dpad], let clip = c[.btnClip] {
                shift(&c, [.btnClip], dy: pad.minY / 2 - clip.midY)
            }
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    /// The NES mark's height as its dress draws it (`NintendoEntertainmentSystemSkin.drawBrand`:
    /// the 14-point icon or the word, 14 points round it, an eighth larger).
    static func nesBrandHeight(scale k: CGFloat) -> CGFloat { (14 + 14) * k * 1.125 }

    // MARK: - Master System, his notes of 2026-11-30 (on `nesPage`)

    /// Outer upright: PAUSE on MENU's x; the mark on PAUSE's y, as wide as the
    /// 1 and 2 block (their plates), on its x. Outer on its side: the mark
    /// centred over the picture's panel, in the room above it; 1 and 2 and the
    /// cross on PAUSE's y. Inner upright: the mark centred across the page,
    /// between MENU's bottom and PAUSE's top, as large as fits there. Inner on
    /// its side: MENU and PAUSE swap; the mark above the panel as on the outer
    /// screen; CLIP, 1 and 2 up together until 1 and 2's centre is MENU's, the
    /// cross level with them; the picture (2 % smaller) set between the cross
    /// and 1, which now stands beside it, so its panel clears both.
    static func smsNotes(screen: DuoScreen, windowSize: CGSize, insets: UIEdgeInsets) -> DuoPage? {
        guard let page = nesPage(system: .sms, screen: screen, windowSize: windowSize, insets: insets),
              var picture = page.screens[.main] else { return nil }
        var c = page.controls
        var dress = DuoDress()
        let W = windowSize.width, H = windowSize.height
        let k = EmulatorLayoutGeometry.deviceScale(for: windowSize)
        let wide = W > H
        /// A button's plate (`MasterSystemSkin.drawButtonPlate`): the square under
        /// the cap and the red bar above it.
        func plate(_ e: ControlElement) -> CGRect? {
            guard let f = c[e] else { return nil }
            let d = min(f.width, f.height), side = d * ControlLayoutDefaults.smsPlateScale
            let top = f.midY - side * 0.46 - d * 0.035 - d * 0.24
            return CGRect(x: f.midX - side / 2, y: top, width: side, height: f.midY + side * 0.46 - top)
        }
        /// The cross's printed keyline (`MasterSystemSkin.drawCrossPrint`), its label above it.
        func crossPrint() -> CGRect? {
            guard let d = c[.dpad] else { return nil }
            let side = min(d.width, d.height)
            return CGRect(x: d.midX - side / 2, y: d.midY - side / 2, width: side, height: side)
                .insetBy(dx: -side * 0.05, dy: -side * 0.08)
        }
        /// The mark above the panel round the picture on its side, centred on it:
        /// the room between the window's top and the panel's top, as wide as the
        /// base gives it in the left gutter.
        func brandAbovePanel() -> CGRect {
            let panelTop = picture.minY - EmulatorLayoutGeometry.smsLandscapeSurroundTop * k
            let width = max(0, picture.minX - 8 * k - 16 * k)
            let cx = W / 2
            return CGRect(x: cx - width / 2, y: 0, width: width, height: max(0, panelTop))
        }
        switch (screen, wide) {
        case (.outer, false):
            if let menu = c[.btnMenu], let pause = c[.btnStart] {
                shift(&c, [.btnStart], dx: menu.midX - pause.midX)
            }
            if let p1 = plate(.btnB), let p2 = plate(.btnA), let pause = c[.btnStart] {
                let block = p1.union(p2)
                dress.smsBrand = CGRect(x: block.minX, y: pause.midY - 40 * k, width: block.width, height: 80 * k)
                dress.smsBrandFillsWidth = true
            }
        case (.outer, true):
            if let pause = c[.btnStart] {
                for group in [[ControlElement.btnA, .btnB], [.dpad]] {
                    let mid = group.compactMap { c[$0] }.reduce(CGRect.null) { $0.union($1) }.midY
                    shift(&c, group, dy: pause.midY - mid)
                }
            }
            dress.smsBrand = brandAbovePanel()
        case (.inner, false):
            if let menu = c[.btnMenu], let pause = c[.btnStart] {
                let band = CGRect(x: 0, y: menu.maxY, width: W, height: max(0, pause.minY - menu.maxY))
                let cx = W / 2
                // Clear of the cross's print and of 1 and 2's plates across that band.
                let sides = [crossPrint(), plate(.btnA), plate(.btnB)].compactMap { $0 }
                    .filter { $0.minY < band.maxY && $0.maxY > band.minY }
                let left = sides.filter { $0.midX < cx }.map(\.maxX).max() ?? 0
                let right = sides.filter { $0.midX > cx }.map(\.minX).min() ?? W
                let half = max(0, min(cx - left, right - cx) - 10 * k)
                dress.smsBrand = CGRect(x: cx - half, y: band.minY, width: 2 * half, height: band.height)
            }
        case (.inner, true):
            // MENU and PAUSE swap places.
            if let menu = c[.btnMenu], let pause = c[.btnStart] {
                c[.btnMenu] = CGRect(x: pause.midX - menu.width / 2, y: pause.midY - menu.height / 2,
                                     width: menu.width, height: menu.height)
                c[.btnStart] = CGRect(x: menu.midX - pause.width / 2, y: menu.midY - pause.height / 2,
                                      width: pause.width, height: pause.height)
            }
            // CLIP, 1 and 2 up together until 1 and 2's centre is MENU's; the cross level.
            if let menu = c[.btnMenu], let a = c[.btnA], let b = c[.btnB] {
                shift(&c, [.btnClip, .btnA, .btnB], dy: menu.midY - (a.union(b)).midY)
            }
            if let a = c[.btnA], let b = c[.btnB], let pad = c[.dpad] {
                shift(&c, [.dpad], dy: (a.union(b)).midY - pad.midY)
            }
            // 1 now stands beside the picture's panel: the picture, no larger,
            // set between the cross's print and 1's plate, its panel (8 points
            // each side, `MasterSystemSkin.drawScreenPanel`) 8 points clear of
            // each; the row under it follows its centre.
            if let print = crossPrint(), let p1 = plate(.btnB) {
                let side = 8 * k, clear = 8 * k
                let lo = print.maxX + clear + side, hi = p1.minX - clear - side
                let w = min(picture.width, max(0, hi - lo))
                let h = w * picture.height / max(1, picture.width)
                let moved = CGRect(x: (lo + hi) / 2 - w / 2, y: picture.minY, width: w, height: h)
                shift(&c, [.btnMenu, .btnStart], dx: moved.midX - picture.midX)
                picture = moved
            }
            dress.smsBrand = brandAbovePanel()
        }
        return DuoPage(screens: [.main: picture], controls: c, dress: dress)
    }

    // MARK: - Shared placement helpers (the other consoles, 2026-11-30)

    /// Moves `elements` together by `dy`, or as much of it as keeps them clear of
    /// every other control, of the screens and inside the window (the moving
    /// group's own members may touch one another, as they do on the base).
    static func moveClear(_ controls: inout [ControlElement: CGRect], _ elements: [ControlElement],
                          dy: CGFloat, screens: [ScreenComponent: CGRect], windowSize: CGSize) {
        guard dy != 0 else { return }
        let moving = Set(elements)
        let others = controls.filter { !moving.contains($0.key) }.map(\.value) + Array(screens.values)
        let window = CGRect(origin: .zero, size: windowSize).insetBy(dx: -0.5, dy: -0.5)
        func clear(_ t: CGFloat) -> Bool {
            for e in elements {
                guard let f = controls[e]?.offsetBy(dx: 0, dy: t) else { continue }
                if !window.contains(f) { return false }
                for o in others {
                    let i = f.intersection(o)
                    if !i.isNull, i.width > 0.5, i.height > 0.5 { return false }
                }
            }
            return true
        }
        // The furthest step toward dy that is clear, in 1-point steps.
        let sign: CGFloat = dy > 0 ? 1 : -1
        var best: CGFloat = 0
        var t: CGFloat = 0
        while abs(t) < abs(dy) {
            t = sign * min(abs(t) + 1, abs(dy))
            if clear(t) { best = t } else { break }
        }
        if best != 0 { shift(&controls, elements, dy: best) }
    }

    /// MENU and CLIP on one height, the average of theirs (his Game Boy note),
    /// each only if it lands clear of everything; otherwise both stay.
    static func levelMenuAndClip(_ controls: inout [ControlElement: CGRect],
                                 screens: [ScreenComponent: CGRect], windowSize: CGSize) {
        guard controls[.btnMenu] != nil, controls[.btnClip] != nil else { return }
        var trial = controls
        menuAndClipLevel(&trial)
        let moved: [ControlElement] = [.btnMenu, .btnClip]
        let others = trial.filter { !moved.contains($0.key) }.map(\.value) + Array(screens.values)
        let window = CGRect(origin: .zero, size: windowSize)
        for e in moved {
            guard let f = trial[e], window.contains(f) else { return }
            for o in others {
                let i = f.intersection(o)
                if !i.isNull, i.width > 0.5, i.height > 0.5 { return }
            }
        }
        if let m = trial[.btnMenu], let c = trial[.btnClip], m.intersects(c) { return }
        controls = trial
    }

    /// The Game Boy dress's margins round the picture on a phone upright
    /// (`GameBoySkin.portraitDeco`), in reference points: beside it the LED's
    /// cluster (the BATTERY word, 49.9 pt, the width
    /// `EmulatorLayoutGeometry.tabletGBCSurroundSide` is built from) and two
    /// 8 pt gaps; above it the 22 pt DOT MATRIX band and two 8 pt gaps.
    static let phoneGBCPadH: CGFloat = 49.9 + 2 * 8
    static let phoneGBCPadV: CGFloat = 22 + 2 * 8
}
