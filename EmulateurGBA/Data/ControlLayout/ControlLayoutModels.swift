//
//  ControlLayoutModels.swift
//  EmulateurGBA
//
//  Data models for custom control layouts and presets.
//

import CoreGraphics
import Foundation

/// Identifies every movable element in the controls overlay.
enum ControlElement: String, Codable, CaseIterable {
    // GBA base buttons
    case dpad, btnA, btnB, btnL, btnR, btnStart, btnSelect, btnMenu, btnClip
    // NDS additions
    case btnX, btnY, btnMic
    // PlayStation additions: the second pair of shoulders, and the pad's own
    // ANALOG switch. The first new elements since the DS. Appended, never
    // reordered: the raw values are what a saved preset stores.
    case btnL2, btnR2, btnMode
    // The two analog sticks. Separate elements rather than one, because they do
    // unrelated jobs: the left one moves the character, the right one moves the
    // camera, and a player repositioning one has no reason to want the other to
    // follow. They sit BESIDE the cross rather than replacing it, as on the pad.
    case stickLeft, stickRight
    // The stick CLICKS, as buttons of their own rather than as a tap on the
    // stick. A stick is DRAGGED, and a control that is dragged cannot also
    // report a press without one becoming the other's accident. These sit
    // beside their stick and answer only to a deliberate hold.
    case btnL3, btnR3
    // The Nintendo 64's four C buttons. Separate elements, like the face
    // buttons, because on the hardware they are four separate yellow buttons
    // and a game reads each on its own (Ocarina of Time puts an item on three
    // of them). Appended, never reordered, like every element before them.
    case btnCUp, btnCDown, btnCLeft, btnCRight

    /// Elements present on GBA (full Game Boy Advance button set, incl. L/R).
    static let gbaElements: [ControlElement] = [.dpad, .btnA, .btnB, .btnL, .btnR, .btnStart, .btnSelect, .btnMenu, .btnClip]

    /// Elements present on GB / GBC: the GBA set minus the L/R shoulder buttons,
    /// which GB/GBC hardware does not have.
    static let gbcElements: [ControlElement] = [.dpad, .btnA, .btnB, .btnStart, .btnSelect, .btnMenu, .btnClip]

    /// Elements present on NDS (all GBA + X/Y/Mic).
    ///
    /// No longer `allCases`: that was true while the DS had every element there
    /// was, and the PlayStation's second shoulder pair ended it. Spelled out so
    /// adding an element to another console can never silently appear on the DS.
    static let ndsElements: [ControlElement] =
        [.dpad, .btnA, .btnB, .btnL, .btnR, .btnStart, .btnSelect, .btnMenu, .btnClip,
         .btnX, .btnY, .btnMic]

    /// Elements present on the SNES: the DS set without the microphone. The pad is
    /// the same shape — four face buttons in a diamond plus two shoulders — which
    /// is why no new element had to be invented for it.
    static let snesElements: [ControlElement] = ndsElements.filter { $0 != .btnMic }

    /// Elements present on the PlayStation: the SNES set plus L2 and R2.
    ///
    /// The widest pad the app carries, and the first that needed a new element.
    /// The two sticks ARE here: they are drawn on the glass and dragged with a
    /// thumb, so they are laid out like any other control. (An earlier draft of
    /// this list left them out on the theory that a stick could only arrive from
    /// a physical pad; the comment outlived the decision by several rounds.)
    static let ps1Elements: [ControlElement] =
        snesElements + [.btnL2, .btnR2, .btnMode, .stickLeft, .stickRight,
                        .btnL3, .btnR3]

    /// Elements present on the Nintendo 64: the cross, A and B, the three
    /// triggers (L, R and Z, which is `btnL2`), START, the control stick, the
    /// four C buttons, and the app's own MENU and CLIP.
    ///
    /// Nothing the pad does not have. No SELECT (the console has none), no X or
    /// Y, and no second stick: the C buttons do the job a right stick does on
    /// later pads, and they are buttons, so they are drawn as buttons. Z reuses
    /// `btnL2` rather than adding an element, because the input bit the bridge
    /// reads for Z is `GBAInput.l2`. On this console it is laid out and drawn as
    /// a round face beside A and B (2026-09-27), not as the PlayStation's bar.
    static let n64Elements: [ControlElement] =
        [.dpad, .btnA, .btnB, .btnL, .btnR, .btnL2, .btnStart, .btnMenu, .btnClip,
         .stickLeft, .btnCUp, .btnCDown, .btnCLeft, .btnCRight]

    /// Elements present on the Mega Drive: the cross, the six face buttons,
    /// START and MODE, and the app's MENU and CLIP.
    ///
    /// No element is new. The six faces are the six buttons the app already
    /// places, chosen by the bit each one sends (see BlastEmBridge.h): A is
    /// `btnY`, B `btnA`, C `btnB`; X is `btnL`, Y `btnX`, Z `btnR`. On this console L and R are drawn and sized as round faces in the
    /// upper row rather than as shoulder bars, as the Nintendo 64 draws Z
    /// (`btnL2`) round. MODE is `btnSelect`, the pad's small button in that
    /// place. Saved presets and the editor therefore need nothing new.
    static let mdElements: [ControlElement] =
        [.dpad, .btnA, .btnB, .btnX, .btnY, .btnL, .btnR, .btnStart, .btnSelect, .btnMenu, .btnClip]

    /// The six faces in the Mega Drive's own order: the lower row A B C, then
    /// the upper row X Y Z, each left to right.
    static let mdLowerRow: [ControlElement] = [.btnY, .btnA, .btnB]
    static let mdUpperRow: [ControlElement] = [.btnL, .btnX, .btnR]
    static let mdFaces: [ControlElement] = mdLowerRow + mdUpperRow

