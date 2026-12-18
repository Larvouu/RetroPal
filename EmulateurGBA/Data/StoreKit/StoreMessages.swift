//
//  StoreMessages.swift
//  EmulateurGBA
//
//  The App Store's own sheets, never over a game (1.3.6, his decision of
//  2026-12-10, with the win-back offers set up in App Store Connect).
//
//  StoreKit shows some sheets by itself when the app opens or comes back to
//  the screen: a win-back offer to a lapsed subscriber (iOS 18), a billing
//  problem, a price-increase consent. Left alone, it shows them over whatever
//  is on screen, a game included, and the rule for anything about Pro is
//  "never during play". Once the app reads `Message.messages`, StoreKit hands
//  each message here instead of showing it, and the app decides when.
//
//  The rule here is one line: no game on screen, it shows at once, exactly as
//  StoreKit would have; a game on screen, it waits until the library is back
//  (`LibraryView.coverDidDismiss` calls `showHeld`). Every reason is held the
//  same way, a billing problem included: it waits minutes, not days, and a
//  sheet over a game is the same interruption whatever it says.
//

import StoreKit
import UIKit

@MainActor
final class StoreMessages {
    static let shared = StoreMessages()

    /// Messages that arrived while a game was on screen, oldest first.
    private var held: [Message] = []
    private var listener: Task<Void, Never>?

    private init() {}

    /// Starts reading the App Store's messages. Called once, as the app's
    /// window comes up; StoreKit delivers anything pending from then on.
    func start() {
        guard listener == nil else { return }
        listener = Task { @MainActor [weak self] in
            for await message in Message.messages {
                self?.receive(message)
            }
        }
    }

    private func receive(_ message: Message) {
        // The game's session flag (`LibraryView.playGame` raises it, its
        // cover's dismissal lowers it): the same one that holds the widget.
        if WidgetSnapshotWriter.isGameLoaded {
            held.append(message)
        } else {
            display(message)
        }
    }

    /// The library is back on screen: what waited is shown, one after the
    /// other (StoreKit queues its own sheets). Nothing if nothing waited.
    func showHeld() {
        guard !WidgetSnapshotWriter.isGameLoaded, !held.isEmpty else { return }
        let waiting = held
        held.removeAll()
        for message in waiting { display(message) }
    }

    /// StoreKit may decide not to show it (the billing problem fixed in the
    /// meantime): that is its call, not a failure to report.
    private func display(_ message: Message) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else {
            held.append(message)
            return
        }
        // Called with `await` inside a task on purpose: written that way it
        // compiles whether the SDK declares `display(in:)` async or not
        // (Apple's own examples show both); a sync call only earns a warning.
        Task { @MainActor in
            try? await message.display(in: scene)
        }
    }
}
