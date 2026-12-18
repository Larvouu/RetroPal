//
//  DuoChrome.swift
//  EmulateurGBA
//
//  The iPhone Duo's pages (1.3.6, his simulator review of 2026-11-27): which
//  Duo screen a SwiftUI page is on, and the two pieces of chrome the Duo
//  pages share, the vertical Library · Settings bar and the column of round
//  buttons under the time and the Wi-Fi.
//
//  EVERY OTHER DEVICE IS UNTOUCHED: `\.duoWindow` is nil on every iPhone and
//  iPad (the screen's native size matches neither Duo panel, `DuoScreen.kind`),
//  and every branch that reads it is dead there.
//
//  THE STATUS COLUMN (read in the Duo simulator, 2026-11-27, Debug ▸ iPhone Duo
//  probe). On the outer screen, either way up, and on the inner screen on its
//  side, iOS keeps an 84-point column at one edge (the safe area's 84): the
//  time and the Wi-Fi at its top, a pushed page's back button under them, the
//  system's own tab bar at its foot. On the outer screen on its side the column
//  is the camera's side: the right in landscape left (camera at the bottom),
//  the left in landscape right (camera at the top). Measured on his
//  screenshots (2026-11-30, the window's edges taken from the device frame,
//  which is the same size in every capture: the first reading, 2026-11-27,
//  took the probe page's black margins for the window and put the column 7
//  to 13 points too far in, his review): the icons' centre line is 48 points
//  from the window's edge on both screens; the back button's centre sits at
//  y 199 (outer, upright) and y 146 (inner, on its side).
//

import SwiftUI
import UIKit

/// The Duo window a page is in: its screen, and whether the window is wider
/// than tall (the inner screen ignores the app's orientations, and its size
/// classes are regular both ways, so only the size tells its sides apart).
struct DuoWindow: Equatable {
    var screen: DuoScreen
    var size: CGSize

    var isWide: Bool { size.width > size.height }
    /// The inner screen on its side (width > height, his "inner landscape").
    var isInnerWide: Bool { screen == .inner && isWide }
}

private struct DuoWindowKey: EnvironmentKey {
    static let defaultValue: DuoWindow? = nil
}

extension EnvironmentValues {
    /// The Duo window the app is in; nil on every other iPhone and iPad. Set
    /// once, by the app shell (`DuoWindowSizeReader`).
    var duoWindow: DuoWindow? {
        get { self[DuoWindowKey.self] }
        set { self[DuoWindowKey.self] = newValue }
    }
}

/// A zero-size view in the shell's window that reports the Duo window it is
/// in, again on every layout, window and trait change (opening or closing the
/// phone moves the window to the other screen and resizes it, turning it
/// resizes it). Reported on the next main-queue turn, never inside SwiftUI's
/// update. Off a Duo it reports nil, every time.
struct DuoWindowSizeReader: UIViewRepresentable {
    @Binding var window: DuoWindow?

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ uiView: ReaderView, context: Context) {
        let binding = $window
        uiView.onRead = { value in
            if binding.wrappedValue != value { binding.wrappedValue = value }
        }
    }

    final class ReaderView: UIView {
        var onRead: ((DuoWindow?) -> Void)?

        private func report() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                let value = DuoWindowReader.screen(for: self).map { DuoWindow(screen: $0, size: window.bounds.size) }
                self.onRead?(value)
            }
        }
        override func layoutSubviews() { super.layoutSubviews(); report() }
        override func didMoveToWindow() { super.didMoveToWindow(); report() }
        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            report()
        }
    }
}

enum DuoChrome {
    /// How far the status column's centre line stands from the window's
    /// edge (measured, see the header).
    static func columnInset(_ screen: DuoScreen) -> CGFloat {
        48
    }

    /// The centre of the first button under the time and the Wi-Fi, where a
    /// pushed page's back button stands (measured, see the header).
    static func columnFirstY(_ screen: DuoScreen) -> CGFloat {
        screen == .outer ? 199 : 146
    }

    /// One button of a column every `columnStep` points: a 40-point circle
    /// and a 12-point gap, the gap of the bars' circles.
    static let columnStep: CGFloat = 52

    /// Whether the status column stands on the window's LEFT edge: the outer
    /// screen on its side with the camera at the top left (landscape right,
    /// safe area 0, 84, 34, 0 in the simulator). Everywhere else it is the
    /// right edge.
    static func columnOnLeft(_ insets: UIEdgeInsets) -> Bool {
        insets.left > insets.right
    }