    /// Elements present on the Master System and the Game Gear: the cross, the
    /// pad's 1 and 2, the console's PAUSE or START, MENU and CLIP. See
    /// `elements(for:)`.
    static let sega8BitElements: [ControlElement] = gbcElements.filter { $0 != .btnSelect }

    /// Elements present on the PSP: the PlayStation's pad without what the PSP
    /// lacks. It keeps the cross, the four symbol faces, L and R, SELECT, START,
    /// MENU, CLIP and ONE analog nub (the left stick's element); it has no
    /// second shoulder pair, no right stick, no stick clicks and no ANALOG
    /// switch (its nub is always analog). See `elements(for:)`.
    static let pspElements: [ControlElement] = ps1Elements.filter {
        ![.btnL2, .btnR2, .stickRight, .btnL3, .btnR3, .btnMode].contains($0)
    }

    /// Elements present on the 3DS (on the PlayStation's page): that page
    /// without the two stick clicks and ANALOG. The right stick is the New
    /// 3DS's C-stick. MIC is the DS's: a recorded blow while it is held.
    static let n3dsElements: [ControlElement] = ps1Elements.filter {
        ![.btnL3, .btnR3, .btnMode].contains($0)
    } + [.btnMic]

    /// The C buttons, in one list because the layout, the sizes and the
    /// control view all have to agree about which four they are.
    static let n64CButtons: [ControlElement] = [.btnCUp, .btnCDown, .btnCLeft, .btnCRight]

    /// The element set for a given system — the single source of truth used by the
    /// store, the in-game controls, and the editor so they never drift apart.
    static func elements(for system: PresetSystem) -> [ControlElement] {
        switch system {
        case .nds: return ndsElements
        case .gba: return gbaElements
        case .gbc: return gbcElements
        case .snes: return snesElements
        // The NES pad is the Game Boy's exactly: D-pad, two buttons, Start and
        // Select. It shares the set rather than declaring an identical one.
        case .nes: return gbcElements
        // The Master System and the Game Gear have the same pad: a cross, 1 and
        // 2 (B and A here), and one more button, PAUSE on the Master System's
        // console and START on the Game Gear (START here). No SELECT on either,
        // so the set is the Game Boy's without it; the NES page they share
        // (`layoutPage`) places SELECT for nothing on these two.
        case .sms, .gg: return sega8BitElements
        case .ps1: return ps1Elements
        case .psp: return pspElements
        case .n64: return n64Elements
        case .md: return mdElements
        // The 3DS's pad on the PlayStation's page (`layoutPage`): the cross,
        // the circle pad (the left stick), A B X Y in the same diamond, L and
        // R, ZL and ZR (the second shoulder pair, `btnL2` / `btnR2`), SELECT
        // and START, the New 3DS's C-stick as the right stick, and MIC (the
        // DS's recorded blow). No stick clicks and no ANALOG switch.
        case .n3ds: return n3dsElements
        }
    }

    /// Whether the editor offers to turn this control a quarter (his ask,
    /// 2026-12-10): the bars only, the controls longer than they are tall
    /// (`ShoulderButton`: L and R, the second shoulders L2 / R2, ZL / ZR),
    /// never a round face, the cross, a stick or a screen. Decided from the
    /// VIEW the game draws for it on this console, so the N64's Z (`btnL2`)
    /// and the Mega Drive's X and Z (`btnL` / `btnR`), round faces there, are
    /// not. Asked only of the elements the console has.
    func canTurn(on system: PresetSystem) -> Bool {
        switch self {
        case .btnL, .btnR: return system != .md
        case .btnL2: return system != .n64
        case .btnR2: return true
        default: return false
        }
    }

    /// Human-readable name for display in the editor.
    var displayName: String {
        switch self {
        // Named for the button they PRESS, not the stick they sit beside: a
        // player moving "L3" in the editor is placing the click, and the stick
        // is a separate element they can place separately.
        case .btnL3: return "L3"
        case .btnR3: return "R3"
        case .dpad: return "D-Pad"
        case .btnA: return "A"
        case .btnB: return "B"
        case .btnL: return "L"
        case .btnR: return "R"
        case .btnStart: return "Start"
        case .btnSelect: return "Select"
        case .btnMenu: return "Menu"
        case .btnX: return "X"
        case .btnY: return "Y"
        case .btnMic: return "Mic"
        // CLIP's seat, the fast-forward button since 1.3.6 (the element keeps
        // its stored name so every saved preset still finds it).
        case .btnClip: return NSLocalizedString("ff.button.a11y", comment: "")
        case .btnL2: return "L2"
        case .btnR2: return "R2"
        case .btnMode: return "Mode"
        case .stickLeft: return "Left Stick"
        case .stickRight: return "Right Stick"
        case .btnCUp: return "C Up"
        case .btnCDown: return "C Down"
        case .btnCLeft: return "C Left"
        case .btnCRight: return "C Right"
        }
    }

