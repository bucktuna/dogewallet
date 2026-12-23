package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SavedAddressBookTest {
    private val mainA = DogecoinAddress.p2pkh(ByteArray(33) { 2 }, DogecoinNetwork.MAINNET)
    private val mainB = DogecoinAddress.p2pkh(ByteArray(33) { 3 }, DogecoinNetwork.MAINNET)
    private val testA = DogecoinAddress.p2pkh(ByteArray(33) { 2 }, DogecoinNetwork.TESTNET)

    @Test
    fun rejectsInvalidAddressesAndBlankLabels() {
        assertThrows(IllegalArgumentException::class.java) {
            SavedAddressBook.upsert(emptyList(), "not-an-address", "Dad", DogecoinNetwork.MAINNET)
        }
        assertThrows(IllegalArgumentException::class.java) {
            SavedAddressBook.upsert(emptyList(), mainA, "   ", DogecoinNetwork.MAINNET)
        }
        assertThrows(IllegalArgumentException::class.java) {
            SavedAddressBook.upsert(emptyList(), testA, "Dad", DogecoinNetwork.MAINNET)
        }
    }

    @Test
    fun trimsAndCapsLabelsAtTwentyFourCharacters() {
        assertEquals("Dad", SavedAddressBook.normalizeLabel("  Dad  "))
        val longLabel = "ExchangeAccountLabelThatIsTooLong"
        assertEquals(24, SavedAddressBook.normalizeLabel(longLabel).length)
        assertEquals(longLabel.take(24), SavedAddressBook.normalizeLabel(longLabel))
    }

    @Test
    fun resavingTheSameAddressUpdatesTheLabel() {
        val first = SavedAddressBook.upsert(emptyList(), "  $mainA  ", "Dad", DogecoinNetwork.MAINNET)
        val second = SavedAddressBook.upsert(first, mainA, "Galaxy", DogecoinNetwork.MAINNET)
        assertEquals(1, second.size)
        assertEquals("Galaxy", second.single().label)
        assertEquals(mainA, second.single().address)
        val withOther = SavedAddressBook.upsert(second, mainB, "Exchange", DogecoinNetwork.MAINNET)
        assertEquals(listOf(mainA, mainB), withOther.map { it.address })
    }

    @Test
    fun removeAndNetworkFilterStayLocalToTheBook() {
        val book = SavedAddressBook.upsert(
            SavedAddressBook.upsert(emptyList(), mainA, "Dad", DogecoinNetwork.MAINNET),
            testA,
            "Faucet",
            DogecoinNetwork.TESTNET,
        )
        assertEquals(listOf("Dad"), SavedAddressBook.forNetwork(book, DogecoinNetwork.MAINNET).map { it.label })
        val removed = SavedAddressBook.remove(book, mainA, DogecoinNetwork.MAINNET)
        assertNull(SavedAddressBook.find(removed, mainA, DogecoinNetwork.MAINNET))
        assertEquals("Faucet", SavedAddressBook.find(removed, testA, DogecoinNetwork.TESTNET)?.label)
    }

    @Test
    fun jsonRoundTripDropsInvalidEntriesAndDeduplicates() {
        val encoded = SavedAddressBook.encode(
            listOf(
                SavedAddress(mainA, "Dad", DogecoinNetwork.MAINNET),
                SavedAddress(mainA, "Galaxy", DogecoinNetwork.MAINNET),
            ),
        )
        val decoded = SavedAddressBook.decode(encoded)
        assertEquals(1, decoded.size)
        assertEquals("Galaxy", decoded.single().label)
        assertTrue(SavedAddressBook.decode("not-json").isEmpty())
        assertTrue(SavedAddressBook.decode("""[{"address":"bad","label":"Dad","network":"mainnet"}]""").isEmpty())
    }
}
