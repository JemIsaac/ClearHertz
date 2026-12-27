import SwiftUI
import TuningEngine
import UniformTypeIdentifiers

extension UTType {
    static let piano = UTType(exportedAs: "io.github.jemisaac.clearhertz.piano")
}

struct PianoDocument: FileDocument {
    static let readableContentTypes = [UTType.piano]

    var piano = Piano()

    init(piano: Piano = Piano()) {
        self.piano = piano
    }

    init(configuration: ReadConfiguration) throws {
        piano = try Piano(data: configuration.file.regularFileContents ?? Data())
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try piano.encoded())
    }
}