    /// The name the CONSOLE prints on that control, which is what the editor has
    /// to show.
    ///
    /// `displayName` above stays generic: it is what a control is called in code
    /// and on every console that prints nothing different. The PlayStation prints
    /// three of them differently, and the editor was showing the generic name for
    /// all three -- a player customising the pad read "L", "R" and "Mode" while
    /// the game under it reads L1, R1 and ANALOG. `PS1TouchControlsView` sets
    /// those three titles for the game; this is the same answer for the editor,
    /// in one place so the two cannot drift again. ANALOG in particular is a
    /// settled decision (2026-08-24): it is the word Sony silkscreens, and the
    /// What's New string was corrected to it while this one was missed.
    func displayName(for system: PresetSystem) -> String {
        // The Mega Drive prints its own letters on the six faces (see
        // `mdElements` for which element is which) and MODE where SELECT sits.
        if system == .md {
            switch self {
            case .btnY: return "A"
            case .btnA: return "B"
            case .btnB: return "C"
            case .btnL: return "X"
            case .btnX: return "Y"
            case .btnR: return "Z"
            case .btnSelect: return "Mode"
            default: return displayName
            }
        }
        // The Master System and the Game Gear print 1 and 2 on their two buttons
        // (B and A here, left and right, see MesenBridge), and the Master
        // System's extra button is PAUSE, on the console rather than the pad.
        if system == .sms || system == .gg {
            switch self {
            case .btnB: return "1"
            case .btnA: return "2"
            case .btnStart where system == .sms: return "Pause"
            default: return displayName
            }
        }
        // The Nintendo 64 prints Z on the trigger that is `btnL2` here, and the
        // stick is its only one, so "Left Stick" would name a pair it lacks.
        if system == .n64 {
            switch self {
            case .btnL2: return "Z"
            case .stickLeft: return "Control Stick"
            default: return displayName
            }
        }
        // The 3DS (phase 1, on the PlayStation's page) prints ZL and ZR on the
        // second shoulder pair, and its stick is the circle pad.
        if system == .n3ds {
            switch self {
            case .btnL2: return "ZL"
            case .btnR2: return "ZR"
            case .stickLeft: return "Circle Pad"
            case .stickRight: return "C-Stick"
            default: return displayName
            }
        }
        // The four faces print the symbols on both PlayStation pads, the PSP's
        // and the PlayStation's, in the places PCSXBridge and PSPBridge map
        // them to (a the right face, b the bottom, x the top, y the left). The
        // editor showed A, B, X and Y on both (found 2026-10-10). The same
        // glyphs as the remap screen's (`RemappableInput.displayName(for:)`);
        // spelled here rather than read from there because this file builds
        // without the input layer, and a test holds the two equal.
        if system == .ps1 || system == .psp {
            switch self {
            case .btnA: return "◯"
            case .btnB: return "✕"
            case .btnX: return "△"
            case .btnY: return "□"
            default: break
            }
        }
        // The PSP prints L and R on its shoulders (one pair, so no number) and
        // has one nub, so "Left Stick" would name a pair it lacks.
        if system == .psp {
            switch self {
            case .stickLeft: return "Analog Stick"
            default: return displayName
            }
        }
        guard system == .ps1 else { return displayName }
        switch self {
        case .btnL: return "L1"
        case .btnR: return "R1"
        case .btnMode: return "ANALOG"
        default: return displayName
        }
    }

    /// What a C button prints on its face: a C and the direction it points,
    /// which is how the pad marks them. nil for every other control. Small
    /// triangles, the ones iOS never draws as emoji. Shared by the game's
    /// buttons and the layout editor's, so the two show the same mark.
    var cButtonFace: String? {
        switch self {
        case .btnCUp: return "C\u{25B4}"
        case .btnCDown: return "C\u{25BE}"
        case .btnCLeft: return "C\u{25C2}"
        case .btnCRight: return "C\u{25B8}"
        default: return nil
        }
    }

    /// Default width in points (before controlScale is applied).
    var defaultSize: CGSize {
        switch self {
        case .dpad:      return CGSize(width: 165, height: 165)
        case .btnA:      return CGSize(width: 72.6, height: 72.6)
        case .btnB:      return CGSize(width: 63.8, height: 63.8)
        case .btnX:      return CGSize(width: 63.8, height: 63.8)
        case .btnY:      return CGSize(width: 63.8, height: 63.8)
        case .btnL:      return CGSize(width: 90, height: 35.2)   // GBA portrait: 20% thinner (was 44)
        case .btnR:      return CGSize(width: 90, height: 35.2)   // NDS portrait keeps its own 70x36
        // The PlayStation's second shoulder pair is the same bar as the first.
        // How four of them fit is a LAYOUT answer and it changed: they are one
        // line of four across, paid for by `ps1PortraitShoulderWidth` (55) and
        // `ps1PortraitShoulderHeightScale`, rather than the stacked pairs an
        // earlier round drew. The pair-to-pair equality below is what both
        // arrangements need, so it stays.
        case .btnL2:     return CGSize(width: 90, height: 35.2)
        case .btnR2:     return CGSize(width: 90, height: 35.2)
        // The pad prints ANALOG between SELECT and START, so it takes that row's
        // shape: a small pill. 52 rather than SELECT's 64, and NOT because the
        // word is shorter -- both are six characters, and at 10pt the label needs
        // about 40. It is narrower because the row now holds three controls where
        // it held two, and every point it takes comes off the lanes either side
        // of that row, which is where the two sticks live. At 64 those lanes drop
        // under a stick's own width on the narrowest phone.
        case .btnMode:   return CGSize(width: 52, height: 44)
        // Smaller than the cross (165) on purpose, and the number is not a taste:
        // in portrait a stick has to fit the lane between the page edge and the
        // SELECT · ANALOG · START row, and on the narrowest phone that lane is
        // about 94pt. 90 clears it on every device the app runs on with a margin
        // each side. A stick is aimed with the tip of a thumb rather than rolled
        // under it, so it can afford to be the smaller control.
        case .stickLeft, .stickRight: return CGSize(width: 90, height: 90)
        // Small on purpose. They are HELD rather than tapped, so they do not
        // need a thumb's whole landing area, and every point they take comes
        // off the fullest page the app draws.
        case .btnL3, .btnR3: return CGSize(width: 40, height: 40)
        // Smaller than A and B, as on the pad. 40 is the stick clicks' size,
        // and the size at which four fit in the lane the PlayStation's right
        // stick takes on the smallest phone (see `ControlLayoutDefaults.n64`).
        // Below 44, so the device floor never shrinks them: they keep 40.
        case .btnCUp, .btnCDown, .btnCLeft, .btnCRight: return CGSize(width: 40, height: 40)
        case .btnStart:  return CGSize(width: 64, height: 44)
        case .btnSelect: return CGSize(width: 64, height: 44)
        case .btnMenu:   return CGSize(width: 44, height: 44)
        case .btnMic:    return CGSize(width: 52, height: 36)
        case .btnClip:   return CGSize(width: 44, height: 44)
        }
    }

