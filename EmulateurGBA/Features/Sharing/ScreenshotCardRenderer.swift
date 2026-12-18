//
//  ScreenshotCardRenderer.swift
//  EmulateurGBA
//
//  Renders a branded sharing card from a game frame.
//  Output: 1080x1350px (4:5 ratio). Purple/gold neon aesthetic
//  matching the Pro sheet — the card IS the brand.
//

import UIKit

struct ScreenshotCardRenderer {

    struct GameInfo {
        let name: String
        let playTimeSeconds: TimeInterval
        /// Real Pro ownership. The crown shows whenever this is true, INDEPENDENT of
        /// `style` — a Pro user on the Standard card UI keeps the crown.
        let isPro: Bool
        /// RetroAchievements points. When set, the stat line shows a gold star +
        /// "<points> pts" INSTEAD of the play time (the achievement share card);
        /// nil keeps the play-time line (screenshot + clip cards, unchanged).
        var points: Int? = nil
        /// Appended to the points value as " · <suffix>" (e.g. the localized
        /// "Completed" on a 100% per-game card). Only used with `points`.
        var statSuffix: String? = nil
        /// The game's display filter, baked into the card's game frame (at the
        /// frame's on-card size) so the card mirrors the screen. `.none` for
        /// surfaces without gameplay content (RA badge cards, chrome builds).
        var filter: VideoFilter = .none
        /// The pixel grid `filter` draws on, when it is not the frame's size
        /// (see `VideoFilterRenderer.apply`). Only for a whole frame: never
        /// passed with one half of a DS still.
        var filterPixelGrid: CGSize? = nil
    }

    // MARK: - Colors

    private static let purple = UIColor(red: 0.45, green: 0.2, blue: 0.85, alpha: 1)
    private static let gold = UIColor(red: 1.0, green: 0.84, blue: 0.35, alpha: 1)

