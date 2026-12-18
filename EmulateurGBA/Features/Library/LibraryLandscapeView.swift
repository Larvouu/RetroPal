//
//  LibraryLandscapeView.swift
//  EmulateurGBA
//
//  The library in landscape: one line of covers with the selected game in the
//  centre of the screen, the way a console home screen presents its games.
//
//  Portrait keeps its List by default. Since 2026-09-07 the same view also
//  serves a phone held UPRIGHT when the player picks one of the looks from the
//  palette button beside the library's plus (`upright: true`): the same bar
//  in two rows, then a HERO, the last game played with its cover, its two
//  stats, Play and (i), then the library's own List at its usual density on
//  glass rows (handed in by the library as `uprightList`). A rack standing on
//  end was tried first the same day and dropped: portrait is where a game is
//  FOUND, and one readable cover in place of six readable rows was a step
//  back. Every look takes it upright, Classic included since 2026-10-28
//  (it was the system's own List until then). An iPad shows this surface
//  either way up already. The view's own state (the selected game, a drag
//  in progress) starts fresh on every rotation, and the chosen game is
//  re-found from its stored path.
//
//  Three things are deliberate:
//
//  - The line does NOT scroll freely. A drag moves it under the finger, and a
//    release always lands on a notch: one game exactly centred. The arithmetic
//    (which notch, from where, with what fling) lives in
//    `LibraryCarouselGeometry`, a pure value, so the tests can pin it without
//    a phone. iOS 17's paging scroll targets are not available at iOS 16, so
//    the gesture is ours.
//  - Tapping a cover SELECTS it (the line moves to centre it). Playing is the
//    Play button under the line, which opens the same slot choice Game
//    Details offers, and the (i) beside it opens Game Details itself. Two
//    taps to the slot you want, exactly as in portrait.
//  - Safe areas are ignored on purpose (decided on device, 2026-09-04): the surface is
//    edge to edge, and the top bar and the ends of the line may sit behind
//    the Dynamic Island.
//
//  Colours: the surface is always dark, whatever the system appearance, so the
//  white type and the glow read the same everywhere. The two brand hues are
//  the GBA body purple (#7558EB, the app's own console dress) and a saturated
//  light blue (#6FD3FF) chosen against it; the website's near-white paper blue
//  would not glow on a dark ground.
//

import SwiftUI
import UIKit
import CoreData

// MARK: - Geometry (pure, tested)

/// The maths of the carousel, kept free of views so `LibraryCarouselGeometryTests`
/// can pin it. Offsets are in points of FINGER TRAVEL, measured from the
/// position where the FIRST item sits centred: index 0 is offset 0, and every
/// further item is one `stride` to the left (a more negative offset).
///
/// The line is a CD rack (decided on device, 2026-09-04): the centred cover faces the
/// player, its first neighbours sit one `stride` away turned towards it, and
/// every cover beyond is stacked `stackStride` further, still turned, so a
/// dozen covers fit where five did flat. Where a cover stands, how far it is
/// turned and how big it is are all functions of its DISTANCE from the
/// centre, in notches, which is continuous during a drag.
struct LibraryCarouselGeometry: Equatable {
    /// Side of one square tile, at rest.
    let itemSide: CGFloat
    /// Number of items in the line.
    let count: Int

    /// Finger travel per notch, and the distance from the centred cover to
    /// the centre of its first neighbour. Close to a side: the centred cover
    /// stands apart, its neighbours a little away from it (decided on device,
    /// 2026-09-04, third review: 0.95).
    var stride: CGFloat { itemSide * 0.95 }
    /// Distance between two stacked covers beyond the first neighbour. A
    /// cover turned by the stack angle shows about cos(58°) of its width, so
    /// at 0.4 the stacked covers overlap a little, like boxes in a rack
    /// (third device review, 2026-09-04).
    var stackStride: CGFloat { itemSide * 0.4 }
    /// The turn of a stacked cover, in degrees, applied with the sign of the
    /// cover's side. ⚠ NEGATIVE, and the sign was settled on the device, not
    /// on paper (decided on device, 2026-09-04): the first cut derived +58 from Core
    /// Animation's Y rotation and the covers turned the wrong way on the
    /// phone. One constant, so the sign is one edit.
    static let stackAngle: Double = -58
    /// How much the centred cover grows.
    static let selectedScale: CGFloat = 1.15

    /// Keeps an index inside the line. An empty line answers 0 so callers can
    /// index nothing safely.
    func clamp(_ index: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    /// The offset that centres `index`.
    func offset(forIndex index: Int) -> CGFloat {
        -CGFloat(clamp(index)) * stride
    }

    /// The offset of the first notch (index 0) and of the last one, the two
    /// bounds a drag is rubber-banded against.
    var maxOffset: CGFloat { 0 }
    var minOffset: CGFloat { offset(forIndex: max(count - 1, 0)) }

    /// Where the centre is, in notches, for any offset: 1.5 means half way
    /// between the second and third items.
    func progress(forOffset offset: CGFloat) -> CGFloat {
        guard stride > 0 else { return 0 }
        return -offset / stride
    }

    /// The item nearest the centre for any offset, clamped to the line. This
    /// is what the finger "feels" during a drag (the haptic tick fires when it
    /// changes) and what the selection ring follows live.
    func nearestIndex(forOffset offset: CGFloat) -> Int {
        guard count > 0, stride > 0 else { return 0 }
        return clamp(Int(progress(forOffset: offset).rounded()))
    }

    /// Where a release lands. `projectedOffset` is where the drag would stop on
    /// its own (SwiftUI's `predictedEndTranslation`, applied to the offset), so
    /// a flick carries past the item under the finger and a slow release does
    /// not. The landing is then snapped to the nearest notch, and never more
    /// than `maxFlingItems` past the item the finger released on: a hard flick
    /// steps a few games, it does not throw the line to its end.
    func targetIndex(releasedAt offset: CGFloat,
                     projectedOffset: CGFloat,
                     maxFlingItems: Int = 3) -> Int {
        guard count > 0, stride > 0 else { return 0 }
        let from = nearestIndex(forOffset: offset)
        let projected = Int(progress(forOffset: projectedOffset).rounded())
        let bounded = min(max(projected, from - maxFlingItems), from + maxFlingItems)
        return clamp(bounded)
    }

    /// The drag translation to apply for a raw finger translation, damped
    /// once the line is pulled past either end so the ends feel like ends.
    /// `base` is the resting offset the drag started from.
    func rubberBandedTranslation(_ translation: CGFloat, base: CGFloat,
                                 resistance: CGFloat = 0.35) -> CGFloat {
        let raw = base + translation
        if raw > maxOffset {
            return (maxOffset - base) + (raw - maxOffset) * resistance
        }
        if raw < minOffset {
            return (minOffset - base) + (raw - minOffset) * resistance
        }
        return translation
    }

    /// Horizontal centre of a cover `distance` notches from the centre
    /// (negative on the left): one stride to the first neighbour, then one
    /// stack stride per cover.
    func x(forDistance distance: CGFloat) -> CGFloat {
        let away = abs(distance)
        let sign: CGFloat = distance < 0 ? -1 : 1
        if away <= 1 { return sign * away * stride }
        return sign * (stride + (away - 1) * stackStride)
    }

    /// The turn of a cover `distance` notches from the centre, in degrees:
    /// none at the centre, the full stack angle from the first neighbour on.
    func angle(forDistance distance: CGFloat) -> Double {
        Double(max(-1, min(1, distance))) * Self.stackAngle
    }

    /// The size of a cover `distance` notches from the centre: the selected
    /// scale at the centre, 1 from the first neighbour on.
    func scale(forDistance distance: CGFloat) -> CGFloat {
        1 + (Self.selectedScale - 1) * max(0, 1 - abs(distance))
    }

    /// Tiles further than this many notches from the centred one are not
    /// drawn (an empty place holds their spot), which keeps a large library
    /// from decoding every cover on rotation. Counted in stacked covers from
    /// the first neighbour to the screen's edge, plus two of margin.
    func visibleRadius(forWidth width: CGFloat) -> Int {
        guard stackStride > 0 else { return 1 }
        let beyondFirst = max(0, width / 2 - stride)
        return Int((beyondFirst / stackStride).rounded(.up)) + 2
    }
}

// MARK: - Theme and palette

/// The five looks of the landscape surfaces (decided on device, 2026-09-05): the
/// original purple and light blue, a near-black neutral, and three
/// variations that keep the same construction (a dark ground, two glows, a
/// two-colour accent on every button and ring) in other hues. Landscape
/// only: portrait is untouched by the choice. The names are proper names,
/// unlocalized like the console names, and are also the accessibility text.
enum LandscapeTheme: String, CaseIterable, Identifiable {
    /// The GBA body purple #7558EB and a saturated light blue #6FD3FF, the
    /// look the surfaces were designed in.
    case aurora
    /// Almost dark, neutral: greys, and glows kept faint on purpose.
    case graphite
    /// Rose and coral.
    case ember
    /// Green and light green.
    case meadow
    /// Orange and gold.
    case sunset
    /// A flat black ground with nothing moving on it, in both orientations
    /// (2026-10-07). Since 2026-10-28 everything else is the other looks'
    /// to the detail, upright as on its side; until then it was the system's
    /// own List upright, with its own bar, hero and cards. Its accents are
    /// Aurora's.
    case classic

    var id: String { rawValue }

    /// The five looks with a moving ground, in the picker's order; Classic
    /// has its own row above them.
    static var looks: [LandscapeTheme] { allCases.filter { $0 != .classic } }

    var isClassic: Bool { self == .classic }

    var name: String {
        switch self {
        case .aurora:   return "Aurora"
        case .graphite: return "Graphite"
        case .ember:    return "Ember"
        case .meadow:   return "Meadow"
        case .sunset:   return "Sunset"
        case .classic:  return NSLocalizedString("library.theme.classic", comment: "")
        }
    }

    /// The main accent: the ring, the first colour of every gradient, the
    /// first glow.
    var accentRGB: (r: Double, g: Double, b: Double) {
        switch self {
        case .aurora:   return (0.459, 0.345, 0.922)
        case .graphite: return (0.42, 0.44, 0.56)
        case .ember:    return (0.878, 0.290, 0.416)
        case .meadow:   return (0.184, 0.702, 0.416)
        case .sunset:   return (0.941, 0.478, 0.165)
        case .classic:  return (0.459, 0.345, 0.922)
        }
    }

    /// The light accent: the second colour of every gradient, the tint of
    /// the fields, the second glow.
    var highlightRGB: (r: Double, g: Double, b: Double) {
        switch self {
        case .aurora:   return (0.435, 0.827, 1.0)
        case .graphite: return (0.86, 0.87, 0.93)
        case .ember:    return (1.0, 0.620, 0.541)
        case .meadow:   return (0.718, 0.949, 0.478)
        case .sunset:   return (1.0, 0.820, 0.400)
        case .classic:  return (0.435, 0.827, 1.0)
        }
    }

    /// The ground everything sits on.
    var groundRGB: (r: Double, g: Double, b: Double) {
        switch self {
        case .aurora:   return (0.05, 0.04, 0.10)
        case .graphite: return (0.04, 0.04, 0.05)
        case .ember:    return (0.10, 0.03, 0.05)
        case .meadow:   return (0.03, 0.08, 0.05)
        case .sunset:   return (0.10, 0.05, 0.02)
        case .classic:  return (0, 0, 0)
        }
    }

    /// How strong the glows and the dust are, 1 for the coloured looks and
    /// low for the neutral one, which is meant to stay almost dark.
    var glow: Double {
        switch self {
        case .graphite: return 0.5
        case .classic:  return 0
        default:        return 1
        }
    }

    var accent: Color { Color(red: accentRGB.r, green: accentRGB.g, blue: accentRGB.b) }
    var highlight: Color { Color(red: highlightRGB.r, green: highlightRGB.g, blue: highlightRGB.b) }
    var ground: Color { Color(red: groundRGB.r, green: groundRGB.g, blue: groundRGB.b) }
    var accentUIColor: UIColor { UIColor(red: accentRGB.r, green: accentRGB.g, blue: accentRGB.b, alpha: 1) }
    var highlightUIColor: UIColor { UIColor(red: highlightRGB.r, green: highlightRGB.g, blue: highlightRGB.b, alpha: 1) }
}

/// The chosen theme, persisted, and the one object every landscape surface
/// observes so a change in the picker repaints them all at once.
///
/// The look is ONE value for both orientations: picking Ember upright makes
/// the landscape Ember too. Since 2026-10-07 that includes Classic, a look
/// on a flat black ground (and since 2026-10-28 the same surface as the
/// others upright too, where it had been the system's List); from 2026-09-07
/// until 10-07 it was a separate switch that only sent the upright phone
/// back to the List and left the landscape look as it was.
final class LandscapeThemeStore: ObservableObject {
    static let shared = LandscapeThemeStore()
    private static let key = "landscape.theme"
    /// The portrait-only Classic switch of 1.3.1 to 1.3.3. Read once, to move
    /// a player who had it on to the Classic look, then removed.
    private static let legacyClassicKey = "library.portrait.classic"
    private static let heroKey = "library.hero.shown"
    /// Stamped once the 1.3.1 default has been applied. **Every user, old or
    /// new, lands on Aurora upright at the first launch of 1.3.1** (2026-09-07):
    /// whatever a pre-release build had stored is replaced once, and from
    /// then on the choice is the player's. Bump the stamp to re-apply.
    private static let defaultStampKey = "library.look.defaultApplied"
    private static let defaultStamp = "1.3.1"

    @Published var theme: LandscapeTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: Self.key) }
    }

    /// Classic is the look on a flat black ground.
    var isClassic: Bool { theme.isClassic }

    /// Whether the upright library shows the last game played above its List.
    @Published var showsHero: Bool {
        didSet { UserDefaults.standard.set(showsHero, forKey: Self.heroKey) }
    }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: Self.defaultStampKey) != Self.defaultStamp {
            defaults.set(LandscapeTheme.aurora.rawValue, forKey: Self.key)
            defaults.removeObject(forKey: Self.legacyClassicKey)
            defaults.set(Self.defaultStamp, forKey: Self.defaultStampKey)
        }
        // A player who had the old switch on chose the List upright; Classic
        // is that choice now, in both orientations (2026-10-07). Once, then
        // the key is gone and the look is the only value.
        if defaults.object(forKey: Self.legacyClassicKey) != nil {
            if defaults.bool(forKey: Self.legacyClassicKey) {
                defaults.set(LandscapeTheme.classic.rawValue, forKey: Self.key)
            }
            defaults.removeObject(forKey: Self.legacyClassicKey)
        }
        theme = LandscapeTheme(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .aurora
        showsHero = defaults.object(forKey: Self.heroKey) as? Bool ?? true
    }
}

