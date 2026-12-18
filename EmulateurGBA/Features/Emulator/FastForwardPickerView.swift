//
//  FastForwardPickerView.swift
//  EmulateurGBA
//
//  Opened by HOLDING the shell's fast-forward button (1.3.6): the two speeds
//  one tap toggles between. Two rows, "Normal" and "Fast", each the seven
//  speeds. A free player has 1x and 1.5x, already chosen; the other speeds
//  wear the gold to purple Pro border, and tapping one opens the Pro sheet (the player chose
//  to look, so it is not an interruption). A Pro player picks any two.
//

import SwiftUI

struct FastForwardPickerView: View {
    let isPro: Bool
    /// The pair changed (Pro only): the button's next tap uses it.
    var onChange: (Double, Double) -> Void
    /// A free player tapped a crowned speed.
    var onLockedTap: () -> Void
    var onClose: () -> Void
    /// The content's height, for the sheet to fit it.
    var onContentHeight: (CGFloat) -> Void = { _ in }

    @State private var normal: Double
    @State private var fast: Double

    init(isPro: Bool, onChange: @escaping (Double, Double) -> Void,
         onLockedTap: @escaping () -> Void, onClose: @escaping () -> Void,
         onContentHeight: @escaping (CGFloat) -> Void = { _ in }) {
        self.isPro = isPro
        self.onContentHeight = onContentHeight
        self.onChange = onChange
        self.onLockedTap = onLockedTap
        self.onClose = onClose
        let pair = FastForwardSpeeds.pair(isPro: isPro)
        _normal = State(initialValue: pair.normal)
        _fast = State(initialValue: pair.fast)
    }

    /// The in-game sheets' own opaque ground (the skin picker's), not the
    /// system's translucent one.
    private let background = Color(red: 0.06, green: 0.04, blue: 0.08)

    var body: some View {
        // Like the skin picker: no navigation bar, a plain title, the buttons
        // at the bottom.
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(NSLocalizedString("ff.picker.title", comment: ""))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(NSLocalizedString("ff.picker.caption", comment: ""))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                speedRow(title: NSLocalizedString("ff.picker.normal", comment: ""),
                         selected: normal, other: fast) { normal = $0 }
                speedRow(title: NSLocalizedString("ff.picker.fast", comment: ""),
                         selected: fast, other: normal) { fast = $0 }
                if !isPro {
                    // The Pro speeds already wear the gold to purple border;
                    // this line says what they are, no crown.
                    Text(NSLocalizedString("ff.picker.proLine", comment: ""))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                actionRow
            }
            .padding(20)
            .padding(.top, 8)
            // The sheet takes this height (`onContentHeight`), so OK is
            // always whole, at every text size.
            .background(GeometryReader { geo in
                Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
            })
        }
        .onPreferenceChange(ContentHeightKey.self) { onContentHeight($0) }
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    /// The bottom row, like the skin picker's Create / Import. A free player:
    /// "Manage speeds" in the gold to purple Pro treatment (it opens the Pro
    /// sheet) beside a neutral OK. A Pro player has every speed already: OK
    /// alone, in the app's purple to blue.
    @ViewBuilder
    private var actionRow: some View {
        if isPro {
            FocusableButton(action: onClose) {
                Text(verbatim: "OK")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(LinearGradient(colors: [.purple, .blue],
                                               startPoint: .leading, endPoint: .trailing))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                FocusableButton(action: onLockedTap) {
                    Text(NSLocalizedString("ff.picker.manage", comment: "Free player: opens the Pro sheet for every speed"))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 14)
                        .padding(.horizontal, 8)
                        .proTemptBackground(cornerRadius: 12)
                }
                FocusableButton(action: onClose) {
                    Text(verbatim: "OK")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            // Both the height of the taller one (a long "Manage speeds" wraps).
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// One row of speeds. The speed already used by the other row is dimmed
    /// and does nothing (the two must differ, or the button would do nothing).
    private func speedRow(title: String, selected: Double, other: Double,
                          set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundStyle(.white)
            // Two lines of chips where seven do not fit on one (an SE upright).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 8)], spacing: 8) {
                ForEach(FastForwardSpeeds.all, id: \.self) { speed in
                    let locked = !isPro && !FastForwardSpeeds.free.contains(speed)
                    let taken = speed == other
                    Button {
                        if locked { onLockedTap(); return }
                        guard isPro, !taken, speed != selected else { return }
                        Haptics.tap()
                        set(speed)
                        FastForwardSpeeds.setPair(normal: normal, fast: fast)
                        onChange(normal, fast)
                    } label: {
                        chip(FastForwardSpeeds.label(speed), selected: speed == selected, locked: locked)
                            .opacity(taken && !locked ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(speed == selected ? .isSelected : [])
                }
            }
        }
    }

    /// One speed. Chosen: the app's purple to blue. A Pro speed for a free
    /// player: the gold to purple Pro treatment the rest of the app uses for
    /// a Pro option (the skin picker's Create), no crown, no lock.
    @ViewBuilder
    private func chip(_ label: String, selected: Bool, locked: Bool) -> some View {
        let text = Text(label)
            .font(.system(size: 15, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 40)
        if locked {
            text.proTemptBackground(cornerRadius: 10)
        } else if selected {
            text.background(LinearGradient(colors: [.purple, .blue],
                                           startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            text.background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
