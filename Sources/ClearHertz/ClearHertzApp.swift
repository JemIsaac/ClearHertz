import SwiftUI
import TuningEngine
import UniformTypeIdentifiers

@main
struct ClearHertzApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: PianoDocument()) { file in
            DocumentView(document: file.$document)
        }
        .defaultSize(width: 760, height: 680)
        .commands {
            CommandGroup(after: .newItem) { ImportButton() }
            CommandMenu("Tuner") { TunerCommands() }
            CommandGroup(replacing: .help) {
                Link("ClearHertz Guide", destination: URL(string: "https://github.com/JemIsaac/ClearHertz/blob/main/GUIDE.md")!)
            }
        }
    }
}

/// Keeps the open document and the tuner in step. Edits go through the document, so undo and autosave work.
private struct DocumentView: View {
    @Binding var document: PianoDocument
    @State private var session: TunerSession

    init(document: Binding<PianoDocument>) {
        _document = document
        _session = State(initialValue: TunerSession(piano: document.wrappedValue.piano))
    }

    var body: some View {
        TunerView(session: session)
            .focusedSceneValue(session)
            .onChange(of: session.piano) { _, piano in
                if document.piano != piano { document.piano = piano }
            }
            .onChange(of: document.piano) { _, piano in
                if session.piano != piano { session.piano = piano }
            }
    }
}

private struct TunerCommands: View {
    @FocusedValue(TunerSession.self) private var session

    var body: some View {
        Group {
            Button(session?.isLocked == true ? "Unlock Key" : "Lock Key") { session?.toggleLock() }
                .keyboardShortcut("l")
            Button("Previous Key") { session?.step(-1) }
                .keyboardShortcut("[")
            Button("Next Key") { session?.step(1) }
                .keyboardShortcut("]")
            Divider()
            Button("Measure String Stiffness") { session?.measure() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
        }
        .disabled(session == nil)
    }
}

private struct ImportButton: View {
    @Environment(\.newDocument) private var newDocument

    var body: some View {
        Button("Import Web Version File…") {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                // Opens as a new, unsaved piano, so the original file is never changed.
                let piano = try Piano(prototypeData: Data(contentsOf: url))
                newDocument(PianoDocument(piano: piano))
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
