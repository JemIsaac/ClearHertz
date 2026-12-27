import AppKit
import Observation

/// True if `version` comes after `other`. A beta comes before the finished version with the same number.
func isNewer(_ version: String, than other: String) -> Bool {
    let (new, old) = (version.split(separator: "-", maxSplits: 1), other.split(separator: "-", maxSplits: 1))
    guard new.first == old.first else {
        return String(new.first ?? "").compare(String(old.first ?? ""), options: .numeric) == .orderedDescending
    }
    if new.count == 1 || old.count == 1 { return new.count < old.count }
    return String(new[1]).compare(String(old[1]), options: .numeric) == .orderedDescending
}

/// Reads GitHub's list of releases.
func newestVersion(in data: Data, newerThan current: String) throws -> String? {
    struct Release: Decodable {
        struct Asset: Decodable { let name: String }
        let tag_name: String
        let draft: Bool
        let assets: [Asset]
    }
    return try JSONDecoder().decode([Release].self, from: data)
        // A new release has no download until its build finishes.
        .filter { !$0.draft && $0.assets.contains { $0.name == "ClearHertz.zip" } }
        .filter { $0.tag_name.wholeMatch(of: #/v\d+\.\d+\.\d+(-[A-Za-z0-9.]+)?/#) != nil }
        .map { String($0.tag_name.dropFirst()) }
        .filter { isNewer($0, than: current) && (current.contains("-") || !$0.contains("-")) }
        .max { isNewer($1, than: $0) }
}

/// Looks for a newer version on GitHub. The person downloads and installs it themselves.
@MainActor @Observable
final class Updates {
    static let shared = Updates()
    static let automaticKey = "checksForUpdates"

    /// A newer version, until the person dismisses it.
    private(set) var available: String?

    private let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    private static let repository = "JemIsaac/ClearHertz"

    /// Quiet: being offline is not worth interrupting anyone for.
    func checkAtLaunch() async {
        let isOn = UserDefaults.standard.object(forKey: Self.automaticKey) as? Bool ?? true
        // 0.0.0 is a copy someone built themselves.
        guard isOn, current != "0.0.0" else { return }
        available = try? await find()
    }

    func checkNow() async {
        let alert = NSAlert()
        do {
            available = try await find()
            if let available {
                alert.messageText = "ClearHertz \(available) is available"
                alert.informativeText = "You have \(current). Download the new version from GitHub, then drag it to Applications to replace this one."
                alert.addButton(withTitle: "Download")
                alert.addButton(withTitle: "Later")
                if alert.runModal() == .alertFirstButtonReturn { download() }
                return
            }
            alert.messageText = "ClearHertz is up to date"
            alert.informativeText = "You have version \(current)."
        } catch {
            alert.messageText = "Could not check for updates"
            alert.informativeText = "Check your internet connection and try again."
        }
        alert.runModal()
    }

    func download() {
        guard let available else { return }
        NSWorkspace.shared.open(URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(available)")!)
    }

    func dismiss() { available = nil }

    private func find() async throws -> String? {
        // Not "releases/latest", which leaves out betas.
        let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases?per_page=20")!
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try newestVersion(in: data, newerThan: current)
    }
}
