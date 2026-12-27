import SwiftUI
import TestSupport
import TuningEngine
import XCTest
@testable import ClearHertz

/// Saves pictures of the real window to $SNAPSHOT_DIR for a person to look at.
@MainActor
final class SnapshotTests: XCTestCase {
    private func save(_ view: some View, _ name: String, size: CGSize) throws {
        for dark in [false, true] {
            let host = NSHostingView(rootView: view)
            host.sceneBridgingOptions = [.toolbars, .title]
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(nil)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))
            let frame = try XCTUnwrap(host.superview)
            let image = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(frame.bounds.width) * 2, pixelsHigh: Int(frame.bounds.height) * 2,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            image.size = frame.bounds.size
            frame.cacheDisplay(in: frame.bounds, to: image)
            window.close()
            let png = try XCTUnwrap(image.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 5_000, "\(name) looks blank")
            if let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
            }
        }
    }

    func testTunerWindow() throws {
        for (name, cents, measuring) in [("in-tune", 0.2, false), ("flat", -12, false), ("measuring", 1.5, true)] {
            var piano = Piano()
            piano.name = "Upright"
            for key in stride(from: 0, to: 88, by: 6) where key != 48 {
                piano.stiffness[key] = normalCurve.stiffness(key) * (key % 12 == 0 ? 1.2 : 0.9)
            }
            let session = TunerSession(piano: piano)
            session.select(48)
            if measuring { session.measure() }
            let offset = 1200 * log2(session.curve.partial(48, 1) / normalCurve.partial(48, 1))
            let sound = simulatedNote(key: 48, cents: cents + offset, stiffness: session.curve.stiffness(48))
            session.receive(analyzer.spectrum(sound, sampleRate: 48_000), at: 1)
            try save(TunerView(session: session), name, size: CGSize(width: 860, height: 760))
        }
    }

    func testAudioPanel() throws {
        try save(AudioPanel(), "audio", size: CGSize(width: 400, height: 640))
    }

    private func scannedSession() -> TunerSession {
        var piano = Piano()
        piano.highestKey = 84
        for key in stride(from: 0, to: 85, by: 6) {
            piano.stiffness[key] = normalCurve.stiffness(key) * (key % 12 == 0 ? 1.2 : 0.9)
        }
        var record = TuningRecord(date: Date(timeIntervalSince1970: 1_790_000_000), piano: piano)
        for key in stride(from: 0, to: 85, by: 6) {
            record.found[key] = -18 + 6 * sin(Double(key))
            record.left[key] = 0.6 * sin(Double(key) * 2)
        }
        record.notes = "Example record"
        piano.history = [record]
        let session = TunerSession(piano: piano)
        session.select(39)
        session.receive(analyzer.spectrum(simulatedNote(key: 39, cents: -4), sampleRate: 48_000), at: 1)
        return session
    }

    func testGraphs() throws {
        for pane in Pane.allCases where pane != .curve {
            try save(TunerView(session: scannedSession(), pane: pane), pane.rawValue.lowercased(), size: CGSize(width: 860, height: 760))
        }
    }

    func testScanAndRaise() throws {
        let session = scannedSession()
        let audio = AudioController(defaults: UserDefaults())
        audio.claim(session)
        try save(ScanView(session: session, audio: audio), "scan-setup", size: CGSize(width: 460, height: 460))
        session.closeScan()
        session.startScan(everyKey: false, pitchOnly: false)
        try save(ScanView(session: session, audio: audio), "scan-running", size: CGSize(width: 460, height: 360))

        let raising = scannedSession()
        for i in 0..<8 {
            raising.receive(analyzer.spectrum(simulatedNote(key: 39, cents: -35), sampleRate: 48_000), at: Double(i))
        }
        raising.startRaise()
        try save(TunerView(session: raising), "raise", size: CGSize(width: 860, height: 760))
    }

    func testEditors() throws {
        let session = scannedSession()
        try save(StyleEditor(session: session), "style", size: CGSize(width: 420, height: 600))
        try save(TemperamentEditor(session: session), "temperament", size: CGSize(width: 360, height: 600))
        try save(DetailsView(session: session), "details", size: CGSize(width: 460, height: 600))
    }
}
