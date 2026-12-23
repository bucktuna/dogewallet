import Foundation

public struct RevealSession: Equatable, Sendable {
    public var phrase: String?
    public var expiresAtEpochSeconds: TimeInterval?

    public init(phrase: String? = nil, expiresAtEpochSeconds: TimeInterval? = nil) {
        self.phrase = phrase
        self.expiresAtEpochSeconds = expiresAtEpochSeconds
    }

    public static let hidden = RevealSession()

    public var isRevealed: Bool { phrase != nil }

    public func remainingSeconds(now: TimeInterval) -> Int {
        guard let expiresAtEpochSeconds, phrase != nil else { return 0 }
        return max(0, Int(ceil(expiresAtEpochSeconds - now)))
    }
}

public enum RevealSessionMachine {
    public static let timeoutSeconds: TimeInterval = 60

    public static func reveal(_ phrase: String, now: TimeInterval) -> RevealSession {
        RevealSession(phrase: phrase, expiresAtEpochSeconds: now + timeoutSeconds)
    }

    public static func hide(_ session: RevealSession) -> RevealSession {
        _ = session
        return .hidden
    }

    public static func dismiss(_ session: RevealSession) -> RevealSession {
        hide(session)
    }

    public static func backgroundOrLock(_ session: RevealSession) -> RevealSession {
        hide(session)
    }

    public static func tick(_ session: RevealSession, now: TimeInterval) -> RevealSession {
        guard session.phrase != nil, let expires = session.expiresAtEpochSeconds else {
            return .hidden
        }
        if now >= expires {
            return .hidden
        }
        return session
    }
}
