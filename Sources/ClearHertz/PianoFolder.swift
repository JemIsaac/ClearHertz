import AppKit
import UniformTypeIdentifiers

/// Documents/ClearHertz, where Open and Save start.
@MainActor
enum PianoFolder {
    static let url: URL = {
        // In a sandbox, the usual Documents lookup gives a hidden private folder, not the user's own.
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Documents/ClearHertz", isDirectory: true)
    }()

    private static let seen = NSHashTable<NSSavePanel>.weakObjects()

    private static func start(_ panel: NSSavePanel, _ why: String) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        panel.directoryURL = url
        NSLog("PROBE %@ -> %@", why, panel.directoryURL?.path ?? "nil")
    }

    static func use() {
        let method = UserDefaults.standard.integer(forKey: "folderMethod")
        NSLog("PROBE method %d controller %@", method, NSStringFromClass(type(of: NSDocumentController.shared)))
        if method == 1 {
            NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
                MainActor.assumeIsolated {
                    guard let panel = note.object as? NSSavePanel, !seen.contains(panel) else { return }
                    seen.add(panel)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { start(panel, "delayed") }
                }
            }
        } else if method == 2 {
            typealias Prepare = @convention(c) (NSDocument, Selector, NSSavePanel) -> Bool
            let prepare = Selector(("prepareSavePanel:"))
            if let m = class_getInstanceMethod(NSDocument.self, prepare) {
                let old = unsafeBitCast(method_getImplementation(m), to: Prepare.self)
                let new: @convention(block) (NSDocument, NSSavePanel) -> Bool = { document, panel in
                    MainActor.assumeIsolated { start(panel, "prepareSavePanel") }
                    return old(document, prepare, panel)
                }
                method_setImplementation(m, imp_implementationWithBlock(new))
            }
            typealias Done = @convention(block) (Int) -> Void
            typealias Begin = @convention(c) (NSDocumentController, Selector, NSOpenPanel, NSArray?, @escaping Done) -> Void
            let begin = Selector(("beginOpenPanel:forTypes:completionHandler:"))
            if let m = class_getInstanceMethod(NSDocumentController.self, begin) {
                let old = unsafeBitCast(method_getImplementation(m), to: Begin.self)
                let new: @convention(block) (NSDocumentController, NSOpenPanel, NSArray?, @escaping Done) -> Void = { controller, panel, types, done in
                    MainActor.assumeIsolated { start(panel, "beginOpenPanel") }
                    old(controller, begin, panel, types, done)
                }
                method_setImplementation(m, imp_implementationWithBlock(new))
            }
        } else if method == 3 {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            UserDefaults.standard.set("~/Documents/ClearHertz", forKey: "NSNavLastRootDirectory")
            if let bookmark = try? url.bookmarkData() { UserDefaults.standard.set(bookmark, forKey: "NSOSPLastRootDirectory") }
        }
    }
}