    /// Default size in landscape (some buttons change size).
    var defaultLandscapeSize: CGSize {
        switch self {
        case .dpad:      return CGSize(width: 160, height: 160)   // testing
        case .btnA:      return CGSize(width: 66, height: 66)
        case .btnB:      return CGSize(width: 59.4, height: 59.4)
        case .btnL:      return CGSize(width: 110, height: 38)
        case .btnR:      return CGSize(width: 110, height: 38)
        // The PlayStation's second pair is the SAME BAR as the first, here too.
        // Without these two cases they fell through to `defaultSize` and came
        // back 35.2 tall against L1/R1's 38, so the two bars of one pair -- drawn
        // side by side on one line by `ControlLayoutDefaults.ps1` -- rendered at
        // different heights. A pair has to read as one control.
        case .btnL2:     return CGSize(width: 110, height: 38)
        case .btnR2:     return CGSize(width: 110, height: 38)
        // Start/Select/Menu/Clip form the under-the-screen bottom row; 38 tall (like
        // L/R) so the row clears the top-aligned game without overlap (testing).
        case .btnStart:  return CGSize(width: 56, height: 38)
        case .btnSelect: return CGSize(width: 56, height: 38)
        case .btnMenu:   return CGSize(width: 44, height: 38)
        case .btnClip:   return CGSize(width: 44, height: 38)
        // ANALOG joins that same under-the-screen row in landscape, so it takes
        // the row's height rather than its own portrait one. A 44pt button in a
        // 38pt row is the one that looks broken.
        case .btnMode:   return CGSize(width: 52, height: 38)
        default:         return defaultSize
        }
    }

    /// NDS portrait overrides.
    var defaultNDSPortraitSize: CGSize {
        switch self {
        case .dpad:      return CGSize(width: 159.5, height: 159.5)
        case .btnA:      return CGSize(width: 63.8, height: 63.8)
        case .btnB:      return CGSize(width: 63.8, height: 63.8)
        case .btnL:      return CGSize(width: 70, height: 36)
        case .btnR:      return CGSize(width: 70, height: 36)
        case .btnStart:  return CGSize(width: 52, height: 36)
        case .btnSelect: return CGSize(width: 52, height: 36)
        case .btnMenu:   return CGSize(width: 36, height: 36)
        case .btnMic:    return CGSize(width: 52, height: 36)
        case .btnClip:   return CGSize(width: 52, height: 36)
        default:         return defaultSize
        }
    }

    /// NDS landscape overrides.
    var defaultNDSLandscapeSize: CGSize {
        switch self {
        case .dpad:      return CGSize(width: 148.5, height: 148.5)
        case .btnA:      return CGSize(width: 63.8, height: 63.8)
        case .btnB:      return CGSize(width: 63.8, height: 63.8)
        case .btnX:      return CGSize(width: 63.8, height: 63.8)
        case .btnY:      return CGSize(width: 63.8, height: 63.8)
        case .btnL:      return CGSize(width: 40, height: 100)
        case .btnR:      return CGSize(width: 40, height: 100)
        case .btnStart:  return CGSize(width: 52, height: 36)
        case .btnSelect: return CGSize(width: 52, height: 36)
        case .btnMenu:   return CGSize(width: 36, height: 36)
        case .btnMic:    return CGSize(width: 52, height: 36)
        case .btnClip:   return CGSize(width: 36, height: 36)   // mirrors Menu (testing)
        // Landscape shoulders are vertical bars on the DS; the PlayStation's
        // second pair matches its first. (The DS never draws these two; the
        // entry exists so the pair can never answer differently from L/R.)
        case .btnL2:     return CGSize(width: 40, height: 100)
        case .btnR2:     return CGSize(width: 40, height: 100)
        case .btnMode:   return CGSize(width: 44, height: 36)
        case .stickLeft, .stickRight: return CGSize(width: 90, height: 90)
        case .btnL3, .btnR3: return CGSize(width: 40, height: 40)
        case .btnCUp, .btnCDown, .btnCLeft, .btnCRight: return CGSize(width: 40, height: 40)
        }
    }
}

