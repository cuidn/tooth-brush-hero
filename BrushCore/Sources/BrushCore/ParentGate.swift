import Foundation

/// A small multiplication question that blocks settings access for children.
public struct ParentGateChallenge: Equatable, Sendable {
    public let left: Int
    public let right: Int

    public var answer: Int { left * right }

    public init(left: Int, right: Int) {
        self.left = left
        self.right = right
    }

    public func isCorrect(_ input: Int) -> Bool {
        input == answer
    }
}

public enum ParentGate {
    /// Generates a two-digit times one-digit question (11...19 × 3...9).
    public static func randomChallenge() -> ParentGateChallenge {
        var generator = SystemRandomNumberGenerator()
        return randomChallenge(using: &generator)
    }

    public static func randomChallenge<G: RandomNumberGenerator>(
        using generator: inout G
    ) -> ParentGateChallenge {
        let left = Int.random(in: 11...19, using: &generator)
        let right = Int.random(in: 3...9, using: &generator)
        return ParentGateChallenge(left: left, right: right)
    }
}
