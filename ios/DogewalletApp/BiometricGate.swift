import Foundation
import LocalAuthentication

enum BiometricGate {
    static func authenticate(reason: String) async throws {
        let context = LAContext()
        var error: NSError?
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            ? .deviceOwnerAuthenticationWithBiometrics
            : .deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &error) else {
            throw WalletAppError.biometric
        }
        let ok = try await context.evaluatePolicy(policy, localizedReason: reason)
        if !ok { throw WalletAppError.biometric }
    }
}
