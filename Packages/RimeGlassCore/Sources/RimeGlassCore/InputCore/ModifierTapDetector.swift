import Foundation

public enum ShiftSide: String, Codable, Sendable, Equatable {
    case left
    case right
}

public enum ShiftTapAction: String, Codable, Sendable, Equatable {
    case commitCode = "commit_code"
    case commitText = "commit_text"
    case clear
    case noop
}

public struct ModifierTapDetector: Sendable {
    public let tapThresholdSeconds: TimeInterval
    private var activeSide: ShiftSide?
    private var pressedAt: TimeInterval?
    private var invalidated: Bool = false

    public init(tapThresholdSeconds: TimeInterval = 0.30) {
        self.tapThresholdSeconds = tapThresholdSeconds
    }

    public mutating func onShiftDown(side: ShiftSide, at timestamp: TimeInterval) {
        if activeSide != nil && activeSide != side {
            invalidated = true
            return
        }
        if activeSide == nil {
            activeSide = side
            pressedAt = timestamp
            invalidated = false
        }
    }

    public mutating func cancel() {
        if activeSide != nil {
            invalidated = true
        }
    }

    public mutating func onShiftUp(side: ShiftSide, at timestamp: TimeInterval) -> ShiftSide? {
        defer {
            if activeSide == side || invalidated {
                activeSide = nil
                pressedAt = nil
                invalidated = false
            }
        }
        guard !invalidated, activeSide == side, let pressedAt else {
            return nil
        }
        let elapsed = timestamp - pressedAt
        guard elapsed >= 0 && elapsed <= tapThresholdSeconds else {
            return nil
        }
        return side
    }
}
