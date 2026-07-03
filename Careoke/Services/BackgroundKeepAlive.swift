//
//  BackgroundKeepAlive.swift
//  Careoke
//
//  Keeps the app process alive in the background during a karaoke session
//  by running a near-silent audio session that mixes with Spotify.
//
//  WHY: The Live Activity on CarPlay is updated by the app's polling loop.
//  Without a background mode, iOS suspends the app ~30s after it leaves the
//  foreground and lyrics freeze mid-song. An active .playback audio session
//  (with .mixWithOthers so Spotify is never interrupted) keeps the process
//  running for the whole drive.
//
//  The source node renders at -80 dBFS — inaudible on any speaker, but
//  non-zero so the render pipeline never counts as pure digital silence.

import AVFoundation
import Foundation

final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    /// Whether the session *should* be running — used to auto-restart after
    /// interruptions (phone calls, Siri) and route changes (CarPlay connect).
    private var shouldBeActive = false
    private(set) var isRunning = false

    /// User-facing toggle (Settings). Defaults to on.
    static var isEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: AppConstants.keepAliveEnabledKey) == nil
                ? true
                : UserDefaults.standard.bool(forKey: AppConstants.keepAliveEnabledKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: AppConstants.keepAliveEnabledKey) }
    }

    private init() {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
        center.addObserver(
            self, selector: #selector(handleConfigurationChange),
            name: .AVAudioEngineConfigurationChange,
            object: engine
        )
        center.addObserver(
            self, selector: #selector(handleMediaServicesReset),
            name: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    // MARK: - Control

    func start() {
        guard Self.isEnabled else { return }
        shouldBeActive = true
        activate()
    }

    func stop() {
        shouldBeActive = false
        guard isRunning else { return }
        engine.stop()
        isRunning = false
        // Let other audio (Spotify) know we're done; ignore failures.
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Engine

    private func activate() {
        guard shouldBeActive, !isRunning else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            // .mixWithOthers is essential: never interrupt Spotify's playback.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            attachSourceIfNeeded()
            try engine.start()
            isRunning = true
        } catch {
            isRunning = false
            print("BackgroundKeepAlive: failed to start audio session: \(error)")
        }
    }

    private func attachSourceIfNeeded() {
        guard sourceNode == nil else { return }
        let format = engine.outputNode.inputFormat(forBus: 0)
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let samples = data.assumingMemoryBound(to: Float.self)
                for frame in 0..<Int(frameCount) {
                    samples[frame] = 0.0001 // -80 dBFS: inaudible, but not digital silence
                }
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node
    }

    // MARK: - Recovery

    @objc private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }

        switch type {
        case .began:
            isRunning = false
        case .ended:
            // Resume after phone calls / Siri if a session is still wanted
            activate()
        @unknown default:
            break
        }
    }

    /// Route changes (e.g. plugging into CarPlay, Bluetooth handoff) stop the
    /// engine — restart it so the keep-alive survives getting into the car.
    @objc private func handleConfigurationChange(_ notification: Notification) {
        isRunning = engine.isRunning
        activate()
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
        // Media daemon crashed — rebuild the graph from scratch
        isRunning = false
        if let node = sourceNode {
            engine.detach(node)
            sourceNode = nil
        }
        activate()
    }
}
