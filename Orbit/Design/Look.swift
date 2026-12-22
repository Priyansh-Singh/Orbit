import AVFoundation
import SwiftUI
import UIKit

/// Dark, light, or whatever the phone is set to.
enum LookTheme: String, CaseIterable, Identifiable {
    case dark, light, auto
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .auto: return "Like iPhone"
        }
    }
}

/// The colour mode that's showing now. The phone's own setting is read from the screen, because Orbit overrides it in its windows.
final class Look: ObservableObject {
    static let shared = Look()
    @Published private(set) var scheme: ColorScheme = .dark

    func apply(_ settings: AppSettings) {
        AppFont.choice = FontChoice(rawValue: settings.font) ?? .orbit
        DoneSound.current = DoneSound(rawValue: settings.doneSound) ?? .chime
        let next: ColorScheme
        switch LookTheme(rawValue: settings.theme) ?? .dark {
        case .dark: next = .dark
        case .light: next = .light
        case .auto: next = UIScreen.main.traitCollection.userInterfaceStyle == .light ? .light : .dark
        }
        if next != scheme { scheme = next }
    }
}

// MARK: - The app icon

struct AppIconChoice: Identifiable, Hashable {
    let id: String
    let title: String
    /// Nothing for the main icon.
    let asset: String?

    static let all: [AppIconChoice] = [AppIconChoice(id: "full-orbit", title: "Full Orbit", asset: nil)]
        + ["Spark", "Ember", "Moonrise", "Comet", "Nebula", "Aurora", "Supernova", "Classic"].map {
            AppIconChoice(id: $0.lowercased(), title: $0, asset: "AppIcon-\($0)")
        }

    static var current: AppIconChoice {
        let name = UIApplication.shared.alternateIconName
        return all.first { $0.asset == name } ?? all[0]
    }
}

// MARK: - Sounds, made on the spot like the focus noise

/// A short sound when something is finished. The Windows app plays the same notes (look.ts).
enum DoneSound: String, CaseIterable, Identifiable {
    case off, chime, pop, sparkle
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    static var current: DoneSound = .chime
    private static var players: [DoneSound: AVAudioPlayer] = [:]

    private struct Note {
        /// When it starts, its pitch, the pitch it slides to, how long it rings and how loud.
        let start: Double, from: Double, to: Double, ring: Double, loud: Double
        init(_ start: Double, _ from: Double, _ to: Double, _ ring: Double, _ loud: Double) {
            self.start = start; self.from = from; self.to = to; self.ring = ring; self.loud = loud
        }
    }

    private var notes: [Note] {
        switch self {
        case .off: return []
        case .chime: return [Note(0, 1046.5, 1046.5, 0.55, 0.5), Note(0.09, 1568, 1568, 0.8, 0.42)]
        case .pop: return [Note(0, 420, 860, 0.11, 0.8), Note(0.055, 980, 1180, 0.09, 0.3)]
        case .sparkle: return [Note(0, 1318.5, 1318.5, 0.28, 0.32), Note(0.06, 1568, 1568, 0.28, 0.32),
                               Note(0.12, 2093, 2093, 0.32, 0.3), Note(0.19, 2637, 2637, 0.6, 0.26)]
        }
    }

    static func finished() { current.play() }

    /// Follows the silent switch, and plays along with music instead of stopping it.
    func play() {
        guard self != .off, !Demo.isActive else { return }
        if !NoisePlayer.isPlaying { try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers) }
        if DoneSound.players[self] == nil, let player = try? AVAudioPlayer(data: wav()) {
            player.prepareToPlay()
            DoneSound.players[self] = player
        }
        guard let player = DoneSound.players[self] else { return }
        player.currentTime = 0
        player.play()
    }

    /// The notes as a small WAV file in memory.
    private func wav() -> Data {
        let rate = 44_100.0
        let length = Int(((notes.map { $0.start + $0.ring }.max() ?? 0) + 0.03) * rate)
        var out = [Float](repeating: 0, count: length)
        for note in notes {
            var phase = 0.0
            let first = Int(note.start * rate), count = Int(note.ring * rate)
            for i in 0..<count where first + i < length {
                let t = Double(i) / rate, part = t / note.ring
                phase += 2 * .pi * note.from * pow(note.to / note.from, part) / rate
                let rise = min(1, t / 0.008)
                let level = note.loud * 0.35 * rise * pow(0.0003, part)
                out[first + i] += Float(sin(phase) * level)
            }
        }
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + length * 2)); data.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate) * 2); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(UInt32(length * 2))
        for sample in out { add(Int16(max(-1, min(1, sample)) * 32_000)) }
        return data
    }
}

// MARK: - Any emoji

enum EmojiInput {
    /// The last emoji in what was typed, or nothing if there isn't one.
    static func last(in text: String) -> String? {
        text.last { c in
            guard let first = c.unicodeScalars.first else { return false }
            return first.properties.isEmojiPresentation || (first.properties.isEmoji && c.unicodeScalars.count > 1)
        }.map(String.init)
    }
}

/// Emoji to pick from, and a field that takes any other one from the emoji keyboard.
struct EmojiPicker: View {
    let value: String
    var onPick: (String) -> Void
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var choices: [String] {
        Catalog.emojiChoices.contains(value) ? Catalog.emojiChoices : [value] + Catalog.emojiChoices
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "face.smiling")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Theme.hint)
                TextField("", text: $typed, prompt: Text("Any emoji, from the emoji keyboard").foregroundColor(Theme.tertiaryText))
                    .font(.ui(15))
                    .foregroundColor(Theme.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onChange(of: typed) { text in
                        guard !text.isEmpty else { return }
                        if let emoji = EmojiInput.last(in: text) {
                            Haptics.selection()
                            onPick(emoji)
                            focused = false
                        }
                        typed = ""
                    }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.menuPill.opacity(0.6)))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 6) {
                ForEach(choices, id: \.self) { emoji in
                    Button {
                        Haptics.selection()
                        onPick(emoji)
                    } label: {
                        Text(emoji)
                            .font(.system(size: 22))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(value == emoji ? Theme.chipSelected : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