/// Position, visibility, and per-component size/opacity for a single button in
/// one orientation.
struct ButtonLayout: Codable, Equatable {
    /// Center X as fraction of the layout space width (0.0–1.0). Layout space is
    /// the full view for `OrientationLayout.space == 2`, the legacy controls
    /// container for `space == 1`.
    var centerX: CGFloat
    /// Center Y as fraction of the layout space height (0.0–1.0).
    var centerY: CGFloat
    /// Whether this button is hidden. Menu and Clip are always forced visible
    /// at resolve time (they are action triggers, not game inputs).
    var isHidden: Bool
    /// Per-component visual scale (applied as a transform on top of the
    /// device-scaled base size). nil = fall back to the preset's legacy global
    /// `scale` (presets saved before components carried their own).
    var scale: CGFloat?
    /// Per-component alpha (0.1–1.0). nil = fall back to the preset's legacy
    /// global `opacity` (which used the historical ×2 effective-alpha mapping).
    var opacity: CGFloat?
    /// The control's base size (before `scale`) at the reference device
    /// scale: points divided by `EmulatorLayoutGeometry.deviceScale` of the
    /// view, the unit the engine's own sizes are in, so it scales with the
    /// window the way every built-in control does and never changes shape.
    /// Written ONLY in an iPhone Duo screen's own layout (`DuoScreenLayouts`),
    /// where the base is the size the Duo's page draws the control at, which
    /// is not always the engine's (his notes widen L and R, grow the faces...),
    /// and where a layout carried over from before 1.3.6 keeps each control's
    /// exact drawn size. nil everywhere else, and then the engine's size
    /// applies as it always did. Absent from the JSON when nil, so a layout
    /// saved before it decodes and encodes unchanged.
    var baseWidth: CGFloat?
    var baseHeight: CGFloat?
    /// The number of quarter turns the player gave a bar (L, R, the second
    /// shoulders, ZL, ZR, the N64's Z...; `ControlElement.canTurn`), his ask of
    /// 2026-12-10. A bar is the same shape turned half way round, so an odd
    /// count swaps its width and height (the shape and the touch box together:
    /// a lying bar stands, a standing one, the 3DS's on its side, lies) and an
    /// even count brings it back. The label is
    /// never turned: it reads the right way up whatever the bar does. nil (and
    /// absent from the JSON) for every control never turned, so a layout saved
    /// before it decodes and encodes unchanged.
    var quarterTurns: Int?

    init(centerX: CGFloat, centerY: CGFloat, isHidden: Bool = false,
         scale: CGFloat? = nil, opacity: CGFloat? = nil,
         baseWidth: CGFloat? = nil, baseHeight: CGFloat? = nil,
         quarterTurns: Int? = nil) {
        self.centerX = centerX
        self.centerY = centerY
        self.isHidden = isHidden
        self.scale = scale
        self.opacity = opacity
        self.baseWidth = baseWidth
        self.baseHeight = baseHeight
        self.quarterTurns = quarterTurns
    }

    /// Stood on end: an odd number of quarter turns.
    var isTurned: Bool { (quarterTurns ?? 0) % 2 != 0 }

    /// The stored base size in points at this device scale, nil when none.
    func baseSize(deviceScale k: CGFloat) -> CGSize? {
        guard let baseWidth, let baseHeight, baseWidth > 0, baseHeight > 0 else { return nil }
        return CGSize(width: baseWidth * k, height: baseHeight * k)
    }
}

/// Identifies a game screen as a movable/resizable layout component.
/// GBA + GB/GBC have one (`main`); NDS and 3DS have two (`top`, `bottom` — in landscape
/// they render left/right but keep their physical identity).
enum ScreenComponent: String, Codable, CaseIterable {
    case main, top, bottom

    /// The screen set for a system — single source of truth, like
    /// `ControlElement.elements(for:)`. The 3DS is one composed picture in its
    /// core but two screens to the player, so a layout moves and sizes each
    /// on its own, as on the DS (his report 2026-10-27: one block before).
    static func components(for system: PresetSystem) -> [ScreenComponent] {
        system == .nds || system == .n3ds ? [.top, .bottom] : [.main]
    }
}

/// Position, size, and opacity for one game screen in one orientation.
/// Screens can never be hidden (a game must stay visible); buttons are the
/// only hideable components. Coordinates are normalized to the FULL view
/// (screens only exist in `space == 2` layouts). `scale` multiplies the
/// system's default screen size for this device + orientation, preserving the
/// display aspect.
struct ScreenLayout: Codable, Equatable {
    var centerX: CGFloat
    var centerY: CGFloat
    var scale: CGFloat
    var opacity: CGFloat

    init(centerX: CGFloat, centerY: CGFloat, scale: CGFloat = 1.0,
         opacity: CGFloat = 1.0) {
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
        self.opacity = opacity
    }
}

/// One complete layout for one orientation.
struct OrientationLayout: Codable, Equatable {
    /// Coordinate space of the normalized positions in this layout.
    /// 1 = legacy (buttons normalized to the controls container below the
    /// screen; no screens stored) — every preset saved before screens became
    /// components. 2 = full-view space (buttons AND screens normalized to the
    /// whole view). `PresetLayoutResolver` converts 1 → 2 at resolve time.
    static let legacySpace = 1
    static let fullViewSpace = 2

    var space: Int
    /// Button positions keyed by ControlElement.rawValue.
    var buttons: [String: ButtonLayout]
    /// Screen positions keyed by ScreenComponent.rawValue (space == 2 only).
    var screens: [String: ScreenLayout]

    /// Nothing stored: every component on the built-in default.
    var isEmpty: Bool { buttons.isEmpty && screens.isEmpty }

    init(buttons: [String: ButtonLayout] = [:],
         screens: [String: ScreenLayout] = [:],
         space: Int = OrientationLayout.fullViewSpace) {
        self.buttons = buttons
        self.screens = screens
        self.space = space
    }

    private enum CodingKeys: String, CodingKey { case space, buttons, screens }

    /// Custom decode so layouts saved before `space`/`screens` existed still
    /// load: a missing `space` marks the layout as legacy (controls-container
    /// coordinates), instead of failing the decode and silently wiping the
    /// preset. The old `ndsTopScreenSize`/`ndsBottomScreenSize` keys are
    /// deliberately ignored — that S/M/L split feature was removed when screens
    /// became freely movable components. Encoding stays synthesized.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        space = try c.decodeIfPresent(Int.self, forKey: .space) ?? OrientationLayout.legacySpace
        buttons = try c.decodeIfPresent([String: ButtonLayout].self, forKey: .buttons) ?? [:]
        screens = try c.decodeIfPresent([String: ScreenLayout].self, forKey: .screens) ?? [:]
    }
}

