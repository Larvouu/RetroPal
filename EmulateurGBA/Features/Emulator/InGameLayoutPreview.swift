//
//  InGameLayoutPreview.swift
//  EmulateurGBA
//
//  DEBUG-only visual preview of the in-game screen + on-screen controls,
//  for verifying component positions across device sizes WITHOUT running a game.
//
//  Two ways to view it:
//   1. PhonePreviewGallery — an on-device screen (Settings ▸ Debug iPhone, one
//      row per console) that renders the console on three iPhones, both
//      orientations, in the look picked in its top bar, scaled to fit. This
//      works on a real device, where the melonDS core links fine, so it needs
//      no simulator. The iPad rows (TabletPreviewGallery) share the bar.
//   2. The #Preview blocks below — Xcode canvas. These build for the simulator,
//      which currently can't link the device-only melonDS static lib, so they
//      only render once the core ships a simulator slice. The on-device gallery
//      is the supported path until then.
//
//  Everything drives the REAL TouchControlsView / NDSTouchControlsView and the
//  REAL EmulatorLayoutGeometry, so positions match the game exactly. The "screen"
//  is just a magenta placeholder — emulation never runs here.
//

#if DEBUG
import UIKit
import SwiftUI

/// The console being previewed. Carries the two things that actually differ per
/// system: the rendered-screen aspect ratio (so the magenta placeholder matches
/// the real Metal frame) and whether it's the dual-screen NDS (which drives the
/// NDSTouchControlsView + side-by-side landscape path). GB/GBC share the GBA
/// touch layout exactly — there is no per-console button gating in the app — so
/// they differ from GBA only in screen aspect (160×144 vs 240×160).
enum PreviewSystem: String {
    case gba, gbc, nds, snes, nes, ps1, n64, md, sms, gg, psp, n3ds   // gbc = GB + GBC (identical controls + screen)

    var isNDS: Bool { self == .nds }

    /// The control/layout family this maps to (GB and GBC are one family).
    var layoutSystem: PresetSystem {
        switch self {
        case .gba: return .gba
        case .gbc: return .gbc
        case .nds: return .nds
        case .snes: return .snes
        case .nes: return .nes
        case .ps1: return .ps1
        case .n64: return .n64
        case .md: return .md
        case .sms: return .sms
        case .gg: return .gg
        case .psp: return .psp
        case .n3ds: return .n3ds
        }
    }

    /// Rendered game aspect (width / height), matching EmulatorSession.
    var gameAspect: CGFloat {
        switch self {
        case .gba: return 240.0 / 160.0
        case .gbc: return 160.0 / 144.0
        case .nds: return 256.0 / 384.0   // both screens stacked
        // Straight from the layout engine's own table, so this gallery cannot
        // show a shape the game does not draw.
        case .snes, .nes, .ps1, .n64, .md, .sms, .gg, .psp, .n3ds:
            return PresetLayoutResolver.displayAspect(layoutSystem)
        }
    }

    /// The Debug iPhone rows, in the order of the Debug iPad ones.
    static let galleryOrder: [PreviewSystem] = [.gbc, .gba, .nds, .snes, .nes, .ps1, .n64, .md, .sms, .gg, .psp, .n3ds]

    var consoleName: String {
        switch self {
        case .gba: return "Game Boy Advance"
        case .gbc: return "Game Boy and Game Boy Color"
        case .nds: return "Nintendo DS"
        case .snes: return "Super Nintendo"
        case .nes: return "NES"
        case .ps1: return "PlayStation"
        case .n64: return "Nintendo 64"
        case .md: return "Mega Drive"
        case .sms: return "Master System"
        case .gg: return "Game Gear"
        case .psp: return "PSP"
        case .n3ds: return "Nintendo 3DS"
        }
    }

    var screenLabel: String {
        switch self {
        case .gba: return "GBA screen"
        case .gbc: return "GB/GBC screen"
        case .nds: return "NDS screen(s)"
        case .snes: return "SNES screen"
        case .nes: return "NES screen"
        case .ps1: return "PlayStation screen"
        case .n64: return "Nintendo 64 screen"
        case .md: return "Mega Drive screen"
        case .sms: return "Master System screen"
        case .gg: return "Game Gear screen"
        case .psp: return "PSP screen"
        case .n3ds: return "3DS screens"
        }
    }
}

