import Foundation
import AVFoundation

/// Spoken cues during an activity, ducking music/podcasts instead of stopping them.
@MainActor
final class VoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = VoiceCoach()
    private let synth = AVSpeechSynthesizer()
    private let settings = TrackingSettings.shared

    override init() {
        super.init()
        synth.delegate = self
    }

    func announceStart(sport: Sport, auto: Bool) {
        say(auto ? "\(sport.label) rilevata. Registrazione avviata." : "Registrazione avviata.")
    }
    func announcePause() { say("In pausa.") }
    func announceResume() { say("Si riparte.") }

    func announceSplit(_ split: Split, sport: Sport, totalDistance: Double, elapsed: TimeInterval, heartRate: Int?) {
        guard settings.voiceEnabled else { return }
        var parts = ["\(Int((totalDistance / 1000).rounded())) chilometri."]
        if sport.showsPace {
            parts.append("Passo \(Self.spokenPace(split.pace)).")
        } else {
            let kmh = split.movingTime > 0 ? split.distance / split.movingTime * 3.6 : 0
            parts.append("Media \(Int(kmh.rounded())) all'ora.")
        }
        parts.append("Tempo \(Self.spokenDuration(elapsed)).")
        if let heartRate { parts.append("Battito \(heartRate).") }
        say(parts.joined(separator: " "))
    }

    func announceAutoStopSoon(minutesLeft: Int) {
        say("Sei fermo. Chiudo l'attività tra \(minutesLeft) minuti.")
    }

    private func say(_ text: String) {
        guard settings.voiceEnabled else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? s.setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "it-IT")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        synth.speak(u)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        // Give the music its volume back.
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    static func spokenPace(_ secPerKm: TimeInterval) -> String {
        guard secPerKm.isFinite, secPerKm > 0 else { return "non disponibile" }
        let s = Int(secPerKm.rounded())
        return "\(s / 60) e \(s % 60)"
    }

    static func spokenDuration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        let h = s / 3600, m = (s % 3600) / 60
        if h > 0 { return "\(h) ore e \(m) minuti" }
        return "\(m) minuti e \(s % 60) secondi"
    }
}
