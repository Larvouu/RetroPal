//
//  EmulatorViewController.swift
//  EmulateurGBA
//
//  UIKit view controller for the active emulator session.
//  Manages Metal display, touch controls, overlay menu, and emulation lifecycle.
//

import UIKit
import MetalKit
import SwiftUI
import StoreKit
import CoreData
import os

final class EmulatorViewController: UIViewController, TouchControlsDelegate, OverlayMenuDelegate, NDSTouchOverlayDelegate {
    private let session: EmulatorSession

    /// Serializes all save-state file IO (manual save/load, auto-save on quit
    /// and on background) off the main thread. The coordinated write goes
    /// through NSFileCoordinator, which can block on the system file-coordination
    /// / iCloud daemon; running it on the main thread froze the whole UI (incl.
    /// the Quit button) when iCloud was wedged. Serial so two operations never
    /// touch the emulator bridge at once. Safe because the emulator is always
    /// paused at these points (the pause menu pauses it; backgrounding pauses it).
    /// Shared by every game screen (`EmulatorSession.workQueue`).
    private let saveIOQueue = EmulatorSession.workQueue
    private let romURL: URL
    /// Which control/layout family this game belongs to (GBA, GB/GBC, or NDS).
    /// Drives the on-screen button set, the default layout, and the active preset
    /// bucket. Resolved once from the ROM extension at init.
    private let presetSystem: PresetSystem
    /// "Play as Player 2" for this game (`PlayAsPlayerTwo`), read once: it is
    /// chosen on the game's page, which a game on screen never shows.
    private lazy var playsAsPlayerTwo = PlayAsPlayerTwo.isOn(romBasename: romName)
    /// The console port a player of the app's order plays: ports 1 and 2
    /// swapped while this game is played as Player 2.
    private func port(for player: Int) -> Int {
        PlayAsPlayerTwo.port(forPlayer: player, system: presetSystem, isOn: playsAsPlayerTwo)
    }
    /// The port the touch controls play: the person's, so player 1's.
    private var touchPlayer: Int { port(for: 0) }
    /// The console this ROM belongs to, read once from the file
    /// (`ROMSystemType.resolve`): the extension alone cannot tell a PSP `.iso`
    /// from a PlayStation one. Every question below that needs the console asks
    /// this, so the controls, the cheats and the analytics cannot disagree.
    private let romSystem: ROMSystemType?
    private var metalView: EmulatorMetalView!
    /// Cosmetic console "dress" drawn behind the screen + controls (GB/GBC for now).
    private let consoleSkin = ConsoleSkinView()
    private let controls: TouchControlsView
    private let overlay = OverlayMenuView()
    /// The pause menu's four edges, kept so the iPhone Duo can confine it to
    /// one half of the folded screen (`applyDuoOverlayFrame`). Everywhere else
    /// they pin it to the whole view, as they always did.
    private var overlayConstraints: [NSLayoutConstraint] = []
    /// The iPhone Duo, read from this view's window (`DuoWindowReader`). Its
    /// context is nil on every other iPhone and iPad, and every Duo line in
    /// this controller is gated on it.
    private let duoReader = DuoWindowReader()
    private var duoContext: DuoContext? { duoReader.context }
    /// Rolling recorder for the shareable gameplay clip (1.1). Owned here; the
    /// metal view holds a weak ref and feeds it frames during play.
    private let clipRecorder = GameplayClipRecorder()
    private var ndsTouchOverlay: NDSTouchOverlay?
    /// The 3DS's touch screen, over the bottom screen inside its one picture
    /// (phase 1, CTRTouchOverlay.swift). nil on every other console.
    private var ctrTouchOverlay: CTRTouchOverlay?
    /// The DS's lid, closed from the pause menu (asked 2026-09-28): the core is
    /// told, and the top screen shows `lidMessage` until the player opens it,
    /// with any button or from the menu.
    private var ndsLidClosed = false
    /// The press that opened the lid is the player's "open", not a game input:
    /// the buttons reach the game again once everything is released.
    private var swallowsLidOpeningPress = false
    private let lidMessage = NDSLidMessageView()

    private var currentSpeed: Double {
        get { _currentSpeed }
        set {
            _currentSpeed = newValue
            let key = "speed_\(romName)"
            UserDefaults.standard.set(newValue, forKey: key)
        }
    }
    private var _currentSpeed: Double = 1.0

    /// Per-game screen orientation (Auto / Lock Landscape / Lock Portrait),
    /// loaded in init and applied on first appearance + when changed.
    private var currentOrientationMode: GameOrientationMode = .auto
    private var didApplyInitialOrientation = false
    /// `viewDidAppear` has run once. A question asked before (`resumeFailed`,
    /// which the twelve non-3DS consoles reach inside `viewDidLoad`, while the
    /// screen is still being presented) waits in `askWhenOnScreen`: presented
    /// during that transition, UIKit drops it, and the game stayed black and
    /// stopped with nothing asked (audit, 2026-10-29).
    private var hasAppeared = false
    private var askWhenOnScreen: (() -> Void)?

    /// Tracks active play time (excludes paused/overlay time).
    /// Reset on each resume, accumulated into `accumulatedPlaySeconds`.
    private var lastResumeTime = Date()
    private var accumulatedPlaySeconds: TimeInterval = 0
    /// The whole session's play time (survives the background/foreground
    /// banking that resets `accumulatedPlaySeconds`), for the anonymous
    /// bucketed play_session signal at quit.
    private var sessionTotalPlaySeconds: TimeInterval = 0

    /// Slot to load immediately after ROM loads (nil = fresh start)
    var loadSlotOnStart: Int?

    /// Between `loadAndStart` and the game running: the boot is on the save
    /// queue and the loading cover is up. Nothing may pause, resume or open the
    /// pause menu on a game that does not exist yet.
    private var isBooting = false
    /// The slot a resume could not load, kept from the auto-save until the
    /// player decides (`resumeFailed`): an auto-save over it would destroy it.
    private var unloadedResumeSlot: Int?
    /// The 3DS's loading cover (`showLoadingCover`).
    private var loadingCover: UIView?

    /// User-facing display name (post-rename). Used for the screenshot share card
    /// so a renamed game shows the user's chosen title, not the raw ROM filename.
    /// Falls back to the filename when nil.
    var gameTitle: String?

    /// Called when the user quits to library
    var onQuit: (() -> Void)?

    /// File size recorded at import. Used to pre-flight the on-disk ROM before
    /// handing it to the core (a missing/truncated file is the cause of the rare
    /// "won't load" black screen). 0 = unknown, so the size comparison is skipped.
    var expectedROMSize: Int64 = 0

    /// Bridge to the SwiftUI `.sheet` that presents the share cards (clip +
    /// screenshot). Set by `EmulatorScreen`. Owned there (as a `@StateObject`),
    /// so a weak ref is safe — it outlives the VC's use of it.
    weak var shareModel: EmulatorShareModel?

    /// Diagnostic log for the ROM load path. Uses os.Logger so a failure on a
    /// tester's device is traceable via Console / sysdiagnose even in Release.
    private static let romLoadLog = Logger(subsystem: "com.retropal", category: "rom-load")

