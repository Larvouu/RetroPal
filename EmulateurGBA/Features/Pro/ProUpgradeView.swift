//
//  ProUpgradeView.swift
//  EmulateurGBA
//
//  Orchestrator for the Pro upgrade sheet. Routes between portrait and
//  landscape layouts; branches landscape between contextual (9 triggered
//  sheets) and comparison (.tappedLockedFeature) treatments. Composes
//  reusable components from Features/Pro/Components/ so portrait and
//  landscape share a single source of truth for every visual atom.
//
//  Portrait: single scroll with crown → pitch → benefits → CTAs.
//  Landscape contextual: 2-column — the "everything else" benefit list on
//    the left, the compact Free→Pro hero + headline on the right with the
//    price pinned right/bottom. sessionMilestone → full bundle card left.
//  Landscape comparison: 3-column — the always-included baseline (Free==Pro)
//    in a neutral card, what Pro adds in the neon card, and a purchase panel
//    (brand + price) on the right.
//

import SwiftUI
import StoreKit

struct ProUpgradeView: View {
    let context: ProPromptContext
    private let isNested: Bool

    @ObservedObject private var proManager = ProManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showComparison: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The iPhone Duo window this sheet is in, read by the sheet itself (it is
    /// presented from UIKit too, where no environment reaches it); nil on
    /// every other device, where nothing below changes (review 2026-11-27).
    @State private var duoWindow: DuoWindow?

    /// The "use your whole screen" sheet's showcase (`.customizeControls`,
    /// 1.3.6 part B): the console's Retro Pal layout on this device, with the
    /// game's picture. Given by the game (its console, its frame on screen);
    /// read from the library outside a game; nil when no layout is bundled
    /// for this device, where the sheet keeps its former hero card.
    /// Held once per presentation (`StateObject` builds it on first
    /// appearance only), so the library is read once, not on every redraw.
    @StateObject private var showcaseBox: ShowcaseBox
    private var showcase: ControlsShowcase.Content? { showcaseBox.content }

    /// `showcase`: the game's own (its console, its frame on screen).
    /// `showcaseFromLibrary`: false from a game, whose console is the one to
    /// show; with no layout for it yet the sheet keeps its former hero rather
    /// than show another console's. True elsewhere (Settings): the library's
    /// last played game.
    init(context: ProPromptContext = .tappedLockedFeature, isNested: Bool = false,
         showcase: ControlsShowcase.Content? = nil, showcaseFromLibrary: Bool = true) {
        self.context = context
        self.isNested = isNested
        _showcaseBox = StateObject(wrappedValue: ShowcaseBox(context: context, isNested: isNested,
                                                             given: showcase,
                                                             fromLibrary: showcaseFromLibrary))
    }

    final class ShowcaseBox: ObservableObject {
        let content: ControlsShowcase.Content?
        init(context: ProPromptContext, isNested: Bool, given: ControlsShowcase.Content?,
             fromLibrary: Bool) {
            guard context == .customizeControls, !isNested else { content = nil; return }
            if let given { content = given; return }
            content = fromLibrary
                ? ControlsShowcase.contentOutsideGame(context: PersistenceController.shared.container.viewContext)
                : nil
        }
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            // The library's moving ground in the chosen look, under a dark
            // film (2026-09-07), in place of the flat night gradient: the
            // sheet joins the redesign; its gold stays its own.
            LibraryLandscapeBackground(isPaused: reduceMotion, dimmed: true)

            if duoWindow != nil {
                // The iPhone Duo (review 2026-11-27): the layout follows the
                // SHEET's own shape, since the inner screen's sheet is a card
                // that can be wider than tall with a regular height; and the
                // portrait layouts try a tighter form before they scroll, so
                // the offer and its buttons are on screen at once.
                GeometryReader { geo in
                    if geo.size.width > geo.size.height {
                        landscapeLayout
                    } else {
                        duoPortraitLayout
                    }
                }
            } else if verticalSizeClass == .compact {
                landscapeLayout
            } else {
                portraitLayout
            }
        }
        // Zero-size and touch-free; reads nil off a Duo.
        .background(DuoWindowSizeReader(window: $duoWindow).frame(width: 0, height: 0))
        .environment(\.colorScheme, .dark)
        // B closes the sheet, as its close button does (`ControllerNavigator`).
        .controllerBack { dismiss() }
        .sheet(isPresented: $showComparison) {
            // Nested comparison sheet (from "See all benefits" link).
            // Same view re-presented with the comparison context — inherits
            // whatever layout the device orientation demands.
            ProUpgradeView(context: .tappedLockedFeature, isNested: true)
                .presentationDetents([.large])
        }
        .onChange(of: proManager.isPro) { newValue in
            if newValue {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { dismiss() }
            }
        }
        .onAppear {
            guard !isNested else { return }   // skip the "see all benefits" drill-down
            proManager.activeTrigger = context
            Analytics.signal("pro_sheet_shown", ["trigger": context.analyticsID])
        }
    }

    // MARK: - Portrait layout

    /// Every contextual trigger with a single featured benefit gets the card-led
    /// treatment (a Free→Pro hero + the bundle strip). sessionMilestone (no
    /// featured benefit) and the deliberate .tappedLockedFeature comparison keep
    /// the comparison table in a card; sessionMilestone → a full-bundle card.
    @ViewBuilder
    private var portraitLayout: some View {
        if case .firstSessionCard = context {
            firstSessionPortrait
        } else if let showcase {
            showcasePortrait(showcase)
        } else if heroConfig != nil {
            contextualCardPortrait
        } else if context == .tappedLockedFeature {
            comparisonCardPortrait
        } else {
            sessionMilestonePortrait
        }
    }