/// The current theme's colours, under the role names the surfaces use. Read
/// at render time; a surface that observes `LandscapeThemeStore` re-renders
/// when the theme changes and picks the new values up here.
enum LibraryLandscapePalette {
    private static var theme: LandscapeTheme { LandscapeThemeStore.shared.theme }

    /// The main accent (the purple of the original look).
    static var accent: Color { theme.accent }
    /// The light accent (the light blue of the original look).
    static var highlight: Color { theme.highlight }
    /// The ground everything sits on.
    static var ground: Color { theme.ground }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, highlight], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Chrome shared by the landscape surfaces

/// The controls of the landscape library and the landscape game page: glass
/// circles and glass capsules on the dark ground.
enum LandscapeChrome {
    /// The opacities of everything that sits on the ground, raised together
    /// on 2026-09-07: at 0.08 a card let a glow through and its grey type
    /// lost against it. One place, so the controls, the cards and the list
    /// rows always agree.
    static let glassFill: Double = 0.24
    static let glassStroke: Double = 0.30
    static let cardFill: Double = 0.18
    static let cardStroke: Double = 0.22
    /// The light black film between the ground and a page's content
    /// (2026-09-07): everywhere but the rack of covers, which carries its
    /// own contrast. Low on purpose; the cards do the rest.
    static let groundFilm: Double = 0.4

    /// A translucent fill, NOT a material. A material samples and blurs what
    /// is behind it on every frame the backdrop changes, and the ground here
    /// never stops moving, so six of them were six full backdrop blurs per
    /// frame: measurable heat on an iPhone 14 Pro (2026-09-04). A plain fill
    /// costs nothing.
    static func glass<S: InsettableShape>(_ shape: S) -> some View {
        shape
            .fill(Color.white.opacity(glassFill))
            .overlay(shape.strokeBorder(Color.white.opacity(glassStroke), lineWidth: 1))
    }

    /// A 40-point glass circle around one symbol.
    static func circle(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(glass(Circle()))
            .contentShape(Circle())
    }

    /// A bar button that stands out from the glass circles beside it, dressed
    /// like the Play button: the accent gradient and its glow. The import "+"
    /// wears it (asked 2026-09-27): adding a game is the one action on that
    /// row that matters more than the others.
    static func accentCircle(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(Circle().fill(LibraryLandscapePalette.accentGradient))
            .shadow(color: LibraryLandscapePalette.accent.opacity(0.55), radius: 10, y: 3)
            .contentShape(Circle())
    }

    /// The Library · Settings pill an iPad shows at the bottom of the library,
    /// of its welcome and of Settings, in BOTH orientations (decided on
    /// device, 2026-09-08). It mirrors the iPhone's upright tab bar, icon over
    /// label in a glass capsule, because the SYSTEM tab bar cannot be asked to
    /// sit there: since iPadOS 18 it stands at the top of the window, over the
    /// surface's own bar, and Apple gives no API to move it (the one private
    /// default that did, `UseFloatingTabBar`, stopped working in iOS 26.4). So
    /// the system tab bar stays hidden on the iPad surface and this pill takes
    /// the place the circles had; a phone on its side keeps the circles.
    /// Drawn as a bottom safe-area inset, so the content above makes room for
    /// it; it clears the home indicator by `insets.bottom`. Plain fills, no
    /// material, for the same reason as every other glass here.
    static func tabPill(selected: AppTab, insets: UIEdgeInsets,
                        onSelect: @escaping (AppTab) -> Void) -> some View {
        HStack(spacing: 4) {
            tabPillItem(systemName: "books.vertical",
                        title: NSLocalizedString("tab.library", comment: ""),
                        selected: selected == .library) { onSelect(.library) }
            tabPillItem(systemName: "gearshape",
                        title: NSLocalizedString("tab.settings", comment: ""),
                        selected: selected == .settings) { onSelect(.settings) }
        }
        .padding(4)
        .background(glass(Capsule()))
        .padding(.top, 10)
        .padding(.bottom, insets.bottom + 10)
    }

    /// One item of the pill: the symbol over its name, the chosen one on a
    /// lighter capsule. The item grows with its name (rule 8: a long
    /// language widens the primitive, the name is never cut).
    private static func tabPillItem(systemName: String, title: String,
                                    selected: Bool, action: @escaping () -> Void) -> some View {
        FocusableButton(shape: .capsule, action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemName)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(.white.opacity(selected ? 1 : 0.72))
            .padding(.horizontal, 14)
            .frame(minWidth: 104)
            .frame(height: 50)
            .background(Capsule().fill(Color.white.opacity(selected ? 0.18 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// A glass card: an optional small uppercase title, then the content.
    static func card<Content: View>(_ title: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(cardFill))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(cardStroke), lineWidth: 1)
        )
    }

    /// The key window's safe-area insets, read from UIKit. A landscape
    /// surface ignores the safe area to run edge to edge, and a
    /// `GeometryReader` inside such a view reports the insets it ignores as
    /// zero (found on an iPhone 14 Pro, 2026-09-04: the screenshot sat behind
    /// the Dynamic Island). The window still knows them; in landscape both
    /// sides carry the island's inset.
    static var windowSafeAreaInsets: UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return window?.safeAreaInsets ?? .zero
    }

    /// The insets a surface lays out against: the shell's measured ones
    /// (`\.surfaceSafeAreaInsets`, which a debug gallery overrides per tile
    /// when it renders an iPad on a phone), the key window's where no shell
    /// is above.
    static func insets(_ surface: UIEdgeInsets?) -> UIEdgeInsets {
        surface ?? windowSafeAreaInsets
    }

    /// The gap above the bar. A phone on its side shows no status bar and
    /// keeps its 26 points; an iPad shows one in both orientations, and so
    /// does an upright phone, so the bar clears it by ten points.
    static func barTopPadding(tablet: Bool, upright: Bool = false, insets: UIEdgeInsets) -> CGFloat {
        tablet || upright ? insets.top + 10 : 26
    }

    /// The gap under a bottom-corner circle. On an iPad it clears the home
    /// indicator; a phone on its side keeps its 14.
    static func cornerBottomPadding(tablet: Bool, insets: UIEdgeInsets) -> CGFloat {
        tablet ? insets.bottom + 8 : 14
    }

    /// A List on an iPad is capped to this and centred (2026-09-05): a
    /// settings row stretched across 1376 points puts its toggle a hand's
    /// width from its label.
    static let tabletListMaxWidth: CGFloat = 760

    /// Whether a two-column page stacks its columns (decided on device,
    /// 2026-09-05): an upright iPad puts the left column above the right one
    /// in a single scroll; on its side, and on every phone, the two stand
    /// side by side.
    static func isStacked(tablet: Bool, size: CGSize) -> Bool {
        tablet && size.height > size.width
    }
}

/// The scaffold's answer to `isStacked`, for a list page that has no window
/// geometry of its own (the controller remap reads it).
private struct LandscapeStackedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var landscapeStacked: Bool {
        get { self[LandscapeStackedKey.self] }
        set { self[LandscapeStackedKey.self] = newValue }
    }
}

// MARK: - A list on its side

/// Set by `LandscapeListScaffold` on the list it hosts. `landscapeGlassRow()`
/// reads it, so a section marked once sits on glass in landscape and keeps
/// the system row background in portrait, with no state in the page.
private struct LandscapeGlassRowsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var landscapeGlassRows: Bool {
        get { self[LandscapeGlassRowsKey.self] }
        set { self[LandscapeGlassRowsKey.self] = newValue }
    }
}

private struct LandscapeGlassRowModifier: ViewModifier {
    @Environment(\.landscapeGlassRows) private var glass

    func body(content: Content) -> some View {
        content.listRowBackground(glass ? Color.white.opacity(LandscapeChrome.cardFill) : nil)
    }
}

extension View {
    /// On a section (or one row): glass in landscape under a
    /// `LandscapeListScaffold`, the system background everywhere else. A row
    /// that sets its own background keeps it.
    func landscapeGlassRow() -> some View {
        modifier(LandscapeGlassRowModifier())
    }
}

/// A pushed list page, or a sheet's form, on its side: the ground, a bar of
/// our own (the way back or a Cancel, the title, the controller badge), then
/// the list itself with its scroll background hidden and its marked sections
/// on glass, inside the safe area. Hides the system bars in landscape. The
/// list is the content and is passed through untouched; only its chrome
/// changes, the same way Settings was done.
struct LandscapeListScaffold<Content: View>: View {
    enum Leading {
        case back, cancel, none

        /// Whether the page has a way back, which B then takes. Spelled out
        /// rather than `!= .none`, which Swift can read as Optional's `.none`.
        var hasWayBack: Bool {
            switch self {
            case .back, .cancel: return true
            case .none: return false
            }
        }
    }

    let title: String
    var leading: Leading = .back
    @ViewBuilder let content: () -> Content
    /// Observed so a theme change repaints this surface.
    @ObservedObject private var themeStore = LandscapeThemeStore.shared

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// An iPad window: the list is capped to a readable width.
    @TabletSurface private var isTablet
    @Environment(\.surfaceSafeAreaInsets) private var surfaceInsets
    /// The iPhone Duo window, nil on every other device (review 2026-11-27).
    @Environment(\.duoWindow) private var duoWindow

    var body: some View {
        let insets = LandscapeChrome.insets(surfaceInsets)
        return GeometryReader { geo in
        ZStack {
            LibraryLandscapeBackground(isPaused: reduceMotion, dimmed: true)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    switch leading {
                    case .back:
                        FocusableButton(shape: .capsule) {
                            dismiss()
                        } label: {
                            LandscapeChrome.circle(systemName: "chevron.left")
                        }
                        .accessibilityLabel(NSLocalizedString("tab.settings", comment: ""))
                    case .cancel:
                        FocusableButton(shape: .capsule) {
                            dismiss()
                        } label: {
                            Text(NSLocalizedString("common.cancel", comment: ""))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .frame(height: 40)
                                .background(LandscapeChrome.glass(Capsule()))
                        }
                    case .none:
                        EmptyView()
                    }
                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    ControllerStatusBadge(tint: .white)
                }
                .frame(height: 40)
                .padding(.horizontal, 24)
                .duoBarClearsStatusColumn(duoWindow, insets: insets)
                .padding(.top, LandscapeChrome.barTopPadding(tablet: isTablet, insets: insets))
                content()
                    .scrollContentBackground(.hidden)
                    .environment(\.landscapeGlassRows, true)
                    .environment(\.landscapeStacked, LandscapeChrome.isStacked(tablet: isTablet, size: geo.size))
                    .frame(maxWidth: isTablet ? LandscapeChrome.tabletListMaxWidth : .infinity)
                    .padding(.leading, insets.left)
                    .padding(.trailing, insets.right)
            }
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        // B does what the leading button does (`ControllerNavigator`).
        .modifier(ScaffoldBack(enabled: leading.hasWayBack, back: { dismiss() }))
    }
}

/// B on a page with a way back (`controllerBack`), and nothing on a root page.
struct ScaffoldBack: ViewModifier {
    let enabled: Bool
    let back: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.controllerBack(back)
        } else {
            content
        }
    }
}

/// Whether an upright page shows the chosen look (2026-09-07): not a
/// landscape surface. That is a phone upright, or an iPad window narrowed to
/// a phone's width (windowed, Stage Manager): until 2026-09-08 the narrow
/// window kept the List whatever the look, which read on the device as a
/// forced Classic. Every look counts, Classic included since 2026-10-28 (it
/// used to keep the system's own pages upright). Read at render time by the
/// recipe below; a page that needs the fact for its own decisions reads it
/// the same way.
enum UprightLook {
    static func isActive(isLandscape: Bool) -> Bool {
        !isLandscape
    }
}

/// The upright phone in a chosen look, applied to a page's List or Form
/// where it stands (2026-09-07). Unlike the iPad, NOTHING moves: the page
/// keeps its layout, its system bars and its links; only the ground under it
/// and the dress of its content change. The scroll background goes so the
/// moving ground shows, the marked sections sit on glass (the same flag the
/// landscape scaffold sets, so `landscapeGlassRow()` answers both), the
/// subtree renders dark, and the bars take the dark scheme so their type
/// reads on the ground. On the landscape surface (a phone on its side, an
/// iPad window wide enough to be one), the page is returned untouched.
private struct UprightLookModifier: ViewModifier {
    /// Pauses the ground (the library's tab while another shows).
    let isActive: Bool
    /// The tint of the page's plain buttons and links in the look, nil for
    /// the system's. The game page passes white: the default blue does not
    /// read on the purple ground (2026-09-07).
    let tint: Color?
    @LandscapeSurface private var isLandscape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Observed so a change of look repaints the page.
    @ObservedObject private var store = LandscapeThemeStore.shared

    func body(content: Content) -> some View {
        if UprightLook.isActive(isLandscape: isLandscape) {
            content
                .scrollContentBackground(.hidden)
                .background(LibraryLandscapeBackground(isPaused: !isActive || reduceMotion, dimmed: true))
                .environment(\.landscapeGlassRows, true)
                .environment(\.colorScheme, .dark)
                .tint(tint)
                .toolbarColorScheme(.dark, for: .navigationBar)
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        } else {
            content
        }
    }
}

extension View {
    /// The upright look on a page's List or Form (see `UprightLookModifier`).
    func uprightLook(isActive: Bool = true, tint: Color? = nil) -> some View {
        modifier(UprightLookModifier(isActive: isActive, tint: tint))
    }
}

/// The two-line switch a list page makes: the scaffold on its side, the
/// list as it always was upright, in the chosen look if there is one. Wraps
/// the list where it stands, so the page keeps its title, its modifiers and
/// its sheets untouched.
struct LandscapeListSwitch<Content: View>: View {
    let title: String
    var leading: LandscapeListScaffold<Content>.Leading = .back
    @ViewBuilder let content: () -> Content

