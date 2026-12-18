//
//  ConsoleIconRow.swift
//  EmulateurGBA
//
//  Every supported console as its drawing with its name, shown in the
//  empty-library welcome, and the `PixelConsoleIcon` view the settings pages
//  (formats, engines, controls) draw a console with.
//
//  The drawings are the voxel art of 2026-11-06, the `console-<system>`
//  imagesets, the same pictures the library, the Retro story, What's New and
//  the website show.
//

import SwiftUI
import UIKit

/// Every console the app runs, each drawing over its name, on a frieze of two
/// lines that slides past as one block (`ConsoleStrip`). Names render whole at
/// one size (`fixedSize`): the strip scrolls, so no label is ever squeezed.
struct ConsoleIconRow: View {
    /// Every console the app runs, in the order the rows used to read.
    static let all: [PixelConsole] = [.gb, .gbc, .gba, .nds, .nes, .snes, .ps1, .n64, .md, .sms, .gg, .psp,
                                      .n3ds]

    /// The handhelds and the two Nintendo home machines on top, the
    /// PlayStation, the Nintendo 64, the three Segas, the PSP and the 3DS
    /// below (seven on that line since the 3DS, 2026-10-20: each line scrolls
    /// on its own length, so one console more on one line costs nothing).
    static let lines: [[PixelConsole]] = [Array(all.prefix(6)), Array(all.dropFirst(6))]

    /// Every drawing covers about the same AREA, whatever its shape (since the
    /// voxel art, 2026-11-06). The flat drawings were all 36 points tall; at
    /// one height the 3D machines read as unequal, the upright Game Boy a
    /// sliver beside a PSP twice as wide. Measured on a mock of both lines:
    /// one area evens them, the height cap keeps the line as short as the
    /// welcome page needs, the width cap stops the PSP turning into a band.
    static let iconArea: CGFloat = 36 * 44
    static let iconMaxHeight: CGFloat = 40
    static let iconMaxWidth: CGFloat = 66

    /// False while the page is not the one on screen (another tab): the strip
    /// then stops redrawing.
    var isActive: Bool = true
    /// Every console on one moving line instead of two: only the welcome on
    /// a small phone on its side, when the second line's height is what
    /// keeps the page from showing whole (2026-10-31).
    var singleLine: Bool = false

    var body: some View {
        // TWO LINES THAT SCROLL AS ONE BLOCK, since 2026-10-09 (asked the
        // same day): one line showed four or five consoles at a time; two show
        // twice as many and still leave the whole welcome, the legal note
        // included, on the first screen.
        ConsoleStrip(lines: singleLine ? [Self.all] : Self.lines, isActive: isActive, item: { item($0) })
    }