    /// The speed just set by the shell's fast-forward button (`showSpeedBadge`).
    private let speedBadge: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.layer.masksToBounds = true
        label.alpha = 0
        label.numberOfLines = 2
        label.adjustsFontSizeToFitWidth = false
        label.isUserInteractionEnabled = false
        return label
    }()
    private var speedBadgeHide: DispatchWorkItem?
    /// Holds the editor's delegate while the pause menu's editor is open (the
    /// editor keeps it weak).
    private var inGameEditorRelay: InGameEditorRelay?
    /// The shell button's fast speed muted the sound (so its normal speed
    /// gives it back); a mute the player chose is never undone.
    private var ffToggleDidMute = false

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    init(romURL: URL, session: EmulatorSession) {
        self.romURL = romURL
        self.session = session
        // Which control view: the one that owns the buttons this console has.
        // The DS adds X, Y and Mic; the SNES adds X and Y; everything else uses
        // the base set. Chosen from the ROM's extension rather than from the
        // core, because the SNES has no property like `hasTouchScreen` to ask.
        // The control view is chosen from the SAME resolution as the layout
        // family below, rather than from a separate chain of flags. It used to
        // ask two questions ("is it the DS?", "is it the SNES?") and a third
        // console would have needed a third; this asks one.
        let romSystem = ROMSystemType.resolve(url: romURL)
        self.romSystem = romSystem
        let family: PresetSystem = session.hasTouchScreen ? .nds : Self.layoutFamily(romSystem)
        // NDS stays authoritative via the running core (`hasTouchScreen`);
        // every other console comes from the file type, falling back to the GBA
        // for anything unrecognised but non-touch.
        self.controls = TouchControlsView.make(for: family)
        self.presetSystem = family
        super.init(nibName: nil, bundle: nil)
        currentOrientationMode = GameOrientationMode(
            rawValue: UserDefaults.standard.string(forKey: orientationKey) ?? "") ?? .auto
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        // Console dress (cosmetic) sits behind everything; frame/geometry set in layout.
        consoleSkin.system = presetSystem
        consoleSkin.translatesAutoresizingMaskIntoConstraints = true
        view.addSubview(consoleSkin)

        // Metal view — frame set manually in viewDidLayoutSubviews (not Auto Layout)
        metalView = EmulatorMetalView(frame: .zero, device: nil)
        metalView.translatesAutoresizingMaskIntoConstraints = true
        view.addSubview(metalView)

        // Touch controls overlay
        controls.translatesAutoresizingMaskIntoConstraints = false
        controls.delegate = self
        controls.onMenuTap = { [weak self] in self?.showOverlay() }
        // The PlayStation pad's ANALOG switch. Cast rather than added to the
        // base class, the same way the DS's microphone is reached: no other
        // console has anything this control corresponds to.
        (controls as? PS1TouchControlsView)?.onModePressed = { [weak self] in
            guard let self else { return }
            self.session.pressAnalogModeButton(player: self.touchPlayer)
        }
        // The on-screen sticks. They report y positive DOWN already, which is
        // what the session passes on, so unlike a physical pad there is nothing
        // to flip: GameController is the one source that measures the other way.
        (controls as? PS1TouchControlsView)?.onSticksChanged = { [weak self] left, right in
            guard let self else { return }
            self.touchSticks = (left, right)
            self.sendSticks(port: self.touchPlayer)
        }
        // The Nintendo 64's control stick, its only one: the C buttons are
        // buttons and travel in the mask, so the right stick stays centred.
        (controls as? N64TouchControlsView)?.onStickChanged = { [weak self] value in
            guard let self else { return }
            self.touchSticks = (value, .zero)
            self.sendSticks(port: self.touchPlayer)
        }
        // The shell's fast-forward button (1.3.6, in CLIP's seat; clip is in
        // the pause menu): a tap toggles between the two speeds, a hold
        // chooses them. It fires once per press (on release, or at the hold).
        controls.onFastForwardTap = { [weak self] in self?.toggleFastForward() }
        controls.onFastForwardHold = { [weak self] in self?.presentFastForwardPicker() }
        view.addSubview(controls)

        // NDS touch screen overlay (placed over the bottom screen area)
        // Insert above metalView but below controls so it doesn't steal button touches
        if session.hasTouchScreen {
            let touchOverlay = NDSTouchOverlay()
            touchOverlay.delegate = self
            touchOverlay.translatesAutoresizingMaskIntoConstraints = true
            view.insertSubview(touchOverlay, aboveSubview: metalView)
            ndsTouchOverlay = touchOverlay
            // The closed-lid message, over the screens and under the controls.
            lidMessage.isHidden = true
            view.insertSubview(lidMessage, aboveSubview: touchOverlay)
        } else if presetSystem == .n3ds {
            // The 3DS's bottom screen is part of its one picture (phase 1), so
            // it is not `hasTouchScreen`: its own overlay, at the same place in
            // the stacking, framed in `layoutGameView`.
            let touchOverlay = CTRTouchOverlay()
            touchOverlay.delegate = self
            touchOverlay.translatesAutoresizingMaskIntoConstraints = true
            view.insertSubview(touchOverlay, aboveSubview: metalView)
            ctrTouchOverlay = touchOverlay
        }

        // Pause overlay (hidden initially)
        // Rewind is now every console's, not just the GBA family. The DS path
        // samples every five seconds and stores deltas rather than appending a
        // 19 MB state per frame; see MelonDSBridge's rewind section for the
        // measurements behind that.
        // The 3DS's too since 2026-10-20 (CTRBridge.mm, Rewind: patches 0014
        // to 0016).
        // From the controls themselves, not from `hasTouchScreen`: the SNES locks
        // X and Y as well and that flag cannot say so.
        overlay.setLockableButtons(controls.lockableLetters)
        // The lid row, on the DS alone: the one console here that folds.
        overlay.setShowsLidButton(presetSystem == .nds)
        overlay.setSkinIcon(UIImage(named: skinIconAssetName))      // console glyph on the Skin button
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.delegate = self
        overlay.isHidden = true
        view.addSubview(overlay)
        // A controller moves through the pause menu's buttons and presses them
        // with A (`ControllerNavigator`), starting on Resume.
        ControllerNavigator.shared.registerUIKitRoot(overlay, preferred: overlay.controllerDefaultButton)

        setupController()
        // A game REPLACED rather than quit (a file or widget opened mid-game)
        // ends through Quit's own save path. AirDrop accepted with the game in
        // front never backgrounds the app, so no auto-save had run, and
        // nothing else would end the session (audit 2026-10-12).
        session.endForReplacement = { [weak self] in self?.endForReplacement() }

        // Status label
        view.addSubview(statusLabel)
        view.addSubview(speedBadge)

        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

        ])
        // Overlay covers full screen (one half of it on a folded iPhone Duo,
        // `applyDuoOverlayFrame`).
        overlayConstraints = [
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ]
        NSLayoutConstraint.activate(overlayConstraints)
        duoReader.onChange = { [weak self] _ in self?.duoContextDidChange() }

        registerLifecycleObservers()

        // The RA unlock share card is presented by EmulatorScreen (SwiftUI),
        // not by this controller, so it can't pause/resume gameplay itself.
        // Arm the model with the same contract the screenshot/clip cards get
        // in their present methods: bank the live play interval, pause, and
        // resume through the sheet's onDismiss (guarded, so the pause-menu
        // case stays paused). Without this, closing the card left the game
        // stuck paused until a manual pause-menu resume.
        shareModel?.pauseForCard = { [weak self] in
            guard let self else { return }
            self.shareModel?.onDismiss = { [weak self] in
                self?.resumeGameplayIfForeground(viaDismiss: true)
            }
            guard self.session.isRunning else { return }
            self.accumulatedPlaySeconds += Date().timeIntervalSince(self.lastResumeTime)
            self.lastResumeTime = Date()
            self.session.pause()
            self.metalView.stopRendering()
        }

        loadAndStart()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        metalView.stopRendering()
        session.pause()
        NotificationCenter.default.removeObserver(self)
        // Give the television back its idle screen. Like the orientation lock
        // below, this fires on dismiss (quit) and not on app backgrounding, so
        // a backgrounded game keeps its picture on the TV while paused.
        ExternalDisplayManager.shared.setSource(nil)
        // Never leave the library holding the screen awake.
        UIApplication.shared.isIdleTimerDisabled = false
        // Release any per-game orientation lock so the library rotates freely
        // again. This fires on dismiss (quit), not on app backgrounding, so a
        // locked game keeps its lock across background/foreground.
        AppOrientationLock.mask = AppOrientationLock.unlocked
        // The controllers go back to the app: one player, and the buttons iOS
        // keeps a gesture on (Home, Share) back to iOS. `viewDidAppear` takes both again if this screen returns.
        ControllerManager.shared.activePlayerCount = 1
        ControllerManager.shared.claimsSystemButtons = false
        ControllerNavigator.shared.gameScreenActive = false
        ControllerNavigator.shared.gameOwnsInput = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Enforce the per-game orientation once the window/scene exists. The
        // dynamic supportedInterfaceOrientations already biases presentation;
        // this rotates a locked game into place and overrides the iOS lock.
        if !didApplyInitialOrientation {
            didApplyInitialOrientation = true
            applyOrientation(currentOrientationMode)
        }
        hasAppeared = true
        if let ask = askWhenOnScreen {
            askWhenOnScreen = nil
            ask()
        }
        // Hand the live game view to any connected television. Idempotent, and
        // a no-op when nothing is plugged in or the user is not Pro.
        ExternalDisplayManager.shared.setSource(metalView)
        updateIdleTimer()
        // While a game is on screen its console's players are heard, the
        // controllers' Home button opens the pause menu, and their Share
        // button is SELECT rather than an iOS screenshot or recording
        // (released on the way out, in `viewWillDisappear`).
        ControllerManager.shared.activePlayerCount = presetSystem.playerCount
        ControllerManager.shared.claimsSystemButtons = true
        // The controller plays the game, except while the pause menu is open,
        // where it moves through the menu (`ControllerNavigator`).
        ControllerNavigator.shared.gameScreenActive = true
        ControllerNavigator.shared.gameOwnsInput = overlay.isHidden
        // Initial status bar state (a locked rotation, if any, also fires
        // viewWillTransition which refreshes it).
        updateSystemChrome(isPortrait: expectedPortrait())
    }

    /// Pin (or release) the device orientation for this game. Setting the
    /// app-wide mask via `AppOrientationLock` is what makes the lock *hold*
    /// against physical rotation and the iOS portrait lock: the system reads
    /// that mask from the app delegate (it never queries this nested VC).
    /// `requestGeometryUpdate` then snaps the device into the locked
    /// orientation immediately.
    private func applyOrientation(_ mode: GameOrientationMode) {
        let mask: UIInterfaceOrientationMask
        switch mode {
        case .auto: mask = AppOrientationLock.unlocked
        case .landscape: mask = .landscape
        case .portrait: mask = .portrait
        }
        AppOrientationLock.mask = mask
        setNeedsUpdateOfSupportedInterfaceOrientations()
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }

    // MARK: - App Lifecycle

    private var hasShownScreenshotPopupThisSession = false

    private func registerLifecycleObservers() {
        let nc = NotificationCenter.default
        // System screenshot detection
        nc.addObserver(self, selector: #selector(userDidTakeScreenshot),
                       name: UIApplication.userDidTakeScreenshotNotification, object: nil)
        nc.addObserver(self, selector: #selector(appWillResignActive),
                       name: UIApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidBecomeActive),
                       name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(appDidEnterBackground),
                       name: UIApplication.didEnterBackgroundNotification, object: nil)
        // A television appearing or disappearing mid-game changes whether the
        // phone is still the input surface.
        nc.addObserver(self, selector: #selector(externalDisplayDidChange),
                       name: ExternalDisplayManager.didChangeNotification, object: nil)
        // The Nintendo 64's picture can no longer be updated (N64Bridge.h).
        nc.addObserver(self, selector: #selector(n64DisplayLost),
                       name: Notification.Name("N64BridgeDisplayLostNotification"), object: nil)
        // The PSP draws through the same Vulkan frontend and reports the same
        // loss the same way (PSPBridge.h); the alert names neither console.
        nc.addObserver(self, selector: #selector(n64DisplayLost),
                       name: Notification.Name("PSPBridgeDisplayLostNotification"), object: nil)
        // The PSP's boot runs INSIDE its first frames, after the load said yes,
        // and a game it cannot start fails there (PSPBridge.h).
        nc.addObserver(self, selector: #selector(pspBootFailed),
                       name: Notification.Name("PSPBridgeBootFailedNotification"), object: nil)
        // A PSP game that had booted and stopped for good (PSPBridge.h, patch 0002).
        nc.addObserver(self, selector: #selector(pspGameHalted),
                       name: Notification.Name("PSPBridgeGameHaltedNotification"), object: nil)
        // The 3DS draws through the same Vulkan frontend too (CTRBridge.h).
        nc.addObserver(self, selector: #selector(n64DisplayLost),
                       name: Notification.Name("CTRBridgeDisplayLostNotification"), object: nil)
        // A 3DS game that has ended: closed itself, or not started again by
        // an in-game reboot (CTRBridge.h).
        nc.addObserver(self, selector: #selector(ctrGameEnded),
                       name: Notification.Name("CTRBridgeGameEndedNotification"), object: nil)
        // A 3DS game started a camera the player has not allowed (CTRCamera).
        nc.addObserver(self, selector: #selector(ctrCameraDenied),
                       name: CTRCamera.deniedNotification, object: nil)
    }

    /// The game sees black through its camera because the player refused the
    /// permission (or the device restricts it): said once per game, with the
    /// way to allow it. The game is paused while the message shows.
    @objc private func ctrCameraDenied() {
        guard !coreHalted else { return }
        let wasRunning = session.isRunning
        if wasRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            session.pause()
            // The frames stop too, as at every other pause: the 3DS's loop
            // reads no running flag, so a pause of the session alone left the
            // game playing under the message, and on in the background when
            // the player left from it (audit, 2026-10-20).
            metalView.stopRendering()
        }
        // The usual resume, which waits for the app to be in front with
        // nothing over the game; the message being dismissed is what is over
        // it now (`viaDismiss`).
        // During the boot too: `didLoad` does not start the game under the
        // message, so its dismissal must (it stayed paused until the menu,
        // audit 2026-10-29). Still booting then, the resume waits for
        // `didLoad`, which starts it with nothing presented.
        // And whatever `wasRunning` said: the first time, iOS's own permission
        // prompt has already paused the game (`appWillResignActive`), and the
        // refusal reaches here on its own hop, often before the app is active
        // again, whose resume this message then blocks. Gated on "was
        // running", the game stayed paused behind an OK that did nothing
        // (audit, 2026-10-30). The resume's own guards are what keep a game
        // paused that should be (the pause menu, a failed resume's question,
        // a halted core, the boot); a share card is the one `viaDismiss` does
        // not look at, so it is looked at here.
        let resume = { [weak self] in
            guard let self, self.shareModel?.card == nil else { return }
            self.resumeGameplayIfForeground(viaDismiss: true)
        }
        // No screen to present on: no action would ever run, so the game is
        // not left paused waiting for one.
        let shown = ControllerAlert.present(
            title: NSLocalizedString("n3ds.cameraDenied.title", comment: ""),
            message: NSLocalizedString("n3ds.cameraDenied.message", comment: ""),
            actions: [
                .init(title: NSLocalizedString("n3ds.cameraDenied.settings", comment: "")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                    resume()
                },
                .init(title: NSLocalizedString("n3ds.cameraDenied.ok", comment: ""), style: .cancel) { resume() },
            ])
        if !shown { resume() }
    }

    /// Set once the core can no longer run this game: the Nintendo 64's, the
    /// PSP's or the 3DS's picture can no longer be updated, or the PSP could not start the
    /// game at all. From then the game stays paused: nothing resumes it, and
    /// the only way on is the quit the player is offered.
    private var coreHalted = false
    /// The session's ending (auto-save + shutdown) has been queued, by Quit or
    /// by a replacement (`endForReplacement`): it runs once.
    private var didEndSession = false

    /// This game's token in `SessionLiveness` (the unexpected-exit marker).
    private var livenessGeneration = 0

    /// The GPU stopped delivering frames (2026-09-27). Until then this was
    /// only in the log, and the player saw a frozen picture with the game and
    /// its sound still running under it. The game is paused at once, and the
    /// player is told what happened and offered the one way out that keeps
    /// their progress: the normal quit, which saves the game first. Saving
    /// runs the core to its next frame, the same GPU path a frame takes, so it
    /// completes whenever the game itself was still running, and it runs off
    /// the main thread, where it cannot freeze the app if it does not.
    @objc private func n64DisplayLost() {
        guard !coreHalted else { return }
        coreHalted = true
        Analytics.signalOnce("game_error", ["system": romSystem?.rawValue ?? "unknown",
                                            "reason": GameErrorReason.displayLost.rawValue])
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
        }
        metalView.stopRendering()
        // A controller can answer it too (`ControllerAlert`): the app's own
        // dialog with a controller in hand, the system alert otherwise.
        presentWhenOnScreen {
            ControllerAlert.present(
                title: NSLocalizedString("n64.displayLost.title", comment: ""),
                message: NSLocalizedString("n64.displayLost.message", comment: ""),
                actions: [
                    .init(title: NSLocalizedString("n64.displayLost.quit", comment: "")) { [weak self] in
                        self?.overlayDidTapQuit()
                    },
                ])
        }
    }

    /// The 3DS game has ended (CTRBridgeGameEndedNotification): it closed
    /// itself, or an in-game reboot could not start the console again. Until
    /// patch 0021 the core looped on it for good with its lock held, and the
    /// next pause froze the app (audit, 2026-10-20). Now nothing more runs and
    /// nothing is saved (the bridge refuses a state from then on, so the
    /// quit's auto-save keeps the last good one), and the one way on is out.
    @objc private func ctrGameEnded() {
        guard !coreHalted else { return }
        coreHalted = true
        session.coreHalted = true
        Analytics.signalOnce("game_error", ["system": romSystem?.rawValue ?? "unknown",
                                            "reason": GameErrorReason.gameEnded.rawValue])
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
        }
        metalView.stopRendering()
        presentWhenOnScreen {
            ControllerAlert.present(
                title: NSLocalizedString("n3ds.gameEnded.title", comment: ""),
                message: NSLocalizedString("n3ds.gameEnded.message", comment: ""),
                actions: [
                    .init(title: NSLocalizedString("psp.bootFailed.quit", comment: "")) { [weak self] in
                        self?.overlayDidTapQuit()
                    },
                ])
        }
    }

    /// A PSP game that was playing stopped for good (PSPBridgeGameHaltedNotification):
    /// the emulated console hit an error in the game's code it cannot go on from.
    /// It used to freeze the picture and the sound with no word (audit 2026-10-27).
    /// Same way out as a failed boot: paused, the core never called again, and the
    /// quit's auto-save writes nothing (the bridge refuses a state once the core has
    /// stopped), so the player's last good save stays as it was.
    @objc private func pspGameHalted() {
        guard !coreHalted else { return }
        coreHalted = true
        session.coreHalted = true
        Analytics.signalOnce("game_error", ["system": romSystem?.rawValue ?? "unknown",
                                            "reason": GameErrorReason.coreHalted.rawValue])
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
        }
        metalView.stopRendering()
        presentWhenOnScreen {
            ControllerAlert.present(
                title: NSLocalizedString("psp.gameHalted.title", comment: ""),
                message: NSLocalizedString("psp.gameHalted.message", comment: ""),
                actions: [
                    .init(title: NSLocalizedString("psp.bootFailed.quit", comment: "")) { [weak self] in
                        self?.overlayDidTapQuit()
                    },
                ])
        }
    }

    /// The PSP could not start the game (PSPBridgeBootFailedNotification). Its
    /// boot is asynchronous: the load answered yes, and the failure arrives in
    /// the first frames, where it used to leave a black picture with nothing
    /// saying why. The core is stopped for good (calling it again crashes it),
    /// so the game is paused and the one way on is out. The quit's auto-save
    /// writes nothing here: the bridge refuses a state once the core has
    /// stopped, so a good earlier save of this game is never replaced by an
    /// empty one.
    @objc private func pspBootFailed() {
        guard !coreHalted else { return }
        coreHalted = true
        session.coreHalted = true
        Analytics.signal("rom_load_fail", ["system": romSystem?.rawValue ?? "unknown",
                                           "reason": LoadFailureReason.bootFailed.rawValue])
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
        }
        metalView.stopRendering()
        presentWhenOnScreen {
            ControllerAlert.present(
                title: NSLocalizedString("psp.bootFailed.title", comment: ""),
                message: NSLocalizedString("psp.bootFailed.message", comment: ""),
                actions: [
                    .init(title: NSLocalizedString("psp.bootFailed.quit", comment: "")) { [weak self] in
                        self?.overlayDidTapQuit()
                    },
                ])
        }
    }

    @objc private func externalDisplayDidChange() { updateIdleTimer() }

    /// iOS auto-lock does NOT reset on controller input, and a player on a
    /// television never touches the screen at all. Without this the phone
    /// locks after its normal timeout, which fires appWillResignActive, which
    /// pauses the session: the game stops and the TV freezes mid-play.
    ///
    /// Deliberately conditional. Touch players reset the idle timer with every
    /// tap, so holding the screen awake for them would only change battery
    /// behaviour for no benefit.
    ///
    /// A hardware keyboard counts too (audit, 2026-07-27). It never sets
    /// `isConnected`; on a phone it hides the touch controls through
    /// `hidesTouchControls` and on an iPad it does not, but either way a
    /// keyboard player touches the screen no more than a pad player does, and
    /// would have hit exactly the same lock-out.
    private func updateIdleTimer() {
        let phoneIsNotTheInput = ControllerManager.shared.isConnected
            || ControllerManager.shared.isKeyboardAttached
            || ExternalDisplayManager.shared.isShowingGame
        UIApplication.shared.isIdleTimerDisabled = session.isROMLoaded && phoneIsNotTheInput
    }

    @objc private func appWillResignActive() {
        // Triggered by: app going to background, incoming call, Control Center, etc.
        // Pause immediately to stop rendering and audio.
        guard session.isRunning else { return }
        // persistPlayTime() banks the time since last resume itself (the session
        // is still running here; pause is just below), so pre-adding it would
        // double-count the interval on every deactivation.
        persistPlayTime()  // Save now in case app is force-quit before didEnterBackground
        session.pause()
        metalView.stopRendering()
    }

    @objc private func appDidEnterBackground() {
        guard session.isROMLoaded else { return }
        persistPlayTime()
        // Persist the latest snapshot + battery save and BLOCK here until it
        // lands, so progress is durable before the app can be killed. A user
        // force-kill (swipe-away) terminates the process immediately and does
        // NOT honor a background task, so an async save can be lost mid-write —
        // the regression that cost a tester's NDS session. Two things keep the
        // block safe:
        //   1. The auto-save is written UNCOORDINATED + atomic (coordinated:
        //      false, like flushBatterySave), so it can't stall on the iCloud
        //      daemon — the common case finishes in well under 100 ms.
        //   2. It still runs on the serial saveIOQueue, so it never collides
        //      with an in-flight manual save touching the emulator bridge.
        // The wait is capped so a rare in-flight COORDINATED save hanging on a
        // wedged iCloud daemon can't trip the ~5 s background watchdog; the
        // background task lets the save finish if the cap is hit and the app is
        // not force-killed. Emulation is already paused (appWillResignActive).
        let session = self.session
        let app = UIApplication.shared
        var bgTask = UIBackgroundTaskIdentifier.invalid
        bgTask = app.beginBackgroundTask(withName: "retropal.autosave") {
            if bgTask != .invalid { app.endBackgroundTask(bgTask); bgTask = .invalid }
        }
        let done = DispatchSemaphore(value: 0)
        saveIOQueue.async {
            _ = session.autoSave(coordinated: false)
            session.flushBatterySave()
            done.signal()
            // The auto-save is on disk, so its screenshot is the newest thing
            // the widget could show — and this is the last moment we are alive
            // to publish it. Killing the app straight from a game never
            // reaches coverDidDismiss, which is why a widget showing a
            // save-state preview used to stay stale until the next launch.
            // Safe here specifically because the blocking save is already done.
            WidgetSnapshotWriter.refresh(force: true)
            // End the task on the main thread so begin/end and the expiration
            // handler all mutate bgTask on the same thread (no race).
            DispatchQueue.main.async {
                if bgTask != .invalid { app.endBackgroundTask(bgTask); bgTask = .invalid }
            }
        }
        // Block until the (fast, uncoordinated) save lands, capped at 3 s.
        _ = done.wait(timeout: .now() + 3.0)
    }

    @objc private func appDidBecomeActive() {
        // Resume whenever the game screen is the live foreground content. Decided
        // purely from current state (see resumeGameplayIfForeground) rather than a
        // "was running before backgrounding" flag, so it also recovers the case
        // where a share/activity sheet had already paused the game before the app
        // was backgrounded mid-share, then dismissed off-screen on the way back.
        resumeGameplayIfForeground()
    }

    /// Resume gameplay only when the emulator screen is the live foreground
    /// content: app active, not sitting in the pause menu, and a ROM loaded but
    /// currently paused. Idempotent and safe to call from any path — it no-ops
    /// unless the game *should* be running, so it can never fight the pause menu or
    /// a modal that is intentionally holding the game paused.
    ///
    /// `viaDismiss` distinguishes the two callers:
    ///   - `false` (becoming active): a share card or activity/alert may be covering
    ///     the game, so the full guard set applies — `presentedViewController == nil`
    ///     and `shareModel?.card == nil` keep the game paused behind whatever is up
    ///     (e.g. foregrounding after sharing to another app).
    ///   - `true` (a share card's own `onDismiss`): the card is *by definition* going
    ///     away, so those two conditions must NOT gate the resume. On an interactive
    ///     swipe-dismiss the sheet's view controller is still detaching when
    ///     `onDismiss` fires, so `presentedViewController` is transiently non-nil and
    ///     would wrongly block the resume (verified on device); the programmatic
    ///     Close/Save paths finish dismissing first, which is why only the swipe was
    ///     stuck. The pause-menu (option 2) case stays correctly paused via
    ///     `overlay.isHidden`.
    private func resumeGameplayIfForeground(viaDismiss: Bool = false) {
        guard !coreHalted, !isBooting, unloadedResumeSlot == nil,
              UIApplication.shared.applicationState == .active,
              viaDismiss || presentedViewController == nil,
              viaDismiss || shareModel?.card == nil,
              overlay.isHidden,
              session.isROMLoaded,
              !session.isRunning else { return }
        session.resume()
        metalView.startRendering()
        lastResumeTime = Date()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // A layout pass can be triggered by anything in the tree, not only by something that
        // moves the game: a label invalidating its intrinsic size is enough. Re-laying the game
        // then is pure cost on the thread the emulator runs on, and with a preset active it is a
        // full scene re-resolve plus fifty constraints torn down and rebuilt. So this entry
        // point does the work only when its inputs actually changed; every DELIBERATE caller
        // (skin change, controller connect, game start) still forces a full pass.
        // The iPhone Duo first: the window may have just moved to the other
        // screen (`duoContextDidChange` relays out on its own when it did).
        duoReader.attach(to: view)
        layoutGameView(force: false)
    }

    /// The iPhone Duo's screen, pose or fold changed: lay the game out again,
    /// put the pause menu on its half, and re-read the status bar decision,
    /// which depends on the screen. Never called off a Duo.
    private func duoContextDidChange() {
        deviceReservesTopBand = nil
        applyDuoOverlayFrame()
        layoutGameView(force: true)
        updateSystemChrome(isPortrait: expectedPortrait())
    }

    /// The pause menu on the whole view, or on one half of a folded Duo: the
    /// half below the fold in laptop pose (where the hands are), the trailing
    /// half in book pose. The menu lays itself out from its own bounds, so a
    /// half-window menu is simply its phone layout.
    private func applyDuoOverlayFrame() {
        NSLayoutConstraint.deactivate(overlayConstraints)
        let size = view.bounds.size
        var frame: CGRect?
        if let duo = duoContext {
            switch duo.pose {
            case .laptop: frame = duo.laptopMenuFrame(in: size)
            case .book: frame = duo.bookMenuFrame(in: size)
            case .closed, .flat: frame = nil
            }
        }
        if let frame, frame.width > 0, frame.height > 0 {
            overlayConstraints = [
                overlay.topAnchor.constraint(equalTo: view.topAnchor, constant: frame.minY),
                overlay.heightAnchor.constraint(equalToConstant: frame.height),
                overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: frame.minX),
                overlay.widthAnchor.constraint(equalToConstant: frame.width),
            ]
        } else {
            overlayConstraints = [
                overlay.topAnchor.constraint(equalTo: view.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ]
        }
        NSLayoutConstraint.activate(overlayConstraints)
    }

    /// Everything `layoutGameView` reads to decide the geometry. Same values in, same frames out,
    /// which is what makes skipping safe. Settings that are read inside it (joystick, clip
    /// visibility, opacity, the active preset) are deliberately absent: none of them can change
    /// while the game is on screen except through a path that calls `layoutGameView` itself.
    private struct GameLayoutKey: Equatable {
        let size: CGSize
        let insets: UIEdgeInsets
        let controllerConnected: Bool
        let gameAspect: CGFloat
        let hasTouchScreen: Bool
        /// The iPhone Duo's screen, pose and fold: a fold changes the layout
        /// without changing the window's size. nil everywhere else.
        let duo: DuoContext?
    }
    private var lastGameLayoutKey: GameLayoutKey?

    /// Whether the system chrome (status bar + home indicator) is currently hidden —
    /// i.e. whether the game is in immersive full-screen mode. Read by the system for
    /// both prefersStatusBarHidden and prefersHomeIndicatorAutoHidden.
    private var chromeHidden = true
    /// Cached once: whether this device reserves a top safe-area band (notch /
    /// Dynamic Island / Face ID). Detected via the home-indicator BOTTOM inset,
    /// which is present in both orientations on Face ID devices and absent on
    /// Touch ID devices (SE) — a stable, orientation-independent test, unlike the
    /// top inset which is zero in landscape.
    private var deviceReservesTopBand: Bool?

    /// Show the system chrome (status bar + home indicator, and with them OTHER
    /// apps' persistent Dynamic Island Live Activities) only in portrait on devices
    /// that reserve a top band: there the status bar fills space the game already
    /// leaves empty (the portrait screen is laid out at safeInsets.top) and the home
    /// indicator sits in the already-reserved bottom inset, so nothing moves. Hidden
    /// (immersive) in landscape and on the SE (where showing the bar would add ~20pt
    /// of top safe area and push the screen down).
    ///
    /// Showing the home indicator (i.e. NOT immersive) is what keeps the Dynamic
    /// Island Live Activities on screen: in immersive mode iOS shows them briefly
    /// then auto-hides them, so an un-hidden status bar alone was not enough.
    ///
    /// Driven ONCE per orientation change (viewWillTransition), synchronized with the
    /// rotation — never from viewDidLayoutSubviews. Toggling the chrome changes the
    /// safe area, which re-runs the layout; doing it from the layout pass fired
    /// repeated updates per rotation that fed back into the layout, and with a
    /// Dynamic Island Live Activity active that storm scrambled the UI for seconds
    /// before settling. One synchronized update avoids the loop.
    private func updateSystemChrome(isPortrait: Bool) {
        if deviceReservesTopBand == nil, let window = view.window {
            deviceReservesTopBand = window.safeAreaInsets.bottom > 0
        }
        let hidden = !(isPortrait && (deviceReservesTopBand ?? false))
        // The iPhone Duo hides the status bar in game on both screens (his ask,
        // 2026-12-02: no Wi-Fi or network icons in game; iOS hides the bar
        // whole or not at all). The home indicator keeps the rule above.
        let barHidden = hidden || duoContext != nil
        guard hidden != chromeHidden || barHidden != statusBarHiddenInGame else { return }
        chromeHidden = hidden
        statusBarHiddenInGame = barHidden
        setNeedsStatusBarAppearanceUpdate()
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
    /// The status bar's own decision: `chromeHidden`, and always on the iPhone Duo.
    private var statusBarHiddenInGame = true

    /// The orientation the game will settle into: the locked mode, or the live
    /// device orientation in auto.
    private func expectedPortrait() -> Bool {
        // The Duo's inner screen ignores the app's orientations, so a locked
        // game is not rotated there: the window's real shape decides.
        if duoContext?.screen == .inner { return view.bounds.height >= view.bounds.width }
        switch currentOrientationMode {
        case .portrait: return true
        case .landscape: return false
        case .auto: return view.bounds.height >= view.bounds.width
        }
    }

    override func viewWillTransition(to size: CGSize,
                                     with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        // Update the bar once, animated alongside the rotation (see above).
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.updateSystemChrome(isPortrait: size.height >= size.width)
            // Re-fit the Skin picker sheet so it never keeps the previous orientation's detent.
            self?.updateSkinSheetDetents(for: size)
        }, completion: { [weak self] _ in
            // The 3DS's tilt follows the screen (CTRMotion).
            self?.session.interfaceOrientationDidChange()
        })
    }

    override var prefersStatusBarHidden: Bool { statusBarHiddenInGame }
    // White status bar text/icons: the band behind it (above the game screen) is the
    // black view background.
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    // In lockstep with the status bar: shown in portrait-with-chrome (non-immersive,
    // which keeps the Dynamic Island Live Activities persistent), auto-hidden in the
    // immersive landscape / SE case.
    override var prefersHomeIndicatorAutoHidden: Bool { chromeHidden }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        switch currentOrientationMode {
        case .auto: return AppOrientationLock.unlocked
        case .landscape: return .landscape
        case .portrait: return .portrait
        }
    }

    /// Full-screen emulator: claim the screen-edge touch zones the system would
    /// otherwise reserve. With the status bar hidden, iOS keeps a thin band at the
    /// top edge for its status-bar / Notification-Center reveal gesture, swallowing
    /// touches that begin there. In landscape the NDS bottom screen is rendered
    /// flush against that top edge (y = 0), so its top row of touch targets (e.g.
    /// the HG/SS bag category icons) became untappable. Deferring the system
    /// gestures routes those edge touches to the game instead. The system UI still
    /// reveals on a second, deliberate swipe.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    // MARK: - Overlay

    private func showOverlay() {
        // Idempotent per pause. The Menu button's touch handler can fire onMenuTap
        // more than once per tap; without this guard each call re-banked the play
        // interval since the last resume, over-counting play time (worse the more
        // you opened the menu, e.g. to change speed).
        // Not while the game boots: there is nothing to pause yet, and closing
        // the menu would start a game half loaded (a controller's menu button
        // reaches here even under the loading cover).
        guard overlay.isHidden, !isBooting else { return }
        session.pause()
        metalView.stopRendering()
        // ⚠ FLUSH THE BATTERY SAVE HERE, and the PlayStation is why.
        //
        // On every other console the core owns the save file and writes it as
        // the game saves: mGBA holds its VFile open, melonDS rewrites it. The
        // PlayStation's memory card is a 128 KB block of RAM that ONLY our own
        // flush ever writes, so between two flushes the card on disk is however
        // old the last one left it. Until now the only flushes were on
        // backgrounding and on quit, which is enough for the two ways a session
        // normally ends and nothing else.
        //
        // Opening the pause menu is the cheapest honest moment to add: the
        // emulation is already stopped, the write is 128 KB, and it is the
        // action a player takes right after saving in-game more often than any
        // other. It is a no-op in effect on the three cores that were already
        // writing their own file, and it costs a few milliseconds on a screen
        // that is not animating.
        //
        // On the IO queue, like every other save this class does, so a slow
        // filesystem never stalls the menu opening.
        let flushing = session
        saveIOQueue.async { flushing.flushBatterySave() }
        overlay.setCurrentSpeed(currentSpeed)
        // Read after stopRendering above: the reading survives the stop, and
        // it describes the play the player just left.
        overlay.setPerformance(metalView.performanceReading)
        overlay.setSoundEnabled(!session.isAudioMuted)
        overlay.setButtonLockEnabled(controls.buttonLockEnabled)
        overlay.setOrientationMode(currentOrientationMode)
        overlay.setShowsOrientationRow(duoContext?.screen != .inner)
        // The rewind button's long-press depths, read HERE rather than held:
        // both bounds move while the game is played, so a menu built once at
        // launch would offer thirty seconds to a player who has played four.
        overlay.setRewindDepths(rewindDepths())
        overlay.refreshProState()
        // Discs: read from the core rather than remembered, because a state
        // loaded from a slot can have been saved with a different disc in the
        // drive. Cheap enough to do on the main thread (a count and a few
        // labels), unlike the slots below, which touch disk.
        overlay.updateDiscs(session.discs.map { disc in
            // A label the player wrote in their .m3u is shown exactly as they
            // wrote it. The core's fallback is a bare number, and turning that
            // into "Disc 2" is the caller's job by the bridge's own contract.
            let text = disc.labelIsFallback
                ? String(format: NSLocalizedString("overlay.disc.numbered", comment: ""), disc.label)
                : disc.label
            return (index: Int(disc.index), label: text)
        }, current: session.currentDiscIndex)
        overlay.isHidden = false
        ControllerNavigator.shared.gameOwnsInput = false
        updateControlsVisibility()

        // Load slot info off main thread to avoid hang
        if let manager = session.saveStateManager {
            DispatchQueue.global(qos: .userInitiated).async {
                let slots = manager.allManualSlotsWithLockState()
                DispatchQueue.main.async { [weak self] in
                    self?.overlay.updateSlots(slots)
                }
            }
        }

        // Bank the active play time since the last resume, then advance the
        // reference so the live "since resume" term reads ~0 while paused (the
        // cards / prompt thresholds that add it below can't then double-count it).
        accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
        lastResumeTime = Date()

        // Check contextual Pro triggers. The return value used to gate the
        // review card so the two sheets could not collide; the card is gone
        // since 1.2.5 and the review ask now fires on the quit path, well
        // after this overlay, so there is nothing left to coordinate.
        _ = checkProTriggers()
    }

    private func hideOverlay() {
        overlay.isHidden = true
        ControllerNavigator.shared.gameOwnsInput = true
        updateControlsVisibility()
        // A halted core keeps the game paused (`n64DisplayLost`, `pspBootFailed`).
        guard !coreHalted else { return }
        session.resume()
        metalView.startRendering()
        lastResumeTime = Date()
    }

    // MARK: - OverlayMenuDelegate

    /// The lid row: "Close the lid" closes it, "Open the lid" opens it. Either
    /// way the game resumes, since it must be running to notice.
    func overlayDidTapLid() {
        setLid(closed: !ndsLidClosed)
        hideOverlay()
        // Pressed with a controller's A: that A must not reach the game.
        releaseHeldKeys()
    }

    func overlayDidTapResume() {
        hideOverlay()
        // Resume pressed with a controller's A: that A is still held, and must
        // not reach the game as a press (its release re-syncs the mask).
        releaseHeldKeys()
    }

    // MARK: - Fast forward on the shell

    /// One tap on the shell's button: to the fast speed, or back to normal.
    private func toggleFastForward() {
        guard presentedViewController == nil, shareModel?.card == nil, overlay.isHidden,
              ffHoldPriorSpeed == nil, !isBooting else { return }
        let isPro = UserDefaults.standard.bool(forKey: "isPro")
        let target = FastForwardSpeeds.toggled(from: currentSpeed, isPro: isPro)
        let wasMuted = session.isAudioMuted
        overlayDidSelectSpeed(target)
        overlay.setCurrentSpeed(target)
        // A toggle is pressed many times a session: the sound its fast speed
        // muted (above 2x, `overlayDidSelectSpeed`) comes back with the
        // normal speed, as the controller hold gives it back on release. A
        // mute the player chose is left alone.
        if !wasMuted && session.isAudioMuted { ffToggleDidMute = true }
        if target <= 2.0 && ffToggleDidMute {
            ffToggleDidMute = false
            if session.isAudioMuted {
                setAudioMuted(false)
                overlay.setSoundEnabled(true)
            }
        }
        // The existing speed signal, its `method` telling the shell button
        // apart (a value, not a new signal: the signal set stays as it is).
        Analytics.signalOnce("speed_changed", ["speed": String(target), "method": "shell"])
        // The first three taps also say the speeds can be chosen (by holding).
        let shown = UserDefaults.standard.integer(forKey: FastForwardSpeeds.hintCountKey)
        let label = FastForwardSpeeds.label(target)
        if shown < FastForwardSpeeds.hintTaps {
            UserDefaults.standard.set(shown + 1, forKey: FastForwardSpeeds.hintCountKey)
            showSpeedBadge(String(format: NSLocalizedString("ff.toast.hint", comment: ""), label), for: 2.6)
        } else {
            showSpeedBadge(label, for: 1.1)
        }
    }

    /// Lights the shell's button while the speed is the pair's fast one.
    private func refreshFastForwardLight() {
        let pair = FastForwardSpeeds.pair(isPro: UserDefaults.standard.bool(forKey: "isPro"))
        controls.setFastForwardActive(currentSpeed == pair.fast)
    }

    /// The speed just set, for a moment, at the top of the game: a jump from
    /// 1x to 1.5x is easy to miss, and a button that seems to do nothing gets
    /// pressed again (which turns it back off).
    private func showSpeedBadge(_ text: String, for seconds: TimeInterval) {
        speedBadge.text = text
        speedBadge.sizeToFit()
        let w = speedBadge.bounds.width + 28, h = max(32, speedBadge.bounds.height + 14)
        let maxW = view.bounds.width - 32
        speedBadge.frame = CGRect(x: (view.bounds.width - min(w, maxW)) / 2,
                                  y: view.safeAreaInsets.top + 12, width: min(w, maxW), height: h)
        speedBadge.layer.cornerRadius = h / 2
        view.bringSubviewToFront(speedBadge)
        speedBadgeHide?.cancel()
        UIView.animate(withDuration: 0.15) { self.speedBadge.alpha = 1 }
        let hide = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3) { self?.speedBadge.alpha = 0 }
        }
        speedBadgeHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: hide)
    }

    /// Holding the shell's button: the two speeds, chosen in a sheet over the
    /// paused game, resumed when it closes (the cards' contract).
    private func presentFastForwardPicker() {
        guard presentedViewController == nil, shareModel?.card == nil, overlay.isHidden,
              ffHoldPriorSpeed == nil, !isBooting else { return }
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
            metalView.stopRendering()
        }
        let isPro = UserDefaults.standard.bool(forKey: "isPro")
        let picker = FastForwardPickerView(
            isPro: isPro,
            onChange: { [weak self] _, _ in self?.refreshFastForwardLight() },
            onLockedTap: { [weak self] in
                guard let self, let host = self.presentedViewController else { return }
                let vc = ProUpgradeHostingController(context: .speedTapped)
                host.present(vc, animated: true)
                PromptTracker.shared.recordPromptShown()
            },
            onClose: { [weak self] in self?.dismiss(animated: true) },
            onContentHeight: { [weak self] height in self?.fitFastForwardPicker(to: height) })
        let host = FastForwardPickerHost(rootView: picker)
        host.onDisappear = { [weak self] in self?.resumeGameplayIfForeground(viaDismiss: true) }
        host.modalPresentationStyle = .pageSheet
        host.view.backgroundColor = UIColor(red: 0.06, green: 0.04, blue: 0.08, alpha: 1)
        if let sheet = host.sheetPresentationController {
            // Opens at the height of its content (measured by the view, see
            // `fitFastForwardPicker`), so its buttons show whole; the medium
            // detent only until that first measure lands.
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        fastForwardPickerHost = host
        present(host, animated: true)
    }

    private weak var fastForwardPickerHost: FastForwardPickerHost?

    /// The fast-forward sheet at its content's height (capped by the screen;
    /// beyond that it scrolls), plus the large detent to pull it up.
    private func fitFastForwardPicker(to height: CGFloat) {
        guard height > 0, let sheet = fastForwardPickerHost?.sheetPresentationController else { return }
        let fitted = UISheetPresentationController.Detent.Identifier("ffPickerContent")
        sheet.animateChanges {
            sheet.detents = [.custom(identifier: fitted) { context in
                min(height, context.maximumDetentValue)
            }, .large()]
            sheet.selectedDetentIdentifier = fitted
        }
    }

    func overlayDidSelectSpeed(_ multiplier: Double) {
        // Auto-mute when crossing INTO fast-forward (>2x) so a 3x/4x jump doesn't
        // blast sped-up audio. Reversible: the user can re-enable sound at any
        // speed. Persisted like a manual mute so it stays consistent with the
        // per-game saved speed: returning to a game still at 3x/4x stays muted
        // instead of suddenly playing sound.
        let enteringFastForward = multiplier > 2.0 && currentSpeed <= 2.0
        // For the first-session Pro card: the player reached for speed.
        if multiplier != 1.0 { PromptTracker.shared.recordUsedSpeed() }
        currentSpeed = multiplier
        metalView.speedMultiplier = multiplier
        refreshFastForwardLight()
        if enteringFastForward && !session.isAudioMuted {
            setAudioMuted(true)
            overlay.setSoundEnabled(false)
        }
    }

    func overlayDidSaveState(slot: Int) {
        // Check if slot already has data — confirm overwrite
        if let manager = session.saveStateManager {
            let info = manager.slotInfo(slot: slot)
            if info.exists {
                // A controller can answer it too (`ControllerAlert`): the app's
                // own dialog with a controller in hand, the system alert otherwise.
                ControllerAlert.present(
                    title: String(format: NSLocalizedString("overlay.overwrite.title", comment: ""), "\(slot)"),
                    message: NSLocalizedString("overlay.overwrite.message", comment: ""),
                    actions: [
                        .init(title: NSLocalizedString("common.cancel", comment: ""), style: .cancel),
                        .init(title: NSLocalizedString("overlay.overwrite", comment: ""), style: .destructive) { [weak self] in
                            self?.performSave(slot: slot)
                        },
                    ])
                return
            }
        }
        performSave(slot: slot)
    }

    private func performSave(slot: Int) {
        let isPro = UserDefaults.standard.bool(forKey: "isPro")
        // Gate Pro slots. Only use .saveSlotFull when the free slots are
        // actually full — otherwise the sheet's copy would lie.
        if slot > SaveStateManager.freeSlotCount && !isPro {
            let ctx: ProPromptContext
            if let manager = session.saveStateManager {
                let freeSlots = manager.allManualSlotsWithLockState().prefix(SaveStateManager.freeSlotCount)
                let allFreeFull = freeSlots.count == SaveStateManager.freeSlotCount
                    && freeSlots.allSatisfy { $0.info.exists }
                ctx = allFreeFull ? .saveSlotFull : .saveSlotTapped
            } else {
                ctx = .saveSlotTapped
            }
            overlayDidTapLockedFeature(context: ctx)
            return
        }
        // Past the gate: a Pro slot (3-5) here means a Pro user using the feature.
        if slot > SaveStateManager.freeSlotCount {
            Analytics.signal("pro_feature_used", ["feature": "save_slot_extra"])
        }
        // Write off the main thread: the coordinated write can stall on the
        // iCloud/file-coordination daemon, which used to freeze the UI. The
        // emulator is paused (the pause menu is open), so reading its state on
        // the IO queue is race-free, and the serial queue keeps it ordered.
        let session = self.session
        saveIOQueue.async { [weak self] in
            SessionLiveness.shared.begin(.savingState)
            let success = session.saveState(slot: slot)
            SessionLiveness.shared.end(.savingState)
            // A failed write used to end here in silence: the menu stayed as
            // it was, the slot kept its old picture and date, and a player
            // overwriting a slot saw a button that did nothing (a Taiwanese
            // review of 2026-10-09, on the DS, whose core asks 32 MB for every
            // state). The slot's previous state is intact (the write is
            // atomic), and the message says so.
            guard success else {
                DispatchQueue.main.async {
                    ControllerAlert.present(
                        title: String(format: NSLocalizedString("overlay.save.failed.title", comment: ""), "\(slot)"),
                        message: NSLocalizedString("overlay.save.failed.message", comment: ""),
                        actions: [.init(title: NSLocalizedString("common.ok", comment: ""))])
                }
                return
            }
            guard let manager = session.saveStateManager else { return }
            let slots = manager.allManualSlotsWithLockState()
            DispatchQueue.main.async {
                guard let self = self else { return }
                // Core-loop engagement: deliberate manual saves only (the
                // auto-save is machine behavior and would just mirror quits).
                Analytics.signalOnce("save_state", ["action": "save"])
                // For the first-session Pro card: the player saved a state.
                PromptTracker.shared.recordUsedSaveState()
                self.overlay.updateSlots(slots)

                // Trigger 2: Save slot full — all free slots used
                if !isPro {
                    let freeSlots = slots.prefix(SaveStateManager.freeSlotCount)
                    let allFull = freeSlots.allSatisfy { $0.info.exists }
                    if allFull && PromptTracker.shared.shouldShowSaveSlotFull() {
                        self.showProSheet(context: .saveSlotFull)
                    }
                }
            }
        }
    }

    func overlayDidLoadState(slot: Int) {
        // A controller can answer it too (`ControllerAlert`): the app's own
        // dialog with a controller in hand, the system alert otherwise.
        ControllerAlert.present(
            title: String(format: NSLocalizedString("overlay.load.confirm.title", comment: ""), "\(slot)"),
            message: NSLocalizedString("overlay.load.confirm.message", comment: ""),
            actions: [
                .init(title: NSLocalizedString("common.cancel", comment: ""), style: .cancel),
                .init(title: NSLocalizedString("overlay.load", comment: ""), style: .destructive) { [weak self] in
                    self?.performLoad(slot: slot)
                },
            ])
    }

    private func performLoad(slot: Int) {
        // Loading a Pro slot (3-5) is using the extra-slots feature (only a Pro
        // user could have saved there).
        if slot > SaveStateManager.freeSlotCount {
            Analytics.signal("pro_feature_used", ["feature": "save_slot_extra"])
        }
        // Read off the main thread (same coordinated-IO stall risk as saving).
        // The emulator is paused (pause menu open), so applying the loaded state
        // on the IO queue is race-free; resume on the main thread once it lands.
        let session = self.session
        saveIOQueue.async { [weak self] in
            SessionLiveness.shared.begin(.loadingState)
            let success = session.loadState(slot: slot)
            SessionLiveness.shared.end(.loadingState)
            DispatchQueue.main.async {
                if success {
                    Analytics.signalOnce("save_state", ["action": "load"])
                    self?.hideOverlay()
                } else {
                    // It used to say nothing: the menu stayed and the button seemed
                    // dead (audit 2026-10-27). Most refusals come before anything is
                    // applied (missing file, size, header), but a core failing inside
                    // its own unserialize may leave a partial state, so the message
                    // promises the in-game save (backed up before every load), not
                    // the game's position. The report is already sent
                    // (`save_failure` kind=state_load, from the session).
                    ControllerAlert.present(
                        title: String(format: NSLocalizedString("overlay.load.failed.title", comment: ""), "\(slot)"),
                        message: NSLocalizedString("overlay.load.failed.message", comment: ""),
                        actions: [.init(title: NSLocalizedString("common.ok", comment: ""))])
                }
            }
        }
    }


    /// Swap the disc in the drive, then get out of the way: the game is sitting
    /// on a "please insert disc N" screen and the player's next action is to
    /// look at it, not at this menu.
    ///
    /// A refusal is surfaced rather than swallowed. If the core will not take
    /// the disc, staying silent would leave the player back in a game still
    /// asking for something it never received, with nothing to explain it.
    func overlayDidSelectDisc(index: Int) {
        guard session.changeToDisc(at: index) else {
            Analytics.signalOnce("game_error", ["system": romSystem?.rawValue ?? "unknown",
                                                "reason": GameErrorReason.discChangeRefused.rawValue])
            ControllerAlert.present(
                title: NSLocalizedString("overlay.disc.failed.title", comment: ""),
                message: NSLocalizedString("overlay.disc.failed.message", comment: ""),
                actions: [.init(title: NSLocalizedString("common.ok", comment: ""))])
            return
        }
        hideOverlay()
    }

    /// The tap: rewind as far as the button's title says (`RewindDepths.tapCap`:
    /// five seconds free, ten Pro); the long press reaches the tier's ceiling.
    func overlayDidTapRewind() {
        performRewind(seconds: RewindDepths.tapSeconds(isPro: UserDefaults.standard.bool(forKey: "isPro"),
                                                       playedSeconds: rewindPlayedSeconds))
    }

    /// The long press: rewind by the depth the player picked from the row under
    /// the button.
    func overlayDidSelectRewind(seconds: Int) {
        performRewind(seconds: RewindDepths.chosenSeconds(seconds,
                                                          maxSeconds: rewindMaxSeconds,
                                                          playedSeconds: rewindPlayedSeconds))
    }

    /// How deep this tier can go (`RewindDepths.ceiling`).
    private var rewindMaxSeconds: Int {
        RewindDepths.ceiling(isPro: UserDefaults.standard.bool(forKey: "isPro"))
    }

    /// How long this sitting has actually run. While the overlay is up,
    /// `showOverlay` has already banked the live interval and reset the mark, so
    /// the first term reads about zero and the second carries the total.
    private var rewindPlayedSeconds: Int {
        Int(Date().timeIntervalSince(lastResumeTime) + accumulatedPlaySeconds)
    }

    /// The depths the long-press row offers. The rule and its reasoning live in
    /// `RewindDepths`, where they can be tested; this only supplies the two
    /// readings that are the view controller's to know.
    private func rewindDepths() -> [Int] {
        RewindDepths.available(maxSeconds: rewindMaxSeconds,
                               playedSeconds: rewindPlayedSeconds)
    }

    private func performRewind(seconds: Int) {
        let isPro = UserDefaults.standard.bool(forKey: "isPro")
        let frames = max(1, seconds) * 60
        let success = session.rewind(frames: frames)
        hideOverlay()
        // For the first-session Pro card: the player rewound.
        if success { PromptTracker.shared.recordUsedRewind() }
        // The 3DS only (his call, 2026-10-21; the other consoles keep their
        // way): its rewind takes a snapshot every five seconds, none in the
        // first moments after a start or a state load, and gives them all back
        // when iOS runs short of memory. A tap then went back nowhere, the
        // menu closed, and nothing said why. Said now; the game waits under it.
        if !success, presetSystem == .n3ds {
            showRewindUnavailable()
        }
        if isPro && success {
            Analytics.signal("pro_feature_used", ["feature": "rewind_30s"])
        }

        // Trigger 4: Rewind limit — if a free user rewound their whole five
        // seconds, hint at thirty. Only after several max-rewinds (tracked in
        // PromptTracker), never on the first tap.
        //
        // `seconds` is what was asked for and the tap already clamps it to the
        // tier, so a free player asking for their maximum arrives here as 5 —
        // the same reading the old `actualSeconds` gave. The long press cannot
        // reach this branch with a smaller number, because a free tier has only
        // one depth and therefore no menu.
        if !isPro && seconds >= 5 && success {
            PromptTracker.shared.recordMaxRewind()
            if PromptTracker.shared.shouldShowRewindLimit() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    self?.showProSheet(context: .rewindLimit)
                }
            }
        }
    }

    /// A halted core's message (`n64DisplayLost`, `ctrGameEnded`,
    /// `pspGameHalted`, `pspBootFailed`). Its notification is posted to the
    /// main queue from the boot, which for the twelve non-3DS consoles runs
    /// inside `viewDidLoad`: it can land while the screen is still being
    /// presented, where UIKit drops the alert, and the game stayed black and
    /// paused with nothing said (audit, 2026-10-30; the resume question's
    /// fix of 10-29 did not cover these). Waits for `viewDidAppear` like the
    /// question, and replaces a question still waiting there: with the core
    /// stopped, none of its answers but quitting could do anything.
    private func presentWhenOnScreen(_ present: @escaping () -> Void) {
        if hasAppeared {
            present()
        } else {
            askWhenOnScreen = present
        }
    }

    /// The 3DS's rewind found nothing to go back to (`performRewind`). Paused
    /// while it shows, as the camera's message is, and resumed by the same rule.
    private func showRewindUnavailable() {
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
            metalView.stopRendering()
        }
        let shown = ControllerAlert.present(
            title: NSLocalizedString("n3ds.rewindUnavailable.title", comment: ""),
            message: NSLocalizedString("n3ds.rewindUnavailable.message", comment: ""),
            actions: [.init(title: NSLocalizedString("common.ok", comment: "")) { [weak self] in
                self?.resumeGameplayIfForeground(viaDismiss: true)
            }])
        if !shown { resumeGameplayIfForeground() }
    }

    func overlayDidTapLockedFeature(context: ProPromptContext) {
        showProSheet(context: context)
    }

    /// `showcase`: the controls sheet's, this game's own (never the library's,
    /// which may be another console).
    private func showProSheet(context: ProPromptContext, showcase: ControlsShowcase.Content? = nil) {
        let vc = ProUpgradeHostingController(context: context, showcase: showcase,
                                             showcaseFromLibrary: false) { [weak self] in
            guard let self else { return }
            self.overlay.refreshProState()
            // Pro bought from inside the pause menu: the depth row was built for
            // the free tier a moment ago and would otherwise stay that way until
            // the next pause.
            self.overlay.setRewindDepths(self.rewindDepths())
            if let manager = self.session.saveStateManager {
                DispatchQueue.global(qos: .userInitiated).async {
                    let slots = manager.allManualSlotsWithLockState()
                    DispatchQueue.main.async {
                        self.overlay.updateSlots(slots)
                    }
                }
            }
        }
        present(vc, animated: true)
        if context != .tappedLockedFeature {
            PromptTracker.shared.recordPromptShown()
        }
    }

    /// Check contextual triggers when overlay opens (after gameplay pause).
    /// Returns true if a Pro sheet will be presented (even if async).
    @discardableResult
    private func checkProTriggers() -> Bool {
        let isPro = UserDefaults.standard.bool(forKey: "isPro")
        guard !isPro else { return false }

        let playSeconds = Date().timeIntervalSince(lastResumeTime) + accumulatedPlaySeconds
        let tracker = PromptTracker.shared

        // Trigger 1: Speed moment (30+ min at free speed)
        if tracker.shouldShowSpeedMoment(sessionPlaySeconds: playSeconds) {
            tracker.markSpeedMomentShown()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showProSheet(context: .speedMoment(minutesAtFreeSpeed: Int(playSeconds / 60)))
            }
            return true
        }

        // Trigger 3: Session milestone (1+ hour total)
        if tracker.shouldShowSessionMilestone() {
            tracker.markSessionMilestoneShown()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                let totalMin = Int(tracker.totalPlaySeconds / 60)
                self?.showProSheet(context: .sessionMilestone(totalMinutes: totalMin))
            }
            return true
        }

        // Trigger 5: Cheat codes (4+ hours on the same game)
        let gameName = romName
        if tracker.shouldShowCheatCodes(romName: gameName) {
            tracker.markCheatCodesShown(romName: gameName)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showProSheet(context: .cheatCodes(gameName: gameName))
            }
            return true
        }

        return false
    }

    func overlayDidTapShareScreenshot() {
        // Opened deliberately from the in-game menu: stay up until the user closes it
        // (no auto-dismiss). Only the system-screenshot detection path times out.
        presentScreenshotCard(autoDismiss: false)
    }

    func overlayDidTapShareClip() {
        presentClipCard()
    }

    /// Display name + current per-game play time for the share cards (screenshot
    /// + clip), so both show the same title and time. Name is the user's rename
    /// if set, else the cleaned ROM filename ("POKEMON FIRE (USA, Europe)" ->
    /// What this game is called on disk: the key its save states, play time,
    /// per-game settings, skin, palette, filter, cheats and previews are all
    /// filed under.
    ///
    /// Read from `BatterySaveImporter`, which the app already calls the single
    /// source of truth for this, instead of being recomputed. It was recomputed
    /// eighteen times in this file as "the ROM filename without its extension",
    /// and that answer was right until a console arrived whose game is a FOLDER:
    /// a disc's save states are filed under the folder, while every one of those
    /// eighteen said the boot file. They disagreed, and the first visible symptom
    /// was a PlayStation game with a save state showing no preview in the
    /// library, because the library looked under a name nothing had written.
    private var romName: String {
        BatterySaveImporter.romBasename(forROMURL: romURL)
    }

    /// "Pokemon Fire"). Play time = stored per-game total plus the live session.
    private func currentShareInfo() -> (name: String, playTime: TimeInterval) {
        let playTime = PromptTracker.shared.gamePlayTime(romName: romName)
            + Date().timeIntervalSince(lastResumeTime) + accumulatedPlaySeconds
        let trimmed = gameTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = trimmed.isEmpty ? ROMImporter.cleanGameTitle(romName) : trimmed
        return (name, playTime)
    }

    /// Present the clip share card (a SwiftUI `.sheet`, via the shared `shareModel`)
    /// immediately with a shimmering skeleton, then encode the buffered last-seconds
    /// clip off-thread and reveal the MP4 in the card when ready. The card shares +
    /// saves itself (see ClipShareView); this only sets up the card and the resume.
    private func presentClipCard(pauseAndResume: Bool = false) {
        let frames = clipRecorder.snapshotFrames()
        guard frames.count >= 2 else {
            ControllerAlert.present(
                title: NSLocalizedString("clip.notReady.title", value: "Clip not ready yet", comment: ""),
                message: NSLocalizedString("clip.notReady.message", value: "Play a few more seconds, then try again.", comment: ""),
                actions: [.init(title: NSLocalizedString("common.ok", value: "OK", comment: ""))])
            return
        }

        // From the in-game button the game is still running; pause it. From the pause
        // menu it is already paused (pauseAndResume false), so nothing changes here.
        // The resume is unified through resumeGameplayIfForeground, fired by the card
        // sheet's onDismiss — it no-ops in the pause-menu case because the overlay is up.
        if pauseAndResume && session.isRunning {
            // Bank the active play since the last resume BEFORE pausing, exactly as
            // showOverlay does. The resume after this card (resumeGameplayIfForeground)
            // resets lastResumeTime without banking, so without this the live interval
            // would be lost — the card shows it, but it never reaches the stored total,
            // making a later share read LOWER than an earlier one.
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
            metalView.stopRendering()
        }

        let model = ClipShareModel()
        let frameAspect: CGFloat = {
            guard let f = frames.first?.image, f.height > 0 else { return 1 }
            return CGFloat(f.width) / CGFloat(f.height)
        }()

        // First-open hint: shown once as a header, then never again. The Debug
        // settings preview it without consuming this flag.
        let showClipHint = !UserDefaults.standard.bool(forKey: "clipHintShown")
        if showClipHint { UserDefaults.standard.set(true, forKey: "clipHintShown") }
        let clipHint = showClipHint
            ? NSLocalizedString("clip.hint", value: "You can save the last 6 seconds anytime.", comment: "")
            : nil

        // Present the clip card as a SwiftUI `.sheet` (via EmulatorScreen) with a
        // shimmering skeleton; the background encode fills in the video when ready,
        // which reveals the clip and enables Share / Save / Close (see ClipShareView).
        // All three share cards use this one presentation path. The card is fully
        // self-contained (it shares + saves itself); we only resume on dismiss.
        // Title + play time for the live card, and the on-demand final-clip export
        // (the chrome'd MP4 is baked at the chosen style only when sharing/saving).
        let clipSpeed = GameplayClipRecorder.playbackSpeed(forEmulationSpeed: metalView.speedMultiplier)
        let fps = clipRecorder.fps
        let share = currentShareInfo()
        let system = presetSystem
        let skinContext = shareCardSkinContext
        model.title = share.name
        model.playTime = share.playTime
        model.system = system
        model.skinContext = skinContext
        model.exportFinalClip = { style, done in
            GameplayClipRenderer.renderClip(frames: frames, fps: fps, speed: clipSpeed,
                                            title: share.name, playTime: share.playTime, style: style,
                                            isPro: UserDefaults.standard.bool(forKey: "isPro"),
                                            system: system, skinVariant: skinContext.skin?.variant,
                                            filter: skinContext.filter,
                                            completion: done)
        }

        let card = EmulatorShareCard(content: .clip(model, frameAspect: frameAspect), hint: clipHint)
        shareModel?.onDismiss = { [weak self] in self?.resumeGameplayIfForeground(viaDismiss: true) }
        shareModel?.card = card

        // Encode the RAW (chrome-less) preview clip in the background; the card chrome
        // is drawn as a live SwiftUI overlay, so the Standard/Pro style toggles
        // instantly. The chrome'd MP4 is baked only on Share/Save (exportFinalClip).
        GameplayClipRenderer.renderGameplayClip(frames: frames, fps: fps, speed: clipSpeed,
                                                frameAspect: frameAspect,
                                                filter: skinContext.filter) { [weak model] url in
            guard let url = url else {
                // Encode failed (rare): flag the model so ClipShareView shows the
                // "couldn't create the clip" alert and closes the card on OK.
                model?.renderFailed = true
                return
            }
            model?.gameplayURL = url   // reveals the clip + enables the buttons
        }
    }

    // MARK: - System Screenshot Detection

    @objc private func userDidTakeScreenshot() {
        // Only during active gameplay, max once per session, and never stacked over
        // a share card already up (those are SwiftUI `.sheet`s, so they don't show as
        // `presentedViewController` — guard on the model instead).
        guard overlay.isHidden, !isBooting,
              presentedViewController == nil,
              shareModel?.card == nil,
              !hasShownScreenshotPopupThisSession else { return }
        hasShownScreenshotPopupThisSession = true
        presentScreenshotCard(autoDismiss: true)
    }

    /// Presents the screenshot share card. `autoDismiss` is true only for the system
    /// screenshot-detection path (the card slides in unprompted, so it times out after
    /// 30s); the in-game menu Share button passes false so the card stays up until the
    /// user dismisses it.
    private func presentScreenshotCard(autoDismiss: Bool) {
        guard let cgImage = session.createScreenshotImage() else { return }

        let share = currentShareInfo()

        // Pause the game while the card is up; resume is unified through
        // resumeGameplayIfForeground, fired by the card sheet's onDismiss.
        // Bank the active play since the last resume BEFORE pausing (as showOverlay
        // does); the resume path resets lastResumeTime without banking, so otherwise
        // this interval is shown on the card but never persisted, and a later share
        // can read lower than an earlier one.
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
            session.pause()
            metalView.stopRendering()
        }

        // First-open hint: shown once as a header, then never again (Debug previews it).
        let showShotHint = !UserDefaults.standard.bool(forKey: "screenshotHintShown")
        if showShotHint { UserDefaults.standard.set(true, forKey: "screenshotHintShown") }
        let shotHint = showShotHint
            ? NSLocalizedString("screenshot.hint", value: "Capture your best moment, anytime.", comment: "")
            : nil

        // Present as a SwiftUI `.sheet` (via EmulatorScreen) — the same path as the
        // clip and stats cards. The card shares + saves itself; we only resume on
        // dismiss.
        // Pass the SOURCE (frame + info), not a pre-rendered image, so the share
        // view can re-render the card live when the Standard/Pro style is toggled.
        var skin = shareCardSkinContext
        skin.filterPixelGrid = session.filterPixelGrid(for: cgImage)
        let card = EmulatorShareCard(
            content: .screenshot(gameFrame: cgImage, name: share.name, playTime: share.playTime,
                                 system: presetSystem, skin: skin),
            hint: shotHint)
        let cardId = card.id
        shareModel?.onDismiss = { [weak self] in self?.resumeGameplayIfForeground(viaDismiss: true) }
        shareModel?.card = card

        // Auto-dismiss after 30 seconds if the user hasn't interacted — only when the
        // card was triggered by screenshot detection. Cards opened from the in-game menu
        // stay up until dismissed. Clearing the card triggers the sheet's onDismiss,
        // which resumes the game.
        guard autoDismiss else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            if self?.shareModel?.card?.id == cardId { self?.shareModel?.card = nil }
        }
    }

    func overlayDidTapCheats() {
        let hasBackup = session.saveStateManager?.hasPreCheatBackup ?? false
        // Read from the header, not the filename: it survives renaming, and it
        // is the only region-independent identity this game has.
        let cheatView = CheatManagerView(
            romName: romName,
            isNDS: session.hasTouchScreen,
            systemKey: romSystem?.rawValue ?? "gba",
            gameCode: romSystem.flatMap { GBAROMParser.gameCode(url: romURL, system: $0) },
            onAddCheat: { [weak self] code in
                self?.session.addCheat(code) ?? false
            },
            onClearCheats: { [weak self] in
                self?.session.clearCheats()
            },
            onReapplyCheats: { [weak self] cheats in
                for cheat in cheats {
                    _ = self?.session.addCheat(cheat.code)
                }
            },
            // The 3DS's backup save and its restore on the work queue, as its
            // every state save and load (the game is paused, the pause menu
            // open): on the main thread they froze the screen a second to save
            // and up to four to load (audit, 2026-10-20). The queue is serial,
            // so the restore lands before the resume below. Its cheats only run
            // in frames (none while paused), so a backup taken after the first
            // code is set still holds the game without it. The other consoles
            // keep the old way: some cores write a code into memory as it is set.
            onBackupSave: { [weak self] in
                guard let self else { return }
                let session = self.session
                if self.presetSystem == .n3ds {
                    self.saveIOQueue.async { _ = session.savePreCheatBackup() }
                } else {
                    _ = session.savePreCheatBackup()
                }
            },
            onRestoreBackup: { [weak self] in
                guard let self else { return false }
                let session = self.session
                if self.presetSystem == .n3ds {
                    self.saveIOQueue.async { _ = session.loadPreCheatBackup() }
                    return true
                }
                return session.loadPreCheatBackup()
            },
            hasBackup: hasBackup,
            onResume: { [weak self] in
                // The user confirmed "Restore pre-cheat save". Dismiss
                // the cheats sheet first, then close the overlay menu and
                // resume the game so we land directly back in gameplay,
                // once the restore queued just before has run.
                self?.dismiss(animated: true) {
                    self?.saveIOQueue.async {
                        DispatchQueue.main.async { self?.hideOverlay() }
                    }
                }
            }
        )
        let vc = UIHostingController(rootView: cheatView)
        vc.modalPresentationStyle = .pageSheet
        if let sheet = vc.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(vc, animated: true)
    }

    func overlayDidToggleSound(enabled: Bool) {
        // The player chose: the shell button no longer owns the mute.
        ffToggleDidMute = false
        setAudioMuted(!enabled)
    }

    /// Set the live mute state and persist it (the saved preference is global,
    /// restored on the next game launch). Used by the manual Son toggle and the
    /// fast-forward auto-mute so both behave the same.
    private func setAudioMuted(_ muted: Bool) {
        session.isAudioMuted = muted
        UserDefaults.standard.set(muted, forKey: "audioMuted")
    }

    func overlayDidToggleButtonLock(enabled: Bool) {
        controls.buttonLockEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: buttonLockKey)
    }

    /// Per-game key for the hold-to-lock preference (off by default).
    private var buttonLockKey: String {
        "buttonLock_\(romName)"
    }

    func overlayDidSelectOrientation(_ mode: GameOrientationMode) {
        currentOrientationMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: orientationKey)
        applyOrientation(mode)
        // Covers a mode change that does NOT rotate the device (so no
        // viewWillTransition fires), e.g. locking the current orientation.
        updateSystemChrome(isPortrait: expectedPortrait())
    }

    /// Per-game key for the screen-orientation preference (auto by default).
    private var orientationKey: String {
        "orientation_\(romName)"
    }

    // MARK: - Per-game skin (in-game menu ▸ Skin)

    /// Per-game key for the on-screen skin choice (Nostalgia by default).
    private var skinKey: String {
        "skin_\(romName)"
    }

    /// The skin the player picked for this game (Nostalgia if never set). May be a built-in
    /// skin or a user custom skin referenced by id (see SkinSelection).
    private var storedSelection: SkinSelection {
        SkinSelection.decode(UserDefaults.standard.string(forKey: skinKey))
    }

    /// The selection actually rendered. A custom layout for this console forces the
    /// whole console to Invisible: the console-body dress is positioned around the
    /// DEFAULT button frames and can't track a custom layout (matches the picker, which
    /// disables the dressed skins while a custom layout is active).
    private var effectiveSelection: SkinSelection {
        skinLockedToInvisible ? .builtin(.invisible) : storedSelection
    }

    /// Whether this console has a custom layout active, so the dressed skins are
    /// unavailable and the picker is restricted to Invisible. Drives the picker sheet.
    ///
    /// Two ways in, one reason. A touch preset frees the screens from the default
    /// geometry the dress is drawn around. A controller layout does exactly the
    /// same thing, and only while the touch controls are actually out of the
    /// way (a pad, or a keyboard on a phone) — otherwise customising the
    /// controller layout would silently strip the dress from touch play, which
    /// the player never asked for.
    var skinLockedToInvisible: Bool {
        if ControlLayoutStore.shared.activePreset(system: presetSystem) != nil { return true }
        return ControllerManager.shared.hidesTouchControls
            && ControlLayoutStore.shared.activeControllerLayout(system: presetSystem) != nil
    }

    /// The dress palette variant for the effective selection: Retro Pal recolour, a user custom
    /// palette, or Nostalgia. A custom skin whose palette was since deleted falls back to Nostalgia.
    private var dressVariant: DressVariant {
        // The PSP wears the PlayStation's dress in its own Piano Black, resolved
        // once here for the shell and the controls alike.
        if presetSystem == .psp, case .builtin(let look) = effectiveSelection, look != .invisible {
            return ConsoleSkinView.pspVariant(look == .retroPal ? .retroPal : .nostalgia)
        }
        // The 3DS wears the DS's dress in its own colours, the same way.
        if presetSystem == .n3ds, case .builtin(let look) = effectiveSelection, look != .invisible {
            return ConsoleSkinView.ctrVariant(look == .retroPal ? .retroPal : .nostalgia)
        }
        switch effectiveSelection {
        case .builtin(.retroPal): return .retroPal
        case .builtin:            return .nostalgia
        case .custom(let id):
            if let skin = CustomSkinStore.shared.skin(id: id, system: presetSystem) {
                return .custom(skin.palette)
            }
            return .nostalgia
        }
    }

    /// The selection to pre-select in the picker (the effective one, so a preset-locked game
    /// shows Invisible selected; a custom skin shows its own card selected).
    var currentSkinForPicker: SkinSelection { effectiveSelection }

    /// The skin context the screenshot + clip cards carry: this game's card-style key, plus the
    /// current dress (+ display name) when it is Retro Pal or a custom skin — the card then offers
    /// (and defaults to) a "current skin" style. Nostalgia / Invisible (incl. preset-locked) games
    /// pass no skin, so their cards keep the two built-in looks.
    /// Per-game key for the screenshot + clip card-style choice. Empty / absent = the card
    /// follows the live in-game skin (see `ShareCardStyle.effective`).
    private var shareCardStyleKey: String {
        ShareCardStyle.choiceKey(forRom: romName)
    }

    private var shareCardSkinContext: ShareCardSkinContext {
        // The shared resolver (also used by the RA achievement card, which has no
        // live VC): same stored-skin decode, same preset-locks-to-Invisible rule.
        ShareCardSkinContext.forRom(romName: romName,
                                    system: presetSystem)
    }

    /// The console glyph asset for the Skin button (distinguishes GB vs GBC, which share
    /// the `.gbc` preset system); matches the `console-<system>` art used in library stats.
    private var skinIconAssetName: String {
        // Asked before the extensions: a PSP `.iso` is a disc extension.
        if romSystem == .psp { return "console-psp" }
        // No drawing yet: the Skin button keeps its SF Symbol (`setSkinIcon`
        // keeps it when there is no image) rather than another console's.
        if romSystem == .n3ds { return "console-n3ds" }
        switch romURL.pathExtension.lowercased() {
        case "gb":  return "console-gb"
        case "gbc": return "console-gbc"
        case "nds": return "console-nds"
        case "sfc", "smc": return "console-snes"
        case "nes": return "console-nes"
        case "z64", "n64", "v64": return "console-n64"
        case "md", "gen", "smd": return "console-md"
        case "sms": return "console-sms"
        case "gg":  return "console-gg"
        // Every disc extension is one console. The note that used to sit here
        // said this console had no art and shipped undressed; it was dressed on
        // 2026-08-25 and `ConsoleSkinView.hasSkin` answers yes for all six, so
        // this row is live like every other.
        case let ext where ROMSystemType.discFileExtensions.contains(ext):
            return "console-ps1"
        default:    return "console-gba"
        }
    }

    /// The layout family a ROM's system belongs to. GB and GBC share one, and
    /// anything unrecognised falls back to the GBA, which is what the app has
    /// always done for a file whose extension it does not know.
    private static func layoutFamily(_ system: ROMSystemType?) -> PresetSystem {
        switch system {
        case .gb, .gbc: return .gbc
        case .nds:      return .nds
        case .snes:     return .snes
        case .nes:      return .nes
        case .ps1:      return .ps1
        case .n64:      return .n64
        case .md:       return .md
        case .sms:      return .sms
        case .gg:       return .gg
        case .psp:      return .psp
        case .n3ds:     return .n3ds
        case .gba, nil: return .gba
        }
    }

    func overlayDidSelectSkin(_ selection: SkinSelection) {
        let previous = storedSelection
        UserDefaults.standard.set(selection.serialized, forKey: skinKey)
        // The screenshot + clip card default mirrors the live in-game skin. When the skin
        // actually changes, drop any stale explicit Nostalgia / Classic card choice for this
        // game so the card re-defaults to the new skin (the `.skin` style then resolves to it).
        if selection != previous {
            UserDefaults.standard.removeObject(forKey: shareCardStyleKey)
        }
        // Re-apply the dress + console body from the new effective selection, live.
        layoutGameView()
    }

    /// The presented Appearance sheet, so its portrait detent can grow when the custom library
    /// gains its first row (or shrink when emptied). Weak — the sheet owns its own lifetime.
    private weak var skinSheetHost: UIViewController?
    /// Every console gets the tabbed sheet: the Screen tab holds the filters
    /// (all systems) and the DMG palettes (GB/GBC).
    private var appearanceShowsTabs: Bool { true }

    /// Apply the right detents for the given size: full height in landscape (previews-left /
    /// actions-right split), ONE content-fitted custom height in portrait — the taller of the
    /// two tabs, so switching Console/Screen never resizes the sheet. Shared by presentation,
    /// rotation, and library-change resizes — so the sheet is never left displaying the
    /// previous orientation's detent.
    private func applySkinSheetDetents(for size: CGSize, sheet: UISheetPresentationController) {
        if size.width > size.height {
            sheet.detents = [.large()]
        } else {
            let itemCount = 3 + CustomSkinStore.shared.skins(for: presetSystem).count
            let h = SkinSheetMetrics.appearancePortraitHeight(
                containerWidth: size.width, screenHeight: size.height, itemCount: itemCount,
                supportsCustom: presetSystem.supportsCustomSkins, locked: skinLockedToInvisible,
                showTabs: appearanceShowsTabs)
            sheet.detents = [.custom { _ in h }]
        }
    }

    /// Re-fit the picker sheet to a new size (rotation) or a changed library (create / delete),
    /// animated. No-op when the picker isn't presented.
    func updateSkinSheetDetents(for size: CGSize) {
        guard let sheet = skinSheetHost?.sheetPresentationController else { return }
        sheet.animateChanges { applySkinSheetDetents(for: size, sheet: sheet) }
    }

    /// This game's stored DMG palette id (per-game, Classic Green by default).
    private var storedPaletteID: String {
        GBPalettes.storedID(forRomBasename: romName)
    }

    /// Palette pick from the Appearance sheet's Screen tab: persist + apply
    /// live. The paused screen keeps its already-rendered frame; the new
    /// colors show from the next emulated frame (resume). The preview cards
    /// carry the recolored look meanwhile.
    private func overlayDidSelectPalette(_ palette: GBPalette) {
        let key = GBPalettes.storageKey(forRomBasename: romName)
        UserDefaults.standard.set(palette.id, forKey: key)
        session.applyGBPalette(palette)
    }

    /// Filter pick from the Appearance sheet's Screen tab (the UI only lets
    /// Pro users in; `effective` re-checks anyway): persist + live update.
    /// The Metal loop is paused under the sheet, so the change shows at
    /// resume — the preview cards carry the filtered look meanwhile.
    private func overlayDidSelectFilter(_ filter: VideoFilter) {
        UserDefaults.standard.set(filter.rawValue, forKey: VideoFilter.storageKey(forRomBasename: romName))
        metalView.videoFilter = VideoFilter.effective(forRomBasename: romName)
    }

    /// Opens the Appearance sheet (pause menu ▸ Appearance): the skin picker,
    /// tabbed with the Screen tab (palettes) on GB/GBC.
    // MARK: - Screen and controls (pause menu, 1.3.6)

    /// Free: the Pro sheet that shows what a layout of one's own looks like.
    /// Pro: the layout editor for this console, straight away, on the active
    /// preset, or on a new one named after the console ("GBA", "GBA_2"...)
    /// that becomes the active one when it is saved.
    func overlayDidTapScreenAndControls() {
        guard UserDefaults.standard.bool(forKey: "isPro") else {
            // This console's Retro Pal layout with this game's picture, the
            // frame on screen now; none bundled for it here yet, the sheet
            // keeps its former hero (never another console's layout).
            let showcase = RetroPalLayouts.layout(for: presetSystem).map { layout in
                ControlsShowcase.Content(
                    system: presetSystem, layout: layout,
                    picture: session.createScreenshotImage().map { UIImage(cgImage: $0) })
            }
            showProSheet(context: .customizeControls, showcase: showcase)
            return
        }
        // Pro: this console's layouts in one sheet (`LayoutChooserView`), a tap
        // uses one at once; editing or creating opens the editor from there.
        let chooser = LayoutChooserView(
            system: presetSystem,
            onApplied: { [weak self] in self?.layoutGameView() },
            onEdit: { [weak self] preset in self?.openLayoutEditor(preset) },
            onCreate: { [weak self] in self?.openLayoutEditor(nil) },
            onClose: { [weak self] in self?.dismiss(animated: true) })
        let host = UIHostingController(rootView: chooser)
        host.modalPresentationStyle = .pageSheet
        host.view.backgroundColor = UIColor(red: 0.06, green: 0.04, blue: 0.08, alpha: 1)
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        layoutChooserHost = host
        present(host, animated: true)
    }

    /// The in-game layout chooser, while it is presented: the editor opens over
    /// it and its list refreshes when the editor closes.
    private weak var layoutChooserHost: UIHostingController<LayoutChooserView>?

    /// The editor over the chooser: `preset` to edit one of the player's, nil
    /// for a new one named after the console (GBA, GBA_2...), made active on save.
    private func openLayoutEditor(_ existing: ControlPreset?) {
        let store = ControlLayoutStore.shared
        let preset = existing ?? ControlPreset(
            name: RetroPalLayouts.uniqueName(base: RetroPalLayouts.shortTag(presetSystem),
                                             existing: store.loadPresets().map(\.name)),
            systems: SystemApplicability(system: presetSystem),
            useJoystick: UserDefaults.standard.bool(forKey: "useJoystick"))
        Analytics.signalOnce("controls_editor", ["action": "opened", "system": "\(presetSystem)"])
        Analytics.signal("pro_feature_used", ["feature": "custom_controls", "system": "\(presetSystem)"])
        let editor = ControlLayoutEditorViewController(system: presetSystem, preset: preset)
        // Over the chooser when it is up, so closing the editor comes back to it.
        let presenter: UIViewController = layoutChooserHost ?? self
        let relay = InGameEditorRelay(
            onSave: { [weak self, weak presenter] saved in
                guard let self else { return }
                Analytics.signal("controls_editor", ["action": "preset_saved", "system": "\(self.presetSystem)"])
                if store.loadPresets().contains(where: { $0.id == saved.id }) {
                    store.updatePreset(saved)
                } else {
                    store.addPreset(saved)
                }
                store.setActivePreset(saved.id, system: self.presetSystem)
                // Relaid once the game view is back in the window (the editor
                // is full screen and detaches it), as before the chooser.
                presenter?.dismiss(animated: true) {
                    self.layoutGameView()
                    // The chooser's list and tick show the saved preset, and
                    // its "GBA layout created" banner. Posted once the editor
                    // has gone, not before: the full-screen editor takes the
                    // chooser out of the window, so a banner started while
                    // it covered the sheet spent its time unseen (his report,
                    // 2026-12-09: no banner).
                    NotificationCenter.default.post(name: LayoutChooserView.refresh, object: nil,
                                                    userInfo: [LayoutChooserView.savedIDKey: saved.id,
                                                               LayoutChooserView.savedNameKey: saved.name])
                }
            },
            onCancel: { [weak presenter] in presenter?.dismiss(animated: true) })
        editor.delegate = relay
        inGameEditorRelay = relay
        presenter.present(editor, animated: true)
    }

    func overlayDidTapSkin() {
        // The current game frame fills each preview's screen (like the screenshot card),
        // so a skin — or a palette — is judged against the real game, not a placeholder.
        let frame = session.createScreenshotImage().map { UIImage(cgImage: $0) }
        let sheet = AppearanceView(
            system: presetSystem,
            skinCurrent: currentSkinForPicker,
            lockedToInvisible: skinLockedToInvisible,
            gameImage: frame,
            gamePixelGrid: session.screenshotPixelGrid,
            gameScreenPixelSize: CGSize(
                width: metalView.bounds.width * view.traitCollection.displayScale,
                height: metalView.bounds.height * view.traitCollection.displayScale),
            realInsets: view.safeAreaInsets,
            onSelectSkin: { [weak self] selection in self?.overlayDidSelectSkin(selection) },
            onLibraryChanged: { [weak self] in
                guard let self else { return }
                self.updateSkinSheetDetents(for: self.view.bounds.size)
            },
            showScreenTab: appearanceShowsTabs,
            showPaletteSection: presetSystem == .gbc,
            paletteApplicable: session.isDMGPaletteApplicable,
            openPalette: GBPalettes.palette(id: storedPaletteID),
            initialPaletteID: storedPaletteID,
            onSelectPalette: { [weak self] palette in self?.overlayDidSelectPalette(palette) },
            initialFilterID: VideoFilter.effective(
                forRomBasename: romName).rawValue,
            onSelectFilter: { [weak self] filter in self?.overlayDidSelectFilter(filter) })

        let host = UIHostingController(rootView: sheet)
        host.modalPresentationStyle = .pageSheet
        // Same dark backing as the share-card sheets.
        host.view.backgroundColor = UIColor(red: 0.06, green: 0.04, blue: 0.08, alpha: 1)
        skinSheetHost = host

        if let presentation = host.sheetPresentationController {
            applySkinSheetDetents(for: view.bounds.size, sheet: presentation)
            presentation.prefersGrabberVisible = true
        }
        present(host, animated: true)
    }

    func overlayDidTapQuit() {
        // Direct system review request: decided BEFORE persistPlayTime, which
        // banks the live seconds into the per-game total and zeroes them — the
        // trigger must see the sitting as it was played, and must not
        // double-count it against the game's stored time.
        var liveSessionSeconds = accumulatedPlaySeconds
        if session.isRunning {
            liveSessionSeconds += Date().timeIntervalSince(lastResumeTime)
        }
        // Same derivation persistPlayTime uses for the per-game key, or the
        // 30-minute per-game bar would read a different game's total.
        let reviewGameName = romName
        // Never after a sitting whose core halted.
        let directReviewTrigger = coreHalted ? nil : PromptTracker.shared
            .directReviewRequestTrigger(romName: reviewGameName,
                                        currentSessionSeconds: liveSessionSeconds,
                                        sittingSmoothness: metalView.sittingSmoothness)

        // The first-session Pro card (1.3.6, his decision of 2026-12-05):
        // decided here, with the sitting as it was played (before
        // persistPlayTime banks it), never on an exit that asks for a rating,
        // never after a halted core, never for a Pro player. It waits for the
        // library (`LibraryView.coverDidDismiss`), so it never covers a game.
        if !UserDefaults.standard.bool(forKey: "isPro"), !coreHalted,
           PromptTracker.shared.shouldShowFirstSessionCard(currentSessionSeconds: liveSessionSeconds,
                                                           askingForRating: directReviewTrigger != nil) {
            PromptTracker.shared.markFirstSessionCardShown()
            PromptTracker.shared.pendingFirstSessionCard = PromptTracker.shared.firstSessionUsage
        }

        persistPlayTime()
        // One bucketed signal per ended game session: how much people actually
        // play, per console (play depth vs conversion / churn).
        if sessionTotalPlaySeconds > 0 {
            Analytics.signal("play_session", [
                "system": romSystem?.rawValue ?? "unknown",
                "minutes": Self.playMinutesBucket(sessionTotalPlaySeconds)
            ])
            sessionTotalPlaySeconds = 0
        }
        metalView.stopRendering()
        SessionLiveness.shared.begin(.quittingGame)
        // Leave immediately so Quit always feels instant. The auto-save +
        // teardown run on the serial IO queue; capturing `session` strongly keeps
        // the emulator state alive for that save even after this VC is gone.
        // The auto-save is UNCOORDINATED + atomic (coordinated: false): it can't
        // stall on the iCloud daemon (which can be slow or even erroring), so the
        // write lands promptly, savePreviewImage posts `.saveStatesDidChange`, and
        // the library + details thumbnails refresh right after. Emulation is
        // already paused (pause menu open), so the off-main read is race-free;
        // shutdown() is idempotent and the serial queue runs the save before it.
        let session = self.session
        let liveness = livenessGeneration
        onQuit?()
        // Fire the direct review request once the library is back on screen,
        // so the system dialog never lands over gameplay. `requestReview` is
        // silent when Apple's per-user quota is spent, so this repeating ask
        // costs nothing (see PromptTracker's two-path doc). The signal means
        // "requested", not "displayed" — Apple never reports the display.
        if let trigger = directReviewTrigger {
            PromptTracker.shared.recordDirectReviewRequested()
            Analytics.signal("review_prompt_shown", ["trigger": trigger])
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                if let scene = UIApplication.shared.connectedScenes
                    .compactMap({ $0 as? UIWindowScene })
                    .first(where: { $0.activationState == .foregroundActive }) {
                    SKStoreReviewController.requestReview(in: scene)
                }
            }
        }
        clipRecorder.stop()
        didEndSession = true
        saveIOQueue.async {
            _ = session.autoSave(coordinated: false)
            session.shutdown()
            SessionLiveness.shared.gameEnded(generation: liveness)
        }
    }

    /// Quit's ending without Quit's exit (the library is already replacing the
    /// screen): play time banked, auto-save and shutdown on the save queue, in
    /// order behind any manual save in flight. Once only: Quit's own path, or a
    /// second replacement, finds the flag set.
    private func endForReplacement() {
        guard !didEndSession else { return }
        didEndSession = true
        persistPlayTime()
        metalView.stopRendering()
        clipRecorder.stop()
        let session = self.session
        let liveness = livenessGeneration
        saveIOQueue.async {
            if session.isROMLoaded { _ = session.autoSave(coordinated: false) }
            session.shutdown()
            SessionLiveness.shared.gameEnded(generation: liveness)
        }
    }

    /// The library's identity of this game for the play history: its hash (the
    /// key every device shares), its title and console. Read once, the first
    /// time play is banked; nil for a file the library does not hold.
    private lazy var historyGame: (romHash: String, title: String, system: String)? = {
        let request = NSFetchRequest<GameEntity>(entityName: "GameEntity")
        request.predicate = NSPredicate(format: "romFilePath == %@",
                                        RetroAchievements.libraryKey(forROMPath: romURL.path))
        request.fetchLimit = 1
        guard let game = try? PersistenceController.shared.container.viewContext.fetch(request).first,
              let hash = game.romHash, !hash.isEmpty else { return nil }
        return (hash, game.title ?? "", game.systemType ?? romSystem?.rawValue ?? "gba")
    }()

    /// Save accumulated play time to PromptTracker. Called on quit and app background.
    private func persistPlayTime() {
        // Add any time since last resume (if game was actively running)
        if session.isRunning {
            accumulatedPlaySeconds += Date().timeIntervalSince(lastResumeTime)
            lastResumeTime = Date()
        }
        guard accumulatedPlaySeconds > 0 else { return }
        let gameName = romName
        PromptTracker.shared.recordSessionEnd(playSeconds: accumulatedPlaySeconds)
        PromptTracker.shared.recordGamePlayTime(romName: gameName, seconds: accumulatedPlaySeconds)
        // The Retro story's history, the same seconds, kept per day and synced.
        if let game = historyGame {
            PlayHistory.shared.record(seconds: accumulatedPlaySeconds, romHash: game.romHash,
                                      title: game.title, system: game.system)
        }
        sessionTotalPlaySeconds += accumulatedPlaySeconds
        accumulatedPlaySeconds = 0
    }

    /// Anonymous play-depth bucket for the play_session signal. Buckets, never
    /// raw durations: enough to correlate depth with conversion and churn,
    /// nothing that could fingerprint a user.
    private static func playMinutesBucket(_ seconds: TimeInterval) -> String {
        switch seconds / 60 {
        case ..<5: return "<5"
        case ..<15: return "5-15"
        case ..<30: return "15-30"
        case ..<60: return "30-60"
        default: return "60+"
        }
    }

    // MARK: - TouchControlsDelegate

    func touchControlsDidChange(buttons: UInt32) {
        touchKeys = buttons
        sendKeys(port: touchPlayer)
    }

    /// What the touch controls and the controllers last sent, kept apart and
    /// sent together. On an iPad the keyboard plays player 1 WITH the touch
    /// controls on screen, and each source used to send the whole of player
    /// 1's state: any key released a button held on the glass, any glass
    /// press dropped a held arrow, and on the 3DS any arrow put a C-stick
    /// held on the glass back to the centre (audit, 2026-10-30). With a pad,
    /// the touch controls hide and let go (`releaseAllInputs`), so nothing
    /// changes there.
    private var touchKeys: UInt32 = 0
    /// By port (`port(for:)`), as the session hears them.
    private var controllerKeys: [Int: UInt32] = [:]
    private var touchSticks: (left: CGPoint, right: CGPoint) = (.zero, .zero)
    private var controllerSticks: [Int: (left: CGPoint, right: CGPoint)] = [:]

    /// A port's buttons: the controllers' and, on the touch controls' port,
    /// theirs too. The DS is one player, so the lid gate only ever meets port 0.
    private func sendKeys(port: Int) {
        var keys = controllerKeys[port] ?? 0
        if port == touchPlayer { keys |= touchKeys }
        session.setKeys(port == 0 ? buttonsAfterLid(keys) : keys, player: port)
    }

    /// A port's sticks: each one the glass's while a finger holds it off
    /// centre, the controllers' otherwise.
    private func sendSticks(port: Int) {
        let centred: (left: CGPoint, right: CGPoint) = (left: .zero, right: .zero)
        let pad = controllerSticks[port] ?? centred
        let touch = port == touchPlayer ? touchSticks : centred
        let left = touch.left != .zero ? touch.left : pad.left
        let right = touch.right != .zero ? touch.right : pad.right
        session.setAnalogSticks(leftX: left.x, leftY: left.y, rightX: right.x, rightY: right.y,
                                player: port)
    }

    /// Drops player 1's held buttons, as a press that closed a menu or a card
    /// must not reach the game; each source's next change sends its state again.
    private func releaseHeldKeys() {
        controllerKeys[0] = nil
        if touchPlayer == 0 { touchKeys = 0 }
        session.setKeys(0)
    }

    /// Any button opens a closed DS lid, and that press is swallowed until
    /// every button is released, so opening the lid is not also a move in the
    /// game. Every other time the buttons pass through untouched.
    private func buttonsAfterLid(_ buttons: UInt32) -> UInt32 {
        if ndsLidClosed, buttons != 0 {
            setLid(closed: false)
            swallowsLidOpeningPress = true
        }
        if swallowsLidOpeningPress {
            if buttons == 0 { swallowsLidOpeningPress = false }
            return 0
        }
        return buttons
    }

    /// Close or open the lid: the core, the message on the top screen, and the
    /// pause menu's row, together.
    private func setLid(closed: Bool) {
        ndsLidClosed = closed
        session.setLidClosed(closed)
        lidMessage.isHidden = !closed
        overlay.setLidClosed(closed)
    }

    func touchControlsMicBlowStateChanged(active: Bool) {
        session.setMicBlowActive(active)
        consoleSkin.micPressed = active   // shrink + recolour the dressed "MIC." label
    }

    // MARK: - Game Controller

    /// Route a connected controller's input through the same path as touch
    /// input, and hide the on-screen controls while a controller is connected
    /// (or, on a phone, a keyboard is attached: `hidesTouchControls`).
    private func setupController() {
        let manager = ControllerManager.shared
        // This console family's custom button mapping (Pro; nil = built-in).
        manager.activeMapping = ControllerMappingStore.effective(for: presetSystem)
        manager.activeSystem = presetSystem
        // And the keyboard's, per console like the pad's (free; the built-in
        // layout when never customized).
        manager.activeKeyboardMapping = KeyboardMappingStore.effective(for: presetSystem)
        // As many players as this console had ports; controllers past that
        // are not heard while it runs (`PresetSystem.playerCount`).
        manager.activePlayerCount = presetSystem.playerCount
        manager.onButtonsChanged = { [weak self] player, mask in
            guard let self else { return }
            // Player 1 (the DS's only one) can open a closed lid with any
            // button (`sendKeys`, with the touch controls' own).
            let port = self.port(for: player)
            self.controllerKeys[port] = mask
            self.sendKeys(port: port)
        }
        // The consoles whose ports must be told a pad is there (SNES, NES)
        // hear how many players have one, now and on every change.
        manager.onPlayersChanged = { [weak self] count in
            guard let self else { return }
            self.session.setConnectedPlayers(self.connectedPlayers(pads: count))
        }
        session.setConnectedPlayers(connectedPlayers(pads: manager.pads.count))
        // Analog is a PHYSICAL-CONTROLLER path only, by decision: the touch
        // overlay keeps sending the button mask alone, so nothing about playing
        // on glass changes. The session drops these on every core but the
        // PlayStation's and the Nintendo 64's.
        manager.onSticksChanged = { [weak self] player, lx, ly, rx, ry in
            // GameController is the only source here that measures +1 as UP, so
            // this is where it is turned the right way up. Everything downstream
            // speaks y-down, like UIKit and like the console.
            guard let self else { return }
            let port = self.port(for: player)
            self.controllerSticks[port] = (CGPoint(x: lx, y: -ly), CGPoint(x: rx, y: -ry))
            self.sendSticks(port: port)
        }
        // Player 1's pause-menu request (its Home button while this screen
        // claims it, the spare menu-ish button of a DS4/DualSense/Xbox pad, or
        // Start+Select held) opens the pause menu, like the on-screen Menu
        // button.
        manager.onMenuRequested = { [weak self] in
            guard let self, self.overlay.isHidden, self.presentedViewController == nil,
                  self.shareModel?.card == nil else { return }
            self.showOverlay()
        }
        // The pad's east button (Circle / B) is "back": it closes whatever
        // pause-y surface is up — a share card (screenshot/clip), a presented
        // sheet (Appearance, back to the menu), or the pause menu (resume) —
        // so the controller can always reach gameplay again. Alerts are never
        // swallowed (they demand an explicit choice). The closing press must
        // not leak into gameplay, so the input mask is dropped everywhere
        // (the release event re-syncs it).
        manager.onBackRequested = { [weak self] in
            guard let self else { return }
            if self.shareModel?.card != nil {
                // SwiftUI sheet: nil-ing the item dismisses it; its onDismiss
                // runs the unified resume.
                self.shareModel?.card = nil
                self.releaseHeldKeys()
                return
            }
            if let presented = self.presentedViewController {
                // Nor the app's own confirmation (`ControllerConfirmDialog`):
                // it closes on B through its cancel action when it has one,
                // and one without (the lost N64 picture) must not close at all.
                guard !(presented is UIAlertController),
                      !(presented is ControllerConfirmDialog) else { return }
                presented.dismiss(animated: true)
                self.releaseHeldKeys()
                return
            }
            if !self.overlay.isHidden {
                self.hideOverlay()
                self.releaseHeldKeys()
            }
        }
        // Bound shortcut verbs (wave 2; unbound by default).
        manager.onActionChanged = { [weak self] action, pressed in
            self?.handleControllerAction(action, pressed: pressed)
        }
        manager.onKeyboardChanged = { [weak self] in
            self?.updateIdleTimer()
        }
        manager.onConnectionChanged = { [weak self] connected in
            guard let self else { return }
            // Drop any stale touch mask (e.g. a long-press-locked button) so
            // the controller starts from a clean slate. (A touch player 2's own
            // mask is released by the touch view as it hides: `releaseAllInputs`.)
            if connected { self.releaseHeldKeys() }
            // The touch player's port is plugged only while the touch controls show.
            self.session.setConnectedPlayers(self.connectedPlayers(pads: manager.pads.count))
            self.updateControlsVisibility()
            self.updateIdleTimer()
            // Re-lay the game view: hiding the controls frees space the screen
            // reclaims (NDS portrait/landscape, GBA landscape).
            self.layoutGameView()
        }
        updateControlsVisibility()  // a controller may already be connected
    }

    /// How many ports the consoles that must be told (SNES, NES) have a pad
    /// in: the controllers (or the touch controls, which are one), and while
    /// this game is played as Player 2, at least two, since the person's own
    /// pad is in port 2.
    private func connectedPlayers(pads: Int) -> Int {
        let players = ControllerManager.shared.hidesTouchControls ? pads : max(pads, 1)
        let ports = playsAsPlayerTwo ? max(players, 2) : players
        return min(ports, presetSystem.playerCount)
    }

    /// Speed active before a hold-to-fast-forward began (nil = no hold), and
    /// whether the hold muted the audio (so release restores it).
    private var ffHoldPriorSpeed: Double?
    private var ffHoldDidMute = false

    /// A bound controller shortcut changed state. Fast forward applies while
    /// HELD, at the shell button's fast speed (`FastForwardSpeeds.holdSpeed`:
    /// 1.5x free, the chosen one for Pro; it was 3x for everyone, with no Pro
    /// check, until 1.3.6), restoring the prior speed and any temporary mute on
    /// release; the card verbs act on press with the same guards as their
    /// on-screen buttons.
    private func handleControllerAction(_ action: RemapAction, pressed: Bool) {
        switch action {
        case .fastForward:
            if pressed {
                guard overlay.isHidden, session.isRunning, ffHoldPriorSpeed == nil else { return }
                ffHoldPriorSpeed = currentSpeed
                let holdSpeed = FastForwardSpeeds.holdSpeed(isPro: UserDefaults.standard.bool(forKey: "isPro"))
                metalView.speedMultiplier = holdSpeed
                // Same courtesy as picking 3x/4x in the menu: don't blast
                // sped-up audio — but here only for the hold's duration.
                if holdSpeed > 2.0 && !session.isAudioMuted {
                    ffHoldDidMute = true
                    setAudioMuted(true)
                    overlay.setSoundEnabled(false)
                }
            } else {
                guard let prior = ffHoldPriorSpeed else { return }
                ffHoldPriorSpeed = nil
                metalView.speedMultiplier = prior
                if ffHoldDidMute {
                    ffHoldDidMute = false
                    setAudioMuted(false)
                    overlay.setSoundEnabled(true)
                }
            }
        // Not while a 3DS boots (`isBooting`): no game yet to share, its still
        // would read the picture the boot is writing, and the card stayed up
        // over a game the boot then started (audit, 2026-10-20).
        case .screenshot:
            guard pressed, overlay.isHidden, !isBooting, presentedViewController == nil,
                  shareModel?.card == nil else { return }
            presentScreenshotCard(autoDismiss: false)
        case .clip:
            guard pressed, overlay.isHidden, !isBooting, presentedViewController == nil,
                  shareModel?.card == nil else { return }
            presentClipCard(pauseAndResume: true)
        }
    }

    /// Pause overlay open: hide the whole control layer. Controller connected:
    /// keep the layer so the Menu button stays reachable, but switch it to
    /// controller mode, which hides only the d-pad and action buttons. The NDS
    /// stylus overlay is left alone — a controller cannot replace the touchscreen.
    private func updateControlsVisibility() {
        controls.isHidden = !overlay.isHidden
        controls.controllerModeActive = ControllerManager.shared.hidesTouchControls
    }

    // MARK: - NDSTouchOverlayDelegate

    func ndsTouchBegan(x: Int, y: Int) {
        session.touchScreen(x: x, y: y)
    }

    func ndsTouchMoved(x: Int, y: Int) {
        session.touchScreen(x: x, y: y)
    }

    func ndsTouchEnded() {
        session.touchScreenRelease()
    }

    // MARK: - Layout

    private var lastLayoutSize: CGSize = .zero
    private var controlConstraintsApplied = false

    /// Sets metalView frame directly (no Auto Layout) and updates controls.
    /// Called from viewDidLayoutSubviews so bounds are always correct.
    private func layoutGameView(force: Bool = true) {
        let viewSize = view.bounds.size
        let safeInsets = view.safeAreaInsets
        let isLandscape = viewSize.width > viewSize.height

        // The DISPLAY shape, which the core declares. For the first four consoles
        // it is the buffer's own ratio (240x160, 160x144, the NDS 256x384 stack),
        // exactly what this line used to compute; SNES/NES are 4:3 while their
        // buffers are not, which is why the core answers instead of the layout.
        let gameAspect = session.displayAspect > 0
            ? session.displayAspect
            : CGFloat(EmulatorSession.defaultScreenWidth) / CGFloat(EmulatorSession.defaultScreenHeight)

        // NDS portrait keeps the default stacked split (the old per-preset S/M/L
        // screen-size feature was removed; preset-driven free screen layout
        // replaces it).
        let isNDS = session.hasTouchScreen
        // A pad, or a keyboard on a phone: the same layout serves both, since
        // both mean the controls are gone and the screen takes the room.
        let controllerConnected = ControllerManager.shared.hidesTouchControls
        // For the first-session Pro card: a game played with a controller
        // (a pad, not a keyboard: the card's line is about a controller).
        if ControllerManager.shared.isConnected { PromptTracker.shared.recordUsedController() }

        // The iPhone Duo's screen, pose and fold (nil on every other device):
        // a fold or a move to the other screen changes the layout.
        let duo = duoContext
        let key = GameLayoutKey(size: viewSize, insets: safeInsets,
                                controllerConnected: controllerConnected,
                                gameAspect: gameAspect, hasTouchScreen: isNDS, duo: duo)
        if !force, key == lastGameLayoutKey { return }
        lastGameLayoutKey = key

        if isNDS {
            metalView.ndsTopScreenRatio = 0.495
        }

        metalView.ndsSideBySide = isLandscape && session.hasTouchScreen
        // The 3DS on its side: its two screens side by side in its band.
        metalView.ctrSideBySide = isLandscape && presetSystem == .n3ds

        // Resolve a layout into absolute view-space frames for every component
        // (screens + controls) — the same resolver the editor renders from, so
        // the two cannot drift. nil = the built-in default geometry.
        //
        // Two different layouts, chosen by whether a controller is attached,
        // because they want opposite things: a touch preset places the screens
        // to leave room for the on-screen buttons, while with a controller the
        // buttons are gone and the screens want the whole display. A touch
        // preset is therefore NOT reused in controller mode, and vice versa.
        //
        // Both fall back to nil, which is the untouched pre-1.2.5 path: a free
        // user, a system never customised, or a lapsed Pro subscriber all reach
        // exactly the geometry the app rendered before this feature existed.
        let presetScene: PresetLayoutResolver.ResolvedScene?
        // Set again below only on the iPhone Duo's adjusted page, so no page
        // survives a controller, a custom layout or a console left on the base.
        lastDuoPage = nil
        if controllerConnected {
            if let controllerLayout = ControlLayoutStore.shared.activeControllerLayout(system: presetSystem) {
                presetScene = PresetLayoutResolver.resolveController(
                    layout: controllerLayout, system: presetSystem, isLandscape: isLandscape,
                    viewSize: viewSize, safeInsets: safeInsets, duo: duo?.screen)
            } else if let duo {
                // The iPhone Duo with a controller and no layout of the player's: its own
                // controller page (`DuoAdjust.controllerGeometry`), through the same resolver
                // the controller layout editor shows (2026-12-05). Off the Duo, as before.
                presetScene = PresetLayoutResolver.resolveController(
                    layout: ControllerLayout(), system: presetSystem, isLandscape: isLandscape,
                    viewSize: viewSize, safeInsets: safeInsets, duo: duo.screen)
            } else {
                presetScene = nil
            }
        } else if let preset = ControlLayoutStore.shared.activePreset(system: presetSystem) {
            // On the iPhone Duo, the screen's own layout over the Duo's page
            // (`DuoScreenLayouts`); nil elsewhere, resolved as before.
            presetScene = PresetLayoutResolver.resolve(
                preset: preset, system: presetSystem, isLandscape: isLandscape,
                viewSize: viewSize, safeInsets: safeInsets, duo: duo?.screen)
        } else if let page = duoPage(viewSize: viewSize, safeInsets: safeInsets) {
            // The iPhone Duo, for a console his notes adjust (`DuoAdjust`): the
            // base page with those moves, drawn through the free-layout path.
            presetScene = duoResolvedScene(page)
        } else {
            presetScene = nil
        }

        // The 3DS's quads belong to a custom layout only; every path below that is
        // not one leaves the default drawing (`ctrSideBySide`, or the picture whole).
        metalView.ctrCustomScreens = nil
        if let scene = presetScene {
            if isNDS, let top = scene.screens[.top], let bottom = scene.screens[.bottom] {
                // The metal view spans the whole view; each screen renders as a
                // quad at its preset rect, with its own alpha.
                metalView.frame = view.bounds
                metalView.ndsCustomScreens = (
                    top: EmulatorMetalView.CustomScreenQuad(rect: top.frame, alpha: top.opacity),
                    bottom: EmulatorMetalView.CustomScreenQuad(rect: bottom.frame, alpha: bottom.opacity))
                metalView.alpha = 1
            } else if presetSystem == .n3ds, let top = scene.screens[.top], let bottom = scene.screens[.bottom] {
                // The 3DS the same way: the view spans the whole view and draws each of its
                // two screens, cut from its one picture, at its own rect and opacity.
                metalView.ndsCustomScreens = nil
                metalView.frame = view.bounds
                metalView.ctrCustomScreens = (
                    top: EmulatorMetalView.CustomScreenQuad(rect: top.frame, alpha: top.opacity),
                    bottom: EmulatorMetalView.CustomScreenQuad(rect: bottom.frame, alpha: bottom.opacity))
                metalView.alpha = 1
            } else {
                // Single screen: the metal frame IS the screen; opacity applies
                // at the view level.
                metalView.ndsCustomScreens = nil
                let main = scene.screens[.main]
                if let frame = main?.frame { metalView.frame = frame }
                metalView.alpha = main?.opacity ?? 1
            }
        } else {
            // Built-in default: screen frame + control reserves from the single
            // geometry engine, which scales every absolute length by the device
            // factor (1.0 on the reference iPhone 14 Pro).
            metalView.ndsCustomScreens = nil
            metalView.alpha = 1
            metalView.frame = EmulatorLayoutGeometry.screenFrame(
                deviceSize: viewSize, safeInsets: safeInsets,
                hasTouchScreen: session.hasTouchScreen, isLandscape: isLandscape,
                gameAspect: gameAspect, system: presetSystem, controllerConnected: controllerConnected,
                deviceScale: EmulatorLayoutGeometry.deviceScale(for: viewSize))
        }

        // One canonical stacking, preset or not: screens below, stylus overlay
        // above them, controls on top (set once in viewDidLoad). A control
        // placed over a screen stays visible and usable, and Menu is always
        // reachable. Under a preset the controls span the whole view, so they
        // claim only the touches that land on a control (pass-through below)
        // and let the rest reach the stylus overlay / screens.
        //
        // The 3DS as well, preset or not: its touch screen is inside its one
        // picture, and on its side the controls span that picture too.
        controls.passThroughUnusedTouches = (presetScene != nil) || ctrTouchOverlay != nil

        applyControlConstraints(isLandscape: isLandscape, presetScene: presetScene)

        // Console dress: fill the view, frame the game screen, hide it unless this system
        // has a skin and the built-in default layout is in use (custom presets stay plain).
        consoleSkin.frame = view.bounds
        consoleSkin.screenFrame = metalView.frame
        consoleSkin.deviceScale = EmulatorLayoutGeometry.deviceScale(for: viewSize)
        consoleSkin.usesJoystick = UserDefaults.standard.bool(forKey: "useJoystick")
        consoleSkin.variant = dressVariant   // Nostalgia / Retro Pal / custom recolour
        // Skin-driven: hidden for Invisible (which `effectiveSelection` also returns when a
        // custom preset is active) or for a system with no dress at all.
        consoleSkin.isHidden = !ConsoleSkinView.hasSkin(for: presetSystem) || !effectiveSelection.isDressed
        // The iPhone Duo's adjusted page: what its dress places differently (nil
        // everywhere else, and on the Duo for a console left on the base page).
        consoleSkin.duoDress = lastDuoPage?.dress

        // NDS dual-screen sub-frames (physical order: portrait [top, bottom], landscape
        // [left, right]) — one source of truth, shared by the console dress (screen outlines +
        // speakers) and the touch overlay. Touch content sits on the swapped primary (top/left),
        // otherwise the secondary (bottom/right).
        // Default: opaque black metalView, square corners (GBA/GB + undressed NDS).
        metalView.layer.mask = nil
        metalView.isOpaque = true
        metalView.backgroundColor = .black
        if let scene = presetScene {
            // Preset screens. The NDS metal view spans the whole view and must not paint outside
            // its quads, so it clears to transparent and is genuinely non-opaque.
            //
            // A single-screen console is NOT: its frame IS the screen, it fills that frame, and
            // its opacity rides on the view alpha set above. It was marked non-opaque anyway,
            // which asks the compositor to blend a screen-sized layer against everything behind
            // it on every frame, for a layer with nothing behind it to show. That is per-frame
            // GPU work bought for nothing, and it landed on exactly the consoles a preset is
            // most likely to be used on. It stays non-opaque when the preset really does make
            // the screen translucent, which is the only case where the blend is the point.
            let screensAsQuads = isNDS || metalView.ctrCustomScreens != nil
            metalView.isOpaque = screensAsQuads ? false : (metalView.alpha >= 1)
            if screensAsQuads { metalView.backgroundColor = .clear }
            consoleSkin.ndsScreens = []
            // The iPhone Duo's adjusted page keeps its dress (a custom layout's
            // stays hidden): the dress frames the page's own screens.
            if let page = lastDuoPage {
                if let top = page.screens[.top], let bottom = page.screens[.bottom] {
                    consoleSkin.ndsScreens = [top, bottom]
                    consoleSkin.screenFrame = top.union(bottom)
                } else if let main = page.screens[.main] {
                    consoleSkin.screenFrame = main
                }
            } else if duoContext != nil, controllerConnected {
                // The iPhone Duo with a controller (its own controller page, or the
                // player's layout): the dress frames the screens where they stand.
                if let top = scene.screens[.top]?.frame, let bottom = scene.screens[.bottom]?.frame {
                    consoleSkin.ndsScreens = [top, bottom]
                    consoleSkin.screenFrame = top.union(bottom)
                } else if let main = scene.screens[.main]?.frame {
                    consoleSkin.screenFrame = main
                }
            }
            if session.hasTouchScreen, let touchOverlay = ndsTouchOverlay {
                // The stylus overlay tracks wherever the touch screen's CONTENT
                // is (the swap setting moves it to the other quad).
                let swapped = UserDefaults.standard.bool(forKey: "ndsSwapScreens")
                if let target = swapped ? scene.screens[.top] : scene.screens[.bottom] {
                    touchOverlay.frame = target.frame
                }
                if let top = scene.screens[.top]?.frame, let bottom = scene.screens[.bottom]?.frame {
                    lidMessage.frame = NDSLidMessageView.topPictureRect(primary: top, secondary: bottom,
                                                                         swapped: swapped)
                }
            }
        } else if session.hasTouchScreen {
            let (primary, secondary) = ndsScreenRects(in: metalView.frame, isLandscape: isLandscape)
            consoleSkin.ndsScreens = [primary, secondary]
            if let touchOverlay = ndsTouchOverlay {
                let swapped = UserDefaults.standard.bool(forKey: "ndsSwapScreens")
                touchOverlay.frame = swapped ? primary : secondary
                lidMessage.frame = NDSLidMessageView.topPictureRect(primary: primary, secondary: secondary,
                                                                     swapped: swapped)
            }
            // When the NDS dress is showing, clip the metalView to just the two screens with
            // rounded corners (concentric with the skin's +2pt / 4pt printed rim). This rounds
            // the screen corners to "fit" the outline AND drops the black letterbox gutters so the
            // dressed body shows everywhere behind the screens (not just the controls area).
            if !consoleSkin.isHidden {
                let corner = 2 * EmulatorLayoutGeometry.deviceScale(for: viewSize)
                let maskPath = UIBezierPath()
                for s in [primary, secondary] {
                    let local = s.offsetBy(dx: -metalView.frame.minX, dy: -metalView.frame.minY)
                    maskPath.append(UIBezierPath(roundedRect: local, cornerRadius: corner))
                }
                let mask = CAShapeLayer()
                mask.path = maskPath.cgPath
                metalView.layer.mask = mask
                metalView.isOpaque = false
                metalView.backgroundColor = .clear
            }
        } else if presetSystem == .n3ds {
            // The 3DS's two screens inside its picture, for the dress's rims; dressed, the
            // picture is clipped to them as the DS's is, so the shell shows in the bands
            // beside the bottom screen (where the shoulders stand upright) and round the pair.
            let screens = ConsoleSkinView.ctrScreens(in: metalView.frame, sideBySide: metalView.ctrSideBySide)
            consoleSkin.ndsScreens = screens
            if !consoleSkin.isHidden {
                let corner = 2 * EmulatorLayoutGeometry.deviceScale(for: viewSize)
                let maskPath = UIBezierPath()
                for s in screens {
                    let local = s.offsetBy(dx: -metalView.frame.minX, dy: -metalView.frame.minY)
                    maskPath.append(UIBezierPath(roundedRect: local, cornerRadius: corner))
                }
                let mask = CAShapeLayer()
                mask.path = maskPath.cgPath
                metalView.layer.mask = mask
                metalView.isOpaque = false
                metalView.backgroundColor = .clear
            }
        } else {
            consoleSkin.ndsScreens = []
        }
        // The 3DS's bottom screen, wherever it now is: a custom layout's own rect,
        // else inside the default picture.
        if let touchOverlay = ctrTouchOverlay {
            if let custom = metalView.ctrCustomScreens {
                touchOverlay.frame = custom.bottom.rect
            } else {
                touchOverlay.frame = metalView.ctrSideBySide
                    ? CTRTouchOverlay.frame(sideBySideIn: metalView.frame)
                    : CTRTouchOverlay.frame(inPicture: metalView.frame)
            }
        }
        // Its loading cover too, while it boots.
        placeLoadingCover()
    }

    /// The two NDS game-screen sub-frames within the combined metal frame, in physical order:
    /// portrait (top, bottom), landscape (left, right). Mirrors the Metal view's split so the
    /// console dress and the touch overlay agree on screen geometry.
    private func ndsScreenRects(in metalFrame: CGRect, isLandscape: Bool) -> (CGRect, CGRect) {
        let aspect: CGFloat = 256.0 / 192.0
        if isLandscape {
            var w = metalFrame.width / 2.0
            var h = w / aspect
            if h > metalFrame.height { h = metalFrame.height; w = h * aspect }
            let y = metalFrame.origin.y + (metalFrame.height - h) / 2.0
            let leftX = metalFrame.origin.x + metalFrame.width / 2.0 - w
            let rightX = metalFrame.origin.x + metalFrame.width / 2.0
            return (CGRect(x: leftX, y: y, width: w, height: h),
                    CGRect(x: rightX, y: y, width: w, height: h))
        } else {
            let topRatio = CGFloat(metalView.ndsTopScreenRatio)
            let gapRatio: CGFloat = 0.01
            let botRatio = 1.0 - topRatio - gapRatio
            let topScreenH = metalFrame.height * topRatio
            let botScreenH = metalFrame.height * botRatio
            let gapH = metalFrame.height * gapRatio
            var topW = metalFrame.width
            var topH = topW / aspect
            if topH > topScreenH { topH = topScreenH; topW = topH * aspect }
            var botW = metalFrame.width
            var botH = botW / aspect
            if botH > botScreenH { botH = botScreenH; botW = botH * aspect }
            let topX = metalFrame.origin.x + (metalFrame.width - topW) / 2.0
            let botX = metalFrame.origin.x + (metalFrame.width - botW) / 2.0
            let botY = metalFrame.origin.y + topScreenH + gapH
            return (CGRect(x: topX, y: metalFrame.origin.y, width: topW, height: topH),
                    CGRect(x: botX, y: botY, width: botW, height: botH))
        }
    }

    /// The iPhone Duo's adjusted page last laid out (`DuoAdjust`), nil on every
    /// other device and for a console that keeps the base page there.
    private var lastDuoPage: DuoPage?

    /// The iPhone Duo's adjusted page for this window: only on a Duo, only for
    /// a console his notes adjust, only with the built-in touch layout (a
    /// controller hides the controls, a custom layout keeps the player's
    /// places, as on every other device). nil everywhere else, where the game
    /// lays out exactly as before. Records the page for the dress.
    private func duoPage(viewSize: CGSize, safeInsets: UIEdgeInsets) -> DuoPage? {
        guard let duo = duoContext, !ControllerManager.shared.hidesTouchControls,
              let page = DuoAdjust.page(system: presetSystem, screen: duo.screen,
                                        windowSize: viewSize, insets: safeInsets) else { return nil }
        lastDuoPage = page
        return page
    }

    /// An adjusted Duo page as a resolved scene (the type a custom layout
    /// resolves to): its screens, its controls at their drawn frames with the
    /// global opacity and size, as the built-in layout draws them.
    private func duoResolvedScene(_ page: DuoPage) -> PresetLayoutResolver.ResolvedScene {
        let globals = TouchControlsView.globalOpacityScale()
        var screens: [ScreenComponent: PresetLayoutResolver.ResolvedScreen] = [:]
        for (key, frame) in page.screens {
            screens[key] = PresetLayoutResolver.ResolvedScreen(frame: frame, opacity: 1)
        }
        var buttons: [ControlElement: PresetLayoutResolver.ResolvedControl] = [:]
        // The base's alpha (`TouchControlsView.applyLayout`): the stored value
        // doubled, MENU never under a half.
        let alpha = globals.opacity * 2
        for (element, frame) in page.controls {
            buttons[element] = PresetLayoutResolver.ResolvedControl(
                center: CGPoint(x: frame.midX, y: frame.midY), baseSize: frame.size,
                scale: globals.scale, opacity: element == .btnMenu ? max(0.5, alpha) : alpha,
                isHidden: false)
        }
        return PresetLayoutResolver.ResolvedScene(screens: screens, buttons: buttons,
                                                  useJoystick: UserDefaults.standard.bool(forKey: "useJoystick"))
    }

    /// Controls still use Auto Layout (they're standard UI, not performance-critical)
    private func applyControlConstraints(isLandscape: Bool,
                                         presetScene: PresetLayoutResolver.ResolvedScene?) {
        // Remove old control constraints
        for constraint in view.constraints {
            if constraint.firstItem === controls || constraint.secondItem === controls {
                view.removeConstraint(constraint)
            }
        }

        if presetScene != nil {
            // Preset: the controls container spans the WHOLE view, because the
            // resolver hands back absolute view-space coordinates (screens are
            // free-floating components, so "below the screen" means nothing).
            NSLayoutConstraint.activate([
                controls.topAnchor.constraint(equalTo: view.topAnchor),
                controls.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                controls.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                controls.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        } else if isLandscape {
            // NDS: controls below the screens. GBA: controls overlay full screen.
            let controlsTop = EmulatorLayoutGeometry.screensBandAboveControls(
                system: presetSystem, isLandscape: true, hasTouchScreen: session.hasTouchScreen)
                ? metalView.frame.maxY : 0
            NSLayoutConstraint.activate([
                controls.topAnchor.constraint(equalTo: view.topAnchor, constant: controlsTop),
                controls.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                controls.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                controls.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        } else {
            let metalBottom = metalView.frame.maxY
            NSLayoutConstraint.activate([
                controls.topAnchor.constraint(equalTo: view.topAnchor, constant: metalBottom),
                controls.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                controls.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                controls.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        }

        // Force a layout pass so controls.bounds is valid before positioning buttons.
        view.layoutIfNeeded()

        let deviceScale = EmulatorLayoutGeometry.deviceScale(for: view.bounds.size)
        // Leading safe-area inset (Dynamic Island side in landscape) — keeps the GB/GBC
        // landscape D-pad out from under the island.
        let safeLeftInset = view.safeAreaInsets.left
        // And the TRAILING one, which is the island's side in the other landscape rotation.
        // The SNES needs it: its face buttons live in the right gutter.
        let safeRightInset = view.safeAreaInsets.right
        if let scene = presetScene {
            // Active preset: per-component centers/sizes/opacity from the
            // resolved scene, exactly as the editor showed them.
            controls.applyResolvedScene(buttons: scene.buttons, useJoystick: scene.useJoystick)
            // The iPhone Duo's adjusted page keeps the base page's control looks.
            if let page = lastDuoPage {
                controls.applyDuoDressScale(deviceScale, shoulderCornerScale: page.dress.shoulderCornerScale)
            }
        } else {
            // No preset: the built-in default layout with the global opacity/size.
            // With a controller the picture grows into the pad's room and MENU
            // must stay off it (one-picture consoles; the DS keeps a strip for
            // it): on its side it leaves for the right gutter, upright it drops
            // under the picture. The picture's frame goes in the controls' own
            // space, which is the whole view on its side and starts at the
            // picture's bottom edge upright.
            let controllerScreen: CGRect? =
                (ControllerManager.shared.hidesTouchControls && !session.hasTouchScreen)
                ? view.convert(metalView.frame, to: controls) : nil
            controls.applyDefaultLayout(isLandscape: isLandscape, system: presetSystem,
                                        deviceScale: deviceScale, safeLeftInset: safeLeftInset,
                                        safeRightInset: safeRightInset,
                                        family: LayoutFamily.of(view.bounds.size),
                                        controllerScreen: controllerScreen,
                                        deviceSize: view.bounds.size)
        }

        // Dress the buttons (maroon A/B, grey pills, charcoal cross) when the system's buttons
        // have a dress AND the built-in default layout is in use. Tracks the console skin, but
        // NDS shows its body/screen dress before its buttons are dressed (later slice).
        // Skin-driven: dressed only for a dressed skin (`effectiveSelection` returns Invisible
        // when a custom preset is active, so custom layouts stay undressed as before). The
        // variant selects the Nostalgia / Retro Pal / custom recolour.
        // The 3DS on the iPhone Duo on its side: its bars under the screens.
        (controls as? PS1TouchControlsView)?.shouldersUnderScreens =
            lastDuoPage?.dress.ctrShouldersUnderScreens == true
        (controls as? N64TouchControlsView)?.shouldersUnderScreen =
            lastDuoPage?.dress.n64ShouldersUnderScreen == true
        controls.setDressed(effectiveSelection.isDressed
            && ConsoleSkinView.hasDressedControls(for: presetSystem),
            isLandscape: isLandscape, system: presetSystem, variant: dressVariant)

        // Hand the console dress the resolved button frames so it can place decorations
        // (and later, wells) clear of the controls. Resolve the frames first.
        controls.layoutIfNeeded()
        consoleSkin.buttonFrames = controls.visibleButtonFrames(in: consoleSkin)
        // Controller mode: the dress hides/repositions its controls-relative decorations. It also
        // needs the hidden buttons' frames (still laid out at their normal spots) to anchor to.
        consoleSkin.allButtonFrames = controls.allButtonFrames(in: consoleSkin)
        consoleSkin.controllerConnected = ControllerManager.shared.hidesTouchControls
    }

    // MARK: - Emulation

    /// The cartridge's first 4 KB (header and boot code), read on their own.
    private static func bootsThroughLibdragonIPL3(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { handle.closeFile() }
        guard let head = try? handle.read(upToCount: 0x1000) else { return false }
        return GBAROMParser.isLibdragonIPL3(head)
    }

    private func showLoadFailed() {
        statusLabel.text = String(format: NSLocalizedString("emulator.loadFailed", comment: ""), romURL.lastPathComponent)
    }

    /// Resolve this NDS game's slot-2 preference (`gbaSlot2_<rom>` = the GBA
    /// game's stored ROM filename) and hand it to the session before boot.
    /// Fail-soft everywhere: a missing file (GBA game deleted since) just
    /// boots with an empty slot, exactly like removing the cart.
    private func configureGBASlot2IfNeeded() {
        guard romURL.pathExtension.lowercased() == "nds" else { return }
        let ndsBasename = romName
        guard let storedFilename = UserDefaults.standard.string(forKey: "gbaSlot2_\(ndsBasename)"),
              !storedFilename.isEmpty else { return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let gbaROM = docs.appendingPathComponent("ROMs", isDirectory: true)
            .appendingPathComponent(storedFilename)
        guard FileManager.default.fileExists(atPath: gbaROM.path) else { return }
        let saveBasename = BatterySaveImporter.romBasename(forStoredFilename: storedFilename)
        let savePath = BatterySaveImporter.savePath(forRomBasename: saveBasename)
        session.configureGBASlot2(romPath: gbaROM.path,
                                  savePath: savePath.path,
                                  saveBasename: saveBasename)
        // The NDS dress shows the inserted game's box art in a recessed square
        // (portrait). Same cover chain as the library rows; no cover -> no
        // square (nil), never an empty well.
        consoleSkin.slot2Cover = slot2CoverImage(storedFilename: storedFilename)
    }

    /// The slot-2 GBA game's cover image for the dress, resolved through the
    /// library's cover-priority chain (custom > adopted RA > downloaded).
    /// nil when the game has no cover on disk.
    private func slot2CoverImage(storedFilename: String) -> UIImage? {
        let request = NSFetchRequest<GameEntity>(entityName: "GameEntity")
        request.predicate = NSPredicate(format: "romFilePath == %@", storedFilename)
        request.fetchLimit = 1
        guard let game = try? PersistenceController.shared.container.viewContext
            .fetch(request).first else { return nil }
        guard let url = BoxArtManager.shared.coverFileURL(
            forROMHash: game.romHash, coverType: game.coverType) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private func loadAndStart() {
        statusLabel.text = NSLocalizedString("emulator.loading", comment: "")
        livenessGeneration = SessionLiveness.shared.gameWillStart(system: romSystem?.rawValue)

        // Pre-flight the ROM file before the core touches it. A previously-good
        // file can go missing or get truncated/corrupted on disk — the cause of
        // the rare "won't load" black screen that only delete + re-import fixes.
        // Catch it here, log the specifics, and show an actionable message.
        // A disc game is a FOLDER, so "is the game intact" is a question about
        // every file in it and not about the few kilobytes of text the core is
        // pointed at. `DiscStorage` answers both cases; for a cartridge it is
        // the file's own size, exactly as before.
        //
        // The size test is EXACT, for a folder as much as for a file. It was
        // briefly one-sided for discs, on the theory that a disc folder might
        // legitimately gain a file after import; the case that prompted it
        // turned out to be a deleted file, so the check had been right all
        // along and the loosening was protecting against nothing. Nothing in
        // the app writes into a game's folder after the import, so if a total
        // ever does move, that is news and should fail loudly.
        let fm = FileManager.default
        let onDiskSize = DiscStorage.installedSize(ofROMAt: romURL, system: romSystem)
        let isDisc = DiscStorage.gameFolder(forROMAt: romURL) != nil
        let exists = fm.fileExists(atPath: romURL.path)
        let sizeMismatch = expectedROMSize > 0 && onDiskSize != nil && onDiskSize != expectedROMSize
        if !exists || onDiskSize == nil || onDiskSize == 0 || sizeMismatch {
            let diag = "exists=\(exists) disc=\(isDisc) size=\(onDiskSize ?? -1) expected=\(expectedROMSize) file=\(romURL.lastPathComponent)"
            Self.romLoadLog.error("ROM preflight failed: \(diag, privacy: .public)")
            Analytics.signal("rom_load_fail", [
                "system": romSystem?.rawValue ?? "unknown",
                "reason": (ErrorTelemetry.preflightReason(exists: exists, onDiskSize: onDiskSize,
                                                         expectedSize: expectedROMSize) ?? .fileUnreadable).rawValue
            ])
            SessionLiveness.shared.gameEnded(generation: livenessGeneration)
            showLoadFailed()
            return
        }

        // A Nintendo 64 game built with today's libdragon, whose boot code the
        // core cannot run yet: started, it stops on its own crash screen, and
        // before patch 0006 it hung the app. Said plainly instead, BEFORE the
        // core is touched (see `GBAROMParser.isLibdragonIPL3`). The check reads
        // the file's first 4 KB, so it costs nothing on every other game, and
        // it is at play rather than at import so the day the core runs these
        // games, deleting this block is the whole change.
        if presetSystem == .n64, Self.bootsThroughLibdragonIPL3(romURL) {
            Self.romLoadLog.error("N64 libdragon IPL3, not started: \(self.romURL.lastPathComponent, privacy: .public)")
            Analytics.signal("rom_load_fail", ["system": romSystem?.rawValue ?? "unknown",
                                               "reason": LoadFailureReason.n64Libdragon.rawValue])
            SessionLiveness.shared.gameEnded(generation: livenessGeneration)
            statusLabel.text = NSLocalizedString("n64.libdragonUnsupported", comment: "")
            return
        }

        // Slot-2 dual-slot: mount this NDS game's chosen GBA game before the
        // core boots (carts are probed at boot, like on real hardware).
        configureGBASlot2IfNeeded()

        // THE 3DS BOOTS ON THE SAVE QUEUE (2026-10-20), behind a loading
        // cover. On the main thread, inside viewDidLoad, its boot froze the
        // screen from the tap until the game was ready, the "loading" text
        // never even drawn: a boot of 3.4 s and a resumed state of 4.3 s on an
        // iPhone 14 Pro (10-19). The save queue is the one every state load,
        // save and shutdown already runs on, serial, so nothing here can
        // overlap a save or a quit; the core's half of the load moved
        // (`EmulatorSession.loadROMCore`), its main-thread half runs back here
        // (`finishLoadOnMain`), then the game starts as before.
        // THE OTHER TWELVE boot as they always did, here, at once (his call,
        // 2026-10-20): they are ready in a moment, and a cover would only add
        // a step before the game.
        let session = self.session
        let url = romURL
        let slot = loadSlotOnStart
        func boot() -> (success: Bool, stateLoaded: Bool?) {
            let success = session.loadROMCore(at: url)
            var stateLoaded: Bool?
            if success, let slot {
                SessionLiveness.shared.begin(.loadingState)
                stateLoaded = session.loadState(slot: slot)
                // Kept from here: any auto-save queued behind the boot (leaving
                // the app, a replacement) must find the flag already set
                // (`resumeFailed`).
                if stateLoaded == false { session.keepsAutoSave = true }
                SessionLiveness.shared.begin(.startingGame)
            }
            return (success, stateLoaded)
        }
        guard presetSystem == .n3ds else {
            let result = boot()
            if result.success { session.finishLoadOnMain(romPath: url.path) }
            didLoad(success: result.success, onDiskSize: onDiskSize, stateLoaded: result.stateLoaded)
            return
        }
        isBooting = true
        showLoadingCover()
        saveIOQueue.async { [weak self] in
            let result = boot()
            DispatchQueue.main.async {
                guard let self else { return }
                if result.success { session.finishLoadOnMain(romPath: url.path) }
                self.didLoad(success: result.success, onDiskSize: onDiskSize, stateLoaded: result.stateLoaded)
            }
        }
    }

    /// The boot's second half, on the main thread: the game started, or the
    /// failure said. `stateLoaded` is nil when no state was asked for.
    private func didLoad(success: Bool, onDiskSize: Int64?, stateLoaded: Bool?) {
        isBooting = false
        hideLoadingCover()
        // The session was ended while it booted (a file or a widget opened
        // meanwhile, `endForReplacement`): its shutdown is queued behind the
        // boot, so nothing here may start it.
        guard !didEndSession else { return }
        if success {
            // A halted core has its own question (quit), so no second one; the
            // session it could not resume is kept all the same.
            if stateLoaded == false, let slot = loadSlotOnStart, !coreHalted {
                resumeFailed(slot: slot)
            }
            // Restore per-game speed preference (migrates Int→Double)
            let speedKey = "speed_\(romName)"
            var savedSpeed = UserDefaults.standard.double(forKey: speedKey)
            if savedSpeed == 0 { savedSpeed = 1.0 }
            // Clamp to free speeds if not Pro (free: 1.0, 1.5)
            let isPro = UserDefaults.standard.bool(forKey: "isPro")
            if !isPro && !FastForwardSpeeds.free.contains(savedSpeed) {
                savedSpeed = min(savedSpeed, 1.5)
                if savedSpeed < 1.0 { savedSpeed = 1.0 }
            }
            _currentSpeed = savedSpeed
            metalView.speedMultiplier = savedSpeed
            refreshFastForwardLight()
            // Per-game hold-to-lock preference (off by default — bool() is false when unset).
            controls.buttonLockEnabled = UserDefaults.standard.bool(forKey: buttonLockKey)
            lastResumeTime = Date()
            accumulatedPlaySeconds = 0
            statusLabel.text = nil
            metalView.attach(session: session)
            metalView.clipRecorder = clipRecorder
            clipRecorder.start()
            // Directly recalculate layout now that we know the actual screen
            // dimensions. Can't rely on setNeedsLayout because viewDidLayoutSubviews
            // won't fire again if the view's bounds haven't changed.
            layoutGameView()
            // Started only on screen: the boot ran in the background of a live
            // screen, and the player may have left the app meanwhile (the
            // foreground's return starts it, `resumeGameplayIfForeground`).
            // Nor while a failed resume waits for the player's answer.
            // Nor once the core halted: its display or boot failure can be
            // posted while the boot runs on the save queue, and has already
            // paused the game and asked the player to quit (`n64DisplayLost`,
            // `pspBootFailed`).
            // Nor under anything presented meanwhile (the camera's message,
            // a card): it starts when that is dismissed, by the same rule
            // (`resumeGameplayIfForeground`; audit, 2026-10-20).
            let onScreen = UIApplication.shared.applicationState == .active && unloadedResumeSlot == nil
                && !coreHalted && presentedViewController == nil && shareModel?.card == nil
            if onScreen { session.start() }
            // This game's stored DMG palette (Classic Green default). No-op
            // for GBA/NDS; ignored by CGB-mode games (their own colors win).
            session.applyGBPalette(GBPalettes.palette(id: storedPaletteID))
            // This game's display filter (Pro; .none otherwise or unset).
            metalView.videoFilter = VideoFilter.effective(
                forRomBasename: romName)
            session.isAudioMuted = UserDefaults.standard.bool(forKey: "audioMuted")
            if onScreen { metalView.startRendering() }
            SessionLiveness.shared.end(.startingGame)   // the game is running

            // One-time "ever played" signal, mirroring import_first: completes
            // the activation funnel (installed -> imported -> actually played)
            // and splits imported-never-played churn from played-then-left.
            if !UserDefaults.standard.bool(forKey: "didStartFirstGame") {
                UserDefaults.standard.set(true, forKey: "didStartFirstGame")
                Analytics.signal("first_game_started")
            }

            // Auto-apply saved cheat codes for this game
            applySavedCheats()
        } else {
            // File looked intact on disk but the core rejected it. Log size/exists
            // so a recurrence is diagnosable (MGBABridge also NSLogs which mGBA
            // step failed: detect / open / loadROM).
            let diag = "core rejected: size=\(onDiskSize ?? -1) expected=\(expectedROMSize) file=\(romURL.lastPathComponent)"
            Self.romLoadLog.error("\(diag, privacy: .public)")
            Analytics.signal("rom_load_fail", ["system": romSystem?.rawValue ?? "unknown",
                                               "reason": LoadFailureReason.coreRejected.rawValue])
            SessionLiveness.shared.gameEnded(generation: livenessGeneration)
            showLoadFailed()
        }
    }

    // MARK: - Loading cover and a failed resume

    /// What stands on the 3DS's screens while its game boots (2026-10-20: the
    /// screen was frozen and empty; then, his ask, a real skeleton). The page
    /// is the game's own from the first moment, shell, dress and controls laid
    /// out by `layoutGameView` as for play, since nothing there waits for the
    /// core; only the two SCREENS stand in: the top one shows the resumed
    /// state's screenshot (the top screen, `CTRBridge.createFrameImage`) under
    /// the app's skeleton sweep (`UI/Skeleton.swift`), the bottom one is black
    /// with "Loading the game…". When the game is ready the cover fades and the
    /// page does not move. The controls answer nothing until then.
    private func showLoadingCover() {
        loadingCover?.removeFromSuperview()
        statusLabel.text = nil
        let cover = CTRLoadingCover(screenshot: loadSlotOnStart.flatMap {
            SaveStateManager(romName: romName).loadPreviewImage(slot: $0)
        })
        cover.isUserInteractionEnabled = false
        // Over the picture, under the controls (the shoulders stand beside the
        // bottom screen, over the picture's frame).
        view.insertSubview(cover, aboveSubview: metalView)
        loadingCover = cover
        controls.isUserInteractionEnabled = false
        placeLoadingCover()
    }

    /// The cover on the two screens, wherever the layout put them.
    private func placeLoadingCover() {
        guard let cover = loadingCover as? CTRLoadingCover else { return }
        cover.frame = metalView.frame
        if let custom = metalView.ctrCustomScreens {
            // A custom layout: the cover spans the view, as the picture does, over each screen.
            cover.screens = [custom.top.rect, custom.bottom.rect].map {
                $0.offsetBy(dx: -metalView.frame.minX, dy: -metalView.frame.minY)
            }
        } else {
            cover.screens = ConsoleSkinView.ctrScreens(in: metalView.bounds, sideBySide: metalView.ctrSideBySide)
        }
    }

    private func hideLoadingCover() {
        controls.isUserInteractionEnabled = true
        guard let cover = loadingCover else { return }
        loadingCover = nil
        UIView.animate(withDuration: 0.25, animations: { cover.alpha = 0 },
                       completion: { _ in cover.removeFromSuperview() })
    }

    /// The resume could not load the session (the core refused its file). It
    /// used to start the game from its title screen without a word, and the
    /// next auto-save wrote over the session (found 2026-10-20). Now the
    /// session is kept (`EmulatorSession.keepsAutoSave`), the game waits
    /// paused, and the player chooses: their newest saved slot if there is
    /// one (a manual slot), the title screen, or back to the library with the session kept.
    private func resumeFailed(slot: Int) {
        unloadedResumeSlot = slot
        session.keepsAutoSave = true
        Self.romLoadLog.error("resume: slot \(slot) refused, kept; the player is asked")
        Analytics.signal("save_failure", ["kind": "resume_refused",
                                          "system": romSystem?.rawValue ?? "unknown"])
        askResumeFailed(messageKey: "emulator.resumeFailed.message", excluding: [])
    }

    /// The question of a failed resume: the newest saved slot not yet tried,
    /// the title screen (which gives the session up: the next auto-save
    /// replaces it, and the message says so), or back to the library with the
    /// session kept. Asked again, without the slot, when that slot is refused
    /// too (`answerResumeFailed`).
    private func askResumeFailed(messageKey: String, excluding tried: Set<Int>) {
        let newest = (1...SaveStateManager.manualSlotCount)
            .filter { !tried.contains($0) }
            .compactMap { session.saveStateManager?.slotInfo(slot: $0) }
            .filter { $0.exists && $0.date != nil }
            .max { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        // Asked once the screen is on (`hasAppeared`); the game is not started
        // until the answer (`didLoad` leaves it stopped while
        // `unloadedResumeSlot` is set).
        let ask: () -> Void = { [weak self] in
            // A core that stopped meanwhile has its own message (quit), and
            // none of these answers could do anything for it: a PSP that fails
            // in its first frame says so a moment after the refused resume.
            guard let self, !self.coreHalted else { return }
            var actions: [ControllerAlert.Action] = []
            if let newest {
                let date = DateFormatter.localizedString(from: newest.date ?? Date(),
                                                         dateStyle: .medium, timeStyle: .short)
                actions.append(.init(title: String(format: NSLocalizedString("emulator.resumeFailed.loadSlot", comment: ""),
                                                   "\(newest.slotIndex)", date)) { [weak self] in
                    self?.answerResumeFailed(loadSlot: newest.slotIndex, tried: tried)
                })
            }
            actions.append(.init(title: NSLocalizedString("emulator.resumeFailed.titleScreen", comment: "")) { [weak self] in
                self?.answerResumeFailed(loadSlot: nil, tried: tried)
            })
            actions.append(.init(title: NSLocalizedString("emulator.resumeFailed.quit", comment: ""), style: .cancel) { [weak self] in
                // The session stays as it is for a later try: Quit's auto-save
                // is skipped while `keepsAutoSave` holds.
                self?.overlayDidTapQuit()
            })
            ControllerAlert.present(
                title: NSLocalizedString("emulator.resumeFailed.title", comment: ""),
                message: NSLocalizedString(messageKey, comment: ""),
                actions: actions)
        }
        if hasAppeared {
            DispatchQueue.main.async(execute: ask)
        } else {
            askWhenOnScreen = ask
        }
    }

    /// The player's answer to `resumeFailed`. The title screen gives the
    /// session up: from here on the game is theirs to auto-save again. A slot
    /// does so only once it has loaded: refused too, it used to leave the game
    /// on its title screen with auto-saves back on, so the next one replaced
    /// the session the question had promised to keep (audit, 2026-10-30). Now
    /// the session stays kept and the question comes back without that slot.
    private func answerResumeFailed(loadSlot: Int?, tried: Set<Int>) {
        guard let slot = loadSlot else {
            unloadedResumeSlot = nil
            session.keepsAutoSave = false
            resumeGameplayIfForeground()
            return
        }
        let session = self.session
        saveIOQueue.async { [weak self] in
            let loaded = session.loadState(slot: slot)
            DispatchQueue.main.async {
                guard let self else { return }
                guard loaded else {
                    self.askResumeFailed(messageKey: "emulator.resumeFailed.slotFailed",
                                         excluding: tried.union([slot]))
                    return
                }
                self.unloadedResumeSlot = nil
                session.keepsAutoSave = false
                self.resumeGameplayIfForeground()
            }
        }
    }

    private func applySavedCheats() {
        let key = "cheats_\(romName)"
        guard let data = UserDefaults.standard.data(forKey: key),
              let cheats = try? JSONDecoder().decode([CheatManagerView.StoredCheat].self, from: data)
        else { return }

        for cheat in cheats where cheat.enabled {
            _ = session.addCheat(cheat.code)
        }
    }
}

/// The fast-forward picker's sheet: tells the game when it is gone, however it
/// went (Done, a swipe down), so the game resumes once.
final class FastForwardPickerHost: UIHostingController<FastForwardPickerView> {
    var onDisappear: (() -> Void)?
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Not when the Pro sheet covers it: that is still the picker's turn.
        guard isBeingDismissed || presentingViewController == nil else { return }
        onDisappear?()
        onDisappear = nil
    }
}

/// The layout editor's delegate when it is opened from the pause menu.
final class InGameEditorRelay: ControlLayoutEditorDelegate {
    private let onSave: (ControlPreset) -> Void
    private let onCancel: () -> Void
    init(onSave: @escaping (ControlPreset) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
    }
    func editorDidSave(preset: ControlPreset) { onSave(preset) }
    func editorDidCancel() { onCancel() }
}
