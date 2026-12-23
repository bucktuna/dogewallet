package app.dogewallet.core

object RefreshEpoch {
    fun accepts(
        resultGeneration: Long,
        currentGeneration: Long,
        resultNetwork: String,
        currentNetwork: String,
    ): Boolean = resultGeneration == currentGeneration && resultNetwork == currentNetwork
}