/// What the in-game galleries show, picked in their top bar: the three
/// built-in skins, and a controller connected (in Nostalgia, the default skin,
/// which a pad keeps: it hides the controls, not the dress).
enum PreviewLook: String, CaseIterable, Identifiable {
    case nostalgia, retroPal, invisible, controller

    var id: String { rawValue }
    /// Shared by the iPhone and iPad galleries, so the look survives moving
    /// from one console's page to the next.
    static let storageKey = "debugPreviewLook"

    var title: String {
        switch self {
        case .nostalgia: return "Nostalgia"
        case .retroPal: return "Retro Pal"
        case .invisible: return "Invisible"
        case .controller: return "Controller"
        }
    }
}

/// The galleries' top bar: the look every tile of the page is drawn in.
struct PreviewLookBar: View {
    @Binding var look: PreviewLook

    var body: some View {
        Picker("Look", selection: $look) {
            ForEach(PreviewLook.allCases) { look in
                Text(look.title).tag(look)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// Lays out a magenta screen placeholder + the real touch controls for one
/// system/orientation, exactly the way EmulatorViewController does, using the
/// no-preset default layout and the given safe-area insets.
final class InGameLayoutPreviewView: UIView {
    private let system: PreviewSystem
    private let look: PreviewLook
    private var controllerConnected: Bool { look == .controller }
    /// The look as the game resolves it for this console
    /// (`EmulatorViewController.dressVariant`): the PSP's two looks are its
    /// own palettes, not the PlayStation's.
    private var previewVariant: DressVariant {
        let variant: DressVariant = look == .retroPal ? .retroPal : .nostalgia
        switch system.layoutSystem {
        case .psp: return ConsoleSkinView.pspVariant(variant)
        case .n3ds: return ConsoleSkinView.ctrVariant(variant)
        default: return variant
        }
    }
    private let isNDS: Bool
    /// The store screenshot page (Settings ▸ Debug iPad, 2026-10-31): the
    /// page fills the real window, so its orientation and insets are the
    /// window's, read at every layout the way the game reads its own view's.
    /// The galleries pass both instead.
    private let followsWindow: Bool
    private let fixedLandscape: Bool
    private let fixedInsets: UIEdgeInsets
    private var isLandscape: Bool { followsWindow ? bounds.width > bounds.height : fixedLandscape }
    private var insets: UIEdgeInsets { followsWindow ? safeAreaInsets : fixedInsets }
    private let consoleSkin = ConsoleSkinView()
    private let screen = UIView()
    private let screen2 = UIView()   // NDS-landscape right (touch) screen
    private let screenLabel = UILabel()
    private let controls: TouchControlsView
    private let hitboxOverlay = HitboxOverlayView()   // debug: button hitboxes over the dress
    /// The screenshot page on the iPhone Duo: a reference layout CLIP shows and
    /// hides (`DuoReferenceOverlayView`), on top of everything. Off by default.
    private let referenceOverlay = DuoReferenceOverlayView()
    private var showsReference = false
    private var lastReferenceToggle = Date.distantPast
    /// The DS with its lid closed from the pause menu: the game's own message
    /// view, on the screen that shows the DS's top picture (Debug ▸ DS lid).
    private let lidMessage: NDSLidMessageView?
    /// The iPhone Duo window this tile stands for (`DuoPreviewGallery`), so it
    /// draws what the game draws there: the iPhone page on the outer screen,
    /// the iPad page on the inner one, with the Duo's own adjustments. nil in
    /// every iPhone and iPad gallery, which therefore draw as before.
    private let duo: DuoContext?
    /// The store screenshot page (`followsWindow`) reads the iPhone Duo from its
    /// own window, as the game does (`EmulatorViewController.duoReader`): the
    /// screen it is on, the hinge, the fold (2026-11-27, his ask: the page is
    /// how he takes the Duo's store screenshots, so it must draw what the game
    /// draws there). Its context is nil on every iPhone and iPad, which
    /// therefore lay out exactly as before. The galleries pass `duo` instead.
    private let duoReader = DuoWindowReader()
    /// The Duo context this page lays out for: the gallery's fixed one, or the
    /// window's on the screenshot page.
    private var activeDuo: DuoContext? { followsWindow ? duoReader.context : duo }

    init(system: PreviewSystem, isLandscape: Bool, safeInsets: UIEdgeInsets,
         look: PreviewLook = .nostalgia, showsLidMessage: Bool = false,
         screenshot: Bool = false, duo: DuoContext? = nil) {
        self.duo = duo
        self.lidMessage = (showsLidMessage && system.isNDS) ? NDSLidMessageView() : nil
        self.system = system
        self.look = look
        self.isNDS = system.isNDS
        self.followsWindow = screenshot
        self.fixedLandscape = isLandscape
        self.fixedInsets = safeInsets
        // The same choice EmulatorViewController makes, from the same factory: the
        // X and Y views exist only on the subclasses that have those buttons.
        self.controls = TouchControlsView.make(for: system.layoutSystem)
        super.init(frame: .zero)
        // A change of Duo screen, pose or fold lays the page out again (the
        // reader announces it on the next main-queue turn, outside a layout pass).
        duoReader.onChange = { [weak self] _ in self?.setNeedsLayout() }

        backgroundColor = .black

        // Console dress behind everything (cosmetic). Configured in layoutSubviews.
        addSubview(consoleSkin)

        // The screen is a placeholder only — magenta so it's obvious which band
        // is the screen vs the controls area. Emulation never runs here.
        // OPAQUE, as the game's picture is (`metalView`, above the dress): a
        // translucent one let the dress's frame show through it, which read as
        // the picture overflowing its frame where the game simply covers it
        // (device check 2026-10-11, SNES / Mega Drive / GBA with a pad).
        screen.backgroundColor = UIColor(red: 0.30, green: 0.05, blue: 0.30, alpha: 1)
        screen.layer.borderColor = UIColor.magenta.withAlphaComponent(0.7).cgColor
        screen.layer.borderWidth = 1
        addSubview(screen)

        // NDS landscape renders two screens side by side; this is the right (touch)
        // one. The gutters around the pair stay black, so the L/R bars must sit there.
        screen2.backgroundColor = screen.backgroundColor
        screen2.layer.borderColor = screen.layer.borderColor
        screen2.layer.borderWidth = 1
        screen2.isHidden = true
        addSubview(screen2)

        screenLabel.text = system.screenLabel
        screenLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        screenLabel.font = .systemFont(ofSize: 13, weight: .medium)
        screenLabel.textAlignment = .center
        screenLabel.translatesAutoresizingMaskIntoConstraints = false
        screen.addSubview(screenLabel)
        NSLayoutConstraint.activate([
            screenLabel.centerXAnchor.constraint(equalTo: screen.centerXAnchor),
            screenLabel.centerYAnchor.constraint(equalTo: screen.centerYAnchor),
        ])

        // The controls layer is framed manually here, exactly like the game.
        controls.translatesAutoresizingMaskIntoConstraints = true
        // A pad hides every control but MENU, as in the game
        // (`EmulatorViewController.updateControlsVisibility`).
        controls.controllerModeActive = controllerConnected
        addSubview(controls)

        // Debug overlay: outline each button's hitbox on top, so the dress (diagonal pills,
        // wells, labels) can be checked against the real touch rectangles.
        addSubview(hitboxOverlay)
        if let lidMessage { addSubview(lidMessage) }
        referenceOverlay.isHidden = true
        addSubview(referenceOverlay)

        // The screenshot page: the screen is plain black, as a game is before
        // its first frame, with nothing of the debug look on it (no tint, no
        // outline, no label, no hitboxes), so a picture can be laid over it.
        if screenshot {
            for v in [screen, screen2] {
                v.backgroundColor = .black
                v.layer.borderWidth = 0
            }
            screenLabel.isHidden = true
            hitboxOverlay.alpha = 0
            // CLIP's seat (fast forward since 1.3.6), on the iPhone Duo only,
            // shows or hides the reference layout. Anywhere else it does
            // nothing here, as before. One toggle per press; repeats within
            // 0.4 s of it are ignored.
            controls.onFastForwardTap = { [weak self] in
                guard let self, self.activeDuo != nil else { return }
                let now = Date()
                guard now.timeIntervalSince(self.lastReferenceToggle) > 0.4 else {
                    self.lastReferenceToggle = now
                    return
                }
                self.lastReferenceToggle = now
                self.showsReference.toggle()
                self.setNeedsLayout()
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// MENU on the screenshot page: the way out, since nothing plays.
    var onMenuTap: (() -> Void)? {
        get { controls.onMenuTap }
        set { controls.onMenuTap = newValue }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        if followsWindow { setNeedsLayout() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }

        // The screenshot page re-reads its window first: opening or closing the
        // Duo moves it to the other screen and resizes it.
        if followsWindow { duoReader.attach(to: self) }

        // The reference layout (CLIP on the Duo), for this window, on top.
        referenceOverlay.frame = bounds
        if followsWindow, showsReference, let duo = activeDuo {
            referenceOverlay.load(system: system, screen: duo.screen, landscape: size.width > size.height)
            referenceOverlay.isHidden = false
            bringSubviewToFront(referenceOverlay)
        } else {
            referenceOverlay.isHidden = true
        }

        // The iPhone Duo, for a console his notes adjust (`DuoAdjust`): the base
        // page with those moves, drawn as the game draws it. Every other console,
        // and every iPhone and iPad, takes the base path below.
        consoleSkin.duoDress = nil
        if let duo = activeDuo, !controllerConnected,
           let page = DuoAdjust.page(system: system.layoutSystem, screen: duo.screen,
                                     windowSize: size, insets: insets) {
            layoutDuoPage(page, size: size)
            return
        }
        // The iPhone Duo with a controller: its own controller page, through the
        // resolver the game and the controller layout editor use (2026-12-05).
        if let duo = activeDuo, controllerConnected {
            let scene = PresetLayoutResolver.resolveController(
                layout: ControllerLayout(), system: system.layoutSystem, isLandscape: isLandscape,
                viewSize: size, safeInsets: insets, duo: duo.screen)
            var screens: [ScreenComponent: CGRect] = [:]
            for (key, value) in scene.screens { screens[key] = value.frame }
            var buttons: [ControlElement: CGRect] = [:]
            for (key, value) in scene.buttons {
                let w = value.baseSize.width * value.scale, h = value.baseSize.height * value.scale
                buttons[key] = CGRect(x: value.center.x - w / 2, y: value.center.y - h / 2, width: w, height: h)
            }
            layoutDuoPage(DuoPage(screens: screens, controls: buttons, dress: DuoDress()), size: size,
                          menuOpacity: scene.buttons[.btnMenu]?.opacity)
            return
        }

        let k = EmulatorLayoutGeometry.deviceScale(for: size)
        let gameAspect = system.gameAspect
        let metalFrame = EmulatorLayoutGeometry.screenFrame(
            deviceSize: size, safeInsets: insets,
            hasTouchScreen: isNDS, isLandscape: isLandscape,
            gameAspect: gameAspect, system: system.layoutSystem,
            controllerConnected: controllerConnected, deviceScale: k)
        let containerFrame = EmulatorLayoutGeometry.controlsFrame(
            deviceSize: size, screenFrame: metalFrame,
            hasTouchScreen: isNDS, isLandscape: isLandscape, system: system.layoutSystem)

        // Console dress behind the placeholder screen + controls (GB/GBC only).
        consoleSkin.frame = bounds
        consoleSkin.system = system.layoutSystem
        // The look the game itself resolves: the PSP's Nostalgia is its own
        // palette, not the PlayStation's (found 2026-10-11: this preview showed
        // the PlayStation's coloured symbols on the PSP).
        consoleSkin.variant = previewVariant
        consoleSkin.screenFrame = metalFrame
        consoleSkin.deviceScale = k
        consoleSkin.usesJoystick = UserDefaults.standard.bool(forKey: "useJoystick")
        consoleSkin.isHidden = !ConsoleSkinView.hasSkin(for: system.layoutSystem) || look == .invisible
        consoleSkin.controllerConnected = controllerConnected

        // The DS: the two screens exactly as the game renders them, each fitted
        // in the picture's frame at its own 4:3 (`ndsDefaultScreenRects`, the
        // split the game's renderer and its lid message use). The preview used
        // to derive them from the no-controller page, which with a pad squeezed
        // both screens to slivers (device check 2026-10-11).
        if isNDS {
            let rects = PresetLayoutResolver.ndsDefaultScreenRects(in: metalFrame, isLandscape: isLandscape)
            screen.frame = rects.top
            screen2.frame = rects.bottom
            screen2.isHidden = false
        } else if system == .n3ds {
            // The 3DS's two screens as the game draws them: side by side on its
            // side (`EmulatorMetalView.ctrSideBySide`), the bottom one narrower
            // under the top one upright (`ConsoleSkinView.ctrScreens`).
            let pair = ConsoleSkinView.ctrScreens(in: metalFrame, sideBySide: isLandscape)
            screen.frame = pair[0]
            screen2.frame = pair[1]
            screen2.isHidden = false
        } else {
            screen.frame = metalFrame
            screen2.isHidden = true
        }

        // Hand the NDS dress its two screen sub-frames (for the outlines + speakers + light), and
        // round the placeholder corners to match the skin's rim (Invisible keeps them square,
        // as the game does without the dress).
        // The 3DS wears the DS's dress, on its own two screens.
        if isNDS || system == .n3ds {
            consoleSkin.ndsScreens = [screen.frame, screen2.frame]
            let corner = consoleSkin.isHidden ? 0 : 2 * k
            for v in [screen, screen2] { v.layer.cornerRadius = corner; v.layer.masksToBounds = true }
        } else {
            consoleSkin.ndsScreens = []
            for v in [screen, screen2] { v.layer.cornerRadius = 0 }
        }

        controls.frame = containerFrame
        controls.layoutIfNeeded()
        // With a pad, MENU leaves the grown picture (one-picture consoles), from
        // the picture's frame in the controls' own space, as in the game.
        let controllerScreen: CGRect? = (controllerConnected && !isNDS)
            ? convert(metalFrame, to: controls) : nil
        controls.applyDefaultLayout(isLandscape: isLandscape, system: system.layoutSystem,
                                    deviceScale: k, safeLeftInset: insets.left,
                                    safeRightInset: insets.right,
                                    family: LayoutFamily.of(bounds.size),
                                    controllerScreen: controllerScreen,
                                    deviceSize: bounds.size)
        // Dress the buttons for the systems whose buttons have a dress, matching the skin.
        // NDS shows its body/screen dress before its buttons are dressed (later slice).
        (controls as? PS1TouchControlsView)?.shouldersUnderScreens = false
        (controls as? N64TouchControlsView)?.shouldersUnderScreen = false
        controls.setDressed(look != .invisible && ConsoleSkinView.hasDressedControls(for: system.layoutSystem),
                            isLandscape: isLandscape, system: system.layoutSystem,
                            variant: previewVariant)

        // Feed the dress the resolved button frames (for decoration placement), and with a
        // pad the hidden ones too, which some decorations anchor to.
        controls.layoutIfNeeded()
        consoleSkin.buttonFrames = controls.visibleButtonFrames(in: consoleSkin)
        consoleSkin.allButtonFrames = controls.allButtonFrames(in: consoleSkin)

        // Mirror those frames into the debug overlay (dressed configs only).
        hitboxOverlay.frame = bounds
        hitboxOverlay.isHidden = !ConsoleSkinView.hasSkin(for: system.layoutSystem)
        let bf = controls.visibleButtonFrames(in: hitboxOverlay)
        // The consoles whose four faces are round-hitboxed, which is a question
        // about the PAD and not about the touchscreen: the DS, the Super
        // Nintendo and the PlayStation all set `roundHitbox` on their diamond.
        // Reading `isNDS` drew the Super Nintendo's circles as squares, so this
        // overlay was already describing that console wrongly before the
        // PlayStation arrived to make it matter twice.
        // The Nintendo 64 rounds A, B, Z and its four C buttons instead, and
        // the Mega Drive its six faces.
        let hasDiamond: Set<PreviewSystem> = [.nds, .snes, .ps1, .psp, .n3ds]
        let round: Set<ControlElement> = hasDiamond.contains(system)
            ? [.btnA, .btnB, .btnX, .btnY]
            : system == .n64 ? [.btnA, .btnB, .btnL2, .btnCUp, .btnCDown, .btnCLeft, .btnCRight]
            : system == .md ? Set(ControlElement.mdFaces) : []
        hitboxOverlay.frames = bf.filter { !round.contains($0.key) }.map { $0.value }
        hitboxOverlay.roundFrames = bf.filter { round.contains($0.key) }.map { $0.value }

        // The lid message where the game puts it: the rendered top picture,
        // from the same split the renderer uses (the magenta bands above are
        // the screens' whole bands, the picture sits inside them).
        if let lidMessage {
            let rects = PresetLayoutResolver.ndsDefaultScreenRects(in: metalFrame, isLandscape: isLandscape)
            lidMessage.frame = NDSLidMessageView.topPictureRect(
                primary: rects.top, secondary: rects.bottom,
                swapped: UserDefaults.standard.bool(forKey: "ndsSwapScreens"))
        }
    }

    /// The iPhone Duo's adjusted page (`DuoAdjust`), as `EmulatorViewController`
    /// draws it: the screens and the controls at the page's frames through the
    /// free-layout path, the base page's control looks and dress, the dress's
    /// Duo hints.
    private func layoutDuoPage(_ page: DuoPage, size: CGSize, menuOpacity: CGFloat? = nil) {
        let k = EmulatorLayoutGeometry.deviceScale(for: size)
        let landscape = size.width > size.height
        consoleSkin.frame = bounds
        consoleSkin.system = system.layoutSystem
        consoleSkin.variant = previewVariant
        consoleSkin.deviceScale = k
        consoleSkin.usesJoystick = UserDefaults.standard.bool(forKey: "useJoystick")
        consoleSkin.controllerConnected = false
        consoleSkin.isHidden = !ConsoleSkinView.hasSkin(for: system.layoutSystem) || look == .invisible
        consoleSkin.duoDress = page.dress
        lidMessage?.isHidden = true
        if let top = page.screens[.top], let bottom = page.screens[.bottom] {
            screen.frame = top
            screen2.frame = bottom
            screen2.isHidden = false
            consoleSkin.ndsScreens = [top, bottom]
            consoleSkin.screenFrame = top.union(bottom)
        } else {
            screen.frame = page.screens[.main] ?? .zero
            screen2.isHidden = true
            consoleSkin.ndsScreens = []
            consoleSkin.screenFrame = screen.frame
        }
        let corner = (consoleSkin.isHidden || !isNDS) ? 0 : 2 * k
        for v in [screen, screen2] { v.layer.cornerRadius = corner; v.layer.masksToBounds = corner > 0 }
        controls.frame = bounds
        controls.layoutIfNeeded()
        let globals = TouchControlsView.globalOpacityScale()
        let alpha = globals.opacity * 2
        var buttons: [ControlElement: PresetLayoutResolver.ResolvedControl] = [:]
        for (element, frame) in page.controls {
            // With a controller (`menuOpacity`), MENU is drawn at the size and opacity the
            // controller page gives it, as the game draws it there.
            let opacity = menuOpacity.map { element == .btnMenu ? $0 : alpha }
                ?? (element == .btnMenu ? max(0.5, alpha) : alpha)
            buttons[element] = PresetLayoutResolver.ResolvedControl(
                center: CGPoint(x: frame.midX, y: frame.midY), baseSize: frame.size,
                scale: menuOpacity == nil ? globals.scale : 1, opacity: opacity,
                isHidden: false)
        }
        controls.applyResolvedScene(buttons: buttons, useJoystick: UserDefaults.standard.bool(forKey: "useJoystick"))
        controls.applyDuoDressScale(k, shoulderCornerScale: page.dress.shoulderCornerScale)
        (controls as? PS1TouchControlsView)?.shouldersUnderScreens = page.dress.ctrShouldersUnderScreens
        (controls as? N64TouchControlsView)?.shouldersUnderScreen = page.dress.n64ShouldersUnderScreen
        controls.setDressed(look != .invisible && ConsoleSkinView.hasDressedControls(for: system.layoutSystem),
                            isLandscape: landscape, system: system.layoutSystem, variant: previewVariant)
        controls.layoutIfNeeded()
        consoleSkin.buttonFrames = controls.visibleButtonFrames(in: consoleSkin)
        consoleSkin.allButtonFrames = controls.allButtonFrames(in: consoleSkin)
        hitboxOverlay.frame = bounds
        hitboxOverlay.isHidden = true
    }

}

/// DEBUG: draws each button's hitbox as a thin outline, for checking the dress alignment.
private final class HitboxOverlayView: UIView {
    var frames: [CGRect] = [] { didSet { setNeedsDisplay() } }
    var roundFrames: [CGRect] = [] { didSet { setNeedsDisplay() } }   // drawn as inscribed circles

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setStrokeColor(UIColor.systemGreen.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1)
        ctx.setLineDash(phase: 0, lengths: [3, 2])
        for f in frames { ctx.stroke(f.insetBy(dx: 0.5, dy: 0.5)) }
        for f in roundFrames {   // inscribed circle = the actual round hit area
            let r = min(f.width, f.height) / 2
            ctx.strokeEllipse(in: CGRect(x: f.midX - r, y: f.midY - r, width: 2 * r, height: 2 * r))
        }
    }
}

struct InGameLayoutPreviewRepresentable: UIViewRepresentable {
    let system: PreviewSystem
    let isLandscape: Bool
    let safeInsets: UIEdgeInsets
    var look: PreviewLook = .nostalgia
    var showsLidMessage: Bool = false
    var duo: DuoContext? = nil
    /// Built once: a new look needs a new view, so a gallery that changes the
    /// look gives the tile a new identity (`.id(look)`).
    func makeUIView(context: Context) -> InGameLayoutPreviewView {
        InGameLayoutPreviewView(system: system, isLandscape: isLandscape, safeInsets: safeInsets,
                                look: look, showsLidMessage: showsLidMessage, duo: duo)
    }
    func updateUIView(_ uiView: InGameLayoutPreviewView, context: Context) {}
}

/// The three iPhones the galleries use: the smallest, the reference the
/// layout engine is drawn on (14 Pro, scale 1.0), the largest. Their real
/// insets in both orientations, which is what the game reads.
struct PhonePreviewDevice: Identifiable {
    var id: String { name }
    let name: String
    let portrait: CGSize
    let portraitInsets: UIEdgeInsets
    let landscapeInsets: UIEdgeInsets
    var landscape: CGSize { CGSize(width: portrait.height, height: portrait.width) }

    static let all: [PhonePreviewDevice] = [
        PhonePreviewDevice(name: "iPhone SE", portrait: CGSize(width: 375, height: 667),
                           portraitInsets: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0),
                           landscapeInsets: .zero),
        PhonePreviewDevice(name: "iPhone 14 Pro", portrait: CGSize(width: 393, height: 852),
                           portraitInsets: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
                           landscapeInsets: UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 59)),
        PhonePreviewDevice(name: "iPhone 16 Pro Max", portrait: CGSize(width: 440, height: 956),
                           portraitInsets: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
                           landscapeInsets: UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 59)),
    ]
}

/// On-device gallery: one console on the three iPhones, upright and on its
/// side, in the look picked in the top bar, scaled to fit the screen width.
/// Reachable from Settings ▸ Debug iPhone, one row per console.
struct PhonePreviewGallery: View {
    let system: PreviewSystem
    @AppStorage(PreviewLook.storageKey) private var look: PreviewLook = .nostalgia

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(PhonePreviewDevice.all) { device in
                        tile(device, landscape: false, availableWidth: geo.size.width - 32)
                        tile(device, landscape: true, availableWidth: geo.size.width - 32)
                    }
                }
                .padding(16)
            }
        }
        .safeAreaInset(edge: .top) { PreviewLookBar(look: $look) }
        .navigationTitle(system.consoleName)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func tile(_ device: PhonePreviewDevice, landscape: Bool, availableWidth: CGFloat) -> some View {
        let size = landscape ? device.landscape : device.portrait
        // Clamp to [0,1]: GeometryReader reports width 0 on the first pass, which
        // would make availableWidth negative and hand `.frame` a negative dimension.
        let scale = min(1, max(0, availableWidth) / size.width)

        VStack(alignment: .leading, spacing: 6) {
            Text("\(device.name) · \(landscape ? "landscape" : "portrait") · \(Int(size.width))×\(Int(size.height))")
                .font(.caption)
                .foregroundStyle(.secondary)
            InGameLayoutPreviewRepresentable(system: system, isLandscape: landscape,
                                             safeInsets: landscape ? device.landscapeInsets : device.portraitInsets,
                                             look: look)
                .id(look)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                .border(Color.white.opacity(0.3))
        }
    }
}

