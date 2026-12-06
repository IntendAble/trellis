import Foundation
import Observation

/// The first-start walkthrough (BC-HELP-1): a few cards at the top of the popover, shown until finished or skipped.
/// Owned by the app, so the current step survives closing the popover.
@MainActor
@Observable
final class WalkthroughModel {
    enum Step: Int, CaseIterable {
        case welcome, addTasks, organise, find, keepSafe
    }

    /// The card on screen; nil when the walkthrough isn't showing.
    private(set) var step: Step?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        step = defaults.bool(forKey: SettingsKeys.walkthroughSeen) ? nil : .welcome
    }

    /// 1-based, for "Step 2 of 5".
    var position: Int { (step?.rawValue ?? 0) + 1 }
    var isLastStep: Bool { step == Step.allCases.last }

    /// The next card; on the last one, finishes.
    func next() {
        guard let step else { return }
        if let following = Step(rawValue: step.rawValue + 1) {
            self.step = following
        } else {
            dismiss()
        }
    }

    func back() {
        guard let step, let previous = Step(rawValue: step.rawValue - 1) else { return }
        self.step = previous
    }

    func skip() { dismiss() }

    /// "Show walkthrough" in the gear menu.
    func restart() { step = .welcome }

    private func dismiss() {
        step = nil
        defaults.set(true, forKey: SettingsKeys.walkthroughSeen)
    }
}
