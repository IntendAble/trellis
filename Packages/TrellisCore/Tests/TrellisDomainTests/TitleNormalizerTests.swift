import XCTest
@testable import TrellisDomain

final class TitleNormalizerTests: XCTestCase {
    func test_normalize_multilineAndPaddedTitle_collapsesWhitespace() {
        XCTAssertEqual(TitleNormalizer.normalize("  Buy\n\n milk \t now "), "Buy milk now")
        XCTAssertNil(TitleNormalizer.normalize(" \n\t "))
    }
}
