import XCTest
@testable import ClearHertz

final class UpdateTests: XCTestCase {
    func testVersionOrder() {
        let oldestFirst = ["0.1.0-beta.1", "0.1.0-beta.2", "0.1.0-beta.10", "0.1.0", "0.1.1-beta.1", "0.1.1", "0.2.0", "0.10.0", "1.0.0"]
        for (index, version) in oldestFirst.enumerated() {
            for (other, candidate) in oldestFirst.enumerated() {
                XCTAssertEqual(isNewer(candidate, than: version), other > index, "\(candidate) than \(version)")
            }
        }
    }

    private func release(_ tag: String, draft: Bool = false, file: String? = "ClearHertz.zip") -> String {
        let assets = file.map { #"[{"name":"\#($0)"}]"# } ?? "[]"
        return #"{"tag_name":"\#(tag)","draft":\#(draft),"assets":\#(assets)}"#
    }

    private func newest(_ releases: [String], current: String) throws -> String? {
        try newestVersion(in: Data("[\(releases.joined(separator: ","))]".utf8), newerThan: current)
    }

    func testFindsTheNewestRelease() throws {
        let releases = [release("v0.1.0-beta.2"), release("v0.1.0-beta.10"), release("v0.1.0-beta.1")]
        XCTAssertEqual(try newest(releases, current: "0.1.0-beta.1"), "0.1.0-beta.10")
        XCTAssertNil(try newest(releases, current: "0.1.0-beta.10"))
        XCTAssertNil(try newest([], current: "0.1.0"))
    }

    func testSkipsReleasesNobodyCanDownloadYet() throws {
        XCTAssertNil(try newest([release("v0.2.0", file: nil), release("v0.3.0", draft: true)], current: "0.1.0"))
    }

    func testFinishedVersionsAreNotOfferedBetas() throws {
        let releases = [release("v0.2.0-beta.1"), release("v0.1.1")]
        XCTAssertEqual(try newest(releases, current: "0.1.0"), "0.1.1")
        XCTAssertEqual(try newest(releases, current: "0.1.0-beta.1"), "0.2.0-beta.1")
    }

    func testIgnoresOddTagsAndBadReplies() throws {
        XCTAssertNil(try newest([release("nightly"), release("v9/../../evil")], current: "0.1.0-beta.1"))
        XCTAssertThrowsError(try newestVersion(in: Data(#"{"message":"rate limit"}"#.utf8), newerThan: "0.1.0"))
    }
}
