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
            try save(TunerView(session: session), name, size: CGSize(width: 760, height: 640))
        }
    }

    func testAudioPanel() throws {
        try save(AudioPanel(), "audio", size: CGSize(width: 400, height: 420))
    }
}
