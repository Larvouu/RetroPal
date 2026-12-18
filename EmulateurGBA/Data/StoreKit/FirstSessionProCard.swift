//
//  FirstSessionProCard.swift
//  EmulateurGBA
//
//  The first-session Pro card (1.3.6, his decision of 2026-12-05): which lines
//  it shows. Kept free of SwiftUI and UIKit so the tests can ask it.
//
//  WHY IT EXISTS. About 15 % of players ever see a Pro sheet (TelemetryDeck):
//  most never learn Pro exists. The card
//  tells them once, after they have played, and its first words are that the
//  app is free and stays free (his rule of 2026-11-14: nobody may think they
//  must pay to play). Then up to four things Pro adds, chosen from what THIS
//  player did, because a feature they already reached for is one they can
//  picture (the locked features a player taps convert best on the funnel).
//
//  WHEN (`PromptTracker.shouldShowFirstSessionCard`): back in the library, once,
//  after ten minutes of play in total; never on the exit that asks for a rating;
//  inside the Pro sheets' common 7-day gap and lifetime cap of three.
//

import Foundation

enum FirstSessionProCard {

    /// What the player did before the card, from `PromptTracker`.
    struct Usage: Equatable {
        var rewound = false
        var savedState = false
        var changedSpeed = false
        var usedController = false
    }

    /// One thing Pro adds, as the card names it.
    enum Benefit: String, CaseIterable, Equatable {
        case rewind, slots, speeds, controls, cheats
    }

    /// How many lines the card shows.
    static let lineCount = 4

    /// The lines: what the player used first (rewind, save states, speed, a
    /// controller, in that order), then the fill-up in the order Pro sells best
    /// (cheat codes, the feature players reach for most often and buy most
    /// after, `objectives.md` § GRADE-3; then speeds, slots, rewind), without a
    /// repeat, `lineCount` lines in all.
    static func benefits(for usage: Usage) -> [Benefit] {
        var lines: [Benefit] = []
        if usage.rewound { lines.append(.rewind) }
        if usage.savedState { lines.append(.slots) }
        if usage.changedSpeed { lines.append(.speeds) }
        if usage.usedController { lines.append(.controls) }
        for fill in [Benefit.cheats, .speeds, .slots, .rewind] where !lines.contains(fill) {
            lines.append(fill)
        }
        return Array(lines.prefix(lineCount))
    }
}