    /// Card-led contextual sheet: a Free→Pro hero card for the triggered
    /// benefit, the earned headline, the "everything else" bundle strip (two
    /// rows of badges since the skins benefit), the CTA strip, and the
    /// (mandatory) legal footer. Compact metrics throughout so everything
    /// stays visible without scrolling down to SE-class heights; the
    /// ScrollView remains as a safety net (large Dynamic Type).
    ///
    /// The stack stretches to the full sheet height (GeometryReader) so the
    /// two flexible spacers can absorb the slack on tall sheets: the CTA
    /// block lands in the bottom thumb zone and the hero group sits visually
    /// balanced instead of hugging the top with dead space below. On short
    /// heights the spacers collapse to their minimums and the ScrollView
    /// takes over, exactly as before.
    private var contextualCardPortrait: some View {
        GeometryReader { geo in
            ScrollView {
                contextualPortraitStack(tight: false)
                .frame(width: geo.size.width)
                .frame(minHeight: geo.size.height)
            }
        }
    }

    /// The contextual sheet's column. `tight` is the iPhone Duo's second fit
    /// (review 2026-11-27): the compact hero card and closer spacing; `false`
    /// is the column every iPhone and iPad shows.
    private func contextualPortraitStack(tight: Bool) -> some View {
                VStack(spacing: tight ? 10 : 14) {
                    Spacer(minLength: tight ? 8 : 16)

                    if let hero = heroConfig {
                        ProFeatureHeroCard(reduceMotion: reduceMotion, compact: tight,
                                           icon: hero.icon, title: hero.title,
                                           freeLabel: hero.free, proLabel: hero.pro)
                            .padding(.horizontal, 24)
                    }

                    VStack(spacing: 8) {
                        Text(headline)
                            .font(.title3.bold())
                            .foregroundStyle(ProPalette.crownGradient)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 28)

                    // Everything else Pro unlocks — a glanceable icon strip so the
                    // full bundle stays visible (value-stacking to justify the
                    // price) without bringing back a text wall.
                    VStack(spacing: 8) {
                        Text(NSLocalizedString("pro.compare.sectionDivider", comment: ""))
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.55))
                        ProBenefitStrip(items: otherBenefits.map {
                            ProBenefitStrip.Item(icon: $0.icon, label: $0.shortText)
                        })
                    }
                    .padding(.horizontal, 20)

                    Spacer(minLength: tight ? 4 : 8)

                    ProCTAStrip(compact: false, onDismiss: { dismiss() })

