import SwiftUI
import TuningEngine

/// How many keys the piano has. Used in the scan and in the piano's details.
struct KeyboardPicker: View {
    @Bindable var session: TunerSession
    @State private var isOther = false

    private enum Size: Hashable { case full, eightyFive, other }

    var body: some View {
        Picker("Keys on this piano", selection: size) {
            Text("88 (A0 to C8)").tag(Size.full)
            Text("85 (A0 to A7)").tag(Size.eightyFive)
            Text("Another number").tag(Size.other)
        }
        if size.wrappedValue == .other {
            Picker("Lowest key", selection: $session.piano.lowestKey) {
                ForEach(Array(Piano.lowestKeys), id: \.self) { Text(noteName($0)) }
            }
            Picker("Highest key", selection: $session.piano.highestKey) {
                ForEach(Array(Piano.highestKeys), id: \.self) { Text(noteName($0)) }
            }
            LabeledContent("Total", value: "\(session.piano.keys.count) keys")
        }
    }

    private var size: Binding<Size> {
        Binding {
            if isOther { return .other }
            switch session.piano.keys {
            case 0...87: return .full
            case 0...84: return .eightyFive
            default: return .other
            }
        } set: { size in
            isOther = size == .other
            guard size != .other else { return }
            var piano = session.piano
            piano.lowestKey = 0
            piano.highestKey = size == .full ? 87 : 84
            session.piano = piano
        }
    }
}

struct ScanView: View {
    @Bindable var session: TunerSession
    let audio: AudioController
    @Environment(\.dismiss) private var dismiss
    @State private var everyKey = false
    @State private var pitchOnly = false

    var body: some View {
        VStack(spacing: 20) {
            if let scan = session.scan {
                running(scan)
            } else if let scanned = session.scanned {
                results(scanned)
            } else {
                setup
            }
        }
        .padding(24)
        .frame(width: 460)
        .onDisappear { session.closeScan() }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scan Piano").font(.title2.bold())
            Text("Play each key when asked, with only one of its strings sounding. ClearHertz notes its pitch, stiffness and overtones, then moves on by itself.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Form {
                KeyboardPicker(session: session)
                Picker("Play", selection: $everyKey) {
                    Text("Every A and D♯ (\(PianoScan.sampleKeys(in: session.piano.keys).count) keys)").tag(false)
                    Text("Every key (\(session.piano.keys.count) keys)").tag(true)
                }
                Picker("Measure", selection: $pitchOnly) {
                    Text("Everything").tag(false)
                    Text("Pitch only, for a quick check").tag(true)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Start Scan") {
                    Task {
                        if !audio.isListening(session) { await audio.toggleListening(session) }
                        if audio.isListening(session) {
                            session.startScan(everyKey: everyKey, pitchOnly: pitchOnly)
                        } else {
                            dismiss()  // the main window explains what is wrong with the microphone
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func running(_ scan: PianoScan) -> some View {
        VStack(spacing: 14) {
            ProgressView(value: Double(scan.position), total: Double(max(scan.keys.count, 1))) {
                Text("Key \(min(scan.position + 1, scan.keys.count)) of \(scan.keys.count)")
            }
            Text(noteName(scan.key ?? session.key)).font(.system(size: 88, weight: .bold, design: .rounded))
            Text(instruction(scan)).font(.title3)
            Text(last(scan)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            if !audio.isListening(session) {
                Button("Listening Stopped. Start Again") { Task { await audio.toggleListening(session) } }
            }
            HStack {
                Button("Redo Last") { session.goBackInScan() }.disabled(scan.position == 0)
                Button("Skip Key") { session.skipInScan() }
                Spacer()
                Button("Finish Now") { session.finishScan() }
            }
        }
    }

    private func instruction(_ scan: PianoScan) -> String {
        switch scan.state {
        case .waiting, .finished: "Play this key and let it ring"
        case .hearing: "Listening. Let it ring…"
        case .tryAgain: "That was not clear. Play it again, a little louder"
        }
    }

    private func last(_ scan: PianoScan) -> String {
        guard scan.position > 0, let cents = session.found[scan.keys[scan.position - 1]] else { return " " }
        let name = noteName(scan.keys[scan.position - 1])
        guard let result = scan.results[scan.keys[scan.position - 1]] else { return "\(name) skipped" }
        let note = scan.measuresStiffness && result.stiffness == nil ? ", overtones too quiet to measure" : ""
        return "\(name): \(describe(cents))\(note)"
    }

    private func results(_ scan: PianoScan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scan Finished").font(.title2.bold())
            Text("\(scan.results.count) of \(scan.keys.count) keys heard.")
            if let average = session.averageFound {
                Text("On average, the piano is \(describe(average)).")
                if abs(average) >= 10 {
                    Label("Do a pitch raise first. Changing the pitch this much pulls other strings out again, so a rough pass saves time.",
                          systemImage: "arrow.up.circle.fill")
                }
                if average < -50 { RaiseWarning() }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                if session.canRaise {
                    Button("Start Pitch Raise") {
                        session.startRaise()
                        dismiss()
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RaiseWarning: View {
    var body: some View {
        Label("This piano is more than a quarter tone flat. Strings can break when raised this far. Ask a technician first.",
              systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shown above the note during a pitch raise.
struct RaiseBar: View {
    @Bindable var session: TunerSession
    @State private var showsSettings = false

    var body: some View {
        if let raise = session.raise {
            HStack {
                Label("Pitch raise", systemImage: "arrow.up.circle.fill").fontWeight(.semibold)
                Text("\(noteName(session.key)) was \(describe(raise.found[session.key])). Overpull \(String(format: "%+.1f", raise.overpull[session.key])) cents.")
                    .monospacedDigit()
                Button("Overpull…") { showsSettings.toggle() }
                    .popover(isPresented: $showsSettings) { settings }
                Button("Finish Raise") { session.finishRaise() }.buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var settings: some View {
        Form {
            Section {
                slider("Bass", $session.piano.overpull.bass)
                slider("Middle", $session.piano.overpull.tenor)
                slider("Treble", $session.piano.overpull.treble)
            } footer: {
                Text("How far past the target to tune, as a share of the change. The other strings pull it back as they are raised. Never more than \(Int(PitchRaise.limit)) cents.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ name: String, _ value: Binding<Double>) -> some View {
        LabeledContent(name) {
            HStack {
                Slider(value: value, in: Overpull.range, step: 1).labelsHidden().accessibilityLabel(name)
                Text("\(Int(value.wrappedValue))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
        }
    }
}
