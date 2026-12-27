import AppKit

/// Documents/ClearHertz, where Open and Save start.
@MainActor
enum PianoFolder {
    static let url: URL = {
        // In a sandbox, the usual Documents lookup gives a hidden private folder, not the user's own.
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Documents/ClearHertz", isDirectory: true)
    }()

    private static func start(_ panel: NSSavePanel) {
        // If macOS or the user refuses the folder, the panel simply starts where it always did.
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) { panel.directoryURL = url }
    }

    /// AppKit lets document apps override these two methods to prepare their panels, but SwiftUI owns the classes,
    /// so this wraps them instead. Once a panel is on screen it is too late: a sandboxed panel ignores the change.
    static func use() {
        typealias PrepareSave = @convention(c) (NSDocument, Selector, NSSavePanel) -> Bool
        wrap(NSDocument.self, "prepareSavePanel:") { original, selector in
            let original = unsafeBitCast(original, to: PrepareSave.self)
            let new: @convention(block) (NSDocument, NSSavePanel) -> Bool = { document, panel in
                MainActor.assumeIsolated { start(panel) }
                return original(document, selector, panel)
            }
            return new
        }
        typealias Done = @convention(block) (Int) -> Void
        typealias BeginOpen = @convention(c) (NSDocumentController, Selector, NSOpenPanel, NSArray?, @escaping Done) -> Void
        wrap(NSDocumentController.self, "beginOpenPanel:forTypes:completionHandler:") { original, selector in
            let original = unsafeBitCast(original, to: BeginOpen.self)
            let new: @convention(block) (NSDocumentController, NSOpenPanel, NSArray?, @escaping Done) -> Void = { controller, panel, types, done in
                MainActor.assumeIsolated { start(panel) }
                original(controller, selector, panel, types, done)
            }
            return new
        }
    }

    private static func wrap(_ type: AnyClass, _ name: String, with make: (IMP, Selector) -> Any) {
        let selector = Selector(name)
        guard let method = class_getInstanceMethod(type, selector) else { return }
        method_setImplementation(method, imp_implementationWithBlock(make(method_getImplementation(method), selector)))
    }
}