/// The iPhone Duo's windows (1.3.6): the outer screen both ways (on its side
/// with the camera at the bottom right, and upside down with it at the top
/// left), the inner screen open flat both ways and half open like a laptop,
/// and the two Split View halves. Insets as the Duo simulator reports them
/// (Debug ▸ iPhone Duo probe, read 2026-11-27): the 84-point status column at
/// one side of the outer screen and of the inner screen on its side, the
/// 34-point home indicator, 82 points of status bar on the inner screen
/// upright. The Split View halves keep estimates: not read yet.
struct DuoPreviewWindow: Identifiable {
    var id: String { name }
    let name: String
    let size: CGSize
    let insets: UIEdgeInsets
    let duo: DuoContext

    static let all: [DuoPreviewWindow] = [
        DuoPreviewWindow(name: "Outer, upright", size: CGSize(width: 466, height: 678),
                         insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
                         duo: DuoContext(screen: .outer, pose: .closed, fold: nil)),
        DuoPreviewWindow(name: "Outer, on its side", size: CGSize(width: 678, height: 466),
                         insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
                         duo: DuoContext(screen: .outer, pose: .closed, fold: nil)),
        DuoPreviewWindow(name: "Outer, on its side, upside down", size: CGSize(width: 678, height: 466),
                         insets: UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0),
                         duo: DuoContext(screen: .outer, pose: .closed, fold: nil)),
        DuoPreviewWindow(name: "Inner, open flat, upright", size: CGSize(width: 669, height: 951),
                         insets: UIEdgeInsets(top: 82, left: 0, bottom: 34, right: 0),
                         duo: DuoContext(screen: .inner, pose: .flat, fold: nil)),
        DuoPreviewWindow(name: "Inner, open flat, on its side", size: CGSize(width: 951, height: 669),
                         insets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
                         duo: DuoContext(screen: .inner, pose: .flat, fold: nil)),
        DuoPreviewWindow(name: "Inner, half open (laptop)", size: CGSize(width: 669, height: 951),
                         insets: UIEdgeInsets(top: 82, left: 0, bottom: 34, right: 0),
                         duo: DuoContext(screen: .inner, pose: .laptop, fold: nil)),
        DuoPreviewWindow(name: "Inner, Split View, narrow", size: CGSize(width: 334, height: 951),
                         insets: UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0),
                         duo: DuoContext(screen: .inner, pose: .flat, fold: nil)),
        DuoPreviewWindow(name: "Inner, Split View, half", size: CGSize(width: 475, height: 669),
                         insets: UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0),
                         duo: DuoContext(screen: .inner, pose: .flat, fold: nil)),
    ]
}

