import SwiftUI
import TuningEngine

struct DetailsView: View {
    @Bindable var session: TunerSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Piano") {
                    TextField("Name", text: $session.piano.name)
                    TextField("Maker", text: $session.piano.details.maker)
                    TextField("Model", text: $session.piano.details.model)
                    TextField("Serial number", text: $session.piano.details.serial)
                    TextField("Year", text: $session.piano.details.year)
                    TextField("Where it is", text: $session.piano.details.location)
                    KeyboardPicker(session: session)
                }
                Section("Customer") {
                    TextField("Name", text: $session.piano.details.customer)
                    TextField("Phone", text: $session.piano.details.phone)
                    TextField("Email", text: $session.piano.details.email)
                    TextField("Address", text: $session.piano.details.address)
                }
                Section("Notes") {
                    TextEditor(text: $session.piano.details.notes).frame(height: 70).accessibilityLabel("Notes")
                }
                Section { EmptyView() } footer: {
                    Text("This is saved in the piano's file, so take care who you send that file to.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 460, height: 600)
    }
}

struct StyleEditor: View {
    @Bindable var session: TunerSession
    @Bindable var library = Library.shared

    var body: some View {
        Form {
            Section {
                ForEach(TuningInterval.allCases, id: \.self) { interval in
                    LabeledContent(interval.title) {
                        HStack {
                            Slider(value: weight(interval), in: TuningStyle.weightRange, step: 1)
                                .labelsHidden()
                                .accessibilityLabel(interval.title)
                            Text("\(Int(weight(interval).wrappedValue))").monospacedDigit().frame(width: 24, alignment: .trailing)
                        }
                    }
                }
            } header: {
                Text("How much each interval counts")
            } footer: {
                Text("0 ignores it. The numbers are the overtones that should line up.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Extra stretch, in cents") {
                stretch("Bass, at the lowest key", $session.piano.bassStretch)
                stretch("Treble, at the highest key", $session.piano.trebleStretch)
            }
            SaveRow(name: session.piano.style.name, presets: TuningStyle.presets.map(\.name), saved: library.styles.map(\.name)) { name in
                session.piano.style.name = name
                library.add(session.piano.style)
            } delete: { name in
                library.styles.removeAll { $0.name == name }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 600)
    }

    private func weight(_ interval: TuningInterval) -> Binding<Double> {
        Binding { session.piano.style.weights[interval] ?? 0 } set: { value in
            var style = session.piano.style
            style.weights[interval] = value
            // Something has to count.
            guard style.isUsable else { return }
            if TuningStyle.presets.contains(where: { $0.name == style.name }) { style.name = "Custom" }
            session.piano.style = style
        }
    }

    private func stretch(_ name: String, _ value: Binding<Double>) -> some View {
        LabeledContent(name) {
            HStack {
                // Rounded here because a step draws a tick for every cent.
                Slider(value: Binding { value.wrappedValue } set: { value.wrappedValue = $0.rounded() }, in: Piano.stretchRange)
                    .labelsHidden().accessibilityLabel(name)
                Text("\(Int(value.wrappedValue))").monospacedDigit().frame(width: 32, alignment: .trailing)
            }
        }
    }
}

struct TemperamentEditor: View {
    @Bindable var session: TunerSession
    @Bindable var library = Library.shared

    var body: some View {
        Form {
            Section {
                Picker("Starts on", selection: $session.piano.temperamentRoot) {
                    ForEach(0..<12, id: \.self) { Text(pitchNames[$0]) }
                }
            } footer: {
                Text("Moves the whole pattern to another key. Most are meant to start on C.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Cents from equal") {
                ForEach(0..<12, id: \.self) { note in
                    TextField(pitchNames[note], value: offset(note), format: .number.precision(.fractionLength(0...2)))
                        .monospacedDigit()
                }
            }
            SaveRow(name: session.piano.temperament.name, presets: Temperament.presets.map(\.name),
                    saved: library.temperaments.map(\.name)) { name in
                session.piano.temperament.name = name
                library.add(session.piano.temperament)
            } delete: { name in
                library.temperaments.removeAll { $0.name == name }
            }
        }
        .formStyle(.grouped)
        .frame(width: 360, height: 600)
    }

    private func offset(_ note: Int) -> Binding<Double> {
        Binding { session.piano.temperament.offsets[note] } set: { value in
            let range = Temperament.offsetRange
            var temperament = session.piano.temperament
            let value = value.isNaN ? 0 : min(max(value, range.lowerBound), range.upperBound)
            // Fields also report a value when they only lose focus.
            guard abs(value - temperament.offsets[note]) > 0.005 else { return }
            temperament.offsets[note] = value
            if Temperament.presets.contains(where: { $0.name == temperament.name }) { temperament.name = "Custom" }
            session.piano.temperament = temperament
        }
    }
}

/// Keeps a custom style or temperament for other pianos.
private struct SaveRow: View {
    let name: String
    let presets: [String]
    let saved: [String]
    let save: (String) -> Void
    let delete: (String) -> Void
    @State private var typed = ""

    var body: some View {
        Section("Keep for other pianos") {
            HStack {
                TextField("Name", text: $typed, prompt: Text("My own"))
                Button("Save") { save(trimmed) }
                    .disabled(trimmed.isEmpty || presets.contains(trimmed))
            }
            if saved.contains(name) { Button("Remove \(name) from My List", role: .destructive) { delete(name) } }
        }
        .onAppear { typed = presets.contains(name) ? "" : name }
    }

    private var trimmed: String { typed.trimmingCharacters(in: .whitespaces) }
}
