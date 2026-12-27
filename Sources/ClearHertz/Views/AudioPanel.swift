import SwiftUI

struct AudioPanel: View {
    @Bindable var audio = AudioController.shared

    var body: some View {
        Form {
            Section("Input") {
                Picker("Microphone", selection: Binding { audio.choices.inputID } set: { audio.chooseInput($0) }) {
                    Text("Mac's current input").tag(String?.none)
                    ForEach(audio.inputs) { Text($0.name).tag(String?.some($0.id)) }
                    if let missing = missing(audio.choices.inputID, in: audio.inputs) { missing }
                }
                if channels > 1 {
                    Picker("Channel", selection: Binding { min(audio.choices.channel, channels - 1) } set: { audio.choices.channel = $0 }) {
                        ForEach(0..<channels, id: \.self) { Text("Input \($0 + 1)") }
                    }
                }
                LabeledContent("Level") {
                    ProgressView(value: meter).frame(width: 160)
                }
                .accessibilityValue(audio.isTooLoud ? "Too loud" : "\(Int(meter * 100)) percent")
                if audio.isTooLoud {
                    Label("Too loud. Turn the input down or move the microphone back.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            Section {
                Toggle("Hear the microphone live", isOn: Binding { audio.isMonitoring } set: { _ in audio.toggleMonitoring() })
                    .disabled(!audio.canMonitor)
                if audio.isConfirmingMonitoring {
                    // Here as well as on the tuner window, which may be hidden behind Settings.
                    VStack(alignment: .leading) {
                        Label("If \(audio.output?.name ?? "this output") is a loudspeaker, it can make a loud howl.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Button("Turn On Anyway") { audio.startMonitoring() }
                    }
                }
                Picker("Output", selection: $audio.choices.outputID) {
                    Text("Mac's current output").tag(String?.none)
                    ForEach(audio.outputs) { Text($0.name).tag(String?.some($0.id)) }
                    if let missing = missing(audio.choices.outputID, in: audio.outputs) { missing }
                }
                Slider(value: $audio.choices.volume, in: 0...1) { Text("Volume") }
            } header: {
                Text("Monitoring")
            } footer: {
                Text(advice).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { audio.panelsShown += 1 }
        .onDisappear {
            audio.panelsShown -= 1
            audio.isConfirmingMonitoring = false  // closing the panel means no
        }
        .task {
            // Shows devices as they are plugged in.
            while !Task.isCancelled {
                audio.refreshDevices()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var channels: Int {
        if audio.isActive, let input = audio.input { return input.channels }
        return AudioDevices.resolve(audio.choices.inputID, in: audio.inputs, defaultID: AudioDevices.defaultInputID).device?.channels ?? 1
    }

    /// -60 dB to 0 dB, as 0 to 1.
    private var meter: Double {
        guard audio.level > 0 else { return 0 }
        return min(max(1 + 20 * log10(Double(audio.level)) / 60, 0), 1)
    }

    private var advice: String {
        if !audio.canMonitor { return "Press Listen first. Wired headphones work best." }
        if audio.output?.isBluetooth == true { return "Bluetooth adds a noticeable delay. Wired headphones work best." }
        return "Use headphones: loudspeakers can howl. Monitoring never changes the reading."
    }

    /// Keeps a remembered but unplugged device visible in its menu.
    private func missing(_ id: String?, in list: [AudioDevice]) -> (some View)? {
        guard let id, !list.contains(where: { $0.id == id }) else { return Optional<AnyView>.none }
        return AnyView(Text("Not connected").tag(String?.some(id)))
    }
}