    /// A phone on its side, or an iPad window (see `LandscapeSurface`).
    @LandscapeSurface private var isLandscape
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if isLandscape {
            LandscapeListScaffold(title: title, leading: leading, content: content)
        } else {
            content()
                .uprightLook()
                // Upright the system bar's back button leads; B does the same.
                .modifier(ScaffoldBack(enabled: leading.hasWayBack, back: { dismiss() }))
        }
    }
}

// MARK: - The welcome, on its side

/// The library's import call to action. Import is a FREE action, not a Pro
/// feature: purple-dominant so it never pattern-matches to the app's gold
/// "Pro" signal; a 1pt gold hairline at 40 % opacity warms the edge just
/// enough to keep the brand identity. Shared by the upright welcome and the
/// one on its side.
struct LibraryImportCTA: View {
    let action: () -> Void
    /// A shorter button, for a phone on its side whose welcome needs the room.
    var compact: Bool = false

    var body: some View {
        FocusableButton(shape: .rounded(14), isDefault: true, action: action) {
            Label(NSLocalizedString("library.empty.button", comment: ""), systemImage: "plus")
                .font(.headline)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, compact ? 10 : 14)
                .background(
                    LinearGradient(
                        colors: [
                            Color(red: 0.45, green: 0.2, blue: 0.85),
                            Color(red: 0.55, green: 0.3, blue: 1.0)
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            Color(red: 1.0, green: 0.84, blue: 0.35).opacity(0.4),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color(red: 0.45, green: 0.2, blue: 0.85).opacity(0.3), radius: 10)
        }
    }
}

/// Step text with an optional %@ placeholder replaced inline by the same SF
/// Symbol that backs the import button, so "Tap %@ to add a game file" shows
/// the actual plus rather than a plain "+" character.
struct LibraryStepLabel: View {
    let text: String
    /// The plus symbol's colour: the accent upright, the sky blue on the
    /// dark ground.
    var symbolTint: Color = .accentColor

    var body: some View {
        if text.contains("%@") {
            let parts = text.components(separatedBy: "%@")
            let before = parts.first ?? ""
            let after = parts.dropFirst().joined(separator: "%@")
            Text(before)
                + Text(Image(systemName: "plus"))
                    .foregroundColor(symbolTint)
                    .fontWeight(.semibold)
                + Text(after)
        } else {
            Text(text)
        }
    }
}

/// The welcome screen on its side (the library with no game yet): the
/// library's ground and bar, the pitch on the left (headline, one line, the
/// eight consoles) and the three steps, the call to action and the two notes
/// on the right. Same strings, same order as the upright welcome.
struct LibraryEmptyLandscapeView: View {
    /// An upright phone (2026-09-07, every look since 2026-10-28): the pitch
    /// above the steps as on an iPad, the bar under the status bar, the
    /// palette in the bar so the look can be chosen from here too.
    var upright: Bool = false
    let isActive: Bool
    let onImport: () -> Void
    let onSettings: () -> Void
    /// Observed so a theme change repaints this surface.
    @ObservedObject private var themeStore = LandscapeThemeStore.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// An iPad window: the two columns are capped and centred, and the
    /// Library · Settings pill stands at the bottom instead of the Settings
    /// circle (2026-09-08, see `LandscapeChrome.tabPill`).
    @TabletSurface private var isTablet
    @Environment(\.surfaceSafeAreaInsets) private var surfaceInsets
    @State private var showThemePicker = false
    /// The supported formats, from the link under the first step (2026-10-31).
    @State private var showFormats = false
    /// The iPhone Duo window, nil on every other device (his review, 2026-11-27).
    @Environment(\.duoWindow) private var duoWindow

    /// The Duo's outer screen upright: the welcome fills the width up to the
    /// status column and fits the screen, the Library · Settings bar is ours.
    private var duoOuterUpright: Bool { upright && duoWindow?.screen == .outer }
    /// The Duo's outer screen on its side: the Settings circle stands in the
    /// status column, centred, clear of the camera.
    private var duoOuterWide: Bool { !upright && !isTablet && duoWindow?.screen == .outer }
    /// The Duo's inner screen on its side: the two columns of a phone on its
    /// side, the iPad's pill kept.
    private var duoInnerWide: Bool { duoWindow?.isInnerWide == true }

    var body: some View {
        let insets = LandscapeChrome.insets(surfaceInsets)
        return GeometryReader { geo in
        ZStack {
            LibraryLandscapeBackground(isPaused: !isActive || reduceMotion, dimmed: upright)

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Spacer(minLength: 8)
                    ControllerStatusBadge(tint: .white)
                    FocusableButton(shape: .capsule) {
                        Haptics.tap()
                        showThemePicker = true
                    } label: {
                        LandscapeChrome.circle(systemName: "paintpalette")
                    }
                    .accessibilityLabel(themeStore.theme.name)
                    FocusableButton(shape: .capsule, action: onImport) {
                        LandscapeChrome.accentCircle(systemName: "plus")
                    }
                    .accessibilityLabel(NSLocalizedString("guide.importRom.title", comment: ""))
                }
                .frame(height: 40)
                .padding(.horizontal, 24)
                // The Duo's inner screen on its side: clear of the time and
                // the Wi-Fi, which stand in the status column at the right.
                .padding(.trailing, duoInnerWide ? insets.right : 0)
                .padding(.top, LandscapeChrome.barTopPadding(tablet: isTablet, upright: upright, insets: insets))

                Group {
                    if duoOuterUpright {
                        duoOuterUprightFits
                    } else if (isTablet || upright) && !duoInnerWide {
                        // An iPad, either way up (decided on device, 2026-09-05): the
                        // pitch above the steps as the upright phone shows them, the
                        // whole block centred vertically when it fits the window,
                        // one scroll when it does not.
                        ViewThatFits(in: .vertical) {
                            VStack(spacing: 24) {
                                pitchColumn
                                stepsColumn
                            }
                            .frame(maxWidth: 620)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                            // A tighter step before the scroll, so a smaller phone
                            // still shows the whole welcome at once (2026-10-09).
                            VStack(spacing: 12) {
                                pitchColumn
                                stepsColumn
                            }
                            .frame(maxWidth: 620)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: 24) {
                                    pitchColumn
                                    stepsColumn
                                }
                                .frame(maxWidth: 620)
                                .frame(maxWidth: .infinity)
                                // Room under the last note for the Settings circle.
                                .padding(.bottom, 56)
                            }
                        }
                    } else {
                        // A phone on its side (2026-10-31): the whole welcome at
                        // once. The right column held the steps, the button and
                        // both notes, about 400 points on a 14 Pro against the
                        // 290 the band has, so everything under "Add a game" was
                        // below the fold. The layouts below are tried in turn
                        // and the first that fits is shown: the notes split
                        // between the columns, then tighter type, then the legal
                        // note beside the consoles (where the Settings circle
                        // stands over the right column's foot, the SE), then the
                        // consoles on one moving line. Only if none fits does it
                        // scroll. Nothing is cut (rule 8).
                        let cornerRoom: CGFloat = duoOuterWide ? 0 : (insets.right < 44 ? 40 : 0)
                        ViewThatFits(in: .vertical) {
                            phoneColumns(compact: false, legalLeft: false, oneLine: false, cornerRoom: cornerRoom)
                            phoneColumns(compact: true, legalLeft: false, oneLine: false, cornerRoom: cornerRoom)
                            phoneColumns(compact: true, legalLeft: true, oneLine: false, cornerRoom: cornerRoom)
                            phoneColumns(compact: true, legalLeft: true, oneLine: true, cornerRoom: cornerRoom)
                            HStack(alignment: .center, spacing: 24) {
                                pitchColumn
                                    .frame(maxWidth: .infinity)
                                ScrollView(.vertical, showsIndicators: false) {
                                    stepsColumn
                                        // Room under the last note for the Settings circle.
                                        .padding(.bottom, 56)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        // On an iPad the pair is capped and centred; a phone fills the width.
                        .frame(maxWidth: isTablet ? 960 : .infinity)
                    }
                }
                .padding(.leading, 24 + insets.left)
                // Upright the page keeps the side insets already (it ignores
                // the top only); on the Duo's outer screen that side inset is
                // the 84-point status column, and adding it again left the
                // welcome a third narrower than the screen (review 2026-11-27).
                .padding(.trailing, 24 + (duoOuterUpright ? 0 : insets.right))
                .padding(.top, 12)
                .padding(.bottom, 22)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isTablet {
                    LandscapeChrome.tabPill(selected: .library, insets: insets) { tab in
                        if tab == .settings { onSettings() }
                    }
                }
            }

            if duoOuterWide {
                // The Duo's outer screen on its side (review 2026-11-27): the
                // corner was under the camera; the circle stands in the status
                // column, the camera's side, centred.
                let onLeft = DuoChrome.columnOnLeft(insets)
                FocusableButton(shape: .capsule, action: onSettings) {
                    LandscapeChrome.circle(systemName: "gearshape")
                }
                .accessibilityLabel(NSLocalizedString("tab.settings", comment: ""))
                .padding(onLeft ? .leading : .trailing, DuoChrome.columnInset(.outer) - 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: onLeft ? .leading : .trailing)
            } else if !upright && !isTablet {
                FocusableButton(shape: .capsule, action: onSettings) {
                    LandscapeChrome.circle(systemName: "gearshape")
                }
                .accessibilityLabel(NSLocalizedString("tab.settings", comment: ""))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 20)
                .padding(.bottom, LandscapeChrome.cornerBottomPadding(tablet: isTablet, insets: insets))
            }

            if showThemePicker {
                LandscapeThemePicker(upright: upright, onClose: { showThemePicker = false })
            }
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(edges: upright ? .top : .all)
        .duoRail(duoOuterUpright ? duoWindow : nil, selected: .library) { tab in
            if tab == .settings { onSettings() }
        }
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showFormats) { GameFormatsSheet() }
    }

