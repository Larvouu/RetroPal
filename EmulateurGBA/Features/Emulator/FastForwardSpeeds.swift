//
//  FastForwardSpeeds.swift
//  EmulateurGBA
//
//  The shell's fast-forward button (1.3.6, his decision of 2026-12-07): it
//  took CLIP's place on every console (clip stays in the pause menu), and one
//  tap toggles between two speeds. Free players toggle 1x and 1.5x, the two
//  free speeds; a Pro player picks the pair (0.5x and 4x, 1x and 3x...) by
//  holding the button. One pair for the whole app, not per game: it is how
//  the player likes to play, and the per-game speed already remembers where
//  each game was left.
//
//  The controller's hold-to-fast-forward shortcut uses `holdSpeed`, so a free
//  player holds at 1.5x, not the 3x it gave without a Pro check until 1.3.5.
//

import Foundation

enum FastForwardSpeeds {
    /// Every speed the app runs at, in the pause menu's order.
    static let all: [Double] = [0.25, 0.5, 1, 1.5, 2, 3, 4]
    /// The speeds a free player has.
    static let free: Set<Double> = [1, 1.5]

    static let normalKey = "ff.normalSpeed"
    static let fastKey = "ff.fastSpeed"
    /// How many toggles have shown the "hold to choose" line (the first three).
    static let hintCountKey = "ff.hintShownCount"
    static let hintTaps = 3

    static let freePair = (normal: 1.0, fast: 1.5)
    /// A Pro player's pair until they choose one: the classic fast forward.
    static let proDefaultPair = (normal: 1.0, fast: 3.0)

    /// The two speeds the button toggles between. Free players always get the
    /// free pair, whatever is stored (a lapsed subscription falls back here).
    static func pair(isPro: Bool, defaults: UserDefaults = .standard) -> (normal: Double, fast: Double) {
        guard isPro else { return freePair }
        let n = defaults.double(forKey: normalKey), f = defaults.double(forKey: fastKey)
        guard all.contains(n), all.contains(f), n != f else { return proDefaultPair }
        return (n, f)
    }

    static func setPair(normal: Double, fast: Double, defaults: UserDefaults = .standard) {
        defaults.set(normal, forKey: normalKey)
        defaults.set(fast, forKey: fastKey)
    }

    /// The speed one tap goes to: back to normal when the fast speed is on,
    /// to the fast speed otherwise (also from a speed picked in the pause menu).
    static func toggled(from current: Double, isPro: Bool, defaults: UserDefaults = .standard) -> Double {
        let p = pair(isPro: isPro, defaults: defaults)
        return current == p.fast ? p.normal : p.fast
    }

    /// The controller shortcut's speed while held: the pair's fast speed, so
    /// it is 1.5x for a free player (it was 3x for everyone until 1.3.5).
    static func holdSpeed(isPro: Bool, defaults: UserDefaults = .standard) -> Double {
        pair(isPro: isPro, defaults: defaults).fast
    }

    /// "1,5x" in the player's own decimal separator, as the pause menu writes it.
    static func label(_ speed: Double) -> String {
        speed == speed.rounded() ? "\(Int(speed))x" : speed.formatted() + "x"
    }
}
