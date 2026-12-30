import AppKit
import Combine

@MainActor final class GoblinAnimationState: ObservableObject {
    static let shared = GoblinAnimationState()
    @Published var pupilOffset: CGSize = .zero
    @Published var blink = false
    var blinkTimer: Timer?
    var activityTimer: Timer?
    private init() {}
}