    /// The welcome on the Duo's outer screen upright (review 2026-11-27): the
    /// whole of it on one screen, the call to action included. The iPhone's
    /// two spacings first, then tighter type and spacing, then the consoles
    /// on one moving line, and only then a scroll. Nothing is cut (rule 8).
    private var duoOuterUprightFits: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 24) {
                pitchColumn
                stepsColumn
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            VStack(spacing: 12) {
                pitchColumn
                stepsColumn
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            VStack(spacing: 10) {
                pitchContent(compact: true)
                compactStepsColumn
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            VStack(spacing: 10) {
                pitchContent(compact: true, oneLine: true)
                compactStepsColumn
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    pitchColumn
                    stepsColumn
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The steps column in its tighter type, for the Duo's outer screen.
    private var compactStepsColumn: some View {
        VStack(spacing: 8) {
            stepsCard(compact: true)
            LibraryImportCTA(action: onImport, compact: true)
            romHint(compact: true)
            legalNote
        }
    }

    /// The welcome on a phone on its side, in one of its fits (see `body`):
    /// the pitch and the free-games hint on the left, the steps and the
    /// button on the right, the legal note under the button or, when the
    /// right column needs the room, under the hint.
    private func phoneColumns(compact: Bool, legalLeft: Bool, oneLine: Bool, cornerRoom: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(spacing: compact ? 10 : 14) {
                pitchContent(compact: compact, oneLine: oneLine)
                romHint(compact: compact)
                if legalLeft { legalNote }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: compact ? 8 : 12) {
                stepsCard(compact: compact)
                LibraryImportCTA(action: onImport, compact: compact)
                if !legalLeft { legalNote }
            }
            // Clear of the Settings circle where it stands over this column.
            .padding(.bottom, cornerRoom)
            .frame(maxWidth: .infinity)
        }
    }

    /// The headline, the one line and every console, in one strip.
    private var pitchColumn: some View {
        pitchContent(compact: false)
    }

    private func pitchContent(compact: Bool, oneLine: Bool = false) -> some View {
        VStack(spacing: compact ? 10 : 14) {
            Text(NSLocalizedString("library.empty.title", comment: ""))
                .font(.title2.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(DeviceWording.string("library.empty.subtitle"))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ConsoleIconRow(isActive: isActive, singleLine: oneLine)
                .padding(.horizontal, 8)
                .padding(.top, compact ? 0 : 4)
        }
    }

    /// The three steps, the call to action and the two notes (upright and
    /// on an iPad; a phone on its side splits them, see `body`).
    private var stepsColumn: some View {
        VStack(spacing: 12) {
            stepsCard(compact: false)
            LibraryImportCTA(action: onImport)
            romHint(compact: false)
            legalNote
        }
    }

    /// The three steps, with the formats link under the first one: the step
    /// says how a game reaches the device, the link says which files are
    /// games (2026-10-31, the list had grown past readable inside the step).
    private func stepsCard(compact: Bool) -> some View {
        LandscapeChrome.card(nil) {
            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                stepRow(1, DeviceWording.string("library.empty.step1"), compact: compact)
                GameFormatsLink(tint: LibraryLandscapePalette.highlight) { showFormats = true }
                    .padding(.leading, compact ? 22 : 28)
                    .padding(.vertical, -4)
                stepRow(2, NSLocalizedString("library.empty.step2", comment: ""), compact: compact)
                stepRow(3, NSLocalizedString("library.empty.step3", comment: ""), compact: compact)
            }
        }
    }

    private func romHint(compact: Bool) -> some View {
        Text(NSLocalizedString("library.empty.romHint", comment: ""))
            .font(compact ? .caption2 : .caption)
            .foregroundStyle(.white.opacity(0.78))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var legalNote: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundColor(.orange.opacity(0.85))
            Text(NSLocalizedString("library.empty.legal", comment: ""))
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.12))
        )
    }

    private func stepRow(_ num: Int, _ text: String, compact: Bool = false) -> some View {
        HStack(alignment: .top, spacing: compact ? 10 : 12) {
            Text("\(num)")
                .font((compact ? Font.footnote : Font.subheadline).bold())
                .foregroundStyle(.white)
                .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                .background(Color.white.opacity(0.15))
                .clipShape(Circle())
            LibraryStepLabel(text: text, symbolTint: LibraryLandscapePalette.highlight)
                .font(compact ? .footnote : .subheadline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - The view

/// What the upright surface hands the library's List to show (2026-10-07).
/// The hero is the List's FIRST ROW since that day, not a card fixed above
/// it: scrolling down to look for a game takes the hero away with the rows,
/// and the List gets the whole height under the bar.
struct LibraryUprightListContent {
    /// The hero, nil when it is switched off or no game matches.
    let hero: AnyView?
    /// False when the hero IS the library (a single game): its row is not
    /// repeated under it.
    let showsGames: Bool
}

struct LibraryLandscapeView: View {
    /// An upright phone in a chosen look (2026-09-07): the bar in two rows
    /// under the status bar, then `uprightList`, hero first, down to the tab
    /// bar, which stays (portrait keeps its navigation model, Settings is a
    /// tab, so no Settings circle here). Everything else is the landscape
    /// surface as it is.
    var upright: Bool = false
    /// The library's List, at its own density, for the upright surface. The
    /// library builds it because the rows are its own (their navigation link,
    /// their swipe to delete, the rename); this view only dresses the page,
    /// and hands it the hero to put at its top.
    var uprightList: ((LibraryUprightListContent) -> AnyView)? = nil
    /// How many games the library holds in all, before the search and the
    /// console filter (2026-09-07): with exactly ONE, the upright hero is the
    /// whole page and the List under it is not shown, so a player who has
    /// just imported his first game sees that game once, as the hero, and
    /// not again as the only row. Nil (the debug gallery) reads `games.count`.
    var libraryCount: Int? = nil
    /// The games, ALREADY in the library's sort order and search-filtered:
    /// this view shows a line, it does not decide what is on it.
    let games: [GameEntity]
    /// A skeleton tile leads the line while an import runs.
    let isImporting: Bool
    @Binding var sortOrder: LibraryView.SortOrder
    /// The console the "By console" sort narrows to, "" for all of them
    /// (2026-09-07); `consoles` are the ones the library holds, in order.
    @Binding var consoleFilter: String
    let consoles: [String]
    @Binding var searchText: String
    /// Whether the top bar offers the Retro story card and the RetroAchievements
    /// entry (the portrait cards' conditions, decided by the library).
    let showsStats: Bool
    let showsRA: Bool
    /// False while another tab is showing, which pauses the background.
    let isActive: Bool
    /// slot nil = start from the title screen; otherwise the slot to load.
    let onPlay: (GameEntity, Int?) -> Void
    let onOpenDetails: (GameEntity) -> Void
    let onRename: (GameEntity) -> Void
    let onDelete: (GameEntity) -> Void
    let onImport: () -> Void
    let onStats: () -> Void
    let onRA: () -> Void
    let onSettings: () -> Void
    /// The year in review brought to the front (2026-10-28): above the rack
    /// on its side; upright the library puts it in its List, above the hero.
    var spotlight: AnyView? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// An iPad window: larger tiles, a wider search field, a bar that clears
    /// the status bar, and the Library · Settings pill at the bottom instead
    /// of the Settings circle (2026-09-08, see `LandscapeChrome.tabPill`).
    @TabletSurface private var isTablet
    @Environment(\.surfaceSafeAreaInsets) private var surfaceInsets
    /// The iPhone Duo window, nil on every other device (his review, 2026-11-27).
    @Environment(\.duoWindow) private var duoWindow

    /// The Duo's outer screen upright: the bar's first row moves into the
    /// status column under the time and the Wi-Fi, and the Library · Settings
    /// bar is ours, at the column's foot.
    private var duoOuterUpright: Bool { upright && duoWindow?.screen == .outer }
    /// The Duo's outer screen on its side: Settings centred between (i) and
    /// the edge; with the camera at the top left, sort under the camera.
    private var duoOuterWide: Bool { !upright && duoWindow?.screen == .outer && duoWindow?.isWide == true }
    /// The Duo's inner screen on its side: smaller covers, the bar's circles
    /// and Settings in the status column, no pill (a phone on its side's way).
    private var duoInnerWide: Bool { !upright && duoWindow?.isInnerWide == true }

    @State private var selectedIndex = 0
    /// Observed so a theme change repaints this surface.
    @ObservedObject private var themeStore = LandscapeThemeStore.shared
    /// The selected GAME, beside its index. The line re-sorts under the
    /// player's feet: Play stamps the game as last played before the cover
    /// opens, and under the default sort that moves it to the front, so the
    /// index the finger chose now names its neighbour. The identity is what
    /// was chosen; the index is re-found from it whenever the line changes.
    @State private var selectedID: String?
    /// The chosen game's stored path, kept across rotations and app kills
    /// (decided on device, 2026-09-05): under any sort but last-played, the game a
    /// player keeps coming back to would otherwise have to be scrolled to on
    /// every launch. The path is the identity that survives a reinstall of
    /// the store; the object id does not.
    @AppStorage("library.landscape.selectedGame") private var storedSelection: String = ""
    /// The finger's contribution while a drag is in progress, zero at rest.
    @State private var dragOffset: CGFloat = 0
    /// The notch last announced by a haptic tick during the current drag.
    @State private var tickedIndex: Int?
    @State private var playMenu: LibraryPlayMenuModel?
    @State private var showThemePicker = false
    @State private var showSortPicker = false
    @State private var saveTick = 0

    private let selectionHaptic = UISelectionFeedbackGenerator()

    /// One entry per tile: the skeleton first while importing, then the games.
    private struct Item: Identifiable {
        let id: String
        let game: GameEntity?
    }

    private var items: [Item] {
        var list: [Item] = []
        if isImporting { list.append(Item(id: "importing", game: nil)) }
        for game in games {
            list.append(Item(id: game.objectID.uriRepresentation().absoluteString, game: game))
        }
        return list
    }

    /// The line's identities in order, the value the re-sort watcher keys on.
    private var itemIDs: [String] { items.map(\.id) }

    /// Re-finds the chosen game after the line changed under it (a re-sort,
    /// a deletion, an import landing in front). Gone: the nearest index stays.
    private func realignSelection(to ids: [String]) {
        if let selectedID, let found = ids.firstIndex(of: selectedID) {
            selectedIndex = found
        } else {
            selectedIndex = min(selectedIndex, max(ids.count - 1, 0))
            selectedID = ids.indices.contains(selectedIndex) ? ids[selectedIndex] : nil
        }
    }

    private var selectedGame: GameEntity? {
        let list = items
        guard list.indices.contains(selectedIndex) else { return nil }
        return list[selectedIndex].game
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // The Duo's inner screen on its side takes covers a fifth smaller
            // (review 2026-11-27); every other window is unchanged.
            let side = (isTablet ? Self.tabletTileSide(for: size) : Self.tileSide(forHeight: size.height))
                * (duoInnerWide ? 0.8 : 1)
            let geometry = LibraryCarouselGeometry(itemSide: side, count: items.count)
            // The library ignores the insets on a phone on its side on
            // purpose (header); an iPad shows a status bar in both
            // orientations and an upright phone shows one too, and the bar
            // clears it.
            let insets = LandscapeChrome.insets(surfaceInsets)
            ZStack {
                LibraryLandscapeBackground(isPaused: !isActive || reduceMotion, dimmed: upright)

                // Left and right run edge to edge; top and bottom keep a
                // margin (decided on device, 2026-09-04). The line, the caption and the
                // buttons share what is left between the two spacers. Upright,
                // the hero and the List take the height under the bar, and
                // the bottom is the tab bar's (the safe area is kept there).
                VStack(spacing: 0) {
                    if upright {
                        Group {
                            if duoOuterUpright { duoOuterUprightTopBar } else { uprightTopBar }
                        }
                            .padding(.horizontal, 24)
                            .padding(.top, LandscapeChrome.barTopPadding(tablet: isTablet, upright: true, insets: insets))
                        // The bar has no bottom padding of its own (two 40-point
                        // rows in a 90-point frame); the List starts one gap
                        // under it, hero or not, and the hero scrolls inside it
                        // (2026-10-07).
                        if let uprightList {
                            uprightList(uprightListContent)
                                .padding(.top, Self.uprightGap)
                        } else {
                            if themeStore.showsHero {
                                uprightHero
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, Self.uprightGap)
                            }
                            Spacer(minLength: 0)
                        }
                    } else {
                        topBar
                            .padding(.horizontal, 24)
                            // The Duo's inner screen on its side: the bar stops
                            // at the status column, where its circles stand.
                            .padding(.trailing, duoInnerWide ? insets.right : 0)
                            .padding(.top, LandscapeChrome.barTopPadding(tablet: isTablet, insets: insets))
                        if let spotlight {
                            spotlight
                                .frame(maxWidth: 560)
                                .padding(.horizontal, 24)
                                .padding(.top, 8)
                        }
                        Spacer(minLength: 6)
                        carousel(geometry: geometry, width: size.width,
                                 height: side * LibraryCarouselGeometry.selectedScale + 8)
                        caption
                            .frame(height: 44)
                            .padding(.horizontal, 24)
                            .padding(.top, 8)
                        // Settings stands at the right end of this row, level with
                        // Play and (i) and under the bar's plus (2026-09-07). The row
                        // spans the width so the overlay's trailing edge is the
                        // screen's, 24 points in like the bar's.
                        Group {
                            if duoOuterWide {
                                // The Duo's outer screen on its side (review
                                // 2026-11-27): Settings level with Play and
                                // (i), centred between (i) and the screen's edge.
                                HStack(spacing: 0) {
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                    actionRow.fixedSize()
                                    settingsButton.frame(maxWidth: .infinity)
                                }
                            } else {
                                actionRow
                                    .frame(maxWidth: .infinity)
                                    .overlay(alignment: .trailing) {
                                        // An iPad has the pill at the bottom for
                                        // that (2026-09-08); the Duo's inner
                                        // screen on its side, the status column.
                                        if !isTablet {
                                            settingsButton.padding(.trailing, 24)
                                        }
                                    }
                            }
                        }
                            .padding(.top, 6)
                        Spacer(minLength: 6)
                    }
                }
                .padding(.bottom, upright ? 0 : 22)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if isTablet && !duoInnerWide {
                        LandscapeChrome.tabPill(selected: .library, insets: insets) { tab in
                            if tab == .settings { onSettings() }
                        }
                    }
                }

                if let duoWindow, duoOuterUpright || duoInnerWide {
                    // The status column under the time and the Wi-Fi (review
                    // 2026-11-27). Upright: the plus, sort, RetroAchievements,
                    // the story, the looks. On its side: the plus,
                    // RetroAchievements, the story, the looks, then Settings.
                    DuoChrome.column {
                        importButton
                        if duoOuterUpright { sortButton }
                        raButton
                        statsButton
                        themeButton
                        if duoInnerWide { settingsButton }
                    }
                    .padding(.top, DuoChrome.columnFirstY(duoWindow.screen) - 20)
                    .padding(.trailing, DuoChrome.columnInset(duoWindow.screen) - 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    // Measured from the window's edge: upright the surface
                    // keeps its side insets, and the column IS that inset.
                    .ignoresSafeArea()
                }
                if duoOuterWide && DuoChrome.columnOnLeft(insets) {
                    // The camera at the top left: sort comes down under it, the
                    // rest of the bar stays where it is (its place is kept empty).
                    sortButton
                        .padding(.top, DuoChrome.belowCameraY - 20)
                        .padding(.leading, DuoChrome.columnInset(.outer) - 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                if let playMenu {
                    LibraryPlayMenu(model: playMenu,
                                    onPick: { slot in pick(slot: slot, for: playMenu.game) },
                                    onClose: { self.playMenu = nil })
                }
                if showThemePicker {
                    LandscapeThemePicker(upright: upright, onClose: { showThemePicker = false })
                }
                if showSortPicker {
                    LibrarySortPicker(upright: upright, sortOrder: $sortOrder, consoleFilter: $consoleFilter,
                                      consoles: consoles, onClose: { showSortPicker = false })
                }
            }
            .frame(width: size.width, height: size.height)
        }
        // Upright the bottom edge is the tab bar's and is kept, so the List
        // scrolls clear of it; on its side the surface runs edge to edge.
        .ignoresSafeArea(edges: upright ? .top : .all)
        .duoRail(duoOuterUpright ? duoWindow : nil, placement: .foot, selected: .library) { tab in
            if tab == .settings { onSettings() }
        }
        // Scoped to this subtree, NOT `preferredColorScheme`, which would
        // reach the whole window and darken Settings and Game Details too:
        // the materials and the system controls here read as dark whatever
        // the phone's appearance, because the ground under them always is.
        .environment(\.colorScheme, .dark)
        .onChange(of: sortOrder) { _ in
            selectedIndex = 0
            selectedID = itemIDs.first
            dragOffset = 0
        }
        .onChange(of: consoleFilter) { _ in
            selectedIndex = 0
            selectedID = itemIDs.first
            dragOffset = 0
        }
        .onChange(of: itemIDs) { ids in
            realignSelection(to: ids)
        }
        .onAppear {
            guard selectedID == nil else { return }
            let list = items
            // Under the last-played sort the chosen game IS the game played
            // last, whichever orientation played it: the first of the line,
            // which is also the upright hero's game. The stored path serves
            // the OTHER sorts only, as its note always said; reading it here
            // too made the rack open on a cover picked another day while the
            // hero showed the game played this morning (2026-09-07).
            if sortOrder == .lastPlayed {
                selectedID = list.first?.id
            } else if !storedSelection.isEmpty,
               let index = list.firstIndex(where: { $0.game?.romFilePath == storedSelection }) {
                selectedIndex = index
                selectedID = list[index].id
            } else {
                selectedID = list.first?.id
            }
        }
        .onChange(of: selectedID) { id in
            guard let id, let path = items.first(where: { $0.id == id })?.game?.romFilePath else { return }
            storedSelection = path
        }
        .onReceive(NotificationCenter.default.publisher(for: .saveStatesDidChange)) { _ in
            saveTick &+= 1
        }
        // The library's default cover was switched, or an image it needs landed.
        .onReceive(NotificationCenter.default.publisher(for: BoxArtManager.LibraryCoverSource.didChange)) { _ in
            saveTick &+= 1
        }
    }

    /// The tile side from the screen height: everything else on the surface
    /// (the two margins, top bar, caption, buttons, the spacers' minimum)
    /// takes a fixed 210 points, and the centred tile grows by the selected
    /// scale, so this is what is left. Capped so a Pro Max does not turn a
    /// cover into a poster; floored so a search with the keyboard up still
    /// draws something. A quarter smaller than the first cut, to buy the
    /// margins (decided on device, 2026-09-04).
    static func tileSide(forHeight height: CGFloat) -> CGFloat {
        let available = (height - 210) / LibraryCarouselGeometry.selectedScale
        // The 0.9 is the second review's "ten percent smaller", applied after
        // the bounds so both ends move with it.
        return min(max(available, 100), 165) * 0.9
    }

    /// The tile side on an iPad (2026-09-05), from BOTH sides of the window:
    /// the height as on a phone, with a taller chrome budget for the bar's
    /// status-bar clearance, and the width too, because an upright iPad mini
    /// is 744 points wide and a rack of 300-point covers would show one and
    /// two halves. The cap nearly doubles the phone's: a 148-point cover on a
    /// 1376-point window is a stamp.
    static let tabletTileCap: CGFloat = 300
    static func tabletTileSide(for size: CGSize) -> CGFloat {
        let byHeight = (size.height - 260) / LibraryCarouselGeometry.selectedScale
        let byWidth = size.width / 3.2
        return min(max(min(byHeight, byWidth), 160), tabletTileCap)
    }

    // MARK: Top bar

    /// The bar on an upright phone: the same controls in two rows, because
    /// a 390-point width does not hold a sort circle, a search field and five
    /// circles. Sort at the left and the palette, the story card,
    /// RetroAchievements and the plus at the right on the first line, as the
    /// List's own bar has them; the search field on the second line, at the
    /// left, with the controller badge at its right (2026-09-07).
    private var uprightTopBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                sortButton
                Spacer(minLength: 8)
                barTrailingButtons
            }
            HStack(spacing: 10) {
                searchField
                    .frame(minWidth: Self.searchMinWidth, maxWidth: 300)
                Spacer(minLength: 8)
                // The badge is served first (it picks the largest of its forms
                // that fits), the search field keeps at least its minimum.
                ControllerStatusBadge(tint: .white)
                    .layoutPriority(1)
            }
        }
        .frame(height: 90)
    }

    /// The upright bar on the Duo's outer screen (review 2026-11-27): the
    /// search field and the controller badge only; the first row's circles
    /// stand in the status column (see `body`).
    private var duoOuterUprightTopBar: some View {
        HStack(spacing: 10) {
            searchField
                .frame(minWidth: Self.searchMinWidth, maxWidth: 300)
            Spacer(minLength: 8)
            ControllerStatusBadge(tint: .white)
                .layoutPriority(1)
        }
        .frame(height: 40)
    }

    /// Opens the sort panel (2026-09-07). A system menu with the console
    /// submenu grew taller than a phone on its side and was pushed back up by
    /// the system after opening, a visible jump; the panel lays itself out
    /// for the screen instead, and can show the consoles' drawings and a
    /// highlighted row, which a menu cannot.
    private var sortButton: some View {
        FocusableButton(shape: .capsule) {
            Haptics.tap()
            showSortPicker = true
        } label: {
            if sortOrder == .byConsole && !consoleFilter.isEmpty {
                // One console shown (his ask, 2026-12-07): its drawing first,
                // the sort arrows small under it, so "only DS games" reads at
                // a glance. Every other order keeps the plain circle.
                VStack(spacing: 1) {
                    ConsoleMark(systemType: consoleFilter, width: 26, height: 17)
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 40, height: 40)
                .background(LandscapeChrome.glass(Circle()))
                .contentShape(Circle())
            } else {
                LandscapeChrome.circle(systemName: "arrow.up.arrow.down")
            }
        }
        .accessibilityLabel(sortOrder == .byConsole && !consoleFilter.isEmpty
            ? "\(sortOrder.displayName), \(SystemColor.name(consoleFilter))"
            : sortOrder.displayName)
    }

    /// The look of every landscape surface, chosen here, left of the Retro
    /// story card (decided on device, 2026-09-05); then the card, the trophy and the plus.
    @ViewBuilder
    private var barTrailingButtons: some View {
        themeButton
        statsButton
        raButton
        importButton
    }

    private var themeButton: some View {
        FocusableButton(shape: .capsule) {
            Haptics.tap()
            showThemePicker = true
        } label: {
            LandscapeChrome.circle(systemName: "paintpalette")
        }
        .accessibilityLabel(themeStore.theme.name)
    }

    @ViewBuilder
    private var statsButton: some View {
        if showsStats {
            FocusableButton(shape: .capsule, action: onStats) { LandscapeChrome.circle(systemName: "chart.bar.xaxis") }
                .accessibilityLabel(NSLocalizedString("story.title", comment: ""))
        }
    }

    @ViewBuilder
    private var raButton: some View {
        if showsRA {
            FocusableButton(shape: .capsule, action: onRA) { LandscapeChrome.circle(systemName: "trophy") }
                .accessibilityLabel("RetroAchievements")
        }
    }

    private var importButton: some View {
        FocusableButton(shape: .capsule, action: onImport) { LandscapeChrome.accentCircle(systemName: "plus") }
            .accessibilityLabel(NSLocalizedString("guide.importRom.title", comment: ""))
    }

    /// The narrowest the search field gets beside several controllers' badge:
    /// room for its glass, the magnifier and a few letters of the query.
    static let searchMinWidth: CGFloat = 140

    private var topBar: some View {
        HStack(spacing: 10) {
            if duoOuterWide && DuoChrome.columnOnLeft(LandscapeChrome.insets(surfaceInsets)) {
                // Under the camera, sort stands lower (see `body`); its place
                // is kept so nothing else on the bar moves.
                Color.clear.frame(width: 40, height: 40)
            } else {
                sortButton
            }

            searchField
                .frame(minWidth: Self.searchMinWidth, maxWidth: isTablet ? 360 : 300)

            if duoInnerWide {
                // The Duo's inner screen on its side (review 2026-11-27): the
                // badge right of the search field; the circles are in the
                // status column.
                ControllerStatusBadge(tint: .white)
                    .layoutPriority(1)
                Spacer(minLength: 8)
            } else {
                Spacer(minLength: 8)

                // Served first, like the upright bar's (see there).
                ControllerStatusBadge(tint: .white)
                    .layoutPriority(1)

                barTrailingButtons
            }
        }
        .frame(height: 40)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.85))
            TextField(NSLocalizedString("library.search", comment: ""), text: $searchText)
                .foregroundStyle(.white)
                .tint(LibraryLandscapePalette.highlight)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.78))
                }
                .accessibilityLabel(NSLocalizedString("common.cancel", comment: ""))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(LandscapeChrome.glass(Capsule()))
    }


    // MARK: The line

    private func carousel(geometry: LibraryCarouselGeometry, width: CGFloat, height: CGFloat) -> some View {
        let base = geometry.offset(forIndex: selectedIndex)
        let offset = base + dragOffset
        let progress = geometry.progress(forOffset: offset)
        let live = geometry.nearestIndex(forOffset: offset)
        let radius = geometry.visibleRadius(forWidth: width)
        let list = items

        // Every cover is placed from its distance to the centre, so the
        // rack re-shapes continuously under the finger; the modifiers are
        // all animatable, so the spring to a notch moves, turns and scales
        // each cover along the way. Nearer covers draw above further ones.
        return ZStack {
            // The selected cover's glow, as ONE layer that never moves: a
            // blurred gradient square at the centre, behind everything. A
            // shadow on the cover itself was re-rendered on every frame of
            // the spring, and on a 3D-transformed layer at that; this is
            // rasterised once and composited.
            RoundedRectangle(cornerRadius: geometry.itemSide * 0.11, style: .continuous)
                .fill(LibraryLandscapePalette.accentGradient)
                .frame(width: geometry.itemSide * LibraryCarouselGeometry.selectedScale,
                       height: geometry.itemSide * LibraryCarouselGeometry.selectedScale)
                .blur(radius: 22)
                // No glow under Classic: its ground is plain black (2026-10-07).
                .opacity(list.isEmpty || themeStore.theme.isClassic ? 0 : 0.6)
                .zIndex(-1000)
                .allowsHitTesting(false)
            // The rack is ONE stop for a controller, at the centred cover
            // (`ControllerNavigator`): left and right turn the rack as a swipe
            // would, A plays the centred game as Play does, and the highlight
            // leaves the rack only past its first or last cover.
            if selectedGame != nil {
                let centred = geometry.itemSide * LibraryCarouselGeometry.selectedScale
                Color.clear
                    .frame(width: centred, height: centred)
                    .controllerFocusable(shape: .rounded(geometry.itemSide * 0.11 * LibraryCarouselGeometry.selectedScale),
                                         isDefault: true,
                                         onMove: { direction in
                                             switch direction {
                                             case .left where selectedIndex > 0:
                                                 select(selectedIndex - 1)
                                                 return true
                                             case .right where selectedIndex < list.count - 1:
                                                 select(selectedIndex + 1)
                                                 return true
                                             default:
                                                 return false
                                             }
                                         },
                                         action: {
                                             if let game = selectedGame { playTapped(game) }
                                         })
                    .allowsHitTesting(false)
                    .zIndex(-999)
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                if abs(index - live) <= radius {
                    let distance = CGFloat(index) - progress
                    tile(item, index: index, side: geometry.itemSide, isSelected: index == live)
                        .scaleEffect(geometry.scale(forDistance: distance))
                        .rotation3DEffect(.degrees(geometry.angle(forDistance: distance)),
                                          axis: (x: 0, y: 1, z: 0),
                                          perspective: 0.7)
                        .offset(x: geometry.x(forDistance: distance))
                        .zIndex(Double(-abs(distance)))
                }
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .local)
                .onChanged { value in
                    if playMenu != nil || showThemePicker || showSortPicker { return }
                    dragOffset = geometry.rubberBandedTranslation(value.translation.width, base: base)
                    let under = geometry.nearestIndex(forOffset: base + dragOffset)
                    if under != tickedIndex {
                        tickedIndex = under
                        selectionHaptic.selectionChanged()
                    }
                }
                .onEnded { value in
                    if playMenu != nil || showThemePicker || showSortPicker { return }
                    let released = base + value.translation.width
                    let projected = base + value.predictedEndTranslation.width
                    let target = geometry.targetIndex(releasedAt: released, projectedOffset: projected)
                    tickedIndex = nil
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                        selectedIndex = target
                        selectedID = list.indices.contains(target) ? list[target].id : nil
                        dragOffset = 0
                    }
                }
        )
    }

    // MARK: The hero (upright)

    /// The gap between the upright bar and the List.
    static let uprightGap: CGFloat = 14

    /// The hero and the games, as the library's List takes them.
    private var uprightListContent: LibraryUprightListContent {
        // Borderless: in a List row, plain buttons answer a tap anywhere in
        // the row, so Play and (i) would both fire (2026-10-07).
        let hero: AnyView? = themeStore.showsHero && heroGame != nil
            ? AnyView(uprightHero.buttonStyle(.borderless))
            : nil
        return LibraryUprightListContent(hero: hero, showsGames: showsUprightGames)
    }

    /// Whether the games show under the hero: always, except when the hero
    /// is on and the whole library is that one game. While an import runs
    /// they come back whatever the count, for the skeleton row: that row is
    /// the upright surface's only sign of the wait, and hidden with the
    /// games a second game imported into a library of one showed nothing
    /// until it appeared (2026-09-08).
    private var showsUprightGames: Bool {
        guard themeStore.showsHero, heroGame != nil else { return true }
        if isImporting { return true }
        return (libraryCount ?? games.count) != 1
    }

    private var heroGame: GameEntity? { LibraryHeroCard.game(in: games) }

    /// The hero in this surface's glass (`LibraryHeroCard`): the same Play the
    /// line offers (the slot choice when a save exists), the same (i).
    @ViewBuilder
    private var uprightHero: some View {
        if let game = heroGame {
            LibraryHeroCard(game: game, saveTick: saveTick,
                            onOpenDetails: { onOpenDetails(game) },
                            onPlay: { playTapped(game) },
                            onRename: { onRename(game) },
                            onDelete: { onDelete(game) })
        }
    }

    @ViewBuilder
    private func tile(_ item: Item, index: Int, side: CGFloat, isSelected: Bool) -> some View {
        if let game = item.game {
            LibraryLandscapeTile(game: game, side: side, isSelected: isSelected, saveTick: saveTick)
                .onTapGesture { select(index) }
                .contextMenu {
                    Button {
                        onRename(game)
                    } label: {
                        Label(NSLocalizedString("details.rename", comment: ""), systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        onDelete(game)
                    } label: {
                        Label(NSLocalizedString("details.delete", comment: ""), systemImage: "trash")
                    }
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            SkeletonBox(cornerRadius: side * 0.11)
                .frame(width: side, height: side)
                .accessibilityLabel(NSLocalizedString("library.importing", comment: ""))
        }
    }

    private func select(_ index: Int) {
        guard index != selectedIndex else { return }
        Haptics.tap()
        let list = items
        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
            selectedIndex = index
            selectedID = list.indices.contains(index) ? list[index].id : nil
            dragOffset = 0
        }
    }

    // MARK: Caption and actions

    /// Title and the two times, under the centred game only. The tiles carry
    /// no text, so the line stays a line.
    @ViewBuilder
    private var caption: some View {
        if let game = selectedGame {
            VStack(spacing: 3) {
                Text(game.title ?? NSLocalizedString("library.untitled", comment: ""))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                let meta = Self.metaLine(for: game)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .id(game.objectID)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.18), value: game.objectID)
        } else {
            Color.clear
        }
    }

    /// "Played 2 days ago · 3h 12m played", each half only when it exists.
    /// Same keys and thresholds as the portrait row.
    static func metaLine(for game: GameEntity) -> String {
        [playedAgoLine(for: game), playTimeLine(for: game)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Played 2 days ago", or nil when never played.
    static func playedAgoLine(for game: GameEntity) -> String? {
        guard let lastPlayed = game.lastPlayedAt else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let ago = formatter.localizedString(for: lastPlayed, relativeTo: Date())
        return String(format: NSLocalizedString("library.played.ago", comment: ""), ago)
    }

    /// "3h 12m played", or nil under a minute.
    static func playTimeLine(for game: GameEntity) -> String? {
        guard let path = game.romFilePath else { return nil }
        let seconds = PromptTracker.shared.gamePlayTime(
            romName: BatterySaveImporter.romBasename(forStoredFilename: path))
        guard seconds >= 60 else { return nil }
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 {
            return String(format: NSLocalizedString("library.playTime", comment: ""), "\(hours)", "\(minutes)")
        }
        return String(format: NSLocalizedString("library.playTime.minutes", comment: ""), "\(minutes)")
    }

    @ViewBuilder
    private var actionRow: some View {
        if let game = selectedGame {
            HStack(spacing: 12) {
                FocusableButton(shape: .capsule) {
                    Haptics.tap()
                    playTapped(game)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text(NSLocalizedString("details.play", comment: ""))
                            .fontWeight(.semibold)
                    }
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 26)
                    .frame(height: 44)
                    .background(
                        Capsule().fill(LibraryLandscapePalette.accentGradient)
                    )
                    .shadow(color: LibraryLandscapePalette.accent.opacity(0.55), radius: 14, y: 4)
                }

                FocusableButton(shape: .capsule) {
                    Haptics.tap()
                    onOpenDetails(game)
                } label: {
                    Image(systemName: "info")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(LandscapeChrome.glass(Circle()))
                        .contentShape(Circle())
                }
                .accessibilityLabel(game.title ?? "")
            }
        } else {
            Color.clear.frame(height: 44)
        }
    }

    /// Play with no quick-save anywhere starts the game at once; with one, the
    /// slot choice opens, the same list Game Details shows.
    private func playTapped(_ game: GameEntity) {
        switch LibraryPlayMenuModel.action(for: game) {
        case .nothing:
            break
        case .start:
            onPlay(game, nil)
        case .choose(let model):
            playMenu = model
        }
    }

    private func pick(slot: Int?, for game: GameEntity) {
        playMenu = nil
        if let slot {
            onPlay(game, slot)
        } else {
            LibraryPlayMenu.confirmFreshStart { onPlay(game, nil) }
        }
    }

    // MARK: Settings

    /// Settings, at the right end of the Play row, level with Play and (i)
    /// and under the bar's plus (2026-09-07; it used to sit in the bottom
    /// corner). No Library half: this screen IS the library (decided on device, 2026-09-04).
    private var settingsButton: some View {
        FocusableButton(shape: .capsule, action: onSettings) {
            LandscapeChrome.circle(systemName: "gearshape")
        }
        .accessibilityLabel(NSLocalizedString("tab.settings", comment: ""))
    }
}

