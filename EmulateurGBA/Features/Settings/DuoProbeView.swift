//
//  DuoProbeView.swift
//  EmulateurGBA
//
//  DEBUG ONLY. Settings ▸ Debug iPhone Duo ▸ "iPhone Duo probe": what the app
//  reads of the iPhone Duo, live, for a check in Xcode's Duo simulator
//  (2026-11-14). The Duo support was built without a Duo or its simulator at
//  hand, from Apple's specs and talks, so a few numbers are estimates until
//  read here: the screen's native size (does the simulator report the panel
//  or the 3x render?), the real safe-area insets and the camera strip, the
//  fold's rect, and whether moving between the screens sends the app
//  resign-active / become-active (which would pause the game for a moment).
//
//  Open it, then open, close, rotate and fold the phone in Device Hub, and
//  read (or screenshot) the page after each pose.
//

#if DEBUG
import SwiftUI
import UIKit

struct DuoProbeView: View {
    @StateObject private var model = DuoProbeModel()

    var body: some View {
        List {
            Section("This window") {
                row("Duo screen", model.screenName)
                row("Native size (px)", model.nativeSize)
                row("Window (pt)", model.windowSize)
                row("Safe area (t, l, b, r)", model.insets)
                row("Size classes (h × v)", model.sizeClasses)
                row("Pose", model.pose)
                row("Fold (pt)", model.fold)
                row("Camera, occlusion (pt)", model.occlusion)
                row("Status bar (pt)", model.statusBar)
                row("Orientation", model.orientation)
                row("Wide page surface", model.wideSurface)
            }
            Section("Lifecycle events (newest first)") {
                if model.events.isEmpty {
                    Text("None yet. Open or close the phone.").foregroundStyle(.secondary)
                }
                ForEach(Array(model.events.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption.monospaced())
                }
            }
            Section {
                Text("The hinge and the fold are read only in a build with the RETROPAL_DUO_SDK flag (Xcode 27.1). Without it, Pose stays flat on the inner screen and Fold reads none.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("iPhone Duo probe")
        .background(DuoProbeAnchor(model: model).frame(width: 0, height: 0))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).font(.callout.monospacedDigit())
        }
    }
}

/// The values on the page, refreshed from a view in the page's window.
final class DuoProbeModel: ObservableObject {
    @Published var screenName = "–"
    @Published var nativeSize = "–"
    @Published var windowSize = "–"
    @Published var insets = "–"
    @Published var sizeClasses = "–"
    @Published var pose = "–"
    @Published var fold = "–"
    @Published var wideSurface = "–"
    /// The camera's reserved region(s), active and inactive, in the window's
    /// coordinates (review 2026-11-27: the outer screen's pages place their
    /// buttons against it). Read only with the RETROPAL_DUO_SDK flag.
    @Published var occlusion = "–"
    /// The status bar's frame: its trailing edge is the column of the time and
    /// Wi-Fi icons the review places buttons under.
    @Published var statusBar = "–"
    @Published var orientation = "–"
    @Published var events: [String] = []

    let reader = DuoWindowReader()
    private var observers: [NSObjectProtocol] = []

