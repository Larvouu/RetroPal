//
//  DuoLayout.swift
//  EmulateurGBA
//
//  Apple's foldable iPhone, the iPhone Duo (iOS 27.1), as the layout code sees
//  it: which screen a window is on, how the phone is folded, and where the
//  fold is. Added for 1.3.6 (2026-11-14).
//
//  THE RULE THAT KEEPS EVERY OTHER DEVICE UNTOUCHED. Every Duo-specific line in
//  the app is gated on a `DuoContext`, and a `DuoContext` exists only when the
//  window's screen is one of the Duo's two panels (`DuoScreen.kind`). On any
//  other iPhone or iPad it is `nil`, and every function that takes one returns
//  its input unchanged for `nil`. So the iPhone and iPad layouts are not
//  "probably the same": they go through the exact code they went through
//  before, which the Linux harness proves line by line (the 7,722-line dump
//  of every console on every iPhone and iPad size, diffed to zero).
//
//  THE DEVICE (Apple's specs page, read 2026-11-14; tech talk "Prepare your app
//  for iPhone Duo"):
//  - Outer screen, 1398 x 2034 px at 460 ppi (466 x 678 pt at 3x): an ordinary
//    iPhone screen, compact width, upright or on its side.
//  - Inner screen, 1878 x 2670 px at 430 ppi: regular x regular like an iPad.
//    Its windows are 669 x 951 / 951 x 669 pt. It does NOT honour the app's
//    supported orientations, it offers Split View, and it folds through the
//    middle (`reservedRegions(kind: .division)` gives the fold's rect).
//  - Opening or closing the phone moves the running app to the other screen,
//    resizing it live.
//
//  Kept free of UIKit (like `LayoutFamily`) so the tests and the Linux harness
//  can run every function here.
//

import CoreGraphics

/// Which of the Duo's two screens a window is on.
enum DuoScreen: Equatable {
    case outer
    case inner

    /// The screen's PANEL size, in pixels, as `UIScreen.nativeBounds` reports it
    /// (portrait, short side first). Apple's specs page, 2026-11-14.
    static let outerPanel = CGSize(width: 1398, height: 2034)
    static let innerPanel = CGSize(width: 1878, height: 2670)

    /// The screenshot / 3x size of the inner screen (951 x 669 pt at 3x), which
    /// is what the simulator may report instead of the panel. Accepted too, so
    /// detection does not hang on which of the two the system hands back.
    static let innerRender = CGSize(width: 2007, height: 2853)

    /// The Duo screen a panel of this native size is, or `nil` for every other
    /// iPhone and iPad screen. Orientation-free (the short side is compared to
    /// the short side). No iPhone or iPad panel matches any of the three: the
    /// nearest, the iPad mini's 1488 x 2266, is 90 px off on its short side.
    static func kind(nativeSize: CGSize) -> DuoScreen? {
        let short = min(nativeSize.width, nativeSize.height)
        let long = max(nativeSize.width, nativeSize.height)
        func matches(_ panel: CGSize) -> Bool {
            abs(short - panel.width) <= 2 && abs(long - panel.height) <= 2
        }
        if matches(outerPanel) { return .outer }
        if matches(innerPanel) || matches(innerRender) { return .inner }
        return nil
    }
}

/// How the phone is folded, from `UIHingeInteraction` (iOS 27.1). Only the
/// inner screen can be folded; the outer screen is always `.closed`.
enum DuoPose: Equatable {
    /// Closed: the app is on the outer screen.
    case closed
    /// Open flat (or the hinge has not reported yet): the inner screen is one
    /// flat surface, laid out like an iPad window.
    case flat
    /// Half open with the fold running ACROSS the window (the phone stands
    /// like a small laptop): picture above the fold, controls below it.
    case laptop
    /// Half open with the fold running DOWN the window (held like a book): the
    /// game stays as it is, only the pause menu moves to one half.
    case book
}

/// Everything the layout needs to know about the Duo, for one window.
struct DuoContext: Equatable {
    var screen: DuoScreen
    var pose: DuoPose
    /// The fold, in the window's coordinates, when the system reports one
    /// (`reservedRegions(kind: .division)`); `nil` when it does not.
    var fold: CGRect?

    /// The pose for a window of this size, given whether the hinge reads half
    /// open and where the fold is. The shape of the fold decides laptop or book:
    /// a fold wider than tall runs across the window. Without a fold rect the
    /// window's own shape decides (upright = across, as on the real device).
    static func pose(screen: DuoScreen, halfOpen: Bool, fold: CGRect?, windowSize: CGSize) -> DuoPose {
        guard screen == .inner else { return .closed }
        guard halfOpen else { return .flat }
        if let fold, fold.width > 0, fold.height > 0 {
            return fold.width >= fold.height ? .laptop : .book
        }
        return windowSize.height >= windowSize.width ? .laptop : .book
    }

    /// The fold band to lay out around in laptop pose: the reported rect, or,
    /// when the system gives none, a band at the window's middle the size of
    /// the one Apple's design talk shows (about 40 pt). Always spans the window.
    func laptopFold(in windowSize: CGSize) -> CGRect {
        if let fold, fold.height > 0, fold.width >= fold.height {
            return CGRect(x: 0, y: fold.minY, width: windowSize.width, height: fold.height)
        }
        let band: CGFloat = 40
        return CGRect(x: 0, y: (windowSize.height - band) / 2, width: windowSize.width, height: band)
    }

    /// The half of the window the pause menu takes in book pose: the trailing
    /// half, beyond the fold (the reported fold, or the middle).
    func bookMenuFrame(in windowSize: CGSize) -> CGRect {
        let split: CGFloat
        if let fold, fold.width > 0, fold.height >= fold.width {
            split = fold.maxX
        } else {
            split = windowSize.width / 2
        }
        return CGRect(x: split, y: 0, width: max(0, windowSize.width - split), height: windowSize.height)
    }

    /// The half of the window the pause menu takes in laptop pose: below the
    /// fold, where the controls are.
    func laptopMenuFrame(in windowSize: CGSize) -> CGRect {
        let fold = laptopFold(in: windowSize)
        return CGRect(x: 0, y: fold.maxY, width: windowSize.width,
                      height: max(0, windowSize.height - fold.maxY))
    }
}