// MARK: - The hero

/// The hero of the upright library: the last game played, whatever the sort
/// (2026-09-07), the way a console home shows the game to continue before
/// the shelf. A search narrows it to the games found, on purpose. Since
/// 2026-10-07 it is the first row of the library's List in every look,
/// and scrolls away with the games.
///
/// The cover with its ring on the left; on the right the title with the
/// console tag, "played 2 days ago" and the play time on their own lines as
/// the rows show them, then Play and (i). Tapping the cover opens the game's
/// page; a long press offers rename and delete, as the rows do.
///
/// The glass card on the look's ground, Classic's black included
/// (2026-10-28; it had a dress of its own on the Classic List).
struct LibraryHeroCard: View {
    @ObservedObject var game: GameEntity
    /// Bumped by the parent when a quick-save lands, so the cover re-reads.
    let saveTick: Int
    let onOpenDetails: () -> Void
    let onPlay: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    /// The cover side, and the height of the card's content.
    static let coverSide: CGFloat = 120

    /// The game to put first: the one played LAST, whatever the order of the
    /// games given; with nothing played yet, the first of them.
    static func game(in games: [GameEntity]) -> GameEntity? {
        let played = games.filter { $0.lastPlayedAt != nil }
        return played.max { ($0.lastPlayedAt ?? .distantPast) < ($1.lastPlayedAt ?? .distantPast) } ?? games.first
    }