    fileprivate func item(_ console: PixelConsole) -> some View {
        VStack(spacing: 5) {
            // A size of its own, never the one the strip proposes: the strip
            // is `fixedSize`, which proposes no width at all, and a view
            // offered none falls back to a default of its own (the first
            // Canvas version squeezed every drawing into it).
            PixelConsoleIcon(console: console)
                .frame(width: console.stripSize.width, height: console.stripSize.height)
            Text(console.label.uppercased())
                .font(.system(size: 8, weight: .semibold))
                .kerning(0.3)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// The consoles on lines that slide slowly to the left and come round again,
/// the way a frieze does. Each line is its consoles with the SAME gap after
/// every one, the last included, repeated side by side; its position is
/// computed from the clock (time x speed, wrapped by that line's own length),
/// so the strip is full from the first frame, never stops and never shows a
/// seam, and both lines, moving at one speed, read as one block.
///
/// Why a timeline and not a repeating Core Animation offset (the first two
/// versions, 2026-10-09): that animation could only start once each copy had
/// measured itself, so the strip arrived empty and filled in, and stretching
/// the lines to one width to share one animation made their gaps differ (seen
/// on device). A position read off the clock has no such state. The cost is a
/// redraw of this strip each frame, on the welcome page only: no game can be
/// running while the library is empty (a timeline behind a running game is
/// what made 1.3.1 stutter), and it stops while another tab is shown.
///
/// With Reduce Motion it stands still and scrolls by hand. VoiceOver reads it as
/// one element naming every console, rather than each one, several times.
private struct ConsoleStrip<Item: View>: View {
    let lines: [[PixelConsole]]
    let isActive: Bool
    let item: (PixelConsole) -> Item

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Each line's length (its consoles and their gaps), measured once laid out.
    @State private var lengths: [Int: CGFloat] = [:]
    @State private var visibleWidth: CGFloat = 0
    /// When the motion starts: reset as the first line is measured, so the
    /// strip shows its first consoles in place before it begins to move.
    @State private var start = Date()

    /// Points a second: slow enough to read every name as it passes.
    private static var speed: CGFloat { 22 }
    /// The room after every console, on both lines.
    private static var gap: CGFloat { 22 }
    private static var lineGap: CGFloat { 12 }

    var body: some View {
        Group {
            if reduceMotion {
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: Self.lineGap) {
                        ForEach(lines.indices, id: \.self) { index in segment(index) }
                    }
                }
                // As tall as the two lines, not as tall as it is offered.
                .fixedSize(horizontal: false, vertical: true)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isActive)) { context in
                    let elapsed = CGFloat(max(0, context.date.timeIntervalSince(start)))
                    VStack(alignment: .leading, spacing: Self.lineGap) {
                        ForEach(lines.indices, id: \.self) { index in
                            line(index, elapsed: elapsed)
                        }
                    }
                    // As wide as the page offers and no wider, the copies
                    // running off its right edge; as tall as the two lines.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { visibleWidth = g.size.width }
                        .onChange(of: g.size.width) { width in visibleWidth = width }
                })
                .clipped()
            }
        }
        // Soft edges, so a console arrives and leaves rather than being cut.
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                     .init(color: .black, location: 0.08),
                                     .init(color: .black, location: 0.92),
                                     .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined().map(\.label).joined(separator: ", "))
    }

    /// A line in motion: enough copies of its segment that it is still full
    /// when the first copy has slid out (three before it is measured, which
    /// covers an iPad's column), shifted by the distance travelled modulo its
    /// length.
    private func line(_ index: Int, elapsed: CGFloat) -> some View {
        let length = lengths[index] ?? 0
        let copies = length > 0 ? max(3, Int((visibleWidth / length).rounded(.up)) + 1) : 3
        let shift = length > 0 ? (elapsed * Self.speed).truncatingRemainder(dividingBy: length) : 0
        return HStack(spacing: 0) {
            segment(index).background(lengthReader(index))
            ForEach(1..<copies, id: \.self) { _ in segment(index) }
        }
        .fixedSize()
        .offset(x: -shift)
    }

    /// One line's consoles, each followed by the same gap.
    private func segment(_ index: Int) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(lines[index], id: \.self) { console in
                item(console)
                Color.clear.frame(width: Self.gap, height: 1)
            }
        }
        .fixedSize()
    }

    private func lengthReader(_ index: Int) -> some View {
        GeometryReader { g in
            Color.clear
                .onAppear { record(index, g.size.width) }
                .onChange(of: g.size.width) { width in record(index, width) }
        }
    }

    private func record(_ index: Int, _ length: CGFloat) {
        guard length > 0 else { return }
        if index == 0 && lengths[0] == nil { start = Date() }
        lengths[index] = length
    }
}

enum PixelConsole {
    case gb, gbc, gba, nds, nes, snes, ps1, n64, md, sms, gg, psp, n3ds