/// The iPhone Duo's own layouts for ONE of its two screens, one per
/// orientation (1.3.6, his decision of 2026-12-05).
///
/// The Duo's outer screen (466 x 678) is a phone and its inner screen (669 x
/// 951) is laid out like an iPad, yet both are "upright" or "on its side". A
/// layout stored once per orientation, placed on one of them, came back
/// stretched onto the other when the phone opened or closed: controls over the
/// picture, the DS and 3DS screens over each other (the 12-05 audit). So on the
/// Duo each screen keeps its own layouts, and every other iPhone and iPad keeps
/// using the layout's own `portrait` / `landscape`, untouched.
///
/// nil = this screen has no layout of its own in that orientation yet, and
/// reads the shared one (`DuoScreenLayouts`).
struct DuoLayoutPair: Codable, Equatable {
    var portrait: OrientationLayout?
    var landscape: OrientationLayout?

    init(portrait: OrientationLayout? = nil, landscape: OrientationLayout? = nil) {
        self.portrait = portrait
        self.landscape = landscape
    }

    subscript(isLandscape: Bool) -> OrientationLayout? {
        get { isLandscape ? landscape : portrait }
        set { if isLandscape { landscape = newValue } else { portrait = newValue } }
    }

    var isPristine: Bool { (portrait?.isEmpty ?? true) && (landscape?.isEmpty ?? true) }
}

/// The iPhone Duo's own layouts, per screen, carried by a touch preset and by
/// a controller layout alike. Empty on every other device, and on a Duo screen
/// never edited.
///
/// A DUO SCREEN NEVER EDITED. A layout saved before 1.3.6 has only the shared
/// pair. A Duo screen with no layout of its own in an orientation keeps reading
/// the shared one there, so a player who built a layout on the Duo before this
/// change finds it as they left it. The editor gives the screen its own copy
/// the first time it opens there, and every edit on a Duo screen goes to that
/// copy: the shared pair is never written from a Duo screen, so an edit on one
/// Duo screen cannot move the other, nor the iPhone or iPad the same layout
/// may come from.
struct DuoScreenLayouts: Codable, Equatable {
    var outer: DuoLayoutPair?
    var inner: DuoLayoutPair?

    init(outer: DuoLayoutPair? = nil, inner: DuoLayoutPair? = nil) {
        self.outer = outer
        self.inner = inner
    }

    /// This screen's own layout in this orientation, nil when it has none.
    func layout(screen: DuoScreen, isLandscape: Bool) -> OrientationLayout? {
        (screen == .outer ? outer : inner)?[isLandscape]
    }

    mutating func setLayout(_ layout: OrientationLayout, screen: DuoScreen, isLandscape: Bool) {
        var pair = (screen == .outer ? outer : inner) ?? DuoLayoutPair()
        pair[isLandscape] = layout
        if screen == .outer { outer = pair } else { inner = pair }
    }

    var isPristine: Bool { (outer?.isPristine ?? true) && (inner?.isPristine ?? true) }
}

/// Which system a preset applies to (one system per preset).
/// Screens + Menu layout used ONLY while a physical controller is connected.
///
/// Deliberately a separate object from `ControlPreset`, not a flag on one: a
/// touch preset places the screens to leave room for the on-screen buttons,
/// whereas with a controller the screens want the whole display. One object
/// serving both goals would always be a compromise for at least one of them.
///
/// Nothing here can be hidden, and no code enforces that because nothing has
/// to: `ScreenLayout` screens are never hideable (a game must stay visible),
/// and `ButtonLayout.isHidden` is already ignored for Menu at resolve time.
/// The editor simply offers no hide affordance.
///
/// An empty layout means "never customised", which resolves to exactly the
/// geometry the app renders today. That is what makes the feature zero-
/// regression for anyone who never opens it.
struct ControllerLayout: Codable, Equatable {
    var portrait: OrientationLayout
    var landscape: OrientationLayout
    /// The iPhone Duo's own pair per screen (`DuoScreenLayouts`); empty
    /// everywhere else.
    var duo: DuoScreenLayouts

    init(portrait: OrientationLayout = OrientationLayout(),
         landscape: OrientationLayout = OrientationLayout(),
         duo: DuoScreenLayouts = DuoScreenLayouts()) {
        self.portrait = portrait
        self.landscape = landscape
        self.duo = duo
    }

    private enum CodingKeys: String, CodingKey { case portrait, landscape, duo }