    private var primaryInk: Color { .white }
    private var secondaryInk: Color { .white.opacity(0.85) }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            LibraryLandscapeTile(game: game, side: Self.coverSide, isSelected: true,
                                 saveTick: saveTick, showsConsoleTag: false)
                .onTapGesture {
                    Haptics.tap()
                    onOpenDetails()
                }
                .controllerFocusable(shape: .rounded(Self.coverSide * 0.11)) {
                    Haptics.tap()
                    onOpenDetails()
                }
                .contextMenu {
                    Button {
                        onRename()
                    } label: {
                        Label(NSLocalizedString("details.rename", comment: ""), systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label(NSLocalizedString("details.delete", comment: ""), systemImage: "trash")
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(game.title ?? NSLocalizedString("library.untitled", comment: ""))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if let system = game.systemType {
                        ConsoleTagBadge(systemType: system)
                    }
                }
                if let ago = LibraryLandscapeView.playedAgoLine(for: game) {
                    Text(ago)
                        .font(.caption)
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                }
                if let time = LibraryLandscapeView.playTimeLine(for: game) {
                    Text(time)
                        .font(.caption2)
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: Self.coverSide)
        .padding(14)
        .background(cardBackground)
        .id(game.objectID)
        .animation(.easeOut(duration: 0.18), value: game.objectID)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.white.opacity(LandscapeChrome.cardFill))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(LandscapeChrome.cardStroke), lineWidth: 1)
            )
    }

    /// Play and (i) at the hero's size: a shorter capsule and a 40-point circle.
    private var actions: some View {
        HStack(spacing: 10) {
            FocusableButton(shape: .capsule, isDefault: true) {
                Haptics.tap()
                onPlay()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                    Text(NSLocalizedString("details.play", comment: ""))
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 40)
                .background(Capsule().fill(LibraryLandscapePalette.accentGradient))
                .shadow(color: LibraryLandscapePalette.accent.opacity(0.55), radius: 12, y: 3)
            }
            FocusableButton(shape: .capsule) {
                Haptics.tap()
                onOpenDetails()
            } label: {
                Image(systemName: "info")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(primaryInk)
                    .frame(width: 40, height: 40)
                    .background(LandscapeChrome.glass(Circle()))
                    .contentShape(Circle())
            }
            .accessibilityLabel(game.title ?? "")
        }
    }
}

// MARK: - One tile

/// A square cover: the box art (user-picked, RetroAchievements or downloaded,
/// in the library's own priority) else the newest quick-save screenshot,
/// filled and centre-cropped to the square. The portrait row keeps each
/// image's own ratio inside a square cap; this view crops instead, so the
/// line reads as one line (decided on device, 2026-09-04).
///
/// Small artwork is the exception. A RetroAchievements cover is the game's
/// BADGE, 96 pixels square by the service's own standard (measured 2026-09-04
/// on media.retroachievements.org; rc_client exposes no larger image and the
/// box art proper needs a web API key we do not hold), and 96 pixels stretched
/// over a 140-point square on a 3x screen is a fourfold upscale that reads as
/// blur. Such an image is drawn the way small album art is: crisp at a size
/// its pixels can carry, over a blurred and darkened copy of itself filling
/// the square.
struct LibraryLandscapeTile: View {
    @ObservedObject var game: GameEntity
    let side: CGFloat
    let isSelected: Bool
    /// Bumped by the parent when a quick-save lands, so the screenshot re-reads.
    let saveTick: Int
    /// The console's drawing in the corner; the upright hero says the console
    /// beside its title instead (2026-09-07).
    var showsConsoleTag: Bool = true
    /// Observed so a theme change repaints this surface.
    @ObservedObject private var themeStore = LandscapeThemeStore.shared

    @Environment(\.displayScale) private var displayScale
    @State private var image: LibraryLandscapeCover?

    private var radius: CGFloat { side * 0.11 }

    private var loadKey: String {
        "\((game.lastPlayedAt ?? .distantPast).timeIntervalSinceReferenceDate)#\(saveTick)#\(game.coverType ?? "")"
    }

    /// Artwork whose pixels cover less than half the square's pixels gets the
    /// backdrop treatment. Screenshots never do: they are pixel art and are
    /// drawn without interpolation, which is their look.
    private func isSmallArtwork(_ cover: LibraryLandscapeCover) -> Bool {
        guard !cover.isPixelArt else { return false }
        let longest = max(cover.image.size.width, cover.image.size.height) * cover.image.scale
        return longest < side * displayScale * 0.5
    }

    var body: some View {
        ZStack {
            // Primary, white on every dark surface.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.primary.opacity(0.07))
            if let image {
                if isSmallArtwork(image), let backdrop = image.backdrop {
                    // The backdrop was blurred ONCE at load (a tiny
                    // downscale, see `LibraryLandscapeCover`); a live
                    // `.blur` here was re-filtered on every animated frame.
                    Image(uiImage: backdrop)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: side, height: side)
                        .overlay(Color.black.opacity(0.28))
                    Image(uiImage: image.image)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: side * 0.6, height: side * 0.6)
                        .clipShape(RoundedRectangle(cornerRadius: side * 0.05, style: .continuous))
                } else {
                    Image(uiImage: image.image)
                        .resizable()
                        .interpolation(image.isPixelArt ? .none : .medium)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: side, height: side)
                }
            } else {
                Image(systemName: "gamecontroller")
                    .font(.system(size: side * 0.3, weight: .light))
                    .foregroundStyle(Color.primary.opacity(0.35))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            // The console's own drawing, the one every other surface and the
            // website show, in the cover's top right corner (asked
            // 2026-11-06, with the voxel drawings). Sized from the cover, a
            // box of 17 by 12 percent of its side (about 25 x 18 points on a
            // phone): the shaded machines need about 18 points to read, and
            // the old 10 x 7.5 percent made them a smudge. On a LIGHT chip,
            // not the dark one the flat drawings sat on: half the set is dark
            // plastic (N64, Mega Drive, Master System, Game Gear, PSP, 3DS),
            // which disappeared into black, while the light machines keep
            // their own dark outline on white. Measured on mocks over real
            // covers.
            if showsConsoleTag, let system = game.systemType {
                ConsoleMark(systemType: system, width: side * 0.17, height: side * 0.12)
                    .padding(.horizontal, side * 0.035)
                    .padding(.vertical, side * 0.022)
                    .background(
                        RoundedRectangle(cornerRadius: side * 0.04, style: .continuous)
                            .fill(Color.white.opacity(0.88))
                    )
                    .padding(side * 0.05)
                    .accessibilityHidden(true)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(LibraryLandscapePalette.accentGradient,
                              lineWidth: isSelected ? 3 : 0)
        )
        .animation(.easeOut(duration: 0.2), value: isSelected)
        .accessibilityLabel(game.title ?? NSLocalizedString("library.untitled", comment: ""))
        .task(id: loadKey) {
            // Read the managed object on the main actor, decode on a
            // background task with plain values only.
            let filename = game.romFilePath
            let hash = game.romHash
            let coverType = game.coverType
            // A demo game's cover is in the bundle (Presentation mode).
            if let demo = LibraryPresentation.cover(forROMPath: filename) {
                image = LibraryLandscapeCover(image: demo, isPixelArt: false)
                return
            }
            let maxPixels = side * LibraryCarouselGeometry.selectedScale * displayScale
            let loaded = await Task.detached(priority: .userInitiated) {
                LibraryLandscapeCover.load(filename: filename, romHash: hash, coverType: coverType,
                                           maxPixels: maxPixels)
            }.value
            image = loaded
        }
    }
}

/// The decoded cover and whether it is pixel art (a quick-save screenshot,
/// drawn without interpolation like everywhere else) or artwork.
struct LibraryLandscapeCover {
    let image: UIImage
    let isPixelArt: Bool
    /// For artwork only: the same image shrunk to a few pixels, which is a
    /// blur for free once it is drawn large with interpolation. Made at load,
    /// off the main thread, so the tile never runs a filter.
    let backdrop: UIImage?

    init(image: UIImage, isPixelArt: Bool) {
        self.image = image
        self.isPixelArt = isPixelArt
        self.backdrop = isPixelArt ? nil : Self.shrunk(image, to: 10)
    }

