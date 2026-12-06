import Foundation
@testable import Trellis

/// Scripted panels and alerts for `DataTransferModel` tests.
@MainActor
final class FakeFileDialogs: FileDialogs {
    var saveResult: URL?
    var openResult: URL?
    var choice: ImportChoice = .cancel
    private(set) var suggestedNames: [String] = []
    private(set) var summaries: [ImportSummary] = []
    private(set) var errors: [String] = []
    private(set) var infos: [String] = []

    func saveURL(suggestedName: String) -> URL? {
        suggestedNames.append(suggestedName)
        return saveResult
    }

    func openURL() -> URL? { openResult }

    func askImportChoice(_ summary: ImportSummary) -> ImportChoice {
        summaries.append(summary)
        return choice
    }

    func showError(_ message: String) { errors.append(message) }
    func showInfo(_ message: String) { infos.append(message) }
}