    init() {
        let names: [(Notification.Name, String)] = [
            (UIApplication.willResignActiveNotification, "will resign active"),
            (UIApplication.didBecomeActiveNotification, "did become active"),
            (UIApplication.didEnterBackgroundNotification, "did enter background"),
            (UIApplication.willEnterForegroundNotification, "will enter foreground"),
        ]
        for (name, label) in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.log(label)
            })
        }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    func log(_ text: String) {
        let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        events.insert("\(time)  \(text)", at: 0)
        if events.count > 40 { events.removeLast() }
    }

    func update(from view: UIView) {
        reader.attach(to: view)
        let context = reader.context
        let native = view.window?.windowScene?.screen.nativeBounds.size ?? .zero
        let size = view.window?.bounds.size ?? view.bounds.size
        let i = view.window?.safeAreaInsets ?? .zero
        let t = view.traitCollection
        func name(_ c: UIUserInterfaceSizeClass) -> String {
            switch c { case .compact: return "compact"; case .regular: return "regular"; default: return "unspecified" }
        }
        let newScreen: String
        switch context?.screen {
        case .outer: newScreen = "outer"
        case .inner: newScreen = "inner"
        case nil: newScreen = "not a Duo screen"
        }
        if newScreen != screenName, screenName != "–" { log("screen → \(newScreen)") }
        set(&screenName, newScreen)
        set(&nativeSize, "\(Int(native.width)) × \(Int(native.height))")
        set(&windowSize, "\(Int(size.width)) × \(Int(size.height))")
        set(&insets, "\(Int(i.top)), \(Int(i.left)), \(Int(i.bottom)), \(Int(i.right))")
        set(&sizeClasses, "\(name(t.horizontalSizeClass)) × \(name(t.verticalSizeClass))")
        let newPose: String
        switch context?.pose {
        case .closed: newPose = "closed"
        case .flat: newPose = "open flat"
        case .laptop: newPose = "half open, laptop"
        case .book: newPose = "half open, book"
        case nil: newPose = "–"
        }
        if newPose != pose, pose != "–" { log("pose → \(newPose)") }
        set(&pose, newPose)
        if let f = context?.fold {
            set(&fold, "x \(Int(f.minX)) y \(Int(f.minY)) \(Int(f.width)) × \(Int(f.height))")
        } else {
            set(&fold, "none reported")
        }
        set(&occlusion, Self.occlusionText(in: view))
        if let bar = view.window?.windowScene?.statusBarManager?.statusBarFrame {
            set(&statusBar, "x \(Int(bar.minX)) y \(Int(bar.minY)) \(Int(bar.width)) × \(Int(bar.height))")
        }
        let newOrientation: String
        switch view.window?.windowScene?.interfaceOrientation {
        case .portrait: newOrientation = "portrait"
        case .portraitUpsideDown: newOrientation = "portrait upside down"
        case .landscapeLeft: newOrientation = "landscape left"
        case .landscapeRight: newOrientation = "landscape right"
        default: newOrientation = "unknown"
        }
        set(&orientation, newOrientation)
        let wide = t.horizontalSizeClass == .regular && t.verticalSizeClass == .regular
        set(&wideSurface, wide ? "yes (regular × regular)" : "no")
    }

    /// Every occlusion region, in the window's coordinates. Without options:
    /// only the documented `kind:` call (the one `DuoWindowReader` makes for the
    /// fold), as the UIKit name of the options type is not confirmed here; the
    /// outer camera always occludes, so it is active and listed.
    private static func occlusionText(in view: UIView) -> String {
        #if RETROPAL_DUO_SDK
        if #available(iOS 27.1, *), let window = view.window {
            let regions = view.reservedRegions(kind: .occlusion)
            if regions.isEmpty { return "none reported" }
            return regions.map { region in
                let f = view.convert(region.frame, to: window)
                return "x \(Int(f.minX)) y \(Int(f.minY)) \(Int(f.width)) × \(Int(f.height))"
                    + (region.isActive ? "" : " (inactive)")
            }.joined(separator: "; ")
        }
        #endif
        return "needs RETROPAL_DUO_SDK"
    }

    /// Assigns only a changed value, so an unchanged reading publishes nothing.
    private func set(_ field: inout String, _ value: String) {
        if field != value { field = value }
    }
}

/// A zero-size view inside the page's window: it reports every layout and
/// trait change to the model, which is how the page follows the phone.
private struct DuoProbeAnchor: UIViewRepresentable {
    let model: DuoProbeModel

    func makeUIView(context: Context) -> ProbeView {
        let v = ProbeView()
        v.model = model
        return v
    }
    func updateUIView(_ uiView: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        weak var model: DuoProbeModel?
        // Reported on the next main-queue turn, never inside SwiftUI's own
        // update or a layout pass: the page re-rendering must not feed back.
        private func report() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil else { return }
                self.model?.update(from: self)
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
#endif