    private static func shrunk(_ image: UIImage, to pixels: CGFloat) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: pixels, height: pixels)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Artwork no larger than the square it will fill, in pixels, drawn once
    /// here so it is DECODED here too. A cover file is up to 1024 pixels a
    /// side; kept at that size, fifteen drawn tiles held tens of megabytes
    /// and the decode ran on the main thread at first draw (audit,
    /// 2026-09-05). Screenshots are pixel art a few hundred pixels wide and
    /// pass through untouched.
    static func fitted(_ image: UIImage, maxPixels: CGFloat) -> UIImage {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixelSize.width, pixelSize.height)
        guard longest > 0 else { return image }
        let factor = min(1, maxPixels / longest)
        let target = CGSize(width: (pixelSize.width * factor).rounded(), height: (pixelSize.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// The same chain as `GameCoverView`: cover file on disk, else the
    /// auto-save preview, else the newest manual slot's. Every branch is a
    /// local file. `maxPixels` is the square's pixel side, the size artwork
    /// is decoded to.
    static func load(filename: String?, romHash: String?, coverType: String?,
                     maxPixels: CGFloat) -> LibraryLandscapeCover? {
        if let url = BoxArtManager.shared.coverFileURL(forROMHash: romHash, coverType: coverType),
           let art = UIImage(contentsOfFile: url.path) {
            return LibraryLandscapeCover(image: fitted(art, maxPixels: maxPixels), isPixelArt: false)
        }
        guard let filename else { return nil }
        let romName = BatterySaveImporter.romBasename(forStoredFilename: filename)
        guard !romName.isEmpty else { return nil }
        let manager = SaveStateManager(romName: romName)
        if let shot = manager.loadPreviewImage(slot: SaveStateManager.autoSaveSlotIndex) {
            return LibraryLandscapeCover(image: shot, isPixelArt: true)
        }
        let newest = manager.allManualSlots()
            .filter { $0.exists }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            .first
        if let newest, let shot = manager.loadPreviewImage(slot: newest.slotIndex) {
            return LibraryLandscapeCover(image: shot, isPixelArt: true)
        }
        return nil
    }
}

// MARK: - The play menu

/// What the Play button offers for one game: resume the session (the auto
/// slot), each quick-save that exists, then a fresh start. Built when the
/// button is tapped, from the same manager Game Details reads.
struct LibraryPlayMenuModel {
    struct Row: Identifiable {
        /// nil = start from the title screen.
        let slot: Int?
        let title: String
        let subtitle: String?
        let preview: UIImage?
        var id: String { slot.map { String($0) } ?? "fresh" }
    }

    let game: GameEntity
    let rows: [Row]

    init(game: GameEntity, manager: SaveStateManager) {
        self.game = game
        var rows: [Row] = []
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let auto = manager.autoSaveSlot()
        if auto.exists {
            rows.append(Row(slot: auto.slotIndex,
                            title: NSLocalizedString("details.continue", comment: ""),
                            subtitle: auto.date.map { formatter.string(from: $0) },
                            preview: manager.loadPreviewImage(slot: auto.slotIndex)))
        }
        for slot in manager.allManualSlots() where slot.exists {
            rows.append(Row(slot: slot.slotIndex,
                            title: String(format: NSLocalizedString("overlay.slot", comment: ""), "\(slot.slotIndex)"),
                            subtitle: slot.date.map { formatter.string(from: $0) },
                            preview: manager.loadPreviewImage(slot: slot.slotIndex)))
        }
        // Only offered beside a save: with nothing to load, Play starts the
        // game directly and this list never opens.
        if !rows.isEmpty {
            rows.append(Row(slot: nil,
                            title: NSLocalizedString("details.newGame", comment: ""),
                            subtitle: nil,
                            preview: nil))
        }
        self.rows = rows
    }
}

/// The slot choice, a small dark panel over the surface. Each row is the Game
/// Details quick-save row at a smaller size: preview, name, date, arrow.
struct LibraryPlayMenu: View {
    let model: LibraryPlayMenuModel
    let onPick: (Int?) -> Void
    let onClose: () -> Void
    /// Observed so a theme change repaints this surface.
    @ObservedObject private var themeStore = LandscapeThemeStore.shared

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel(NSLocalizedString("common.cancel", comment: ""))

            VStack(spacing: 0) {
                Text(model.game.title ?? NSLocalizedString("library.untitled", comment: ""))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        Divider().overlay(Color.white.opacity(0.12))
                    }
                    FocusableButton(shape: .rounded(10), isDefault: index == 0) {
                        Haptics.tap()
                        onPick(row.slot)
                    } label: {
                        HStack(spacing: 12) {
                            if let preview = row.preview {
                                Image(uiImage: preview)
                                    .resizable()
                                    .interpolation(.none)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 48, height: 36)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            } else {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                                    .frame(width: 48, height: 36)
                                    .overlay(
                                        Image(systemName: row.slot == nil ? "play.fill" : "square.dashed")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.78))
                                    )
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if let subtitle = row.subtitle {
                                    Text(subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.right.circle")
                                .foregroundStyle(LibraryLandscapePalette.highlight)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                }
                Color.clear.frame(height: 6)
            }
            .frame(width: 340)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.08, blue: 0.16).opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
            // While open, a controller reaches the rows alone; B closes it.
            .controllerBack(onClose)
            .controllerModalGroup("library.playMenu")
        }
        .transition(.opacity)
    }
}

extension LibraryPlayMenuModel {
    /// What Play does for one game (2026-10-07, shared by the line and the
    /// hero): start at once with no quick-save to
    /// offer, open the slot choice with one, nothing for a game with no file.
    enum Action {
        case nothing
        case start
        case choose(LibraryPlayMenuModel)
    }

    static func action(for game: GameEntity) -> Action {
        guard let path = game.romFilePath else { return .nothing }
        let romName = BatterySaveImporter.romBasename(forStoredFilename: path)
        guard !romName.isEmpty else { return .start }
        let model = LibraryPlayMenuModel(game: game, manager: SaveStateManager(romName: romName))
        return model.rows.isEmpty ? .start : .choose(model)
    }
}

extension LibraryPlayMenu {
    /// Same guard as Game Details: a fresh start with a session to resume
    /// asks first. A UIKit alert with navigable actions, so a controller can
    /// answer it too (`ControllerAlert`).
    static func confirmFreshStart(_ start: @escaping () -> Void) {
        ControllerAlert.present(
            title: NSLocalizedString("details.newGame.confirm.title", comment: ""),
            message: NSLocalizedString("details.newGame.confirm.message", comment: ""),
            actions: [
                .init(title: NSLocalizedString("common.cancel", comment: ""), style: .cancel),
                .init(title: NSLocalizedString("details.newGame", comment: "")) { start() },
            ])
    }
}

// MARK: - The sort panel

/// The sort panel of every library bar (2026-09-07): the three plain
/// orders and "All consoles", then one row per console the library holds,
/// its drawing before its name. The chosen row is highlighted, no check.
/// One column upright; two on a phone on its side, orders left and consoles
/// right, so the panel never outgrows the screen the way the system menu did.
///
/// The consoles sit in TWO columns since 2026-10-09: with a game from each of
/// the eleven consoles, one row per console made the panel taller than the
/// screen (fifteen 44-point rows upright, eleven beside the orders on its
/// side), and its bottom rows could not be reached. Two columns halve that,
/// and the panel scrolls inside the screen if a larger text size or a further
/// console still outgrows it, rather than shrinking the rows or the names.
///
/// The panel is as big as its rows and no bigger (`HugContentLayout`), in
/// every host, and centred in the HOST's frame. Upright on the Classic List
/// (until 2026-10-28) that frame ended under the search bar: the navigation
/// bar and the search field were UIKit's, drawn above anything SwiftUI lays
/// over the List, so a panel measured on the whole window ran under them and
/// the search field kept the taps (seen on device 2026-10-09).
struct LibrarySortPicker: View {
    let upright: Bool
    @Binding var sortOrder: LibraryView.SortOrder
    @Binding var consoleFilter: String
    let consoles: [String]
    let onClose: () -> Void

    @ObservedObject private var themeStore = LandscapeThemeStore.shared

    var body: some View {
        GeometryReader { geo in
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel(NSLocalizedString("common.cancel", comment: ""))

            // As big as its rows when they fit the host's frame less a margin
            // (and the panel's own padding), and the same rows in a ScrollView
            // as tall as that room when they do not. `ViewThatFits` picks the
            // first that fits, so a short library keeps a panel of its own
            // height and never a scroll view. The 10-09 caps were `maxWidth` /
            // `maxHeight` frames, which GROW to their maximum: the panel was
            // always 70 % of the screen tall and nearly its full width.
            HugContentLayout(limit: CGSize(width: max(0, geo.size.width - 48 - 20),
                                           height: max(0, geo.size.height - 48 - 20))) {
                ViewThatFits(in: .vertical) {
                    panelContent
                    ScrollView(showsIndicators: false) { panelContent }
                }
            }
            .padding(10)
            // The same panel on every ground: on Classic's pure black the
            // fill and the shadow vanished and only this edge kept a shape,
            // so the edge is drawn bright enough to stand on black too.
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.09, blue: 0.12).opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
            // While open, a controller reaches the rows alone; B closes it.
            .controllerBack(onClose)
            .controllerModalGroup("library.sort")
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .transition(.opacity)
    }

