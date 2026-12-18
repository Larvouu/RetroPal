//
//  ControlsShowcaseView.swift
//  EmulateurGBA
//
//  One window of the "use your whole screen" Pro sheet (part B, 1.3.6): the
//  console's Retro Pal layout drawn by the game's own code. The layout is
//  resolved by `PresetLayoutResolver.resolve` (the Duo's screens through
//  their own pages, as in the game), the controls are the game's control
//  view (`TouchControlsView.make`) laid out by `applyResolvedScene`, in the
//  Invisible skin, and the game's picture sits in each screen at the screen's
//  frame and opacity. Drawn at the window's real size, then scaled down to
//  fit, so the sheet shows exactly what the player would play on.
//

import UIKit
import SwiftUI

final class ControlsShowcaseWindowView: UIView {
    private let system: PresetSystem
    private let layout: ControlPreset
    private let showcaseWindow: ControlsShowcase.Window
    private let controls: TouchControlsView
    private let screenViews: [ScreenComponent: UIImageView]

    init(system: PresetSystem, layout: ControlPreset, window: ControlsShowcase.Window, picture: UIImage?) {
        self.system = system
        self.layout = layout
        self.showcaseWindow = window
        self.controls = TouchControlsView.make(for: system)
        let images = ControlsShowcase.screenImages(picture, system: system)
        var views: [ScreenComponent: UIImageView] = [:]
        for component in ScreenComponent.components(for: system) {
            let v = UIImageView(image: component == .bottom ? images.bottom : images.top)
            v.contentMode = .scaleAspectFill
            // Pixel art kept crisp, as the game draws it.
            v.layer.magnificationFilter = .nearest
            v.backgroundColor = UIColor(white: 0.06, alpha: 1)
            v.clipsToBounds = true
            views[component] = v
        }
        self.screenViews = views
        super.init(frame: CGRect(origin: .zero, size: window.size))
        backgroundColor = .black
        isUserInteractionEnabled = false
        for component in ScreenComponent.components(for: system) {
            if let v = views[component] { addSubview(v) }
        }
        controls.translatesAutoresizingMaskIntoConstraints = true
        addSubview(controls)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = showcaseWindow.size
        guard size.width > 0, size.height > 0 else { return }
        let scene = PresetLayoutResolver.resolve(
            preset: layout, system: system, isLandscape: showcaseWindow.isLandscape,
            viewSize: size, safeInsets: showcaseWindow.insets, duo: showcaseWindow.duo)
        for (component, view) in screenViews {
            guard let screen = scene.screens[component] else { view.isHidden = true; continue }
            view.isHidden = false
            view.frame = screen.frame
            view.alpha = screen.opacity
        }
        // As the game with a layout of one's own: the controls span the whole
        // window, undressed (a layout always plays in the Invisible skin).
        controls.frame = CGRect(origin: .zero, size: size)
        controls.layoutIfNeeded()
        controls.applyResolvedScene(buttons: scene.buttons, useJoystick: scene.useJoystick)
        controls.setDressed(false, isLandscape: showcaseWindow.isLandscape, system: system)
        controls.layoutIfNeeded()
    }
}

/// The window drawn at its real size and scaled into the space SwiftUI gives
/// it, inside a phone's outline (rounded corners, a thin rim) so it reads as
/// a device and not a picture.
struct ControlsShowcaseWindow: View {
    let content: ControlsShowcase.Content
    let window: ControlsShowcase.Window

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / window.size.width, geo.size.height / window.size.height)
            let w = window.size.width * scale, h = window.size.height * scale
            let corner = max(8, 44 * scale)
            WindowRepresentable(content: content, window: window)
                .frame(width: window.size.width, height: window.size.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: w, height: h, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5))
                .shadow(color: Color(red: 0.45, green: 0.2, blue: 0.85).opacity(0.35), radius: 10, y: 4)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(window.size.width / window.size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private struct WindowRepresentable: UIViewRepresentable {
        let content: ControlsShowcase.Content
        let window: ControlsShowcase.Window
        func makeUIView(context: Context) -> ControlsShowcaseWindowView {
            ControlsShowcaseWindowView(system: content.system, layout: content.layout,
                                       window: window, picture: content.picture)
        }
        func updateUIView(_ uiView: ControlsShowcaseWindowView, context: Context) {}
    }
}

/// The sheet's showcase: this device's windows for the console, side by side. Reads the device's own
/// window (size, safe area, Duo screen) from the view it is in, so it draws
/// what the player has in hand.
struct ControlsShowcaseStrip: View {
    let content: ControlsShowcase.Content
    @State private var current: ControlsShowcase.Window?

    var body: some View {
        Group {
            if let current {
                let windows = ControlsShowcase.windows(for: content.system, current: current)
                HStack(alignment: .center, spacing: 12) {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, w in
                        ControlsShowcaseWindow(content: content, window: w)
                            .layoutPriority(w.isLandscape ? 1 : 0)
                    }
                }
            } else {
                Color.clear
            }
        }
        .background(DeviceWindowReader(window: $current).frame(width: 0, height: 0))
    }
}

/// Reports the app window this view is in: its size, safe area and Duo
/// screen, as the game reads its own (`DuoWindowReader`).
private struct DeviceWindowReader: UIViewRepresentable {
    @Binding var window: ControlsShowcase.Window?

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: ReaderView, context: Context) {
        let binding = $window
        uiView.onRead = { value in
            if binding.wrappedValue != value { binding.wrappedValue = value }
        }
    }

    final class ReaderView: UIView {
        var onRead: ((ControlsShowcase.Window?) -> Void)?

        private func report() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let appWindow = self.window else { return }
                // The app's own window, not the sheet's: the sheet is a card
                // inside it, and the game plays in the window.
                let host = appWindow.windowScene?.windows.first { $0.isKeyWindow } ?? appWindow
                let value = ControlsShowcase.Window(size: host.bounds.size, insets: host.safeAreaInsets,
                                                    duo: DuoWindowReader.screen(for: self))
                self.onRead?(value)
            }
        }

        override func didMoveToWindow() { super.didMoveToWindow(); report() }
        override func layoutSubviews() { super.layoutSubviews(); report() }
        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            report()
        }
    }
}