/// DEBUG: where the iPhone Duo's inner screen folds, drawn over a preview tile:
/// a dashed red line through the middle, across the window upright and down it
/// on its side (the fold runs between the phone's two halves). Nothing on the
/// outer screen, which does not fold.
struct DuoFoldLine: View {
    let screen: DuoScreen?
    let size: CGSize

    var body: some View {
        if screen == .inner {
            let upright = size.height >= size.width
            ZStack(alignment: .topLeading) {
                Path { path in
                    if upright {
                        path.move(to: CGPoint(x: 0, y: size.height / 2))
                        path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                    } else {
                        path.move(to: CGPoint(x: size.width / 2, y: 0))
                        path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
                    }
                }
                .stroke(Color.red, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                Text(verbatim: "fold")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(Color.red)
                    .offset(x: upright ? 6 : size.width / 2 + 4, y: upright ? size.height / 2 + 3 : 6)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }
}

/// On-device gallery: one console on every iPhone Duo window, in the look
/// picked in the top bar (Settings ▸ Debug iPhone Duo). The laptop tile draws
/// the fold as a grey band.
struct DuoPreviewGallery: View {
    let system: PreviewSystem
    @AppStorage(PreviewLook.storageKey) private var look: PreviewLook = .nostalgia

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(DuoPreviewWindow.all) { window in
                        tile(window, availableWidth: geo.size.width - 32)
                    }
                }
                .padding(16)
            }
        }
        .safeAreaInset(edge: .top) { PreviewLookBar(look: $look) }
        .navigationTitle(system.consoleName)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func tile(_ window: DuoPreviewWindow, availableWidth: CGFloat) -> some View {
        let size = window.size
        let scale = min(1, max(0, availableWidth) / size.width)
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "iPhone Duo · \(window.name) · \(Int(size.width))×\(Int(size.height))")
                .font(.caption)
                .foregroundStyle(.secondary)
            InGameLayoutPreviewRepresentable(system: system, isLandscape: size.width > size.height,
                                             safeInsets: window.insets, look: look, duo: window.duo)
                .id(look)
                .frame(width: size.width, height: size.height)
                .overlay(DuoFoldLine(screen: window.duo.screen, size: size))
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                .border(Color.white.opacity(0.3))
        }
    }
}

// Xcode canvas (needs a melonDS simulator slice to render — see file header).
#Preview("SE · GBA portrait") {
    InGameLayoutPreviewRepresentable(system: .gba, isLandscape: false,
                                     safeInsets: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0))
        .frame(width: 375, height: 667)
}

#Preview("SE · GB/GBC portrait") {
    InGameLayoutPreviewRepresentable(system: .gbc, isLandscape: false,
                                     safeInsets: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0))
        .frame(width: 375, height: 667)
}

#Preview("SE · NDS landscape") {
    InGameLayoutPreviewRepresentable(system: .nds, isLandscape: true, safeInsets: .zero)
        .frame(width: 667, height: 375)
}

#Preview("Gallery") {
    NavigationStack { PhonePreviewGallery(system: .gba) }
}
#endif
