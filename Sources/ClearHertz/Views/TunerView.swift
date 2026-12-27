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
            UpdateBanner()
            SettingsRow(session: session)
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
        .toolbar { SoundToolbar(session: session, audio: audio) }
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
        Binding {
            audio.isConfirmingMonitoring && isListening && audio.panelsShown == 0
        } set: { isShown in
            // Opening a panel hides this too, and must not count as an answer.
            if !isShown, audio.panelsShown == 0 { audio.isConfirmingMonitoring = false }
        }
    }
}

private struct UpdateBanner: View {
    private let updates = Updates.shared

    var body: some View {
        if let version = updates.available {
            HStack {
                Label("ClearHertz \(version) is available.", systemImage: "arrow.down.circle.fill")
                Button("Download") { updates.download() }
                    .buttonStyle(.borderedProminent)
                Button("Not Now") { updates.dismiss() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }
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

private struct SoundToolbar: ToolbarContent {
    let session: TunerSession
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
    }
}

/// Reads A4 while it is being typed. Nil until it is a whole, allowed number.
func typedA4(_ text: String) -> Double? {
    let number = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    return number.flatMap { Piano.a4Range.contains($0) ? $0 : nil }
}

/// What A4 becomes when typing ends. A full number out of range goes to the nearest allowed one.
func finishedA4(_ text: String, current: Double) -> Double {
    if let value = typedA4(text) { return value }
    let digits = text.trimmingCharacters(in: .whitespaces)
    guard digits.count >= 3, let value = Double(digits), value.isFinite else { return current }
    return Piano.clampA4(value)
}

/// Uses a number as soon as it is complete, so what is on screen is always what the tuner uses.
private struct A4Field: View {
    @Binding var a4: Double
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("A4 in hertz", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .labelsHidden()
            .frame(width: 60)
            .focused($isFocused)
            .help("Pitch of A4, from 400 to 480 Hz")
            .onAppear(perform: show)
            .onSubmit(finish)
            .onChange(of: isFocused) { if !isFocused { finish() } }
            .onChange(of: text) { if isFocused, let value = typedA4(text), value != a4 { a4 = value } }
            .onChange(of: a4) { if typedA4(text) != a4 { show() } }
    }

    private func finish() {
        a4 = finishedA4(text, current: a4)
        show()
    }

    private func show() {
        text = a4.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

private struct SettingsRow: View {
    @Bindable var session: TunerSession

    var body: some View {
        HStack(spacing: 16) {
            LabeledContent("A4") {
                HStack(spacing: 4) {
                    A4Field(a4: $session.piano.a4)
                    Text("Hz").foregroundStyle(.secondary)
                }
            }
            Picker("Style", selection: $session.piano.style) {
                ForEach(TuningStyle.allCases, id: \.self) { Text($0.title) }
            }
            Picker("Temperament", selection: $session.piano.temperament) {
                ForEach(Temperament.allCases, id: \.self) { Text($0.title) }
            }
        }
        .fixedSize()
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
