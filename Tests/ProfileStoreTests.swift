import Foundation
import XCTest
@testable import SoloQuest

final class ProfileStoreTests: XCTestCase {
    private var directory: URL!
    private var store: ProfileStore!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        store = ProfileStore(folder: directory)
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    func testFreshProfileAndReopen() throws {
        XCTAssertEqual(try store.read(), Profile())
        let saved = try store.update {
            $0.characterName = "Rowan"
            $0.onboardingComplete = true
            $0.focusEnd = Date(timeIntervalSince1970: 10_000)
        }
        XCTAssertEqual(try ProfileStore(folder: directory).read(), saved)
        XCTAssertNotNil(saved.activeFocus(at: Date(timeIntervalSince1970: 9_999)))
        XCTAssertNil(saved.activeFocus(at: Date(timeIntervalSince1970: 10_000)))
    }

    func testConcurrentInstancesPreserveEveryWin() async throws {
        let folder = try XCTUnwrap(directory)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<40 {
                group.addTask { _ = try ProfileStore(folder: folder).recordWin() }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(try store.read().smallWins, 40)
    }

    func testFutureSchemaIsPreserved() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "profile.json")
        let future = Data(#"{"version":999}"#.utf8)
        try future.write(to: url)
        XCTAssertThrowsError(try store.recordWin()) { error in
            guard case StoreError.unsupportedVersion(999) = error else {
                return XCTFail("Expected unsupported version, received \(error)")
            }
        }
        XCTAssertEqual(try Data(contentsOf: url), future)
    }
}
