//
//  WhatsNewSheet.swift
//  EmulateurGBA
//
//  Once-per-update release-notes sheet. Presents on the Library at the
//  first launch after an update (never on a fresh install, never over the
//  onboarding empty state), and stays reachable anytime from Settings →
//  About → "What's New". Content lives in Localizable.strings under the
//  stable whatsnew.s* keys, rewritten in place each release together with
//  the App Store release notes, rewritten in place every release.
//

import SwiftUI

/// One release's notes: sections of title + bullets, resolved from
/// Localizable.strings like any other UI copy.
struct WhatsNewContent {
    struct ContentSection {
        let titleKey: String
        let bulletKeys: [String]
        /// Asset names drawn side by side at the top of this section, above its
        /// title, in the order the bullets name them. Empty for every section
        /// but one.
        ///
        /// These are the drawings the Appearance button already wears, so the
        /// console in the notes, the console in the picker and the console you
        /// hold are all the same machine.
        let artNames: [String]
        /// The drawings drift slowly, as the consoles float around the
        /// website's hero (1.3.6's iPhone Duo, his ask of 2026-12-09), at
        /// their own widths; held still under Reduce Motion.
        let artFloats: Bool
        /// The art is the app's icon: drawn with the home screen's rounded
        /// corners (1.3.6's new logo, his ask of 2026-12-09).
        let artIsAppIcon: Bool
        /// The new control itself, drawn at the top of its section so the
        /// reader sees what to look for (his ask of 2026-12-09).
        let preview: Preview?

        /// A control the section introduces, drawn as the app draws it.
        enum Preview {
            /// The fast-forward disc on the console, at rest and lit.
            case fastForwardButton
            /// The pause menu's « Screen and controls » button.
            case screenControlsButton
            /// The thirteen console drawings, on two rows.
            case consoleDrawings
        }

        init(titleKey: String, bulletKeys: [String], artNames: [String] = [],
             artFloats: Bool = false, artIsAppIcon: Bool = false, preview: Preview? = nil) {
            self.titleKey = titleKey
            self.bulletKeys = bulletKeys
            self.artNames = artNames
            self.artFloats = artFloats
            self.artIsAppIcon = artIsAppIcon
            self.preview = preview
        }
    }

    /// The version these notes describe. The once-per-update gate compares
    /// the stored "last seen" value against THIS, not against the bundle
    /// version — so shipping a release without updating the notes fails
    /// silent (no sheet) instead of re-showing stale notes.
    let version: String
    /// A notice that sits ABOVE the sections, when a release has one.
    ///
    /// Not a section, and deliberately not dressed as one: a section says what
    /// the player just gained, and this says something about what the app is
    /// going to charge. Giving it its own slot means it can carry its own
    /// treatment, and can leave next release without renumbering six sections.
    ///
    /// Declared BEFORE `sections` on purpose: the memberwise initialiser takes
    /// its arguments in declaration order, so this is also the order the call
    /// site reads in, which is the order the sheet draws in.
    let noticeKey: String?
    let sections: [ContentSection]
    /// The sheet dressed in the app's new look (asked 2026-09-10): the
    /// moving ground under it, the sections on glass, dark type. On for
    /// 1.3.1 because the look IS the release; a later release turns it off
    /// here without touching the sheet.
    var wearsTheNewLook: Bool = false

