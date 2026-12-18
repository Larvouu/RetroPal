//
//  AppScreen.swift
//  EmulateurGBA
//
//  The screen the app is on, for the sizes estimated from the screen rather
//  than from a view. Added for the iPhone Duo (1.3.6, 2026-11-14).
//

import UIKit

/// The screen the app is on, for the few sizes estimated from the screen
/// rather than a view (share-sheet heights, the share card's width).
///
/// Replaces `UIScreen.main` (2026-11-14), which Apple deprecates on a device
/// with two screens: on the iPhone Duo it may name the screen the app is not
/// on. This is the screen of the foreground app window (the TV's scene, an
/// external display, is skipped). On every iPhone and iPad, one screen, it is
/// the same screen `UIScreen.main` was, so the bounds are identical.
enum AppScreen {
    /// Read from the same places `UIScreen.main.bounds` was (SwiftUI view
    /// bodies, on the main thread), and left without an isolation annotation
    /// so it compiles exactly where that call did.
    static var bounds: CGRect {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowApplication }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.screen.bounds ?? UIScreen.main.bounds
    }
}
