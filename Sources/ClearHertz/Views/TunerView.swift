import SwiftUI
import TuningEngine

/// Within this many cents, a note counts as in tune.
let inTuneCents = 1.0

func tuningStatus(cents: Double?, isListening: Bool = true) -> String {
    guard let cents else { return isListening ? "Listening…" : "Press Listen to start" }
    if abs(cents) < inTuneCents { return "In tune" }
    return String(format: "%.1f cents %@", abs(cents), cents > 0 ? "sharp" : "flat")
}

struct TunerView: View {
    @Bindable var session: TunerSession
    @Bindable var audio = AudioController.shared

    var body: some View {
        VStack(spacing: 16) {
            Notices(audio: audio)
            NoteView(session: session, isListening: isListening)
            StrobeView(cents: session.reading?.cents)
                .frame(height: 84)
            KeyControls(session: session, isListening: isListening)
            CurveView(session: session)
                .frame(minHeight: 180)
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 560)
        .toolbar { SettingsToolbar(session: session, audio: audio) }
        .confirmationDialog("Play the microphone through \(audio.output?.name ?? "this output")?", isPresented: confirming) {
            Button("Turn On Monitoring") { audio.startMonitoring() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If this is a loudspeaker it can make a loud howl. Use headphones, and start with the volume low.")
        }
    }

    private var isListening: Bool { audio.isListening(session) }

    /// Only the listening window asks.
    private var confirming: Binding<Bool> {
        Binding { audio.isConfirmingMonitoring && isListening } set: { audio.isConfirmingMonitoring = $0 }
    }
}

private struct Notices: View {
    let audio: AudioController

    var body: some View {
        switch audio.problem {
        case .microphoneRefused:
            HStack {
                Label("ClearHertz needs the microphone to hear your piano.", systemImage: "mic.slash.fill")
                Link("Open System Settings",
                     destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
        case .noInput:
            Label("No microphone found. Connect one, then press Listen.", systemImage: "mic.slash.fill")
        case nil:
            if let notice = audio.notice { Label(notice, systemImage: "info.circle") }
        }
    }
}

private struct NoteView: View {
    let session: TunerSession
    let isListening: Bool

    var body: some View {
        let cents = session.reading?.cents
        let inTune = cents.map { abs($0) < inTuneCents } ?? false
        VStack(spacing: 2) {
            Text(noteName(session.key))
                .font(.system(size: 104, weight: .bold, design: .rounded))
                .foregroundStyle(inTune ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
            HStack(spacing: 6) {
                if inTune { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                Text(tuningStatus(cents: cents, isListening: isListening)).font(.title2.weight(.medium)).monospacedDigit()
            }
            HStack(spacing: 6) {
                Text("Target \(session.curve.partial(session.key, 1), format: .number.precision(.fractionLength(2))) Hz")
                    .monospacedDigit()
                if session.isLocked { Label("Locked", systemImage: "lock.fill") }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(noteName(session.key))\(session.isLocked ? ", locked" : "")")
        .accessibilityValue(tuningStatus(cents: cents, isListening: isListening))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct KeyControls: View {
    let session: TunerSession
    let isListening: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Previous Key", systemImage: "chevron.left") { session.step(-1) }
                    .labelStyle(.iconOnly)
                    .help("Previous key (⌘[)")
                Button(session.isLocked ? "Unlock Key" : "Lock Key",
                       systemImage: session.isLocked ? "lock.open" : "lock") { session.toggleLock() }
                    .help("Stay on this key (⌘L)")
                Button("Next Key", systemImage: "chevron.right") { session.step(1) }
                    .labelStyle(.iconOnly)
                    .help("Next key (⌘])")
                Button("Measure String Stiffness", systemImage: "waveform") { session.measure() }
                    .disabled(!isListening)
                    .help("Measure the locked string (⇧⌘M)")
            }
            .controlSize(.large)
            HStack(spacing: 8) {
                if case .collecting(let count) = session.measurement {
                    ProgressView(value: Double(count), total: 5).frame(width: 90)
                }
                Text(session.message ?? " ")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(minHeight: 20)
        }
    }
}

private struct SettingsToolbar: ToolbarContent {
    @Bindable var session: TunerSession
    let audio: AudioController
    @State private var showsAudio = false

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            let isListening = audio.isListening(session)
            Button(isListening ? "Stop" : "Listen", systemImage: isListening ? "stop.fill" : "mic.fill") {
                Task { await audio.toggleListening(session) }
            }
            .labelStyle(.titleAndIcon)
            .help("Start or stop listening (⌘R)")
            Button("Audio", systemImage: audio.isMonitoring ? "headphones.circle.fill" : "headphones") { showsAudio.toggle() }
                .labelStyle(.titleAndIcon)
                .help("Choose the microphone and headphones")
                .popover(isPresented: $showsAudio) { AudioPanel() }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            HStack(spacing: 4) {
                Text("A4")
                TextField("A4 in hertz", value: a4, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 60)
                    .help("Pitch of A4, from 400 to 480 Hz")
            }
            Picker("Style", selection: $session.piano.style) {
                ForEach(TuningStyle.allCases, id: \.self) { Text($0.title) }
            }
            .help("Tuning style")
            Picker("Temperament", selection: $session.piano.temperament) {
                ForEach(Temperament.allCases, id: \.self) { Text($0.title) }
            }
            .help("Temperament")
        }
    }

    private var a4: Binding<Double> {
        Binding { session.piano.a4 } set: { session.piano.a4 = Piano.clampA4($0) }
    }
}

extension TuningStyle {
    var title: String {
        switch self {
        case .balanced: "Balanced"
        case .cleanOctaves: "Clean octaves"
        case .pureTwelfths: "Pure twelfths"
        }
    }
}

extension Temperament {
    var title: String {
        switch self {
        case .equal: "Equal"
        case .werckmeister3: "Werckmeister III"
        case .kirnberger3: "Kirnberger III"
        case .vallotti: "Vallotti"
        }
    }
}