    /// Upright, one column: the orders, then the consoles two by two. On its
    /// side, the orders left at their own width and the consoles two by two at
    /// the right. Every row spans its column, so the highlights line up.
    @ViewBuilder
    private var panelContent: some View {
        if upright {
            VStack(spacing: 4) {
                orders
                Divider().overlay(Color.white.opacity(0.12)).padding(.vertical, 4)
                consoleGrid
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) { orders }
                    .fixedSize(horizontal: true, vertical: false)
                Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1)
                consoleGrid
            }
        }
    }

    /// The consoles two by two. A `Grid`, so both columns take the width of
    /// their widest name and every row of a column is as wide as the others;
    /// when the panel is narrower than that, a long name takes a second line.
    private var consoleGrid: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(Array(stride(from: 0, to: consoles.count, by: 2)), id: \.self) { index in
                GridRow {
                    consoleRow(consoles[index])
                    if index + 1 < consoles.count {
                        consoleRow(consoles[index + 1])
                    }
                }
            }
        }
    }

    /// Last played, A-Z, date added, then every console together.
    @ViewBuilder
    private var orders: some View {
        ForEach(LibraryView.SortOrder.allCases.filter { $0 != .byConsole }, id: \.self) { order in
            row(selected: sortOrder == order) {
                sortOrder = order
                consoleFilter = ""
            } label: {
                Text(order.displayName)
            }
        }
        row(selected: sortOrder == .byConsole && consoleFilter.isEmpty) {
            sortOrder = .byConsole
            consoleFilter = ""
        } label: {
            Text(NSLocalizedString("library.sort.allConsoles", comment: ""))
        }
    }

    /// A console's row, its drawing then its name.
    private func consoleRow(_ console: String) -> some View {
        row(selected: sortOrder == .byConsole && consoleFilter == console) {
            sortOrder = .byConsole
            consoleFilter = console
        } label: {
            HStack(spacing: 10) {
                ConsoleMark(systemType: console, width: 26, height: 18)
                    .accessibilityHidden(true)
                // A long name in a half-width column takes a second line
                // rather than being cut ("Game Boy Advance" on an SE).
                Text(SystemColor.name(console))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A row: its label at the left, the glass highlight when chosen.
    private func row<Content: View>(selected: Bool, action: @escaping () -> Void,
                                    @ViewBuilder label: () -> Content) -> some View {
        // The chosen row is where a controller's highlight starts.
        FocusableButton(shape: .rounded(10), isDefault: selected) {
            Haptics.tap()
            action()
            onClose()
        } label: {
            HStack {
                label()
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 12)
            // 40 for a row of one line, taller when a name wraps.
            .padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.white.opacity(LandscapeChrome.cardFill) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Lays its one subview out at the size the subview asks for, never more,
/// and never more than `limit`: the panel's "wrap content". When the content
/// is wider than the limit it is laid out at the limit's width (a long name
/// then wraps), and when it is taller its height is the limit's, which is what
/// makes a `ViewThatFits` inside pick its scrolling form.
struct HugContentLayout: Layout {
    let limit: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let width = min(content.sizeThatFits(.unspecified).width, limit.width)
        let height = min(content.sizeThatFits(ProposedViewSize(width: width, height: nil)).height,
                         limit.height)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

// MARK: - The theme picker

/// The looks as rows: a swatch of the look's ground, accent and highlight,
/// the name, a check on the current one. Tapping a row applies it at once,
/// in both orientations, and closes the panel.
///
/// "Classic" leads the list, in both orientations since 2026-10-07: the
/// flat black ground. Upright (`upright`) the panel also carries the hero
/// switch.
struct LandscapeThemePicker: View {
    var upright: Bool = false
    let onClose: () -> Void

    @ObservedObject private var store = LandscapeThemeStore.shared
    /// The covers page of this panel is showing (2026-09-27).
    @State private var showsCovers = false
    /// The library's default cover (`BoxArtManager.LibraryCoverSource`).
    @AppStorage(BoxArtManager.LibraryCoverSource.key)
    private var coverSource: String = BoxArtManager.LibraryCoverSource.boxArt.rawValue

    private var classicChecked: Bool { store.isClassic }

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel(NSLocalizedString("common.cancel", comment: ""))

            VStack(spacing: 0) {
                if showsCovers {
                    coversPage
                } else {
                    looksPage
                }
            }
            .padding(.top, 6)
            .frame(width: 280)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.07, green: 0.07, blue: 0.10).opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
            // While open, a controller reaches the rows alone; B steps back
            // from the covers page, then closes the panel.
            .controllerBack {
                if showsCovers {
                    withAnimation(.easeOut(duration: 0.15)) { showsCovers = false }
                } else {
                    onClose()
                }
            }
            .controllerModalGroup("library.looks")
        }
        .transition(.opacity)
    }

    /// The looks, the hero switch, and the door to the covers page.
    @ViewBuilder
    private var looksPage: some View {
                FocusableButton(shape: .rounded(10), isDefault: classicChecked) {
                    Haptics.tap()
                    store.theme = .classic
                    onClose()
                } label: {
                    HStack(spacing: 12) {
                        classicSwatch
                        Text(LandscapeTheme.classic.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                        Spacer(minLength: 8)
                        if classicChecked {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(LandscapeTheme.classic.name)
                .accessibilityAddTraits(classicChecked ? [.isButton, .isSelected] : .isButton)
                Divider().overlay(Color.white.opacity(0.12))
                ForEach(Array(LandscapeTheme.looks.enumerated()), id: \.element) { index, theme in
                    if index > 0 {
                        Divider().overlay(Color.white.opacity(0.12))
                    }
                    let checked = store.theme == theme
                    FocusableButton(shape: .rounded(10), isDefault: checked) {
                        Haptics.tap()
                        store.theme = theme
                        onClose()
                    } label: {
                        HStack(spacing: 12) {
                            swatch(theme)
                            Text(theme.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                            Spacer(minLength: 8)
                            if checked {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.highlight)
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(theme.name)
                    .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
                }
                if upright {
                    // The last game played at the top of the List, on or off
                    // (2026-09-07); the upright phone only, the rack has no
                    // hero.
                    Divider().overlay(Color.white.opacity(0.12))
                    Toggle(isOn: $store.showsHero) {
                        Text(NSLocalizedString("library.hero.toggle", comment: ""))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                    }
                    .tint(store.theme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .controllerToggle($store.showsHero, shape: .rounded(10))
                }
                // The library's covers, for every game at once (2026-09-27):
                // they belong to the library, so they are chosen here, beside
                // its look, and not in Settings.
                Divider().overlay(Color.white.opacity(0.12))
                FocusableButton(shape: .rounded(10)) {
                    Haptics.tap()
                    withAnimation(.easeOut(duration: 0.15)) { showsCovers = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                        Text(NSLocalizedString("library.covers.row", comment: ""))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .contentShape(Rectangle())
                }
                Color.clear.frame(height: 6)
    }

    /// The three sources, the note that says what choosing one does, and a
    /// way back. The labels are the per-game cover chooser's own, so the two
    /// places name the same covers the same way.
    @ViewBuilder
    private var coversPage: some View {
        let sources: [(BoxArtManager.LibraryCoverSource, String)] = [
            (.retroAchievements, "cover.choose.ra"),
            (.boxArt, "cover.choose.boxart"),
            (.screenshot, "cover.choose.screenshot"),
        ]
        HStack(spacing: 8) {
            FocusableButton(shape: .rounded(8)) {
                Haptics.tap()
                withAnimation(.easeOut(duration: 0.15)) { showsCovers = false }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(NSLocalizedString("common.back", comment: ""))
            Text(NSLocalizedString("library.covers.row", comment: ""))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        ForEach(Array(sources.enumerated()), id: \.offset) { _, entry in
            let (source, key) = entry
            let checked = coverSource == source.rawValue
            Divider().overlay(Color.white.opacity(0.12))
            FocusableButton(shape: .rounded(10), isDefault: checked) {
                Haptics.tap()
                coverSource = source.rawValue
                NotificationCenter.default.post(name: BoxArtManager.LibraryCoverSource.didChange,
                                                object: nil)
                onClose()
            } label: {
                HStack(spacing: 12) {
                    Text(NSLocalizedString(key, comment: ""))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(store.theme.highlight)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
        }
        Divider().overlay(Color.white.opacity(0.12))
        Text(NSLocalizedString("library.covers.note", comment: ""))
            .font(.caption)
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
    }

    /// Classic's own circle: its plain black ground with a thin neutral ring.
    /// Its accents are Aurora's, so the look's circle below drew Aurora's
    /// ring (2026-10-28); what sets Classic apart is the black, and a hairline
    /// keeps it from reading as Graphite's thick grey ring.
    private var classicSwatch: some View {
        Circle()
            .fill(LandscapeTheme.classic.ground)
            .frame(width: 30, height: 30)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5))
            .accessibilityHidden(true)
    }

    /// The look in one circle: its ground, with its two accents as the ring.
    private func swatch(_ theme: LandscapeTheme) -> some View {
        Circle()
            .fill(theme.ground)
            .frame(width: 30, height: 30)
            .overlay(
                Circle().strokeBorder(
                    LinearGradient(colors: [theme.accent, theme.highlight],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 4)
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Background

/// The moving ground: four glows of the two brand hues drifting slowly,
/// under a slow particle drift, over a film of grain. Paused under Reduce
/// Motion (a still frame) and when the surface is not showing.
///
/// ONE CLOCK FOR EVERY COPY (decided on device, 2026-09-04): every landscape surface
/// draws its own ground, and a push used to start a fresh one from its rest
/// positions, a visible jump. The glows' positions are now a function of the
/// wall clock, so any two copies show the same frame at the same instant and
/// a push, a pop or a sheet changes nothing on the ground; the particle
/// emitter starts pre-populated by Core Animation's default, so it does not
/// fade in either.
///
/// HOW IT MOVES MATTERS MORE THAN HOW IT LOOKS, on the phone's heat. The
/// first cut redrew a full-screen canvas of four radial gradients thirty
/// times a second, and an iPhone 14 Pro warmed up sitting on this screen.
/// Each glow is now its own layer, rasterised ONCE, and only its position
/// changes: the clock ticks at 30 frames a second, and each tick moves four
/// finished textures, which is the cheapest thing a GPU does. The path is a
/// slow cosine back-and-forth between two points per glow, with four
/// different periods, so the picture never repeats.
///
/// Two things keep the glows from looking like a smear. Each is a radial
/// gradient with a bright core and a falloff that eases out through four
/// stops rather than fading linearly, which is what reads as a light rather
/// than a stain. And a static grain, tiled at one pixel per point over the
/// whole ground at a few percent, breaks the banding an 8-bit gradient shows
/// across a wide dark falloff: the eye reads the dither as texture.
struct LibraryLandscapeBackground: View {
    let isPaused: Bool
    /// Under a page of content (a list, cards, a sheet, the upright library)
    /// the ground carries a light black film (2026-09-07): the glows stayed
    /// pretty and got in the way of grey type. The rack of covers keeps the
    /// full ground, its covers carry their own contrast.
    var dimmed: Bool = false

    @ObservedObject private var themeStore = LandscapeThemeStore.shared
    /// A running game holds every ground still, wherever it is drawn (the
    /// library, the game page, Settings...): they sit alive under the game's
    /// cover and their clock ran on the emulator's thread. See
    /// `EmulationActivity` for the measurement behind it.
    @ObservedObject private var emulation = EmulationActivity.shared

    /// The caller's reason to hold still, or a game running.
    private var holdsStill: Bool { isPaused || emulation.isRunning }

    private struct Blob: Identifiable {
        enum Role { case accent, highlight }

        let id: Int
        let role: Role
        /// The two ends of its travel, as fractions of the size.
        let from: CGPoint
        let to: CGPoint
        /// Seconds from one end to the other.
        let period: Double
        /// Radius as a fraction of the height.
        let radius: CGFloat
        let opacity: Double

        /// Where the glow is at wall-clock time `t`: a cosine ease from
        /// `from` to `to` and back, one round trip every two periods.
        func position(at t: Double) -> CGPoint {
            let u = (1 - cos(t / (period * 2) * 2 * .pi)) / 2
            return CGPoint(x: from.x + (to.x - from.x) * u,
                           y: from.y + (to.y - from.y) * u)
        }
    }

    private static let blobs: [Blob] = [
        Blob(id: 0, role: .accent,
             from: CGPoint(x: 0.12, y: 0.20), to: CGPoint(x: 0.34, y: 0.55),
             period: 31, radius: 0.55, opacity: 0.7),
        Blob(id: 1, role: .highlight,
             from: CGPoint(x: 0.88, y: 0.85), to: CGPoint(x: 0.66, y: 0.55),
             period: 41, radius: 0.5, opacity: 0.5),
        Blob(id: 2, role: .accent,
             from: CGPoint(x: 0.92, y: 0.05), to: CGPoint(x: 0.74, y: 0.28),
             period: 47, radius: 0.42, opacity: 0.5),
        Blob(id: 3, role: .highlight,
             from: CGPoint(x: 0.18, y: 0.95), to: CGPoint(x: 0.42, y: 0.80),
             period: 37, radius: 0.38, opacity: 0.4),
    ]

    var body: some View {
        let theme = themeStore.theme
        return GeometryReader { geo in
            let size = geo.size
            ZStack {
                theme.ground
                // Classic is the ground alone (2026-10-07): black, no glow, no
                // dust, no grain, nothing that moves, so nothing ticks either.
                if !theme.isClassic {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: holdsStill)) { context in
                        let t = context.date.timeIntervalSinceReferenceDate
                        // The glows scale with the SHORT side. On a phone this ground
                        // is only ever drawn on its side, where the short side is the
                        // height it always scaled with; on an upright iPad the height
                        // is the long side, and a glow 0.55 of 1376 points is a
                        // sunrise, not a glow.
                        let base = min(size.width, size.height)
                        ForEach(Self.blobs) { blob in
                            let r = blob.radius * base
                            let at = blob.position(at: t)
                            let color = blob.role == .accent ? theme.accent : theme.highlight
                            let strength = blob.opacity * theme.glow
                            Circle()
                                .fill(RadialGradient(
                                    gradient: Gradient(stops: [
                                        .init(color: color.opacity(strength), location: 0),
                                        .init(color: color.opacity(strength * 0.55), location: 0.28),
                                        .init(color: color.opacity(strength * 0.18), location: 0.6),
                                        .init(color: color.opacity(0), location: 1),
                                    ]),
                                    center: .center, startRadius: 0, endRadius: r))
                                .frame(width: r * 2, height: r * 2)
                                .blendMode(.plusLighter)
                                .position(x: at.x * size.width, y: at.y * size.height)
                        }
                    }
                    Image(uiImage: Self.grain)
                        .resizable(resizingMode: .tile)
                        .interpolation(.none)
                        .opacity(0.05)
                    LibraryLandscapeParticlesView(isPaused: holdsStill, theme: theme)
                    if dimmed {
                        Color.black.opacity(LandscapeChrome.groundFilm)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A 96 by 96 field of random grey, built once. Tiled at one pixel per
    /// point on purpose: at screen resolution it would be too fine to break
    /// the bands.
    static let grain: UIImage = {
        let n = 96
        var bytes = [UInt8](repeating: 0, count: n * n)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        let data = Data(bytes) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8,
                               bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false,
                               intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: cg)
    }()
}

/// The dust: the Pro surfaces' emitter, re-tuned for a full screen and the
/// two brand hues. Its own layer rather than a parameter on
/// `ParticleEmitterView`, so the Pro rows keep exactly the drift they have.
struct LibraryLandscapeParticlesView: UIViewRepresentable {
    let isPaused: Bool
    let theme: LandscapeTheme

    func makeUIView(context: Context) -> LibraryLandscapeParticleLayerView {
        let view = LibraryLandscapeParticleLayerView()
        view.apply(theme)
        return view
    }

    func updateUIView(_ uiView: LibraryLandscapeParticleLayerView, context: Context) {
        uiView.setPaused(isPaused)
        uiView.apply(theme)
    }
}

final class LibraryLandscapeParticleLayerView: UIView {
    private let emitter = CAEmitterLayer()
    private var appliedTheme: LandscapeTheme?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        emitter.emitterShape = .rectangle
        emitter.emitterMode = .volume
        emitter.renderMode = .additive
        layer.addSublayer(emitter)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    /// The dust in the theme's two hues, at the theme's strength; rebuilt
    /// only when the theme actually changes.
    func apply(_ theme: LandscapeTheme) {
        guard theme != appliedTheme else { return }
        appliedTheme = theme
        let sprite = Self.sprite

        func cell(color: UIColor, birthRate: Float, scale: CGFloat, lifetime: Float) -> CAEmitterCell {
            let c = CAEmitterCell()
            c.contents = sprite.cgImage
            c.birthRate = birthRate
            c.lifetime = lifetime
            c.lifetimeRange = lifetime * 0.3
            c.velocity = 6
            c.velocityRange = 4
            c.emissionRange = .pi * 2
            c.scale = scale
            c.scaleRange = scale * 0.5
            c.scaleSpeed = scale * 0.02
            c.alphaSpeed = -0.6 / lifetime   // fades to nothing over its life
            c.color = color.cgColor
            return c
        }

        let alpha = CGFloat(0.6 * theme.glow)
        let accent = theme.accentUIColor.withAlphaComponent(alpha)
        let highlight = theme.highlightUIColor.withAlphaComponent(alpha)

        emitter.emitterCells = [
            cell(color: accent, birthRate: 5, scale: 0.35, lifetime: 12),   // dust
            cell(color: highlight, birthRate: 3, scale: 0.35, lifetime: 12),
            cell(color: accent, birthRate: 0.6, scale: 1.6, lifetime: 16),  // a few soft motes
            cell(color: highlight, birthRate: 0.4, scale: 1.6, lifetime: 16),
        ]
    }

    private var paused = false

    func setPaused(_ paused: Bool) {
        self.paused = paused
        updateBirthRate()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
        emitter.emitterSize = bounds.size
        updateBirthRate()
    }

    /// The cells' birth rates are absolute, so the same dust spread over an
    /// iPad's window would be a third as dense. The layer's own rate scales
    /// with the area, against the largest phone, which never exceeds one.
    private static let phoneReferenceArea: CGFloat = 956 * 440

    /// Paused means STOPPED, not only "no new dust" (2026-09-23). A birth rate of
    /// zero alone left the live particles drifting out over their lifetime,
    /// up to twenty seconds of drawing under a game or on a Reduce Motion
    /// screen. Hidden, the layer is not rendered at all; shown again, it
    /// resumes with the birth rate below. No implicit fade: `hidden` is
    /// animatable on a plain sublayer.
    private func updateBirthRate() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        emitter.isHidden = paused
        guard !paused else { emitter.birthRate = 0; return }
        let area = bounds.width * bounds.height
        emitter.birthRate = Float(max(1, area / Self.phoneReferenceArea))
    }

    private static let sprite: UIImage = {
        let size = CGSize(width: 8, height: 8)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            ctx.cgContext.setFillColor(UIColor.white.cgColor)
            ctx.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
    }()
}

// MARK: - Debug gallery

#if DEBUG
/// Settings ▸ Debug ▸ "Library landscape preview": the real library rendered at
/// the two extreme phone sizes, scaled to fit, so the surface can be checked
/// without turning the phone or owning both. Sort is as fetched (last played
/// first) and the search field filters by title, which is enough to see the
/// line, the caption and the buttons at both sizes. Everything else is a
/// no-op: nothing here plays, imports or deletes.
struct LibraryLandscapePreviewGallery: View {
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \GameEntity.lastPlayedAt, ascending: false)])
    private var games: FetchedResults<GameEntity>
    @State private var sortOrder: LibraryView.SortOrder = .lastPlayed
    @State private var searchText = ""

    private let devices: [(name: String, size: CGSize)] = [
        ("iPhone SE", CGSize(width: 667, height: 375)),
        ("iPhone 16 Pro Max", CGSize(width: 956, height: 440)),
    ]

    private var shown: [GameEntity] {
        let all = Array(games)
        guard !searchText.isEmpty else { return all }
        return all.filter { ($0.title ?? "").localizedStandardContains(searchText) }
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(devices, id: \.name) { device in
                        let scale = min(1, (geo.size.width - 32) / device.size.width)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(device.name) · landscape \(Int(device.size.width))×\(Int(device.size.height))")
                                .font(.caption).foregroundStyle(.secondary)
                            LibraryLandscapeView(
                                games: shown,
                                isImporting: false,
                                sortOrder: $sortOrder,
                                consoleFilter: .constant(""),
                                consoles: [],
                                searchText: $searchText,
                                showsStats: true,
                                showsRA: true,
                                isActive: true,
                                onPlay: { _, _ in },
                                onOpenDetails: { _ in },
                                onRename: { _ in },
                                onDelete: { _ in },
                                onImport: {},
                                onStats: {},
                                onRA: {},
                                onSettings: {})
                            .frame(width: device.size.width, height: device.size.height)
                            .clipped()
                            .border(Color.red.opacity(0.6))
                            .scaleEffect(scale, anchor: .topLeading)
                            .frame(width: device.size.width * scale,
                                   height: device.size.height * scale,
                                   alignment: .topLeading)
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Library landscape")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
