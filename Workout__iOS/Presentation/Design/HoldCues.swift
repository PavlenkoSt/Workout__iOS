//
//  HoldCues.swift
//  Workout__iOS
//

import AudioToolbox
import AVFoundation
import UIKit

/// Haptics and short system sounds for a timed hold.
/// Haptics always fire. Sounds use the ambient audio session, so they mix with music and
/// follow the silent switch.
@MainActor
final class HoldCues {
    static let shared = HoldCues()

    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notification = UINotificationFeedbackGenerator()
    private var isAudioReady = false

    /// "Tink": short and quiet, for the last seconds before the target.
    private static let soonSound: SystemSoundID = 1103
    /// Short beep for the target.
    private static let reachedSound: SystemSoundID = 1052

    /// Call when a hold starts, so the first cue has no delay.
    func prepare() {
        light.prepare()
        rigid.prepare()
        notification.prepare()
        guard !isAudioReady else { return }
        isAudioReady = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    /// Each get-ready second and the start of the hold: haptic only.
    func tick() {
        light.impactOccurred()
        light.prepare()
    }

    /// Each of the last 3 seconds before the target.
    func targetSoon() {
        rigid.impactOccurred()
        rigid.prepare()
        AudioServicesPlaySystemSound(Self.soonSound)
    }

    /// The target is reached; the hold keeps counting.
    func targetReached() {
        notification.notificationOccurred(.success)
        notification.prepare()
        AudioServicesPlaySystemSound(Self.reachedSound)
    }

    func play(_ cue: HoldCue) {
        switch cue {
        case .tick: tick()
        case .targetSoon: targetSoon()
        case .targetReached: targetReached()
        }
    }
}
