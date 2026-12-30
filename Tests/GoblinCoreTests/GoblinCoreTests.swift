import XCTest
@testable import GoblinCore

final class GoblinCoreTests: XCTestCase {
    func testFileClassification() {
        XCTAssertEqual(FileCategory.classify(filename: "portrait.HEIC"), .image)
        XCTAssertEqual(FileCategory.classify(filename: "clip.mov"), .video)
        XCTAssertEqual(FileCategory.classify(filename: "project.swift"), .code)
        XCTAssertEqual(FileCategory.classify(filename: "odd.blob"), .other)
    }

    func testRestoreCollisionNames() {
        let original = URL(fileURLWithPath: "/tmp/report.pdf")
        let occupied: Set<String> = ["report.pdf", "report 2.pdf"]
        let result = RestoreName.availableURL(original: original) { occupied.contains($0.lastPathComponent) }
        XCTAssertEqual(result.lastPathComponent, "report 3.pdf")
    }

    func testRestoreExtensionlessAndNoCollision() {
        let original = URL(fileURLWithPath: "/tmp/README")
        XCTAssertEqual(RestoreName.availableURL(original: original, exists: { _ in false }), original)
        XCTAssertEqual(RestoreName.availableURL(original: original, exists: { $0.lastPathComponent == "README" }).lastPathComponent, "README 2")
    }

    func testQuipsAvailableByCategory() {
        for category in FileCategory.allCases {
            XCTAssertFalse(category.quips(filename: "sample").isEmpty)
        }
    }
}

    func testFileDragGateRequiresAllFreshDragEvidence() {
        XCTAssertTrue(FileDragGate.shouldShow(leftButtonHeld: true, pasteboardChangedSinceMouseDown: true, containsFileURLs: true, distance: 5))
        XCTAssertFalse(FileDragGate.shouldShow(leftButtonHeld: false, pasteboardChangedSinceMouseDown: true, containsFileURLs: true, distance: 5))
        XCTAssertFalse(FileDragGate.shouldShow(leftButtonHeld: true, pasteboardChangedSinceMouseDown: false, containsFileURLs: true, distance: 5))
        XCTAssertFalse(FileDragGate.shouldShow(leftButtonHeld: true, pasteboardChangedSinceMouseDown: true, containsFileURLs: false, distance: 5))
        XCTAssertFalse(FileDragGate.shouldShow(leftButtonHeld: true, pasteboardChangedSinceMouseDown: true, containsFileURLs: true, distance: 3.99))
        XCTAssertFalse(FileDragGate.shouldShow(leftButtonHeld: true, pasteboardChangedSinceMouseDown: true, containsFileURLs: true, distance: 0))
    }