    /// The CURRENT release's notes, written 2026-12-09 for 1.3.6. Every bullet
    /// describes something in the tree; nothing here is planned. **This release
    /// must not submit while these notes describe less than it ships** (the
    /// once-per-update gate compares against `version`, so stale notes fail
    /// silent rather than loudly). Each `{PRO}` names what it gates: a layout
    /// per iPhone Duo screen, any two fast-forward speeds, and the layouts
    /// chosen in game (Customize controls, as before). The Pro card a new
    /// player sees after a first real session is NOT a bullet (his rule,
    /// 12-09: no note about how Pro is shown).
    ///
    /// The 1.3.5 sections were removed rather than left in place, and its
    /// false 3DS microphone line with them (the app has no microphone
    /// permission: MIC plays a recorded blow).
    ///
    /// Ordered by what a player gains: the iPhone Duo first, presented like a
    /// new console (the two Duos drifting, his ask), then the new logo (his
    /// ask of 12-09, which keeps the icon trial), then the button on the
    /// console, then Screen and controls, then the rest.
    ///
    /// ⚠ THE PRO NOTICE IS GONE, and its absence is a decision (decided on device,
    /// 2026-08-27). Do not reinstate it, and do not replace it with a "prices
    /// have changed" line.
    static let current = WhatsNewContent(
        version: "1.3.6",
        noticeKey: nil,
        sections: [
            // The iPhone Duo, closed three-quarter on the left and open on the
            // right, with dark screens, floating like the website's consoles.
            ContentSection(titleKey: "whatsnew.s1.title",
                           bulletKeys: ["whatsnew.s1.b1", "whatsnew.s1.b2", "whatsnew.s1.b3"],
                           artNames: ["whatsnew-duo-closed", "whatsnew-duo-open"],
                           artFloats: true),
            // The new logo, shown as the icon it is (SharingIcon, the same
            // picture as AppIcon since the 12-06 trial, his ask of 12-09).
            ContentSection(titleKey: "whatsnew.s2.title",
                           bulletKeys: ["whatsnew.s2.b1"],
                           artNames: ["SharingIcon"],
                           artIsAppIcon: true),
            ContentSection(titleKey: "whatsnew.s3.title",
                           bulletKeys: ["whatsnew.s3.b1", "whatsnew.s3.b2", "whatsnew.s3.b3"],
                           preview: .fastForwardButton),
            ContentSection(titleKey: "whatsnew.s4.title",
                           bulletKeys: ["whatsnew.s4.b1", "whatsnew.s4.b2", "whatsnew.s4.b3"],
                           preview: .screenControlsButton),
            ContentSection(titleKey: "whatsnew.s5.title",
                           bulletKeys: ["whatsnew.s5.b1", "whatsnew.s5.b2", "whatsnew.s5.b3",
                                        "whatsnew.s5.b4", "whatsnew.s5.b5"],
                           preview: .consoleDrawings),
        ],
        // The app wears the look everywhere since 1.3.1; its notes keep it.
        wearsTheNewLook: true
    )
}

/// Once-per-update gate for the launch presentation.
enum WhatsNew {
    private static let seenVersionKey = "whatsNewLastSeenVersion"

    /// True when the launch sheet should present: the current release's
    /// notes haven't been seen yet, and this isn't a fresh install. Fresh
    /// installs (nothing stored + empty library) stamp silently instead:
    /// nothing is "new" relative to install, and the user is mid-onboarding.
    static func shouldPresentAtLaunch(libraryIsEmpty: Bool) -> Bool {
        let seen = UserDefaults.standard.string(forKey: seenVersionKey)
        guard seen != WhatsNewContent.current.version else { return false }
        if seen == nil && libraryIsEmpty {
            markSeen()
            return false
        }
        return true
    }

    /// Stamped at presentation, not dismissal: a force-kill with the sheet
    /// up must not re-show it forever, and the Settings row keeps the notes
    /// reachable anytime.
    static func markSeen() {
        UserDefaults.standard.set(WhatsNewContent.current.version, forKey: seenVersionKey)
    }

    #if DEBUG
    /// Settings → Debug: re-arm the launch presentation for testing.
    static func debugResetSeen() {
        UserDefaults.standard.removeObject(forKey: seenVersionKey)
    }
    #endif
}

struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    /// The bullet type size, scaled by the reader's Dynamic Type setting. Drives
    /// the inline tag's own size, and its presence is also what makes the tag
    /// re-render when that setting changes.
    @ScaledMetric(relativeTo: .subheadline) private var tagPointSize: CGFloat = 15
    private let content = WhatsNewContent.current

    /// What the localized bullets carry where the Pro tag belongs.
    ///
    /// A token rather than a trailing word, because the tag is not a word: it can
    /// sit at the end of a sentence (the skin and controller-layout bullets) or in
    /// the middle of one (the rewind bullet says "thirty with X, on all six
    /// consoles"), and only the string knows which.
    ///
    /// ⚠ **EVERY MENTION OF RETRO PAL PRO IN THIS SHEET GOES THROUGH THIS
    /// TOKEN. Never write the product's name into a bullet as words** (decided on device,
    /// 2026-08-28). Two reasons, and the second is why it is a rule rather than
    /// a preference. The tag is how a player TELLS a Pro line from a free one at
    /// a glance, so a bullet that says the name in prose reads as an ordinary
    /// sentence and the gate disappears. And the adjustable-rewind bullet had
    /// already made the subtler mistake this prevents: written as "up to your 30
    /// with Pro" it sounded like everyone gets the feature and Pro merely gets
    /// longer, when the choice itself is the Pro part and a free player has no
    /// row at all. The standing rule is also written into the release checklist, beside the
    /// per-release obligation to rewrite these strings.
    private static let proToken = "{PRO}"
    /// A second token (2026-09-10): the palette symbol the library's bar
    /// wears, drawn INSIDE the sentence that tells the reader where the looks
    /// are, so the bullet shows the button rather than describing it. Same
    /// symbol as `paletteButton` and the themed bars' circle, by name.
    private static let paletteToken = "{PALETTE}"
    private static let paletteSymbol = "paintpalette"
    /// The product's full name, deliberately not localized: it is a proper noun,
    /// and it is the same three words on every store in the world.
    static let proTagName = "Retro Pal Pro"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if content.wearsTheNewLook {
                // The library's moving ground under the notes, the sections on
                // glass, the subtree dark: the release's look, worn by the sheet
                // that announces it. Scoped to this subtree, never the window.
                sheetBody
                    .background(LibraryLandscapeBackground(isPaused: reduceMotion, dimmed: true)
                                    .ignoresSafeArea())
                    .environment(\.colorScheme, .dark)
            } else {
                sheetBody
            }
        }
        // B closes it, as the button at its foot does (`ControllerNavigator`).
        .controllerBack { dismiss() }
    }

    private var sheetBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("whatsnew.title", comment: ""))
                        .font(.title2.weight(.bold))
                    Text(String(format: NSLocalizedString("whatsnew.version", comment: ""), content.version))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 28)

                if let noticeKey = content.noticeKey {
                    noticeView(noticeKey)
                }

                ForEach(content.sections.indices, id: \.self) { index in
                    sectionView(content.sections[index])
                }

                Text(NSLocalizedString("whatsnew.footer", comment: ""))
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                // Same treatment as the skin picker's OK button (purple→blue
                // gradient, radius 12) so the dismiss reads as the app's
                // standard confirm.
                FocusableButton(isDefault: true) {
                    dismiss()
                } label: {
                    Text(NSLocalizedString("whatsnew.dismiss", comment: ""))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(LinearGradient(colors: [.purple, .blue],
                                                   startPoint: .leading, endPoint: .trailing))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// The notice: quiet, not a banner. It is information the reader is owed,
    /// not an announcement competing with the release, so it takes a soft filled
    /// card and secondary text rather than a tint or a badge. Deliberately no
    /// price and no button: this sheet is release notes, and the Pro sheet is
    /// where an offer belongs.
    ///
    /// No icon either, since 2026-08-19. An info glyph in front of a sentence
    /// that is already quiet and already in a card was the one part of this
    /// treatment that pointed AT itself, which is the opposite of what the
    /// restraint above is for.
    private func noticeView(_ key: String) -> some View {
        Text(NSLocalizedString(key, comment: ""))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    /// A section, on a glass card in the new look, bare otherwise.
    @ViewBuilder
    private func sectionView(_ section: WhatsNewContent.ContentSection) -> some View {
        if content.wearsTheNewLook {
            LandscapeChrome.card(nil) { sectionContent(section) }
        } else {
            sectionContent(section)
        }
    }

    private func sectionContent(_ section: WhatsNewContent.ContentSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // A new console's drawing opens its section, above the title
            // (asked 2026-09-27): it names the section before the words do.
            if !section.artNames.isEmpty {
                if section.artIsAppIcon, let name = section.artNames.first {
                    appIconArt(name)
                } else {
                    artRow(section.artNames, floats: section.artFloats, still: reduceMotion)
                }
            }
            if let preview = section.preview {
                previewView(preview)
            }
            Text(NSLocalizedString(section.titleKey, comment: ""))
                .font(.headline)
            ForEach(section.bulletKeys, id: \.self) { key in
                let raw = NSLocalizedString(key, comment: "")
                HStack(alignment: .top, spacing: 10) {
                    Text("•")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.accentColor)
                    bulletText(raw)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        // The tag is an image, so VoiceOver would skip it and read
                        // a sentence with a hole where the product name was.
                        .accessibilityLabel(Self.plainText(raw))
                }
            }
        }
    }

    /// One bullet, with the Pro tag dropped in wherever the string carries the
    /// token.
    ///
    /// The tag arrives as an IMAGE inside the `Text` run, and that is the point:
    /// a padded, rounded tag can only take part in the paragraph's own line
    /// breaking if it is part of the run. A sibling view in a stack could sit
    /// before the whole block or after it, never inside the sentence, and the
    /// rewind bullet needs it inside.
    ///
    /// Falls back to the words alone if the render fails, so the sentence is
    /// never left with a hole in it.
    private func bulletText(_ raw: String) -> Text {
        // Walk the string, emitting the words up to the next token, then the
        // token's own Text, until none is left. Two tokens, the same walk.
        var result = Text("")
        var rest = raw[...]
        while !rest.isEmpty {
            let pro = rest.range(of: Self.proToken)
            let palette = rest.range(of: Self.paletteToken)
            var next: (range: Range<Substring.Index>, text: Text)?
            if let pro, let palette {
                next = pro.lowerBound <= palette.lowerBound ? (pro, proText) : (palette, paletteText)
            } else if let pro {
                next = (pro, proText)
            } else if let palette {
                next = (palette, paletteText)
            }
            guard let next else {
                result = result + Text(String(rest))
                break
            }
            result = result + Text(String(rest[rest.startIndex..<next.range.lowerBound])) + next.text
            rest = rest[next.range.upperBound...]
        }
        return result
    }

    /// The Pro tag as a Text run; the words alone if the render failed, so the
    /// sentence is never left with a hole in it.
    ///
    /// If the tag ever reads as sitting too high on the line, the knob is
    /// `.baselineOffset(_:)` on THIS Text and nothing else: an image
    /// interpolated into a run hangs its bottom edge on the baseline, so a
    /// capsule taller than the cap height rides above it by design. Left at
    /// the natural default rather than nudged by a number nobody measured.
    private var proText: Text {
        guard let tag = proTagImage else { return Text(Self.proTagName) }
        return Text("\(tag)")
    }

    /// The palette symbol as a Text run, at the bullet's own type size.
    private var paletteText: Text {
        Text(Image(systemName: Self.paletteSymbol))
    }

    /// The bullet as words only: the VoiceOver reading, and the fallback. The
    /// palette token leaves no word behind: its sentence already says "the
    /// palette button".
    private static func plainText(_ raw: String) -> String {
        raw.replacingOccurrences(of: proToken, with: proTagName)
           .replacingOccurrences(of: " " + paletteToken, with: "")
           .replacingOccurrences(of: paletteToken, with: "")
    }

    /// The tag, rendered at the bullet's own type size so it grows with the
    /// reader's Dynamic Type setting instead of staying a fixed sticker.
    ///
    /// Every colour in it is a literal rather than a semantic one, deliberately:
    /// `ImageRenderer` draws into a fresh environment that does not inherit the
    /// sheet's colour scheme, so a semantic colour here would render its light
    /// appearance and then sit on a dark sheet.
    private var proTagImage: Image? {
        let renderer = ImageRenderer(content: ProInlineTag(pointSize: tagPointSize))
        renderer.scale = displayScale
        guard let rendered = renderer.uiImage else { return nil }
        return Image(uiImage: rendered).renderingMode(.original)
    }

    /// The section's machines, sharing the width evenly and aligned on their
    /// BOTTOM edge, because the two drawings are different heights and hanging
    /// them from the top would leave one floating.
    ///
    /// Hidden from VoiceOver on purpose: the bullet above already names both
    /// consoles, so announcing them again is repetition, not information.
    /// The app's icon as the home screen draws it: the continuous corner of
    /// an iOS icon (22.37 % of the side), a hairline edge so its dark sky
    /// holds its shape on the dark sheet, and a soft shadow. Hidden from
    /// VoiceOver like the consoles: the title names it.
    private func appIconArt(_ name: String) -> some View {
        let side: CGFloat = 96
        let shape = RoundedRectangle(cornerRadius: side * 0.2237, style: .continuous)
        return Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: Color(red: 0.02, green: 0.01, blue: 0.06).opacity(0.55), radius: 8, y: 6)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }

    /// A section's new control, drawn as the app draws it. Hidden from
    /// VoiceOver like the art: the bullets name each one.
    @ViewBuilder
    private func previewView(_ preview: WhatsNewContent.ContentSection.Preview) -> some View {
        Group {
            switch preview {
            case .fastForwardButton: fastForwardPreview
            case .screenControlsButton: screenControlsPreview
            case .consoleDrawings: consoleDrawingsPreview
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    /// The fast-forward disc on a Game Boy Advance in the Nostalgia dress
    /// (the default look), at rest then lit, the colours the console draws
    /// (`TouchControlsView`: the disc is the dress's menu-button colour, the
    /// glyph at rest its surround ink, the lit glyph the shell colour, which
    /// reads on that disc as is). Literal colours: the dress's own values.
    private var fastForwardPreview: some View {
        let shell = Color(red: 0x75 / 255, green: 0x58 / 255, blue: 0xEB / 255)
        let disc = Color(red: 0xC4 / 255, green: 0xBF / 255, blue: 0xCF / 255)
        let resting = Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x10 / 255)
        func button(_ glyph: Color) -> some View {
            Circle()
                .fill(disc)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 1))
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: "forward.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(glyph))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1.5)
        }
        return HStack(spacing: 14) {
            button(resting)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
            button(shell)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(shell))
    }

    /// The pause menu's button, the same recipe as `OverlayMenuView.makeButton`
    /// (white 15 % fill, medium corners, white title and symbol), on the
    /// menu's dark ground. The title wraps rather than shrinks (clarity
    /// over brevity: some languages are long).
    private var screenControlsPreview: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.3.group")
            Text(NSLocalizedString("overlay.screenControls", comment: ""))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: 280)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.15)))
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.black.opacity(0.55)))
    }

    /// The thirteen drawings, in the library's console order, seven over six.
    /// Flexible columns, so they shrink with the card: the narrowest card
    /// (iPhone SE, about 244 points inside) still holds seven a row.
    private static let drawingOrder = ["gba", "gb", "gbc", "nds", "snes", "nes", "ps1",
                                       "n64", "md", "sms", "gg", "psp", "n3ds"]

    private var consoleDrawingsPreview: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7),
                  spacing: 10) {
            ForEach(Self.drawingOrder, id: \.self) { system in
                Image("console-\(system)")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 28)
            }
        }
    }

    @ViewBuilder
    private func artRow(_ names: [String], floats: Bool, still: Bool) -> some View {
        if floats {
            // The iPhone Duo pair: each at the same height and its own width,
            // centred together (equal halves left the closed one far from the
            // open one), each drifting on its own cycle.
            HStack(alignment: .bottom, spacing: 28) {
                ForEach(Array(names.enumerated()), id: \.element) { index, name in
                    FloatingArt(phase: index, still: still) {
                        Image(name).resizable().scaledToFit().frame(height: 120)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .accessibilityHidden(true)
        } else {
            HStack(alignment: .bottom, spacing: 16) {
                ForEach(names, id: \.self) { name in
                    Image(name)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 92)
                }
            }
            .padding(.top, 6)
            .accessibilityHidden(true)
        }
    }
}

/// A drawing that drifts on its own slow cycle, the website hero's floating
/// consoles (`retropal-website`, HomePage.astro, `float-a` / `float-b`): a few
/// points up and sideways with a slight tilt, eased there and back, each
/// drawing on its own period so the two never move together, and a soft
/// shadow under it. Driven by the clock (TimelineView), so it needs no state
/// and stops with the view.
private struct FloatingArt<Content: View>: View {
    /// 0 = the site's `float-a` (8.5 s), 1 = `float-b` (10.5 s, starts high).
    let phase: Int
    /// Reduce Motion: held at the start of its cycle, the same tilt and shadow.
    var still: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        TimelineView(.animation(paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            let a = phase % 2 == 0
            let period = a ? 8.5 : 10.5
            // ease-in-out there and back (CSS `alternate`): 0 → 1 → 0.
            let u = (1 - cos(t / period * .pi)) / 2
            let x = a ? 4 * u : -5 * u
            let y = a ? -14 * u : -10 + 16 * u
            let angle = a ? -6 + 4 * u : 5 + 4 * u
            content()
                .shadow(color: Color(red: 0.02, green: 0.01, blue: 0.06).opacity(0.55), radius: 7, y: 7)
                .rotationEffect(.degrees(angle))
                .offset(x: x, y: y)
        }
    }
}

/// The inline "Retro Pal Pro" tag: the crown the app uses for Pro everywhere,
/// and the product's full name, inside one capsule.
///
/// It replaces a bare trailing "Pro." that assumed the reader already knew what
/// Pro was. The crown and the words carry the same recipe as the Settings
/// premium rows (gold wash, gold border, gold gradient on the content), so the
/// tag reads as the same product mark rather than a new one invented for this
/// sheet.
///
/// Sized entirely in multiples of the surrounding text's point size, because it
/// is rendered to an image at whatever size that text currently is.
private struct ProInlineTag: View {
    let pointSize: CGFloat

    var body: some View {
        HStack(spacing: pointSize * 0.22) {
            Image(systemName: "crown.fill")
                .font(.system(size: pointSize * 0.70, weight: .semibold))
            Text(WhatsNewSheet.proTagName)
                .font(.system(size: pointSize * 0.82, weight: .semibold))
        }
        .foregroundStyle(ProPalette.crownGradient)
        .padding(.horizontal, pointSize * 0.40)
        .padding(.vertical, pointSize * 0.18)
        .background(Capsule().fill(ProPalette.gold.opacity(0.14)))
        .overlay(Capsule().strokeBorder(ProPalette.gold.opacity(0.45), lineWidth: 1))
    }
}
