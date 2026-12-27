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

    /// SwiftUI offers no way to set where its document panels start, so this moves each one as it first appears.
    static func use() {
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated {
                // Open panels are save panels too. Web version files can be anywhere, so that panel is left alone.
                guard let panel = note.object as? NSSavePanel, panel.allowedContentTypes != [.json],
                      !seen.contains(panel) else { return }
                seen.add(panel)
                // If macOS or the user refuses the folder, the panel simply starts where it always did.
                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                if FileManager.default.fileExists(atPath: url.path) { panel.directoryURL = url }
            }
        }
    }
}