    /// A layout saved before 1.3.6 has no `duo` key: it decodes with none,
    /// instead of failing and silently dropping the player's layout.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        portrait = try c.decode(OrientationLayout.self, forKey: .portrait)
        landscape = try c.decode(OrientationLayout.self, forKey: .landscape)
        duo = try c.decodeIfPresent(DuoScreenLayouts.self, forKey: .duo) ?? DuoScreenLayouts()
    }

    /// `duo` is written only when a Duo screen has a layout of its own, so a
    /// layout saved on any other device is stored exactly as before 1.3.6.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(portrait, forKey: .portrait)
        try c.encode(landscape, forKey: .landscape)
        if duo != DuoScreenLayouts() { try c.encode(duo, forKey: .duo) }
    }

    /// True when the user has not moved anything yet, in either orientation,
    /// on any screen.
    var isPristine: Bool {
        portrait.screens.isEmpty && portrait.buttons.isEmpty
            && landscape.screens.isEmpty && landscape.buttons.isEmpty
            && duo.isPristine
    }

    func layout(isLandscape: Bool) -> OrientationLayout { isLandscape ? landscape : portrait }

    /// The layout a Duo screen reads ON THE DUO'S CONTROLLER PAGE, or nil when
    /// it reads the shared one as before 1.3.6. Same rule as
    /// `ControlPreset.duoLayout`: its own, else empty when the shared one is
    /// empty, else nil (the editor makes this screen's copy on opening there,
    /// `PresetLayoutResolver.duoOwnControllerLayout`).
    func duoLayout(isLandscape: Bool, screen: DuoScreen) -> OrientationLayout? {
        if let own = duo.layout(screen: screen, isLandscape: isLandscape) { return own }
        let shared = layout(isLandscape: isLandscape)
        return shared.isEmpty ? OrientationLayout() : nil
    }

    mutating func setLayout(_ layout: OrientationLayout, isLandscape: Bool) {
        if isLandscape { landscape = layout } else { portrait = layout }
    }

    /// The only components this layout ever carries.
    static func components(for system: PresetSystem) -> [ScreenComponent] {
        ScreenComponent.components(for: system)
    }
    static let element: ControlElement = .btnMenu
}

enum PresetSystem: String, Codable, Equatable, CaseIterable {
    case gba   // Game Boy Advance
    case gbc   // Game Boy + Game Boy Color (one shared layout family)
    case nds   // Nintendo DS
    case snes  // Super Nintendo
    case nes   // NES
    case ps1   // PlayStation
    case n64   // Nintendo 64
    case md    // Mega Drive / Genesis
    case sms   // Master System
    case gg    // Game Gear
    case psp   // PSP
    case n3ds  // Nintendo 3DS

    /// The page whose geometry this console's layout is built on.
    ///
    /// The Nintendo 64 has no page of its own: it is laid out on the
    /// PlayStation's, which is the only other page with a stick, and both
    /// pictures are 4:3. `ControlLayoutDefaults.n64` takes that page and keeps
    /// the controls this console has. The geometry engine asks this question
    /// wherever it would otherwise have to answer the Nintendo 64 as a sixth
    /// special case beside the PlayStation, so the two can never drift apart
    /// by one of them being missed. Every other console is its own page.
    ///
    /// The Mega Drive's PICTURE is framed as the Super Nintendo's (both 4:3,
    /// both a single panel with a gutter each side), so it answers as that
    /// console for the screen frame; its buttons are its own
    /// (`ControlLayoutDefaults.md`).
    ///
    /// The Master System is laid out on the NES's page and the Game Gear on the
    /// Game Boy's (decided 2026-10-09): the same pad (a cross, two
    /// buttons, one small one) and, for the Game Gear, the same 10:9 handheld
    /// screen. Their pictures are their own shapes (`displayAspect`); only the
    /// page's geometry is shared.
    ///
    /// The PSP is laid out on the PlayStation's (2026-10-09): the same symbols
    /// in the same diamond, the same cross, SELECT and START, one stick of the
    /// two. Its picture is its own, nearly 16:9 (`displayAspect`): on its side
    /// it takes the PlayStation's WIDTH, so the gutters and every control in
    /// them are where they are on that console, and it is only shorter.
    ///
    /// The 3DS is laid out on the PlayStation's (phase 1, 2026-10-19): the
    /// only page with a cross AND a stick (the circle pad) AND a second
    /// shoulder pair (ZL, ZR). Its picture is its own, the two screens stacked,
    /// 400:480 (`displayAspect`), so on its side it is much narrower than the
    /// PlayStation's and the gutters wider. Its own page, with both screens
    /// side by side and the C-stick, replaces this.
    var layoutPage: PresetSystem {
        switch self {
        case .n64, .psp, .n3ds: return .ps1
        case .md:  return .snes
        case .sms: return .nes
        case .gg:  return .gbc
        default:   return self
        }
    }
}

/// Per-system applicability flags for a preset (one system per preset in the UI,
/// but stored as flags so old data keeps decoding). Acts as the Codable bridge to
/// the single `PresetSystem` the rest of the app uses.
struct SystemApplicability: Codable, Equatable {
    var gba: Bool
    var gbc: Bool
    var nds: Bool
    var snes: Bool
    var nes: Bool
    var ps1: Bool
    var n64: Bool
    var md: Bool
    var sms: Bool
    var gg: Bool
    var psp: Bool
    var n3ds: Bool

    init(gba: Bool = false, gbc: Bool = false, nds: Bool = false,
         snes: Bool = false, nes: Bool = false, ps1: Bool = false, n64: Bool = false,
         md: Bool = false, sms: Bool = false, gg: Bool = false, psp: Bool = false,
         n3ds: Bool = false) {
        self.gba = gba
        self.gbc = gbc
        self.nds = nds
        self.snes = snes
        self.nes = nes
        self.ps1 = ps1
        self.n64 = n64
        self.md = md
        self.sms = sms
        self.gg = gg
        self.psp = psp
        self.n3ds = n3ds
    }

    init(system: PresetSystem) {
        self.gba = (system == .gba)
        self.gbc = (system == .gbc)
        self.nds = (system == .nds)
        self.snes = (system == .snes)
        self.nes = (system == .nes)
        self.ps1 = (system == .ps1)
        self.n64 = (system == .n64)
        self.md = (system == .md)
        self.sms = (system == .sms)
        self.gg = (system == .gg)
        self.psp = (system == .psp)
        self.n3ds = (system == .n3ds)
    }