                    Button {
                        showComparison = true
                    } label: {
                        Text(NSLocalizedString("pro.seeAllBenefits", comment: ""))
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.65))
                            .underline()
                    }

                    legalFooter
                        .padding(.bottom, 10)
                }
    }

    // MARK: - Comparison sheet (deliberate "see all Pro" — high intent)

    /// The full Free-vs-Pro table wrapped in a premium card. This is the
    /// analytical surface, so the table IS the right content; the card frame
    /// just brings it into the same visual language. Static (no motion) — a
    /// dense table is for reading, not spectacle.
    /// Compact metrics throughout (row padding 3, row spacing 4, tighter card +
    /// section paddings) so the full table, CTA and legal footer fit the portrait
    /// sheet without scrolling; the ScrollView stays as a safety net for the
    /// smallest devices / large Dynamic Type.
    private var comparisonCardPortrait: some View {
        ScrollView {
            comparisonPortraitStack(tight: false)
        }
    }

    /// The comparison sheet's column; `tight` as in `contextualPortraitStack`
    /// (the header closer to the top, the table's rows closer together).
    private func comparisonPortraitStack(tight: Bool) -> some View {
            VStack(spacing: tight ? 10 : 14) {
                // Header slightly smaller than before (headline + a 22pt crown)
                // in exchange for more air around it, keeping the no-scroll fit.
                HStack(spacing: 8) {
                    AnimatedCrown(size: 22)
                    Text(NSLocalizedString("prompt.generic.title", comment: ""))
                        .font(.headline)
                        .foregroundStyle(ProPalette.crownGradient)
                }
                .padding(.top, tight ? 12 : 24)
                .padding(.bottom, tight ? 2 : 6)

                comparisonTable(rowPadding: tight ? 2 : 3, rowSpacing: tight ? 3 : 4)
                    .padding(.vertical, 12)
                    .background(proCardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(proCardBorder)
                    .shadow(color: Color(red: 0.45, green: 0.2, blue: 0.85).opacity(0.35), radius: 14, y: 6)
                    .padding(.horizontal, 16)

                Spacer(minLength: 4)

                ProCTAStrip(compact: false, onDismiss: { dismiss() })
                    .padding(.bottom, 4)

                legalFooter
                    .padding(.bottom, 10)
            }
    }

    // MARK: - Session-milestone sheet (no single feature — sell the whole bundle)

    /// A "you've played a while" moment where the whole bundle is the pitch, so
    /// the hero is a premium card listing every benefit under the milestone
    /// headline.
    private var sessionMilestonePortrait: some View {
        ScrollView {
            milestonePortraitStack(tight: false)
        }
    }

    /// The milestone sheet's column; `tight` as in `contextualPortraitStack`
    /// (the bundle card in its dense form, its short labels).
    private func milestonePortraitStack(tight: Bool) -> some View {
            VStack(spacing: tight ? 12 : 22) {
                VStack(spacing: 8) {
                    Text(headline)
                        .font(.title3.bold())
                        .foregroundStyle(ProPalette.crownGradient)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, tight ? 16 : 28)
                .padding(.horizontal, 28)

                bundleCard(dense: tight)
                    .padding(.horizontal, 24)

                Spacer(minLength: tight ? 6 : 12)

                ProCTAStrip(compact: false, onDismiss: { dismiss() })
                    .padding(.bottom, 8)

                legalFooter
                    .padding(.bottom, 16)
            }
    }

    // MARK: - First-session card (1.3.6, his decision of 2026-12-05)

    /// The card's lines, from what the player did (`FirstSessionProCard`).
    /// Each names what Pro adds AGAINST what the player has free, where there
    /// is a free amount to compare (rewind, slots). Four lines only, so the
    /// full line is kept at the compact sizes too (landscape, the Duo):
    /// `shortText` drops exactly the "(you have 5)" the card is built on.
    private var firstSessionBenefits: [Benefit] {
        guard case .firstSessionCard(let usage) = context else { return [] }
        return FirstSessionProCard.benefits(for: usage).map { line in
            let icon: String, text: String
            switch line {
            case .rewind:
                icon = "backward.fill"; text = NSLocalizedString("prompt.firstSession.rewind", comment: "")
            case .slots:
                icon = "tray.2"; text = NSLocalizedString("prompt.firstSession.slots", comment: "")
            case .speeds:
                icon = "gauge.high"; text = NSLocalizedString("prompt.firstSession.speeds", comment: "")
            case .controls:
                icon = "gamecontroller"; text = NSLocalizedString("prompt.firstSession.controls", comment: "")
            case .cheats:
                icon = allBenefits[3].icon; text = allBenefits[3].text
            }
            return Benefit(icon: icon, text: text, shortText: text)
        }
    }

    /// The free promise first (title, then the line saying what stays free),
    /// then "Pro adds" and the player's lines in the bundle card's look.
    private func firstSessionHeader(tight: Bool) -> some View {
        VStack(spacing: 8) {
            Text(headline)
                .font(tight ? .title3.bold() : .title2.bold())
                .foregroundStyle(ProPalette.crownGradient)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, tight ? 16 : 28)
        .padding(.horizontal, 28)
    }

    /// The player's lines are what sells this card (each built from what they
    /// did, "you have 5"), so upright on a full sheet it takes the room:
    /// `dense` is the landscape and Duo-tight form, otherwise the large one
    /// (his review of 2026-12-09: the empty band above the buy buttons).
    private func firstSessionCard(dense: Bool) -> some View {
        VStack(alignment: .leading, spacing: dense ? 10 : 17) {
            Text(NSLocalizedString("prompt.firstSession.lead", comment: ""))
                .font(dense ? .subheadline.weight(.semibold) : .callout.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if dense {
                benefitRows(firstSessionBenefits, compact: true)
            } else {
                firstSessionLargeRows
            }
        }
        .padding(.vertical, dense ? 14 : 24)
        .padding(.horizontal, dense ? 16 : 22)
        .frame(maxWidth: .infinity)
        .background(proCardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(proCardBorder)
        .shadow(color: Color(red: 0.45, green: 0.2, blue: 0.85).opacity(dense ? 0.22 : 0.35),
                radius: dense ? 7 : 14, y: dense ? 4 : 6)
    }

    /// `benefitRows` half a size up (his review of 2026-12-09: the full size
    /// up was too big), for this card only: the other sheets' lists keep
    /// their metrics.
    private var firstSessionLargeRows: some View {
        VStack(alignment: .leading, spacing: 15) {
            ForEach(firstSessionBenefits, id: \.text) { benefit in
                HStack(spacing: 13) {
                    ZStack {
                        Circle().fill(ProPalette.gold.opacity(0.12))
                        Circle().strokeBorder(ProPalette.gold.opacity(0.35), lineWidth: 1)
                        Image(systemName: benefit.icon)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(ProPalette.crownGradient)
                    }
                    .frame(width: 38, height: 38)
                    Text(benefit.text)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// Where Pro stays afterwards, so "Not now" costs the player nothing.
    private var firstSessionFootnote: some View {
        Text(NSLocalizedString("prompt.firstSession.footer", comment: ""))
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 28)
    }

    private var firstSessionPortrait: some View {
        GeometryReader { geo in
            ScrollView {
                firstSessionPortraitStack(tight: false)
                    .frame(width: geo.size.width)
                    .frame(minHeight: geo.size.height)
            }
        }
    }

    /// The promise at the top, the plans at the bottom, and the card with its
    /// footnote centred in the height between them (his review of
    /// 2026-12-09): two equal flexible spacers. The tight form (a short Duo
    /// sheet) keeps its packed column.
    private func firstSessionPortraitStack(tight: Bool) -> some View {
        VStack(spacing: tight ? 12 : 20) {
            firstSessionHeader(tight: tight)
            if !tight { Spacer(minLength: 0) }
            firstSessionCard(dense: tight)
                .padding(.horizontal, 24)
            firstSessionFootnote
            Spacer(minLength: tight ? 6 : 0)
            ProCTAStrip(compact: false, onDismiss: { dismiss() })
                .padding(.bottom, 8)
            legalFooter
                .padding(.bottom, 16)
        }
    }

    /// On its side: the promise, the player's lines and the footnote on the
    /// LEFT, the plans on the RIGHT, as the milestone sheet splits.
    private var landscapeFirstSessionCard: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    firstSessionHeader(tight: true)
                    firstSessionCard(dense: true)
                        .padding(.horizontal, 16)
                    // Under "Pro adds" (his review of 2026-12-09), the
                    // right column holding the plans only.
                    firstSessionFootnote
                }
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 0) {
                Spacer(minLength: 12)
                Divider().background(Color.white.opacity(0.08))
                ScrollView {
                    VStack(spacing: 0) {
                        ProCTAStrip(compact: true, onDismiss: { dismiss() })
                            .padding(.top, 8).padding(.bottom, 4)
                        legalFooter.padding(.bottom, 8)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - "Use your whole screen" (customizeControls, 1.3.6 part B)

    /// The title, then the line on what a layout of one's own does (place
    /// anything anywhere, any size and opacity).
    private func showcaseHeader(_ content: ControlsShowcase.Content, tight: Bool) -> some View {
        VStack(spacing: 8) {
            Text(DeviceWording.string("prompt.controls.showcase.title"))
                .font(.title3.bold())
                .foregroundStyle(ProPalette.crownGradient)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(NSLocalizedString("prompt.controls.showcase.subtitle", comment: ""))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, tight ? 14 : 24)
        .padding(.horizontal, 24)
    }

    /// The time-saver, naming the console (his copy of 2026-12-09), right
    /// above the picture it points to ("below").
    private func showcaseReady(_ content: ControlsShowcase.Content) -> some View {
        showcaseLine(icon: "sparkles",
                     text: String(format: NSLocalizedString("prompt.controls.showcase.ready", comment: ""),
                                  ConsoleChoiceList.name(content.system)))
    }

    /// The device's windows under their name, "Retro Pal Pro layout".
    private func showcaseMockup(_ content: ControlsShowcase.Content) -> some View {
        VStack(spacing: 6) {
            Text(NSLocalizedString("prompt.controls.showcase.label", comment: ""))
                .font(.caption.weight(.semibold))
                .foregroundStyle(ProPalette.crownGradient)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ControlsShowcaseStrip(content: content)
        }
    }

    /// Remapping, the secondary line (his call, 12-07), under the picture.
    private var showcaseRemap: some View {
        showcaseLine(icon: "gamecontroller", text: NSLocalizedString("prompt.controls.showcase.remap", comment: ""))
    }

    private func showcaseLine(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ProPalette.crownGradient)
                .frame(width: 22)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func showcasePortrait(_ content: ControlsShowcase.Content) -> some View {
        GeometryReader { geo in
            ScrollView {
                showcasePortraitStack(content, tight: false)
                    .frame(width: geo.size.width)
                    .frame(minHeight: geo.size.height)
            }
        }
    }

    /// Upright: the header, the time-saver line, the device's windows under
    /// their name (the upright one beside the one on its side for the DS and
    /// the 3DS), remapping, the offer.
    private func showcasePortraitStack(_ content: ControlsShowcase.Content, tight: Bool) -> some View {
        VStack(spacing: tight ? 12 : 18) {
            showcaseHeader(content, tight: tight)
            showcaseReady(content)
                .padding(.horizontal, 28)
            showcaseMockup(content)
                .frame(maxHeight: tight ? 220 : 280)
                .padding(.horizontal, 20)
            showcaseRemap
                .padding(.horizontal, 28)
            Spacer(minLength: tight ? 6 : 10)
            ProCTAStrip(compact: false, onDismiss: { dismiss() })
            Button {
                showComparison = true
            } label: {
                Text(NSLocalizedString("pro.seeAllBenefits", comment: ""))
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.65))
                    .underline()
            }
            legalFooter
                .padding(.bottom, 10)
        }
    }

    /// On its side: the header, the windows and the lines on the LEFT, the
    /// offer on the RIGHT. Fixed shares of the width (58 / 42): with two
    /// flexible columns the showcase took the room first and squeezed the
    /// buy buttons to a sliver (his device check, 2026-12-09). Each column
    /// is centred when it fits and scrolls when it does not, so the offer is
    /// whole on the smallest phone and at large text sizes.
    private func landscapeShowcase(_ content: ControlsShowcase.Content) -> some View {
        GeometryReader { outer in
            let leftWidth = outer.size.width * 0.58
            HStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        showcaseHeader(content, tight: true)
                        showcaseReady(content)
                            .padding(.horizontal, 20)
                        showcaseMockup(content)
                            .frame(maxHeight: max(140, outer.size.height * 0.48))
                            .padding(.horizontal, 16)
                        showcaseRemap
                            .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 12)
                    .frame(width: leftWidth)
                    .frame(minHeight: outer.size.height)
                }
                .frame(width: leftWidth)

                ScrollView {
                    VStack(spacing: 10) {
                        AnimatedCrown(size: 26)
                        Text(NSLocalizedString("prompt.generic.title", comment: ""))
                            .font(.headline)
                            .foregroundStyle(ProPalette.crownGradient)
                        ProCTAStrip(compact: true, onDismiss: { dismiss() })
                        Button {
                            showComparison = true
                        } label: {
                            Text(NSLocalizedString("pro.seeAllBenefits", comment: ""))
                                .font(.footnote)
                                .foregroundColor(.white.opacity(0.65))
                                .underline()
                        }
                        legalFooter
                    }
                    .padding(.vertical, 14)
                    .frame(width: outer.size.width - leftWidth)
                    .frame(minHeight: outer.size.height)
                }
                .frame(width: outer.size.width - leftWidth)
                .background(Color.white.opacity(LandscapeChrome.cardFill * 0.5))
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(LandscapeChrome.cardStroke)).frame(width: 1)
                }
            }
        }
    }

    // MARK: - iPhone Duo, upright sheets

    /// The upright sheets on the iPhone Duo (review 2026-11-27): the column
    /// as on an iPhone when it fits the sheet, else its tighter form, and
    /// only then a scroll, which then starts with the offer and the buy
    /// buttons and leaves Restore, the benefits link and the legal links
    /// under the fold (his rule: those may need a scroll).
    @ViewBuilder
    private var duoPortraitLayout: some View {
        GeometryReader { geo in
            ViewThatFits(in: .vertical) {
                duoPortraitStack(tight: false).frame(width: geo.size.width)
                duoPortraitStack(tight: true).frame(width: geo.size.width)
                ScrollView {
                    duoPortraitStack(tight: true).frame(width: geo.size.width)
                }
            }
        }
    }

    @ViewBuilder
    private func duoPortraitStack(tight: Bool) -> some View {
        if case .firstSessionCard = context {
            firstSessionPortraitStack(tight: tight)
        } else if let showcase {
            showcasePortraitStack(showcase, tight: tight)
        } else if heroConfig != nil {
            contextualPortraitStack(tight: tight)
        } else if context == .tappedLockedFeature {
            comparisonPortraitStack(tight: tight)
        } else {
            milestonePortraitStack(tight: tight)
        }
    }

    /// Premium card listing the full Pro bundle (every benefit as a gold icon +
    /// label). Used by the session-milestone sheet (no single benefit to hero).
    ///
    /// `dense: true` is the narrow-column variant (landscape comparison): a
    /// tighter purple glow and smaller benefit rows so labels wrap to fewer
    /// lines in a ~1/3-width column.
    /// `fillHeight: true` stretches the card to its host's full height with the
    /// content centered — used so the comparison columns can be the same height.
    private func bundleCard(dense: Bool = false, fillHeight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: dense ? 10 : 14) {
            Text(NSLocalizedString("pro.compare.sectionDivider", comment: ""))
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .center)

            benefitRows(allBenefits, compact: dense)
        }
        .padding(.vertical, dense ? 14 : 22)
        .padding(.horizontal, dense ? 16 : 22)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .center)
        .background(proCardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(proCardBorder)
        .shadow(color: Color(red: 0.45, green: 0.2, blue: 0.85).opacity(dense ? 0.22 : 0.35),
                radius: dense ? 7 : 14, y: dense ? 4 : 6)
    }

    /// Vertical list of benefits (gold icon badge + label). Shared by the
    /// bundle card and the landscape "everything else" column. `compact`
    /// shrinks the icon and text so labels fit a narrow column in fewer lines.
    @ViewBuilder
    private func benefitRows(_ benefits: [Benefit], compact: Bool = false) -> some View {
        // Compact metrics tightened 2026-07-25 (spacing 9→7, badge 26→24):
        // the 7th benefit (video filters) has to fit the landscape card
        // heights where 6 fitted before.
        //
        // 2026-07-27, on device: with the 8th benefit the landscape card
        // scrolled instead of fitting. The cause was not spacing — `compact`
        // was rendering `text`, the full label with its parentheticals, in the
        // narrowest column in the app. `shortText` exists precisely for this
        // ("Codes triche (GameShark / Action Replay)" becomes "Codes de
        // triche"), so the wrapped lines were self-inflicted.
        VStack(alignment: .leading, spacing: compact ? 7 : 12) {
            ForEach(benefits, id: \.text) { benefit in
                HStack(spacing: compact ? 10 : 12) {
                    ZStack {
                        Circle().fill(ProPalette.gold.opacity(0.12))
                        Circle().strokeBorder(ProPalette.gold.opacity(0.35), lineWidth: 1)
                        Image(systemName: benefit.icon)
                            .font(.system(size: compact ? 12 : 15, weight: .medium))
                            .foregroundStyle(ProPalette.crownGradient)
                    }
                    .frame(width: compact ? 24 : 34, height: compact ? 24 : 34)

                    Text(compact ? benefit.shortText : benefit.text)
                        .font(compact ? .footnote : .subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - Shared premium card chrome

    /// Glass over the ground, tinted with the night purple the card used to
    /// be painted in (2026-09-07), so the gold border keeps its contrast and
    /// the look shows through.
    private var proCardSurface: some View {
        ZStack {
            Color.white.opacity(LandscapeChrome.cardFill)
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.08, blue: 0.22).opacity(0.55),
                         Color(red: 0.05, green: 0.03, blue: 0.11).opacity(0.55)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var proCardBorder: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(
                LinearGradient(colors: [ProPalette.gold.opacity(0.85),
                                        Color(red: 0.55, green: 0.3, blue: 1.0).opacity(0.85)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1.5)
    }

    /// A restrained, near-goldless border for the "neutral" surfaces (e.g. the
    /// Free-vs-Pro comparison column) so the gold reads as a deliberate accent
    /// reserved for the Pro side, not a default.
    private var neutralCardBorder: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
    }

    // MARK: - Landscape layout (branches on context)

    @ViewBuilder
    private var landscapeLayout: some View {
        if case .firstSessionCard = context {
            landscapeFirstSessionCard
        } else if let showcase {
            landscapeShowcase(showcase)
        } else if heroConfig != nil {
            landscapeContextualCard
        } else if context == .tappedLockedFeature {
            landscapeComparisonCard
        } else {
            landscapeMilestoneCard
        }
    }

    /// Single-benefit landscape: the "everything else" rows + see-all on the
    /// LEFT; the Free→Pro hero card (compact) + its headline on the RIGHT, with
    /// the price pinned right/bottom. The left list is vertically centered; the
    /// right column shows the card and both texts without scrolling.
    private var landscapeContextualCard: some View {
        HStack(spacing: 0) {
            // LEFT — everything else Pro unlocks. Compact rows (the 7th
            // benefit, video filters, made this 6 rows — full-size rows
            // outgrew the landscape height) inside a centering scroll: the
            // list is centered when it fits and SCROLLS instead of clipping
            // if it ever outgrows the height again (2026-07-25).
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(NSLocalizedString("pro.compare.sectionDivider", comment: ""))
                            .font(.caption2.weight(.bold)).tracking(1.2)
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .center)
                        benefitRows(otherBenefits, compact: true)

                        Button {
                            showComparison = true
                        } label: {
                            Text(NSLocalizedString("pro.seeAllBenefits", comment: ""))
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.65))
                                .underline()
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .frame(minHeight: geo.size.height)   // centers when it fits
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // RIGHT — the triggered Free→Pro hero + headline (no scroll), price below.
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    if let hero = heroConfig {
                        ProFeatureHeroCard(reduceMotion: reduceMotion, compact: true,
                                           icon: hero.icon, title: hero.title,
                                           freeLabel: hero.free, proLabel: hero.pro)
                    }
                    VStack(spacing: 6) {
                        Text(headline)
                            .font(.headline)
                            .foregroundStyle(ProPalette.crownGradient)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 20)

                Spacer(minLength: 12)

                Divider().background(Color.white.opacity(0.08))
                // The purchase block scrolls IF it has to. It fits as designed
                // at every Dynamic Type size we ship at, but this column has no
                // scroll of its own and simply clipped when the third plan was
                // added, which is a purchase button a player cannot reach. The
                // left column has carried this same treatment since 2026-07-25
                // for the same reason, and with no bounce modifier either:
                // `scrollBounceBehavior(.basedOnSize)` is the obvious tidy-up
                // here and it is iOS 16.4, while this app ships to 16.0.
                ScrollView {
                    VStack(spacing: 0) {
                        ProCTAStrip(compact: true, onDismiss: { dismiss() })
                            .padding(.top, 8).padding(.bottom, 4)
                        legalFooter.padding(.bottom, 8)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Milestone landscape: the full-bundle card on the LEFT, the milestone
    /// headline on the RIGHT with the price pinned right/bottom.
    private var landscapeMilestoneCard: some View {
        HStack(spacing: 0) {
            // LEFT — the whole bundle is the pitch.
            ScrollView {
                bundleCard()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
            }
            .frame(maxWidth: .infinity)

            // RIGHT — milestone headline (no scroll), price below.
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text(headline)
                        .font(.title3.bold())
                        .foregroundStyle(ProPalette.crownGradient)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)

                Spacer(minLength: 12)

                Divider().background(Color.white.opacity(0.08))
                // The purchase block scrolls IF it has to. It fits as designed
                // at every Dynamic Type size we ship at, but this column has no
                // scroll of its own and simply clipped when the third plan was
                // added, which is a purchase button a player cannot reach. The
                // left column has carried this same treatment since 2026-07-25
                // for the same reason, and with no bounce modifier either:
                // `scrollBounceBehavior(.basedOnSize)` is the obvious tidy-up
                // here and it is iOS 16.4, while this app ships to 16.0.
                ScrollView {
                    VStack(spacing: 0) {
                        ProCTAStrip(compact: true, onDismiss: { dismiss() })
                            .padding(.top, 8).padding(.bottom, 4)
                        legalFooter.padding(.bottom, 8)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Comparison landscape: a dedicated three-column layout for the wide space.
    /// 1) the always-included baseline (rows identical for Free and Pro) in a
    /// neutral card; 2) what Pro adds, in the full neon-luxury card; 3) the
    /// purchase panel (brand + price), which carries the sheet identity so the
    /// two tables can self-explain via their own headers.
    private var landscapeComparisonCard: some View {
        GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 0) {
                // Columns 1 & 2 — the same height (fixedSize on the row hugs the
                // taller card; both fill it), the pair floated to the vertical
                // center — inside a scroll since 2026-07-25: the bundle card
                // grew to 7 rows (video filters) and a hugged pair taller than
                // the sheet was CLIPPING top and bottom. Centered when it
                // fits, scrolls instead of clipping when it doesn't.
                ScrollView {
                    HStack(spacing: 0) {
                        // Widths follow the CONTENT, corrected 2026-07-27 on
                        // device. The baseline card holds 5 rows of short
                        // labels plus two fixed 44pt cells and has vertical
                        // room to spare; the bundle holds 8 rows of prose and
                        // is the one that overflows. It had the NARROWER
                        // column, which forced the wrapping that made it tall.
                        baselineColumnCard
                            .padding(.leading, 14)
                            .padding(.trailing, 6)
                            .frame(width: w * 0.32)

                        bundleCard(dense: true, fillHeight: true)
                            .padding(.leading, 6)
                            .padding(.trailing, 14)
                            .frame(width: w * 0.40)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 14)
                    .frame(minHeight: geo.size.height)   // centers when it fits
                }
                .frame(width: w * 0.72)

                // Column 3 — the purchase panel: centered identity + price CTA +
                // legal links. A faint surface + leading hairline make it read as
                // a deliberate panel on the right.
                VStack(spacing: 14) {
                    VStack(spacing: 8) {
                        AnimatedCrown(size: 30)
                        Text(NSLocalizedString("prompt.generic.title", comment: ""))
                            .font(.title3.bold())
                            .foregroundStyle(ProPalette.crownGradient)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 22)

                    Spacer(minLength: 8)

                    // Same reasoning as the other two landscape columns: the
                    // flexible spacers absorb the first few points, and this
                    // takes over rather than clipping the buy button. This is
                    // the narrowest column in the app (28% of the width), so it
                    // is the one where a Dynamic Type bump bites first.
                    ScrollView {
                        VStack(spacing: 14) {
                            ProCTAStrip(compact: true, onDismiss: { dismiss() })
                            legalLinksStacked
                        }
                    }

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 12)
                .frame(width: w * 0.28)
                .frame(maxHeight: .infinity)
                .background(Color.white.opacity(LandscapeChrome.cardFill * 0.5))
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(LandscapeChrome.cardStroke)).frame(width: 1)
                }
            }
        }
    }

    /// Column 1 of the landscape comparison: the always-included baseline in a
    /// neutral card, content vertically centered and filling the shared height.
    /// Compact metrics (2026-07-25): both landscape cards must FIT the
    /// smallest landscape sheet height with the 7-benefit bundle beside them —
    /// same row padding the portrait table uses, tighter row gaps.
    private var baselineColumnCard: some View {
        comparisonTable(rowPadding: 3, includePro: false, cellWidth: 44,
                        hPadding: 10, rowSpacing: 6)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .background(proCardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(neutralCardBorder)
    }

    /// Terms + Privacy stacked vertically (one above the other) for the slim
    /// landscape-comparison price column. Same links as `legalFooter`, just
    /// laid out for a narrow width.
    private var legalLinksStacked: some View {
        VStack(spacing: 4) {
            Link(destination: termsURL) {
                Text(NSLocalizedString("pro.legal.terms", comment: "")).underline()
            }
            Link(destination: privacyURL) {
                Text(NSLocalizedString("pro.legal.privacy", comment: "")).underline()
            }
        }
        .font(.caption2)
        .foregroundColor(.white.opacity(0.72))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Legal footer (App Store Guideline 3.1.2(c))

    /// Mandatory pair of links visible during the subscription purchase
    /// flow. Apple requires a functional Terms of Use (EULA) link and a
    /// functional Privacy Policy link inside the app whenever auto-renewable
    /// subscriptions are offered. Initial v1.0 submission was rejected for
    /// missing these links; this view satisfies the requirement.
    @ViewBuilder
    private var legalFooter: some View {
        HStack(spacing: 10) {
            Link(destination: termsURL) {
                Text(NSLocalizedString("pro.legal.terms", comment: ""))
                    .underline()
            }
            Text("·")
                .foregroundColor(.white.opacity(0.25))
            Link(destination: privacyURL) {
                Text(NSLocalizedString("pro.legal.privacy", comment: ""))
                    .underline()
            }
        }
        .font(.caption2)
        .foregroundColor(.white.opacity(0.72))
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }

    /// Locale-aware Terms URL. FR users land on the French CGU page; every
    /// other locale falls back to the English version on retropal.fr.
    private var termsURL: URL {
        let lang = Locale.current.language.languageCode?.identifier ?? "fr"
        let path = (lang == "fr") ? "/conditions" : "/en/terms"
        return URL(string: "https://retropal.fr\(path)")!
    }

    /// Locale-aware Privacy URL. Same fallback rule as termsURL.
    private var privacyURL: URL {
        let lang = Locale.current.language.languageCode?.identifier ?? "fr"
        let path = (lang == "fr") ? "/confidentialite" : "/en/privacy"
        return URL(string: "https://retropal.fr\(path)")!
    }

    // MARK: - Contextual content resolution

    private var headline: String {
        switch context {
        case .speedMoment(let minutes):
            return String(format: NSLocalizedString("prompt.speed.title", comment: ""), minutes)
        case .speedTapped:
            return NSLocalizedString("prompt.speedTapped.title", comment: "")
        case .saveSlotFull:
            return NSLocalizedString("prompt.slots.title", comment: "")
        case .saveSlotTapped:
            return NSLocalizedString("prompt.slotsTapped.title", comment: "")
        case .sessionMilestone(let minutes):
            return String(format: NSLocalizedString("prompt.milestone.title", comment: ""), minutes)
        case .rewindLimit:
            return NSLocalizedString("prompt.rewind.title", comment: "")
        case .cheatCodes(let gameName):
            return String(format: NSLocalizedString("prompt.cheats.title", comment: ""), gameName)
        case .cheatCodesTapped:
            return NSLocalizedString("prompt.cheatsTapped.title", comment: "")
        case .tappedLockedFeature:
            return NSLocalizedString("prompt.generic.title", comment: "")
        case .customizeControls:
            return NSLocalizedString("prompt.controls.title", comment: "")
        case .customSkins:
            return NSLocalizedString("prompt.skins.title", comment: "")
        case .videoFilters:
            return NSLocalizedString("prompt.filters.title", comment: "")
        case .externalDisplay:
            return NSLocalizedString("prompt.externalDisplay.title", comment: "")
        case .firstSessionCard:
            return NSLocalizedString("prompt.firstSession.title", comment: "")
        }
    }

    private var subtitle: String {
        switch context {
        case .speedMoment:
            return NSLocalizedString("prompt.speed.subtitle", comment: "")
        case .speedTapped:
            return NSLocalizedString("prompt.speedTapped.subtitle", comment: "")
        case .saveSlotFull:
            return NSLocalizedString("prompt.slots.subtitle", comment: "")
        case .saveSlotTapped:
            return NSLocalizedString("prompt.slotsTapped.subtitle", comment: "")
        case .sessionMilestone:
            return NSLocalizedString("prompt.milestone.subtitle", comment: "")
        case .rewindLimit:
            return NSLocalizedString("prompt.rewind.subtitle", comment: "")
        case .cheatCodes:
            return NSLocalizedString("prompt.cheats.subtitle", comment: "")
        case .cheatCodesTapped:
            return NSLocalizedString("prompt.cheatsTapped.subtitle", comment: "")
        case .tappedLockedFeature:
            return NSLocalizedString("prompt.generic.subtitle", comment: "")
        case .customizeControls:
            return NSLocalizedString("prompt.controls.subtitle", comment: "")
        case .customSkins:
            return NSLocalizedString("prompt.skins.subtitle", comment: "")
        case .videoFilters:
            return NSLocalizedString("prompt.filters.subtitle", comment: "")
        case .externalDisplay:
            return DeviceWording.string("prompt.externalDisplay.subtitle")
        case .firstSessionCard:
            return NSLocalizedString("prompt.firstSession.subtitle", comment: "")
        }
    }

    /// Per-context hero: icon, title, and the concrete Free→Pro values for the
    /// triggered benefit. `nil` for contexts with no single featured benefit
    /// (sessionMilestone, tappedLockedFeature) — those keep the comparison table.
    /// Values mirror the comparison table so the two never disagree.
    private var heroConfig: (icon: String, title: String, free: String?, pro: String)? {
        switch context {
        case .speedMoment, .speedTapped:
            return ("gauge.high",
                    NSLocalizedString("pro.benefit.speed.short", comment: ""),
                    NSLocalizedString("pro.compare.values.freeSpeeds", comment: ""),
                    NSLocalizedString("pro.compare.values.proSpeeds", comment: ""))
        case .saveSlotFull, .saveSlotTapped:
            return ("tray.2",
                    NSLocalizedString("pro.benefit.slots.short", comment: ""),
                    "2", "5")
        case .rewindLimit:
            return ("backward.fill",
                    NSLocalizedString("pro.benefit.rewind.short", comment: ""),
                    "5s", "30s")
        case .cheatCodes, .cheatCodesTapped:
            return ("command",
                    NSLocalizedString("pro.benefit.cheats.short", comment: ""),
                    nil, "✓")
        case .customizeControls:
            return ("hand.draw",
                    NSLocalizedString("pro.benefit.controls.short", comment: ""),
                    nil, "✓")
        case .customSkins:
            // Creation is the binary unlock — lock on the Free side, like the
            // cheats / controls heroes (importing stays free, but the hero
            // sells creation only; settled after the Import→Create try).
            return ("paintbrush",
                    NSLocalizedString("pro.benefit.skins.short", comment: ""),
                    nil, "✓")
        case .videoFilters:
            return ("tv",
                    NSLocalizedString("pro.benefit.filters.short", comment: ""),
                    nil, "✓")
        case .externalDisplay:
            return ("airplayvideo",
                    NSLocalizedString("pro.benefit.externalDisplay.short", comment: ""),
                    nil, "✓")
        case .sessionMilestone, .tappedLockedFeature, .firstSessionCard:
            return nil
        }
    }

    // MARK: - Benefit catalogue

    private struct Benefit: Hashable {
        let icon: String
        /// Full label with detail in parentheses — used in portrait's
        /// "other benefits" caption list and in the featured card on both
        /// orientations. Enough horizontal room to show all detail.
        let text: String
        /// Terse label with parentheticals stripped — used in the landscape
        /// 2×2 mini-card grid + sessionMilestone 5-card stack where card
        /// width is narrow. Avoids "…" truncation at Dynamic Type Large
        /// across German/Polish/Dutch.
        let shortText: String
    }

    private var allBenefits: [Benefit] {
        [
            Benefit(icon: "gauge.high",
                    text: NSLocalizedString("pro.benefit.speed", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.speed.short", comment: "")),
            Benefit(icon: "tray.2",
                    text: NSLocalizedString("pro.benefit.slots", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.slots.short", comment: "")),
            Benefit(icon: "backward.fill",
                    text: NSLocalizedString("pro.benefit.rewind", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.rewind.short", comment: "")),
            Benefit(icon: "command",
                    text: NSLocalizedString("pro.benefit.cheats", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.cheats.short", comment: "")),
            Benefit(icon: "hand.draw",
                    text: NSLocalizedString("pro.benefit.controls", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.controls.short", comment: "")),
            Benefit(icon: "paintbrush",
                    text: NSLocalizedString("pro.benefit.skins", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.skins.short", comment: "")),
            Benefit(icon: "tv",
                    text: NSLocalizedString("pro.benefit.filters", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.filters.short", comment: "")),
            Benefit(icon: "airplayvideo",
                    text: NSLocalizedString("pro.benefit.externalDisplay", comment: ""),
                    shortText: NSLocalizedString("pro.benefit.externalDisplay.short", comment: "")),
        ]
    }

    private var featuredBenefit: Benefit? {
        switch context {
        case .speedMoment, .speedTapped:       return allBenefits[0]
        case .saveSlotFull, .saveSlotTapped:   return allBenefits[1]
        case .rewindLimit:                     return allBenefits[2]
        case .cheatCodes, .cheatCodesTapped:   return allBenefits[3]
        case .customizeControls:               return allBenefits[4]
        case .customSkins:                     return allBenefits[5]
        case .videoFilters:                    return allBenefits[6]
        case .externalDisplay:                 return allBenefits[7]
        case .sessionMilestone, .tappedLockedFeature, .firstSessionCard:
            return nil
        }
    }

    private var otherBenefits: [Benefit] {
        if let featured = featuredBenefit {
            return allBenefits.filter { $0 != featured }
        }
        return allBenefits
    }

    // MARK: - Comparison table

    private struct ComparisonRow {
        enum Cell { case check, none, text(String) }
        let label: String
        let free: Cell
        let pro: Cell
    }

    private var sharedRows: [ComparisonRow] {
        [
            ComparisonRow(label: NSLocalizedString("pro.compare.row.noAds",       comment: ""), free: .check, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.allSystems",  comment: ""), free: .check, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.autoSave",    comment: ""), free: .check, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.iCloud",      comment: ""), free: .check, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.controllers", comment: ""), free: .check, pro: .check),
        ]
    }

    private var proRows: [ComparisonRow] {
        [
            ComparisonRow(label: NSLocalizedString("pro.compare.row.slots", comment: ""),
                          free: .text("2"), pro: .text("5")),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.speeds", comment: ""),
                          free: .text(NSLocalizedString("pro.compare.values.freeSpeeds", comment: "")),
                          pro: .text(NSLocalizedString("pro.compare.values.proSpeeds", comment: ""))),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.rewind", comment: ""),
                          free: .text("5s"), pro: .text("30s")),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.cheats", comment: ""),
                          free: .none, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.controls", comment: ""),
                          free: .none, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.skins", comment: ""),
                          free: .none, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.filters", comment: ""),
                          free: .none, pro: .check),
            ComparisonRow(label: NSLocalizedString("pro.compare.row.externalDisplay", comment: ""),
                          free: .none, pro: .check),
        ]
    }

    /// Free-vs-Pro table. Row vertical padding parameterizable so landscape
    /// can pass 4 (tighter) while portrait keeps 6.
    @ViewBuilder
    /// `includePro: false` renders only the rows that are identical between Free
    /// and Pro (the always-included baseline) — used by the landscape comparison
    /// column 1, where the Pro-only upgrades live in their own neon card instead.
    /// `cellWidth` / `hPadding` shrink the Free/Pro value columns and the table
    /// margins for narrow hosts (the landscape comparison column 1, where those
    /// columns only ever hold a checkmark) so the row labels get the room.
    /// `rowSpacing` is the gap between rows — the portrait comparison passes a
    /// tighter value so the full table fits the sheet without scrolling.
    private func comparisonTable(rowPadding: CGFloat,
                                 includePro: Bool = true,
                                 cellWidth: CGFloat = 80,
                                 hPadding: CGFloat = 20,
                                 rowSpacing: CGFloat = 10) -> some View {
        VStack(spacing: rowSpacing) {
            // Column headers — shrink the title font when the columns are narrow.
            HStack(spacing: 0) {
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(NSLocalizedString("pro.compare.header.free", comment: ""))
                    .font((cellWidth < 60 ? Font.caption2 : Font.caption).bold())
                    .foregroundColor(.white.opacity(0.65))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: cellWidth)
                Text(NSLocalizedString("pro.compare.header.pro", comment: ""))
                    .font((cellWidth < 60 ? Font.caption2 : Font.caption).bold())
                    .foregroundStyle(ProPalette.crownGradient)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: cellWidth)
            }
            .padding(.bottom, 2)

            ForEach(sharedRows.indices, id: \.self) { i in
                comparisonRowView(sharedRows[i], rowPadding: rowPadding, cellWidth: cellWidth)
            }

            if includePro {
                // "Pro adds" divider
                HStack(spacing: 10) {
                    Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                    Text(NSLocalizedString("pro.compare.sectionDivider", comment: ""))
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.65))
                        .tracking(1)
                    Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                }
                .padding(.vertical, 6)

                ForEach(proRows.indices, id: \.self) { i in
                    comparisonRowView(proRows[i], rowPadding: rowPadding, cellWidth: cellWidth)
                }
            }
        }
        .padding(.horizontal, hPadding)
    }

    private func comparisonRowView(_ row: ComparisonRow, rowPadding: CGFloat,
                                   cellWidth: CGFloat = 80) -> some View {
        HStack(spacing: 0) {
            Text(row.label)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            comparisonCell(row.free, highlighted: false)
                .frame(width: cellWidth)

            comparisonCell(row.pro, highlighted: true)
                .frame(width: cellWidth)
        }
        .padding(.vertical, rowPadding)
    }

    @ViewBuilder
    private func comparisonCell(_ cell: ComparisonRow.Cell, highlighted: Bool) -> some View {
        switch cell {
        case .check:
            if highlighted {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ProPalette.crownGradient)
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white.opacity(0.65))
            }
        case .none:
            Text("—")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.25))
        case .text(let value):
            if highlighted {
                Text(value)
                    .font(.caption.bold())
                    .foregroundStyle(ProPalette.crownGradient)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            } else {
                Text(value)
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.78))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
    }
}
