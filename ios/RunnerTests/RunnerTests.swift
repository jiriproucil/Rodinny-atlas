import UniformTypeIdentifiers
import XCTest

final class RunnerTests: XCTestCase {
  func testGenealogyFilesAreSelectableInFiles() throws {
    // file_picker ignores dynamic types when it builds the document picker's filters.
    for suffix in ["atlas", "ged", "gdz", "gedzip"] {
      let type = try XCTUnwrap(UTType(filenameExtension: suffix))
      XCTAssertFalse(type.isDynamic, suffix)
      XCTAssertTrue(type.conforms(to: .data), suffix)
    }
  }
}