    /// Resolution order is N3DS, PSP, GG, SMS, MD, N64, PS1, NES, SNES, NDS, then
    /// GBC, then GBA (the default). A preset saved before a flag existed simply
    /// does not carry it, so it keeps resolving exactly where it did before.
    var system: PresetSystem {
        if n3ds { return .n3ds }
        if psp { return .psp }
        if gg { return .gg }
        if sms { return .sms }
        if md { return .md }
        if n64 { return .n64 }
        if ps1 { return .ps1 }
        if nes { return .nes }
        if snes { return .snes }
        if nds { return .nds }
        if gbc { return .gbc }
        return .gba
    }

    private enum CodingKeys: String, CodingKey { case gba, gbc, nds, snes, nes, ps1, n64, md, sms, gg, psp, n3ds }

    /// Decode each flag independently so a preset stored before `gbc`, `snes` or
    /// `nes` existed still loads instead of failing the whole array decode, which
    /// would silently wipe every saved preset. Encoding stays synthesized.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        gba = try c.decodeIfPresent(Bool.self, forKey: .gba) ?? false
        gbc = try c.decodeIfPresent(Bool.self, forKey: .gbc) ?? false
        nds = try c.decodeIfPresent(Bool.self, forKey: .nds) ?? false
        snes = try c.decodeIfPresent(Bool.self, forKey: .snes) ?? false
        nes = try c.decodeIfPresent(Bool.self, forKey: .nes) ?? false
        ps1 = try c.decodeIfPresent(Bool.self, forKey: .ps1) ?? false
        n64 = try c.decodeIfPresent(Bool.self, forKey: .n64) ?? false
        md = try c.decodeIfPresent(Bool.self, forKey: .md) ?? false
        sms = try c.decodeIfPresent(Bool.self, forKey: .sms) ?? false
        gg = try c.decodeIfPresent(Bool.self, forKey: .gg) ?? false
        psp = try c.decodeIfPresent(Bool.self, forKey: .psp) ?? false
        n3ds = try c.decodeIfPresent(Bool.self, forKey: .n3ds) ?? false
    }
}

/// A complete control layout preset.
struct ControlPreset: Identifiable, Codable {
    let id: UUID
    var name: String
    var systems: SystemApplicability
    var portrait: OrientationLayout
    var landscape: OrientationLayout
    /// Button opacity (0.05–0.6). Per-preset, not global.
    var opacity: CGFloat
    /// Button scale (0.7–1.3). Per-preset, not global.
    var scale: CGFloat
    /// Directional control type. Per-preset, not global: the Settings toggle
    /// drives only the built-in default layout, while each preset carries its
    /// own choice (false = cross D-pad, true = joystick).
    var useJoystick: Bool
    /// The iPhone Duo's own pair per screen (`DuoScreenLayouts`); empty
    /// everywhere else.
    var duo: DuoScreenLayouts

    init(id: UUID = UUID(), name: String, systems: SystemApplicability,
         portrait: OrientationLayout = OrientationLayout(),
         landscape: OrientationLayout = OrientationLayout(),
         opacity: CGFloat = 0.25,
         scale: CGFloat = 1.0,
         useJoystick: Bool = false,
         duo: DuoScreenLayouts = DuoScreenLayouts()) {
        self.id = id
        self.name = name
        self.systems = systems
        self.portrait = portrait
        self.landscape = landscape
        self.opacity = opacity
        self.scale = scale
        self.useJoystick = useJoystick
        self.duo = duo
    }

    /// The layout a Duo screen reads ON THE DUO'S OWN PAGE, or nil when it
    /// reads the shared one as before 1.3.6.
    ///
    /// Its own when it has one. Otherwise an empty layout when the shared one
    /// is empty too (nothing of the player's to keep: every component on the
    /// Duo page, which is what the game draws there with no layout at all).
    /// nil only for a shared layout with something in it and no copy of this
    /// screen's yet: `PresetLayoutResolver.resolve` then draws it exactly as it
    /// always did, and the editor makes this screen's copy on opening there
    /// (`PresetLayoutResolver.duoOwnLayout(convertingSharedOf:…)`).
    func duoLayout(isLandscape: Bool, screen: DuoScreen) -> OrientationLayout? {
        if let own = duo.layout(screen: screen, isLandscape: isLandscape) { return own }
        let shared = isLandscape ? landscape : portrait
        return shared.isEmpty ? OrientationLayout() : nil
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, systems, portrait, landscape, opacity, scale, useJoystick, duo
    }

    /// Custom decode so presets saved before these fields existed still load
    /// (a missing key falls back to the default instead of failing the whole
    /// decode, which would otherwise silently drop the preset). Encoding stays
    /// synthesized.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        systems = try c.decode(SystemApplicability.self, forKey: .systems)
        portrait = try c.decode(OrientationLayout.self, forKey: .portrait)
        landscape = try c.decode(OrientationLayout.self, forKey: .landscape)
        opacity = try c.decodeIfPresent(CGFloat.self, forKey: .opacity) ?? 0.25
        scale = try c.decodeIfPresent(CGFloat.self, forKey: .scale) ?? 1.0
        useJoystick = try c.decodeIfPresent(Bool.self, forKey: .useJoystick) ?? false
        duo = try c.decodeIfPresent(DuoScreenLayouts.self, forKey: .duo) ?? DuoScreenLayouts()
    }

    /// `duo` is written only when a Duo screen has a layout of its own, so a
    /// preset saved on any other device is stored exactly as before 1.3.6.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(systems, forKey: .systems)
        try c.encode(portrait, forKey: .portrait)
        try c.encode(landscape, forKey: .landscape)
        try c.encode(opacity, forKey: .opacity)
        try c.encode(scale, forKey: .scale)
        try c.encode(useJoystick, forKey: .useJoystick)
        if duo != DuoScreenLayouts() { try c.encode(duo, forKey: .duo) }
    }
}