    /// The drawing for a LAYOUT family. GB and GBC share one layout and one
    /// `PresetSystem`, so that family wears the Game Boy Color's machine: it is
    /// the one of the two whose own colour tells it apart from the Game Boy
    /// Advance beside it.
    ///
    /// nil for a console whose drawing does not exist yet: `PresetConsoleIcon`
    /// then keeps the icon's room empty rather than borrowing another machine.
    init?(_ system: PresetSystem) {
        switch system {
        case .gba:  self = .gba
        case .gbc:  self = .gbc
        case .nds:  self = .nds
        case .snes: self = .snes
        case .nes:  self = .nes
        case .ps1:  self = .ps1
        case .n64:  self = .n64
        case .md:   self = .md
        case .sms:  self = .sms
        case .gg:   self = .gg
        case .psp:  self = .psp
        case .n3ds: self = .n3ds
        }
    }

    var label: String {
        switch self {
        case .gb:   return "Game Boy"
        case .gbc:  return "Game Boy Color"
        case .gba:  return "Game Boy Advance"
        case .nds:  return "Nintendo DS"
        case .nes:  return "NES"
        case .snes: return "Super Nintendo"
        case .ps1:  return "PlayStation"
        case .n64:  return "Nintendo 64"
        // The one name that differs by market (Genesis in the Americas).
        case .md:   return SystemColor.name("md")
        case .sms:  return SystemColor.name("sms")
        case .gg:   return SystemColor.name("gg")
        case .psp:  return SystemColor.name("psp")
        case .n3ds: return SystemColor.name("n3ds")
        }
    }

    /// The system type the rest of the app stores ("gb", "n3ds"...), which is
    /// also what names its drawing (`SystemColor.drawingAsset`).
    var systemType: String {
        switch self {
        case .gb:   return "gb"
        case .gbc:  return "gbc"
        case .gba:  return "gba"
        case .nds:  return "nds"
        case .nes:  return "nes"
        case .snes: return "snes"
        case .ps1:  return "ps1"
        case .n64:  return "n64"
        case .md:   return "md"
        case .sms:  return "sms"
        case .gg:   return "gg"
        case .psp:  return "psp"
        case .n3ds: return "n3ds"
        }
    }

    /// The drawing's width over its height, read from the image itself, so a
    /// caller that sizes by height (the welcome strip) gets each machine's own
    /// shape: the Game Boy is upright, the PSP twice as wide as tall.
    var aspectRatio: CGFloat {
        guard let size = UIImage(named: SystemColor.drawingAsset(systemType))?.size,
              size.height > 0 else { return 1 }
        return size.width / size.height
    }

    /// This drawing's size in the welcome strip: `ConsoleIconRow.iconArea`,
    /// held inside the strip's height and width caps.
    var stripSize: CGSize {
        let ratio = aspectRatio
        var height = (ConsoleIconRow.iconArea / ratio).squareRoot()
        var width = height * ratio
        if height > ConsoleIconRow.iconMaxHeight {
            height = ConsoleIconRow.iconMaxHeight
            width = height * ratio
        }
        if width > ConsoleIconRow.iconMaxWidth {
            width = ConsoleIconRow.iconMaxWidth
            height = width / ratio
        }
        return CGSize(width: width, height: height)
    }
}

/// A layout family's drawing, for the settings lists that choose a console.
/// Empty for a console with no drawing yet (see `PixelConsole.init(_:)`); the
/// caller's frame keeps the rows aligned either way.
struct PresetConsoleIcon: View {
    let system: PresetSystem

    var body: some View {
        if let console = PixelConsole(system) {
            PixelConsoleIcon(console: console)
        } else {
            Color.clear
        }
    }
}

/// One console's drawing, fitted inside the frame the caller gives it and
/// centred. Since 2026-11-06 it is the `console-<system>` imageset, the same
/// picture every other surface shows (the voxel art). Until then this view redrew each machine
/// by hand on a Canvas, a third copy of the art that had to be kept in step
/// with the PNGs and the website by a parity script; that copy is gone.
struct PixelConsoleIcon: View {
    let console: PixelConsole

    var body: some View {
        Image(SystemColor.drawingAsset(console.systemType))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}
