import Foundation

public enum RefreshEpoch {
    public static func accepts(
        resultGeneration: UInt64,
        currentGeneration: UInt64,
        resultNetwork: String,
        currentNetwork: String
    ) -> Bool {
        resultGeneration == currentGeneration && resultNetwork == currentNetwork
    }
}
