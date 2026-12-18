//
//  DuoWindowReader.swift
//  EmulateurGBA
//
//  The one place the app reads the iPhone Duo from UIKit: which screen a view's
//  window is on, the hinge, and the fold. It turns those into the UIKit-free
//  `DuoContext` (`Data/ControlLayout/DuoLayout.swift`) the layout code takes.
//
//  On every other iPhone and iPad `context` is `nil`, decided from the window's
//  own screen (never `UIScreen.main`, which Apple deprecates on a two-screen
//  device): the screen's native size matches neither Duo panel, so nothing
//  here installs a hinge observer or reports anything.
//
//  THE HINGE (iOS 27.1, `UIHingeInteraction`). A half-open reading can flicker
//  back to closed for a moment while the phone moves, so a new status counts
//  only once it has held for `settleDelay` (twice that for half open), and a
//  reading that returns to the last settled status cancels the change. The
//  delays are to be checked in the Duo simulator (Debug ▸ iPhone Duo probe).
//
//  Built 2026-11-14 for 1.3.6 without a Duo or the Duo simulator at hand: the
//  API names come from Apple's documentation and tech talk.
//
//  THE TWO iOS 27.1 CALLS (the hinge, the fold) compile only with the
//  `RETROPAL_DUO_SDK` flag (Build Settings, Active Compilation Conditions),
//  to be switched on once the app is built with Xcode 27.1: an older SDK has
//  neither symbol, and Swift has no test for "this SDK has it". Without the
//  flag everything else here still works: the Duo's screens are recognised
//  from their size, the layouts adapt, and the pose is taken from the
//  window's shape (laptop when upright and half open is not readable, so
//  the inner screen lays out flat).
//

import UIKit

/// Used from the main thread only (a view controller's layout and the hinge's
/// handler, both main-thread), like the app's other UIKit helpers.
final class DuoWindowReader {

    /// Called on the main thread whenever the context changes (a different
    /// screen, a settled hinge change, a moved fold).
    var onChange: ((DuoContext?) -> Void)?

    /// The current context for the observed view's window, or `nil` off a Duo.
    private(set) var context: DuoContext?

    private weak var view: UIView?
    private var hingeInteraction: UIInteraction?
    /// The last settled "half open" reading.
    private var halfOpen = false
    private var pendingHalfOpen: Bool?
    private var settleWork: DispatchWorkItem?
    static let settleDelay: TimeInterval = 0.35

    /// Observes `view` and re-reads its window. Cheap and safe to call on every
    /// layout pass (that is what it is for: the window moves to the other
    /// screen when the phone opens or closes). A change is announced on the
    /// next main-queue turn, never inside the caller's layout pass, so a
    /// handler that lays the view out again cannot re-enter it.
    func attach(to view: UIView) {
        if self.view !== view { self.view = view }
        installHingeIfNeeded()
        refresh()
    }

    func detach() {
        settleWork?.cancel()
        settleWork = nil
        if let interaction = hingeInteraction { view?.removeInteraction(interaction) }
        hingeInteraction = nil
        view = nil
        context = nil
    }

    /// Recomputes the context from the view's window (its screen, its size, the
    /// fold). Call from `viewDidLayoutSubviews` / `viewWillTransition`: the
    /// screen changes when the phone opens or closes, and the window resizes.
    func refresh() {
        let next = Self.context(for: view, halfOpen: halfOpen)
        guard next != context else { return }
        context = next
        DispatchQueue.main.async { [weak self] in
            guard let self, self.context == next else { return }
            self.onChange?(next)
        }
    }

    // MARK: - Reading

    /// The Duo screen the view's window is on, or `nil`.
    static func screen(for view: UIView?) -> DuoScreen? {
        guard let screen = view?.window?.windowScene?.screen else { return nil }
        return DuoScreen.kind(nativeSize: screen.nativeBounds.size)
    }

    static func context(for view: UIView?, halfOpen: Bool) -> DuoContext? {
        guard let view, let screen = screen(for: view) else { return nil }
        let fold = foldRect(in: view)
        let pose = DuoContext.pose(screen: screen, halfOpen: halfOpen, fold: fold,
                                   windowSize: view.bounds.size)
        return DuoContext(screen: screen, pose: pose, fold: fold)
    }

    /// The fold in the view's coordinates, from the system's reserved regions
    /// (iOS 27.1). `nil` when the system reports none, or before iOS 27.1.
    static func foldRect(in view: UIView) -> CGRect? {
        #if RETROPAL_DUO_SDK
        if #available(iOS 27.1, *) {
            let regions = view.reservedRegions(kind: .division).filter(\.isActive)
            return regions.first?.frame
        }
        #endif
        return nil
    }

    // MARK: - Hinge

    private func installHingeIfNeeded() {
        guard hingeInteraction == nil, let view, Self.screen(for: view) != nil else { return }
        #if RETROPAL_DUO_SDK
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { [weak self] _, update in
                guard let status = update.hinge?.status else { return }
                let reading: Bool?
                switch status {
                case .partiallyOpen: reading = true
                case .closed, .fullyOpen: reading = false
                default: reading = nil
                }
                guard let reading else { return }
                DispatchQueue.main.async { self?.hingeRead(halfOpen: reading) }
            }
            view.addInteraction(interaction)
            hingeInteraction = interaction
        }
        #endif
    }

    /// A raw hinge reading. It becomes the settled state once it has held for
    /// `settleDelay` (doubled for half open, the reading that flickers).
    private func hingeRead(halfOpen reading: Bool) {
        if reading == halfOpen {
            // Back to where it was: whatever was pending is cancelled.
            settleWork?.cancel()
            settleWork = nil
            pendingHalfOpen = nil
            return
        }
        guard pendingHalfOpen != reading else { return }
        pendingHalfOpen = reading
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingHalfOpen == reading else { return }
            self.pendingHalfOpen = nil
            self.halfOpen = reading
            self.refresh()
        }
        settleWork = work
        let delay = reading ? Self.settleDelay * 2 : Self.settleDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