    /// The outer screen on its side, camera at the top left: the first free
    /// place below the camera in the left column, where a pushed page's back
    /// button stands (y 111, measured).
    static let belowCameraY: CGFloat = 111

    /// The vertical Library · Settings bar: the two symbols one above the
    /// other in a glass capsule, as the system draws its own tab bar on the
    /// Duo's status column, which the review asked to see centred (iOS puts
    /// it in the column's foot). The names are the accessibility labels, as
    /// on the system's bar; the column has no room for them under the symbols.
    static func rail(selected: AppTab, onSelect: @escaping (AppTab) -> Void) -> some View {
        VStack(spacing: 4) {
            railItem(systemName: "books.vertical", title: NSLocalizedString("tab.library", comment: ""),
                     selected: selected == .library) { onSelect(.library) }
            railItem(systemName: "gearshape", title: NSLocalizedString("tab.settings", comment: ""),
                     selected: selected == .settings) { onSelect(.settings) }
        }
        .padding(4)
        .background(LandscapeChrome.glass(Capsule()))
    }

    private static func railItem(systemName: String, title: String, selected: Bool,
                                 action: @escaping () -> Void) -> some View {
        FocusableButton(shape: .capsule, action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.72))
                .frame(width: 44, height: 44)
                .background(Capsule().fill(Color.white.opacity(selected ? 0.18 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// The rail's width: a 44-point item and the 4-point padding each side.
    static let railWidth: CGFloat = 44 + 8

    /// A column of 40-point round buttons, one every `columnStep` points, for
    /// the status column under the time and the Wi-Fi (the caller places it:
    /// its first button's centre at `columnFirstY`, its centre line
    /// `columnInset` from the window's edge).
    static func column<Buttons: View>(@ViewBuilder _ buttons: () -> Buttons) -> some View {
        VStack(spacing: columnStep - 40) { buttons() }
            .frame(width: 40)
    }
}

/// Where the rail stands on the window's edge.
enum DuoRailPlacement {
    /// Centred vertically on the window (the review's rule on every page but one).
    case centred
    /// At the foot of the column, where iOS puts its own bar (the library
    /// with games, upright: the column of buttons above takes the middle).
    case foot
}

extension View {
    /// The vertical Library · Settings bar over the page, on the status column
    /// of the window's `edge`, when `window` is set. Laid against the whole
    /// window: the column IS the safe area, so the overlay ignores it (all of
    /// it when centred; the sides only at the foot, which keeps clear of the
    /// home indicator). Nothing at all when `window` is nil (every iPhone and
    /// iPad).
    @ViewBuilder
    func duoRail(_ window: DuoWindow?, edge: HorizontalEdge = .trailing,
                 placement: DuoRailPlacement = .centred, selected: AppTab,
                 onSelect: @escaping (AppTab) -> Void) -> some View {
        if let window {
            let inset = DuoChrome.columnInset(window.screen) - DuoChrome.railWidth / 2
            let side: Alignment = placement == .centred
                ? (edge == .trailing ? .trailing : .leading)
                : (edge == .trailing ? .bottomTrailing : .bottomLeading)
            overlay {
                DuoChrome.rail(selected: selected, onSelect: onSelect)
                    .padding(edge == .trailing ? .trailing : .leading, inset)
                    .padding(.bottom, placement == .foot ? 12 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side)
                    .ignoresSafeArea(edges: placement == .centred ? .all : .horizontal)
            }
        } else {
            self
        }
    }

    /// A page's own top bar on the iPhone Duo on its side (review 2026-11-27):
    /// kept clear of the status column, the camera's side on the outer screen
    /// and the time and the Wi-Fi on the inner one. On every other window,
    /// iPhone and iPad included, it adds nothing: a phone on its side keeps
    /// its bar in the corners on purpose (neither button meets the island).
    func duoBarClearsStatusColumn(_ window: DuoWindow?, insets: UIEdgeInsets) -> some View {
        let wide = window?.isWide == true
        return padding(.leading, wide ? insets.left : 0)
            .padding(.trailing, wide ? insets.right : 0)
    }

    /// Hides the system tab bar on the iPhone Duo, whose pages draw their own
    /// Library · Settings bar (the system's stands in the column's foot and
    /// cannot be moved). Nothing at all off a Duo.
    @ViewBuilder
    func duoHidesSystemTabBar(_ window: DuoWindow?) -> some View {
        if window != nil {
            toolbar(.hidden, for: .tabBar)
        } else {
            self
        }
    }
}