    /// 0xRRGGBB → opaque UIColor, for the metallic badge's gradient stops.
    private static func hex(_ v: Int) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255.0,
                green: CGFloat((v >> 8) & 0xFF) / 255.0,
                blue: CGFloat(v & 0xFF) / 255.0, alpha: 1)
    }

    // MARK: - Pro crown badge (metallic "gym badge")

    /// The crown silhouette filled with a vertical gradient, returned as an image.
    /// The gradient is drawn over `rect`, then masked to the crown's alpha with
    /// `.destinationIn`, so we get a crisp crown-shaped fill at any scale.
    private static func crownFilled(_ crown: UIImage, in rect: CGRect, canvas: CGSize,
                                    colors: [UIColor], locations: [CGFloat]) -> UIImage {
        UIGraphicsImageRenderer(size: canvas).image { r in
            let c = r.cgContext
            c.saveGState()
            c.clip(to: rect)
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: colors.map { $0.cgColor } as CFArray,
                                  locations: locations) {
                c.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY),
                                     end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
            }
            c.restoreGState()
            crown.draw(in: rect, blendMode: .destinationIn, alpha: 1)
        }
    }

    /// Renders the Pro crown as a Pokémon-gym-style metal badge: a gold crown with
    /// a silver beveled rim (the "extruded" edge), a glossy top highlight, a 3D
    /// drop shadow and a warm gold halo. Square `side`, with extra margin around
    /// it for the glow so it isn't clipped. Icon only — no background, no text.
    static func proCrownBadgeImage(side: CGFloat) -> UIImage {
        metalBadgeImage(systemName: "crown.fill", side: side)
    }

    /// The Pro crown's metal treatment for any SF Symbol (2026-10-28): the
    /// Retro story's timeline badges wear it, so every badge in the app is one
    /// family. The crown is this with "crown.fill", drawn by the same lines as
    /// before, so its pixels did not change. The canvas is `side` plus a 26 %
    /// margin each way, for the glow; a missing symbol draws an empty canvas.
    ///
    /// Drawn once per symbol and size, then served from `badgeCache`: SwiftUI
    /// views ask for it inside their `body` (the Settings Pro row, the Retro
    /// story, the share sheets), and every redraw drew it again. Drawing it
    /// converts images at the bottom of whatever stack the redraw is on, and
    /// the Settings list, laid out behind a game during a rotation in a Debug
    /// build, already holds ~320 KB of the main thread's stack: Pro bought in
    /// game, the first turn of the phone ran out of stack there (his report,
    /// 2026-12-10). `warmProCrown()` draws the Settings crown at launch, so that
    /// first redraw finds it ready.
    static func metalBadgeImage(systemName: String, side: CGFloat) -> UIImage {
        let key = "\(systemName)@\(side)"
        badgeLock.lock()
        if let cached = badgeCache[key] { badgeLock.unlock(); return cached }
        badgeLock.unlock()
        let image = drawMetalBadge(systemName: systemName, side: side)
        badgeLock.lock(); badgeCache[key] = image; badgeLock.unlock()
        return image
    }

    /// The crown the Settings Pro row shows (side 30), drawn ahead, at launch,
    /// on a shallow stack (see `metalBadgeImage`).
    static func warmProCrown() {
        _ = proCrownBadgeImage(side: 30)
    }

    private static let badgeLock = NSLock()
    /// A few dozen small images at most (one per badge symbol and size).
    private static var badgeCache: [String: UIImage] = [:]

    private static func drawMetalBadge(systemName: String, side: CGFloat) -> UIImage {
        let margin = side * 0.26
        let canvas = CGSize(width: side + margin * 2, height: side + margin * 2)
        let cfg = UIImage.SymbolConfiguration(pointSize: side * 0.74, weight: .bold)
        let crown = UIImage(systemName: systemName, withConfiguration: cfg)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)

        return UIGraphicsImageRenderer(size: canvas).image { rctx in
            let ctx = rctx.cgContext
            guard let crown = crown else { return }

            // Aspect-fit the symbol (the crown is wider than tall) into the square box.
            let box = CGRect(x: margin, y: margin, width: side, height: side)
            let cs = crown.size
            let fit = min(box.width / cs.width, box.height / cs.height)
            let cw = cs.width * fit, ch = cs.height * fit
            let crownRect = CGRect(x: box.midX - cw / 2, y: box.midY - ch / 2, width: cw, height: ch)

            // Bevel gradients: bright top → dark bottom with a re-brighten band, the
            // double-highlight that reads as polished metal.
            let silver: [UIColor] = [hex(0xFAFBFC), hex(0xC9CFD8), hex(0x99A1AD), hex(0xE9ECF1), hex(0x5C6470)]
            let silverLoc: [CGFloat] = [0, 0.38, 0.58, 0.82, 1]
            let goldStops: [UIColor] = [hex(0xFFF6D6), hex(0xFFD451), hex(0xE3A626), hex(0xFFE07C), hex(0xAE781B)]
            let goldLoc: [CGFloat] = [0, 0.34, 0.56, 0.78, 1]

            // Silver rim = the crown scaled up; the gold face nests inside it, so the
            // silver shows only as the edge.
            let rimScale: CGFloat = 1.16
            let rimRect = crownRect.insetBy(dx: -crownRect.width * (rimScale - 1) / 2,
                                            dy: -crownRect.height * (rimScale - 1) / 2)
            let rim = crownFilled(crown, in: rimRect, canvas: canvas, colors: silver, locations: silverLoc)
            let face = crownFilled(crown, in: crownRect, canvas: canvas, colors: goldStops, locations: goldLoc)
            let gloss = crownFilled(crown, in: crownRect, canvas: canvas,
                                    colors: [UIColor.white.withAlphaComponent(0.85),
                                             UIColor.white.withAlphaComponent(0.35),
                                             UIColor.white.withAlphaComponent(0.0)],
                                    locations: [0, 0.16, 0.5])

            // 3D lift: a dark drop shadow under the silver rim.
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: side * 0.05), blur: side * 0.10,
                          color: UIColor.black.withAlphaComponent(0.5).cgColor)
            rim.draw(at: .zero)
            ctx.restoreGState()

            // Brilliance: a warm gold halo around the whole badge.
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: side * 0.18, color: gold.withAlphaComponent(0.6).cgColor)
            rim.draw(at: .zero)
            ctx.restoreGState()

            // Gold face inside the silver rim, then the glossy top highlight.
            face.draw(at: .zero)
            gloss.draw(at: .zero)
        }
    }

    // MARK: - Shared card pieces (used by the screenshot card AND the clip card)

    /// The game-screen rect on the square (1080) Classic card: the native aspect fit
    /// into (side − 120) × 640, centred, at y = 174. This is the SAME rect the standard
    /// screenshot card draws (see `render`) and the GB/GBC console card anchors to
    /// (`GBCardLayout.screen`), so the screenshot, console and clip cards line up. The
    /// clip card (preview `neonCardBody` + export `compositeCard`) reads it from here so
    /// toggling Nostalgia <-> Classic never shifts the game / name / play-time row.
    static func standardGameScreenRect(side: CGFloat, gameNativeSize g: CGSize) -> CGRect {
        // Guard against zero only — NOT 1: callers pass the aspect as (aspect, 1), and a portrait
        // aspect < 1 (NDS = 0.667) must keep its ratio, not be clamped up to a square.
        let gw = max(g.width, 0.01), gh = max(g.height, 0.01)
        let fit = min((side - 120) / gw, 640 / gh)
        let fW = gw * fit, fH = gh * fit
        return CGRect(x: (side - fW) / 2, y: 174, width: fW, height: fH)
    }

    /// THE 3DS ON THE CLASSIC CARD (his report, 2026-10-30: its screens were wrong there). The
    /// two screens inside the standard game rect (`standardGameScreenRect` of the composed
    /// 400 x 480 picture), so the title and play line stay where every other console's Classic
    /// card has them: each at its own ratio (upper 5:3, lower 4:3, the same height), centred,
    /// their neon frames `bezelPadding` around each and `hinge` apart. It used to give the lower
    /// screen whatever height was left, about 1.39:1 instead of 4:3 (the picture stretched), and
    /// its frame overlapped the upper one's. The screenshot card, the exported clip and the clip
    /// preview all read it.
    /// `frameAspect` is the composed picture's (400 / 480 as the bridge sends it), so the box is
    /// the very rect the title below it is placed from.
    static func classicN3DSScreens(side: CGFloat, frameAspect: CGFloat = 400.0 / 480.0,
                                   bezelPadding: CGFloat = 8,
                                   hinge: CGFloat = 12) -> (top: CGRect, bottom: CGRect) {
        let box = standardGameScreenRect(side: side, gameNativeSize: CGSize(width: frameAspect, height: 1))
        let gap = bezelPadding * 2 + hinge
        let h = min((box.height - gap) / 2, box.width * 240 / 400)
        let upperW = h * 400 / 240, lowerW = h * 320 / 240
        let top = CGRect(x: box.midX - upperW / 2, y: box.minY, width: upperW, height: h)
        let bottom = CGRect(x: box.midX - lowerW / 2, y: box.minY + h + gap, width: lowerW, height: h)
        return (top, bottom)
    }

    /// The Y centre of the play-time / crown / Pro-member line on the standard info block, for a
    /// max-font (un-shrunk) title — so the console cards can align their own components to that line.
    /// Mirrors the cursor math in `drawGBInfoBlock` (screen.maxY + 8 + 32, then the title, then +8).
    static func standardPlayLineCenterY(screen: CGRect) -> CGFloat {
        let titleLH = UIFont.systemFont(ofSize: 36, weight: .bold).lineHeight
        let ptLH = UIFont.systemFont(ofSize: 28, weight: .medium).lineHeight
        return screen.maxY + 8 + 32 + titleLH + 8 + ptLH / 2
    }

    /// The Retro Pal logo, centered, clipped to a rounded square — the brand
    /// anchor at the top of both cards. (The gold "Retro Pal" wordmark was
    /// dropped: the footer already names the app, more subtly.)
    static func drawLogo(in ctx: CGContext, cardW: CGFloat, y: CGFloat, size: CGFloat) {
        guard let icon = UIImage(named: "SharingIcon") else { return }
        let rect = CGRect(x: (cardW - size) / 2, y: y, width: size, height: size)
        ctx.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 12).addClip()
        icon.draw(in: rect)
        ctx.restoreGState()
    }

    /// "Xh Ymin" / "Ymin" play-time string, or the "new game" label under 60s.
    /// Single source so the two cards format play time identically.
    static func playTimeString(seconds: TimeInterval) -> String {
        if seconds < 60 { return NSLocalizedString("screenshot.newGame", comment: "") }
        let hours = Int(seconds / 3600)
        let mins = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
        if hours > 0 {
            return String(format: NSLocalizedString("library.playTime", comment: ""), "\(hours)", "\(mins)")
        }
        return String(format: NSLocalizedString("library.playTime.minutes", comment: ""), "\(mins)")
    }

    /// Draw the game title centered at `y`, shrinking the font from 36pt down to
    /// 24pt to fit `maxWidth` on one line, then truncating with "…" if it still
    /// overflows. Returns the line height so the caller can advance its cursor.
    @discardableResult
    static func drawFittedTitle(_ title: String, cardW: CGFloat, y: CGFloat, maxWidth: CGFloat,
                               color: UIColor = .white) -> CGFloat {
        let maxFont: CGFloat = 36, minFont: CGFloat = 24
        var fontSize = maxFont
        var font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        while fontSize > minFont,
              (title as NSString).size(withAttributes: [.font: font]).width > maxWidth {
            fontSize -= 1
            font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        }
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingTail
        let rect = CGRect(x: (cardW - maxWidth) / 2, y: y, width: maxWidth, height: font.lineHeight)
        (title as NSString).draw(in: rect, withAttributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: para])
        return font.lineHeight
    }

    /// The horizontally-centred stat line every card carries below the game name,
    /// with its TOP at `y`: the play time, or — when `info.points` is set (the
    /// achievement card) — a gold star + "<points> pts". For Pro, the metal crown
    /// badge + "Pro member" label join it on the same line:
    ///     [★] <stat>   [crown]  Pro member
    /// One implementation for the Classic card and the console cards (the callers
    /// pass their ink: gold/muted-white on a dark body, the dark set on a light
    /// one). `fontSize` scales the whole line (the NDS separated card shrinks it
    /// to fit its gap); 28 is the standard cards' size.
    private static func drawStatLine(in ctx: CGContext, cardW: CGFloat, y: CGFloat, info: GameInfo,
                                     statColor: UIColor, labelColor: UIColor,
                                     fontSize: CGFloat = 28) {
        let k = fontSize / 28   // scale the separators with the font
        let statStr: NSString
        if let points = info.points {
            var text = "\(points) \(NSLocalizedString("ra.pointsSuffix", comment: ""))"
            if let suffix = info.statSuffix { text += " · \(suffix)" }
            statStr = text as NSString
        } else {
            statStr = playTimeString(seconds: info.playTimeSeconds) as NSString
        }
        let statAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .medium), .foregroundColor: statColor]
        let statSize = statStr.size(withAttributes: statAttrs)
        let centerY = y + statSize.height / 2

        // The small gold star ahead of the points value (gold on every ink set —
        // it matches the badge glow inside the screen).
        var star: UIImage?
        var starAdvance: CGFloat = 0
        if info.points != nil {
            let cfg = UIImage.SymbolConfiguration(pointSize: statSize.height * 0.62, weight: .semibold)
            star = UIImage(systemName: "star.fill", withConfiguration: cfg)?
                .withTintColor(gold, renderingMode: .alwaysOriginal)
            starAdvance = (star?.size.width ?? 0) + 8
        }

        func drawStat(at x: CGFloat) {
            if let star {
                star.draw(at: CGPoint(x: x, y: centerY - star.size.height / 2))
            }
            statStr.draw(at: CGPoint(x: x + starAdvance, y: centerY - statSize.height / 2),
                         withAttributes: statAttrs)
        }

        if info.isPro {
            let cfg = UIImage.SymbolConfiguration(pointSize: 100, weight: .bold)
            let aspect = (UIImage(systemName: "crown.fill", withConfiguration: cfg)?.size)
                .map { $0.width / max($0.height, 1) } ?? 1.5
            let badgeSide = statSize.height * aspect   // crown ~ the stat-text height
            let emblem = proCrownBadgeImage(side: badgeSide)
            let emblemMargin = badgeSide * 0.26        // matches proCrownBadgeImage's glow margin

            let label = (NSLocalizedString("screenshot.proMember", comment: "")
                .replacingOccurrences(of: "👑", with: "")
                .trimmingCharacters(in: .whitespaces)) as NSString
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .medium), .foregroundColor: labelColor]
            let lSize = label.size(withAttributes: labelAttrs)

            let sep: CGFloat = 20 * k   // little empty space between the stat and the badge
            let gap: CGFloat = 12 * k   // between the crown and its label
            let lineW = starAdvance + statSize.width + sep + badgeSide + gap + lSize.width
            var x = (cardW - lineW) / 2
            drawStat(at: x)
            x += starAdvance + statSize.width + sep
            emblem.draw(at: CGPoint(x: x - emblemMargin, y: centerY - emblem.size.height / 2))
            x += badgeSide + gap
            label.draw(at: CGPoint(x: x, y: centerY - lSize.height / 2), withAttributes: labelAttrs)
        } else {
            drawStat(at: (cardW - starAdvance - statSize.width) / 2)
        }
    }

    // MARK: - Pro treatment + card edge (shared by the screenshot AND clip cards)

    /// Nostalgia-only warm gold wash from the top: the ambient premium tell, matching
    /// the stats card. No-op for the Retro Pal style. Draw it right after the
    /// background gradient so the content sits on top.
    static func drawProWash(in ctx: CGContext, cardW: CGFloat, cardH: CGFloat, style: ShareCardStyle) {
        guard style == .nostalgia else { return }
        let center = CGPoint(x: cardW / 2, y: 0)
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [gold.withAlphaComponent(0.07).cgColor, UIColor.clear.cgColor] as CFArray,
                              locations: [0, 1]) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: cardW * 1.05, options: [])
        }
    }

    /// The surrounding edge line every shared card carries: a thin two-tone
    /// gold/purple line for Nostalgia, a subtle purple line otherwise. It defines the
    /// card's rounded outline so the card reads as a card on any background, and
    /// so the clip's rounded corners stay visible against its dark surround.
    /// Matches the stats card's edge. Draw it LAST (on top of everything).
    /// Inset slightly so the full stroke is visible inside the rounded clip.
    static func drawCardEdge(in ctx: CGContext, cardW: CGFloat, cardH: CGFloat,
                             cornerRadius: CGFloat, style: ShareCardStyle) {
        let inset: CGFloat = 2
        let lineWidth: CGFloat = 3
        let rect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius - inset)
        if style == .nostalgia {
            // Two-tone gold -> purple, stroked via a clipped gradient.
            ctx.saveGState()
            ctx.addPath(path.cgPath)
            ctx.setLineWidth(lineWidth)
            ctx.replacePathWithStrokedPath()
            ctx.clip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [gold.withAlphaComponent(0.40).cgColor,
                                           purple.withAlphaComponent(0.40).cgColor] as CFArray,
                                  locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: cardW, y: cardH), options: [])
            }
            ctx.restoreGState()
        } else {
            purple.withAlphaComponent(0.45).setStroke()
            path.lineWidth = lineWidth
            path.stroke()
        }
    }

    // MARK: - Render

    /// The console dress a card renders with for `style`, or nil for the neon
    /// Classic card. `.skin` mirrors the game's current dress (`skinVariant`,
    /// passed by the share views from the per-game skin context); a missing
    /// variant falls back to Nostalgia. Shared with the clip renderer + preview.
    static func consoleVariant(style: ShareCardStyle, skinVariant: DressVariant?) -> DressVariant? {
        switch style {
        case .nostalgia: return .nostalgia
        case .skin:      return skinVariant ?? .nostalgia
        case .retroPal:  return nil
        }
    }

    /// THE mapping from a console to its console card: the rendered card and the layout whose
    /// `screen` rect the game occupies. nil for a console with no dress, which then falls through
    /// to the branded card.
    ///
    /// Pass `gameFrame` to get the finished card (the screenshot path); pass nil to get the
    /// chrome alone, which is what both clip paths want — they composite a moving picture into
    /// `layout.screen` themselves.
    ///
    /// It is one function because it was three, written as three ternary chains that each ended
    /// in "or else the Game Boy". A console added after them was therefore a Game Boy in all
    /// three until each was found: the Super Nintendo shipped correct in the screenshot card and
    /// wrong in the clip renderer, then correct there and still wrong in the clip PREVIEW. A
    /// switch over the console cannot silently acquire a wrong default, and there is now one
    /// switch rather than three.
    /// Whether this console has a console-shaped card at all, which is the same
    /// question as whether it has a DRESS to draw.
    ///
    /// Separate from `consoleCard` so a caller can ASK before paying to render
    /// one: the clip card's live preview has to choose which of two cards to
    /// build before it builds either, and building the console card just to
    /// discover it is nil costs a full 1080 composite every layout pass.
    ///
    /// The two switches are kept honest by a test rather than by care, because
    /// this exact mapping has already been copied three times in this feature
    /// and the copies drifted. See `consoleCardAvailabilityMatchesTheCards`.
    static func hasConsoleCard(_ system: PresetSystem) -> Bool {
        switch system {
        case .gbc, .gba, .nds, .snes, .nes, .ps1, .n64: return true
        case .md: return true
        // Their cards since 2026-10-11, once their dresses were approved.
        case .sms, .gg, .psp: return true
        // Its card since 2026-10-21, once its iPhone dress was done.
        case .n3ds: return true
        }
    }

    /// The console card and its layout, which are a PAIR and must come from the
    /// same console. Returns nil for a console with no dress; ask
    /// `hasConsoleCard` first if you only need to know which card to build.
    static func consoleCard(system: PresetSystem, gameFrame: CGImage?, gameAspect: CGFloat,
                            info: GameInfo, variant: DressVariant,
                            side: CGFloat = 1080) -> (image: UIImage?, layout: GBCardLayout)? {
        let gameSize = CGSize(width: gameAspect, height: 1)
        switch system {
        case .gbc:
            return (gbConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.make(side: side, gameNativeSize: gameSize))
        case .gba:
            return (gbaConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.gba(side: side, gameNativeSize: gameSize))
        case .nds:
            return (ndsConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info,
                                   separatedScreens: true, variant: variant),
                    GBCardLayout.nds(side: side, gameNativeSize: gameSize, separatedScreens: true))
        case .snes:
            return (snesConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.snes(side: side, gameNativeSize: gameSize))
        case .nes:
            return (nesConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.nes(side: side, gameNativeSize: gameSize))
        case .ps1:
            return (ps1ConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.ps1(side: side, gameNativeSize: gameSize))
        case .n64:
            return (n64ConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.n64(side: side, gameNativeSize: gameSize))
        case .md:
            return (mdConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.md(side: side, gameNativeSize: gameSize))
        case .sms:
            return (sega8BitConsoleCard(system: .sms, gameFrame: gameFrame, gameAspect: gameAspect,
                                        info: info, variant: variant),
                    GBCardLayout.sms(side: side, gameNativeSize: gameSize))
        case .gg:
            return (sega8BitConsoleCard(system: .gg, gameFrame: gameFrame, gameAspect: gameAspect,
                                        info: info, variant: variant),
                    GBCardLayout.gg(side: side, gameNativeSize: gameSize))
        case .psp:
            return (pspConsoleCard(gameFrame: gameFrame, gameAspect: gameAspect, info: info, variant: variant),
                    GBCardLayout.psp(side: side, gameNativeSize: gameSize))
        case .n3ds:
            return (n3dsConsoleCard(gameFrame: gameFrame, info: info, variant: variant),
                    GBCardLayout.n3ds(side: side))
        }
    }

    static func render(gameFrame: CGImage, info: GameInfo, style: ShareCardStyle,
                       system: PresetSystem = .gba, skinVariant: DressVariant? = nil) -> UIImage? {
        // The Nostalgia and "current skin" styles render as the actual console (body,
        // dressed controls, dress decorations — in the chosen dress's palette) with
        // the screenshot in the console screen. Classic keeps the branded card below.
        if let variant = consoleVariant(style: style, skinVariant: skinVariant) {
            let aspect = CGFloat(gameFrame.width) / CGFloat(max(gameFrame.height, 1))
            if let card = consoleCard(system: system, gameFrame: gameFrame, gameAspect: aspect,
                                      info: info, variant: variant) {
                return card.image
            }
        }

        let cardW: CGFloat = 1080
        let cardH: CGFloat = 1080   // square, harmonized with the clip + stats cards
        let sidePadding: CGFloat = 60
        // Rounded card on a pure-black surround, matching the stats + clip cards.
        let cardCorner: CGFloat = 48

        // Game frame dimensions — upscale to fit card width with padding
        let maxFrameW = cardW - sidePadding * 2
        let maxFrameH: CGFloat = 640  // Leave room for header + footer in the square card
        let nativeW = CGFloat(gameFrame.width)
        let nativeH = CGFloat(gameFrame.height)
        let scaleToFit = min(maxFrameW / nativeW, maxFrameH / nativeH)
        let frameW = nativeW * scaleToFit
        let frameH = nativeH * scaleToFit

        // Layout anchors (computed up front so the glow can center on the game).
        let topY: CGFloat = 70
        let iconSize: CGFloat = 56
        let bezelPadding: CGFloat = 8
        let bezelRadius: CGFloat = 16
        let gameX = (cardW - frameW) / 2
        let gameY = topY + iconSize + 48   // logo, gap, then the game frame

        let size = CGSize(width: cardW, height: cardH)
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

        // Pure-black surround with a rounded card clipped on top, so the card reads
        // as a card (matching the stats + clip cards). The opaque context + black
        // fill keeps the four corners SOLID black — never transparent, which is what
        // made the earlier transparency attempt show white corners when shared.
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size),
                     cornerRadius: cardCorner).addClip()

        // --- Background: deep purple-dark gradient ---
        let bgTop = UIColor(red: 0.10, green: 0.06, blue: 0.18, alpha: 1)
        let bgBot = UIColor(red: 0.04, green: 0.02, blue: 0.08, alpha: 1)
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [bgTop.cgColor, bgBot.cgColor] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: cardH), options: [])
        }

        // Pro: faint warm gold wash from the top (no-op for standard), right after
        // the gradient so the content sits on top.
        drawProWash(in: ctx, cardW: cardW, cardH: cardH, style: style)

        // --- Glow effect behind the game frame ---
        let glowCenter = CGPoint(x: cardW / 2, y: gameY + frameH / 2)
        if let glowGradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                purple.withAlphaComponent(0.25).cgColor,
                purple.withAlphaComponent(0.08).cgColor,
                UIColor.clear.cgColor
            ] as CFArray,
            locations: [0, 0.5, 1]
        ) {
            ctx.drawRadialGradient(glowGradient,
                startCenter: glowCenter, startRadius: 0,
                endCenter: glowCenter, endRadius: 500,
                options: [])
        }

        // ============================================================
        // TOP SECTION: Retro Pal logo — the sole element above the game frame.
        // (The gold wordmark was dropped; the footer already names the app.)
        // ============================================================

        drawLogo(in: ctx, cardW: cardW, y: topY, size: iconSize)

        // ============================================================
        // MIDDLE SECTION: Game frame with neon bezel
        // ============================================================

        // THE 3DS (asked 2026-10-21): its two screens apart, each at its own width, so the lower
        // one shows without the black either side of it (`n3dsScreenCrops`). Same bezel, glow and
        // border as the one-picture path, twice.
        if system == .n3ds {
            let crops = n3dsScreenCrops(frameWidth: gameFrame.width, frameHeight: gameFrame.height)
            let rects = classicN3DSScreens(side: cardW, frameAspect: nativeW / max(nativeH, 1),
                                           bezelPadding: bezelPadding)
            for (crop, rect) in [(crops.top, rects.top), (crops.bottom, rects.bottom)] {
                let bezel = rect.insetBy(dx: -bezelPadding, dy: -bezelPadding)
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: 12, color: purple.withAlphaComponent(0.4).cgColor)
                ctx.setFillColor(UIColor(red: 0.08, green: 0.06, blue: 0.12, alpha: 1).cgColor)
                UIBezierPath(roundedRect: bezel, cornerRadius: bezelRadius).fill()
                ctx.restoreGState()
                if let cg = gameFrame.cropping(to: crop.integral) {
                    let img = cleanGameImage(cg, target: rect.size, filter: info.filter)
                    ctx.saveGState()
                    UIBezierPath(roundedRect: rect, cornerRadius: bezelRadius - 4).addClip()
                    img.draw(in: rect)
                    ctx.restoreGState()
                }
                purple.withAlphaComponent(0.6).setStroke()
                let border = UIBezierPath(roundedRect: bezel, cornerRadius: bezelRadius)
                border.lineWidth = 1.5
                border.stroke()
            }
        } else {
        // Bezel with purple border glow
        let bezelRect = CGRect(
            x: gameX - bezelPadding,
            y: gameY - bezelPadding,
            width: frameW + bezelPadding * 2,
            height: frameH + bezelPadding * 2
        )

        // Outer glow (drawn as a slightly larger rounded rect with blur). Light
        // glow, matching the thin clean inner bezel of the stats card.
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12, color: purple.withAlphaComponent(0.4).cgColor)
        ctx.setFillColor(UIColor(red: 0.08, green: 0.06, blue: 0.12, alpha: 1).cgColor)
        UIBezierPath(roundedRect: bezelRect, cornerRadius: bezelRadius).fill()
        ctx.restoreGState()

        // Bezel fill (on top, no shadow)
        ctx.setFillColor(UIColor(red: 0.08, green: 0.06, blue: 0.12, alpha: 1).cgColor)
        UIBezierPath(roundedRect: bezelRect, cornerRadius: bezelRadius).fill()

        // Game image: RGBX→RGBA conversion + the display filter, at the drawn
        // size (the shared helper the console cards use).
        let convertedGame = cleanGameImage(gameFrame,
                                           target: CGSize(width: frameW, height: frameH),
                                           filter: info.filter,
                                           pixelGrid: info.filterPixelGrid)

        let gameRect = CGRect(x: gameX, y: gameY, width: frameW, height: frameH)
        ctx.saveGState()
        UIBezierPath(roundedRect: gameRect, cornerRadius: bezelRadius - 4).addClip()
        convertedGame.draw(in: gameRect)
        ctx.restoreGState()

        // Thin neon purple border on bezel (matches the stats card's clean inner frame).
        purple.withAlphaComponent(0.6).setStroke()
        let bezelPath = UIBezierPath(roundedRect: bezelRect, cornerRadius: bezelRadius)
        bezelPath.lineWidth = 1.5
        bezelPath.stroke()
        }

        // ============================================================
        // BOTTOM SECTION: Game name, play time (+ Pro crown line), footer
        // ============================================================

        var cursorY = gameY + frameH + bezelPadding + 32

        // Game name — centered, shrinks then truncates with "…" for long titles.
        // The caller passes the display name verbatim (user rename respected).
        cursorY += drawFittedTitle(info.name, cardW: cardW, y: cursorY,
                                   maxWidth: cardW - sidePadding * 2) + 8

        // Stat line (play time, or star + points on the achievement card). For Pro,
        // the metal crown badge + "Pro member" label join it on ONE horizontally-
        // centered line, mirroring the clip card. The crown follows real Pro
        // ownership (info.isPro), NOT the card style — a Pro user on the Standard UI
        // keeps it. (Nothing sits between this line and the footer; the cards match.)
        drawStatLine(in: ctx, cardW: cardW, y: cursorY, info: info,
                     statColor: gold, labelColor: UIColor.white.withAlphaComponent(0.55))

        // Footer — "Retro Pal on the App Store"
        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.55)
        ]
        let footerText = NSLocalizedString("screenshot.footer", comment: "")
        let footerSize = (footerText as NSString).size(withAttributes: footerAttrs)
        (footerText as NSString).draw(
            at: CGPoint(x: (cardW - footerSize.width) / 2, y: cardH - 56 - footerSize.height),
            withAttributes: footerAttrs
        )

        ctx.restoreGState()   // end the rounded-card clip; the corners stay black

        // Surrounding card edge (two-tone gold for Pro, subtle purple otherwise),
        // tracing the rounded outline so the card reads against the black surround.
        // Matches the stats + clip cards.
        drawCardEdge(in: ctx, cardW: cardW, cardH: cardH, cornerRadius: cardCorner, style: style)

        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result
    }

    // MARK: - GB/GBC console card (Pro)

    /// The Pro GB/GBC card: the console dress fills the square, with the game in the GB screen (a
    /// screenshot, or one clip frame, or nothing = chrome only for the live clip preview), plus the
    /// game name + play-time / crown / Pro-member line and the unicolor surround edge. Shared by the
    /// screenshot card and both clip paths (export per-frame + live-preview chrome). `variant` picks
    /// the dress palette (Nostalgia / Retro Pal / a user custom skin); the info ink and the card
    /// edge follow it (dark ink on a light body, the light set on a dark one).
    static func gbConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                              variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let layout = GBCardLayout.make(side: cardW, gameNativeSize: CGSize(width: gameAspect, height: 1))
        let console = GBConsoleCardView.image(layout: layout, side: cardW, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        // Black surround + rounded-card clip (matches the other cards).
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))   // body + dress fill the card

        // The game frame, drawn into the GB screen via CGContext (the same RGBX->RGBA conversion the
        // standard card uses). Skipped for the live clip preview, which overlays the looping clip.
        if let gameFrame {
            let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
            ctx.saveGState()
            UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
            game.draw(in: layout.screen)
            ctx.restoreGState()
        }

        // Game name + play time + crown + "Pro member", at the standard card's size + position.
        // Ink follows the body: the default dark set on a light body (Nostalgia DMG grey), the
        // standard card's light set (white / gold / muted white) on a dark custom body.
        if variant.bodyColor(for: .gbc).rpLuminance > 0.5 {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }

        ctx.restoreGState()

        // Unicolor card edge in the dress's screen-surround colour (#6D6D6D for Nostalgia) — not
        // the gold/purple gradient.
        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .gbc).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result
    }

    // MARK: - GBA console card (Nostalgia)

    /// The GBA Nostalgia card: the GBA console dress fills the square — the shared components
    /// (D-pad, A/B, SELECT/START, speaker, brand) sit at the GB/GBC card positions, in the GBA
    /// dress, plus the GBA-only L/R + POWER. The game sits in the screen, then the name + play-time /
    /// crown / Pro-member line, and the card edge in the GBA SURROUND colour (#0E0E10). First dynamic
    /// cut: positions live in GBCardLayout.gba + GameBoyAdvanceSkin.cardMode, tuned on device.
    static func gbaConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                               variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let layout = GBCardLayout.gba(side: cardW, gameNativeSize: CGSize(width: gameAspect, height: 1))
        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: .gba, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))   // body + dress fill the card

        if let gameFrame {
            let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
            ctx.saveGState()
            UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
            game.draw(in: layout.screen)
            ctx.restoreGState()
        }

        // Ink follows the body: the light set (white title, gold play time, muted-white label) on
        // the dark Nostalgia GBA purple; the dark set on a light custom body.
        if variant.bodyColor(for: .gba).rpLuminance > 0.5 {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }

        ctx.restoreGState()

        // Card edge = the dress's screen SURROUND colour (#0E0E10 for Nostalgia), the bezel framing
        // the whole card.
        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .gba).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result
    }

    /// The NES console card. The same structure as every other console card: the console image,
    /// the game in its screen rect, the info block inked for the body, and the dress's own edge.
    static func nesConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                               variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let layout = GBCardLayout.nes(side: cardW, gameNativeSize: CGSize(width: gameAspect, height: 1))
        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: .nes, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))

        if let gameFrame {
            let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
            ctx.saveGState()
            UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
            game.draw(in: layout.screen)
            ctx.restoreGState()
        }

        // Dark ink on the pale Nostalgia shell, light ink on Retro Pal's near-black one.
        if variant.bodyColor(for: .nes).rpLuminance > 0.5 {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }

        ctx.restoreGState()

        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .nes).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }

    /// The Super Nintendo console card. The GBA card's structure exactly — console image, game
    /// in the screen rect, info block, dress-coloured edge — with this console's layout and its
    /// own body deciding which ink the info block gets. Kept separate rather than folded into
    /// `gbaConsoleCard` with a system parameter, because that function's constants (the layout
    /// call, the ink threshold's system) are what differ, and one shared function with two
    /// branches would be the same code with a worse name.
    static func snesConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                                variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let layout = GBCardLayout.snes(side: cardW, gameNativeSize: CGSize(width: gameAspect, height: 1))
        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: .snes, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))

        if let gameFrame {
            let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
            ctx.saveGState()
            UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
            game.draw(in: layout.screen)
            ctx.restoreGState()
        }

        // Dark ink on the pale Nostalgia shell, light ink on Retro Pal's near-black one.
        if variant.bodyColor(for: .snes).rpLuminance > 0.5 {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }

        ctx.restoreGState()

        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .snes).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }

    // MARK: - PlayStation console card

    /// The PlayStation console card: the same composite every console here gets,
    /// over `GBCardLayout.ps1`.
    ///
    /// Kept apart from `snesConsoleCard`, for the reason that one states about
    /// the GBA's. Its composite is `columnConsoleCard`, shared with the Nintendo
    /// 64 since 2026-09-27: that one takes the system as data and has no
    /// branch on it, which is what the rule was guarding against.
    static func ps1ConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                                variant: DressVariant = .nostalgia) -> UIImage? {
        let layout = GBCardLayout.ps1(side: 1080, gameNativeSize: CGSize(width: gameAspect, height: 1))
        return columnConsoleCard(system: .ps1, layout: layout,
                                 columnWidth: GBCardLayout.ps1InfoColumnWidth(layout, side: 1080),
                                 gameFrame: gameFrame, info: info, variant: variant)
    }

    // MARK: - Nintendo 64 console card

    /// The Nintendo 64 console card, over `GBCardLayout.n64`: the PlayStation's
    /// composite, since its controls fill the band under the picture in the same
    /// way and leave the game's name the same middle column.
    static func n64ConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                               variant: DressVariant = .nostalgia) -> UIImage? {
        let layout = GBCardLayout.n64(side: 1080, gameNativeSize: CGSize(width: gameAspect, height: 1))
        return columnConsoleCard(system: .n64, layout: layout,
                                 columnWidth: GBCardLayout.n64InfoColumnWidth(layout, side: 1080),
                                 gameFrame: gameFrame, info: info, variant: variant)
    }

    // MARK: - Mega Drive console card

    /// The Mega Drive console card, over `GBCardLayout.md`, through the same
    /// composite as the Nintendo 64's.
    static func mdConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                              variant: DressVariant = .nostalgia) -> UIImage? {
        let layout = GBCardLayout.md(side: 1080, gameNativeSize: CGSize(width: gameAspect, height: 1))
        return columnConsoleCard(system: .md, layout: layout,
                                 columnWidth: GBCardLayout.mdInfoColumnWidth(layout, side: 1080),
                                 gameFrame: gameFrame, info: info, variant: variant)
    }

    /// The Master System and Game Gear console cards, through the shared
    /// composite, the name held to the column between the cross and the pair
    /// so a long one never prints over either.
    static func sega8BitConsoleCard(system: PresetSystem, gameFrame: CGImage?, gameAspect: CGFloat,
                                    info: GameInfo, variant: DressVariant = .nostalgia) -> UIImage? {
        let gameSize = CGSize(width: gameAspect, height: 1)
        let layout = system == .gg ? GBCardLayout.gg(side: 1080, gameNativeSize: gameSize)
                                   : GBCardLayout.sms(side: 1080, gameNativeSize: gameSize)
        return columnConsoleCard(system: system, layout: layout,
                                 columnWidth: GBCardLayout.sega8BitInfoColumnWidth(layout, system: system,
                                                                                   side: 1080),
                                 gameFrame: gameFrame, info: info, variant: variant)
    }

    /// The PSP console card, over `GBCardLayout.psp`, the name in the column
    /// between the nub and the diamond.
    static func pspConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                               variant: DressVariant = .nostalgia) -> UIImage? {
        let layout = GBCardLayout.psp(side: 1080, gameNativeSize: CGSize(width: gameAspect, height: 1))
        return columnConsoleCard(system: .psp, layout: layout,
                                 columnWidth: GBCardLayout.pspInfoColumnWidth(layout, side: 1080),
                                 gameFrame: gameFrame, info: info, variant: variant)
    }

    /// The composite shared by the two cards whose controls fill the band under
    /// the picture, the PlayStation's and the Nintendo 64's: the console, the
    /// game in its screen, the info block narrowed to `columnWidth`, the edge.
    /// Nothing in it asks which console it is drawing; the console comes in
    /// through the layout and the dress's own colours.
    private static func columnConsoleCard(system: PresetSystem, layout: GBCardLayout,
                                          columnWidth: CGFloat?, gameFrame: CGImage?,
                                          info: GameInfo, variant: DressVariant) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: system, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))

        if let gameFrame {
            let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
            ctx.saveGState()
            UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
            game.draw(in: layout.screen)
            ctx.restoreGState()
        }

        // The info block is NARROWED to the column between the two groups of
        // controls, and placed vertically exactly where every other card places
        // it. These cards' controls fill the whole band below the screen, so the
        // block has to be kept out of them -- but that is a WIDTH problem: at
        // the full width of the card the game's name printed straight across the
        // pad. The column comes from the LAYOUT, so the two agree by
        // construction rather than by two sets of matching numbers, and `topY`
        // is left to `drawGBInfoBlock`'s own default so the block sits on the
        // same line as the Classic card's instead of 25 points below it (device
        // note, 2026-08-27).
        // Dark ink on a pale shell, light ink on a dark one.
        if variant.bodyColor(for: system).rpLuminance > 0.5 {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            maxWidth: columnWidth)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55),
                            maxWidth: columnWidth)
        }

        ctx.restoreGState()

        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: system).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }

    // MARK: - NDS console card (Nostalgia)

    /// The NDS Nostalgia card: the NDS console dress fills the square. The stacked dual-screen image
    /// (256×384) sits in ONE combined screen rect at the standard size (same height as the GBA card,
    /// ratio intact), with the shared components — game name / play time / crown / Pro-member row —
    /// below it, and the NDS set around: D-pad, A/B/X/Y, L/R, SELECT/START, MIC, the "light" + two
    /// speakers, and the brand above the screen. The NDS body is light grey, so the info block uses
    /// the default dark ink (like GB/GBC). Card edge = the NDS screen surround (#777777). First
    /// dynamic cut: positions live in GBCardLayout.nds + NintendoDSSkin.cardMode, tuned on device.
    static func ndsConsoleCard(gameFrame: CGImage?, gameAspect: CGFloat, info: GameInfo,
                               separatedScreens: Bool = false,
                               variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)

        let layout = GBCardLayout.nds(side: cardW, gameNativeSize: CGSize(width: gameAspect, height: 1),
                                      separatedScreens: separatedScreens)
        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: .nds, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()

        console.draw(in: CGRect(origin: .zero, size: size))   // body + dress fill the card

        if let gameFrame {
            if layout.ndsScreens.count == 2 {
                // Screenshot card: the two screens were split + placed by GBCardLayout.nds (the
                // surround rim follows each via NintendoDSSkin.drawScreenOutlines). Draw the top half
                // of the stacked frame into the upper rect and the bottom half into the lower rect.
                let upper = layout.ndsScreens[0], lower = layout.ndsScreens[1]
                let H = gameFrame.height
                let topHalf = gameFrame.cropping(to: CGRect(x: 0, y: 0, width: gameFrame.width, height: H / 2))
                let bottomHalf = gameFrame.cropping(to: CGRect(x: 0, y: H / 2, width: gameFrame.width, height: H - H / 2))
                func drawScreen(_ cg: CGImage?, into rect: CGRect) {
                    guard let cg else { return }
                    let img = cleanGameImage(cg, target: rect.size, filter: info.filter)
                    ctx.saveGState()
                    UIBezierPath(roundedRect: rect, cornerRadius: 6).addClip()
                    img.draw(in: rect)
                    ctx.restoreGState()
                }
                drawScreen(topHalf, into: upper)
                drawScreen(bottomHalf, into: lower)
            } else {
                // Combined-screen path (NDS clip chrome / fallback): the stacked frame in one rect.
                let game = cleanGameImage(gameFrame, target: layout.screen.size, filter: info.filter,
                                      pixelGrid: info.filterPixelGrid)
                ctx.saveGState()
                UIBezierPath(roundedRect: layout.screen, cornerRadius: 6).addClip()
                game.draw(in: layout.screen)
                ctx.restoreGState()
            }
        }

        // Info ink follows the body: dark on the light Nostalgia grey (like GB/GBC), the light set
        // on a dark body (Retro Pal / a dark custom). The separated screenshot card splits the info:
        // the game name becomes the 5th element of the centred components row, and the play-time /
        // crown / Pro-member line sits between the bottom rail and the lower screen. The combined /
        // clip card keeps the standard stacked block.
        let lightBody = variant.bodyColor(for: .nds).rpLuminance > 0.5
        if layout.ndsScreens.count == 2 {
            // Anchors mirror GBCardLayout.nds (separated path): row centred on the card; bottom rail
            // at rowCentre + lh/2 + spacerL/4.
            let k = layout.deviceScale
            let lh = ControlElement.btnL.defaultNDSPortraitSize.height * k
            let lw = ControlElement.btnL.defaultNDSPortraitSize.width * k
            let micw = ControlElement.btnMic.defaultNDSPortraitSize.width * k
            let spacerL = max(0, (layout.screen.minX - lw - micw) / 3)
            let rowCenterY = cardH / 2
            let bottomRailY = rowCenterY + lh / 2 + spacerL / 4
            drawNDSSeparatedInfo(in: ctx, cardW: cardW, info: info, rowCenterY: rowCenterY,
                                 componentsLineHeight: lh, bottomRailY: bottomRailY,
                                 lowerScreenTop: layout.ndsScreens[1].minY,
                                 titleColor: lightBody ? UIColor(white: 0.12, alpha: 0.92) : .white,
                                 mutedColor: lightBody ? UIColor(white: 0.12, alpha: 0.75)
                                                       : UIColor.white.withAlphaComponent(0.55))
        } else if lightBody {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info)
        } else {
            drawGBInfoBlock(in: ctx, cardW: cardW, screen: layout.screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }

        ctx.restoreGState()

        // Card edge = the dress's structure ink (#777777 for the built-ins; derived from the body
        // for a custom skin), the bezel framing the whole card.
        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .nds).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result
    }

    // MARK: - 3DS console card

    /// Which part of the 3DS's composed picture (400 x 480) each screen is, in its pixels: the top
    /// screen the upper half, the bottom (touch) screen 320 wide, centred, in the lower half. The
    /// card crops the lower one to it (his precision, 2026-10-21: the lower screen at its own ratio,
    /// the black either side of it left out), in the screenshot, the exported clip and its preview.
    static func n3dsScreenCrops(frameWidth W: Int, frameHeight H: Int) -> (top: CGRect, bottom: CGRect) {
        let w = CGFloat(W), h = CGFloat(H)
        let bottomW = w * 320 / 400
        return (CGRect(x: 0, y: 0, width: w, height: h / 2),
                CGRect(x: (w - bottomW) / 2, y: h / 2, width: bottomW, height: h - h / 2))
    }

    /// THE 3DS CARD (his ask, 2026-10-21): the DS's separated card (`ndsConsoleCard`) but for its
    /// own pieces (`GBCardLayout.n3ds`): the game's two screens cut to their own sizes
    /// (`n3dsScreenCrops`), the title on the components row and the play line under the bottom
    /// rail, as the DS card lays them.
    static func n3dsConsoleCard(gameFrame: CGImage?, info: GameInfo,
                                variant: DressVariant = .nostalgia) -> UIImage? {
        let cardW: CGFloat = 1080, cardH: CGFloat = 1080
        let cardCorner: CGFloat = 48
        let size = CGSize(width: cardW, height: cardH)
        let layout = GBCardLayout.n3ds(side: cardW)
        let console = GBConsoleCardView.image(layout: layout, side: cardW, system: .n3ds, variant: variant)

        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        UIColor.black.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: cardCorner).addClip()
        console.draw(in: CGRect(origin: .zero, size: size))

        if let gameFrame, layout.ndsScreens.count == 2 {
            let crops = n3dsScreenCrops(frameWidth: gameFrame.width, frameHeight: gameFrame.height)
            for (crop, rect) in [(crops.top, layout.ndsScreens[0]), (crops.bottom, layout.ndsScreens[1])] {
                guard let cg = gameFrame.cropping(to: crop.integral) else { continue }
                let img = cleanGameImage(cg, target: rect.size, filter: info.filter)
                ctx.saveGState()
                UIBezierPath(roundedRect: rect, cornerRadius: 6).addClip()
                img.draw(in: rect)
                ctx.restoreGState()
            }
        }

        let lightBody = variant.bodyColor(for: .n3ds).rpLuminance > 0.5
        if let rowCenterY = layout.ctrRowCenterY, let bottomRailY = layout.ctrBottomRailY,
           layout.ndsScreens.count == 2 {
            drawNDSSeparatedInfo(in: ctx, cardW: cardW, info: info, rowCenterY: rowCenterY,
                                 componentsLineHeight: ControlElement.btnL.defaultNDSPortraitSize.height * layout.deviceScale,
                                 bottomRailY: bottomRailY, lowerScreenTop: layout.ndsScreens[1].minY,
                                 titleColor: lightBody ? UIColor(white: 0.12, alpha: 0.92) : .white,
                                 mutedColor: lightBody ? UIColor(white: 0.12, alpha: 0.75)
                                                       : UIColor.white.withAlphaComponent(0.55))
        }
        ctx.restoreGState()

        let inset: CGFloat = 2
        let edgeRect = CGRect(x: inset, y: inset, width: cardW - inset * 2, height: cardH - inset * 2)
        let edgePath = UIBezierPath(roundedRect: edgeRect, cornerRadius: cardCorner - inset)
        variant.cardEdgeColor(for: .n3ds).setStroke()
        edgePath.lineWidth = 3
        edgePath.stroke()

        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result
    }

    /// Game name + the play-time / crown / "Pro member" line, at the SAME size and position as the
    /// standard card (computed off the screen rect the same way). Colours default to the dark ink
    /// that reads on the light DMG-grey GB/GBC body; a dark-bodied console (GBA) passes the standard
    /// card's light palette (white title, gold play time, muted-white label). The crown stays metal.
    ///
    /// `topY` and `maxWidth` override the two things the block normally derives
    /// from the screen. The PlayStation card needs both: its controls fill three
    /// rows under the picture, so "below the screen" is inside the pad, and the
    /// column it actually has is the gap between the cross and the diamond
    /// rather than the whole card. Both default to the old behaviour, so every
    /// other card is byte-identical.
    /// Where the info block under the picture ENDS with a full-size title
    /// (36pt, the size a short name keeps): the stat line's bottom. The same
    /// arithmetic as `drawGBInfoBlock`, kept beside it. A console card that
    /// hangs a control under the block (the Nintendo 64's START) reads this,
    /// since its console is drawn once per layout rather than once per game,
    /// and a long name, whose title shrinks, only moves the block up.
    static func infoBlockNominalBottom(screen: CGRect) -> CGFloat {
        let bezelPadding: CGFloat = 8
        return screen.maxY + bezelPadding + 32
            + UIFont.systemFont(ofSize: 36, weight: .bold).lineHeight + 8
            + ("0" as NSString).size(withAttributes: [
                .font: UIFont.systemFont(ofSize: 28, weight: .medium)]).height
    }

    private static func drawGBInfoBlock(in ctx: CGContext, cardW: CGFloat, screen: CGRect, info: GameInfo,
                                        titleColor: UIColor = UIColor(white: 0.12, alpha: 0.92),
                                        playTimeColor: UIColor = UIColor(white: 0.12, alpha: 0.75),
                                        labelColor: UIColor = UIColor(white: 0.12, alpha: 0.75),
                                        topY: CGFloat? = nil, maxWidth: CGFloat? = nil) {
        let sidePadding: CGFloat = 60
        let bezelPadding: CGFloat = 8

        // Same cursor as the standard card: below the framed screen.
        var cursorY = topY ?? (screen.maxY + bezelPadding + 32)
        cursorY += drawFittedTitle(info.name, cardW: cardW, y: cursorY,
                                   maxWidth: maxWidth ?? (cardW - sidePadding * 2),
                                   color: titleColor) + 8

        drawStatLine(in: ctx, cardW: cardW, y: cursorY, info: info,
                     statColor: playTimeColor, labelColor: labelColor)
    }

    /// NDS SEPARATED screenshot card only. The standard stacked info block is split in two:
    /// - the game name becomes the "5th component" of the centred components row — centred
    ///   horizontally (unchanged), centred vertically on the row, sized so its line height matches
    ///   the components line height;
    /// - the play-time / crown / Pro-member line is centred horizontally (unchanged) and vertically
    ///   in the gap between the bottom rail and the lower screen, shrunk to fit that gap if needed.
    /// Ink colours follow the body (dark on the light Nostalgia grey, light on a dark custom body).
    /// The shared `drawGBInfoBlock` is left untouched so the Classic, GB/GBC, GBA and NDS-clip
    /// cards are unaffected.
    private static func drawNDSSeparatedInfo(in ctx: CGContext, cardW: CGFloat, info: GameInfo,
                                             rowCenterY: CGFloat, componentsLineHeight: CGFloat,
                                             bottomRailY: CGFloat, lowerScreenTop: CGFloat,
                                             titleColor: UIColor = UIColor(white: 0.12, alpha: 0.92),
                                             mutedColor: UIColor = UIColor(white: 0.12, alpha: 0.75)) {
        let sidePadding: CGFloat = 60
        let dark = titleColor
        let darkMuted = mutedColor

        // --- Game name: line height == components line height, then shrink to fit the width. -------
        let maxWidth = cardW - sidePadding * 2
        let probe = UIFont.systemFont(ofSize: 100, weight: .bold)
        let lhPerPoint = probe.lineHeight / 100
        var titlePt = max(8, componentsLineHeight / max(lhPerPoint, 0.01))
        let title = info.name as NSString
        while titlePt > 8,
              title.size(withAttributes: [.font: UIFont.systemFont(ofSize: titlePt, weight: .bold)]).width > maxWidth {
            titlePt -= 1
        }
        let titleFont = UIFont.systemFont(ofSize: titlePt, weight: .bold)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingTail
        title.draw(in: CGRect(x: (cardW - maxWidth) / 2, y: rowCenterY - titleFont.lineHeight / 2,
                              width: maxWidth, height: titleFont.lineHeight),
                   withAttributes: [.font: titleFont, .foregroundColor: dark, .paragraphStyle: para])

        // --- Stat / crown / Pro-member line: fit the gap below the bottom rail. --------------------
        // Delegated to the shared drawStatLine (same math, scaled font), which
        // also brings the RA points/star/"Completed" variant to the NDS card.
        let gap = max(1, lowerScreenTop - bottomRailY)
        let centerY = (bottomRailY + lowerScreenTop) / 2
        let basePt: CGFloat = 28
        let baseLH = UIFont.systemFont(ofSize: basePt, weight: .medium).lineHeight
        let ptFontSize = baseLH > gap * 0.9 ? basePt * (gap * 0.9 / baseLH) : basePt

        let statLH = UIFont.systemFont(ofSize: ptFontSize, weight: .medium).lineHeight
        drawStatLine(in: ctx, cardW: cardW, y: centerY - statLH / 2, info: info,
                     statColor: darkMuted, labelColor: darkMuted, fontSize: ptFontSize)
    }

    /// The shared info block (game name + play-time / crown / "Pro member") rendered onto a
    /// transparent card-size image with the light palette (white title, gold play time, muted-white
    /// label). The SwiftUI clip Classic preview overlays this so its block is byte-identical — size,
    /// position and colour — to the CG screenshot card and the baked export (all four go through
    /// `drawGBInfoBlock`). Position is the standard cursor (screen.maxY + 8 + 32).
    static func classicInfoImage(side: CGFloat, screen: CGRect, info: GameInfo) -> UIImage? {
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1; fmt.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { rctx in
            drawGBInfoBlock(in: rctx.cgContext, cardW: side, screen: screen, info: info,
                            titleColor: .white, playTimeColor: gold,
                            labelColor: UIColor.white.withAlphaComponent(0.55))
        }
    }

    /// mGBA frames are RGBX (no real alpha). Redraw opaque at the target size with the SAME
    /// premultiplied-RGBA conversion the standard card uses, so the screen renders with correct
    /// colours (the earlier noneSkipLast path drew black). With a filter, the offscreen
    /// filter pass produces the RGBA output directly AT the target size — the card's game
    /// frame then mirrors the live screen (filters are display-space, so they must be
    /// applied at the drawn size, not the native frame).
    static func cleanGameImage(_ cg: CGImage, target: CGSize,
                               filter: VideoFilter = .none, pixelGrid: CGSize? = nil) -> UIImage {
        let w = max(1, Int(target.width.rounded())), h = max(1, Int(target.height.rounded()))
        if filter != .none,
           let filtered = VideoFilterRenderer.apply(filter, to: cg,
                                                    targetSize: CGSize(width: w, height: h),
                                                    pixelGrid: pixelGrid),
           filtered !== cg {
            return UIImage(cgImage: filtered)
        }
        if let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                             bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            c.interpolationQuality = .none
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            if let out = c.makeImage() { return UIImage(cgImage: out) }
        }
        return UIImage(cgImage: cg)
    }
}
