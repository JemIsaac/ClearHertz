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
    /// Which graph shows first.
    var pane = Pane.curve
    @Bindable var audio = AudioController.shared

    var body: some View {
        VStack(spacing: 12) {
            UpdateBanner()
            SettingsRow(session: session)
            Notices(audio: audio)
            RaiseBar(session: session)
            NoteView(session: session, isListening: isListening)
            StrobeView(cents: session.reading?.cents)
                .frame(height: 76)
            KeyControls(session: session, isListening: isListening)
            GraphsView(session: session, pane: pane)
                .frame(minHeight: 230)
        }
        .padding(20)
        .frame(minWidth: 760)  // the height comes from the content, so banners never push anything off
        .toolbar { SoundToolbar(session: session, audio: audio) }
        .sheet(isPresented: $session.isShowingScan) { ScanView(session: session, audio: audio) }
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
                .font(.system(size: 84, weight: .bold, design: .rounded))
                .foregroundStyle(inTune ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
            HStack(spacing: 6) {
                if inTune { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                Text(tuningStatus(cents: cents, isListening: isListening)).font(.title2.weight(.medium)).monospacedDigit()
            }
            HStack(spacing: 6) {
                Text("Target \(session.target.partial(session.key, 1), format: .number.precision(.fractionLength(2))) Hz")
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
    @State private var showsDetails = false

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
            Button("Scan Piano", systemImage: "pianokeys") { session.isShowingScan = true }
                .labelStyle(.titleAndIcon)
                .help("Measure the whole piano, key by key (⇧⌘K)")
            Button("Piano Details", systemImage: "info.circle") { showsDetails = true }
                .labelStyle(.titleAndIcon)
                .help("The piano, its owner and its number of keys")
                .sheet(isPresented: $showsDetails) { DetailsView(session: session) }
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
    private let library = Library.shared

    var body: some View {
        HStack(spacing: 10) {
            LabeledContent("A4") {
                HStack(spacing: 4) {
                    A4Field(a4: $session.piano.a4)
                    Text("Hz").foregroundStyle(.secondary)
                }
            }
            Picker("Style", selection: $session.piano.style) {
                Choices(presets: TuningStyle.presets, saved: library.styles, current: session.piano.style, title: \.name)
            }
            EditButton(what: "style") { StyleEditor(session: session) }
            Picker("Temperament", selection: $session.piano.temperament) {
                Choices(presets: Temperament.presets, saved: library.temperaments, current: session.piano.temperament, title: \.name)
            }
            EditButton(what: "temperament") { TemperamentEditor(session: session) }
        }
        .fixedSize()
    }
}

/// The built-in ones, the person's own, and the piano's own if it is neither.
private struct Choices<Item: Hashable>: View {
    let presets: [Item]
    let saved: [Item]
    let current: Item
    let title: KeyPath<Item, String>

    var body: some View {
        ForEach(presets, id: \.self) { Text($0[keyPath: title]) }
        let own = saved.filter { !presets.contains($0) }
        if !own.isEmpty {
            Divider()
            ForEach(own, id: \.self) { Text($0[keyPath: title]) }
        }
        if !presets.contains(current), !own.contains(current) {
            Divider()
            Text(current[keyPath: title]).tag(current)
        }
    }
}

private struct EditButton<Editor: View>: View {
    let what: String
    @ViewBuilder let editor: () -> Editor
    @State private var isShown = false

    var body: some View {
        Button("Customise \(what)", systemImage: "slider.horizontal.3") { isShown.toggle() }
            .labelStyle(.iconOnly)
            .help("Customise the \(what)")
            .popover(isPresented: $isShown) { editor() }
    }
}
