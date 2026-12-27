import SwiftUI
import TuningEngine

/// Within this many cents, a note counts as in tune.
let inTuneCents = 1.0

func tuningStatus(cents: Double?) -> String {
    guard let cents else { return "Listening…" }
    if abs(cents) < inTuneCents { return "In tune" }
    return String(format: "%.1f cents %@", abs(cents), cents > 0 ? "sharp" : "flat")
}

struct TunerView: View {
    @Bindable var session: TunerSession

    var body: some View {
        VStack(spacing: 16) {
            NoteView(session: session)
            StrobeView(cents: session.reading?.cents)
                .frame(height: 84)
            KeyControls(session: session)
            CurveView(session: session)
                .frame(minHeight: 180)
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 560)
        .toolbar { SettingsToolbar(session: session) }
    }
}

private struct NoteView: View {
    let session: TunerSession

    var body: some View {
        let cents = session.reading?.cents
        let inTune = cents.map { abs($0) < inTuneCents } ?? false
        VStack(spacing: 2) {
            Text(noteName(session.key))
                .font(.system(size: 104, weight: .bold, design: .rounded))
                .foregroundStyle(inTune ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
            HStack(spacing: 6) {
                if inTune { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                Text(tuningStatus(cents: cents)).font(.title2.weight(.medium)).monospacedDigit()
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
        .accessibilityValue(tuningStatus(cents: cents))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct KeyControls: View {
    let session: TunerSession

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

    var body: some ToolbarContent {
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
